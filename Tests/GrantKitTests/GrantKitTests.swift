#if os(macOS)
import Foundation
import Testing
@testable import GrantKit

@Suite struct PermissionPaneTests {
    @Test(arguments: [
        (PermissionPane.system(.microphone), "Privacy_Microphone"),
        (PermissionPane.system(.accessibility), "Privacy_Accessibility"),
        (PermissionPane.system(.inputMonitoring), "Privacy_ListenEvent"),
        (PermissionPane.system(.screenRecording), "Privacy_ScreenCapture"),
        (PermissionPane.fullDiskAccess, "Privacy_AllFiles"),
    ])
    func settingsURLsOpenTheMatchingPane(pane: PermissionPane, anchor: String) {
        #expect(pane.settingsURL.absoluteString == "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)")
    }

    @Test func titlesResolveFromThePackageCatalog() {
        var title = PermissionPane.system(.inputMonitoring).title
        title.locale = Locale(identifier: "sv")
        #expect(String(localized: title) == "Inmatningsövervakning")
        title.locale = Locale(identifier: "en")
        #expect(String(localized: title) == "Input Monitoring")
    }
}

@Suite @MainActor struct FlightTests {
    @Test func flightEndsAtDestination() {
        let end = CGRect(x: 600, y: 400, width: 520, height: 120)
        let flight = GuidancePanelController.Flight(source: CGPoint(x: 16, y: 16), destination: end)
        #expect(flight.frame(progress: 1).integral == end)
    }

    @Test func flightArcLiftsAboveTheStraightLine() {
        let flight = GuidancePanelController.Flight(
            source: CGPoint(x: 16, y: 16),
            destination: CGRect(x: 600, y: 0, width: 32, height: 32)
        )
        #expect(flight.frame(progress: 0.5).midY > 16)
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
            try await PermissionMonitor.waitForGrant { throw Unavailable() }
        }
    }

    @Test func timeoutDoesNotStartAnotherOwnerCheck() async throws {
        var checks = 0
        let granted = try await PermissionMonitor.waitForGrant(timeout: .milliseconds(50)) {
            checks += 1
            return checks > 1
        }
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
            try await PermissionMonitor.waitForGrant { false }
        }
        task.cancel()
        #expect(try await task.value == false)
    }
}
#endif
