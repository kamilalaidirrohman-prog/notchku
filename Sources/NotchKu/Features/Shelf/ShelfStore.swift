import Foundation

// MARK: - File shelf

final class ShelfStore: ObservableObject {
    @Published var files: [URL] { didSet { Storage.save(files.map(\.path), to: "shelf.json") } }

    init() {
        let paths = Storage.load("shelf.json", as: [String].self) ?? []
        files = paths.map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    var onAdd: (() -> Void)?

    func add(_ url: URL) {
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path), !files.contains(url) else { return }
        files.append(url)
        onAdd?()
    }

    func remove(_ url: URL) { files.removeAll { $0 == url } }

    /// File di Shelf dipindah ke folder lain: ikutin alamat barunya, urutannya tetap.
    func relocate(_ old: URL, to new: URL) {
        if let i = files.firstIndex(of: old) { files[i] = new }
    }

    /// Buang file yang udah dihapus/dipindah di luar NotchKu.
    func pruneMissing() {
        let alive = files.filter { FileManager.default.fileExists(atPath: $0.path) }
        if alive.count != files.count { files = alive }
    }
    func clear() { files.removeAll() }
}
