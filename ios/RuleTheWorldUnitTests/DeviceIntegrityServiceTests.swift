import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct DeviceIntegrityServiceTests {
    private func makeService(
        jailbroken: Bool = false,
        debugged: Bool = false,
        reverseEngineered: Bool = false,
        emulator: Bool = false
    ) -> DeviceIntegrityService {
        DeviceIntegrityService(
            isJailbroken: { jailbroken },
            isDebugged: { debugged },
            isReverseEngineered: { reverseEngineered },
            isEmulator: { emulator }
        )
    }

    @Test func cleanDeviceIsNotCompromised() {
        let service = makeService()
        service.check()
        #expect(!service.isCompromised)
        #expect(service.failedChecks.isEmpty)
        #expect(service.hasChecked)
    }

    @Test func jailbreakAloneTripsCompromise() {
        let service = makeService(jailbroken: true)
        service.check()
        #expect(service.isCompromised)
        #expect(service.failedChecks == ["jailbreak"])
    }

    @Test func reverseEngineeringAndEmulatorFlagsAreReported() {
        let service = makeService(reverseEngineered: true, emulator: true)
        service.check()
        #expect(service.isCompromised)
        #expect(service.failedChecks == ["reverse-engineering", "emulator"])
    }

    @Test func debuggerFlagIgnoredInDebugBuilds() {
        let service = makeService(debugged: true)
        service.check()
        #if DEBUG
        #expect(!service.isCompromised)
        #else
        #expect(service.isCompromised)
        #expect(service.failedChecks == ["debugger"])
        #endif
    }
}
