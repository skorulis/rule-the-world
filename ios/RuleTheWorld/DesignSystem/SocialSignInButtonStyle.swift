import SwiftUI

/// Compact rounded-rectangle parchment button for social sign-in providers.
/// The label typically holds a provider logo or icon.
struct SocialSignInButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = isEnabled && configuration.isPressed
        let ink = Color(red: 0.18, green: 0.1, blue: 0.06)

        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(
                    colors: [
                        Color(red: 0.8, green: 0.77, blue: 0.7),
                        Color(red: 0.46, green: 0.43, blue: 0.42),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(ink, lineWidth: 2)
            RoundedRectangle(cornerRadius: 9)
                .fill(LinearGradient(
                    colors: [Color.white.opacity(0.95), Color(red: 0.96, green: 0.94, blue: 0.9)],
                    startPoint: pressed ? .bottom : .top,
                    endPoint: pressed ? .top : .bottom
                ))
                .padding(4)
            configuration.label
        }
        .frame(width: 56, height: 48)
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .compositingGroup()
        .shadow(color: ink.opacity(0.6), radius: pressed ? 1 : 2, y: pressed ? 1 : 3)
        .offset(y: pressed ? 2 : 0)
        .saturation(isEnabled ? 1 : 0.2)
        .opacity(isEnabled ? 1 : 0.45)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: pressed)
    }
}

#Preview {
    HStack(spacing: 16) {
        Button {} label: {
            Image("GoogleLogo")
                .resizable()
                .scaledToFit()
                .frame(height: 30)
        }
        Button {} label: {
            Image(systemName: "applelogo")
                .font(.system(size: 24))
                .foregroundStyle(.black)
        }
        .disabled(true)
    }
    .buttonStyle(SocialSignInButtonStyle())
    .padding(32)
    .background(Color(red: 0.98, green: 0.88, blue: 0.64))
}
