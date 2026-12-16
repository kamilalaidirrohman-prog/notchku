import Foundation
import EventKit

extension EKEvent {
    /// Agenda berulang punya id sama di tiap kejadian, jadi dibedain pakai jam mulainya.
    var occurrenceID: String { "\(calendarItemIdentifier)@\(startDate.timeIntervalSince1970)" }
}

/// Ngingetin agenda kalender yang sebentar lagi mulai: sekali pas tinggal ≤ 1 jam,
/// sekali lagi pas tinggal ≤ 5 menit. Dicek tiap menit (EventKit dibaca di belakang layar).
final class AgendaReminder {
    struct Upcoming: Equatable {
        let key: String      // id agenda + jam mulai (agenda berulang punya id sama)
        let title: String
        let start: Date
    }

    static let earlyMinutes = 60
    static let lastMinutes = 5

    /// Dipanggil dengan judul agenda & sisa menit. Balikin false kalau belum bisa ditampilin
    /// (mis. notch lagi kebuka) → dicoba lagi menit berikutnya.
    var onRemind: ((String, Int) -> Bool)?

    private let store: EKEventStore
    private let queue = DispatchQueue(label: "notchku.agenda", qos: .utility)
    private var timer: Timer?
    /// key → tahap pengingat yang udah ditampilin (1 = ≤1 jam, 2 = ≤5 menit).
    private var shown: [String: Int] = [:]

    init(store: EKEventStore) {
        self.store = store
        timer = .every(60, tolerance: 10) { [weak self] _ in self?.check() }
    }

    /// Tahap pengingat buat sisa waktu segini (0 = belum waktunya).
    static func stage(minutesLeft m: Int) -> Int {
        m <= lastMinutes ? 2 : (m <= earlyMinutes ? 1 : 0)
    }

    /// Agenda paling dekat yang tahapnya belum pernah ditampilin.
    static func next(in events: [Upcoming], now: Date, shown: [String: Int]) -> (Upcoming, minutes: Int, stage: Int)? {
        for e in events.sorted(by: { $0.start < $1.start }) where e.start > now {
            let m = Int((e.start.timeIntervalSince(now) / 60).rounded(.up))
            let s = stage(minutesLeft: m)
            if s > (shown[e.key] ?? 0) { return (e, m, s) }
        }
        return nil
    }

    func check() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        let store = self.store
        queue.async { [weak self] in
            let now = Date()
            let end = now.addingTimeInterval(Double(Self.earlyMinutes + 1) * 60)
            let upcoming = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil))
                .filter { !$0.isAllDay && $0.startDate > now }
                .map { Upcoming(key: $0.occurrenceID,
                                title: $0.title ?? "Agenda", start: $0.startDate) }
            DispatchQueue.main.async { self?.remind(from: upcoming, now: now) }
        }
    }

    private func remind(from upcoming: [Upcoming], now: Date) {
        // Lupain agenda yang udah lewat biar catatannya nggak numpuk.
        let alive = Set(upcoming.map(\.key))
        shown = shown.filter { alive.contains($0.key) }
        guard let (e, minutes, stage) = Self.next(in: upcoming, now: now, shown: shown) else { return }
        // Dicatat per tahap: agenda yang baru ketahuan pas tinggal ≤ 5 menit cukup diingetin sekali.
        if onRemind?(e.title, minutes) == true { shown[e.key] = stage }
    }
}
