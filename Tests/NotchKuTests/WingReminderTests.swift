import Foundation
import Testing
@testable import NotchKu

@Suite("Pengingat sayap")
struct WingReminderTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func event(_ key: String, inMinutes m: Double) -> AgendaReminder.Upcoming {
        .init(key: key, title: key, start: now.addingTimeInterval(m * 60))
    }

    @Test func tahapPengingatAgenda() {
        #expect(AgendaReminder.stage(minutesLeft: 90) == 0)
        #expect(AgendaReminder.stage(minutesLeft: 60) == 1)
        #expect(AgendaReminder.stage(minutesLeft: 6) == 1)
        #expect(AgendaReminder.stage(minutesLeft: 5) == 2)
    }

    @Test func agendaSejamLagiDiingetinSekaliPerTahap() {
        let rapat = event("rapat", inMinutes: 40)
        let first = AgendaReminder.next(in: [rapat], now: now, shown: [:])
        #expect(first?.0.key == "rapat" && first?.minutes == 40 && first?.stage == 1)
        // Tahap 1 udah ditampilin → nggak diulang sampai tinggal ≤ 5 menit.
        #expect(AgendaReminder.next(in: [rapat], now: now, shown: ["rapat": 1]) == nil)
        let soon = event("rapat", inMinutes: 4)
        #expect(AgendaReminder.next(in: [soon], now: now, shown: ["rapat": 1])?.stage == 2)
        #expect(AgendaReminder.next(in: [soon], now: now, shown: ["rapat": 2]) == nil)
    }

    @Test func agendaPalingDekatDuluan() {
        let list = [event("sore", inMinutes: 50), event("bentar", inMinutes: 20), event("jauh", inMinutes: 120)]
        #expect(AgendaReminder.next(in: list, now: now, shown: [:])?.0.key == "bentar")
        #expect(AgendaReminder.next(in: list, now: now, shown: ["bentar": 1])?.0.key == "sore")
    }

    @Test func lamaSayapNotifDipersingkat() {
        #expect(NotchModel.whatsappSeconds == 2.5)
        #expect(NotchModel.prayerSoonSeconds == 4)
        #expect(NotchModel.prayerNowSeconds == 10)
    }

    @Test func angkaBadgeWhatsApp() {
        #expect(WhatsAppWatcher.count(fromBadge: nil) == 0)
        #expect(WhatsAppWatcher.count(fromBadge: "") == 0)
        #expect(WhatsAppWatcher.count(fromBadge: "7") == 7)
        #expect(WhatsAppWatcher.count(fromBadge: "99+") == 99)
        #expect(WhatsAppWatcher.count(fromBadge: "•") == 1)
    }
}

@Suite("Baca chat WhatsApp")
struct WhatsAppChatParseTests {
    @Test func ambilNamaDanJumlahTanpaIsiPesan() {
        let c = WhatsAppWatcher.unreadChat(fromDescription: "\u{200E}Budi, 3 unread messages from Budi, besok jadi?")
        #expect(c == .init(name: "Budi", count: 3))
        // Bentuk asli dari WhatsApp: ada penanda arah teks tak terlihat di depan angka.
        #expect(WhatsAppWatcher.unreadChat(fromDescription: "\u{200E}Grup 2, \u{200E}3 unread messages from Grup 2, \u{2068}x\u{2069}")
                == .init(name: "Grup 2", count: 3))
        #expect(WhatsAppWatcher.unreadChat(fromDescription: "Grup, 1 unread message, halo") == .init(name: "Grup", count: 1))
        #expect(WhatsAppWatcher.unreadChat(fromDescription: "Ibu, 2 pesan belum dibaca dari Ibu, x") == .init(name: "Ibu", count: 2))
    }

    @Test func barisBiasaDiabaikan() {
        #expect(WhatsAppWatcher.unreadChat(fromDescription: "Budi") == nil)
        #expect(WhatsAppWatcher.unreadChat(fromDescription: "Archived, 4 unread archived chats") == nil)
        #expect(WhatsAppWatcher.unreadChat(fromDescription: "Unread, 1 unread chat") == nil)
    }
}
