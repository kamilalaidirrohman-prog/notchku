import AppKit

final class AlarmStore: ObservableObject {
    @Published private(set) var alarms: [Alarm] {
        didSet { Storage.save(alarms, to: "alarms.json") }
    }
    @Published private(set) var ringing: AlarmRing?
    /// Lagi ditunda: kapan bunyi lagi.
    @Published private(set) var snoozedUntil: Date?
    /// Alarm terakhir yang kelewat (Mac lagi sleep) — ditampilin sampai ditutup.
    @Published var missed: (time: String, label: String)? = nil

    var onRing: (() -> Void)?
    var onStop: (() -> Void)?
    var onMissed: ((String) -> Void)?
    var onSnooze: ((Date) -> Void)?
    var onSnoozeCancelled: (() -> Void)?

    static let snoozeMinutes = 5
    /// Telat lebih dari ini (mis. Mac abis sleep) = dianggap kelewat, nggak dibunyiin.
    private static let lateTolerance: TimeInterval = 90
    private static let autoStopAfter: TimeInterval = 5 * 60

    private var timer: Timer?
    /// Jadwal bunyi per alarm yang lagi ditunggu (di memori, biar keliatan kalau telat karena sleep).
    private var scheduled: [UUID: Date] = [:]
    private var snoozedRing: AlarmRing?
    private var sound: NSSound?
    private var volumeTimer: Timer?
    private var autoStop: DispatchWorkItem?

    init() {
        alarms = Storage.loadList("alarms.json", of: Alarm.self)
        expireStaleOneShots()
        reschedule()
    }

    /// Alarm sekali yang waktunya udah lewat pas NotchKu nggak jalan (Mac mati/restart):
    /// dimatiin, dan kalau baru lewat (< 12 jam) dikabarin sebagai kelewat.
    private func expireStaleOneShots() {
        let now = Date()
        var changed = false
        for a in alarms where a.enabled && !a.isRepeating {
            guard let once = a.once, once <= now else { continue }
            if now.timeIntervalSince(once) < 12 * 3600 { missed = (a.timeText, a.displayLabel) }
            finishOccurrence(of: a)
            changed = true
        }
        if changed { NSLog("NotchKu: alarm sekali yang udah lewat dirapikan") }
    }

    // MARK: Ubah daftar

    func add(_ alarm: Alarm) {
        var a = alarm
        if !a.isRepeating { a.once = Alarm.nextOccurrence(hour: a.hour, minute: a.minute) }
        alarms.append(a)
        sortAlarms()
        reschedule()
    }

    func update(_ alarm: Alarm) {
        guard let i = alarms.firstIndex(where: { $0.id == alarm.id }) else { return }
        scheduled[alarm.id] = nil // jadwal lama nggak berlaku lagi
        var a = alarm
        a.enabled = true
        a.once = a.isRepeating ? nil : Alarm.nextOccurrence(hour: a.hour, minute: a.minute)
        alarms[i] = a
        sortAlarms()
        reschedule()
    }

    /// Alarm cepat: bunyi `minutes` menit dari sekarang.
    func addQuick(minutes: Int) {
        let fire = Date().addingTimeInterval(TimeInterval(minutes * 60))
        let c = Calendar.current.dateComponents([.hour, .minute], from: fire)
        let label = minutes >= 60 ? "\(minutes / 60) jam lagi" : "\(minutes) menit lagi"
        var a = Alarm(hour: c.hour ?? 0, minute: c.minute ?? 0, label: "Pengingat · \(label)")
        a.once = fire
        a.ephemeral = true
        alarms.append(a)
        sortAlarms()
        reschedule()
    }

    func setEnabled(_ alarm: Alarm, _ on: Bool) {
        guard let i = alarms.firstIndex(where: { $0.id == alarm.id }) else { return }
        scheduled[alarm.id] = nil
        alarms[i].enabled = on
        if on && !alarms[i].isRepeating {
            alarms[i].once = Alarm.nextOccurrence(hour: alarms[i].hour, minute: alarms[i].minute)
        }
        reschedule()
    }

    func remove(_ alarm: Alarm) {
        scheduled[alarm.id] = nil
        alarms.removeAll { $0.id == alarm.id }
        reschedule()
    }

    private func sortAlarms() {
        alarms.sort { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
    }

    // MARK: Jadwal

    /// Alarm terdekat yang bakal bunyi (buat header).
    var nextFireDate: Date? {
        let dates = alarms.compactMap { $0.nextFire(after: .now) } + [snoozedUntil].compactMap { $0 }
        return dates.min()
    }

    /// Hitung ulang semua jadwal & pasang satu timer ke yang paling dekat.
    func reschedule() {
        let now = Date()
        for a in alarms {
            // Jadwal lama yang belum lewat dipertahankan (biar yang telat karena sleep tetap ketahuan).
            if let s = scheduled[a.id], s <= now, a.enabled { continue }
            scheduled[a.id] = a.nextFire(after: now)
        }
        scheduled = scheduled.filter { id, _ in alarms.contains { $0.id == id && $0.enabled } }
        armTimer()
    }

    private func armTimer() {
        timer?.invalidate()
        let dates = scheduled.values.compactMap { $0 } + [snoozedUntil].compactMap { $0 }
        guard let next = dates.min() else { timer = nil; return }
        timer = .once(at: max(next, Date().addingTimeInterval(0.05)), tolerance: 0.2) { [weak self] _ in self?.check() }
    }

    /// Cek apa ada yang waktunya bunyi (dipanggil timer, abis bangun dari sleep, atau jam sistem berubah).
    func check() {
        let now = Date()
        var due: [Alarm] = []
        var late: [Alarm] = []
        for a in alarms {
            guard let fire = scheduled[a.id] ?? nil, fire <= now else { continue }
            if now.timeIntervalSince(fire) <= Self.lateTolerance { due.append(a) } else { late.append(a) }
            scheduled[a.id] = nil
            finishOccurrence(of: a)
        }
        if let until = snoozedUntil, until <= now {
            snoozedUntil = nil
            if let r = snoozedRing { ring(r); snoozedRing = nil }
        }
        if let a = late.last {
            missed = (a.timeText, a.displayLabel)
            onMissed?(a.timeText)
        }
        if !due.isEmpty {
            let first = due[0]
            let labels = due.map(\.displayLabel)
            ring(AlarmRing(alarmIDs: due.map(\.id), time: first.timeText,
                           label: labels.joined(separator: " · "), sound: first.sound))
        }
        reschedule()
    }

    /// Alarm sekali: matiin (atau hapus kalau alarm cepat). Alarm ulang: jadwal berikutnya otomatis.
    private func finishOccurrence(of a: Alarm) {
        guard !a.isRepeating, let i = alarms.firstIndex(where: { $0.id == a.id }) else { return }
        if a.ephemeral { alarms.remove(at: i) } else { alarms[i].enabled = false }
    }

    // MARK: Bunyi

    private func ring(_ r: AlarmRing) {
        if let current = ringing {
            ringing = current.merged(with: r) // udah ada yang bunyi: gabungin aja labelnya
            return
        }
        ringing = r
        startSound(r.sound)
        onRing?()
        autoStop?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let r = self.ringing else { return }
            self.missed = (r.time, r.label)
            self.stop()
        }
        autoStop = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.autoStopAfter, execute: work)
    }

    /// Bunyi diulang, volume naik pelan dari 15% ke 100% dalam ±20 dtk.
    private func startSound(_ s: AlarmSound) {
        stopSound()
        guard let snd = s.make() else { NSSound.beep(); return }
        snd.loops = true
        snd.volume = 0.15
        snd.play()
        sound = snd
        volumeTimer = .every(1) { [weak self] t in
            guard let snd = self?.sound else { t.invalidate(); return }
            snd.volume = min(1, snd.volume + 0.045)
            if snd.volume >= 1 { t.invalidate() }
        }
    }

    private func stopSound() {
        volumeTimer?.invalidate()
        volumeTimer = nil
        sound?.stop()
        sound = nil
    }

    func stop() {
        autoStop?.cancel()
        stopSound()
        ringing = nil
        onStop?()
    }

    func snooze() {
        guard let r = ringing else { return }
        let until = Date().addingTimeInterval(TimeInterval(Self.snoozeMinutes * 60))
        // Masih ada alarm lain yang ditunda: digabung, jangan ketimpa (dulu yang pertama ilang).
        snoozedRing = snoozedRing?.merged(with: r) ?? r
        snoozedUntil = until
        autoStop?.cancel()
        stopSound()
        ringing = nil
        armTimer()
        onStop?()
        onSnooze?(until)
    }

    func cancelSnooze() {
        snoozedUntil = nil
        snoozedRing = nil
        armTimer()
        onSnoozeCancelled?()
    }

    #if DEBUG || NOTCHKU_BENCH
    /// Tes: langsung ke keadaan "lagi ditunda" tanpa bunyi.
    func debugSnooze(for secs: Double) {
        snoozedRing = AlarmRing(alarmIDs: [], time: "07.00", label: "Tes", sound: .glass)
        let until = Date().addingTimeInterval(secs)
        snoozedUntil = until
        armTimer()
        onSnooze?(until)
    }

    /// Tes: alarm sekali yang bunyi `secs` detik lagi; opsional otomatis ditunda.
    func debugRing(in secs: Double, snoozeAfter: Double?) {
        let fire = Date().addingTimeInterval(secs)
        let c = Calendar.current.dateComponents([.hour, .minute], from: fire)
        var a = Alarm(hour: c.hour ?? 0, minute: c.minute ?? 0, label: "Tes alarm NotchKu")
        a.once = fire
        a.ephemeral = true
        alarms.append(a)
        reschedule()
        if let snoozeAfter {
            DispatchQueue.main.asyncAfter(deadline: .now() + secs + snoozeAfter) { [weak self] in self?.snooze() }
        }
    }
    #endif

    /// Dengerin contoh bunyi sebentar.
    private var preview: NSSound?
    func preview(_ s: AlarmSound) {
        preview?.stop()
        preview = s.make()
        preview?.volume = 0.6
        preview?.play()
    }
}
