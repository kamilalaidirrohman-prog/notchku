import SwiftUI
import EventKit

// MARK: - Agenda (tampil di daftar "Hari ini")

struct EventRow: View {
    let event: EKEvent
    let now: Date

    var body: some View {
        let isNow = !event.isAllDay && event.startDate <= now && event.endDate > now
        HStack(spacing: 8) {
            // Selebar lingkaran centang tugas, jadi judul agenda & tugas sejajar.
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color(nsColor: event.calendar?.color ?? .systemGray))
                .frame(width: 3, height: 14)
                .frame(width: 14)
            Text(event.title ?? "(Tanpa judul)")
                .font(.system(size: 12))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(isNow ? "Sampai \(PrayerStyle.clock(event.endDate))" : time)
                .font(.system(size: 11)).monospacedDigit()
                .foregroundStyle(isNow ? good : Ink.secondary)
                .fixedSize()
        }
        .padding(.horizontal, 6)
        .frame(height: 24)
        .help([event.title, event.location].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n"))
        .accessibilityElement(children: .combine)
    }

    private var time: String {
        event.isAllDay ? "Seharian" : "\(PrayerStyle.clock(event.startDate))–\(PrayerStyle.clock(event.endDate))"
    }
}

/// Belum pernah ditanya izin Kalender: ajakan satu baris di atas daftar.
struct CalendarAccessRow: View {
    let store: CalendarStore

    var body: some View {
        HStack {
            Text("Tampilkan agenda di sini").font(.system(size: 12)).foregroundStyle(Ink.secondary)
            Spacer(minLength: 4)
            TextButton("Izinkan Kalender", tint: .white, rest: 0.1) { store.requestAccess() }
        }
        .padding(.leading, 6)
        .frame(height: 28)
    }
}
