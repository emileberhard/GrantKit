#if os(macOS)
import AppKit

/// The app presented in the guidance panel: the name shown in the
/// instruction, and the bundle the user drags into the System Settings
/// permission list.
public struct AppIdentity: Sendable {
    public let displayName: String
    public let bundleURL: URL

    public init(displayName: String, bundleURL: URL) {
        self.displayName = displayName
        self.bundleURL = bundleURL
    }

    /// The current app.
    public static var main: AppIdentity {
        let bundle = Bundle.main
        return AppIdentity(
            displayName: bundle.declaredName ?? bundle.bundleURL.deletingPathExtension().lastPathComponent,
            bundleURL: bundle.bundleURL
        )
    }

    @MainActor
    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: bundleURL.path)
    }
}
#endif
