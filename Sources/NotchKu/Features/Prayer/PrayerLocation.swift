import Foundation
import CoreLocation

/// Lokasi buat ngitung jadwal sholat. Default otomatis dari Lokasi macOS; kalau izinnya ditolak
/// atau lu mau, bisa pilih kota dari menu. Yang disimpan cuma koordinat terakhir (di Mac ini).
final class PrayerLocation: NSObject, CLLocationManagerDelegate {
    struct City { let name: String; let lat: Double; let lon: Double }

    static let cities: [City] = [
        City(name: "Banda Aceh", lat: 5.5483, lon: 95.3238), City(name: "Medan", lat: 3.5952, lon: 98.6722),
        City(name: "Padang", lat: -0.9471, lon: 100.4172), City(name: "Pekanbaru", lat: 0.5071, lon: 101.4478),
        City(name: "Palembang", lat: -2.9761, lon: 104.7754), City(name: "Bandar Lampung", lat: -5.3971, lon: 105.2668),
        City(name: "Jakarta", lat: -6.1754, lon: 106.8272), City(name: "Bogor", lat: -6.5971, lon: 106.8060),
        City(name: "Depok", lat: -6.4025, lon: 106.7942), City(name: "Tangerang", lat: -6.1783, lon: 106.6319),
        City(name: "Bekasi", lat: -6.2383, lon: 106.9756), City(name: "Bandung", lat: -6.9175, lon: 107.6191),
        City(name: "Cirebon", lat: -6.7320, lon: 108.5523), City(name: "Semarang", lat: -6.9667, lon: 110.4167),
        City(name: "Yogyakarta", lat: -7.7956, lon: 110.3695), City(name: "Solo", lat: -7.5755, lon: 110.8243),
        City(name: "Surabaya", lat: -7.2575, lon: 112.7521), City(name: "Malang", lat: -7.9666, lon: 112.6326),
        City(name: "Denpasar", lat: -8.6705, lon: 115.2126), City(name: "Mataram", lat: -8.5833, lon: 116.1167),
        City(name: "Kupang", lat: -10.1772, lon: 123.6070), City(name: "Pontianak", lat: -0.0263, lon: 109.3425),
        City(name: "Banjarmasin", lat: -3.3186, lon: 114.5944), City(name: "Balikpapan", lat: -1.2379, lon: 116.8529),
        City(name: "Samarinda", lat: -0.5022, lon: 117.1536), City(name: "Makassar", lat: -5.1477, lon: 119.4327),
        City(name: "Manado", lat: 1.4748, lon: 124.8421), City(name: "Ambon", lat: -3.6954, lon: 128.1814),
        City(name: "Jayapura", lat: -2.5337, lon: 140.7181),
    ]

    /// Lokasi berubah (pertama kebaca, pindah kota, ganti pilihan) → jadwal dihitung ulang.
    var onChange: (() -> Void)?

    private let manager = CLLocationManager()
    private let d = UserDefaults.standard
    private var lastFix = Date.distantPast

    /// Pilihan "Matikan jadwal sholat": nggak ada jadwal, pengingat, atau baca lokasi.
    static let off = "off"

    /// "auto", "off", atau nama kota pilihan.
    private(set) var mode: String {
        get { d.string(forKey: "prayerMode") ?? "auto" }
        set { d.set(newValue, forKey: "prayerMode") }
    }

    var coordinate: (lat: Double, lon: Double)? {
        if isOff { return nil }
        if let city = Self.cities.first(where: { $0.name == mode }) { return (city.lat, city.lon) }
        guard d.object(forKey: "prayerLat") != nil else { return nil }
        return (d.double(forKey: "prayerLat"), d.double(forKey: "prayerLon"))
    }

    /// Nama kota buat ditampilin: pilihan lu, atau kota terdekat dari lokasi otomatis
    /// (di luar jangkauan daftar kota, mis. luar negeri: "Lokasi Mac").
    var placeName: String? {
        guard let c = coordinate else { return nil }
        return Self.nearestCity(lat: c.lat, lon: c.lon) ?? "Lokasi Mac"
    }

    var isAuto: Bool { mode == "auto" }
    var isOff: Bool { mode == Self.off }
    var denied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer // cukup buat jadwal sholat
    }

    /// Kota terdekat dalam radius ~3° (330 km); lebih jauh dari itu namanya bakal nyasar.
    static func nearestCity(lat: Double, lon: Double) -> String? {
        cities.map { ($0.name, dist($0, lat, lon)) }.min { $0.1 < $1.1 }.flatMap { $0.1 < 9 ? $0.0 : nil }
    }

    /// Dibulatkan ke 0,01° (~1 km) sebelum disimpan: cukup buat jadwal sholat, nggak nunjuk alamat rumah.
    static func coarse(_ degrees: Double) -> Double { (degrees * 100).rounded() / 100 }

    private static func dist(_ c: City, _ lat: Double, _ lon: Double) -> Double {
        let dl = c.lat - lat, dn = (c.lon - lon) * cos(lat * .pi / 180)
        return dl * dl + dn * dn
    }

    /// Minta lokasi kalau mode otomatis & catatannya udah lebih dari 3 jam (dipanggil pas nyala & bangun).
    func refresh() {
        guard isAuto, Date().timeIntervalSince(lastFix) > 3 * 3600 else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorized, .authorizedAlways: manager.requestLocation()
        default: break
        }
    }

    func choose(_ newMode: String) {
        mode = newMode
        if isAuto { lastFix = .distantPast; refresh() }
        onChange?()
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        if isAuto, m.authorizationStatus == .authorized || m.authorizationStatus == .authorizedAlways {
            m.requestLocation()
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        lastFix = Date()
        let old = coordinate
        d.set(Self.coarse(c.latitude), forKey: "prayerLat")
        d.set(Self.coarse(c.longitude), forKey: "prayerLon")
        // Geser < ~2 km nggak ngubah jadwal; nggak usah ngitung ulang.
        if let old, abs(old.lat - c.latitude) < 0.02, abs(old.lon - c.longitude) < 0.02 { return }
        if isAuto { onChange?() }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        // Gagal sesaat (mis. Wi-Fi mati): pakai lokasi terakhir, coba lagi di refresh berikutnya.
    }
}
