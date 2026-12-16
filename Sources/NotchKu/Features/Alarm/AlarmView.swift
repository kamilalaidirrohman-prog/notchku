import SwiftUI


// MARK: - Halaman 3: Alarm

struct AlarmPage: View {
    @ObservedObject var store: AlarmStore
    /// Form di kanan: nil = ketutup (yang kelihatan jadwal sholat).
    @State private var form: AlarmFormMode?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AlarmList(store: store, form: $form).frame(width: 272)
            ColumnDivider()
            ZStack(alignment: .top) {
                if let mode = form {
                    AlarmForm(store: store, mode: mode) { show(nil) }
                        .id(mode)
                        .transition(.opacity)
                } else {
                    PrayerList().transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onExitCommand { show(nil) }
        .onChange(of: store.alarms) { _, alarms in
            // Alarm yang lagi diedit keburu dihapus: tutup formnya.
            if case .edit(let a) = form, !alarms.contains(where: { $0.id == a.id }) { show(nil) }
        }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.environment["NOTCHKU_ALARMFORM"] == "1" { form = .new } }
        #endif
    }

    private func show(_ mode: AlarmFormMode?) { withAnimation(Motion.enter) { form = mode } }
}

enum AlarmFormMode: Hashable {
    case new
    case edit(Alarm)

    static func == (a: Self, b: Self) -> Bool { a.alarmID == b.alarmID }
    func hash(into h: inout Hasher) { h.combine(alarmID) }

    var alarmID: UUID? {
        if case .edit(let a) = self { return a.id }
        return nil
    }
}

private struct AlarmList: View {
    @ObservedObject var store: AlarmStore
    @Binding var form: AlarmFormMode?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Daftar alarm") {
                if store.snoozedUntil != nil {
                    TextButton("Batal tunda") { store.cancelSnooze() }
                        .help("Batalin alarm yang lagi ditunda")
                }
                TextButton("+ Alarm baru", tint: accent, rest: 0.08) { withAnimation(Motion.enter) { form = .new } }
                    .disabled(form == .new)
                    .opacity(form == .new ? 0.4 : 1)
            }
            if let m = store.missed {
                HStack(spacing: 6) {
                    Image(systemName: "alarm.waves.left.and.right").font(.system(size: 10, weight: .semibold))
                    Text("Kelewat \(m.time) · \(m.label)").lineLimit(1)
                    Spacer(minLength: 0)
                    IconButton(icon: "xmark", help: "Tutup", tint: bad) { withAnimation(Motion.enter) { store.missed = nil } }
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color(red: 0.94, green: 0.58, blue: 0.58))
                .padding(.leading, 8)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.red.opacity(0.12)))
                .transition(.opacity)
            }
            if store.alarms.isEmpty {
                Empty(text: "Belum ada alarm")
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 2) {
                        ForEach(store.alarms) { a in
                            AlarmRow(alarm: a, store: store, isEditing: form?.alarmID == a.id) {
                                withAnimation(Motion.enter) { form = form?.alarmID == a.id ? nil : .edit(a) }
                            }
                            .transition(.opacity)
                        }
                    }
                    .padding(.bottom, 14)
                }
                .fadeOutBottom(14)
            }
            HStack(spacing: 6) {
                Text("Ingatkan dalam").font(.system(size: 11.5)).foregroundStyle(Ink.secondary)
                Spacer(minLength: 0)
                ForEach([10, 30, 60], id: \.self) { m in
                    TextButton(m == 60 ? "1 jam" : "\(m) mnt", tint: .white, rest: 0.08) {
                        withAnimation(Motion.change) { store.addQuick(minutes: m) }
                    }
                    .monospacedDigit()
                }
            }
        }
    }
}

private struct AlarmRow: View {
    let alarm: Alarm
    let store: AlarmStore
    let isEditing: Bool
    let onEdit: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Text(alarm.timeText)
                .font(.system(size: 18, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(alarm.enabled ? .white : Ink.tertiary)
            Text("\(alarm.displayLabel) · \(alarm.daysText)")
                .font(.system(size: 11.5))
                .foregroundStyle(alarm.enabled ? Ink.secondary : Ink.tertiary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if hovering {
                Button { withAnimation(.smooth(duration: 0.25)) { store.remove(alarm) } } label: {
                    Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(Ink.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(NotchButtonStyle())
                .help("Hapus alarm")
                .transition(.opacity)
            }
            NotchSwitch(isOn: alarm.enabled, label: "Alarm \(alarm.timeText) \(alarm.displayLabel)") { on in
                withAnimation(.smooth(duration: 0.2)) { store.setEnabled(alarm, on) }
            }
            .help(alarm.enabled ? "Matikan alarm" : "Nyalakan alarm")
        }
        .padding(.leading, 8).padding(.trailing, 2)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(isEditing ? warn.opacity(0.14) : Color.white.opacity(hovering ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Motion.hover) { hovering = h } }
        .onTapGesture { onEdit() }
        .help("Klik buat edit")
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Edit", onEdit)
        .accessibilityAction(named: "Hapus") { store.remove(alarm) }
        .contextMenu {
            Button("Edit") { onEdit() }
            Button(alarm.enabled ? "Matikan" : "Nyalakan") { store.setEnabled(alarm, !alarm.enabled) }
            Divider()
            Button("Hapus") { withAnimation(.smooth(duration: 0.25)) { store.remove(alarm) } }
        }
    }
}

private struct AlarmForm: View {
    let store: AlarmStore
    let mode: AlarmFormMode
    let close: () -> Void

    @State private var time = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
    @State private var label = ""
    @State private var days: Set<Int> = []
    @State private var sound: AlarmSound = .glass
    @FocusState private var labelFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: mode == .new ? "Alarm baru" : "Edit alarm") {
                IconButton(icon: "xmark", help: "Tutup tanpa simpan (Esc)", action: close)
            }
            HStack(spacing: 8) {
                DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.stepperField)
                    .labelsHidden()
                    .environment(\.locale, idLocale)
                    .font(.system(size: 14))
                    .fixedSize()
                Spacer(minLength: 0)
                Menu {
                    ForEach(AlarmSound.allCases, id: \.self) { s in
                        Button { sound = s; store.preview(s) } label: {
                            if s == sound { Label(s.title, systemImage: "checkmark") } else { Text(s.title) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text("Bunyi: \(sound.title)").font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                }
                .menuStyle(.button)
                .buttonStyle(NotchButtonStyle(rest: 0.08))
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Pilih bunyi (bakal diputer contohnya)")
            }
            TextField("Nama alarm (opsional)", text: $label)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($labelFocused)
                .onSubmit(save)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(labelFocused ? 0.14 : 0.08)))
                .contentShape(Rectangle())
                .onTapGesture { focusNotchPanel(); labelFocused = true }
            HStack(spacing: 0) {
                ForEach(Alarm.weekOrder, id: \.self) { d in
                    let on = days.contains(d)
                    Button { withAnimation(Motion.hover) { if on { days.remove(d) } else { days.insert(d) } } } label: {
                        Text(Alarm.letters[d]!)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(on ? onWarn : Ink.secondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(on ? warn : Color.white.opacity(0.1)))
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(Alarm.shortNames[d]!)
                    .accessibilityLabel(Alarm.shortNames[d]!)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            HStack(spacing: 6) {
                Text(days.isEmpty ? "Bunyi sekali" : "Berulang")
                    .font(.system(size: 11.5)).foregroundStyle(Ink.secondary)
                Spacer(minLength: 0)
                Button(action: save) {
                    Text("Simpan")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(onWarn)
                        .padding(.horizontal, 16)
                        .frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(warn))
                }
                .buttonStyle(NotchButtonStyle(radius: 8))
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard case .edit(let a) = mode else { return }
        time = Calendar.current.date(bySettingHour: a.hour, minute: a.minute, second: 0, of: .now) ?? .now
        label = a.label
        days = a.days
        sound = a.sound
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let h = c.hour ?? 0, m = c.minute ?? 0
        let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
        withAnimation(Motion.change) {
            if case .edit(var a) = mode {
                a.hour = h; a.minute = m; a.label = name; a.days = days; a.sound = sound
                store.update(a)
            } else {
                store.add(Alarm(hour: h, minute: m, label: name, days: days, sound: sound))
            }
        }
        close()
    }
}

// MARK: - Judul header

struct AlarmHeaderTitle: View {
    @ObservedObject var store: AlarmStore
    @Environment(\.notchVisible) private var notchVisible

    var body: some View {
        TimelineView(liveSchedule(every: 30, visible: notchVisible)) { _ in
            HStack(spacing: 6) {
                Text("Alarm").font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Ink.secondary)
            }
        }
    }

    private var subtitle: String {
        if let until = store.snoozedUntil {
            return "tunda \(until.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute().locale(idLocale)))"
        }
        guard let next = store.nextFireDate else { return "" }
        let mins = max(Int(ceil(next.timeIntervalSinceNow / 60)), 0)
        if mins < 1 { return "sebentar lagi" }
        if mins < 60 { return "\(mins)m lagi" }
        if mins < 24 * 60 { return "\(mins / 60)j \(mins % 60)m lagi" }
        return "\(mins / (24 * 60))h lagi"
    }
}
