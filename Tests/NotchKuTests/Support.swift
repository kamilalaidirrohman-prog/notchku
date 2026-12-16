import Foundation

/// Semua tes nyimpen data di folder sementara, bukan di data asli NotchKu.
/// Harus diset sebelum `Storage.dir` pertama kali dipakai.
enum TestEnv {
    static let dataDir: URL = {
        let d = FileManager.default.temporaryDirectory
            .appendingPathComponent("NotchKuTests-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        setenv("NOTCHKU_DATA_DIR", d.path, 1)
        return d
    }()

    /// Folder kosong baru buat file tes (PDF, gambar).
    static func scratch(_ name: String = UUID().uuidString) -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("NotchKuTests-files/\(name)", isDirectory: true)
        try? FileManager.default.removeItem(at: d)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
}
