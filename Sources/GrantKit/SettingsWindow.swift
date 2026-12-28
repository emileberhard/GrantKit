#if os(macOS)
import AppKit

/// The frontmost System Settings window, so the guidance panel can dock to it
/// and follow it around.
///
/// `CGWindowListCopyWindowInfo` returns window metadata (owner, bounds,
/// layer) without any permission; only reading pixels needs Screen Recording.
struct SettingsWindow {
    static var app: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first
    }

    /// In AppKit screen coordinates.
    let frame: CGRect
    let visibleScreenFrame: CGRect

    /// Nil while Settings is not frontmost or has no usable window yet.
    static func frontmost(of app: NSRunningApplication) -> SettingsWindow? {
        guard app.isActive,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }

        let frames = windows
            .filter { $0[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0 }
            .compactMap { CGRect(dictionaryRepresentation: $0[kCGWindowBounds as String] as! CFDictionary) }
            // Ignore sheets, toolbars, and other small accessory windows.
            .filter { $0.width > 320 && $0.height > 240 }

        guard var frame = frames.max(by: { $0.area < $1.area }),
              let mainDisplay = NSScreen.screens.first
        else { return nil }
        // Core Graphics measures down from the main display's top edge, AppKit up from its bottom.
        frame.origin.y = mainDisplay.frame.height - frame.maxY

        let screen = NSScreen.screens.max { $0.frame.intersection(frame).area < $1.frame.intersection(frame).area }
        return SettingsWindow(frame: frame, visibleScreenFrame: (screen ?? mainDisplay).visibleFrame)
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
#endif
