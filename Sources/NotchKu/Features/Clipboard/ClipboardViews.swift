import SwiftUI
import AppKit

// MARK: - Clipboard

struct ClipboardColumn: View {
    @ObservedObject var store: ClipboardStore
    @Environment(\.notchVisible) private var notchVisible
    @State private var searching = false
    @State private var query = ""
    /// Tombol Hapus diklik sekali: minta klik kedua dulu (riwayatnya nggak bisa dibalikin).
    @State private var confirmClear = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        // Dihitung sekali per render (bukan tiap kali dipakai).
        let results = store.items.sorted { $0.date > $1.date }.filter { ClipboardStore.matches($0, query) }
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(title: "Clipboard") {
                IconButton(icon: "textformat",
                           help: store.plainOnly ? "Matikan mode teks polos (format selalu dibuang)" : "Nyalakan mode teks polos (buang format tiap copy)",
                           tint: store.plainOnly ? accent : Ink.secondary) {
                    withAnimation(Motion.enter) { store.plainOnly.toggle() }
                }
                if !store.items.isEmpty {
                    IconButton(icon: searching ? "xmark" : "magnifyingglass",
                               help: searching ? "Tutup pencarian" : "Cari di riwayat") { toggleSearch() }
                    TextButton(confirmClear ? "Yakin?" : "Hapus", tint: confirmClear ? bad : Ink.secondary) {
                        if confirmClear { withAnimation(Motion.change) { store.clear() } }
                        confirmClear.toggle()
                    }
                    .help("Hapus semua riwayat")
                    .task(id: confirmClear) { // nggak jadi: balik sendiri setelah 3 detik
                        guard confirmClear, (try? await Task.sleep(for: .seconds(3))) != nil else { return }
                        confirmClear = false
                    }
                }
            }
            if searching {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Ink.secondary)
                    TextField("Cari teks atau nama file…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .focused($searchFocused)
                        .onExitCommand { toggleSearch() }
                        .onSubmit {
                            // Enter = langsung copy hasil teratas.
                            if let first = results.first { store.copy(first) }
                        }
                    if !query.isEmpty {
                        Text("\(results.count)")
                            .font(.system(size: 10.5, design: .rounded)).monospacedDigit()
                            .foregroundStyle(Ink.tertiary)
                    }
                }
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(searchFocused ? 0.1 : 0.06)))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if store.items.isEmpty {
                Empty(text: "Copy teks, gambar, atau file,\nnanti muncul di sini")
            } else if results.isEmpty {
                Empty(text: "Nggak ketemu \u{201C}\(query)\u{201D}")
            } else {
                // Terbaru selalu paling atas, dan list balik ke atas tiap ada copy baru.
                let sorted = results
                // Satu jam bersama buat label "5m/2j" semua baris (sebelumnya 1 timer per baris).
                TimelineView(liveSchedule(every: 30, visible: notchVisible)) { timeline in
                let now = timeline.date
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        // Lazy: cuma baris yang kelihatan yang digambar (riwayat bisa 50 item + gambar).
                        LazyVStack(spacing: 2) {
                            ForEach(sorted) { item in
                                ClipRow(item: item, store: store, now: now)
                                    .id(item.id)
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                        }
                        .padding(.bottom, 14)
                    }
                    .fadeOutBottom()
                    .onAppear { if let first = sorted.first { proxy.scrollTo(first.id, anchor: .top) } }
                    .onChange(of: sorted.first?.id) { _, id in
                        if let id { withAnimation(.smooth(duration: 0.3)) { proxy.scrollTo(id, anchor: .top) } }
                    }
                }
                }
            }
        }
    }

    private func toggleSearch() {
        withAnimation(Motion.change) {
            searching.toggle()
            if !searching { query = "" }
        }
        if searching {
            focusNotchPanel()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { searchFocused = true }
        }
    }
}

struct ClipRow: View {
    let item: ClipItem
    @ObservedObject var store: ClipboardStore
    let now: Date
    @State private var hovering = false

    var body: some View {
        let copied = store.justCopied == item.id
        HStack(spacing: 4) {
            preview
                .frame(maxWidth: .infinity, alignment: .leading)
            if !hovering {
                Text(Self.ago(item.date, now: now))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Ink.tertiary)
                    .monospacedDigit()
                    .transition(.opacity)
            }
            if hovering && !copied {
                Button { withAnimation(.smooth(duration: 0.25)) { store.remove(item) } } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(NotchButtonStyle(radius: 6))
                .help("Hapus dari riwayat")
                .accessibilityLabel("Hapus dari riwayat")
                .transition(.opacity)
            }
            if hovering && !copied && item.hasFormat {
                Button { withAnimation(Motion.enter) { store.copy(item, withFormat: true) } } label: {
                    Image(systemName: "textformat")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(NotchButtonStyle(radius: 6))
                .help("Copy dengan format asli")
                .accessibilityLabel("Copy dengan format asli")
                .transition(.opacity)
            }
            Button { withAnimation(Motion.enter) { store.copy(item) } } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(copied ? Color.green : .white.opacity(hovering ? 0.9 : 0.55))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 26, height: 22)
            }
            .buttonStyle(NotchButtonStyle(rest: 0.08, radius: 6))
            .help(item.kind == .text ? "Copy sebagai teks polos" : "Copy lagi")
            .accessibilityLabel(copied ? "Udah dicopy" : item.kind == .text ? "Copy sebagai teks polos" : "Copy lagi")
        }
        .padding(.leading, 7).padding(.trailing, 2).padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Color.white.opacity(hovering ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Motion.hover) { hovering = h } }
        .help(tooltip)
        .contextMenu {
            Button(item.kind == .text ? "Copy teks polos" : "Copy") { store.copy(item) }
            if item.hasFormat {
                Button("Copy dengan format asli") { store.copy(item, withFormat: true) }
            }
            Divider()
            Button("Hapus dari riwayat") { withAnimation(.smooth(duration: 0.25)) { store.remove(item) } }
        }
        // Gambar & file bisa langsung diseret keluar ke app lain.
        .onDrag { dragProvider() }
    }

    @ViewBuilder
    private var preview: some View {
        switch item.kind {
        case .text:
            // Potong dulu: teks panjang banget nggak perlu diproses semua cuma buat 1 baris.
            Text(String(item.text.prefix(400)).trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: "\n", with: " ⏎ "))
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
        case .image:
            HStack(spacing: 7) {
                Group {
                    if let img = store.thumbnail(for: item) {
                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Image(systemName: "photo").foregroundStyle(Ink.tertiary)
                    }
                }
                .frame(width: 34, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
                VStack(alignment: .leading, spacing: 0) {
                    Text("Gambar").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.9))
                    if let s = item.imageSize {
                        Text("\(Int(s.width)) × \(Int(s.height))")
                            .font(.system(size: 10.5, design: .rounded)).foregroundStyle(Ink.tertiary)
                    }
                }
            }
        case .files:
            let urls = item.fileURLs
            HStack(spacing: 7) {
                ZStack {
                    ForEach(Array(urls.prefix(3).enumerated().reversed()), id: \.offset) { i, url in
                        Image(nsImage: FileIcon.of(url))
                            .resizable().frame(width: 22, height: 22)
                            .offset(x: CGFloat(i) * 4, y: CGFloat(-i) * 2)
                    }
                }
                .frame(width: 30, height: 24, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    Text(urls.first?.lastPathComponent ?? "File")
                        .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1).truncationMode(.middle)
                    if urls.count > 1 {
                        Text("+\(urls.count - 1) file lainnya")
                            .font(.system(size: 10.5)).foregroundStyle(Ink.tertiary)
                    }
                }
            }
        }
    }

    /// Waktu singkat sejak di-copy: "baru", "5m", "2j", "3h".
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let s = Int(now.timeIntervalSince(date))
        if s < 60 { return "baru" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86_400 { return "\(s / 3600)j" }
        return "\(s / 86_400)h"
    }

    private var tooltip: String {
        switch item.kind {
        case .text: return item.text.count > 300 ? String(item.text.prefix(300)) + "…" : item.text
        case .image: return "Gambar — klik tombol buat copy lagi, atau seret keluar"
        case .files: return item.fileURLs.map(\.path).joined(separator: "\n")
        }
    }

    private func dragProvider() -> NSItemProvider {
        switch item.kind {
        case .text: return NSItemProvider(object: item.text as NSString)
        case .image: return store.imageURL(item).flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()
        case .files: return item.fileURLs.first.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()
        }
    }
}
