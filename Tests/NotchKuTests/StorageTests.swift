import Foundation
import Testing
@testable import NotchKu

@Suite("Penyimpanan", .serialized)
struct StorageTests {
    init() { _ = TestEnv.dataDir }

    @Test func jaringPengamanTesAktif() {
        // Kalaupun ada tes yang nyentuh data sebelum folder tesnya disiapin, tetap nggak ke data asli.
        #expect(Storage.isRunningTests)
    }

    @Test func pakaiFolderTesBukanDataAsli() {
        #expect(Storage.dir.path == TestEnv.dataDir.path)
        #expect(!Storage.dir.path.contains("Application Support"))
    }

    @Test func satuItemRusakNggakNgilanginSemua() throws {
        let name = "lossy-\(UUID().uuidString).json"
        let json = #"[{"title":"oke","id":"\#(UUID().uuidString)","done":false,"created":0},{"rusak":true}]"#
        try Data(json.utf8).write(to: Storage.dir.appendingPathComponent(name))
        let items = Storage.loadList(name, of: TodoItem.self)
        #expect(items.map(\.title) == ["oke"])
        let files = try FileManager.default.contentsOfDirectory(atPath: Storage.dir.path)
        #expect(files.contains { $0.hasPrefix("\(name).rusak-") }, "file aslinya harus dicadangkan")
    }

    @Test func fileRusakTotalDicadangkan() throws {
        let name = "rusak-\(UUID().uuidString).json"
        try Data("bukan json".utf8).write(to: Storage.dir.appendingPathComponent(name))
        #expect(Storage.loadList(name, of: TodoItem.self).isEmpty)
        let files = try FileManager.default.contentsOfDirectory(atPath: Storage.dir.path)
        #expect(files.contains { $0.hasPrefix("\(name).rusak-") })
        #expect(!files.contains(name), "file rusak dipindah, bukan ditimpa")
    }

    @Test func simpanLaluFlushIzinnya600() throws {
        let name = "izin-\(UUID().uuidString).json"
        Storage.save(["a", "b"], to: name)
        Storage.flush()
        let url = Storage.dir.appendingPathComponent(name)
        #expect(Storage.load(name, as: [String].self) == ["a", "b"])
        let perm = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(perm == 0o600)
    }
}
