import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var panel: NotchPanel!
    var statusItem: NSStatusItem!
    private var monitors: [Any] = []
    var collapseWork: DispatchWorkItem?
    /// Habis ditutup karena pindah window: hover baru aktif lagi setelah kursor keluar dari notch.
    private var waitForExit = false
    /// Dibuka dari menu bar: kursornya masih di menu, jadi jangan ditutup sampai kursor sempat masuk notch.
    private var waitForEnter = false

    // Deteksi file yang lagi diseret di mana aja.
    let dragPasteboard = NSPasteboard(name: .drag)
    var dragTimer: Timer?
    var idleDragCount = 0
    var mouseWasDown = false
    var fileDragActive = false
    var dragFromNotch = false
    var loginItem: NSMenuItem!
    var lockItem: NSMenuItem!
    var whatsappItem: NSMenuItem!
    var prayerMenu: NSMenu!
    /// Panel lagi nerima klik karena kursor di atas sayap/kartu sholat (biar bisa diklik buat nutup).
    private var prayerCapturesMouse = false
    var debugPinPrayerCard = false
    /// Cuma diset hook tes: kartu WhatsApp tetap tampil walau kursor nggak di atasnya.
    var debugPinWhatsAppCard = false
    /// Dikunci dari menu bar: hover & seret file nggak ngebuka notch. Alarm tetap bisa buka.
    var locked = UserDefaults.standard.bool(forKey: "notchLocked") {
        didSet { UserDefaults.standard.set(locked, forKey: "notchLocked"); refreshLockItem() }
    }
    /// Frame layar target, di-cache biar event mouse (ratusan per detik) nggak nanya NSScreen terus.
    private var screenFrame = NSRect(x: 0, y: 0, width: 1440, height: 900)
    let model = NotchModel()

    private var termSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        shutDownCleanlyOnSIGTERM()
        setupStatusItem()
        setupPanel()
        watchMouse()
        observeSystemEvents()
        connectAlarmToPanel()
        model.calendar.reload(for: model.selectedDay) // izinnya diminta dari notch ("Izinkan Kalender")
        registerLoginItemOnFirstRun()

        #if DEBUG || NOTCHKU_BENCH
        applyDebugHooks() // hook tes, cuma di build debug (lihat Debug.swift)
        #endif
    }

    /// Dimatiin lewat `kill`/`pkill` (mis. pas update): tetap tutup rapi biar data tersimpan.
    private func shutDownCleanlyOnSIGTERM() {
        signal(SIGTERM, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        src.setEventHandler { NSApp.terminate(nil) }
        src.resume()
        termSource = src
    }

    /// Mouse: gerak = buka/tutup notch, klik = mulai cek file yang diseret, swipe = ganti halaman.
    private func watchMouse() {
        monitor([.mouseMoved, .leftMouseDragged]) { [weak self] in self?.updateHover() }
        // Cek file yang diseret cuma selama tombol mouse ditekan (bukan terus-terusan tiap 50 ms).
        idleDragCount = dragPasteboard.changeCount
        monitor(.leftMouseDown) { [weak self] in
            self?.startDragPolling()
            self?.waitForEnter = false // klik di tempat lain: notch yang dibuka dari menu boleh nutup lagi
        }
        // Swipe dua jari ke samping di atas notch → pindah halaman (cuma di notch, jadi lokal aja).
        if let s = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] e in
            guard let self else { return e }
            return self.model.handleScroll(e) ? nil : e
        }) { monitors.append(s) }
    }

    /// Pasang pemantau event di app lain (global) dan di notch sendiri (lokal) yang ngejalanin hal sama.
    private func monitor(_ mask: NSEvent.EventTypeMask, _ action: @escaping () -> Void) {
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { _ in action() }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { e in action(); return e }) {
            monitors.append(l)
        }
    }

    /// Layar berubah, ganti hari, jam/zona waktu berubah, bangun dari sleep.
    private func observeSystemEvents() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(screenChanged),
                       name: NSApplication.didChangeScreenParametersNotification, object: nil)
        nc.addObserver(self, selector: #selector(dayChanged), name: .NSCalendarDayChanged, object: nil)
        // Jam sistem / zona waktu berubah → jadwal alarm dihitung ulang.
        nc.addObserver(self, selector: #selector(clockChanged), name: .NSSystemClockDidChange, object: nil)
        nc.addObserver(self, selector: #selector(clockChanged), name: .NSSystemTimeZoneDidChange, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        // Panel ikut tampil di semua Space, dan swipe / Cmd+Tab nggak ngegerakin mouse,
        // jadi notch yang lagi kebuka harus ditutup dari sini.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    /// Alarm bunyi → notch kebuka paksa & nggak boleh nutup sampai direspon.
    private func connectAlarmToPanel() {
        model.forceOpen = { [weak self] in
            guard let self else { return }
            self.collapseWork?.cancel()
            self.collapseWork = nil
            if !self.model.isExpanded { self.model.expand() }
            self.panel.ignoresMouseEvents = false
        }
        model.releaseOpen = { [weak self] in self?.scheduleCollapse(after: 0.3) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Storage.flush() // jangan sampai perubahan terakhir hilang
    }

    @objc private func dayChanged() {
        DispatchQueue.main.async { self.model.dayChanged() }
    }

    @objc private func clockChanged() {
        DispatchQueue.main.async { self.model.alarms.check(); self.model.prayers.reschedule() }
    }

    @objc private func didWake() {
        model.alarms.check() // alarm yang lewat pas sleep → "kelewat"
        model.recap.check()  // jam 22.00 kelewat pas sleep → rekap sekarang (kalau belum tengah malam)
        layout()
        model.dayChanged()
        model.calendar.reload(for: model.selectedDay)
    }

    /// Pindah Space / layar penuh: notch & sayap yang lagi nongol jangan ikut kebawa.
    @objc private func spaceChanged() {
        closeForWindowSwitch()
        if model.peeking { model.endPeek() }
    }

    /// Pindah app di Space yang sama: cuma notch yang kebuka ditutup; sayap pengingat tetap sampai waktunya habis.
    @objc private func appActivated(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard app != .current else { return }
        closeForWindowSwitch()
    }

    private func closeForWindowSwitch() {
        guard model.isExpanded, !fileDragActive, model.ringing == nil else { return }
        waitForExit = hotRect().contains(NSEvent.mouseLocation)
        closeNotch()
    }

    @objc func openNotch() {
        model.expand()
        panel.ignoresMouseEvents = false
        waitForEnter = true
    }

    // MARK: - Panel

    private func setupPanel() {
        panel = NotchPanel(contentRect: .zero,
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = true

        panel.contentView = FirstClickHostingView(rootView: NotchView().environmentObject(model))
        layout()
        panel.orderFrontRegardless()
        panel.resignKey() // jangan ambil fokus keyboard pas app baru nyala
    }

    @objc private func screenChanged() { layout() }

    /// Layar yang punya notch; kalau tidak ada (monitor eksternal), pakai layar utama.
    /// nil sebentar pas semua layar lepas (mis. tutup Mac sambil cabut monitor).
    private var targetScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    private func layout() {
        guard let s = targetScreen else { return } // layar muncul lagi → screenChanged manggil ini lagi
        let hasNotch = s.safeAreaInsets.top > 0
        let notchH = hasNotch ? s.safeAreaInsets.top : 32
        var notchW: CGFloat = 200
        if hasNotch, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            notchW = s.frame.width - l.width - r.width
        }
        model.notchSize = CGSize(width: notchW, height: notchH)
        screenFrame = s.frame

        // Window dibuat sebesar versi terbuka + ruang untuk bayangan; area kosongnya transparan
        // dan tidak menerima klik saat notch tertutup.
        let size = CGSize(width: NotchModel.expandedSize.width + 60,
                          height: NotchModel.expandedSize.height + 40)
        panel.setFrame(NSRect(x: s.frame.midX - size.width / 2,
                              y: s.frame.maxY - size.height,
                              width: size.width, height: size.height), display: true)
    }

    /// Area "panas": notch saat tertutup, seluruh panel saat terbuka.
    func hotRect() -> NSRect {
        let f = screenFrame
        // Ketutup: persis seukuran notch fisik (lebar & tinggi dari macOS), nggak lebih nggak kurang.
        // Kebuka: seluas notch yang lagi kebuka.
        let sz = model.isExpanded ? NotchModel.expandedSize : model.notchSize
        // +1 di atas cuma biar piksel paling atas layar ikut kehitung (di luar layar, bukan area tambahan).
        return NSRect(x: f.midX - sz.width / 2, y: f.maxY - sz.height,
                      width: sz.width, height: sz.height + 1)
    }

    /// Sayap sholat di-hover: kartu jadwal muncul & panel nerima klik (klik = tutup).
    private func updatePrayerHover() {
        guard !debugPinPrayerCard else { return }
        let want = !model.isExpanded && model.prayer != nil
            && leftWingRect(open: model.prayerHover, card: PrayerCard.size).contains(NSEvent.mouseLocation)
        model.setPrayerHover(want)
        if want != prayerCapturesMouse {
            prayerCapturesMouse = want
            if !model.isExpanded { panel.ignoresMouseEvents = !want }
        }
    }

    /// Area sayap kiri plus kartu di bawahnya selama kartunya kebuka.
    private func leftWingRect(open: Bool, card: CGSize) -> NSRect {
        let f = screenFrame, w = model.leftWing
        let left = f.midX - model.notchSize.width / 2 - w
        if open {
            return NSRect(x: left, y: f.maxY - model.notchSize.height - card.height - 8,
                          width: max(card.width, w), height: model.notchSize.height + card.height + 9)
        }
        return NSRect(x: left, y: f.maxY - model.notchSize.height, width: w, height: model.notchSize.height + 1)
    }

    /// Titik tengah muka robot di layar (ikut posisinya: sayap kiri saat tertutup, header saat terbuka).
    private func robotScreenCenter() -> CGPoint {
        let f = screenFrame
        let x: CGFloat
        if model.isExpanded {
            x = f.midX - NotchModel.expandedSize.width / 2 + 22 + NotchModel.robotWidth / 2
        } else {
            x = f.midX - model.notchSize.width / 2 - model.leftWing / 2
        }
        return CGPoint(x: x, y: f.maxY - model.notchSize.height / 2)
    }

    func updateRobotLook() {
        let m = NSEvent.mouseLocation, c = robotScreenCenter()
        model.robot.mouseMoved(dx: m.x - c.x, dy: m.y - c.y)
    }

    private func updateHover() {
        // Jalur paling sering: notch ketutup & kursor jauh dari atas layar → nggak ada yang perlu dihitung.
        if !model.isExpanded, !model.robot.visible, !fileDragActive, !prayerCapturesMouse,
           NSEvent.mouseLocation.y < screenFrame.maxY - 80 {
            waitForExit = false
            model.robot.noteActivity()
            return
        }
        updateRobotLook()
        if !model.isExpanded, model.whatsapp != nil, !debugPinWhatsAppCard {
            model.setWhatsAppHover(leftWingRect(open: model.whatsappHover, card: WhatsAppLogCard.size).contains(NSEvent.mouseLocation))
        }
        updatePrayerHover()
        if model.whatsappHover || model.prayerHover { return } // lagi baca kartu sayap: notch jangan kebuka
        if fileDragActive || model.ringing != nil { return } // nyeret file / alarm bunyi: notch tetap kebuka
        if locked, !model.isExpanded { return }              // dikunci: hover nggak ngebuka
        let inside = hotRect().contains(NSEvent.mouseLocation)
        if waitForExit, !model.isExpanded {
            if inside { return }
            waitForExit = false
        }
        if inside {
            waitForEnter = false
            collapseWork?.cancel()
            collapseWork = nil
            if !model.isExpanded { model.expand() }
            panel.ignoresMouseEvents = false
        } else if model.isExpanded, !waitForEnter, collapseWork == nil {
            scheduleCollapse(after: 0.1)
        }
    }

    /// Tutup notch setelah `delay` — kecuali kursor masuk lagi, lagi nyeret file, atau alarm bunyi.
    /// Satu-satunya jalur nutup otomatis (hover keluar, seret file selesai, alarm dimatiin).
    func scheduleCollapse(after delay: TimeInterval) {
        collapseWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.collapseWork = nil
            guard !self.fileDragActive, self.model.ringing == nil,
                  !self.hotRect().contains(NSEvent.mouseLocation) else { return }
            self.closeNotch()
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func closeNotch() {
        waitForEnter = false
        collapseWork?.cancel()
        collapseWork = nil
        model.collapse()
        panel.ignoresMouseEvents = true
        if panel.isKeyWindow { panel.resignKey() }
    }
}
