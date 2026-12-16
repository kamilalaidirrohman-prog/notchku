import SwiftUI

// MARK: - Otak robot

enum RobotMood: String, Equatable {
    case idle, happy, love, surprised, wink, sleepy, worried, dizzy, celebrate, giggle
}

/// Maskot kecil di notch. Punya mood dasar (idle / cemas / ngantuk) dan reaksi sesaat
/// terhadap kejadian (copy, tugas selesai, file masuk, diklik, dll).
final class Robot: ObservableObject {
    @Published private(set) var mood: RobotMood = .idle
    /// Arah lirikan mata, -1...1 di tiap sumbu (y ke bawah).
    @Published var look: CGSize = .zero
    @Published var blinking = false
    /// Naik setiap ada reaksi → memicu animasi loncat kecil.
    @Published var bounce = 0
    /// Naik saat perlu efek bintang-bintang.
    @Published var burst = 0

    /// Mood dasar dari kondisi app (diset NotchModel), mis. cemas kalau ada tugas telat.
    var baseMood: () -> RobotMood = { .idle }

    private var transient: RobotMood?
    private var transientUntil = Date.distantPast
    private var held: RobotMood?
    private var lastActivity = Date()
    private var lastGlance = Date()
    private var clickTimes: [Date] = []
    private var timer: Timer?

    /// Robot lagi kelihatan di layar? Timer & kedipan cuma jalan selama kelihatan,
    /// jadi pas notch ketutup robot nggak bangunin CPU sama sekali. Di-publish biar animasi
    /// terus-menerus di wajahnya (z z ngantuk, pusing) ikut berhenti pas robot ngumpet.
    @Published var visible = false {
        didSet {
            guard visible != oldValue else { return }
            if visible { start() } else { stop() }
        }
    }
    /// Naik tiap start/stop, biar jadwal kedipan lama otomatis berhenti.
    private var blinkGeneration = 0

    private func start() {
        timer = .every(0.25, tolerance: 0.1) { [weak self] _ in self?.tick() }
        blinkGeneration += 1
        scheduleBlink(blinkGeneration)
        tick()
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        blinkGeneration += 1
    }

    /// Dipanggil tiap ada reaksi yang pantas bikin robot "ngintip" dari notch tertutup.
    var onReact: ((Double) -> Void)?

    /// Reaksi sesaat. `peek: false` = reaksi kecil yang nggak perlu bikin robot nongol.
    func react(_ m: RobotMood, for seconds: Double = 1.2, sparkle: Bool = false, peek: Bool = true) {
        if peek { onReact?(seconds) }
        transient = m
        transientUntil = Date().addingTimeInterval(seconds)
        lastActivity = Date()
        if held == nil { set(m) }
        bounce += 1
        if sparkle { burst += 1 }
    }

    /// Tahan satu mood selama kondisi berlangsung (mis. selama nyeret file). nil = lepas.
    func hold(_ m: RobotMood?) {
        held = m
        tick()
    }

    func tapped() {
        let now = Date()
        clickTimes = clickTimes.filter { now.timeIntervalSince($0) < 2 } + [now]
        if clickTimes.count >= 4 {
            clickTimes.removeAll()
            react(.dizzy, for: 2.4)
        } else {
            react(.giggle, for: 0.9)
        }
    }

    /// Posisi kursor relatif ke muka robot (titik layar, y ke atas).
    /// Ada aktivitas (mouse gerak) — buat nentuin kapan robot ngantuk.
    func noteActivity() { lastActivity = Date() }

    func mouseMoved(dx: CGFloat, dy: CGFloat) {
        lastActivity = Date()
        guard visible else { return } // nggak kelihatan: cukup catat ada aktivitas
        let wasAsleep = mood == .sleepy
        lastGlance = Date()
        if wasAsleep && held == nil { react(.surprised, for: 0.8, peek: false) } // kebangun kaget

        let dist = max(hypot(dx, dy), 1)
        let strength = min(dist / 260, 1)
        let target = CGSize(width: dx / dist * strength, height: -dy / dist * strength)
        if abs(target.width - look.width) > 0.03 || abs(target.height - look.height) > 0.03 {
            look = target
        }
    }

    private func set(_ m: RobotMood) {
        guard mood != m else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.62)) { mood = m }
    }

    private func tick() {
        if let h = held { set(h); return }
        if let t = transient, Date() < transientUntil { set(t); return }
        transient = nil
        set(computedBase())

        guard visible else { return }
        // Lagi diem: sesekali celingak-celinguk.
        let idleFor = Date().timeIntervalSince(lastActivity)
        if mood == .sleepy {
            if look != .zero { withAnimation(.easeInOut(duration: 0.6)) { look = .zero } }
        } else if !Motion.reduced, idleFor > 4, Date().timeIntervalSince(lastGlance) > .random(in: 2.5...5) {
            lastGlance = Date()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) {
                look = Bool.random() ? .zero
                    : CGSize(width: .random(in: -1...1), height: .random(in: -0.7...0.7))
            }
        }
    }

    private func computedBase() -> RobotMood {
        let idleFor = Date().timeIntervalSince(lastActivity)
        let hour = Calendar.current.component(.hour, from: .now)
        let late = hour >= 23 || hour < 5
        if idleFor > 120 || (late && idleFor > 20) { return .sleepy }
        return baseMood()
    }

    private func scheduleBlink(_ generation: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: 2.2...5.5)) { [weak self] in
            guard let self, self.visible, generation == self.blinkGeneration else { return }
            if [.idle, .worried, .surprised].contains(self.mood) {
                self.blink()
                if Int.random(in: 0..<4) == 0 { // kadang kedip dua kali
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { self.blink() }
                }
            }
            self.scheduleBlink(generation)
        }
    }

    private func blink() {
        blinking = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.blinking = false }
    }
}
