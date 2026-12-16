import Foundation

/// Jadwal sholat dihitung sendiri dari posisi matahari (tanpa internet), cara Kemenag RI:
/// Subuh matahari 20° di bawah ufuk, Isya 18°, Ashar bayangan = 1× tinggi benda,
/// lalu tiap waktu ditambah 2 menit ihtiyat (pengaman) dan dibulatkan ke atas ke menit.
enum PrayerTimes {
    struct Prayer: Equatable, Identifiable {
        let name: String
        let time: Date
        var id: String { name }
    }

    static let names = ["Subuh", "Dzuhur", "Ashar", "Maghrib", "Isya"]
    static let fajrAngle = 20.0
    static let ishaAngle = 18.0
    static let ihtiyatMinutes = 2.0

    /// Lima waktu sholat buat tanggal `date` di koordinat itu, dalam zona waktu `timeZone`.
    static func times(on date: Date, latitude: Double, longitude: Double,
                      timeZone: TimeZone = .current, calendar: Calendar = .current) -> [Prayer] {
        var cal = calendar
        cal.timeZone = timeZone
        let day = cal.startOfDay(for: date)
        let c = cal.dateComponents([.year, .month, .day], from: day)
        let noon = day.addingTimeInterval(12 * 3600)
        let tz = Double(timeZone.secondsFromGMT(for: noon)) / 3600
        // Hari pergantian jam musim (DST): selisih zona tengah malam ≠ siang, jamnya bakal geser 1 jam.
        let base = day.addingTimeInterval(Double(timeZone.secondsFromGMT(for: day)) - tz * 3600)
        let jd = julianDay(year: c.year!, month: c.month!, day: c.day!) - longitude / (15 * 24)

        // Dua putaran: tebakan kasar dulu, lalu dihitung ulang pakai hasilnya biar lebih tepat.
        var t = [5.0, 12.0, 13.0, 18.0, 18.0]
        for _ in 0..<2 {
            let f = t.map { $0 / 24 }
            t = [
                sunAngleTime(fajrAngle, jd: jd, frac: f[0], lat: latitude, ccw: true),
                midDay(jd: jd, frac: f[1]),
                asrTime(jd: jd, frac: f[2], lat: latitude),
                sunAngleTime(0.833, jd: jd, frac: f[3], lat: latitude, ccw: false),
                sunAngleTime(ishaAngle, jd: jd, frac: f[4], lat: latitude, ccw: false),
            ]
        }
        return zip(names, t).compactMap { name, hours in
            guard hours.isFinite else { return nil } // lintang ekstrem: matahari nggak sampai sudut itu
            let local = hours + tz - longitude / 15 + ihtiyatMinutes / 60
            let seconds = (local * 3600 / 60).rounded(.up) * 60
            return Prayer(name: name, time: base.addingTimeInterval(seconds))
        }
    }

    // MARK: Astronomi (rumus standar posisi matahari)

    private static func julianDay(year: Int, month: Int, day: Int) -> Double {
        var y = Double(year), m = Double(month)
        if m <= 2 { y -= 1; m += 12 }
        let a = (y / 100).rounded(.down)
        let b = 2 - a + (a / 4).rounded(.down)
        return (365.25 * (y + 4716)).rounded(.down) + (30.6001 * (m + 1)).rounded(.down) + Double(day) + b - 1524.5
    }

    private static func sunPosition(_ jd: Double) -> (decl: Double, eqt: Double) {
        let d = jd - 2451545.0
        let g = fixAngle(357.529 + 0.98560028 * d)
        let q = fixAngle(280.459 + 0.98564736 * d)
        let l = fixAngle(q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)))
        let e = 23.439 - 0.00000036 * d
        let ra = fixHour(deg(atan2(cos(rad(e)) * sin(rad(l)), cos(rad(l)))) / 15)
        return (deg(asin(sin(rad(e)) * sin(rad(l)))), q / 15 - ra)
    }

    /// Jam (waktu matahari setempat) matahari di titik tertinggi.
    private static func midDay(jd: Double, frac: Double) -> Double {
        fixHour(12 - sunPosition(jd + frac).eqt)
    }

    /// Jam matahari ada di `angle` derajat di bawah ufuk; ccw = sebelum tengah hari.
    private static func sunAngleTime(_ angle: Double, jd: Double, frac: Double, lat: Double, ccw: Bool) -> Double {
        let decl = sunPosition(jd + frac).decl
        let noon = midDay(jd: jd, frac: frac)
        let x = (-sin(rad(angle)) - sin(rad(decl)) * sin(rad(lat))) / (cos(rad(decl)) * cos(rad(lat)))
        guard abs(x) <= 1 else { return .nan }
        let t = deg(acos(x)) / 15
        return noon + (ccw ? -t : t)
    }

    /// Ashar: panjang bayangan = tinggi benda + bayangan saat tengah hari.
    private static func asrTime(jd: Double, frac: Double, lat: Double) -> Double {
        let decl = sunPosition(jd + frac).decl
        let angle = -deg(atan(1 / (1 + tan(rad(abs(lat - decl))))))
        return sunAngleTime(angle, jd: jd, frac: frac, lat: lat, ccw: false)
    }

    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func deg(_ r: Double) -> Double { r * 180 / .pi }
    private static func fixAngle(_ a: Double) -> Double { let r = a.truncatingRemainder(dividingBy: 360); return r < 0 ? r + 360 : r }
    private static func fixHour(_ h: Double) -> Double { let r = h.truncatingRemainder(dividingBy: 24); return r < 0 ? r + 24 : r }
}
