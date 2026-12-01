import SwiftUI

/// Blocking screen shown when device integrity checks fail (jailbreak, emulator, tampering).
struct UnsupportedDeviceView: View {
    private let ink = Color(red: 0.2, green: 0.09, blue: 0.03)

    var body: some View {
        ParchmentPanel {
            VStack(spacing: 16) {
                Text("Unsupported device")
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("""
                    Rule the World can't run on this device because it appears to be modified. \
                    Location-based play requires a device that hasn't been jailbroken or tampered with.
                    """)
                    .font(.body)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
    }
}
