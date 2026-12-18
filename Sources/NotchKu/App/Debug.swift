#if DEBUG || NOTCHKU_BENCH
import EventKit
import SwiftUI

// Semua hook tes ada di sini dan cuma ikut di build debug.
// App yang dipasang (`./build.sh install`, build rilis) nggak punya satu pun.
extension AppDelegate {
    func applyDebugHooks() {
        // Hook buat ngetes tampilan; cuma ada di build debug, nggak ikut ke app yang dipasang.
        // NOTCHKU_OPEN=1 → langsung terbuka saat start (buat ngecek tampilan).
        let env = ProcessInfo.processInfo.environment
        if env["NOTCHKU_OPEN"] == "1" { openNotch() }
        // NOTCHKU_CLOSE=detik → tutup lagi setelah sekian detik (ngetes sisa animasi habis ditutup).
        if let secs = env["NOTCHKU_CLOSE"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + secs) {
                self.model.collapse(); self.panel.ignoresMouseEvents = true
            }
        }
        // NOTCHKU_SPACE=detik → pura-pura pindah Space setelah sekian detik.
        if let secs = env["NOTCHKU_SPACE"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + secs) {
                NSWorkspace.shared.notificationCenter.post(
                    name: NSWorkspace.activeSpaceDidChangeNotification, object: NSWorkspace.shared)
            }
        }
        // NOTCHKU_AGENDA=1 → agenda contoh (build debug nggak punya izin Kalender).
        if env["NOTCHKU_AGENDA"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.model.calendar.debugSample() }
        }
        if let p = env["NOTCHKU_PAGE"].flatMap(Int.init) { model.page = p }
        if let m = env["NOTCHKU_MOOD"].flatMap(RobotMood.init(rawValue:)) { model.robot.hold(m) }
        if let out = env["NOTCHKU_GALLERY"] {
            MainActor.assumeIsolated { renderGallery(to: out) }
            exit(0)
        }
        // NOTCHKU_CLICK="x,y;x,y;ketik:halo" → klik/ketik buatan ke panel sendiri (poin, dari kiri-atas notch terbuka).
        if let steps = env["NOTCHKU_CLICK"] {
            for (i, step) in steps.split(separator: ";").enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 + Double(i) * 0.7) { self.debugInput(String(step)) }
            }
        }
        if env["NOTCHKU_DRAGPREVIEW"] == "1" { panel.ignoresMouseEvents = false; model.beginFileDrag() }
        if let secs = env["NOTCHKU_ALARMTEST"].flatMap(Double.init) {
            model.alarms.debugRing(in: secs, snoozeAfter: env["NOTCHKU_ALARMSNOOZE"].flatMap(Double.init))
        }
        // NOTCHKU_MOUSEMOVE=detik → kabar "mouse gerak" buatan (kursor aslinya nggak digeser).
        if let secs = env["NOTCHKU_MOUSEMOVE"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + secs) {
                if let e = NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [], timestamp: 0,
                                              windowNumber: self.panel.windowNumber, context: nil,
                                              eventNumber: 0, clickCount: 0, pressure: 0) { NSApp.postEvent(e, atStart: false) }
            }
        }
        // NOTCHKU_SNOOZE=detik → alarm ditunda sekian detik; NOTCHKU_SNOOZECANCEL=detik → tundanya dibatalin.
        if let secs = env["NOTCHKU_SNOOZE"].flatMap(Double.init) { model.alarms.debugSnooze(for: secs) }
        if let secs = env["NOTCHKU_SNOOZECANCEL"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + secs) { self.model.alarms.cancelSnooze() }
        }
        if let r = env["NOTCHKU_RECAP"] {
            let n = Int(env["NOTCHKU_RECAP_N"] ?? "") ?? 3
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.model.presentRecap(r == "done" ? .allDone(n) : .left(n))
            }
        }
        if let n = env["NOTCHKU_WA"].flatMap(Int.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.model.whatsappWatcher.onNew?(n) }
        }
        // NOTCHKU_PRAYERCITY=Bandung → pakai kota itu (build debug nggak punya izin Lokasi).
        if let city = env["NOTCHKU_PRAYERCITY"] { model.prayerLocation.choose(city) }
        // NOTCHKU_PRAYER=soon|now|card → sayap / kartu jadwal sholat dengan data contoh.
        if let kind = env["NOTCHKU_PRAYER"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                switch kind {
                case "card": self.debugPinPrayerCard = true; self.model.debugPrayerCard()
                default: self.model.debugPrayer(now: kind == "now")
                }
            }
        }
        // NOTCHKU_PEEK=todo|copy|file → ngintip ala to-do / reaksi kejadian.
        if let kind = env["NOTCHKU_PEEK"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.model.debugPeek(kind) }
        }
        // NOTCHKU_WACARD=log|chats → kartu log WhatsApp dengan data contoh.
        if let mode = env["NOTCHKU_WACARD"] {
            debugPinWhatsAppCard = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                self.model.debugWhatsAppCard(chats: mode == "chats"
                    ? [.init(name: "Budi Santoso", count: 2), .init(name: "Grup Kelas A", count: 3), .init(name: "Ibu", count: 1)] : [])
            }
        }
        // NOTCHKU_WAREAD=1 → cuma cetak berapa chat belum dibaca yang kebaca dari jendela WhatsApp (tanpa nama).
        if env["NOTCHKU_WAREAD"] == "1" {
            model.whatsappWatcher.fetchUnreadChats { chats in
                print("WAREAD chats=\(chats.count) total=\(chats.map(\.count).reduce(0, +))")
                exit(0)
            }
        }
        // NOTCHKU_BENCH=1 → ukur buka/tutup, NOTCHKU_BENCH=swipe → ukur geser halaman.
        if let kind = env["NOTCHKU_BENCH"] {
            if kind == "swipe" { openNotch() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                switch kind {
                case "swipe": self.runSwipeBench()
                case "hitch": self.runHitchBench()
                case "swipehitch": self.runSwipeHitchBench()
                default: self.runOpenBench()
                }
            }
        }
        if let a = env["NOTCHKU_ALERT"] {
            let alert: SystemAlert = a == "cpu" ? .cpuHigh(96) : a == "ram" ? .memoryFull : a == "online" ? .backOnline
                : a == "disk" ? .diskLow(gb: 8, critical: false)
                : a == "agenda" ? .agenda("Rapat BCC", minutes: 15) : a == "agenda5" ? .agenda("Kelas Kalkulus", minutes: 3)
                : a == "due" ? .dueToday("Laporan praktikum", more: 2) : .offline
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.model.system.onAlert?(alert) }
        }
    }

    func debugInput(_ step: String) {
        func send(_ e: NSEvent?) { if let e { panel.sendEvent(e) } }
        if step.hasPrefix("ketik:") {
            for c in step.dropFirst(6) + "\r" {
                for t in [NSEvent.EventType.keyDown, .keyUp] {
                    send(.keyEvent(with: t, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: panel.windowNumber, context: nil, characters: String(c),
                                   charactersIgnoringModifiers: String(c), isARepeat: false, keyCode: c == "\r" ? 36 : 0))
                }
            }
            return
        }
        let xy = step.split(separator: ",").compactMap { Double($0) }
        guard xy.count == 2 else { return }
        let p = NSPoint(x: panel.frame.width / 2 - NotchModel.expandedSize.width / 2 + xy[0], y: panel.frame.height - xy[1])
        for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            send(.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                             windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        }
    }

    /// Waktu CPU thread utama (ms). Jam dinding nyesatin: sebagian besar isinya nunggu layar.
    private func mainThreadCPU() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }

    /// Ukur CPU thread utama per sekali buka + tutup notch (20 kali), lalu keluar.
    func runOpenBench(round: Int = 0, start: Double? = nil) {
        let start = start ?? mainThreadCPU()
        if round == 20 { finishBench("buka", (mainThreadCPU() - start) / 20) }
        model.expand()
        panel.ignoresMouseEvents = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.model.collapse()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { self.runOpenBench(round: round + 1, start: start) }
        }
    }

    /// Ukur CPU thread utama per langkah geseran jari (240 langkah bolak-balik), lalu keluar.
    func runSwipeBench(step: Int = 0, start: Double? = nil) {
        let start = start ?? mainThreadCPU()
        if step == 240 { finishBench("swipe", (mainThreadCPU() - start) / 240) }
        model.swipe.offset = -CGFloat(120 - abs(step - 120)) * 2 - 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { self.runSwipeBench(step: step + 1, start: start) }
    }

    /// Frame telat selama 20× buka (1 dtk) + tutup: frame yang datang >1,5× jadwal layar = patah kelihatan.
    func runHitchBench() {
        let probe = HitchProbe()
        guard let view = panel.contentView else { return }
        let link = view.displayLink(target: probe, selector: #selector(HitchProbe.tick(_:)))
        link.add(to: .main, forMode: .common)
        func cycle(_ round: Int) {
            if round == 20 {
                link.invalidate()
                print(probe.report()); fflush(stdout); exit(0)
            }
            probe.mark = CACurrentMediaTime()
            model.expand(); panel.ignoresMouseEvents = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.model.collapse()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { cycle(round + 1) }
            }
        }
        cycle(0)
    }

    /// Frame telat selama geser halaman bolak-balik ikut jadwal layar (pakai jari: 6 kali, 0,5 dtk per arah).
    func runSwipeHitchBench() {
        let probe = HitchProbe()
        guard let view = panel.contentView else { return }
        var step = 0
        let total = 6 * 60
        let driver = SwipeDriver { [weak self] in
            guard let self else { return }
            let phase = Double(step % 60) / 60
            self.model.swipe.offset = -CGFloat(sin(phase * .pi)) * 240
            step += 1
            if step == total { print(probe.report()); fflush(stdout); exit(0) }
        }
        for target in [probe as NSObject, driver] {
            let sel = target === probe ? #selector(HitchProbe.tick(_:)) : #selector(SwipeDriver.tick(_:))
            view.displayLink(target: target, selector: sel).add(to: .main, forMode: .common)
        }
    }

    private func finishBench(_ name: String, _ ms: Double) -> Never {
        print(String(format: "BENCH %@ CPU: %.2f ms", name, ms))
        fflush(stdout)
        exit(0)
    }

    /// Tes: render semua ekspresi robot ke satu PNG.
    @MainActor func renderGallery(to path: String) {
        let moods: [RobotMood] = [.idle, .happy, .wink, .love, .surprised, .celebrate,
                                  .giggle, .worried, .sleepy, .dizzy]
        let view = HStack(spacing: 18) {
            ForEach(moods, id: \.self) { m in
                let r = Robot()
                let _ = r.hold(m)
                VStack(spacing: 6) {
                    RobotFace(robot: r, height: 40)
                    Text(m.rawValue).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .padding(24)
        .background(Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let img = renderer.nsImage, let png = img.pngData() {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }
}

extension CalendarStore {
    func debugSample() {
        func make(_ title: String, _ from: Double, _ to: Double, _ color: NSColor) -> EKEvent {
            let e = EKEvent(eventStore: store), c = EKCalendar(for: .event, eventStore: store)
            c.cgColor = color.cgColor
            e.calendar = c; e.title = title
            // Dibulatkan ke setengah jam biar jamnya wajar di tangkapan layar.
            let half = (Date.now.timeIntervalSince1970 / 1800).rounded(.down) * 1800
            e.startDate = Date(timeIntervalSince1970: half + from * 60); e.endDate = Date(timeIntervalSince1970: half + to * 60)
            return e
        }
        showingSample = true
        status = .fullAccess
        events = [make("Udah lewat", -90, -10, .systemRed), make("Belajar kelompok", -30, 60, .systemGreen),
                  make("Nonton bola", 90, 150, .systemOrange)]
    }
}

extension NSImage {
    func pngData() -> Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
final class SwipeDriver: NSObject {
    let step: () -> Void
    init(_ step: @escaping () -> Void) { self.step = step }
    @objc func tick(_ link: CADisplayLink) { step() }
}

final class HitchProbe: NSObject {
    private var last: CFTimeInterval?
    private var frames = 0, late = 0
    private var worst: CFTimeInterval = 0
    private var interval: CFTimeInterval = 1.0 / 120
    /// Waktu notch terakhir dibuka; frame telat dicatat relatif ke sini (ms).
    var mark: CFTimeInterval = 0
    private var lateAt: [Int] = []

    @objc func tick(_ link: CADisplayLink) {
        interval = link.targetTimestamp - link.timestamp
        if let last {
            let gap = link.timestamp - last
            frames += 1
            if gap > interval * 1.5 { late += 1; lateAt.append(Int((last - mark) * 1000)) }
            worst = max(worst, gap)
        }
        last = link.timestamp
    }

    func report() -> String {
        String(format: "BENCH hitch: %d dari %d frame telat (%.1f%%), jeda terburuk %.1f ms, jadwal %.1f ms",
               late, frames, Double(late) / Double(max(frames, 1)) * 100, worst * 1000, interval * 1000)
            + (lateAt.isEmpty ? "" : " · telat di ms ke: " + lateAt.map(String.init).joined(separator: ","))
    }
}
#endif
