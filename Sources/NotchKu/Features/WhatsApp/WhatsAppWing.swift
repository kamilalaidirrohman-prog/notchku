import SwiftUI

/// Ikon asli WhatsApp dari app-nya, diambil sekali.
private let whatsappIcon: NSImage? = NSWorkspace.shared
    .urlForApplication(withBundleIdentifier: WhatsAppWatcher.bundleID)
    .map { NSWorkspace.shared.icon(forFile: $0.path) }

/// Sayap kiri pas ngintip karena chat baru: logo WhatsApp.
struct WhatsAppIcon: View {
    var body: some View {
        Group {
            if let icon = whatsappIcon {
                Image(nsImage: icon).resizable().frame(width: 22, height: 22)
            } else {
                Image(systemName: "message.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(good)
            }
        }
        .accessibilityLabel("WhatsApp")
    }
}

/// Sayap kanan pas ngintip karena chat baru: jumlah chat belum dibaca.
struct WhatsAppCount: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.system(size: 13.5, weight: .semibold, design: .rounded)).monospacedDigit()
            .foregroundStyle(good)
            .contentTransition(.numericText())
            .accessibilityLabel("\(count) chat WhatsApp belum dibaca")
    }
}

/// Kartu yang muncul pas sayap WhatsApp di-hover: siapa aja yang belum dibaca (kalau jendela
/// WhatsApp kebuka) + kapan aja chat baru masuk hari ini. Isi pesan nggak pernah ditampilin.
struct WhatsAppLogCard: View {
    let log: [WhatsAppWatcher.LogEntry]
    let chats: [WhatsAppWatcher.UnreadChat]
    let unread: Int

    /// Perkiraan ukuran maksimal, buat area hover di AppDelegate.
    static let size = CGSize(width: 250, height: 190)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(chats.isEmpty ? "WhatsApp hari ini" : "Belum dibaca").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(chats.isEmpty ? "\(unread) chat belum dibaca" : "\(chats.map(\.count).reduce(0, +)) pesan").font(.system(size: 11)).foregroundStyle(Ink.tertiary)
            }
            .padding(.bottom, 6)
            if chats.isEmpty {
                if log.isEmpty {
                    row { Text("Belum ada catatan hari ini").foregroundStyle(Ink.tertiary) }
                }
                ForEach(Array(log.suffix(4).reversed().enumerated()), id: \.offset) { _, e in
                    row {
                        Text("+\(e.added) chat baru")
                        Spacer()
                        Text(e.time.formatted(.dateTime.hour().minute().locale(idLocale)))
                            .foregroundStyle(Ink.tertiary).monospacedDigit()
                    }
                }
            } else {
                ForEach(chats.prefix(5)) { c in
                    row {
                        Text(c.name).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 8)
                        Text("\(c.count)")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded)).monospacedDigit()
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Capsule().fill(good.opacity(0.22)))
                            .foregroundStyle(good)
                    }
                }
                if let last = log.last {
                    Text("Chat terakhir masuk \(last.time.formatted(.dateTime.hour().minute().locale(idLocale)))")
                        .font(.system(size: 10.5)).foregroundStyle(Ink.tertiary)
                        .padding(.top, 6)
                }
            }
        }
        .wingCard(width: Self.size.width)
    }

    private func row<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack { content() }
            .padding(.vertical, 5)
            .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.06)).frame(height: 0.5) }
    }
}
