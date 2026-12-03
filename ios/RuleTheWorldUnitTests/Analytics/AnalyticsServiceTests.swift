import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct AnalyticsServiceTests {
    @Test func configurationRequiresProjectTokenAndHTTPSOrigin() throws {
        let valid = ["PostHogProjectToken": "phc_example", "PostHogHost": "https://us.i.posthog.com"]
        #expect(try #require(AnalyticsConfiguration(values: valid)).token == "phc_example")
        #expect(AnalyticsConfiguration(values: [:]) == nil)
        for token in ["", "phx_personal", "$(POSTHOG_TOKEN)", "phc_", "phc_with space"] {
            var values = valid
            values["PostHogProjectToken"] = token
            #expect(AnalyticsConfiguration(values: values) == nil)
        }
        for host in [
            "", "http://localhost", "https://", "https://user:pass@example.com",
            "https://example.com?token=x", "https://example.com/path", "$(POSTHOG_HOST)",
        ] {
            var values = valid
            values["PostHogHost"] = host
            #expect(AnalyticsConfiguration(values: values) == nil)
        }
    }

    @Test func collectionIsLimitedToProductionRelease() {
        #expect(AnalyticsConfiguration.allowsCollection(
            isDebug: false, isTesting: false, isPreview: false, endpoint: .production))
        #expect(!AnalyticsConfiguration.allowsCollection(
            isDebug: true, isTesting: false, isPreview: false, endpoint: .production))
        #expect(!AnalyticsConfiguration.allowsCollection(
            isDebug: false, isTesting: true, isPreview: false, endpoint: .production))
        #expect(!AnalyticsConfiguration.allowsCollection(
            isDebug: false, isTesting: false, isPreview: true, endpoint: .production))
        for endpoint in [NetworkEndpoint.local, .mock] {
            #expect(!AnalyticsConfiguration.allowsCollection(
                isDebug: false, isTesting: false, isPreview: false, endpoint: endpoint))
        }
        #expect(!RuleTheWorldAssembly.testing().resolver.analyticsService().isCollecting)
    }

    @Test func sdkConfigurationDisablesAutomaticCollection() throws {
        let configuration = try #require(AnalyticsConfiguration(values: [
            "PostHogProjectToken": "phc_example", "PostHogHost": "https://us.i.posthog.com",
        ]))
        let config = PostHogAnalyticsTransport.makeConfiguration(configuration)
        #expect(!config.captureApplicationLifecycleEvents)
        #expect(!config.captureScreenViews)
        #expect(!config.enableSwizzling)
        #expect(!config.captureElementInteractions)
        #expect(!config.captureSwiftUIElementInteractions)
        #expect(!config.captureAutocaptureElementText)
        #expect(!config.capturePushNotificationSubscriptions)
        #expect(!config.capturePushNotificationOpened)
        #expect(!config.sessionReplay)
        #expect(!config.surveys)
        #expect(!config.errorTrackingConfig.autoCapture)
        #expect(!config.preloadFeatureFlags)
        #expect(!config.setDefaultPersonProperties)
        #expect(config.disableGeoIp)
    }

    @Test func identityIsDeduplicatedAndAccountSwitchResetsBeforeIdentifying() {
        let recorder = RecordingAnalyticsTransport()
        let analytics = AnalyticsService(transport: recorder)
        analytics.identify(nil)
        analytics.identify("")
        analytics.identify("account-a")
        analytics.identify("account-a")
        analytics.identify("account-b")
        #expect(recorder.calls == ["identify:account-a", "reset", "identify:account-b"])
    }

    @Test func continuingIdentityIsNotMergedAgain() {
        let recorder = RecordingAnalyticsTransport()
        recorder.identifiedUserID = "account-a"
        let analytics = AnalyticsService(transport: recorder)
        analytics.identify("account-a")
        #expect(recorder.calls.isEmpty)
    }

    @Test func resetRejectsDelayedEventsFromPreviousAccount() {
        let recorder = RecordingAnalyticsTransport()
        let analytics = AnalyticsService(transport: recorder)
        let generation = analytics.generation
        analytics.identify("account-a")
        analytics.reset()
        analytics.identify("account-b")
        analytics.capture(.action(.maneuver, .succeeded), generation: generation)
        analytics.capture(.action(.stipend, .succeeded), generation: analytics.generation)
        #expect(recorder.eventNames == ["stipend_succeeded"])
    }

    @Test func disabledEndpointSuppressesEventsScreensAndIdentification() {
        let recorder = RecordingAnalyticsTransport()
        var enabled = true
        let analytics = AnalyticsService(transport: recorder, isEnabled: { enabled })
        analytics.capture(.foreground)
        enabled = false
        analytics.capture(.background)
        analytics.screen(.map)
        analytics.identify("account-a")
        #expect(recorder.eventNames == ["app_foregrounded"])
        #expect(recorder.screens.isEmpty)
        #expect(recorder.identifiedUserID == nil)
    }

    @Test func eventPropertiesContainOnlyAllowlistedValues() {
        let event = AnalyticsEvent.action(.maneuver, .succeeded, itemID: 3, tileCount: 2)
        #expect(event.name == "power_up_succeeded")
        #expect(Set(event.properties.keys) == ["item_id", "tile_count"])
        #expect(event.properties["item_id"] as? Int == 3)
        #expect(event.properties["tile_count"] as? Int == 2)
        let failure = AnalyticsEvent.action(.signIn, .failed, provider: .apple, failure: .authentication)
        #expect(Set(failure.properties.keys) == ["provider", "failure_category"])
    }

    @Test func onboardingTracksSwipesAndButtonsWithoutDuplicateRenders() {
        let recorder = RecordingAnalyticsTransport()
        let model = OnboardingViewModel(analytics: AnalyticsService(transport: recorder))
        model.appeared()
        model.appeared()
        model.advance()
        model.appeared()
        model.currentPage = 2
        model.finish(skipped: false)
        model.finish(skipped: true)
        #expect(recorder.eventNames == [
            "onboarding_page_viewed", "onboarding_page_viewed", "onboarding_page_viewed", "onboarding_completed",
        ])
        #expect(recorder.events.prefix(3).map { $0.properties["page_index"] as? Int } == [0, 1, 2])
    }

    @Test func onboardingSkipIsDistinctFromCompletion() {
        let recorder = RecordingAnalyticsTransport()
        let model = OnboardingViewModel(analytics: AnalyticsService(transport: recorder))
        model.finish(skipped: true)
        #expect(recorder.eventNames == ["onboarding_skipped"])
    }
}
