import Foundation

/// Ngingetin waktu sholat dua kali: 10 menit sebelum, lalu pas masuk waktu.
/// Nggak ngecek tiap menit: satu timer dipasang tepat di pengingat berikutnya.
final class PrayerReminder {
    enum Stage: Int { case soon = 1, now = 2 }

    static let soonMinutes = 10
    /// Selama ini setelah masuk waktu, pengingat "masuk waktu" masih boleh muncul (mis. Mac baru bangun).
    static let nowWindow: TimeInterval = 5 * 60

    /// Balikin false kalau belum bisa ditampilin (notch kebuka, alarm bunyi) → dicoba lagi 30 detik lagi.
    var onRemind: ((PrayerTimes.Prayer, Stage) -> Bool)?
    /// Jadwal dihitung ulang (lokasi/hari berubah) → tampilan di notch ikut diperbarui.
    var onUpdate: (() -> Void)?

    let location: PrayerLocation
    /// Jadwal hari ini (kosong kalau lokasi belum ada).
    private(set) var today: [PrayerTimes.Prayer] = []
    private var tomorrow: [PrayerTimes.Prayer] = []
    private var timer: Timer?
    /// Jam sholat → tahap yang udah ditampilin.
    private var shown: [Date: Int] = [:]

    init(location: PrayerLocation) {
        self.location = location
    }

    /// Pengingat yang harus muncul sekarang (kalau ada).
    static func due(in prayers: [PrayerTimes.Prayer], now: Date, shown: [Date: Int]) -> (PrayerTimes.Prayer, Stage)? {
        for p in prayers {
            let done = shown[p.time] ?? 0
            if now >= p.time, now < p.time + nowWindow, done < Stage.now.rawValue { return (p, .now) }
            if now >= p.time - Double(soonMinutes * 60), now < p.time, done < Stage.soon.rawValue { return (p, .soon) }
        }
        return nil
    }

    /// Sholat berikutnya dari sekarang (lewat Isya → Subuh besok).
    func next(after now: Date = .now) -> PrayerTimes.Prayer? {
        (today + tomorrow).first { $0.time > now }
    }

    /// Kapan pengingat berikutnya jatuh.
    static func nextFire(in prayers: [PrayerTimes.Prayer], now: Date) -> Date? {
        prayers.flatMap { [$0.time - Double(soonMinutes * 60), $0.time] }.filter { $0 > now }.min()
    }

    /// Hitung ulang jadwal & pasang timer lagi. Dipanggil pas nyala, ganti hari, bangun, jam/lokasi berubah.
    func reschedule() {
        timer?.invalidate()
        timer = nil
        defer { onUpdate?() }
        guard let c = location.coordinate else { today = []; tomorrow = []; return }
        let now = Date()
        today = PrayerTimes.times(on: now, latitude: c.lat, longitude: c.lon)
        tomorrow = PrayerTimes.times(on: now.addingTimeInterval(86400), latitude: c.lat, longitude: c.lon)
        let keep = Set((today + tomorrow).map(\.time))
        shown = shown.filter { keep.contains($0.key) }

        if let (p, stage) = Self.due(in: today, now: now, shown: shown) {
            if onRemind?(p, stage) == true {
                shown[p.time] = stage.rawValue
            } else {
                return schedule(at: now.addingTimeInterval(30))
            }
        }
        if let next = Self.nextFire(in: today + tomorrow, now: now) { schedule(at: next) }
    }

    private func schedule(at date: Date) {
        let t = Timer(fire: date.addingTimeInterval(0.5), interval: 0, repeats: false) { [weak self] _ in
            self?.reschedule()
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}
