import Foundation

enum Storage {
    static let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var d = base.appendingPathComponent("NotchKu", isDirectory: true)
        #if DEBUG || NOTCHKU_BENCH
        // Tes otomatis pakai folder sementara, biar data asli nggak kesentuh.
        if let override = ProcessInfo.processInfo.environment["NOTCHKU_DATA_DIR"] {
            d = URL(fileURLWithPath: override, isDirectory: true)
        } else if isRunningTests {
            // Jaring pengaman: tes yang nyentuh data sebelum folder tesnya disiapin tetap nggak
            // boleh nulis ke data asli (pernah kejadian: daftar Shelf asli ketimpa).
            d = FileManager.default.temporaryDirectory
                .appendingPathComponent("NotchKuTests-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
        }
        #endif
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        // Isinya bisa sensitif (riwayat clipboard): cuma akun ini yang boleh baca.
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: d.path)
        // Rapikan izin file lama (dibuat versi sebelumnya dengan izin terbuka).
        for f in (try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? [] {
            let path = d.appendingPathComponent(f).path
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: path, isDirectory: &isDir)
            try? FileManager.default.setAttributes([.posixPermissions: isDir.boolValue ? 0o700 : 0o600],
                                                   ofItemAtPath: path)
        }
        return d
    }()

    #if DEBUG || NOTCHKU_BENCH
    /// Lagi dijalanin `swift test` (bundle .xctest), bukan app beneran.
    static var isRunningTests: Bool {
        NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.arguments.contains { $0.hasSuffix(".xctest") || $0.contains(".xctest/") }
    }
    #endif

    /// Semua tulis-ke-disk jalan di antrean sendiri, jadi UI nggak pernah nunggu disk.
    private static let queue = DispatchQueue(label: "notchku.storage", qos: .utility)
    /// Penulisan yang ditunda per file (cuma diakses dari `queue`).
    private static var pending: [String: () -> Void] = [:]

    static func load<T: Decodable>(_ name: String, as: T.Type) -> T? {
        let url = dir.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            backup(name, move: true)
            return nil
        }
    }

    /// Baca daftar; satu item rusak nggak bikin seluruh daftar ilang.
    /// Item yang rusak dibuang, tapi file aslinya dicadangkan dulu.
    static func loadList<T: Decodable>(_ name: String, of: T.Type) -> [T] {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(name)) else { return [] }
        guard let all = try? JSONDecoder().decode([Lossy<T>].self, from: data) else {
            backup(name, move: true)
            return []
        }
        let good = all.compactMap(\.value)
        if good.count < all.count { backup(name, move: false) }
        return good
    }

    /// Cadangkan file yang (sebagian) rusak jadi `nama.rusak-<waktu>`.
    private static func backup(_ name: String, move: Bool) {
        let url = dir.appendingPathComponent(name)
        let dest = dir.appendingPathComponent("\(name).rusak-\(Int(Date().timeIntervalSince1970))")
        if move { try? FileManager.default.moveItem(at: url, to: dest) }
        else { try? FileManager.default.copyItem(at: url, to: dest) }
        NSLog("NotchKu: %@ rusak, dicadangkan ke %@", name, dest.lastPathComponent)
    }

    /// Bungkus decode yang nggak pernah gagal (nilainya nil kalau rusak).
    private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }

    /// Simpan dengan jeda singkat: perubahan beruntun (mis. ngetik, copy cepat) digabung jadi satu tulis.
    /// `sensitive` = jangan ikut ke backup Time Machine/iCloud (riwayat clipboard).
    static func save<T: Encodable>(_ value: T, to name: String, sensitive: Bool = false) {
        queue.async {
            let isFirst = pending[name] == nil
            pending[name] = { write(value, to: name, sensitive: sensitive) }
            if isFirst {
                queue.asyncAfter(deadline: .now() + 0.4) { pending.removeValue(forKey: name)?() }
            }
        }
    }

    /// Tulis semua yang masih tertunda sekarang juga (dipanggil pas app ditutup).
    static func flush() {
        queue.sync {
            let jobs = pending.values
            pending.removeAll()
            jobs.forEach { $0() }
        }
    }

    private static func write<T: Encodable>(_ value: T, to name: String, sensitive: Bool) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        writeData(data, to: dir.appendingPathComponent(name), sensitive: sensitive)
    }

    static func writeData(_ data: Data, to url: URL, sensitive: Bool) {
        do {
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            if sensitive {
                var u = url
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try u.setResourceValues(values)
            }
        } catch {
            NSLog("NotchKu: gagal menyimpan %@: %@", url.lastPathComponent, error.localizedDescription)
        }
    }
}
