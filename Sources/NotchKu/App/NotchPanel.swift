import AppKit
import SwiftUI

/// Hosting view yang langsung nerima klik pertama, walaupun panelnya belum aktif.
/// Tanpa ini, klik pertama ke notch kadang cuma "ngaktifin" panel dan tombolnya nggak kepencet.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Panel tanpa border yang bisa menerima ketikan tanpa mengaktifkan app (biar app lain tetap fokus).
final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Isi daftar yang bisa digulir nolak klik pertama selama panel belum jadi jendela kunci, jadi tugas
    /// yang langsung diklik habis notch kebuka nggak kecentang. Jadiin jendela kunci dulu, baru kliknya diterusin.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, !isKeyWindow { makeKey() }
        super.sendEvent(event)
    }
}
