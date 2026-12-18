import Foundation
import EventKit

// MARK: - Kalender

final class CalendarStore: ObservableObject {
    let store = EKEventStore()
    @Published var events: [EKEvent] = []
    @Published var status: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    #if DEBUG || NOTCHKU_BENCH
    /// Agenda contoh lagi dipakai: jangan ditimpa status izin yang asli.
    var showingSample = false
    #endif
    private var day = Calendar.current.startOfDay(for: .now)

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.stale = true
            self.reload(for: self.day, force: true)
        }
    }

    /// Agenda hari ini yang udah selesai nggak ditampilin lagi; hari lain tampil semua.
    static func isListed(end: Date, on day: Date, now: Date) -> Bool {
        !Calendar.current.isDate(day, inSameDayAs: now) || end > now
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.reload(for: self.day, force: true)
            }
        }
    }

    private let queue = DispatchQueue(label: "notchku.calendar", qos: .userInitiated)
    private var loadedAt = Date.distantPast
    private var loadedDay: Date?
    private var stale = true

    /// Baca agenda di belakang layar. Kalau hari yang sama baru dibaca < 60 dtk lalu dan nggak ada
    /// perubahan dari Kalender, dilewati — jadi buka notch nggak pernah nunggu EventKit.
    func reload(for day: Date, force: Bool = false) {
        #if DEBUG || NOTCHKU_BENCH
        if showingSample { return }
        #endif
        let target = Calendar.current.startOfDay(for: day)
        self.day = target
        let s = EKEventStore.authorizationStatus(for: .event)
        if s != status { status = s }
        guard status == .fullAccess else { return }
        if !force, !stale, loadedDay == target, Date().timeIntervalSince(loadedAt) < 60 { return }
        stale = false
        loadedDay = target
        loadedAt = Date()
        let store = self.store
        queue.async { [weak self] in
            let end = Calendar.current.date(byAdding: .day, value: 1, to: target)!
            let predicate = store.predicateForEvents(withStart: target, end: end, calendars: nil)
            let list = store.events(matching: predicate).sorted {
                if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
                return $0.startDate < $1.startDate
            }
            DispatchQueue.main.async {
                guard let self, self.day == target else { return } // udah pindah hari lain
                self.events = list
            }
        }
    }
}
