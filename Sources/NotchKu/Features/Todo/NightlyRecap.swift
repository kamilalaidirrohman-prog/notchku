import Foundation

/// Rekap to-do sekali tiap malam jam 22.00: masih ada yang belum → sayap "N belum";
/// semua beres → kartu perayaan. Kalau Mac lagi sleep jam 22.00, muncul begitu nyala lagi
/// (asal belum lewat tengah malam).
final class NightlyRecap {
    enum Outcome: Equatable {
        case none           // hari ini nggak ada tugas
        case left(Int)      // jumlah yang belum dicentang
        case allDone(Int)   // jumlah tugas hari ini (semua beres)
    }

    static let hour = 22
    private static let shownKey = "nightlyRecapShownDay"

    /// Dipanggil pas waktunya rekap.
    var onFire: (() -> Void)?

    private var timer: Timer?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Tentuin hasil rekap dari daftar tugas hari ini (termasuk tugas telat yang kebawa).
    static func outcome(for today: [TodoItem]) -> Outcome {
        if today.isEmpty { return .none }
        let left = today.filter { !$0.done }.count
        return left > 0 ? .left(left) : .allDone(today.count)
    }

    /// Jam 22.00 berikutnya setelah `now`.
    static func nextFire(after now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now)!
        return today > now ? today : calendar.date(byAdding: .day, value: 1, to: today)!
    }

    /// Lagi di jendela rekap (22.00–23.59) dan belum ditampilin hari ini?
    func isDue(now: Date = .now, calendar: Calendar = .current) -> Bool {
        let start = calendar.date(bySettingHour: Self.hour, minute: 0, second: 0, of: now)!
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        return now >= start && now < midnight && defaults.string(forKey: Self.shownKey) != Self.dayKey(now, calendar)
    }

    /// Cek sekarang (dipanggil timer, pas app nyala, dan abis bangun dari sleep), lalu jadwalin lagi.
    func check(now: Date = .now) {
        if isDue(now: now) {
            defaults.set(Self.dayKey(now, .current), forKey: Self.shownKey)
            onFire?()
        }
        schedule(after: now)
    }

    private func schedule(after now: Date) {
        timer?.invalidate()
        timer = .once(at: Self.nextFire(after: now), tolerance: 5) { [weak self] _ in self?.check() }
    }

    static func dayKey(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
