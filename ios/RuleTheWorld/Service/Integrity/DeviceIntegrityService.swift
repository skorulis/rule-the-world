import Foundation
import IOSSecuritySuite
import Observation

@Observable
@MainActor
final class DeviceIntegrityService {
    private(set) var isCompromised = false
    private(set) var failedChecks: [String] = []
    private(set) var hasChecked = false

    private let isJailbroken: () -> Bool
    private let isDebugged: () -> Bool
    private let isReverseEngineered: () -> Bool
    private let isEmulator: () -> Bool

    init(
        isJailbroken: @escaping () -> Bool = { IOSSecuritySuite.amIJailbroken() },
        isDebugged: @escaping () -> Bool = { IOSSecuritySuite.amIDebugged() },
        isReverseEngineered: @escaping () -> Bool = { IOSSecuritySuite.amIReverseEngineered() },
        isEmulator: @escaping () -> Bool = { IOSSecuritySuite.amIRunInEmulator() }
    ) {
        self.isJailbroken = isJailbroken
        self.isDebugged = isDebugged
        self.isReverseEngineered = isReverseEngineered
        self.isEmulator = isEmulator
    }

    func check() {
        hasChecked = true
        var failed: [String] = []
        if isJailbroken() { failed.append("jailbreak") }
        #if !DEBUG
        if isDebugged() { failed.append("debugger") }
        #endif
        if isReverseEngineered() { failed.append("reverse-engineering") }
        if isEmulator() { failed.append("emulator") }
        failedChecks = failed
        isCompromised = !failed.isEmpty
    }
}
