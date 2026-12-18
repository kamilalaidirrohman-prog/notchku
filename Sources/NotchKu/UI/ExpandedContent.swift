import SwiftUI

// MARK: - Isi saat terbuka

struct ExpandedContent: View {
    @EnvironmentObject var model: NotchModel
    let notchHeight: CGFloat

    #if DEBUG
    @State private var prayerHover = ProcessInfo.processInfo.environment["NOTCHKU_CHIPHOVER"] == "1"
    #else
    @State private var prayerHover = false
    #endif

    var body: some View {
        VStack(spacing: 6) {
            header
            Pager(swipe: model.swipe)
                // Chip sholat di-hover: area halaman ditutup penuh sama jadwal lengkap (bukan kartu numpang).
                .overlay {
                    if prayerHover {
                        PrayerStrip()
                            .padding(.horizontal, 18).padding(.bottom, 12)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .background(Color.black)
                            .transition(.opacity)
                    }
                }
        }
        .foregroundStyle(.white)
    }

    // Baris atas mengapit kamera: judul di kiri kamera, sisanya di kanan. Di antaranya ada celah
    // selebar kamera yang nggak boleh diisi apa pun (dulu chip/tombol bisa nyelip ke bawah kamera).
    private var header: some View {
        let isToday = Calendar.current.isDateInToday(model.selectedDay)
        let leading = 22 + NotchModel.robotWidth + 5
        let cameraGap = model.notchSize.width + 4
        let leftWidth = max((NotchModel.expandedSize.width - cameraGap) / 2 - leading, 60)
        return HStack(spacing: 0) {
            Group {
                if model.page == 3 {
                    SystemHeaderTitle().transition(.opacity)
                } else if model.page == 2 {
                    AlarmHeaderTitle(store: model.alarms).transition(.opacity)
                } else if model.page == 1 {
                    ShelfHeaderTitle(store: model.shelf).transition(.opacity)
                } else {
                    // Nama hari/bulan panjang nggak muat di kiri kamera → pakai versi pendek ("Sel, 15 Des").
                    ViewThatFits(in: .horizontal) {
                        Text(model.selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(idLocale)))
                        Text(model.selectedDay.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(idLocale)))
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .contentTransition(.numericText())
                    .transition(.opacity)
                }
            }
            .lineLimit(1)
            .frame(width: leftWidth, alignment: .leading)
            .clipped()
            Color.clear.frame(width: cameraGap)
                #if DEBUG
                .overlay { if ProcessInfo.processInfo.environment["NOTCHKU_SHOWCAM"] == "1" { Color.red.opacity(0.5) } }
                #endif
            HStack(spacing: 4) {
                Spacer(minLength: 0)
                // Lagi lihat hari lain: tempat chip sholat dipakai tombol balik ke hari ini.
                if model.page == 0 && !isToday {
                    TextButton("Hari ini", tint: accent, rest: 0.1) {
                        withAnimation(Motion.change) { model.selectedDay = Calendar.current.startOfDay(for: .now) }
                    }
                    .fixedSize()
                    .transition(.opacity)
                } else if model.page < 2 {
                    PrayerChip(hovering: $prayerHover).transition(.opacity)
                }
                PageNav().fixedSize()
            }
        }
        .frame(height: notchHeight)
        .padding(.leading, leading)
        .padding(.trailing, 18)
    }
}

/// Empat halaman berjajar; cuma ini yang ngikutin geseran jari.
private struct Pager: View {
    @EnvironmentObject var model: NotchModel
    @ObservedObject var swipe: SwipeState

    /// Halaman yang udah pernah digambar selama notch kebuka ini (biar geser balik tetap mulus).
    @State private var shown: Set<Int> = []
    @Environment(\.notchVisible) private var notchVisible

    /// Cuma halaman yang kelihatan (plus tetangganya pas lagi digeser) yang digambar.
    /// Buka notch jadi nggak perlu nyiapin 4 halaman sekaligus.
    private func isLive(_ i: Int) -> Bool {
        i == model.page || shown.contains(i) || (swipe.offset != 0 && abs(i - model.page) == 1)
    }

    var body: some View {
        let w = NotchModel.expandedSize.width
        return HStack(spacing: 0) {
            ForEach(0..<NotchModel.pageCount, id: \.self) { i in
                Group {
                    if isLive(i) { page(i) } else { Color.clear }
                }
                .padding(.horizontal, 18)
                .frame(width: w)
                .modifier(PageFX(distance: (CGFloat(i - model.page) * w + swipe.offset) / w))
            }
        }
        .offset(x: -CGFloat(model.page) * w + swipe.offset)
        .frame(width: w, alignment: .leading)
        .clipped()
        .padding(.bottom, 12)
        // Pindah halaman: semua halaman yang dilewati animasi ikut digambar.
        .onChange(of: model.page) { old, new in shown.formUnion(min(old, new)...max(old, new)) }
        // Dua-duanya nunggu layar diam, biar kerja berat nggak nabrak animasi:
        // - kebuka: abis animasi buka (0,34 dtk) & loncatan robot (±0,5 dtk), siapin halaman sebelah.
        //   Sebelumnya dibangun pas geseran pertama, dan itu bikin patahan ±45 ms (3 frame hilang).
        // - ketutup: abis animasi tutup (0,26 dtk), lepas halaman lain biar yang ngumpet tetap ringan.
        //   Sebelumnya dilepas pas animasi tutup baru mulai, dan bikin patahan yang sama.
        .task(id: notchVisible) {
            let wait: Duration = notchVisible ? .milliseconds(600) : .milliseconds(400)
            guard (try? await Task.sleep(for: wait)) != nil else { return }
            if notchVisible {
                shown.formUnion([model.page - 1, model.page + 1].filter { (0..<NotchModel.pageCount).contains($0) })
            } else {
                shown = []
            }
        }
        // Mulai geser: siapin tetangga biar tetap kelihatan pas mantul balik.
        .onChange(of: swipe.offset != 0) { _, dragging in
            if dragging { shown.formUnion([model.page - 1, model.page + 1].filter { (0..<NotchModel.pageCount).contains($0) }) }
        }
    }

    @ViewBuilder
    private func page(_ i: Int) -> some View {
        if i == 0 {
            HStack(alignment: .top, spacing: 14) {
                TodayColumn(todos: model.todos, calendar: model.calendar).frame(width: 304)
                ColumnDivider()
                ClipboardColumn(store: model.clipboard)
            }
        } else if i == 1 {
            ShelfPage(store: model.shelf)
        } else if i == 2 {
            AlarmPage(store: model.alarms)
        } else {
            SystemPage(system: model.system)
        }
    }
}

/// Halaman yang menjauh dari tengah memudar & mengecil sedikit. Tanpa blur: blur dua halaman penuh
/// dihitung ulang tiap frame geseran, sementara opacity & skala gratis di GPU.
private struct PageFX: ViewModifier {
    let distance: CGFloat
    func body(content: Content) -> some View {
        let d = min(abs(distance), 1)
        content
            .opacity(d >= 1 ? 0 : 1 - d * 0.75)
            .scaleEffect(1 - d * 0.05)
    }
}

/// Navigasi halaman: satu ikon per halaman, area klik setinggi baris atas.
struct PageNav: View {
    @EnvironmentObject var model: NotchModel
    @Namespace private var ns
    private static let pages = [("calendar", "Hari ini & clipboard"), ("folder", "Shelf"),
                                ("alarm", "Alarm & jadwal sholat"), ("chart.bar", "Sistem")]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Self.pages.enumerated()), id: \.offset) { i, page in
                PageNavButton(icon: page.0, name: page.1, active: model.page == i, ns: ns) { model.go(to: i) }
            }
        }
    }
}

private struct PageNavButton: View {
    let icon: String
    let name: String
    let active: Bool
    let ns: Namespace.ID
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(active || hovering ? Color.white : Ink.tertiary)
                .frame(width: 24, height: 22)
                .background {
                    if active {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(0.18))
                            .matchedGeometryEffect(id: "page", in: ns)
                    } else if hovering {
                        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.08))
                    }
                }
                .frame(height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.hover) { hovering = h } }
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
