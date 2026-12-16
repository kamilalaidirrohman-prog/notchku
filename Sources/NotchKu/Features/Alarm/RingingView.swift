import SwiftUI

// MARK: - Lagi bunyi

struct RingingView: View {
    @EnvironmentObject var model: NotchModel
    let ring: AlarmRing
    @ObservedObject var store: AlarmStore
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 20) {
            RobotFace(robot: model.robot, height: 34)
                .scaleEffect(pulse ? 1.08 : 0.96)
            VStack(alignment: .leading, spacing: 0) {
                Label("Alarm · \(Date().formatted(.dateTime.weekday(.wide).locale(idLocale)))",
                      systemImage: "alarm")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(warn.opacity(0.9))
                    .symbolEffect(.bounce, options: .repeating, value: pulse)
                Text(ring.time)
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(ring.label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Button { store.snooze() } label: {
                    Label("Tunda \(AlarmStore.snoozeMinutes) mnt", systemImage: "zzz")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 120, height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
                Button { store.stop() } label: {
                    Label("Matikan", systemImage: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 120, height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(warn))
                        .foregroundStyle(onWarn)
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 30)
        .padding(.top, model.notchSize.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}
