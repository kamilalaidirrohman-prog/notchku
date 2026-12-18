import Foundation
import Darwin
import Network

/// Pembaca CPU, RAM, dan jaringan.
/// Dua mode: `detailed` (halaman Sistem kebuka, tiap 2 dtk) dan latar (tiap 10 dtk, cuma buat peringatan).
final class SystemStore: ObservableObject {
    enum Pressure { case normal, warning, critical }

    // CPU
    @Published private(set) var cpu: Double = 0              // 0...1
    @Published private(set) var topProcess: TopProcess?
    let coreCount = ProcessInfo.processInfo.activeProcessorCount
    /// Suhu chip (°C); nil kalau sensornya nggak kebaca. Cuma diukur selama halaman Sistem kebuka.
    @Published private(set) var temperature: Double?
    private let thermal = ThermalSensors()

    // RAM
    @Published private(set) var memUsed: UInt64 = 0
    let memTotal = ProcessInfo.processInfo.physicalMemory
    @Published private(set) var pressure: Pressure = .normal
    @Published private(set) var swapUsed: UInt64 = 0

    // Jaringan
    @Published private(set) var linkUp = true                 // ada jaringan (Wi-Fi/kabel)
    @Published private(set) var internetOK = true             // beneran bisa ke internet
    @Published private(set) var interfaceName = "—"
    @Published private(set) var downBps: Double = 0
    @Published private(set) var upBps: Double = 0
    @Published private(set) var latencyMs: Int?
    @Published private(set) var localIP: String?

    var online: Bool { linkUp && internetOK }

    // Disk utama (angka 1000-an kayak Finder).
    @Published private(set) var diskTotal: Int64 = 0
    /// Sisa yang bisa dipakai, termasuk ruang yang bisa dikosongin otomatis sama macOS (sama kayak Finder).
    @Published private(set) var diskAvailable: Int64 = 0

    enum DiskLevel { case ok, low, critical }
    static let diskLowBytes: Int64 = 10_000_000_000      // < 10 GB → oranye + peringatan
    static let diskCriticalBytes: Int64 = 3_000_000_000  // < 3 GB → merah
    static let diskBarWarnBytes: Int64 = 20_000_000_000  // warna bar oranye di bawah 20 GB

    static func diskLevel(available: Int64) -> DiskLevel {
        available < diskCriticalBytes ? .critical : (available < diskLowBytes ? .low : .ok)
    }

    var onAlert: ((SystemAlert) -> Void)?

    /// True selama halaman Sistem kelihatan → sampling cepat & lengkap.
    var detailed = false {
        didSet {
            guard detailed != oldValue else { return }
            if detailed { lastNet = nil; processes.reset() }
            reschedule()
        }
    }

    private let host = mach_host_self()
    private let processes = ProcessSampler()
    private var timer: Timer?
    private var tickCount = 0
    private let pathMonitor = NWPathMonitor()
    private var primaryInterface: String?
    private var probing = false
    private var probeFails = 0

    // Alarm: biar nggak ngulang-ngulang.
    private var highCPUStreak = 0
    private var lastAlertAt: [String: Date] = [:]
    private static let alertCooldown: TimeInterval = 5 * 60

    init() {
        sampleCPU() // ambil titik awal
        sampleMemory()
        pathMonitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async { self?.pathChanged(path) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "notchku.path", qos: .utility))
        reschedule()
    }

    // MARK: Jadwal

    private func reschedule() {
        timer?.invalidate()
        timer = .every(detailed ? 2 : 10, tolerance: detailed ? 0.3 : 2) { [weak self] _ in self?.tick() }
        if detailed { tick() }
    }

    private func tick() {
        tickCount += 1
        sampleCPU()
        sampleMemory()
        // Disk jarang berubah: tiap ±10 dtk pas halaman kebuka, tiap ±5 menit pas ketutup.
        if tickCount % (detailed ? 5 : 30) == 1 || diskTotal == 0 { sampleDisk() }
        if detailed {
            sampleNetwork()
            if tickCount % 2 == 1 { sampleTemperature() } // tiap ~4 dtk
            if case .top(let top) = processes.sample() { topProcess = top }
            if tickCount % 3 == 0 { probeLatency() }   // tiap ~6 dtk
        } else if tickCount % 6 == 0 {
            probeLatency()                              // tiap ~1 menit, cek internet beneran jalan
        }
        checkAlerts()
    }

    // MARK: Suhu

    /// Baca ±24 sensor makan ±17 ms, jadi dikerjain di antrean sendiri biar animasi notch nggak kepatah.
    private let thermalQueue = DispatchQueue(label: "notchku.thermal", qos: .utility)

    private func sampleTemperature() {
        thermalQueue.async { [weak self] in
            guard let self else { return }
            let t = self.thermal.read().map { ($0 * 2).rounded() / 2 } // setengah derajat cukup, nggak kedip
            DispatchQueue.main.async { if t != self.temperature { self.temperature = t } }
        }
    }

    // MARK: CPU

    private var lastTicks: (busy: UInt64, total: UInt64)?

    /// Persen CPU keseluruhan sejak sampel sebelumnya.
    private func sampleCPU() {
        var load = host_cpu_load_info()
        var size = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &size)
            }
        }
        guard r == KERN_SUCCESS else { return }
        let user = UInt64(load.cpu_ticks.0), sys = UInt64(load.cpu_ticks.1)
        let idle = UInt64(load.cpu_ticks.2), nice = UInt64(load.cpu_ticks.3)
        let busy = user + sys + nice, total = busy + idle
        defer { lastTicks = (busy, total) }
        guard let last = lastTicks, total > last.total, busy >= last.busy else { return }
        let value = Double(busy - last.busy) / Double(total - last.total)
        cpu = min(max(value, 0), 1)
    }

    // MARK: RAM

    private func sampleMemory() {
        var vm = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &size)
            }
        }
        if r == KERN_SUCCESS {
            let page = UInt64(vm_kernel_page_size)
            // Sama kayak "Memori Terpakai" di Activity Monitor: app + wired + terkompresi.
            let app = UInt64(vm.internal_page_count) - min(UInt64(vm.purgeable_count), UInt64(vm.internal_page_count))
            let used = (app + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * page
            if used != memUsed { memUsed = used }
        }

        var level: Int32 = 0
        var len = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &len, nil, 0) == 0 {
            let p: Pressure = level >= 4 ? .critical : (level >= 2 ? .warning : .normal)
            if p != pressure { pressure = p }
        }

        var swap = xsw_usage()
        var slen = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &slen, nil, 0) == 0, swap.xsu_used != swapUsed {
            swapUsed = swap.xsu_used
        }
    }

    // MARK: Disk

    private let diskQueue = DispatchQueue(label: "notchku.disk", qos: .utility)
    private var diskBusy = false

    /// Nanya sisa disk makan 10–20 ms, jadi dikerjain di belakang layar biar animasi nggak patah.
    private func sampleDisk() {
        guard !diskBusy else { return }
        diskBusy = true
        diskQueue.async { [weak self] in
            let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
            let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys)
            DispatchQueue.main.async {
                guard let self else { return }
                self.diskBusy = false
                // Gagal kebaca ≠ penuh: tanpa angka sisa, jangan sampai muncul peringatan "Sisa 0 GB".
                guard let total = v?.volumeTotalCapacity, total > 0,
                      let avail = v?.volumeAvailableCapacityForImportantUsage else { return }
                if Int64(total) != self.diskTotal { self.diskTotal = Int64(total) }
                // Perubahan < 100 MB nggak usah bikin tampilan gambar ulang.
                if abs(avail - self.diskAvailable) > 100_000_000 || self.diskAvailable == 0 {
                    self.diskAvailable = avail
                }
            }
        }
    }

    // MARK: Jaringan

    private var lastNet: (rx: [String: UInt32], tx: [String: UInt32], at: UInt64)?

    private func pathChanged(_ path: NWPath) {
        let up = path.status == .satisfied
        let wasOnline = online
        linkUp = up
        primaryInterface = path.availableInterfaces.first?.name
        interfaceName = switch path.availableInterfaces.first?.type {
        case .wifi: "Wi-Fi"
        case .wiredEthernet: "Ethernet"
        case .cellular: "Seluler"
        case .loopback, .other, nil: up ? "Jaringan" : "—"
        @unknown default: "Jaringan"
        }
        localIP = up ? Self.ipv4(of: primaryInterface) : nil
        if up {
            probeLatency()
        } else {
            latencyMs = nil
            downBps = 0; upBps = 0
            internetOK = false // pas nyambung lagi, tunggu bukti internet jalan dulu
            if wasOnline { fire(.offline, key: "offline", cooldown: 0) }
        }
    }

    /// Jumlah byte masuk/keluar dari antarmuka fisik (en*), dihitung jadi kecepatan per detik.
    private func sampleNetwork() {
        var rx: [String: UInt32] = [:], tx: [String: UInt32] = [:]
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return }
        defer { freeifaddrs(ifap) }
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = p {
            defer { p = ifa.pointee.ifa_next }
            guard let addr = ifa.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.pointee.ifa_data else { continue }
            let name = String(cString: ifa.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let d = data.assumingMemoryBound(to: if_data.self).pointee
            rx[name] = d.ifi_ibytes
            tx[name] = d.ifi_obytes
        }
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        if let last = lastNet, now > last.at {
            let secs = Double(now - last.at) / 1e9
            // Pengurangan &- aman walau penghitung 32-bit-nya muter balik ke 0.
            let down = rx.reduce(0.0) { $0 + Double($1.value &- (last.rx[$1.key] ?? $1.value)) }
            let up = tx.reduce(0.0) { $0 + Double($1.value &- (last.tx[$1.key] ?? $1.value)) }
            downBps = down / secs
            upBps = up / secs
        }
        lastNet = (rx, tx, now)
    }

    /// Cloudflare dulu; kalau jaringannya ngeblokir 1.1.1.1 (kantor/kampus), server cek koneksi Apple.
    private static let probeTargets: [(host: NWEndpoint.Host, port: NWEndpoint.Port)] =
        [("1.1.1.1", 443), ("captive.apple.com", 80)]
    /// Yang terakhir berhasil, dicoba duluan.
    private var probeTarget = 0

    /// Latensi = waktu buka koneksi TCP. Nggak kirim data apa pun.
    private func probeLatency() {
        guard linkUp, !probing else { return }
        probing = true
        let first = probeTarget, second = 1 - first
        connect(to: first) { [weak self] ms in
            guard ms == nil else { self?.probeDone(ms); return }
            self?.connect(to: second) { ms in
                if ms != nil { self?.probeTarget = second }
                self?.probeDone(ms)
            }
        }
    }

    /// Hasilnya (ms, atau nil kalau gagal / lewat 3 detik) dikabarin sekali di antrean utama.
    private func connect(to index: Int, _ done: @escaping (Int?) -> Void) {
        let target = Self.probeTargets[index]
        let conn = NWConnection(host: target.host, port: target.port, using: .tcp)
        let start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        var finished = false
        let finish: (Int?) -> Void = { ms in
            DispatchQueue.main.async {
                guard !finished else { return }
                finished = true
                conn.stateUpdateHandler = nil // lepas referensi biar koneksinya beneran dibuang
                conn.cancel()
                done(ms)
            }
        }
        conn.stateUpdateHandler = { state in
            switch state {
            case .ready: finish(Int((clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start) / 1_000_000))
            case .failed, .cancelled: finish(nil)
            case .waiting: finish(nil)
            default: break
            }
        }
        conn.start(queue: DispatchQueue.global(qos: .utility))
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { finish(nil) } // batas waktu
    }

    private func probeDone(_ ms: Int?) {
        probing = false
        let wasOnline = online
        latencyMs = ms
        if ms != nil {
            probeFails = 0
            internetOK = true
            if !wasOnline { fire(.backOnline, key: "backOnline", cooldown: 0) }
        } else {
            probeFails += 1
            // Dua kali gagal berturut-turut baru dianggap internet mati (biar nggak salah alarm).
            if probeFails >= 2, internetOK {
                internetOK = false
                if linkUp { fire(.noInternet, key: "offline", cooldown: 0) }
            } else if probeFails == 1, linkUp {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.probeLatency() }
            }
        }
    }

    static func ipv4(of interface: String?) -> String? {
        guard let interface else { return nil }
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return nil }
        defer { freeifaddrs(ifap) }
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = p {
            defer { p = ifa.pointee.ifa_next }
            guard let addr = ifa.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  String(cString: ifa.pointee.ifa_name) == interface else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
        }
        return nil
    }

    // MARK: Peringatan

    private func checkAlerts() {
        // CPU ≥ 90% selama ±20 dtk (2 sampel latar / 10 sampel detail).
        highCPUStreak = cpu >= 0.9 ? highCPUStreak + 1 : 0
        if highCPUStreak >= (detailed ? 10 : 2) {
            highCPUStreak = 0
            fire(.cpuHigh(Int((cpu * 100).rounded())), key: "cpu", cooldown: Self.alertCooldown)
        }
        if pressure == .critical {
            fire(.memoryFull, key: "memory", cooldown: Self.alertCooldown)
        }
        if diskTotal > 0 {
            let gb = Int((Double(diskAvailable) / 1e9).rounded())
            switch Self.diskLevel(available: diskAvailable) {
            case .critical: fire(.diskLow(gb: gb, critical: true), key: "disk-critical", cooldown: 3600)
            case .low: fire(.diskLow(gb: gb, critical: false), key: "disk-low", cooldown: 3600)
            case .ok: break
            }
        }
    }

    private func fire(_ alert: SystemAlert, key: String, cooldown: TimeInterval) {
        if cooldown > 0, let last = lastAlertAt[key], Date().timeIntervalSince(last) < cooldown { return }
        lastAlertAt[key] = Date()
        onAlert?(alert)
    }

    // MARK: Format

    static func bytes(_ b: Double) -> String {
        let units = ["B", "KB", "MB", "GB"]
        var v = b, i = 0
        while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
        let digits = v < 10 && i > 0 ? 1 : 0
        return "\(v.formatted(.number.precision(.fractionLength(digits)).locale(idLocale))) \(units[i])"
    }

    static func gigabytes(_ b: UInt64) -> String {
        (Double(b) / 1_073_741_824).formatted(.number.precision(.fractionLength(1)).locale(idLocale))
    }

    /// Sejak terakhir restart. `systemUptime` nggak dipakai karena berhenti pas Mac sleep.
    static func uptime() -> String {
        var boot = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0 else { return "—" }
        return duration(Int(Date().timeIntervalSince1970) - boot.tv_sec)
    }

    static func duration(_ secs: Int) -> String {
        let s = max(secs, 0)
        let d = s / 86_400, h = (s % 86_400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d)h \(h)j" }
        if h > 0 { return "\(h)j \(m)m" }
        return "\(m)m"
    }
}
