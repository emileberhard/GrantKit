#if os(macOS)
import Foundation
import Testing
import os
@testable import GrantKit

@Suite struct SystemPermissionTests {
    @Test func settingsURLsUseThePrivacySecurityPane() {
        for permission in SystemPermission.allCases {
            let url = permission.settingsURL.absoluteString
            #expect(url.hasPrefix("x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_"))
        }
    }

    @Test func paneAnchorsMatchSystemSettings() {
        #expect(SystemPermission.microphone.paneAnchor == "Privacy_Microphone")
        #expect(SystemPermission.accessibility.paneAnchor == "Privacy_Accessibility")
        #expect(SystemPermission.inputMonitoring.paneAnchor == "Privacy_ListenEvent")
        #expect(SystemPermission.screenRecording.paneAnchor == "Privacy_ScreenCapture")
    }

    @Test func titlesResolveFromThePackageCatalog() {
        var title = SystemPermission.inputMonitoring.title
        title.locale = Locale(identifier: "sv")
        #expect(String(localized: title) == "Inmatningsövervakning")
        title.locale = Locale(identifier: "en")
        #expect(String(localized: title) == "Input Monitoring")
    }

    @Test func tccServiceNamesMatchTccutil() {
        #expect(SystemPermission.microphone.tccServiceName == "Microphone")
        #expect(SystemPermission.accessibility.tccServiceName == "Accessibility")
        #expect(SystemPermission.inputMonitoring.tccServiceName == "ListenEvent")
        #expect(SystemPermission.screenRecording.tccServiceName == "ScreenCapture")
    }
}

@Suite struct AppIdentityTests {
    @Test func mainFallsBackToExecutableName() {
        let identity = AppIdentity.main
        #expect(!identity.displayName.isEmpty)
        #expect(identity.bundleURL == Bundle.main.bundleURL)
    }
}

@Suite @MainActor struct FlightTests {
    @Test func flightEndsAtDestination() {
        let start = CGRect(x: 0, y: 0, width: 32, height: 32)
        let end = CGRect(x: 600, y: 400, width: 520, height: 120)
        let landed = GuidancePanelController.Flight.interpolate(from: start, to: end, progress: 1)
        #expect(landed.integral == end.integral)
    }

    @Test func flightArcLiftsAboveTheStraightLine() {
        let start = CGRect(x: 0, y: 0, width: 32, height: 32)
        let end = CGRect(x: 600, y: 0, width: 32, height: 32)
        let midway = GuidancePanelController.Flight.interpolate(from: start, to: end, progress: 0.5)
        #expect(midway.midY > start.midY)
    }
}
#endif

#if os(macOS)
@Suite struct PermissionUpdatesTests {
    @Test(.timeLimit(.minutes(1))) func finishedRequestIsReportedWithoutWaitingForThePoll() async {
        let granted = OSAllocatedUnfairLock(initialState: false)
        let updates = PermissionMonitor.updates(every: .seconds(3600)) { granted.withLock { $0 } }
        var iterator = updates.makeAsyncIterator()
        let initial = await iterator.next()
        #expect(initial == false)
        granted.withLock { $0 = true }
        NotificationCenter.default.post(name: PermissionMonitor.requestFinished, object: nil)
        let updated = await iterator.next()
        #expect(updated == true)
    }
}

@Suite @MainActor struct OwnerProbeTests {
    @Test func foreignOwnerDeterminesStatus() async throws {
        var calls = 0
        let granted = try await PermissionGuide.guide(
            to: .fullDiskAccess,
            app: AppIdentity(displayName: "Other Owner", bundleURL: URL(filePath: "/Applications/Other.app")),
            check: { calls += 1; return true }
        )
        #expect(granted)
        #expect(calls == 1)
    }

    @Test func unavailableOwnerIsNotPermissionDenial() async {
        struct Unavailable: Error {}
        await #expect(throws: Unavailable.self) {
            try await PermissionMonitor.waitForGrant(check: { throw Unavailable() })
        }
    }

    @Test func expiredNegativeProbeDoesNotGrant() async throws {
        let granted = try await PermissionMonitor.waitForGrant(check: { false }, timeout: .zero)
        #expect(!granted)
    }

    @Test func timeoutDoesNotStartAnotherOwnerCheck() async throws {
        var checks = 0
        let granted = try await PermissionMonitor.waitForGrant(check: {
            checks += 1
            return checks > 1
        }, timeout: .milliseconds(50))
        #expect(!granted)
        #expect(checks == 1)
    }

    @Test func dismissalWinsOverAnInFlightGrant() async throws {
        let (requests, owner) = AsyncStream<CheckedContinuation<Bool, Never>>.makeStream()
        let task = Task { @MainActor in
            try await PermissionMonitor.waitForGrant {
                await withCheckedContinuation { owner.yield($0) }
            }
        }
        var iterator = requests.makeAsyncIterator()
        let reply = try #require(await iterator.next())
        task.cancel()
        reply.resume(returning: true)
        #expect(try await task.value == false)
    }

    @Test func cancellationStopsProbing() async throws {
        let task = Task { @MainActor in
            try await PermissionMonitor.waitForGrant(check: { false })
        }
        task.cancel()
        #expect(try await task.value == false)
    }
}
#endif
