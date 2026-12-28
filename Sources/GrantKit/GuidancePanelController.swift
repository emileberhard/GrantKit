#if os(macOS)
import AppKit
import SwiftUI

/// The floating guidance panel: a borderless, non-activating window that
/// flies in next to the System Settings window and follows it around while
/// the user drags the app into the permission list.
@MainActor
final class GuidancePanelController: NSObject {
    private enum Phase {
        case waitingForSettings
        case flying(Flight)
        case docked
    }

    private let panel = NSPanel(
        contentRect: .zero,
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    private let content: NSHostingView<GuidancePanelView>
    private let onUserDismiss: () -> Void

    private var phase = Phase.waitingForSettings
    private var followTask: Task<Void, Never>?
    private var displayLink: CADisplayLink?

    init(permission: PermissionPane, app: AppIdentity, onUserDismiss: @escaping () -> Void) {
        content = NSHostingView(rootView: GuidancePanelView(permission: permission, app: app))
        self.onUserDismiss = onUserDismiss
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.animationBehavior = .none

        content.rootView.onClose = { [weak self] in self?.userDismissed() }
        panel.contentView = content
        panel.setContentSize(content.fittingSize)
    }

    /// Flies in from the mouse, where the user just clicked, once System
    /// Settings has a window.
    func show() {
        let source = NSEvent.mouseLocation
        followTask = Task { await follow(flyingFrom: source) }
    }

    func dismiss() {
        followTask?.cancel()
        displayLink?.invalidate()
        panel.orderOut(nil)
    }

    private func userDismissed() {
        dismiss()
        onUserDismiss()
    }

    // MARK: Following System Settings

    /// Repositions against the System Settings window until dismissed, and
    /// ends the whole flow when the user quits System Settings.
    private func follow(flyingFrom source: CGPoint) async {
        var settingsHasRun = false
        while !Task.isCancelled {
            if let settings = SettingsWindow.app {
                settingsHasRun = true
                update(for: SettingsWindow.frontmost(of: settings), flyingFrom: source)
            } else if settingsHasRun {
                userDismissed()
            }
            try? await Task.sleep(for: .milliseconds(150))
        }
    }

    private func update(for window: SettingsWindow?, flyingFrom source: CGPoint) {
        let target = window.map { dock(to: $0) }
        switch (phase, target) {
        case (.waitingForSettings, let target?):
            startFlight(from: source, to: target)
        case (.flying(var flight), let target?):
            flight.destination = target
            phase = .flying(flight)
        case (.docked, let target?):
            panel.setFrameOrigin(target.origin)
            panel.orderFrontRegardless()
        case (.docked, nil):
            // Settings lost frontmost or has no usable window; hide until
            // it comes back rather than floating over unrelated apps.
            panel.orderOut(nil)
        case (_, nil):
            break
        }
    }

    /// System Settings' sidebar has a fixed width. The left dock lays the
    /// panel over it so the panel's right edge meets the content pane where
    /// the permission list begins — visually attached to the window, arrow
    /// pointing straight at the list.
    private static let settingsSidebarWidth: CGFloat = 210

    /// Over the Settings window's sidebar at the top left, ending where the
    /// content pane begins. The sidebar is the only thing under the panel
    /// there, so it never crowds the permission list — unlike the right side,
    /// where the list and its toggles live. When the window hugs the left
    /// screen edge, the panel docks fully outside on the right instead, and
    /// only if both fail does it rest inside the window, tucked into its
    /// bottom-right corner with the up-arrow pointing at the list above.
    /// Always clamped to the visible frame.
    private func dock(to window: SettingsWindow) -> CGRect {
        let size = content.fittingSize
        let bounds = window.visibleScreenFrame.insetBy(dx: 8, dy: 8)
        var direction = GuidanceArrowDirection.right
        var origin = CGPoint(
            x: window.frame.minX + Self.settingsSidebarWidth - size.width,
            y: window.frame.maxY - size.height - 72
        )
        if origin.x < bounds.minX {
            origin.x = window.frame.maxX + 12
            direction = .left
        }
        if origin.x + size.width > bounds.maxX {
            origin.x = window.frame.maxX - size.width - 20
            origin.y = window.frame.minY + 16
            direction = .up
        }
        if content.rootView.arrowDirection != direction {
            content.rootView.arrowDirection = direction
        }
        origin.x = max(origin.x, bounds.minX)
        origin.y = min(max(origin.y, bounds.minY), bounds.maxY - size.height)
        return CGRect(origin: origin, size: size)
    }

    // MARK: Flight animation

    /// The Codex-style entrance: a critically damped spring along a quadratic
    /// Bézier arc from where the user clicked to the dock position. A display
    /// link (not an async loop) because window-frame animation must step at
    /// display refresh rate to look right.
    struct Flight {
        static let duration: TimeInterval = 0.72

        let source: CGPoint
        var destination: CGRect
        let startTime = CACurrentMediaTime()

        func frame(progress: CGFloat) -> CGRect {
            let lift = min(140, max(44, hypot(destination.midX - source.x, destination.midY - source.y) * 0.18))
            let peak = CGPoint(x: (source.x + destination.midX) / 2, y: max(source.y, destination.midY) + lift)
            func along(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * progress }
            let size = CGSize(width: along(32, destination.width), height: along(32, destination.height))
            let center = CGPoint(
                x: along(along(source.x, peak.x), along(peak.x, destination.midX)),
                y: along(along(source.y, peak.y), along(peak.y, destination.midY))
            )
            return CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
        }
    }

    private func startFlight(from source: CGPoint, to target: CGRect) {
        phase = .flying(Flight(source: source, destination: target))
        stepFlight()
        panel.orderFrontRegardless()
        displayLink = panel.displayLink(target: self, selector: #selector(stepFlight))
        displayLink?.add(to: .main, forMode: .common)
    }

    @objc
    private func stepFlight() {
        guard case .flying(let flight) = phase else { return }
        let elapsed = CACurrentMediaTime() - flight.startTime
        guard elapsed < Flight.duration else {
            displayLink?.invalidate()
            phase = .docked
            panel.alphaValue = 1
            panel.setFrame(flight.destination, display: true)
            return
        }
        panel.alphaValue = 0.9 + 0.1 * elapsed / Flight.duration
        let progress = Spring(response: Flight.duration, dampingRatio: 1).value(target: 1.0, time: elapsed)
        panel.setFrame(flight.frame(progress: progress), display: true)
    }
}
#endif
