import Foundation
import Testing
@testable import NotchKu

@Suite("Lain-lain")
struct MiscTests {
    init() { _ = TestEnv.dataDir }

    @Test func cariClipboardNggakPeduliHurufDanAksen() {
        #expect(ClipboardStore.matches(ClipItem(text: "Rapat Évaluasi Q4"), "evaluasi"))
        #expect(!ClipboardStore.matches(ClipItem(text: "halo"), "dunia"))
        #expect(ClipboardStore.matches(ClipItem(text: "apa aja"), "   "))
        var file = ClipItem(); file.filePaths = ["/Users/x/Laporan Akhir.pdf"]
        #expect(ClipboardStore.matches(file, "laporan"))
        var img = ClipItem(); img.imageFile = "a.png"
        #expect(ClipboardStore.matches(img, "screenshot"))
    }

    @Test func formatUkuranData() {
        #expect(SystemStore.bytes(512) == "512 B")
        #expect(SystemStore.bytes(4_200_000) == "4,2 MB")
        #expect(SystemStore.bytes(320_000) == "320 KB")
    }

    @Test func tugasTelatIkutKeHariIni() {
        let store = TodoStore()
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let mark = "tes-\(UUID().uuidString)"
        store.add(mark, on: yesterday)
        #expect(store.items(on: today).contains { $0.title == mark }, "tugas kemarin yang belum selesai muncul hari ini")
        #expect(store.overdueCount >= 1)
        store.items.filter { $0.title == mark }.forEach(store.remove)
    }
}

@Suite("Disk")
struct DiskTests {
    @Test func batasPeringatan() {
        #expect(SystemStore.diskLevel(available: 50_000_000_000) == .ok)
        #expect(SystemStore.diskLevel(available: 9_999_999_999) == .low)
        #expect(SystemStore.diskLevel(available: 10_000_000_000) == .ok)
        #expect(SystemStore.diskLevel(available: 2_500_000_000) == .critical)
    }

    @Test func formatGB() {
        #expect(Disk.gb(312_400_000_000) == "312")
        #expect(Disk.gb(8_430_000_000) == "8,4")
    }
}

@Suite("Rekap malam")
struct NightlyRecapTests {
    func todo(_ done: Bool) -> TodoItem { TodoItem(title: "t", done: done) }

    @Test func hasilRekap() {
        #expect(NightlyRecap.outcome(for: []) == .none)
        #expect(NightlyRecap.outcome(for: [todo(true), todo(false), todo(false)]) == .left(2))
        #expect(NightlyRecap.outcome(for: [todo(true), todo(true)]) == .allDone(2))
    }

    @Test func jadwalJamSepuluhMalam() {
        let cal = Calendar.current
        let sore = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 21, minute: 59))!
        let malam = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 22, minute: 1))!
        #expect(NightlyRecap.nextFire(after: sore) == cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 22))!)
        #expect(NightlyRecap.nextFire(after: malam) == cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 22))!)
    }

    @Test func cumaSekaliSemalamDanNggakLewatTengahMalam() throws {
        let defaults = try #require(UserDefaults(suiteName: "notchku-test-\(UUID().uuidString)"))
        let recap = NightlyRecap(defaults: defaults)
        var fired = 0
        recap.onFire = { fired += 1 }
        let cal = Calendar.current
        let jam21 = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 21, minute: 30))!
        let jam22 = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 22, minute: 5))!
        let jam23 = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 23, minute: 40))!
        let besokPagi = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 0, minute: 30))!
        #expect(!recap.isDue(now: jam21))
        recap.check(now: jam22)
        recap.check(now: jam23)          // udah ditampilin malam ini → nggak ulang
        #expect(fired == 1)
        #expect(!recap.isDue(now: besokPagi), "lewat tengah malam nggak dikejar")
    }
}

@Suite("Agenda di daftar Hari ini")
struct AgendaListTests {
    @Test func agendaSelesaiCumaHilangDiHariIni() {
        let cal = Calendar.current
        let now = cal.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        let today = cal.startOfDay(for: now)
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        #expect(!CalendarStore.isListed(end: now.addingTimeInterval(-60), on: today, now: now), "udah selesai")
        #expect(CalendarStore.isListed(end: now.addingTimeInterval(60), on: today, now: now), "masih jalan")
        #expect(CalendarStore.isListed(end: yesterday.addingTimeInterval(36_000), on: yesterday, now: now), "hari lain tampil semua")
    }

    /// "Nyala" ikut ngitung waktu Mac tidur (dulu pakai systemUptime yang berhenti pas sleep).
    @Test func lamaNyalaDihitungSejakRestart() {
        #expect(SystemStore.duration(12 * 86_400 + 18 * 3600) == "12h 18j")
        #expect(SystemStore.duration(59) == "0m")
        #expect(SystemStore.duration(-5) == "0m")
    }
}
