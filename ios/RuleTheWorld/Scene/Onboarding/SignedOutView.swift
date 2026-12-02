import CoreLocation
import Knit
import SwiftUI
import UIKit

/// Root shown while signed out: onboarding slides first, then the login screen.
struct SignedOutView: View {
    @State private var showOnboarding = true
    let loginModel: LoginViewModel
    var analytics = AnalyticsService()

    var body: some View {
        Group {
            if showOnboarding {
                OnboardingView(model: OnboardingViewModel(analytics: analytics)) {
                    withAnimation { showOnboarding = false }
                }
                .analyticsScreen(.onboarding, analytics: analytics)
            } else {
                LoginView(model: loginModel)
                    .analyticsScreen(.login, analytics: analytics)
            }
        }
    }
}

struct LocationPermissionView: View {
    @Environment(\.openURL) private var openURL
    let locationService: LocationService

    private var isDenied: Bool {
        locationService.authorizationStatus == .denied
    }

    private var isRestricted: Bool {
        locationService.authorizationStatus == .restricted
    }

    @ScaledMetric(relativeTo: .largeTitle) private var headingSize: CGFloat = 38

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
            permissionButton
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
    }

    private func permissionContent(heroHeight: CGFloat) -> some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)

            Image("LocationPermissionCompass")
                .resizable()
                .scaledToFit()
                .frame(height: heroHeight)
                .accessibilityHidden(true)

            Text("Your world\nstarts \(Text("here").foregroundStyle(gold))")
                .font(.system(size: headingSize, weight: .heavy, design: .serif))
                .lineSpacing(-4)
                .accessibilityLabel("Your world starts here")
                .accessibilityAddTraits(.isHeader)

            Text("""
                Rule the World uses your location to reveal the map, record the places you visit, \
                and help you capture territory as you explore.
                """)

            if isRestricted {
                Text("Location access is restricted on this device. Check your device restrictions to continue.")
            } else if isDenied {
                Text("Location access is turned off. Enable it for Rule the World in Settings to start exploring.")
            } else {
                Text("Next, your device will ask for location access. Allow access to start exploring.")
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
                locationService.requestAuthorization()
            }
        } label: {
            Text(isDenied ? "Open Settings" : "Share location")
        }
        .buttonStyle(GoldButtonStyle(fillsWidth: true))
        .disabled(isRestricted)
    }
}

#Preview {
    let assembler = RuleTheWorldAssembly.testing()
    LocationPermissionView(locationService: assembler.resolver.locationService())
}
