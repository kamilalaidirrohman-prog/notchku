import SwiftUI

// MARK: - Muka robot

struct RobotFace: View {
    @ObservedObject var robot: Robot
    var height: CGFloat = 16

    static func width(for height: CGFloat) -> CGFloat { height * 1.75 }

    private var s: CGFloat { height / 16 }

    var body: some View {
        let color = Self.color(for: robot.mood)
        ZStack {
            // Mata + mulut ikut lirikan, mulut geraknya lebih sedikit (efek 3D kecil).
            HStack(spacing: 7 * s) {
                eye(left: true)
                eye(left: false)
            }
            .frame(height: 9 * s)
            .offset(x: robot.look.width * 2.6 * s, y: robot.look.height * 1.8 * s - 2.2 * s)

            if robot.mood == .worried {
                HStack(spacing: 8 * s) {
                    Capsule().frame(width: 5 * s, height: 1.3 * s).rotationEffect(.degrees(-18))
                    Capsule().frame(width: 5 * s, height: 1.3 * s).rotationEffect(.degrees(18))
                }
                .offset(x: robot.look.width * 2.6 * s, y: -8.2 * s)
                .transition(.opacity)
            }

            mouth
                .offset(x: robot.look.width * 1.6 * s, y: 5.4 * s + robot.look.height * 0.8 * s)

            if robot.mood == .sleepy { SleepyZs(s: s, paused: !robot.visible || Motion.reduced).transition(.opacity) }
            if !Motion.reduced { Sparkles(trigger: robot.burst, s: s, color: color) }
        }
        .frame(width: Self.width(for: height), height: height)
        .foregroundStyle(color)
        .shadow(color: color.opacity(0.85), radius: 2.5 * s)
        .opacity(robot.mood == .sleepy ? 0.6 : 1)
        .keyframeAnimator(initialValue: CGFloat(0), trigger: Motion.reduced ? 0 : robot.bounce) { view, y in
            view.offset(y: y)
        } keyframes: { _ in
            KeyframeTrack {
                SpringKeyframe(-3.2 * s, duration: 0.12, spring: .snappy)
                SpringKeyframe(0.8 * s, duration: 0.14, spring: .snappy)
                SpringKeyframe(0, duration: 0.22, spring: .bouncy)
            }
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.72), value: robot.look)
        .animation(.easeInOut(duration: 0.07), value: robot.blinking)
        .animation(.easeInOut(duration: 0.4), value: robot.mood)
        .contentShape(Rectangle().inset(by: -4))
        .onTapGesture { robot.tapped() }
        .help("Halo! Klik aku 👋")
    }

    static func color(for mood: RobotMood) -> Color {
        switch mood {
        case .love: return Color(red: 1.0, green: 0.42, blue: 0.62)
        case .worried: return Color(red: 1.0, green: 0.72, blue: 0.28)
        case .dizzy: return Color(red: 0.72, green: 0.55, blue: 1.0)
        case .celebrate: return Color(red: 0.55, green: 1.0, blue: 0.6)
        case .sleepy: return Color(red: 0.45, green: 0.62, blue: 1.0)
        default: return Color(red: 0.35, green: 0.9, blue: 1.0)
        }
    }

    @ViewBuilder
    private func eye(left: Bool) -> some View {
        switch robot.mood {
        case .happy, .celebrate, .giggle:
            HappyArc()
                .stroke(style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
                .frame(width: 6.5 * s, height: 4 * s)
                .transition(.scale.combined(with: .opacity))
        case .wink where !left:
            HappyArc()
                .stroke(style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
                .frame(width: 6.5 * s, height: 4 * s)
                .transition(.scale.combined(with: .opacity))
        case .love:
            Image(systemName: "heart.fill")
                .font(.system(size: 7.5 * s))
                .transition(.scale(scale: 0.2).combined(with: .opacity))
        case .surprised:
            Circle().frame(width: 8 * s, height: 8 * s)
                .transition(.scale.combined(with: .opacity))
        case .sleepy:
            Capsule().frame(width: 7 * s, height: 1.6 * s).offset(y: 1.5 * s)
        case .dizzy:
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !robot.visible || Motion.reduced)) { t in
                Image(systemName: "hurricane")
                    .font(.system(size: 7 * s, weight: .bold))
                    .rotationEffect(.degrees(t.date.timeIntervalSinceReferenceDate * 540 * (left ? 1 : -1)))
            }
            .transition(.scale.combined(with: .opacity))
        default:
            RoundedRectangle(cornerRadius: 2.4 * s, style: .continuous)
                .frame(width: 6 * s, height: robot.blinking ? 1.2 * s : 8.5 * s)
        }
    }

    @ViewBuilder
    private var mouth: some View {
        switch robot.mood {
        case .surprised:
            Circle().stroke(lineWidth: 1.5 * s).frame(width: 3.6 * s, height: 3.6 * s)
        case .sleepy:
            Circle().frame(width: 2.2 * s, height: 2.2 * s)
        case .worried:
            Smile(curve: -0.8).stroke(style: StrokeStyle(lineWidth: 1.5 * s, lineCap: .round))
                .frame(width: 6 * s, height: 2.4 * s)
        case .dizzy:
            Wavy().stroke(style: StrokeStyle(lineWidth: 1.4 * s, lineCap: .round))
                .frame(width: 8 * s, height: 2.4 * s)
        case .happy, .celebrate, .giggle, .love:
            Smile(curve: 1).fill()
                .frame(width: 8 * s, height: 3.6 * s)
        default:
            Smile(curve: 0.7).stroke(style: StrokeStyle(lineWidth: 1.5 * s, lineCap: .round))
                .frame(width: 6 * s, height: 2.2 * s)
        }
    }
}

/// Mata senyum ∩
private struct HappyArc: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - r.height * 0.9))
        return p
    }
}

/// Mulut: curve > 0 senyum, < 0 cemberut.
private struct Smile: Shape {
    var curve: CGFloat
    var animatableData: CGFloat {
        get { curve }
        set { curve = newValue }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let y0 = curve >= 0 ? r.minY : r.maxY
        let yc = curve >= 0 ? r.minY + r.height * 2 * curve : r.maxY + r.height * 2 * curve
        p.move(to: CGPoint(x: r.minX, y: y0))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: y0), control: CGPoint(x: r.midX, y: yc))
        return p
    }
}

private struct Wavy: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        let seg = r.width / 4
        for i in 0..<4 {
            let x = r.minX + CGFloat(i) * seg
            p.addQuadCurve(to: CGPoint(x: x + seg, y: r.midY),
                           control: CGPoint(x: x + seg / 2, y: i.isMultiple(of: 2) ? r.minY : r.maxY))
        }
        return p
    }
}

/// "z z" yang melayang pelan waktu ngantuk.
private struct SleepyZs: View {
    let s: CGFloat
    /// Robot lagi ngumpet → berhenti total (sebelumnya tetap jalan ±15% CPU walau nggak kelihatan).
    let paused: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { t in
            let time = t.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<2, id: \.self) { i in
                    let phase = CGFloat((time / 2.4 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1))
                    Text("z")
                        .font(.system(size: (5 + phase * 3) * s, weight: .bold, design: .rounded))
                        .offset(x: (11 + phase * 5) * s, y: (-3 - phase * 9) * s)
                        .opacity(Double(sin(phase * .pi)))
                }
            }
        }
    }
}

/// Titik-titik kecil yang memancar sebentar setiap `trigger` berubah.
private struct Sparkles: View {
    let trigger: Int
    let s: CGFloat
    let color: Color
    @State private var start: Date?

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { t in
            let elapsed = start.map { t.date.timeIntervalSince($0) } ?? 99
            let p = CGFloat(min(elapsed / 0.9, 1))
            ZStack {
                if p < 1 {
                    ForEach(0..<6, id: \.self) { i in
                        let angle = Double(i) / 6 * 2 * .pi + 0.4
                        Circle()
                            .frame(width: (1.5 + (1 - p) * 1.5) * s, height: (1.5 + (1 - p) * 1.5) * s)
                            .offset(x: cos(angle) * (6 + p * 16) * s, y: sin(angle) * (4 + p * 10) * s)
                            .opacity(Double(1 - p))
                    }
                }
            }
            .foregroundStyle(color)
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) {
            start = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { start = nil }
        }
    }
}
