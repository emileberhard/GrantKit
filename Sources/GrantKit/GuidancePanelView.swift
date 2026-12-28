#if os(macOS)
import SwiftUI

/// Where the drag arrow points, from the panel toward the permission list.
enum GuidanceArrowDirection: String {
    case left = "arrow.left"
    case right = "arrow.right"
    case up = "arrow.up"
}

/// Content of the floating guidance panel: the instruction, the draggable
/// app chip with a directional arrow toward the permission list, and a
/// close button.
struct GuidancePanelView: View {
    let permission: PermissionPane
    let app: AppIdentity
    var arrowDirection = GuidanceArrowDirection.right
    var onClose: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Drag \(app.displayName) into the list, then turn it on to allow \(String(localized: permission.title)).", bundle: #bundle, comment: "Floating panel beside System Settings. The first variable is the app's name, the second the System Settings pane, such as Accessibility.")
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close", bundle: #bundle, comment: "Closes the floating permission guidance panel."))
            }
            HStack(spacing: 12) {
                if arrowDirection == .left {
                    arrow
                }
                AppDragChip(app: app)
                    .frame(height: 44)
                if arrowDirection != .left {
                    arrow
                }
            }
        }
        .padding(14)
        // Narrow enough to fit beside a mid-screen System Settings window
        // (and to hug a corner when resting inside it); the instruction
        // wraps to two lines instead of stretching the panel wide.
        .frame(width: 360)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator))
    }

    private var arrow: some View {
        Image(systemName: arrowDirection.rawValue)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(.tint)
            .frame(width: 24)
    }
}
#endif
