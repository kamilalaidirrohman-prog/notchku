import SwiftUI

/// Geseran jari yang lagi berlangsung (px), 0 kalau nggak lagi swipe. Dipisah dari `NotchModel`
/// biar tiap gerakan jari cuma ngegeser pager, bukan ngitung ulang semua kolom.
final class SwipeState: ObservableObject {
    @Published var offset: CGFloat = 0
}

final class NotchModel: ObservableObject {
    static let expandedSize = CGSize(width: 560, height: 214)
    static let pageCount = 4

    /// Sayap kiri/kanan notch saat tertutup (tempat robot & info kecil).
    static let wing: CGFloat = 40
    static let robotHeight: CGFloat = 16
    static var robotWidth: CGFloat { RobotFace.width(for: robotHeight) }

    /// True sebentar saat robot "ngintip" dari notch tertutup karena ada kejadian.
    @Published var peeking = false { didSet { updateRobotVisibility() } }
    private var peekWork: DispatchWorkItem?

    /// Peringatan sistem yang lagi ditampilin di sayap (selama ngintip).
    @Published var alert: SystemAlert?

    /// Jumlah chat WhatsApp yang lagi ditampilin di sayap kiri (selama ngintip).
    @Published var whatsapp: Int?
    /// Lagi ngintip soal to-do: sayap kiri ikon checklist, kanan sisa tugas.
    @Published var todoPeek = false
    /// Ikon kejadian di sayap kanan saat robot bereaksi (copy, file masuk).
    @Published var eventIcon: String?
    /// Kursor lagi di atas sayap WhatsApp → sayap ditahan & kartu log ditampilin.
    @Published private(set) var whatsappHover = false
    /// Chat belum dibaca dari jendela WhatsApp (kosong kalau jendelanya ketutup).
    @Published private(set) var whatsappChats: [WhatsAppWatcher.UnreadChat] = []

    /// Waktu sholat yang lagi ditampilin di sayap (didahulukan dari semua sayap lain).
    @Published private(set) var prayer: PrayerPeek?
    /// Kursor di atas sayap sholat → kartu jadwal hari ini + bisa diklik buat nutup.
    @Published private(set) var prayerHover = false
    /// Naik tiap jadwal dihitung ulang, biar chip & strip sholat ikut kegambar ulang.
    @Published private(set) var prayerScheduleVersion = 0

    /// Sayap kiri selalu cuma satu ikon (robot / logo WA / checklist / ikon sholat), jadi tetap
    /// sempit dan nggak nabrak menu app di menubar kiri. Teks & angka semuanya di sayap kanan.
    var leftWing: CGFloat { whatsapp != nil && prayer == nil ? 46 : Self.wing }

    /// Sayap kanan selebar isinya sendiri (dulu kiri ikut dilebarin biar simetris).
    var rightWing: CGFloat {
        if prayer != nil { return 104 }
        if let alert { return alert.hasTitle ? 112 : 78 }
        return whatsapp == nil ? Self.wing : 46
    }

    /// Sayap kiri & kanan beda lebar: bentuk notch digeser segini biar bagian tengahnya
    /// tetap pas nutup notch fisik.
    var wingShift: CGFloat {
        celebration == nil && peeking ? (rightWing - leftWing) / 2 : 0
    }

    /// Notch tertutup polos seukuran notch asli; melebar (punya sayap) cuma saat robot ngintip.
    var collapsedSize: CGSize {
        // Kartu perayaan rekap malam: notch kebuka sedikit ke bawah.
        if celebration != nil { return CGSize(width: 400, height: notchSize.height + 50) }
        return CGSize(width: notchSize.width + (peeking ? leftWing + rightWing : 0), height: notchSize.height)
    }

    // MARK: Rekap to-do malam

    let recap = NightlyRecap()
    /// Lagi nampilin kartu "semua beres": isinya jumlah tugas hari ini.
    @Published var celebration: Int?
    /// Rekap jatuh pas notch lagi kebuka → ditampilin begitu notch nutup.
    private var pendingRecap = false

    private func runRecap() {
        guard !isExpanded, ringing == nil else { pendingRecap = true; return }
        pendingRecap = false
        let today = Calendar.current.startOfDay(for: .now)
        presentRecap(NightlyRecap.outcome(for: todos.items(on: today)))
    }

    func presentRecap(_ outcome: NightlyRecap.Outcome) {
        switch outcome {
        case .none:
            break
        case .left(let n):
            // Hover notch-nya langsung buka daftar tugas hari ini.
            page = 0
            selectedDay = Calendar.current.startOfDay(for: .now)
            showAlert(.tasksLeft(n))
        case .allDone(let n):
            withAnimation(Self.openSpring) { celebration = n }
            robot.react(.love, for: 6, sparkle: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) { [weak self] in
                withAnimation(Self.closeSpring) { self?.celebration = nil }
            }
        }
    }

    /// Kapan ngintip yang sekarang selesai — reaksi pendek nggak boleh motong ngintip yang lebih panjang.
    private var peekUntil = Date.distantPast

    /// Sisa waktu setelah durasi ngintip, buat animasi sayap nutup.
    static let peekTail = 0.8
    /// Lama sayap tampil (total, termasuk `peekTail`).
    static let whatsappSeconds = 2.5
    static let prayerSoonSeconds = 4.0
    static let prayerNowSeconds = 10.0

    func peek(for seconds: Double) {
        guard !isExpanded else { return }
        let end = Date().addingTimeInterval(seconds + Self.peekTail)
        if peeking && end <= peekUntil { return }
        peekUntil = end
        peekWork?.cancel()
        if !peeking { withAnimation(Self.openSpring) { peeking = true } }
        let work = DispatchWorkItem { [weak self] in self?.finishPeek() }
        peekWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds + Self.peekTail, execute: work)
    }

    /// Tutup ngintip sekarang juga (mis. tunda dibatalin, sayap sholat diklik).
    func endPeek() {
        peekWork?.cancel()
        peekUntil = .distantPast
        finishPeek()
    }

    /// Satu-satunya jalan sayap ditutup: semua isi sayap dibersihin dalam satu animasi,
    /// lalu giliran yang tadi nunggu (chat WhatsApp, terus peringatan) ditampilin satu-satu.
    /// Nggak ada yang nunggu tapi alarm lagi ditunda → hitung mundurnya balik lagi.
    private func finishPeek() {
        let wa = pendingWhatsApp, a = wa == nil ? pendingAlert : nil
        pendingWhatsApp = nil
        if wa == nil { pendingAlert = nil }
        withAnimation(Self.closeSpring) {
            peeking = false
            alert = nil; whatsapp = nil; whatsappHover = false
            todoPeek = false; eventIcon = nil
            prayer = nil; prayerHover = false
        }
        guard wa != nil || a != nil || alarms.snoozedUntil != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            if let wa { self?.showWhatsApp(wa) } else if let a { self?.showAlert(a) } else { self?.showSnooze() }
        }
    }

    /// Hitung mundur alarm yang ditunda: prioritas paling rendah, cuma tampil pas sayapnya kosong.
    private func showSnooze() {
        guard !isExpanded, !peeking, ringing == nil, let until = alarms.snoozedUntil else { return }
        let left = until.timeIntervalSinceNow
        guard left > 1 else { return }
        withAnimation(Self.openSpring) { alert = .alarmSnoozed(until) }
        peek(for: left - 1)
    }

    /// Sayapnya lagi dipakai hitung mundur tunda? Kosongin biar yang baru dapet giliran & durasinya sendiri.
    private func yieldSnooze() {
        guard case .alarmSnoozed = alert else { return }
        alert = nil
        peekUntil = .distantPast
    }

    /// Kursor lagi di atas sayap/kartunya: ngintip ditahan sampai kursor pergi.
    private func holdPeek() {
        peekWork?.cancel()
        peekUntil = .distantFuture
    }

    /// Kursor pergi dari sayap: ngintip lanjut, tutup setelah `seconds`.
    private func releasePeek(after seconds: Double) {
        peekUntil = .distantPast
        peek(for: seconds)
    }

    /// Pegas utama: dipakai buat buka notch & pindah halaman biar rasanya konsisten.
    // Ease in-out murni (pelan di awal, cepat di tengah, pelan di akhir), tanpa mantul.
    // Buka: langsung gerak di awal (nggak ada jeda "ngumpulin tenaga"), melambat halus di akhir.
    static let openSpring = Animation.timingCurve(0.22, 0.75, 0.2, 1, duration: 0.34)
    // Tutup: ease in-out singkat, tetap halus tanpa mantul.
    static let closeSpring = Animation.timingCurve(0.45, 0, 0.25, 1, duration: 0.26)
    static let pageSpring = Animation.interpolatingSpring(mass: 1, stiffness: 170, damping: 26)

    @Published var isExpanded = false { didSet { updateSystemMode(); updateRobotVisibility() } }

    private func updateRobotVisibility() { robot.visible = isExpanded || peeking }
    @Published var notchSize = CGSize(width: 200, height: 32)

    /// Halaman aktif: 0 = Hari ini + Clipboard, 1 = Shelf, 2 = Alarm + Sholat, 3 = Sistem.
    @Published var page = 0 { didSet { updateSystemMode() } }
    let swipe = SwipeState()

    @Published var selectedDay = Calendar.current.startOfDay(for: .now) {
        didSet { calendar.reload(for: selectedDay) }
    }

    let calendar = CalendarStore()
    let todos = TodoStore()
    let shelf = ShelfStore()
    let folders = FolderStore()
    let clipboard = ClipboardStore()
    let robot = Robot()
    let system = SystemStore()
    let alarms = AlarmStore()
    /// Salinan status bunyi alarm buat view notch.
    @Published var ringing: AlarmRing?
    /// Dipasang AppDelegate: buka/tutup notch paksa (alarm bunyi / selesai).
    var forceOpen: (() -> Void)?
    var releaseOpen: (() -> Void)?

    private func wireAlarms() {
        alarms.onRing = { [weak self] in
            guard let self else { return }
            self.endPeek()
            withAnimation(Self.openSpring) { self.ringing = self.alarms.ringing }
            self.robot.hold(.surprised)
            self.forceOpen?()
        }
        alarms.onStop = { [weak self] in
            guard let self else { return }
            withAnimation(Self.closeSpring) { self.ringing = nil }
            self.robot.hold(nil)
            self.releaseOpen?()
        }
        alarms.onSnooze = { [weak self] until in
            guard let self else { return }
            // Sayap nampilin hitung mundur selama ditunda (abis notch selesai nutup).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                guard self.alarms.snoozedUntil == until else { return }
                self.showSnooze()
            }
        }
        alarms.onSnoozeCancelled = { [weak self] in
            guard let self, case .alarmSnoozed = self.alert else { return }
            self.endPeek()
        }
        alarms.onMissed = { [weak self] t in self?.showAlert(.alarmMissed(t)) }
    }

    /// Sampling detail cuma selama halaman Sistem kelihatan.
    private func updateSystemMode() {
        let want = isExpanded && page == 3
        if system.detailed != want { system.detailed = want }
    }

    private func showAlert(_ a: SystemAlert) {
        // Notch kebuka: info udah kelihatan di halaman Sistem, nggak perlu ngintip.
        guard !isExpanded else { return }
        if prayer != nil || whatsapp != nil { pendingAlert = a; return } // nunggu sayap yang lagi tampil
        yieldSnooze()
        withAnimation(Self.openSpring) { alert = a }
        switch a {
        case .offline, .noInternet: robot.react(.worried, for: 4)
        case .cpuHigh: robot.react(.dizzy, for: 4)
        case .memoryFull: robot.react(.surprised, for: 4)
        case .diskLow: robot.react(.worried, for: 4)
        case .backOnline: robot.react(.happy, for: 2, sparkle: true)
        case .alarmMissed: robot.react(.worried, for: 6)
        case .alarmSnoozed: break
        case .tasksLeft: robot.react(.worried, for: 10)
        case .agenda(_, let m): robot.react(m <= AgendaReminder.lastMinutes ? .surprised : .wink, for: 5)
        case .dueToday: robot.react(.worried, for: 5)
        }
    }

    // MARK: Pengingat sayap (WhatsApp, agenda, tenggat)

    lazy var agenda = AgendaReminder(store: calendar.store)
    let whatsappWatcher = WhatsAppWatcher()

    /// Ada chat WhatsApp baru: sayap kiri nampilin jumlahnya selama ngintip.
    private func showWhatsApp(_ count: Int) {
        guard !isExpanded, ringing == nil else { return }
        yieldSnooze()
        if prayer != nil || alert != nil { pendingWhatsApp = count; return } // nunggu sayap yang lagi tampil
        withAnimation(Self.openSpring) { whatsapp = count; todoPeek = false; eventIcon = nil }
        peek(for: Self.whatsappSeconds - Self.peekTail)
    }

    /// Kursor masuk/keluar sayap WhatsApp. Selama di atasnya, sayap nggak hilang.
    func setWhatsAppHover(_ hovering: Bool) {
        guard hovering != whatsappHover, whatsapp != nil, peeking else { return }
        if hovering {
            holdPeek()
            whatsappChats = []
            whatsappWatcher.fetchUnreadChats { [weak self] chats in
                guard let self, self.whatsappHover else { return }
                withAnimation(Self.openSpring) { self.whatsappChats = chats }
            }
            withAnimation(Self.openSpring) { whatsappHover = true }
        } else {
            withAnimation(Self.closeSpring) { whatsappHover = false }
            releasePeek(after: 0.7)
        }
    }

    #if DEBUG || NOTCHKU_BENCH
    /// Sayap sholat dengan data contoh: soon = 10 menit lagi, now = masuk waktu.
    func debugPrayer(now: Bool) {
        showPrayer(.init(name: "Maghrib", time: now ? .now : .now.addingTimeInterval(600)), now ? .now : .soon)
    }

    func debugPrayerCard() {
        if prayers.today.isEmpty { // build debug nggak punya izin Lokasi: contoh pakai Bandung
            samplePrayers = PrayerTimes.times(on: .now, latitude: -6.9175, longitude: 107.6191)
        }
        debugPrayer(now: false)
        holdPeek()
        prayerHover = true
    }

    func debugPeek(_ kind: String) {
        switch kind {
        case "todo": showTodo(.happy, for: 4)
        case "copy": showEvent("doc.on.clipboard", .wink, for: 4)
        case "file": showEvent("tray.and.arrow.down", .love, for: 4, sparkle: true)
        default: break
        }
    }

    /// Buat ngecek tampilan kartu tanpa data asli.
    func debugWhatsAppCard(chats: [WhatsAppWatcher.UnreadChat]) {
        whatsappWatcher.debugLog([.init(time: .now.addingTimeInterval(-3600 * 5), added: 2),
                                  .init(time: .now.addingTimeInterval(-3600), added: 1),
                                  .init(time: .now.addingTimeInterval(-120), added: 2)])
        whatsappHover = true
        holdPeek()
        whatsappChats = chats
    }
    #endif

    /// Ngintip soal to-do: kiri ikon checklist, kanan sisa tugas (atau ✓ kalau beres).
    private func showTodo(_ mood: RobotMood, for seconds: Double, sparkle: Bool = false) {
        if !isExpanded, whatsapp == nil, prayer == nil {
            withAnimation(Self.openSpring) { todoPeek = true; eventIcon = nil }
        }
        robot.react(mood, for: seconds, sparkle: sparkle)
    }

    /// Robot bereaksi ke suatu kejadian: kiri robot, kanan ikon kejadiannya.
    private func showEvent(_ icon: String, _ mood: RobotMood, for seconds: Double, sparkle: Bool = false) {
        if !isExpanded, whatsapp == nil, alert == nil, prayer == nil {
            withAnimation(Self.openSpring) { eventIcon = icon; todoPeek = false }
        }
        robot.react(mood, for: seconds, sparkle: sparkle)
    }

    // MARK: Jadwal sholat

    let prayerLocation = PrayerLocation()
    lazy var prayers = PrayerReminder(location: prayerLocation)
    /// Kapan sayap sholat boleh hilang (dipakai lagi pas kursor keluar dari kartunya).
    private var prayerUntil = Date.distantPast
    #if DEBUG || NOTCHKU_BENCH
    /// Jadwal buat kartu & strip (hook tes ngisi contoh kalau build tes belum punya lokasi).
    var cardPrayers: [PrayerTimes.Prayer] { prayers.today.isEmpty ? samplePrayers : prayers.today }
    private var samplePrayers: [PrayerTimes.Prayer] = []
    #else
    var cardPrayers: [PrayerTimes.Prayer] { prayers.today }
    #endif
    private var pendingWhatsApp: Int?
    private var pendingAlert: SystemAlert?

    /// 10 menit sebelum: ngintip sebentar. Masuk waktu: 10 detik, atau sampai diklik.
    private func showPrayer(_ p: PrayerTimes.Prayer, _ stage: PrayerReminder.Stage) {
        let seconds = (stage == .now ? Self.prayerNowSeconds : Self.prayerSoonSeconds) - Self.peekTail
        withAnimation(Self.openSpring) {
            prayer = PrayerPeek(name: p.name, time: p.time, now: stage == .now)
            alert = nil; whatsapp = nil; todoPeek = false; eventIcon = nil
        }
        prayerUntil = Date().addingTimeInterval(seconds)
        peekUntil = .distantPast // ngintip lain yang lebih pendek nggak boleh motong
        peek(for: seconds)
    }

    /// Kursor masuk/keluar sayap sholat (atau kartunya). Selama di atasnya, sayap nggak hilang.
    func setPrayerHover(_ hovering: Bool) {
        guard hovering != prayerHover, prayer != nil, peeking else { return }
        if hovering {
            holdPeek()
            withAnimation(Self.openSpring) { prayerHover = true }
        } else {
            withAnimation(Self.closeSpring) { prayerHover = false }
            releasePeek(after: max(prayerUntil.timeIntervalSinceNow, 0.7))
        }
    }

    private static let dueShownKey = "dueTodayShownDay"

    /// Sekali sehari (pertama kali Mac dipake hari itu): tugas yang tenggatnya hari ini.
    func remindDueToday() {
        guard !isExpanded, ringing == nil, celebration == nil else { return }
        let today = Calendar.current.startOfDay(for: .now)
        let key = NightlyRecap.dayKey(today, .current)
        guard UserDefaults.standard.string(forKey: Self.dueShownKey) != key else { return }
        let pending = todos.items.filter { !$0.done && $0.day == today }
        guard let first = pending.first else { return }
        UserDefaults.standard.set(key, forKey: Self.dueShownKey)
        showAlert(.dueToday(first.title, more: pending.count - 1))
    }

    init() {
        robot.onReact = { [weak self] secs in self?.peek(for: secs) }
        // Robot cemas kalau ada tugas yang telat.
        robot.baseMood = { [weak self] in
            guard let self else { return .idle }
            return self.todos.overdueCount > 0 || !self.system.online ? .worried : .idle
        }
        system.onAlert = { [weak self] a in self?.showAlert(a) }
        agenda.onRemind = { [weak self] title, minutes in
            guard let self, !self.isExpanded, self.ringing == nil else { return false }
            self.showAlert(.agenda(title, minutes: minutes))
            return true
        }
        whatsappWatcher.onNew = { [weak self] n in self?.showWhatsApp(n) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.agenda.check()
            self?.remindDueToday()
        }
        prayers.onRemind = { [weak self] p, stage in
            guard let self, !self.isExpanded, self.ringing == nil, self.celebration == nil else { return false }
            self.showPrayer(p, stage)
            return true
        }
        prayerLocation.onChange = { [weak self] in self?.prayers.reschedule() }
        prayers.onUpdate = { [weak self] in self?.prayerScheduleVersion += 1 }
        prayerLocation.refresh()
        prayers.reschedule()
        recap.onFire = { [weak self] in self?.runRecap() }
        DispatchQueue.main.async { [weak self] in self?.recap.check() } // app nyala jam 22.xx → langsung rekap
        wireAlarms()
        todos.onAdd = { [weak self] in self?.showTodo(.happy, for: 1.6) }
        todos.onComplete = { [weak self] allDone in
            self?.showTodo(allDone ? .love : .celebrate, for: allDone ? 2.4 : 1.6, sparkle: true)
        }
        clipboard.onNew = { [weak self] in self?.showEvent("doc.on.clipboard", .wink, for: 0.9) }
        shelf.onAdd = { [weak self] in self?.showEvent("tray.and.arrow.down", .love, for: 1.6, sparkle: true) }
    }

    private var lastToday = Calendar.current.startOfDay(for: .now)

    /// Ganti hari (lewat tengah malam / bangun dari sleep): pindahin pilihan "hari ini" ke tanggal baru.
    func dayChanged() {
        prayers.reschedule()
        prayerLocation.refresh()
        remindDueToday()
        agenda.check()
        let today = Calendar.current.startOfDay(for: .now)
        guard today != lastToday else { return }
        if selectedDay == lastToday { selectedDay = today }
        lastToday = today
        todos.objectWillChange.send()
    }

    func expand() {
        pendingAlert = nil; pendingWhatsApp = nil // notch dibuka: yang ngantre udah basi pas nanti ditutup
        // Tiap kebuka selalu mulai dari halaman 1 (tanggal & clipboard), bukan halaman terakhir.
        // Diset tanpa animasi pas isinya masih tersembunyi, jadi nggak kelihatan loncat.
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            page = 0
            swipe.offset = 0
        }
        withAnimation(Self.openSpring) {
            isExpanded = true
            celebration = nil
        }
        robot.react(.happy, for: 1.0)
        calendar.reload(for: selectedDay)
        shelf.pruneMissing()
    }

    func collapse() {
        withAnimation(Self.closeSpring) { isExpanded = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, !self.isExpanded else { return }
            // Balik ke halaman 1 (toh tiap buka mulai dari situ) setelah animasi tutup selesai,
            // biar halaman lain dilepas & nggak ikut digambar ulang tiap datanya berubah.
            if self.page != 0 {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { self.page = 0 }
            }
            self.showSnooze()
            self.remindDueToday()
        }
        if pendingRecap {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, !self.isExpanded else { return }
                // Masih malam yang sama? (lewat tengah malam = rekapnya basi)
                let hour = Calendar.current.component(.hour, from: .now)
                if hour >= NightlyRecap.hour { self.runRecap() } else { self.pendingRecap = false }
            }
        }
    }

    /// True selama ada file yang lagi diseret di layar.
    @Published var isFileDragging = false

    func beginFileDrag() {
        robot.hold(.surprised)
        withAnimation(Self.openSpring) {
            isExpanded = true
            isFileDragging = true
            page = 1
            swipe.offset = 0
        }
    }

    func endFileDrag() {
        withAnimation(.smooth(duration: 0.3)) { isFileDragging = false }
        robot.hold(nil)
    }

    func go(to p: Int) {
        withAnimation(Self.pageSpring) {
            page = min(max(p, 0), Self.pageCount - 1)
            swipe.offset = 0
        }
    }

    // MARK: Swipe trackpad (dua jari ke samping)

    private enum Axis { case horizontal, vertical }
    private var axis: Axis?
    private var lastDelta: CGFloat = 0

    /// Return true kalau event-nya dipakai buat pindah halaman (jangan diteruskan ke view lain).
    func handleScroll(_ e: NSEvent) -> Bool {
        guard isExpanded, e.hasPreciseScrollingDeltas else { return false }

        // Sisa "momentum" setelah jari diangkat: telan kalau tadi swipe horizontal.
        if e.momentumPhase != [] { return axis == .horizontal }

        if e.phase.contains(.began) || e.phase.contains(.mayBegin) { axis = nil; lastDelta = 0 }

        let dx = e.scrollingDeltaX, dy = e.scrollingDeltaY
        if axis == nil, dx != 0 || dy != 0 {
            axis = abs(dx) > abs(dy) * 1.2 ? .horizontal : .vertical
        }
        guard axis == .horizontal else { return false }

        if e.phase.contains(.changed) {
            let w = Self.expandedSize.width
            var next = swipe.offset + dx
            // Efek karet di ujung halaman pertama/terakhir.
            if (page == 0 && next > 0) || (page == Self.pageCount - 1 && next < 0) {
                next = swipe.offset + dx * 0.25
            }
            swipe.offset = min(max(next, -w), w)
            lastDelta = dx
        }

        if e.phase.contains(.ended) || e.phase.contains(.cancelled) {
            let threshold = Self.expandedSize.width * 0.2
            var target = page
            if swipe.offset < -threshold || lastDelta < -6 { target += 1 }
            else if swipe.offset > threshold || lastDelta > 6 { target -= 1 }
            go(to: target)
        }
        return true
    }
}
