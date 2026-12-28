#if os(macOS)
import Foundation
import Testing
import os
@testable import GrantKit

@Suite struct SettingsDestinationTests {
    @Test(arguments: [
        (.system(.microphone), "Privacy_Microphone"),
        (.system(.accessibility), "Privacy_Accessibility"),
        (.system(.inputMonitoring), "Privacy_ListenEvent"),
        (.system(.screenRecording), "Privacy_ScreenCapture"),
        (.fullDiskAccess, "Privacy_AllFiles"),
    ] as [(PermissionPane, String)])
    func paneOpensItsPrivacySecurityAnchor(pane: PermissionPane, anchor: String) {
        #expect(pane.settingsURL.absoluteString == "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)")
    }
}

@Suite struct LocalizationTests {
    @Test func titlesResolveFromThePackageCatalog() {
        var title = SystemPermission.inputMonitoring.title
        title.locale = Locale(identifier: "sv")
        #expect(String(localized: title) == "Inmatningsövervakning")
        title.locale = Locale(identifier: "en")
        #expect(String(localized: title) == "Input Monitoring")
    }

    @Test func everyStringHasEveryCatalogLanguage() throws {
        let catalogURL = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .appending(path: "../../Sources/GrantKit/Localizable.xcstrings")
        let catalog = try JSONDecoder().decode(StringCatalog.self, from: Data(contentsOf: catalogURL))
        let languages = Set(catalog.strings.values.flatMap { $0.translatedLanguages })
        #expect(languages.contains("sv"))
        for (key, entry) in catalog.strings {
            #expect(entry.translatedLanguages == languages, "\(key)")
        }
    }

    private struct StringCatalog: Decodable {
        struct Entry: Decodable {
            struct Localization: Decodable {
                struct Unit: Decodable { let state: String }
                let stringUnit: Unit
            }
            let localizations: [String: Localization]?

            var translatedLanguages: Set<String> {
                Set((localizations ?? [:]).filter { $0.value.stringUnit.state == "translated" }.keys)
            }
        }
        let strings: [String: Entry]
    }
}

@Suite struct AppIdentityTests {
    @Test func mainFallsBackToExecutableName() {
        let identity = AppIdentity.main
        #expect(!identity.displayName.isEmpty)
        #expect(identity.bundleURL == Bundle.main.bundleURL)
    }
}

@Suite struct GuidancePanelDockTests {
    private let panelSize = CGSize(width: 360, height: 120)
    private let screen = CGRect(x: 0, y: 0, width: 1600, height: 1000)

    private func placement(beside settings: CGRect) -> GuidancePanelDock {
        GuidancePanelDock(panelSize: panelSize, beside: .init(frame: settings, visibleFrame: screen))
    }

    @Test func panelMeetsTheContentPaneOverTheSidebar() {
        let dock = placement(beside: CGRect(x: 500, y: 200, width: 720, height: 600))
        #expect(dock.frame == CGRect(x: 350, y: 608, width: 360, height: 120))
        #expect(dock.arrowDirection == .right)
    }

    @Test func panelMovesRightOfAWindowAtTheLeftScreenEdge() {
        let dock = placement(beside: CGRect(x: 0, y: 200, width: 720, height: 600))
        #expect(dock.frame == CGRect(x: 732, y: 608, width: 360, height: 120))
        #expect(dock.arrowDirection == .left)
    }

    @Test func panelRestsInsideAWindowThatFillsTheScreen() {
        let dock = placement(beside: CGRect(x: 0, y: 0, width: 1600, height: 1000))
        #expect(dock.frame == CGRect(x: 1220, y: 16, width: 360, height: 120))
        #expect(dock.arrowDirection == .up)
    }

    @Test func panelStaysOnScreenWhereverTheWindowIs() {
        for x in stride(from: screen.minX - 700, to: screen.maxX, by: 20) {
            for y in stride(from: screen.minY - 580, to: screen.maxY, by: 40) {
                let settings = CGRect(x: x, y: y, width: 720, height: 600)
                #expect(screen.contains(placement(beside: settings).frame), "\(settings)")
            }
        }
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

    @Test func completedOwnerCheckCanOutlastThePollingDeadline() async throws {
        let granted = try await PermissionMonitor.waitForGrant(check: {
            await Task.yield()
            return true
        }, timeout: .zero)
        #expect(granted)
    }

    @Test func independentOwnerCancellationPropagates() async {
        await #expect(throws: CancellationError.self) {
            try await PermissionMonitor.waitForGrant(check: { throw CancellationError() })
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

    @Test(arguments: [.success(true), .success(false), .failure(CancellationError())] as [Result<Bool, any Error>])
    func dismissalWinsOverAnInFlightCheck(outcome: Result<Bool, any Error>) async throws {
        let (requests, owner) = AsyncStream<CheckedContinuation<Bool, any Error>>.makeStream()
        let task = Task { @MainActor in
            try await PermissionMonitor.waitForGrant {
                try await withCheckedThrowingContinuation { owner.yield($0) }
            }
        }
        var iterator = requests.makeAsyncIterator()
        let reply = try #require(await iterator.next())
        task.cancel()
        reply.resume(with: outcome)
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
