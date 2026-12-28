#if os(macOS)
import AppKit
import CoreGraphics

/// Locates the frontmost System Settings window so the guidance panel can
/// dock to it and follow it around.
///
/// `CGWindowListCopyWindowInfo` returns window metadata (owner, bounds,
/// layer) without any permission; only reading pixels needs Screen Recording.
enum SettingsWindowLocator {
    private static let settingsBundleIdentifier = "com.apple.systempreferences"

    struct Snapshot {
        let frame: CGRect
        let visibleFrame: CGRect
    }

    static var isSettingsRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: settingsBundleIdentifier).isEmpty
    }

    /// The System Settings main window in AppKit screen coordinates, or nil
    /// while Settings is not frontmost or has no usable window yet.
    static func frontmostWindow() -> Snapshot? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == settingsBundleIdentifier,
              let windowInfo = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }

        let candidates = windowInfo.compactMap { info -> CGRect? in
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == app.processIdentifier,
                  let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let cgFrame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return nil }

            // Ignore sheets, toolbars, and other small accessory windows.
            guard cgFrame.width > 320, cgFrame.height > 240 else { return nil }
            return cgFrame
        }

        let screens = NSScreen.screens
        guard var frame = candidates.max(by: { $0.area < $1.area }),
              let primary = screens.first else { return nil }
        frame.origin.y = primary.frame.height - frame.maxY
        let screen = screens.max {
            $0.frame.intersection(frame).area < $1.frame.intersection(frame).area
        }
        return Snapshot(frame: frame, visibleFrame: (screen ?? primary).visibleFrame)
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
#endif
