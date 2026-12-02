import Foundation
@testable import RuleTheWorld

@MainActor
final class RecordingAnalyticsTransport: AnalyticsTransport {
    var identifiedUserID: String?
    var events: [AnalyticsEvent] = []
    var screens: [AnalyticsScreen] = []
    var calls: [String] = []
    var eventNames: [String] { events.map(\.name) }

    func capture(_ event: AnalyticsEvent) {
        events.append(event)
        calls.append(event.name)
    }

    func screen(_ screen: AnalyticsScreen) {
        screens.append(screen)
    }

    func identify(_ userID: String) {
        identifiedUserID = userID
        calls.append("identify:\(userID)")
    }

    func reset() {
        identifiedUserID = nil
        calls.append("reset")
    }
}
