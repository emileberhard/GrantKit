import Foundation

/// Observes permission status by polling.
///
/// Polling instead of the undocumented `com.apple.accessibility.api`
/// distributed notification: that notification fires unreliably per pane,
/// requires a signed binary on macOS 15+, and the apps that use it (alt-tab,
/// Loop) pair it with a polling backstop anyway. For a bounded onboarding
/// wait, the backstop alone is simpler and reacts within half a second.
public enum PermissionMonitor {
    static let requestFinished = Notification.Name("GrantKit.requestFinished")

    #if os(macOS)
    /// Poll only during an explicit onboarding request. Errors remain errors.
    @MainActor
    public static func waitForGrant(
        check: @escaping @MainActor () async throws -> Bool,
        timeout: Duration = .seconds(180)
    ) async throws -> Bool {
        do {
            return try await poll(timeout: timeout, check: check)
        } catch is CancellationError where Task.isCancelled {
            return false
        }
    }
    #endif

    /// Resolves `true` as soon as `permission` is granted, or `false` on
    /// timeout or task cancellation.
    public static func waitForGrant(
        of permission: SystemPermission,
        timeout: Duration = .seconds(180)
    ) async -> Bool {
        await poll(timeout: timeout) { permission.isGranted }
    }

    private static func poll<Failure: Error>(
        timeout: Duration,
        check: @Sendable () async throws(Failure) -> Bool
    ) async throws(Failure) -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        repeat {
            guard !Task.isCancelled else { return false }
            if try await check() { return !Task.isCancelled }
            try? await Task.sleep(until: min(deadline, clock.now + .milliseconds(500)))
        } while clock.now < deadline
        return false
    }

    /// Yields the current status immediately, then again whenever it changes.
    /// Ends when the consuming task is cancelled.
    public static func updates(
        for permission: SystemPermission,
        every interval: Duration = .seconds(1)
    ) -> AsyncStream<Bool> {
        updates(every: interval) { permission.isGranted }
    }

    static func updates(
        every interval: Duration,
        check: @escaping @Sendable () -> Bool
    ) -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let task = Task {
                let (wakes, wake) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
                let observer = NotificationCenter.default.addObserver(
                    forName: requestFinished, object: nil, queue: nil
                ) { _ in wake.yield() }
                let timer = Task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: interval)
                        wake.yield()
                    }
                }
                defer {
                    timer.cancel()
                    NotificationCenter.default.removeObserver(observer)
                }

                var last = check()
                continuation.yield(last)
                for await _ in wakes {
                    let current = check()
                    if current != last {
                        last = current
                        continuation.yield(current)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
