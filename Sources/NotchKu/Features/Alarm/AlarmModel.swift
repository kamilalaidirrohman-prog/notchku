import AppKit

struct Alarm: Identifiable, Codable, Equatable {
    var id = UUID()
    var hour: Int
    var minute: Int
    var label: String = ""
    /// Hari ulang, pakai nomor `Calendar.weekday` (1 = Minggu … 7 = Sabtu). Kosong = sekali aja.
    var days: Set<Int> = []
    var enabled = true
    var sound: AlarmSound = .glass
    /// Waktu bunyi buat alarm sekali.
    var once: Date?
    /// Alarm cepat (+10m dst.): dihapus otomatis setelah selesai.
    var ephemeral = false

    var isRepeating: Bool { !days.isEmpty }

    var timeText: String { String(format: "%02d.%02d", hour, minute) }

    var displayLabel: String { label.isEmpty ? "Alarm" : label }

    /// Teks hari: "Tiap hari", "Sen–Jum", "Sab, Min", atau "Sekali".
    var daysText: String {
        if days.isEmpty {
            guard let once else { return "Sekali" }
            if Calendar.current.isDateInToday(once) { return "Sekali, hari ini" }
            if Calendar.current.isDateInTomorrow(once) { return "Sekali, besok" }
            return "Sekali"
        }
        if days.count == 7 { return "Tiap hari" }
        if days == [2, 3, 4, 5, 6] { return "Sen–Jum" }
        if days == [1, 7] { return "Sab, Min" }
        return Self.weekOrder.filter(days.contains).map { Self.shortNames[$0]! }.joined(separator: ", ")
    }

    /// Urutan Senin dulu.
    static let weekOrder = [2, 3, 4, 5, 6, 7, 1]
    static let shortNames = [1: "Min", 2: "Sen", 3: "Sel", 4: "Rab", 5: "Kam", 6: "Jum", 7: "Sab"]
    static let letters = [1: "M", 2: "S", 3: "S", 4: "R", 5: "K", 6: "J", 7: "S"]

    /// Waktu bunyi berikutnya setelah `date`.
    func nextFire(after date: Date) -> Date? {
        guard enabled else { return nil }
        if days.isEmpty { return once.flatMap { $0 > date ? $0 : nil } }
        let cal = Calendar.current
        let today = cal.startOfDay(for: date)
        for offset in 0...7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  days.contains(cal.component(.weekday, from: day)),
                  let fire = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fire > date else { continue }
            return fire
        }
        return nil
    }

    /// Jam:menit berikutnya dari sekarang (buat alarm sekali).
    static func nextOccurrence(hour: Int, minute: Int, from now: Date = .now) -> Date {
        let cal = Calendar.current
        let todayFire = cal.date(bySettingHour: hour, minute: minute, second: 0, of: now)!
        return todayFire > now ? todayFire : cal.date(byAdding: .day, value: 1, to: todayFire)!
    }
}

extension Alarm {
    /// Decode longgar: field yang hilang/aneh (mis. bunyi yang udah nggak ada) diisi bawaan,
    /// jadi update NotchKu nggak pernah bikin alarm lama ilang.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        hour = min(max(try c.decode(Int.self, forKey: .hour), 0), 23)
        minute = min(max(try c.decode(Int.self, forKey: .minute), 0), 59)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        days = (try c.decodeIfPresent(Set<Int>.self, forKey: .days) ?? []).filter { (1...7).contains($0) }
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        sound = (try? c.decodeIfPresent(AlarmSound.self, forKey: .sound)) ?? .glass
        once = try c.decodeIfPresent(Date.self, forKey: .once)
        ephemeral = try c.decodeIfPresent(Bool.self, forKey: .ephemeral) ?? false
    }
}

enum AlarmSound: String, Codable, CaseIterable {
    case glass = "Glass", hero = "Hero", ping = "Ping", purr = "Purr", submarine = "Submarine", sosumi = "Sosumi"

    var title: String {
        switch self {
        case .purr: "Lembut"
        case .glass: "Denting"
        case .ping: "Ceria"
        case .submarine: "Dalam"
        case .hero: "Heroik"
        case .sosumi: "Kencang"
        }
    }

    func make() -> NSSound? { NSSound(named: NSSound.Name(rawValue)) }
}

/// Alarm yang lagi bunyi (bisa gabungan kalau beberapa alarm barengan).
struct AlarmRing: Equatable {
    var alarmIDs: [UUID]
    var time: String
    var label: String
    var sound: AlarmSound

    func merged(with other: AlarmRing) -> AlarmRing {
        var m = self
        m.alarmIDs += other.alarmIDs
        m.label += " · " + other.label
        return m
    }
}
