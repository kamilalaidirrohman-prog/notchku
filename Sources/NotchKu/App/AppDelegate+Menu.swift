import AppKit
import ServiceManagement

// Ikon menu bar NotchKu: buka notch, kunci, buka saat login, keluar.
extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        refreshLoginItem()
        whatsappItem.isHidden = model.whatsappWatcher.hasPermission
        refreshPrayerMenu()
    }

    /// Pertama kali jalan dari ~/Applications: daftar ke Login Items sekali aja.
    func registerLoginItemOnFirstRun() {
        let d = UserDefaults.standard
        if !d.bool(forKey: "loginConfigured"), Bundle.main.bundlePath.hasPrefix(NSHomeDirectory() + "/Applications") {
            try? SMAppService.mainApp.register()
            d.set(true, forKey: "loginConfigured")
        }
    }

    // MARK: - Menu bar

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        let open = NSMenuItem(title: "Buka Notch", action: #selector(openNotch), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        lockItem = NSMenuItem(title: "Kunci NotchKu", action: #selector(toggleLock), keyEquivalent: "")
        lockItem.target = self
        menu.addItem(lockItem)
        // Baca angka belum-dibaca WhatsApp di Dock butuh izin Aksesibilitas; item ini ilang kalau udah diizinin.
        whatsappItem = NSMenuItem(title: "Izinkan notif WhatsApp…", action: #selector(askWhatsAppPermission), keyEquivalent: "")
        whatsappItem.target = self
        whatsappItem.isHidden = model.whatsappWatcher.hasPermission
        menu.addItem(whatsappItem)
        let prayerItem = NSMenuItem(title: "Jadwal sholat", action: nil, keyEquivalent: "")
        prayerMenu = NSMenu()
        prayerItem.submenu = prayerMenu
        menu.addItem(prayerItem)
        loginItem = NSMenuItem(title: "Buka saat login", action: #selector(toggleLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.delegate = self
        menu.addItem(NSMenuItem(title: "Keluar NotchKu", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        refreshLockItem()
    }

    @objc private func askWhatsAppPermission() { model.whatsappWatcher.requestPermission() }

    // MARK: - Lokasi jadwal sholat

    /// Otomatis (Lokasi macOS) atau pilih kota. Dibangun ulang tiap menu dibuka biar centangnya pas.
    func refreshPrayerMenu() {
        let loc = model.prayerLocation
        prayerMenu.removeAllItems()
        let status = NSMenuItem(title: loc.isOff ? "Jadwal sholat dimatikan"
                                : loc.placeName.map { "Sekarang: \($0)" } ?? "Lokasi belum diketahui",
                                action: nil, keyEquivalent: "")
        status.isEnabled = false
        prayerMenu.addItem(status)
        let auto = NSMenuItem(title: loc.denied ? "Otomatis (izin Lokasi ditolak)" : "Otomatis dari lokasi Mac",
                              action: #selector(choosePrayerPlace(_:)), keyEquivalent: "")
        auto.representedObject = "auto"
        auto.state = loc.isAuto ? .on : .off
        auto.target = self
        prayerMenu.addItem(auto)
        let off = NSMenuItem(title: "Matikan jadwal sholat", action: #selector(choosePrayerPlace(_:)), keyEquivalent: "")
        off.representedObject = PrayerLocation.off
        off.state = loc.isOff ? .on : .off
        off.target = self
        prayerMenu.addItem(off)
        prayerMenu.addItem(.separator())
        for city in PrayerLocation.cities {
            let item = NSMenuItem(title: city.name, action: #selector(choosePrayerPlace(_:)), keyEquivalent: "")
            item.representedObject = city.name
            item.state = loc.mode == city.name ? .on : .off
            item.target = self
            prayerMenu.addItem(item)
        }
    }

    @objc private func choosePrayerPlace(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? String else { return }
        model.prayerLocation.choose(mode)
        // Izin ditolak tapi pilih Otomatis: buka pengaturan Lokasi biar bisa diizinin.
        if mode == "auto", model.prayerLocation.denied,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Kunci

    @objc private func toggleLock() { locked.toggle() }

    /// Centang di menu + ikon menu bar ganti gembok biar keliatan lagi dikunci.
    func refreshLockItem() {
        lockItem?.state = locked ? .on : .off
        let symbol = locked ? "lock.fill" : "rectangle.topthird.inset.filled"
        statusItem?.button?.image = NSImage(systemSymbolName: symbol,
                                            accessibilityDescription: locked ? "NotchKu (dikunci)" : "NotchKu")
    }


    // MARK: - Buka saat login

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Gagal mengubah Buka saat login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        refreshLoginItem()
    }

    private func refreshLoginItem() {
        switch SMAppService.mainApp.status {
        case .enabled: loginItem.state = .on; loginItem.title = "Buka saat login"
        case .requiresApproval: loginItem.state = .mixed; loginItem.title = "Buka saat login (perlu izin di Pengaturan)"
        default: loginItem.state = .off; loginItem.title = "Buka saat login"
        }
    }
}
