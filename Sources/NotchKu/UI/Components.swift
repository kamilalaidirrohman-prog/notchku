import SwiftUI

/// Isi notch lagi kelihatan? Jam-jam kecil di dalamnya (label waktu) berhenti selama ketutup.
private struct NotchVisibleKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    var notchVisible: Bool {
        get { self[NotchVisibleKey.self] }
        set { self[NotchVisibleKey.self] = newValue }
    }
}

/// Jadwal jam yang berhenti (praktis) selama notch ketutup.
func liveSchedule(every seconds: TimeInterval, visible: Bool) -> PeriodicTimelineSchedule {
    .periodic(from: .now, by: visible ? seconds : 86_400 * 365)
}

extension View {
    /// Pudar tipis di bawah daftar yang bisa di-scroll: tanda masih ada item di bawahnya.
    func fadeOutBottom(_ height: CGFloat = 26) -> some View {
        mask(VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: height)
        })
    }
}

/// Ikon file dari Finder, di-cache (diminta tiap kali baris digambar ulang).
/// Ikon file dari Finder. Ngambil & ngegambar ikon itu lambat (±beberapa ms per file),
/// jadi dikerjain di belakang layar dan disimpan udah jadi gambar seukuran tampilannya.
enum FileIcon {
    private static let cache = NSCache<NSString, NSImage>()
    private static let queue = DispatchQueue(label: "notchku.icons", qos: .userInitiated, attributes: .concurrent)

    private static func key(_ url: URL, _ size: CGFloat) -> NSString { "\(Int(size))|\(url.path)" as NSString }

    static func cached(_ url: URL, size: CGFloat) -> NSImage? { cache.object(forKey: key(url, size)) }

    static func load(_ url: URL, size: CGFloat) async -> NSImage {
        if let i = cached(url, size: size) { return i }
        return await withCheckedContinuation { done in
            queue.async {
                let icon = NSWorkspace.shared.icon(forFile: url.path)
                // Digambar sekali ke bitmap 2× di sini, biar thread utama tinggal nempel.
                let px = Int(size * 2)
                var rect = CGRect(x: 0, y: 0, width: px, height: px)
                let image = icon.cgImage(forProposedRect: &rect, context: nil, hints: nil)
                    .map { NSImage(cgImage: $0, size: NSSize(width: size, height: size)) } ?? icon
                cache.setObject(image, forKey: key(url, size))
                done.resume(returning: image)
            }
        }
    }
}

/// Ikon file yang nongol pelan pas udah siap, tanpa nahan tampilan.
struct FileIconView: View {
    let url: URL
    let size: CGFloat
    @State private var image: NSImage?

    init(url: URL, size: CGFloat) {
        self.url = url
        self.size = size
        _image = State(initialValue: FileIcon.cached(url, size: size))
    }

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().transition(.opacity)
            } else {
                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous).fill(Color.white.opacity(0.08))
            }
        }
        .frame(width: size, height: size)
        .task(id: url) {
            guard image == nil || FileIcon.cached(url, size: size) == nil else { return }
            let loaded = await FileIcon.load(url, size: size)
            withAnimation(.easeOut(duration: 0.15)) { image = loaded }
        }
    }
}

/// Bahasa & warna yang dipakai bareng semua tampilan.
let idLocale = Locale(identifier: "id_ID")
let accent = Color(red: 1.0, green: 0.62, blue: 0.25)
/// Warna status, dipakai bareng Sistem, Alarm, dan peringatan.
let good = Color(red: 0.36, green: 0.79, blue: 0.65)
let warn = Color(red: 0.94, green: 0.62, blue: 0.15)
let bad = Color(red: 0.94, green: 0.42, blue: 0.42)
/// Teks di atas tombol oranye (`warn`).
let onWarn = Color(red: 0.17, green: 0.09, blue: 0)
/// Saklar nyala.
let switchOn = Color(red: 0.11, green: 0.62, blue: 0.46)

var weekCalendar: Calendar = {
    var c = Calendar.current
    c.firstWeekday = 2 // Senin
    c.locale = idLocale
    return c
}()

func loadURLs(_ providers: [NSItemProvider], _ handle: @escaping (URL) -> Void) {
    for p in providers {
        _ = p.loadObject(ofClass: URL.self) { url, _ in
            // Cuma file lokal; link web dll. diabaikan.
            if let url, url.isFileURL { DispatchQueue.main.async { handle(url) } }
        }
    }
}

/// Tingkat terang teks di atas hitam. Yang paling redup pun masih di atas kontras 4,5:1.
enum Ink {
    static let secondary = Color.white.opacity(0.66)
    static let tertiary = Color.white.opacity(0.54)
}

/// Satu bahasa gerak buat isi notch: masuk melambat, tanpa mantul.
enum Motion {
    /// Pengaturan macOS › Aksesibilitas › Kurangi Gerakan: semua perubahan langsung jadi, tanpa animasi.
    /// Dibaca sekali lalu diperbarui pas setelannya diubah. Sebelumnya ditanya ulang ke sistem
    /// tiap dipakai, dan itu kepanggil tiap frame animasi (±⅓ kerja thread utama pas buka notch).
    static var reduced: Bool { _ = watcher; return cached }

    private static var cached = current()
    private static let watcher: NSObjectProtocol = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
    ) { _ in cached = current() }

    private static func current() -> Bool {
        #if DEBUG || NOTCHKU_BENCH
        if ProcessInfo.processInfo.environment["NOTCHKU_REDUCEMOTION"] == "1" { return true }
        #endif
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static let hover = Animation.easeOut(duration: 0.15)
    static let enter = Animation.easeOut(duration: 0.2)
    static let change = Animation.smooth(duration: 0.3)
}

/// Tombol di dalam notch: area kliknya kelihatan pas disentuh kursor dan makin terang pas ditekan.
struct NotchButtonStyle: ButtonStyle {
    /// Terang latar pas diam. 0 = latarnya baru muncul pas di-hover.
    var rest: Double = 0
    var radius: CGFloat = 7

    func makeBody(configuration: Configuration) -> some View {
        Surface(configuration: configuration, rest: rest, radius: radius)
    }

    private struct Surface: View {
        let configuration: Configuration
        let rest: Double
        let radius: CGFloat
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? rest + 0.18 : hovering ? rest + 0.1 : rest)))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .animation(Motion.hover, value: hovering)
        }
    }
}

/// Tombol ikon kotak 24 pt: gambarnya kecil, area kliknya tetap segini.
struct IconButton: View {
    let icon: String
    let help: String
    var tint: Color = Ink.secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(NotchButtonStyle())
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Tombol teks dengan tinggi klik 24 pt.
struct TextButton: View {
    let title: String
    var tint: Color = Ink.secondary
    var rest: Double = 0
    let action: () -> Void

    init(_ title: String, tint: Color = Ink.secondary, rest: Double = 0, action: @escaping () -> Void) {
        self.title = title
        self.tint = tint
        self.rest = rest
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .frame(height: 24)
        }
        .buttonStyle(NotchButtonStyle(rest: rest))
    }
}

/// Panel jadi penerima ketikan tanpa narik fokus dari app yang lagi dipakai.
func focusNotchPanel() { NSApp.windows.first { $0 is NotchPanel }?.makeKey() }

struct ColumnDivider: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1)
    }
}

struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 2) {
            Text(title).font(.system(size: 12, weight: .medium))
            Spacer(minLength: 0)
            trailing.font(.system(size: 11))
        }
        .foregroundStyle(Ink.secondary)
        .frame(height: 24)
    }
}

struct Empty: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .multilineTextAlignment(.center)
            .foregroundStyle(Ink.tertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Bingkai kartu yang muncul di bawah sayap pas di-hover (log WhatsApp, jadwal sholat).
struct WingCard: ViewModifier {
    let width: CGFloat
    func body(content: Content) -> some View {
        content
            .font(.system(size: 12))
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(width: width, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.black))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.08)))
            .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
    }
}

extension View {
    func wingCard(width: CGFloat) -> some View { modifier(WingCard(width: width)) }
}
