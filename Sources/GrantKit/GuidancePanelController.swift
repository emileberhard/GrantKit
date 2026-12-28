#if os(macOS)
import AppKit
import QuartzCore
import SwiftUI

/// The floating guidance panel: a borderless, non-activating window that
/// flies in next to the System Settings window and follows it around while
/// the user drags the app into the permission list.
@MainActor
final class GuidancePanelController: NSObject {
    private let panel: NSPanel
    private let panelState = GuidancePanelState()
    private let onUserDismiss: () -> Void

    private enum Phase {
        case waitingForSettings(source: CGRect)
        case flying(Flight, CADisplayLink)
        case docked
        case dismissed
    }

    private var phase: Phase
    private var followTask: Task<Void, Never>?

    init(
        permission: PermissionPane,
        app: AppIdentity,
        flyingFrom source: CGRect,
        onUserDismiss: @escaping () -> Void
    ) {
        phase = .waitingForSettings(source: source)
        self.onUserDismiss = onUserDismiss
        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.animationBehavior = .none

        let hosting = NSHostingView(rootView: GuidancePanelView(permission: permission, app: app, state: panelState) { [weak self] in
            self?.userDismissed()
        })
        hosting.setFrameSize(hosting.fittingSize)
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
    }

    func show() {
        let panelSize = panel.frame.size
        followTask = Task { [weak self] in
            await self?.follow(panelSize: panelSize)
        }
    }

    func dismiss() {
        if case .dismissed = phase { return }
        if case .flying(_, let displayLink) = phase { displayLink.invalidate() }
        phase = .dismissed
        followTask?.cancel()
        panel.orderOut(nil)
        panel.contentView = nil
    }

    private func userDismissed() {
        dismiss()
        onUserDismiss()
    }

    // MARK: Following System Settings

    /// Repositions against the System Settings window until dismissed, and
    /// ends the whole flow when the user quits System Settings.
    private func follow(panelSize: CGSize) async {
        var settingsSeenRunning = false
        while !Task.isCancelled {
            if SettingsWindowLocator.isSettingsRunning {
                settingsSeenRunning = true
            } else if settingsSeenRunning {
                userDismissed()
                return
            }

            if let snapshot = SettingsWindowLocator.frontmostWindow() {
                dock(GuidancePanelDock(panelSize: panelSize, beside: snapshot))
            } else if case .docked = phase {
                // Settings lost frontmost or has no usable window; hide until
                // it comes back rather than floating over unrelated apps.
                panel.orderOut(nil)
            }

            try? await Task.sleep(for: .milliseconds(150))
        }
    }

    private func dock(_ dock: GuidancePanelDock) {
        if panelState.arrowDirection != dock.arrowDirection {
            panelState.arrowDirection = dock.arrowDirection
        }

        switch phase {
        case .waitingForSettings(let source):
            startFlight(from: source, to: dock.frame)
        case .flying(var flight, let displayLink):
            flight.destination = dock.frame
            phase = .flying(flight, displayLink)
        case .docked:
            panel.setFrameOrigin(dock.frame.origin)
            panel.orderFrontRegardless()
        case .dismissed:
            break
        }
    }

    // MARK: Flight animation

    /// The Codex-style entrance: a critically damped spring along a quadratic
    /// Bézier arc from where the user clicked to the dock position. A display
    /// link (not an async loop) because window-frame animation must step at
    /// display refresh rate to look right.
    struct Flight {
        let start: CGRect
        var destination: CGRect
        let startTime = CACurrentMediaTime()
        static let duration: TimeInterval = 0.72

        var isFinished: Bool { CACurrentMediaTime() - startTime >= Self.duration }

        func frame() -> CGRect {
            let elapsed = max(0, CACurrentMediaTime() - startTime)
            let omega = (2 * Double.pi) / Self.duration
            let progress = min(1, 1 - exp(-omega * elapsed) * (1 + omega * elapsed))
            return Self.interpolate(from: start, to: destination, progress: progress)
        }

        static func interpolate(from start: CGRect, to end: CGRect, progress: Double) -> CGRect {
            let p = CGFloat(progress)
            let size = CGSize(
                width: start.width + (end.width - start.width) * p,
                height: start.height + (end.height - start.height) * p
            )
            let s = CGPoint(x: start.midX, y: start.midY)
            let e = CGPoint(x: end.midX, y: end.midY)
            let distance = hypot(e.x - s.x, e.y - s.y)
            let lift = min(140, max(44, distance * 0.18))
            let control = CGPoint(x: (s.x + e.x) / 2, y: max(s.y, e.y) + lift)
            let q = 1 - p
            let center = CGPoint(
                x: q * q * s.x + 2 * q * p * control.x + p * p * e.x,
                y: q * q * s.y + 2 * q * p * control.y + p * p * e.y
            )
            return CGRect(
                x: center.x - size.width / 2,
                y: center.y - size.height / 2,
                width: size.width,
                height: size.height
            )
        }
    }

    private func startFlight(from source: CGRect, to destination: CGRect) {
        let flight = Flight(start: source, destination: destination)
        panel.alphaValue = 0.9
        panel.setFrame(source, display: false)
        panel.orderFrontRegardless()

        let displayLink = panel.displayLink(target: self, selector: #selector(stepFlight))
        displayLink.add(to: .main, forMode: .common)
        phase = .flying(flight, displayLink)
    }

    @objc
    private func stepFlight() {
        guard case .flying(let flight, let displayLink) = phase else { return }
        if flight.isFinished {
            displayLink.invalidate()
            phase = .docked
            panel.alphaValue = 1
            panel.setFrame(flight.destination, display: true)
            return
        }
        let frame = flight.frame()
        panel.alphaValue = 0.9 + 0.1 * min(1, (CACurrentMediaTime() - flight.startTime) / Flight.duration)
        panel.setFrame(frame, display: true)
    }
}
#endif
