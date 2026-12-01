import SwiftUI

struct SubtleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = isEnabled && configuration.isPressed
        let color = configuration.role == .destructive
            ? Color(red: 1, green: 0.68, blue: 0.6)
            : Color(red: 1, green: 0.96, blue: 0.84)

        configuration.label
            .font(.system(.callout, design: .serif, weight: .bold))
            .foregroundStyle(color)
            .tint(color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(.black.opacity(pressed ? 0.3 : 0.15))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(color.opacity(pressed ? 0.35 : 0.55), lineWidth: 1.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .opacity(isEnabled ? (pressed ? 0.75 : 1) : 0.4)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: pressed)
    }
}

#Preview {
    VStack(spacing: 16) {
        Button("Secondary action") { }
        Button("Delete account", role: .destructive) { }
        Button("Disabled action", role: .destructive) { }
            .disabled(true)
    }
    .buttonStyle(SubtleButtonStyle(fillsWidth: true))
    .padding(24)
    .background(Color(red: 0.25, green: 0.15, blue: 0.14))
}
