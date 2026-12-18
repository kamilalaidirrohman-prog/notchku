import AppKit
import SwiftUI

/// Folder yang sering dipakai (Downloads, Desktop, atau pilihan sendiri) di samping Shelf:
/// isinya diurut dari yang terbaru, bisa dicari, diklik buat buka, atau diseret ke app lain.
final class FolderStore: ObservableObject {
    static let maxFolders = 4
    static let maxEntries = 500

    struct Entry: Identifiable, Equatable {
        let url: URL
        let date: Date
        var id: URL { url }
        var name: String { url.lastPathComponent }
    }

    @Published private(set) var folders: [URL] { didSet { Storage.save(folders.map(\.path), to: "folders.json") } }
    @Published private(set) var current = 0
    @Published private(set) var entries: [Entry] = []
    /// Folder nggak bisa dibaca (izinnya ditolak / foldernya hilang).
    @Published private(set) var unreadable = false
    /// Kabar singkat abis file dilepas ke folder ("Disalin ke Downloads").
    @Published private(set) var notice: (text: String, ok: Bool)?

    private var watcher: DispatchSourceFileSystemObject?
    private var loadID = 0

    init() {
        let saved = Storage.load("folders.json", as: [String].self)
        if let saved {
            folders = saved.map { URL(fileURLWithPath: $0, isDirectory: true) }
        } else {
            let fm = FileManager.default
            folders = [fm.urls(for: .downloadsDirectory, in: .userDomainMask).first,
                       fm.urls(for: .desktopDirectory, in: .userDomainMask).first].compactMap { $0 }
        }
    }

    var currentFolder: URL? { folders.indices.contains(current) ? folders[current] : nil }

    func select(_ i: Int) {
        guard folders.indices.contains(i), i != current else { return }
        current = i
        reload()
        if watcher != nil { watch() }
    }

    func add(_ url: URL) {
        if let i = folders.firstIndex(of: url) { select(i); return }
        guard folders.count < Self.maxFolders else { return }
        folders.append(url)
        current = folders.count - 1
        reload()
        if watcher != nil { watch() }
    }

    func remove(_ url: URL) {
        guard let i = folders.firstIndex(of: url) else { return }
        folders.remove(at: i)
        current = min(current, max(folders.count - 1, 0))
        reload()
        if watcher != nil { watch() }
    }

    /// Kolomnya kelihatan: baca isi folder & pantau perubahannya. Nggak kelihatan: berhenti mantau.
    func setActive(_ active: Bool) {
        if active { reload(); watch() } else { watcher?.cancel(); watcher = nil }
    }

    func reload() {
        loadID += 1
        let id = loadID
        guard let folder = currentFolder else { entries = []; unreadable = false; return }
        DispatchQueue.global(qos: .userInitiated).async {
            let list = Self.list(folder)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.loadID == id else { return }
                self.unreadable = list == nil
                if self.entries != list ?? [] { self.entries = list ?? [] }
            }
        }
    }

    /// Isi folder, terbaru di atas (pakai tanggal masuk folder, misal kapan file selesai diunduh).
    static func list(_ folder: URL) -> [Entry]? {
        let keys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return nil }
        let entries = urls.map { u -> Entry in
            let v = try? u.resourceValues(forKeys: Set(keys))
            return Entry(url: u, date: v?.addedToDirectoryDate ?? v?.contentModificationDate ?? .distantPast)
        }
        return Array(entries.sorted { $0.date > $1.date }.prefix(maxEntries))
    }

    /// File dilepas ke folder, aturannya kayak Finder: satu disk = dipindah, beda disk = disalin.
    /// Tahan ⌥ (Option) pas ngelepas buat tetap nyalin. Nama kembar jadi "nama 2.pdf", nggak pernah nimpa.
    /// `moved` dipanggil kalau file-nya beneran pindah (buat ngebenerin alamatnya di Shelf).
    func receive(_ url: URL, into folder: URL, moved: @escaping (URL, URL) -> Void = { _, _ in }) {
        let source = url.deletingLastPathComponent().standardizedFileURL
        guard source != folder.standardizedFileURL else { return }
        let forceCopy = NSEvent.modifierFlags.contains(.option)
        let place = FileManager.default.displayName(atPath: folder.path)
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let dest = Self.freeName(for: url.lastPathComponent, in: folder) { fm.fileExists(atPath: $0.path) }
            let move = !forceCopy && Self.sameVolume(url, folder)
            let ok = (try? move ? fm.moveItem(at: url, to: dest) : fm.copyItem(at: url, to: dest)) != nil
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if ok && move { moved(url, dest) }
                if ok, let current = self.currentFolder?.standardizedFileURL,
                   current == folder.standardizedFileURL || (move && current == source) { self.reload() }
                let verb = move ? "Dipindah" : "Disalin"
                self.flash(ok ? "\(verb) ke \(place)" : "Gagal \(verb.lowercased()) \(url.lastPathComponent)", ok: ok)
            }
        }
    }

    /// Satu disk (volume) yang sama? Finder mindahin kalau iya, nyalin kalau beda.
    static func sameVolume(_ a: URL, _ b: URL) -> Bool {
        func volume(_ u: URL) -> NSObject? {
            (try? u.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
        }
        guard let va = volume(a), let vb = volume(b) else { return false }
        return va.isEqual(vb)
    }

    /// Nama yang belum kepakai di folder tujuan: "a.pdf" → "a 2.pdf" → "a 3.pdf".
    static func freeName(for name: String, in folder: URL, exists: (URL) -> Bool) -> URL {
        let first = folder.appendingPathComponent(name)
        guard exists(first) else { return first }
        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        var n = 2
        while true {
            let candidate = folder.appendingPathComponent(base + " \(n)" + (ext.isEmpty ? "" : "." + ext))
            if !exists(candidate) { return candidate }
            n += 1
        }
    }

    private func flash(_ text: String, ok: Bool) {
        withAnimation(Motion.change) { notice = (text, ok) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self, self.notice?.text == text else { return }
            withAnimation(Motion.change) { self.notice = nil }
        }
    }

    /// Cari nama file, nggak peduli huruf besar-kecil & aksen.
    static func matches(_ e: Entry, _ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || e.name.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    private func watch() {
        watcher?.cancel()
        watcher = nil
        guard let folder = currentFolder else { return }
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete],
                                                            queue: .main)
        src.setEventHandler { [weak self] in self?.reload() }
        src.setCancelHandler { close(fd) }
        src.resume()
        watcher = src
    }

    /// Pilih folder lewat jendela pilih folder biasa.
    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Tambah"
        panel.message = "Pilih folder buat akses cepat di Shelf"
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] r in
            if r == .OK, let url = panel.url { self?.add(url) }
        }
    }
}

// MARK: - Kolom folder

struct FolderColumn: View {
    @ObservedObject var store: FolderStore
    let shelf: ShelfStore
    /// Lagi ada file diseret dari luar ke notch: kasih tahu folder bisa jadi tujuan.
    var dragging = false
    @Environment(\.notchVisible) private var notchVisible
    @State private var listTargeted = false
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        let results = store.entries.filter { FolderStore.matches($0, query) }
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                if searching {
                    searchField(count: results.count)
                } else {
                    folderChips
                }
                Spacer(minLength: 0)
                IconButton(icon: searching ? "xmark" : "magnifyingglass",
                           help: searching ? "Tutup pencarian" : "Cari di folder ini") { toggleSearch() }
                if !searching && store.folders.count < FolderStore.maxFolders {
                    IconButton(icon: "plus", help: "Tambah folder") { store.choose() }
                }
            }
            .frame(height: 24)

            if store.folders.isEmpty {
                Empty(text: "Tambah folder lewat tombol +")
            } else if store.unreadable {
                Empty(text: "Folder ini nggak bisa dibuka.\nCek izinnya di Pengaturan › Privasi.")
            } else if store.entries.isEmpty {
                Empty(text: "Foldernya kosong")
            } else if results.isEmpty {
                Empty(text: "Nggak ketemu \u{201C}\(query)\u{201D}")
            } else {
                TimelineView(liveSchedule(every: 30, visible: notchVisible)) { t in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 1) {
                            ForEach(results) { e in
                                FolderRow(entry: e, now: t.date, shelf: shelf)
                            }
                        }
                        .padding(.bottom, 14)
                    }
                    .fadeOutBottom()
                }
            }
        }
        // Lepas file di daftar = salin ke folder yang lagi kebuka.
        .overlay { dropHint }
        .overlay(alignment: .bottom) { noticeBadge }
        .onDrop(of: [.fileURL], isTargeted: $listTargeted) { providers in
            guard let folder = store.currentFolder else { return false }
            loadURLs(providers) { store.receive($0, into: folder, moved: shelf.relocate) }
            return true
        }
        .animation(Motion.enter, value: listTargeted)
        .onChange(of: notchVisible, initial: true) { _, v in store.setActive(v) }
        .onChange(of: store.current) { _, _ in query = "" }
    }

    private var folderChips: some View {
        HStack(spacing: 2) {
            ForEach(Array(store.folders.enumerated()), id: \.element) { i, url in
                FolderChip(url: url, on: i == store.current, store: store, shelf: shelf) {
                    withAnimation(Motion.change) { store.select(i) }
                }
            }
        }
    }

    /// Garis putus-putus oranye di daftar selama file bisa dilepas ke situ.
    @ViewBuilder
    private var dropHint: some View {
        if (dragging || listTargeted), let folder = store.currentFolder {
            let name = FileManager.default.displayName(atPath: folder.path)
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: listTargeted ? 1.6 : 1.2, dash: [5, 4]))
                .foregroundStyle(accent.opacity(listTargeted ? 0.9 : 0.5))
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.95)))
                .overlay {
                    Label(listTargeted ? "Lepas buat naro di \(name)" : "Atau taruh di \(name)",
                          systemImage: "folder.badge.plus")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .padding(.top, 28)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private var noticeBadge: some View {
        if let n = store.notice {
            Label(n.text, systemImage: n.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(n.ok ? good : bad)
                .lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, 10).frame(height: 24)
                .background(Capsule().fill(Color(white: 0.14)))
                .padding(.bottom, 4)
                .transition(.opacity.combined(with: .offset(y: 4)))
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func searchField(count: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .bold)).foregroundStyle(Ink.secondary)
            TextField("Cari di \(store.currentFolder.map { FileManager.default.displayName(atPath: $0.path) } ?? "folder")…",
                      text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($searchFocused)
                .onExitCommand { toggleSearch() }
                .onSubmit { // Enter = buka hasil teratas
                    if let first = store.entries.first(where: { FolderStore.matches($0, query) }) {
                        NSWorkspace.shared.open(first.url)
                    }
                }
            if !query.isEmpty {
                Text("\(count)").font(.system(size: 10.5, design: .rounded)).monospacedDigit().foregroundStyle(Ink.tertiary)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.white.opacity(searchFocused ? 0.1 : 0.06)))
        .transition(.opacity)
    }

    private func toggleSearch() {
        withAnimation(Motion.change) {
            searching.toggle()
            if !searching { query = "" }
        }
        if searching {
            focusNotchPanel()
            DispatchQueue.main.async { searchFocused = true }
        }
    }
}

/// Tombol folder di atas daftar. Bisa juga jadi tujuan: lepas file di sini = salin ke folder ini.
private struct FolderChip: View {
    let url: URL
    let on: Bool
    let store: FolderStore
    let shelf: ShelfStore
    let select: () -> Void
    @State private var targeted = false

    var body: some View {
        Button(action: select) {
            Text(FileManager.default.displayName(atPath: url.path))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(on ? Color.black : targeted ? accent : Ink.secondary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(on ? Color.white : accent.opacity(targeted ? 0.18 : 0)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(accent.opacity(targeted ? 0.9 : 0), lineWidth: 1.2))
        }
        .buttonStyle(NotchButtonStyle(radius: 7))
        .help(url.path)
        .accessibilityAddTraits(on ? .isSelected : [])
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadURLs(providers) { store.receive($0, into: url, moved: shelf.relocate) }
            return true
        }
        .animation(Motion.hover, value: targeted)
        .contextMenu {
            Button("Buka di Finder") { NSWorkspace.shared.open(url) }
            Button("Hapus dari daftar") { withAnimation(Motion.change) { store.remove(url) } }
        }
    }
}

private struct FolderRow: View {
    let entry: FolderStore.Entry
    let now: Date
    let shelf: ShelfStore
    @State private var hovering = false

    // Bukan Button: tombol SwiftUI nelen gerakan seret, jadi file nggak bisa diangkat keluar.
    var body: some View {
        HStack(spacing: 7) {
            FileIconView(url: entry.url, size: 18)
            Text(entry.name)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            Text(ClipRow.ago(entry.date, now: now))
                .font(.system(size: 10.5)).monospacedDigit()
                .foregroundStyle(Ink.tertiary)
        }
        .padding(.horizontal, 7)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Color.white.opacity(hovering ? 0.08 : 0)))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Motion.hover) { hovering = h } }
        .help(entry.url.path)
        // Seret ke app lain, ke Finder, ke Shelf di sebelah, atau ke folder lain di atas.
        .onDrag { NSItemProvider(object: entry.url as NSURL) }
        .onTapGesture { NSWorkspace.shared.open(entry.url) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Buka")
        .accessibilityAction { NSWorkspace.shared.open(entry.url) }
        .contextMenu {
            Button("Buka") { NSWorkspace.shared.open(entry.url) }
            Button("Tampilkan di Finder") { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) }
            Button("Taruh di Shelf") { withAnimation(Motion.change) { shelf.add(entry.url) } }
        }
    }
}
