#if os(macOS)
import CoreGraphics

/// Where the panel rests beside System Settings, and which way its arrow
/// points from there.
///
/// Over the Settings window's sidebar at the top left, ending where the
/// content pane begins. The sidebar is the only thing under the panel
/// there, so it never crowds the permission list — unlike the right side,
/// where the list and its toggles live. When the window hugs the left
/// screen edge, the panel docks fully outside on the right instead, and
/// only if both fail does it rest inside the window, tucked into its
/// bottom-right corner with the up-arrow pointing at the list above.
/// Always clamped to the visible frame.
struct GuidancePanelDock {
    let frame: CGRect
    let arrowDirection: GuidanceArrowDirection

    /// System Settings' sidebar has a fixed width. The left dock lays the
    /// panel over it so the panel's right edge meets the content pane where
    /// the permission list begins — visually attached to the window, arrow
    /// pointing straight at the list.
    private static let settingsSidebarWidth: CGFloat = 210

    init(panelSize: CGSize, beside settings: SettingsWindowLocator.Snapshot) {
        let window = settings.frame
        let visible = settings.visibleFrame
        var direction = GuidanceArrowDirection.right
        var origin = CGPoint(
            x: window.minX + Self.settingsSidebarWidth - panelSize.width,
            y: window.maxY - panelSize.height - 72
        )
        if origin.x < visible.minX + 8 {
            origin.x = window.maxX + 12
            direction = .left
        }
        if origin.x + panelSize.width > visible.maxX - 8 {
            origin.x = window.maxX - panelSize.width - 20
            origin.y = window.minY + 16
            direction = .up
        }
        origin.x = min(
            max(origin.x, visible.minX + 8),
            visible.maxX - panelSize.width - 8
        )
        origin.y = min(
            max(origin.y, visible.minY + 8),
            visible.maxY - panelSize.height - 8
        )
        frame = CGRect(origin: origin, size: panelSize)
        arrowDirection = direction
    }
}
#endif
