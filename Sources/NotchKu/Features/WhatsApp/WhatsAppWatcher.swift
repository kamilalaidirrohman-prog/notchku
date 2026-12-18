import AppKit
import ApplicationServices

/// Jumlah chat WhatsApp yang belum dibaca, dibaca dari angka merah di ikon Dock.
/// macOS nggak ngizinin baca isi notifikasi app lain, jadi cuma angkanya (bukan pengirim/isi).
/// Butuh izin Aksesibilitas; tanpa izin atau kalau WhatsApp nggak jalan, diam aja.
final class WhatsAppWatcher {
    static let bundleID = "net.whatsapp.WhatsApp"

    /// Dipanggil pas jumlah belum-dibaca naik (ada chat baru), dengan jumlah terbarunya.
    var onNew: ((Int) -> Void)?
    private(set) var unread = 0

    /// Catatan kapan chat baru masuk hari ini (cuma jam & jumlah, disimpan di Mac ini).
    struct LogEntry: Codable, Equatable {
        let time: Date
        let added: Int
    }
    /// Chat yang belum dibaca, dibaca dari daftar chat di jendela WhatsApp. Isi pesan nggak pernah diambil.
    struct UnreadChat: Equatable, Identifiable {
        let name: String
        let count: Int
        var id: String { name }
    }

    private static let logKey = "whatsappLog"
    private(set) var log: [LogEntry] = {
        guard let data = UserDefaults.standard.data(forKey: logKey),
              let all = try? JSONDecoder().decode([LogEntry].self, from: data) else { return [] }
        return all.filter { Calendar.current.isDateInToday($0.time) }
    }()

    #if DEBUG || NOTCHKU_BENCH
    func debugLog(_ entries: [LogEntry]) { log = entries }
    #endif

    private func record(added: Int) {
        log = log.filter { Calendar.current.isDateInToday($0.time) } + [LogEntry(time: .now, added: added)]
        if log.count > 50 { log.removeFirst(log.count - 50) }
        UserDefaults.standard.set(try? JSONEncoder().encode(log), forKey: Self.logKey)
    }

    private var timer: Timer?
    /// Ikon WhatsApp di Dock. Cuma disentuh dari `queue`, karena nanya ke Dock bisa nunggu.
    private var dockItem: AXUIElement?
    private var observers: [NSObjectProtocol] = []

    /// Timer cuma hidup selama WhatsApp jalan. Buka/tutupnya dikabarin macOS,
    /// jadi nggak perlu nanya daftar app tiap 10 detik.
    init() {
        let center = NSWorkspace.shared.notificationCenter
        for (name, running) in [(NSWorkspace.didLaunchApplicationNotification, true),
                                (NSWorkspace.didTerminateApplicationNotification, false)] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                if app?.bundleIdentifier == Self.bundleID { self?.setRunning(running) }
            })
        }
        setRunning(!NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty)
    }

    deinit { observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver) }

    private func setRunning(_ running: Bool) {
        timer?.invalidate()
        timer = running ? .every(10, tolerance: 3) { [weak self] _ in self?.poll() } : nil
        if !running { unread = 0; queue.async { self.dockItem = nil } }
    }

    var hasPermission: Bool { AXIsProcessTrusted() }

    /// Munculin dialog izin Aksesibilitas dari macOS.
    func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Baca angka merah di Dock di belakang layar (nanya ke Dock bisa nunggu sampai 0,3 dtk;
    /// kalau di thread utama, animasi notch yang lagi jalan bisa patah).
    private func poll() {
        guard AXIsProcessTrusted() else { unread = 0; queue.async { self.dockItem = nil }; return }
        queue.async { [weak self] in
            guard let self else { return }
            let n = Self.count(fromBadge: self.badgeLabel())
            DispatchQueue.main.async { self.apply(n) }
        }
    }

    private func apply(_ n: Int) {
        if n > unread {
            record(added: n - unread)
            onNew?(n)
        }
        unread = n
    }

    /// "3" → 3, "99+" → 99, titik/tanda lain → 1, nggak ada angka → 0.
    static func count(fromBadge label: String?) -> Int {
        guard let label, !label.isEmpty else { return 0 }
        return Int(label.filter(\.isNumber)) ?? 1
    }

    // MARK: Jendela WhatsApp (Aksesibilitas)

    private let queue = DispatchQueue(label: "notchku.whatsapp", qos: .userInitiated)

    /// Baca chat belum dibaca dari daftar chat WhatsApp, di belakang layar.
    /// Cuma bisa kalau jendelanya kebuka (boleh di-minimize); kalau nggak, hasilnya kosong.
    func fetchUnreadChats(_ done: @escaping ([UnreadChat]) -> Void) {
        guard AXIsProcessTrusted(),
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first?.processIdentifier
        else { return done([]) }
        queue.async {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 2) // jalan di belakang layar, jadi boleh agak sabar
            let windows = (Self.attribute(kAXWindowsAttribute, of: app) as? [AXUIElement]) ?? []
            let list = windows.lazy.compactMap { Self.find(id: "ChatListView_TableView", in: $0, depth: 0) }.first
            var chats: [UnreadChat] = []
            if let list { Self.collectUnread(in: list, depth: 0, into: &chats) }
            DispatchQueue.main.async { done(chats) }
        }
    }

    /// "Nama, 3 unread messages from …, cuplikan" → (Nama, 3). Cuplikan pesannya dibuang.
    static func unreadChat(fromDescription desc: String) -> UnreadChat? {
        // WhatsApp nyelipin karakter arah teks tak terlihat (LRM, isolate) di depan tiap bagian.
        let invisible = CharacterSet(charactersIn: "\u{200E}\u{200F}\u{2066}\u{2067}\u{2068}\u{2069} ")
        let parts = desc.components(separatedBy: ", ").map { $0.trimmingCharacters(in: invisible) }
        guard parts.count >= 2,
              let seg = parts.dropFirst().first(where: { $0.range(of: #"^\d+ (unread message|pesan belum dibaca)"#, options: [.regularExpression, .caseInsensitive]) != nil }),
              let count = Int(seg.prefix(while: \.isNumber)) else { return nil }
        let name = parts[0]
        return name.isEmpty ? nil : UnreadChat(name: name, count: count)
    }

    private static func find(id: String, in element: AXUIElement, depth: Int) -> AXUIElement? {
        if attribute("AXIdentifier", of: element) as? String == id { return element }
        // Panel isi chat nggak perlu (dan nggak boleh) ditelusuri.
        if depth > 25 || attribute("AXIdentifier", of: element) as? String == "ChatMessagesTableView" { return nil }
        for child in children(of: element) {
            if let found = find(id: id, in: child, depth: depth + 1) { return found }
        }
        return nil
    }

    private static func collectUnread(in element: AXUIElement, depth: Int, into chats: inout [UnreadChat]) {
        guard depth < 6, chats.count < 8 else { return }
        for child in children(of: element) {
            if let desc = attribute(kAXDescriptionAttribute, of: child) as? String,
               let chat = unreadChat(fromDescription: desc), !chats.contains(where: { $0.name == chat.name }) {
                chats.append(chat)
            } else {
                collectUnread(in: child, depth: depth + 1, into: &chats)
            }
        }
    }

    // MARK: Dock (Aksesibilitas)

    private func badgeLabel() -> String? {
        if dockItem == nil { dockItem = findDockItem() }
        guard let item = dockItem else { return nil }
        var value: AnyObject?
        switch AXUIElementCopyAttributeValue(item, "AXStatusLabel" as CFString, &value) {
        case .success: return value as? String
        case .noValue, .attributeUnsupported: return nil   // nggak ada angka merah
        default: dockItem = nil; return nil                 // Dock restart / ikon pindah: cari lagi nanti
        }
    }

    /// Ikon WhatsApp di Dock, dicocokin lewat lokasi app-nya (bukan nama, yang bisa beda bahasa).
    private func findDockItem() -> AXUIElement? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.3) // Dock macet nggak boleh bikin NotchKu ikut macet
        let list = Self.children(of: app).first { Self.attribute(kAXRoleAttribute, of: $0) as? String == kAXListRole }
        return list.flatMap { list in
            Self.children(of: list).first {
                (Self.attribute(kAXURLAttribute, of: $0) as? URL)?.standardizedFileURL == appURL.standardizedFileURL
            }
        }
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        (attribute(kAXChildrenAttribute, of: element) as? [AXUIElement]) ?? []
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
