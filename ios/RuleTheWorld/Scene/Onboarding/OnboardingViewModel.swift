import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
final class OnboardingViewModel {
    var currentPage = 0 {
        didSet { if currentPage != oldValue { appeared() } }
    }
    private let analytics: AnalyticsService
    private var lastViewedPage: Int?
    private var hasFinished = false

    init(analytics: AnalyticsService? = nil) {
        self.analytics = analytics ?? AnalyticsService()
    }

    func appeared() {
        guard !hasFinished, pages.indices.contains(currentPage), lastViewedPage != currentPage else { return }
        lastViewedPage = currentPage
        analytics.capture(.onboardingViewed(currentPage))
    }

    func finish(skipped: Bool) {
        guard !hasFinished else { return }
        hasFinished = true
        analytics.capture(skipped ? .onboardingSkipped : .onboardingCompleted)
    }

    let pages = OnboardingPage.pages

    var isLastPage: Bool {
        currentPage == pages.count - 1
    }

    var buttonTitle: String {
        isLastPage ? "Get started" : "Next"
    }

    func advance() {
        guard !isLastPage else { return }
        withAnimation {
            currentPage += 1
        }
    }
}
