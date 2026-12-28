#if os(macOS)
import Foundation

/// Observes permission status by polling.
///
/// Polling instead of the undocumented `com.apple.accessibility.api`
/// distributed notification: that notification fires unreliably per pane,
/// requires a signed binary on macOS 15+, and the apps that use it (alt-tab,
/// Loop) pair it with a polling backstop anyway.
public enum PermissionMonitor {
    /// Yields the current status immediately, then again whenever it changes.
    /// Ends when the consuming task is cancelled.
    public static func updates(for permission: SystemPermission) -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let task = Task {
                var last: Bool?
                while !Task.isCancelled {
                    let current = permission.isGranted
                    if current != last {
                        last = current
                        continuation.yield(current)
                    }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Returns `false` on timeout or cancellation. Errors remain errors.
    @MainActor
    static func waitForGrant(
        timeout: Duration = .seconds(180),
        check: @MainActor () async throws -> Bool
    ) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !Task.isCancelled, clock.now < deadline {
            if try await check() { return !Task.isCancelled }
            try? await Task.sleep(until: min(deadline, clock.now + .milliseconds(500)))
        }
        return false
    }
}
#endif
