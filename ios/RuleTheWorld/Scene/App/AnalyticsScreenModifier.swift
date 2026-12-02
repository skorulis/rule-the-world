import SwiftUI

private struct AnalyticsScreenModifier: ViewModifier {
    let screen: AnalyticsScreen?
    let analytics: AnalyticsService?

    func body(content: Content) -> some View {
        content.onAppear {
            if let screen { analytics?.screen(screen) }
        }
    }
}

extension View {
    func analyticsScreen(_ screen: AnalyticsScreen?, analytics: AnalyticsService?) -> some View {
        modifier(AnalyticsScreenModifier(screen: screen, analytics: analytics))
    }
}
