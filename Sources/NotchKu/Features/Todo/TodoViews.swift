import SwiftUI
import EventKit

// MARK: - Hari ini: agenda + tugas dalam satu daftar

struct TodayColumn: View {
    @EnvironmentObject var model: NotchModel
    @ObservedObject var todos: TodoStore
    @ObservedObject var calendar: CalendarStore
    @Environment(\.notchVisible) private var notchVisible
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WeekStrip(store: todos)
            // Dicek tiap menit: agenda hari ini yang udah selesai hilang sendiri, tugas naik.
            TimelineView(liveSchedule(every: 60, visible: notchVisible)) { ctx in
                list(now: ctx.date)
            }
            .id(model.selectedDay)
            .transition(.opacity)
            .frame(maxHeight: .infinity)
            field
        }
    }

    private func list(now: Date) -> some View {
        let day = model.selectedDay
        let tasks = todos.items(on: day)
        let events = calendar.events.filter { CalendarStore.isListed(end: $0.endDate, on: day, now: now) }
        return Group {
            if tasks.isEmpty && events.isEmpty && calendar.status != .notDetermined {
                emptyState(isToday: Calendar.current.isDateInToday(day))
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        if calendar.status == .notDetermined { CalendarAccessRow(store: calendar) }
                        ForEach(events, id: \.occurrenceID) { EventRow(event: $0, now: now) }
                        ForEach(tasks) { item in
                            TodoRow(item: item, store: todos, overdue: item.day < day && !item.done)
                                .transition(.opacity)
                        }
                    }
                    .padding(.bottom, 10)
                }
                .fadeOutBottom(6)
            }
        }
    }

    @ViewBuilder
    private func emptyState(isToday: Bool) -> some View {
        if calendar.status == .denied || calendar.status == .writeOnly {
            VStack(spacing: 6) {
                Text("Belum ada tugas. Agenda butuh akses Kalender.")
                    .font(.system(size: 12)).foregroundStyle(Ink.tertiary)
                TextButton("Buka Pengaturan", tint: .white, rest: 0.1) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Empty(text: isToday ? "Nggak ada agenda atau tugas hari ini" : "Nggak ada agenda atau tugas")
        }
    }

    private var field: some View {
        let day = model.selectedDay
        let isToday = Calendar.current.isDateInToday(day)
        let left = isToday ? todos.remainingToday : todos.pendingCount(on: day)
        return HStack(spacing: 6) {
            TextField(isToday ? "Tambah tugas"
                              : "Tambah tugas untuk \(day.formatted(.dateTime.weekday(.abbreviated).day().locale(idLocale)))",
                      text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($focused)
                .onSubmit {
                    withAnimation(Motion.change) { todos.add(draft, on: day) }
                    draft = ""
                    focused = true
                }
            if left > 0 && !focused {
                Text("\(left) belum selesai")
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(Ink.tertiary)
                    .contentTransition(.numericText())
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.white.opacity(focused ? 0.14 : 0.08)))
        .contentShape(Rectangle())
        .onTapGesture { focusNotchPanel(); focused = true }
        .animation(Motion.hover, value: focused)
    }
}

struct WeekStrip: View {
    @EnvironmentObject var model: NotchModel
    @ObservedObject var store: TodoStore
    @Namespace private var ns
    @State private var direction: Edge = .trailing

    private var days: [Date] {
        let start = weekCalendar.dateInterval(of: .weekOfYear, for: model.selectedDay)?.start ?? model.selectedDay
        return (0..<7).compactMap { weekCalendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        let weekKey = days.first ?? .now
        HStack(spacing: 0) {
            chevron("chevron.left", by: -7)
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { d in
                    DayChip(day: d,
                            selected: Calendar.current.isDate(d, inSameDayAs: model.selectedDay),
                            hasTasks: store.pendingCount(on: d) > 0,
                            ns: ns) {
                        withAnimation(Motion.change) { model.selectedDay = d }
                    }
                }
            }
            .id(weekKey)
            .transition(.push(from: direction))
            .frame(maxWidth: .infinity)
            .clipped()
            chevron("chevron.right", by: 7)
        }
        .frame(height: DayChip.height)
    }

    private func chevron(_ name: String, by days: Int) -> some View {
        Button {
            direction = days > 0 ? .trailing : .leading
            withAnimation(NotchModel.pageSpring) {
                model.selectedDay = Calendar.current.date(byAdding: .day, value: days, to: model.selectedDay)!
            }
        } label: {
            Image(systemName: name)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Ink.secondary)
                .frame(width: 18, height: DayChip.height)
        }
        .buttonStyle(NotchButtonStyle())
        .help(days > 0 ? "Minggu depan" : "Minggu lalu")
        .accessibilityLabel(days > 0 ? "Minggu depan" : "Minggu lalu")
    }
}

/// Satu hari di baris minggu: nama hari kecil di atas, tanggal di bawah (kayak kalender iPhone).
struct DayChip: View {
    static let height: CGFloat = 36
    let day: Date
    let selected: Bool
    let hasTasks: Bool
    let ns: Namespace.ID
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let isToday = Calendar.current.isDateInToday(day)
        Button(action: action) {
            VStack(spacing: 0) {
                Text(day.formatted(.dateTime.weekday(.abbreviated).locale(idLocale)))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(selected ? Color.black.opacity(0.6) : isToday ? accent : Ink.tertiary)
                Text(day.formatted(.dateTime.day()))
                    .font(.system(size: 13.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(selected ? Color.black : isToday ? accent : .white)
            }
            .lineLimit(1)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            // Titik = masih ada tugas di hari itu.
            .overlay(alignment: .bottom) {
                Circle()
                    .fill(selected ? Color.black.opacity(0.6) : accent)
                    .frame(width: 3, height: 3)
                    .padding(.bottom, 3)
                    .opacity(hasTasks ? 1 : 0)
            }
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white)
                        .matchedGeometryEffect(id: "selectedDay", in: ns)
                } else if hovering {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.1))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.hover) { hovering = h } }
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(idLocale)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(hasTasks ? "Masih ada tugas" : "")
    }
}

struct TodoRow: View {
    let item: TodoItem
    let store: TodoStore
    var overdue = false
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            // Cuma gambar; yang nangkep klik seluruh baris (lihat onTapGesture di bawah).
            ZStack {
                Circle().strokeBorder(Color.white.opacity(item.done ? 0 : (hovering ? 0.8 : 0.5)), lineWidth: 1.4)
                if item.done {
                    Circle().fill(Color.green)
                    Image(systemName: "checkmark").font(.system(size: 7, weight: .heavy)).foregroundStyle(.black)
                }
            }
            .frame(width: 14, height: 14)

            Text(item.title)
                .font(.system(size: 12))
                .strikethrough(item.done, color: .white.opacity(0.4))
                .foregroundStyle(item.done ? Ink.tertiary : .white)
                .lineLimit(1)

            if overdue {
                Text(item.day.formatted(.dateTime.day().month(.abbreviated).locale(idLocale)))
                    .font(.system(size: 11))
                    .foregroundStyle(bad)
            }
            Spacer(minLength: 0)
            Button { withAnimation(.smooth(duration: 0.25)) { store.remove(item) } } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Ink.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(NotchButtonStyle(radius: 6))
            .help("Hapus tugas")
            .opacity(hovering ? 1 : 0)
        }
        .padding(.leading, 6).padding(.trailing, 1)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Color.white.opacity(hovering ? 0.06 : 0)))
        // Klik di mana aja di baris (lingkaran, judul, ruang kosong) = centang/batal centang.
        // Sebelumnya cuma garis lingkaran 1,4 px yang bisa diklik.
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.enter) { store.toggle(item) } }
        .onHover { h in withAnimation(Motion.hover) { hovering = h } }
        .help(item.done ? "Klik buat batal centang" : "Klik buat centang")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(item.done ? "Selesai" : "Belum")
    }
}

/// Info kecil di sayap kanan notch saat tertutup.
struct CollapsedBadge: View {
    @ObservedObject var todos: TodoStore

    var body: some View {
        let n = todos.remainingToday
        Group {
            if n > 0 {
                Text("\(n)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(Circle().fill(Color.white.opacity(0.85)))
                    .help("\(n) tugas lagi hari ini")
            } else {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(Color.green.opacity(0.8))
            }
        }
        .contentTransition(.numericText())
    }
}

/// Kartu rekap malam pas semua tugas hari ini udah dicentang.
struct CelebrationCard: View {
    let count: Int

    var body: some View {
        VStack(spacing: 2) {
            Text("Semua \(count) tugas hari ini beres")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Text("Istirahat yang enak ya")
                .font(.system(size: 11))
                .foregroundStyle(Ink.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
