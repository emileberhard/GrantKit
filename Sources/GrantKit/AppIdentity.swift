#if os(macOS)
import Foundation

/// The app presented in the guidance panel: the name shown in the
/// instruction, and the bundle the user drags into the System Settings
/// permission list.
public struct AppIdentity: Sendable {
    let displayName: String
    let bundleURL: URL

    public init(displayName: String, bundleURL: URL) {
        self.displayName = displayName
        self.bundleURL = bundleURL
    }

    static var main: AppIdentity {
        let bundle = Bundle.main
        let displayName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.bundleURL.deletingPathExtension().lastPathComponent
        return AppIdentity(displayName: displayName, bundleURL: bundle.bundleURL)
    }
}
#endif
