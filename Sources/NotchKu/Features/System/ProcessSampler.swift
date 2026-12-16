import Foundation
import Darwin

struct TopProcess: Equatable {
    let name: String
    let percent: Double  // per core, kayak Activity Monitor (bisa > 100%)
}

/// Nyari proses yang paling banyak makan CPU dengan ngebandingin waktu CPU tiap proses
/// antara dua sampel. Helper (mis. "Chrome Helper") digabung ke app induknya.
final class ProcessSampler {
    private var lastProc: [pid_t: UInt64] = [:]   // pid → total waktu CPU (ns)
    private var lastProcAt: UInt64 = 0
    /// pid → nama app yang udah jadi (dihitung sekali per proses, bukan tiap sampel).
    private var nameCache: [pid_t: String] = [:]
    private lazy var timebase: mach_timebase_info_data_t = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return tb
    }()

    /// Mulai dari nol (mis. halaman Sistem baru dibuka lagi).
    func reset() {
        lastProc = [:]
        lastProcAt = 0
    }

    enum Result {
        case notReady            // sampel pertama, belum ada pembanding
        case top(TopProcess?)    // nil = nggak ada proses yang lagi sibuk
    }

    func sample() -> Result {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return .notReady }
        var pids = [pid_t](repeating: 0, count: Int(count) + 32)
        let n = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard n > 0 else { return .notReady }

        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let elapsed = lastProcAt > 0 ? Double(now - lastProcAt) : 0
        var current: [pid_t: UInt64] = [:]
        var perApp: [String: Double] = [:]
        let myPid = getpid()

        for pid in pids.prefix(Int(n)) where pid > 0 && pid != myPid {
            var info = rusage_info_v2()
            let ok = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
                }
            }
            guard ok == 0 else { continue } // proses sistem/akun lain: dilewati
            let machTime = info.ri_user_time + info.ri_system_time
            let ns = machTime * UInt64(timebase.numer) / UInt64(max(timebase.denom, 1))
            current[pid] = ns
            if elapsed > 0, let prev = lastProc[pid], ns > prev {
                perApp[appName(for: pid), default: 0] += Double(ns - prev) / elapsed
            }
        }
        // Buang cache nama dari proses yang udah mati.
        nameCache = nameCache.filter { current[$0.key] != nil }
        lastProc = current
        lastProcAt = now
        guard elapsed > 0 else { return .notReady }
        guard let top = perApp.max(by: { $0.value < $1.value }), top.value >= 0.01 else { return .top(nil) }
        return .top(TopProcess(name: top.key, percent: top.value * 100))
    }

    /// Nama app pemilik proses; helper (mis. "Chrome Helper") digabung ke app induknya.
    private func appName(for pid: pid_t) -> String {
        if let cached = nameCache[pid] { return cached }
        var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let path = proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : ""
        let name = Self.displayName(path: path, pid: pid)
        nameCache[pid] = name
        return name
    }

    private static func displayName(path: String, pid: pid_t) -> String {
        if let range = path.range(of: ".app/"), !path.hasPrefix("/System/") {
            return (String(path[..<range.lowerBound]) as NSString).lastPathComponent
        }
        if path.isEmpty { return "pid \(pid)" }
        let name = (path as NSString).lastPathComponent
        // Layanan bawaan macOS (mis. "deleted", "mds") dikasih tanda biar nggak dikira app.
        let system = ["/System/", "/usr/", "/sbin/", "/bin/", "/Library/Apple/"].contains { path.hasPrefix($0) }
        return system ? "\(name) (sistem)" : name
    }

}
