import Foundation
import Testing
@testable import NotchKu

@Suite("Alarm")
struct AlarmTests {
    init() { _ = TestEnv.dataDir }

    let cal = Calendar.current
    func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ m: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: m))!
    }

    /// Nunda alarm kedua pas yang pertama masih ditunda: dua-duanya harus tetap bunyi lagi.
    @Test func duaAlarmDitundaDigabung() {
        let a = AlarmRing(alarmIDs: [UUID()], time: "07.00", label: "Subuh", sound: .glass)
        let b = AlarmRing(alarmIDs: [UUID()], time: "07.03", label: "Kuliah", sound: .ping)
        let m = a.merged(with: b)
        #expect(m.alarmIDs == a.alarmIDs + b.alarmIDs)
        #expect(m.label == "Subuh · Kuliah")
    }

    @Test func senJumLewatiAkhirPekan() {
        let a = Alarm(hour: 7, minute: 0, days: [2, 3, 4, 5, 6])
        // Jumat 4 Des 2026 jam 08.00 → Senin 7 Des 07.00
        #expect(a.nextFire(after: date(2026, 12, 4, 8, 0)) == date(2026, 12, 7, 7, 0))
        // Jumat 06.59 → masih hari itu
        #expect(a.nextFire(after: date(2026, 12, 4, 6, 59)) == date(2026, 12, 4, 7, 0))
        #expect(a.daysText == "Sen–Jum")
    }

    @Test func akhirPekanDanTeksHari() {
        let a = Alarm(hour: 9, minute: 30, days: [1, 7])
        #expect(a.nextFire(after: date(2026, 12, 2, 12, 0)) == date(2026, 12, 5, 9, 30))
        #expect(a.daysText == "Sab, Min")
        #expect(Alarm(hour: 1, minute: 0, days: [4, 6]).daysText == "Rab, Jum")
        #expect(Alarm(hour: 1, minute: 0, days: Set(1...7)).daysText == "Tiap hari")
    }

    @Test func alarmMatiNggakDijadwal() {
        var a = Alarm(hour: 7, minute: 0, days: [2])
        a.enabled = false
        #expect(a.nextFire(after: .now) == nil)
    }

    @Test func alarmSekaliCumaMasaDepan() {
        var a = Alarm(hour: 7, minute: 0)
        a.once = Date().addingTimeInterval(-60)
        #expect(a.nextFire(after: .now) == nil)
        a.once = Date().addingTimeInterval(60)
        #expect(a.nextFire(after: .now) == a.once)
    }

    @Test func nextOccurrenceSelaluDiDepan() {
        let now = Date()
        let c = cal.dateComponents([.hour, .minute], from: now)
        let fire = Alarm.nextOccurrence(hour: c.hour!, minute: c.minute!, from: now)
        #expect(fire > now)
        #expect(fire.timeIntervalSince(now) <= 24 * 3600)
    }

    @Test func decodeLonggarBuatDataLama() throws {
        // Bunyi yang nggak dikenal, jam di luar batas, field hilang → tetap kebaca.
        let json = #"{"hour": 27, "minute": -5, "sound": "Gong", "days": [2, 9]}"#
        let a = try JSONDecoder().decode(Alarm.self, from: Data(json.utf8))
        #expect(a.hour == 23)
        #expect(a.minute == 0)
        #expect(a.sound == .glass)
        #expect(a.days == [2])
        #expect(a.enabled)
        #expect(a.label.isEmpty)
    }
}
