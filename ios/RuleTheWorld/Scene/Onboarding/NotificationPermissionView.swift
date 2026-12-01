import Knit
import SwiftUI
import UIKit

/// Permission prompt for push notifications, shown after the location screen during
/// sign-in. Unlike location it can be skipped; the answer is remembered on-device.
struct NotificationPermissionView: View {
    @Environment(\.openURL) private var openURL
    let pushService: PushNotificationService

    private var isDenied: Bool {
        pushService.authorizationStatus == .denied
    }

    @ScaledMetric(relativeTo: .largeTitle) private var headingSize: CGFloat = 38
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 120

    private let ink = Color(red: 0.2, green: 0.09, blue: 0.03)
    private let gold = Color(red: 0.52, green: 0.33, blue: 0.02)

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                ParchmentPanel {
                    permissionContent(heroHeight: min(160, max(110, geometry.size.height * 0.27)))
                        .frame(minHeight: max(0, geometry.size.height - 104))
                }
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                permissionButton
                skipButton
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 32)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .background {
            GeometryReader { geometry in
                Image("LocationPermissionBackground")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(ink)
        .task { await pushService.refreshStatus() }
    }

    private func permissionContent(heroHeight: CGFloat) -> some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)

            Image(systemName: "bell.badge.fill")
                .resizable()
                .scaledToFit()
                .frame(height: heroHeight)
                .foregroundStyle(gold)
                .accessibilityHidden(true)

            Text("Your realm\nnever \(Text("sleeps").foregroundStyle(gold))")
                .font(.system(size: headingSize, weight: .heavy, design: .serif))
                .lineSpacing(-4)
                .accessibilityLabel("Your realm never sleeps")
                .accessibilityAddTraits(.isHeader)

            Text("""
                Rule the World can send alerts when your territory is challenged, \
                rivals take your tiles, or new quests arrive.
                """)

            if isDenied {
                Text("Notifications are turned off. Enable them for Rule the World in Settings to stay informed.")
            } else {
                Text("Next, your device will ask if it can send you notifications.")
            }

            Spacer(minLength: 0)
        }
        .font(.system(.body, design: .serif, weight: .medium))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var permissionButton: some View {
        Button {
            if isDenied {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } else {
                Task { await pushService.requestAuthorization() }
            }
        } label: {
            Text(isDenied ? "Open Settings" : "Enable notifications")
        }
        .buttonStyle(GoldButtonStyle(fillsWidth: true))
    }

    private var skipButton: some View {
        Button("Not now") { pushService.skip() }
            .font(.system(.body, design: .serif, weight: .semibold))
            .foregroundStyle(ink.opacity(0.75))
    }
}

#Preview {
    let assembler = RuleTheWorldAssembly.testing()
    NotificationPermissionView(pushService: assembler.resolver.pushNotificationService())
}
