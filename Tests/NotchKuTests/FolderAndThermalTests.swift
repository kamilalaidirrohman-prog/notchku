import Foundation
import Testing
@testable import NotchKu

@Suite("Folder cepat & suhu")
struct FolderAndThermalTests {
    @Test func isiFolderTanpaFileTersembunyi() throws {
        let dir = TestEnv.scratch()
        for name in ["laporan.pdf", "foto.png", ".DS_Store"] {
            try Data("x".utf8).write(to: dir.appendingPathComponent(name))
        }
        let list = try #require(FolderStore.list(dir))
        #expect(Set(list.map(\.name)) == ["laporan.pdf", "foto.png"])
        #expect(FolderStore.list(dir.appendingPathComponent("nggak-ada")) == nil)
    }

    @Test func cariNamaFileNggakPeduliHurufDanAksen() {
        let e = FolderStore.Entry(url: URL(fileURLWithPath: "/tmp/Résumé Kuliah.pdf"), date: .now)
        #expect(FolderStore.matches(e, "resume"))
        #expect(FolderStore.matches(e, "  KULIAH "))
        #expect(FolderStore.matches(e, ""))
        #expect(!FolderStore.matches(e, "tugas"))
    }

    @Test func fileDilepasKeFolderNggakNimpaYangUdahAda() {
        let dir = URL(fileURLWithPath: "/tmp/Downloads")
        let taken: Set<String> = ["laporan.pdf", "laporan 2.pdf", "catatan"]
        let free = { (name: String) in
            FolderStore.freeName(for: name, in: dir) { taken.contains($0.lastPathComponent) }.lastPathComponent
        }
        #expect(free("foto.png") == "foto.png")
        #expect(free("laporan.pdf") == "laporan 3.pdf")
        #expect(free("catatan") == "catatan 2")
    }

    @Test func satuDiskDipindahBedaDiskDisalin() {
        let dir = TestEnv.scratch()
        #expect(FolderStore.sameVolume(dir, FileManager.default.temporaryDirectory))
        #expect(!FolderStore.sameVolume(dir, URL(fileURLWithPath: "/nggak/ada")))
    }

    @Test func fileShelfIkutAlamatBarunya() {
        _ = TestEnv.dataDir // folder data tes dulu, baru bikin Shelf (yang langsung nyimpan ke disk)
        let shelf = ShelfStore()
        let a = URL(fileURLWithPath: "/tmp/a.pdf"), b = URL(fileURLWithPath: "/tmp/b.pdf")
        shelf.files = [a, b]
        shelf.relocate(a, to: URL(fileURLWithPath: "/tmp/Downloads/a.pdf"))
        #expect(shelf.files.map(\.path) == ["/tmp/Downloads/a.pdf", "/tmp/b.pdf"])
    }

    @Test func suhuChipAmbilYangTerpanasDanBuangAngkaNgaco() {
        #expect(ThermalSensors.chipTemperature([33.1, -22, 48.6, 41]) == 48.6)
        #expect(ThermalSensors.chipTemperature([-22, 0, 400]) == nil)
        #expect(ThermalSensors.chipTemperature([]) == nil)
        #expect(ThermalSensors.isDieSensor("PMU tdie3") && ThermalSensors.isDieSensor("PMU2 tdie10"))
        #expect(!ThermalSensors.isDieSensor("PMU tdev1") && !ThermalSensors.isDieSensor("NAND CH0 temp"))
    }

    @Test func suhuMacBeneranKebaca() {
        // Di Mac Apple Silicon harus kebaca; di mesin tanpa sensor (CI Intel/VM) boleh nil.
        if let t = ThermalSensors().read() { #expect((5...130).contains(t)) }
    }
}
