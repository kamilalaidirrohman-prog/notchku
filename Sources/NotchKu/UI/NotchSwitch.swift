import SwiftUI

/// Saklar buatan sendiri: toggle bawaan macOS jadi abu-abu kalau app nggak aktif di depan,
/// padahal NotchKu sengaja nggak pernah ngerebut fokus. Yang ini warnanya selalu jelas.
struct NotchSwitch: View {
    let isOn: Bool
    let label: String
    let onChange: (Bool) -> Void

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule().fill(isOn ? switchOn : Color.white.opacity(0.16))
            Circle()
                .fill(Color.white.opacity(isOn ? 1 : 0.75))
                .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                .padding(2)
        }
        .frame(width: 30, height: 17)
        // Area klik lebih lega dari gambarnya.
        .padding(.horizontal, 4).padding(.vertical, 5)
        .contentShape(Rectangle())
        .onTapGesture { onChange(!isOn) }
        .animation(Motion.enter, value: isOn)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "Nyala" : "Mati")
        .accessibilityAction { onChange(!isOn) }
    }
}
