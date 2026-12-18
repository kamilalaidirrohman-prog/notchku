import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - File shelf

struct ShelfPage: View {
    @EnvironmentObject var model: NotchModel
    @ObservedObject var store: ShelfStore
    @State private var targeted = false
    @State private var pulse = false
    /// File yang dipilih (urut sesuai Shelf) buat aksi cepat.
    @State private var selected: [URL] = []
    @State private var status: ShelfStatus?

    enum ShelfStatus: Equatable {
        case busy
        case done(String)
        case failed(String)
    }

    var body: some View {
        // Lagi nyeret file ke notch: kiri jadi tempat naruh di Shelf, kanan tetap folder (salin ke situ).
        HStack(alignment: .top, spacing: 14) {
            shelfColumn.frame(width: 252)
            ColumnDivider()
            FolderColumn(store: model.folders, shelf: store, dragging: model.isFileDragging)
        }
        .onExitCommand { clearSelection() }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.environment["NOTCHKU_SHELFSEL"] == "1" { selected = store.files.filter(ShelfActions.isImage) } }
        #endif
        // File dihapus dari Shelf → buang juga dari pilihan.
        .onChange(of: store.files) { _, files in selected.removeAll { !files.contains($0) } }
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        loadURLs(providers) { url in withAnimation(Motion.change) { store.add(url) } }
        return true
    }

    /// Kolom kiri: file di Shelf + tombol aksi buat yang dipilih.
    private var shelfColumn: some View {
        let dragging = model.isFileDragging
        return VStack(alignment: .leading, spacing: 8) {
            if !store.files.isEmpty && !dragging {
                SectionHeader(title: selected.isEmpty ? "Klik buat aksi cepat" : "\(selected.count) dipilih") {
                    TextButton("Kosongkan") { withAnimation(Motion.change) { store.clear() } }
                }
            }
            Group {
                if store.files.isEmpty || dragging {
                    dropZone
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76, maximum: 76), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(store.files, id: \.self) { url in
                                ShelfItem(url: url, store: store, selected: selected.contains(url)) {
                                    toggleSelection(url)
                                }
                                .transition(.scale(scale: 0.94).combined(with: .opacity))
                            }
                        }
                    }
                    .fadeOutBottom(12)
                    // Klik area kosong = batal pilih.
                    .background(Color.black.opacity(0.001).onTapGesture { clearSelection() })
                }
            }
            .scaleEffect(targeted ? 1.01 : 1)
            .animation(Motion.enter, value: targeted)
            .onDrop(of: [.fileURL], isTargeted: $targeted, perform: drop)
            // Baris bawah: tempat naruh file; berubah jadi tombol aksi pas ada yang dipilih.
            if !store.files.isEmpty && !dragging {
                ZStack {
                    if !selected.isEmpty || status != nil {
                        // Kolomnya sempit: kalau tombol berlabel nggak muat, pakai ikon aja.
                        ViewThatFits(in: .horizontal) {
                            actionBar(compact: false)
                            actionBar(compact: true)
                        }
                        .transition(.opacity)
                    } else {
                        Text("Seret file ke sini")
                            .font(.system(size: 11.5)).foregroundStyle(Ink.tertiary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .foregroundStyle(.white.opacity(0.22)))
                            .transition(.opacity)
                    }
                }
                .frame(height: 30)
            }
        }
    }

    /// Kotak "seret file ke sini" (Shelf kosong / lagi nyeret file).
    private var dropZone: some View {
        let dragging = model.isFileDragging
        let lit = targeted || dragging
        return VStack(spacing: 6) {
            Image(systemName: dragging ? "arrow.down.circle.fill" : "arrow.down.doc")
                .font(.system(size: dragging ? 24 : 18))
                .symbolEffect(.bounce, value: targeted)
                .offset(y: dragging && pulse ? 3 : 0)
            Text(targeted ? "Lepas buat naro" : dragging ? "Taruh di sini" : "Seret file ke sini")
                .font(.system(size: 11, weight: dragging ? .semibold : .regular))
                .contentTransition(.opacity)
            if dragging && !store.files.isEmpty {
                Text("\(store.files.count) file di shelf")
                    .font(.system(size: 11)).foregroundStyle(Ink.tertiary)
            }
        }
        .foregroundStyle(lit ? AnyShapeStyle(accent) : AnyShapeStyle(Ink.tertiary))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(accent.opacity(targeted ? 0.16 : dragging ? 0.06 : 0))
        )
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: lit ? 1.6 : 1.2, dash: [5, 4],
                                                 dashPhase: pulse ? 18 : 0))
                .foregroundStyle(lit ? accent.opacity(targeted ? 0.9 : 0.6) : .white.opacity(0.16))
        )
        .onChange(of: dragging, initial: true) { _, d in
            // Garis putus-putus jalan + panah naik-turun selama nyeret.
            if d { withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { pulse = true } }
            else { withAnimation(.smooth(duration: 0.2)) { pulse = false } }
        }
    }

    // MARK: Aksi cepat

    @ViewBuilder
    private func actionBar(compact: Bool) -> some View {
        switch status {
        case .busy:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Lagi proses…").foregroundStyle(Ink.secondary)
            }
            .font(.system(size: 11.5))
            .frame(maxWidth: .infinity, minHeight: 22)
        case .done(let msg):
            Label(msg, systemImage: "checkmark.circle.fill")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.green.opacity(0.9))
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, minHeight: 22)
        case .failed(let msg):
            Label(msg, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.red.opacity(0.85))
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, minHeight: 22)
        case nil:
            let pdfs = selected.filter(ShelfActions.isPDF)
            let images = selected.filter(ShelfActions.isImage)
            HStack(spacing: 6) {
                if pdfs.count >= 2 {
                    ShelfActionButton(title: "Gabung", icon: "doc.on.doc", compact: compact, help: "Gabung \(pdfs.count) PDF jadi satu") {
                        run { try ShelfActions.mergePDFs(pdfs) } finish: { url in ([url], "Jadi: \(url.lastPathComponent)") }
                    }
                }
                if !images.isEmpty {
                    ShelfActionButton(title: "Kompres", icon: "arrow.down.right.and.arrow.up.left", compact: compact,
                                      help: "Perkecil gambar (maks 2560 px, JPG 70%, metadata lokasi dibuang)") {
                        run { try ShelfActions.compress(images) } finish: { r in
                            if r.made.isEmpty { return ([], "Udah kecil, nggak perlu dikompres") }
                            let saved = r.made.count == 1 ? r.made[0].lastPathComponent : "\(r.made.count) gambar dikompres"
                            return (r.made, saved + (r.skipped > 0 ? " (\(r.skipped) udah kecil, dilewati)" : ""))
                        }
                    }
                    Menu {
                        ForEach(ShelfActions.ImageFormat.allCases, id: \.self) { f in
                            Button(f == .pdf && images.count > 1 ? "PDF (\(images.count) halaman)" : f.rawValue) {
                                run { try ShelfActions.convert(images, to: f) } finish: { urls in
                                    (urls, urls.count == 1 ? "Jadi: \(urls[0].lastPathComponent)" : "\(urls.count) file jadi \(f.rawValue)")
                                }
                            }
                        }
                    } label: {
                        ShelfActionLabel(title: "Ubah", icon: "photo.on.rectangle", compact: compact)
                    }
                    .menuStyle(.button)
                    .buttonStyle(NotchButtonStyle(rest: 0.12))
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Ubah format gambar")
                }
                ShelfActionButton(title: "AirDrop", icon: "square.and.arrow.up", compact: compact, help: "Kirim lewat AirDrop") {
                    let urls = selected
                    if !ShelfActions.airDrop(urls) { flash(.failed("AirDrop nggak tersedia")) }
                }
                Spacer(minLength: 0)
                IconButton(icon: "xmark", help: "Batal pilih (Esc)") { clearSelection() }
            }
            .frame(minHeight: 22)
        }
    }

    private func toggleSelection(_ url: URL) {
        let multi = NSEvent.modifierFlags.contains(.command) || NSEvent.modifierFlags.contains(.shift)
        withAnimation(.smooth(duration: 0.2)) {
            status = nil
            if multi {
                if let i = selected.firstIndex(of: url) { selected.remove(at: i) } else { selected.append(url) }
            } else {
                selected = selected == [url] ? [] : [url]
            }
            // Urutan pilihan ikut urutan di Shelf (penting buat gabung PDF).
            selected.sort { (store.files.firstIndex(of: $0) ?? 0) < (store.files.firstIndex(of: $1) ?? 0) }
        }
    }

    private func clearSelection() {
        withAnimation(.smooth(duration: 0.2)) { selected = [] }
    }

    /// Jalanin aksi di belakang layar, masukin file hasilnya ke Shelf, terus kasih kabar.
    /// `finish` nerjemahin hasil aksi jadi daftar file baru + pesan buat ditampilin.
    private func run<T>(_ work: @escaping () throws -> T,
                        finish: @escaping (T) -> (made: [URL], message: String)) {
        withAnimation(.smooth(duration: 0.2)) { status = .busy }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try work() }
            DispatchQueue.main.async {
                switch result {
                case .success(let value):
                    let (made, message) = finish(value)
                    made.forEach { url in withAnimation(Motion.change) { store.add(url) } }
                    flash(.done(message))
                    if !made.isEmpty { model.robot.react(.happy, for: 1.2, sparkle: true, peek: false) }
                    selected = []
                case .failure(let e):
                    flash(.failed(e.localizedDescription))
                }
            }
        }
    }

    private func flash(_ s: ShelfStatus) {
        withAnimation(.smooth(duration: 0.2)) { status = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if status == s { withAnimation(.smooth(duration: 0.3)) { status = nil } }
        }
    }
}

private struct ShelfActionLabel: View {
    let title: String
    let icon: String
    /// Kolom sempit: ikon aja (labelnya pindah ke tooltip & VoiceOver).
    var compact = false
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .medium))
            if !compact { Text(title).font(.system(size: 11.5, weight: .medium)) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, compact ? 0 : 10)
        .frame(minWidth: compact ? 30 : nil)
        .frame(height: 26)
        .accessibilityLabel(title)
    }
}

private struct ShelfActionButton: View {
    let title: String
    let icon: String
    var compact = false
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { ShelfActionLabel(title: title, icon: icon, compact: compact) }
            .buttonStyle(NotchButtonStyle(rest: 0.12))
            .help(help)
    }
}

/// Judul di kiri kamera: "Shelf · 4 file".
struct ShelfHeaderTitle: View {
    @ObservedObject var store: ShelfStore
    var body: some View {
        HStack(spacing: 5) {
            Text("Shelf").font(.system(size: 13, weight: .semibold))
            if !store.files.isEmpty {
                Text("\(store.files.count) file").font(.system(size: 11.5)).foregroundStyle(Ink.secondary)
                    .contentTransition(.numericText())
            }
        }
    }
}

struct ShelfItem: View {
    let url: URL
    let store: ShelfStore
    var selected = false
    var onSelect: () -> Void = {}
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 3) {
            FileIconView(url: url, size: 36)
            Text(url.lastPathComponent)
                .font(.system(size: 11))
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 68)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(selected ? Color.accentColor.opacity(0.32) : Color.white.opacity(hovering ? 0.08 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Color.accentColor.opacity(selected ? 0.9 : 0), lineWidth: 1))
        .onHover { h in withAnimation(Motion.hover) { hovering = h } }
        .help(url.path)
        .onDrag { NSItemProvider(object: url as NSURL) }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onTapGesture(count: 1) { onSelect() } // klik = pilih, ⌘/⇧-klik = pilih banyak
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(url.lastPathComponent)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onSelect() }
        .contextMenu {
            Button("Buka") { NSWorkspace.shared.open(url) }
            Button("Tampilkan di Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("Hapus dari Shelf") { withAnimation(.smooth) { store.remove(url) } }
        }
    }
}
