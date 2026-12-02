import PostHog

@MainActor
final class PostHogAnalyticsTransport: AnalyticsTransport {
    private let sdk: PostHogSDK

    init(configuration: AnalyticsConfiguration) {
        self.sdk = PostHogSDK.with(Self.makeConfiguration(configuration))
    }

    static func makeConfiguration(_ configuration: AnalyticsConfiguration) -> PostHogConfig {
        let config = PostHogConfig(projectToken: configuration.token, host: configuration.host)
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.enableSwizzling = false
        config.captureElementInteractions = false
        config.captureSwiftUIElementInteractions = false
        config.captureAutocaptureElementText = false
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        config.sessionReplay = false
        config.surveys = false
        config.errorTrackingConfig.autoCapture = false
        config.errorTrackingConfig.exceptionSteps.enabled = false
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.setDefaultPersonProperties = false
        config.disableGeoIp = true
        config.maxQueueSize = 200
        config.logs.setBeforeSend { _ in nil }
        return config
    }

    var identifiedUserID: String? {
        sdk.getDistinctId() == sdk.getAnonymousId() ? nil : sdk.getDistinctId()
    }

    func capture(_ event: AnalyticsEvent) {
        sdk.capture(event.name, properties: event.properties)
    }

    func screen(_ screen: AnalyticsScreen) {
        sdk.screen(screen.rawValue)
    }

    func identify(_ userID: String) {
        sdk.identify(userID)
    }

    func reset() {
        sdk.reset()
    }
}
