import Foundation
import Testing
@testable import NotchKu

@Suite("Jadwal sholat")
struct PrayerTimesTests {
    let jakarta = TimeZone(identifier: "Asia/Jakarta")!

    private func hm(_ p: PrayerTimes.Prayer, _ tz: TimeZone) -> Int {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let c = cal.dateComponents([.hour, .minute], from: p.time)
        return c.hour! * 60 + c.minute!
    }

    private func day(_ y: Int, _ m: Int, _ d: Int, _ tz: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        return cal.date(from: DateComponents(year: y, month: m, day: d, hour: 9))!
    }

    /// Jakarta 1 Jan 2025, jadwal Kemenag: Subuh 04.19, Dzuhur 11.59, Ashar 15.26, Maghrib 18.15, Isya 19.30.
    @Test func jakartaCocokKemenagSelisihPalingDuaMenit() {
        let t = PrayerTimes.times(on: day(2025, 1, 1, jakarta), latitude: -6.1754, longitude: 106.8272, timeZone: jakarta)
        let expected = [4 * 60 + 19, 11 * 60 + 59, 15 * 60 + 26, 18 * 60 + 15, 19 * 60 + 30]
        #expect(t.map(\.name) == PrayerTimes.names)
        for (p, e) in zip(t, expected) {
            #expect(abs(hm(p, jakarta) - e) <= 2, "\(p.name): \(hm(p, jakarta) / 60).\(hm(p, jakarta) % 60)")
        }
    }

    @Test func urutanBenarDanHariYangSama() {
        let tz = TimeZone(identifier: "Asia/Makassar")!
        let t = PrayerTimes.times(on: day(2025, 7, 15, tz), latitude: -5.1477, longitude: 119.4327, timeZone: tz)
        #expect(t.count == 5)
        #expect(zip(t, t.dropFirst()).allSatisfy { $0.time < $1.time })
    }

    /// New York 8 Mar 2026: jam dimajukan jam 02.00. Dzuhur tetap ±13.07 waktu musim panas, bukan 14.07.
    @Test func hariGantiJamMusimNggakGeserSatuJam() {
        let tz = TimeZone(identifier: "America/New_York")!
        let t = PrayerTimes.times(on: day(2026, 3, 8, tz), latitude: 40.71, longitude: -74.01, timeZone: tz)
        #expect(abs(hm(t[1], tz) - (13 * 60 + 9)) <= 3, "Dzuhur \(hm(t[1], tz) / 60).\(hm(t[1], tz) % 60)")
    }

    @Test func namaKotaCumaKalauMemangDekat() {
        #expect(PrayerLocation.nearestCity(lat: -6.2, lon: 106.8) == "Jakarta")
        #expect(PrayerLocation.nearestCity(lat: 51.5, lon: -0.1) == nil) // London: jangan dikira Banda Aceh
    }

    @Test func lokasiDibulatkanSebelumDisimpan() {
        #expect(PrayerLocation.coarse(-6.175392) == -6.18)
        #expect(PrayerLocation.coarse(106.827153) == 106.83)
    }

    @Test func dibulatkanKeMenitPenuh() {
        let t = PrayerTimes.times(on: day(2025, 3, 10, jakarta), latitude: -6.9175, longitude: 107.6191, timeZone: jakarta)
        #expect(t.allSatisfy { Int($0.time.timeIntervalSince1970) % 60 == 0 })
    }
}

@Suite("Pengingat sholat")
struct PrayerReminderTests {
    let t0 = Date(timeIntervalSince1970: 1_750_000_000)
    var prayers: [PrayerTimes.Prayer] {
        [.init(name: "Ashar", time: t0), .init(name: "Maghrib", time: t0 + 3 * 3600)]
    }

    @Test func sepuluhMenitSebelumLaluPasMasuk() {
        #expect(PrayerReminder.due(in: prayers, now: t0 - 11 * 60, shown: [:]) == nil)
        #expect(PrayerReminder.due(in: prayers, now: t0 - 10 * 60, shown: [:])?.1 == .soon)
        #expect(PrayerReminder.due(in: prayers, now: t0 - 60, shown: [t0: 1]) == nil) // "sebentar lagi" sekali aja
        #expect(PrayerReminder.due(in: prayers, now: t0 + 1, shown: [t0: 1])?.1 == .now)
        #expect(PrayerReminder.due(in: prayers, now: t0 + 1, shown: [t0: 2]) == nil)
    }

    @Test func telatLewatLimaMenitNggakDiingetin() {
        #expect(PrayerReminder.due(in: prayers, now: t0 + 6 * 60, shown: [:]) == nil)
        // Mac bangun pas udah masuk waktu: langsung "masuk waktu", tanpa "sebentar lagi" dulu.
        #expect(PrayerReminder.due(in: prayers, now: t0 + 2 * 60, shown: [:])?.1 == .now)
    }

    @Test func timerBerikutnyaPasDiTitikPengingat() {
        #expect(PrayerReminder.nextFire(in: prayers, now: t0 - 3600) == t0 - 600)
        #expect(PrayerReminder.nextFire(in: prayers, now: t0 - 300) == t0)
        #expect(PrayerReminder.nextFire(in: prayers, now: t0 + 1) == t0 + 3 * 3600 - 600)
    }

    @Test func habisIsyaSubuhPakaiJamBesok() {
        let isya = Date(timeIntervalSince1970: 1_000_000)
        let today: [PrayerTimes.Prayer] = [.init(name: "Subuh", time: isya - 15 * 3600), .init(name: "Isya", time: isya)]
        let besok = PrayerTimes.Prayer(name: "Subuh", time: isya + 9 * 3600)
        let rows = PrayerStyle.rows(today, next: besok)
        #expect(rows.map(\.name) == ["Subuh", "Isya"])
        #expect(rows[0].time == besok.time)
        #expect(prayerCountdown(to: rows[0].time, from: isya + 3600) == "8j")
        #expect(PrayerStyle.rows(today, next: nil) == today)
    }
}
