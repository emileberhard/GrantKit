#if os(macOS)
import ApplicationServices
import AVFoundation
import CoreGraphics
import Foundation
import IOKit.hid

/// A macOS privacy permission that GrantKit can check and guide the user
/// through granting.
public enum SystemPermission: CaseIterable, Identifiable, Sendable {
    case microphone
    case accessibility
    case inputMonitoring
    case screenRecording

    public var id: Self { self }

    /// The name macOS uses for this permission in System Settings.
    public var title: LocalizedStringResource {
        switch self {
        case .microphone: LocalizedStringResource("Microphone", bundle: #bundle, comment: "The Microphone permission as Settings names it.")
        case .accessibility: LocalizedStringResource("Accessibility", bundle: #bundle, comment: "The Accessibility pane in System Settings > Privacy & Security.")
        case .inputMonitoring: LocalizedStringResource("Input Monitoring", bundle: #bundle, comment: "The Input Monitoring pane in System Settings > Privacy & Security.")
        case .screenRecording: LocalizedStringResource("Screen Recording", bundle: #bundle, comment: "The Screen Recording pane in System Settings > Privacy & Security.")
        }
    }

    /// Whether the permission is currently granted.
    ///
    /// Screen Recording caveat: `CGPreflightScreenCaptureAccess` reflects the
    /// state the process launched with and does not observe a mid-session
    /// grant, so a fresh grant only reads as granted after relaunch. macOS
    /// itself offers "Quit & Reopen" when the toggle flips, which covers the
    /// guided flow.
    public var isGranted: Bool {
        switch self {
        case .microphone:
            AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        case .accessibility:
            AXIsProcessTrusted()
        case .inputMonitoring:
            CGPreflightListenEventAccess()
                || IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        case .screenRecording:
            CGPreflightScreenCaptureAccess()
        }
    }

    /// The anchor of this permission's pane in System Settings.
    var paneAnchor: String {
        switch self {
        case .microphone: "Privacy_Microphone"
        case .accessibility: "Privacy_Accessibility"
        case .inputMonitoring: "Privacy_ListenEvent"
        case .screenRecording: "Privacy_ScreenCapture"
        }
    }
}

/// A settings destination, not a claim that another app has permission.
public enum PermissionPane: Sendable {
    case system(SystemPermission)
    case fullDiskAccess

    var title: LocalizedStringResource {
        switch self {
        case .system(let permission): permission.title
        case .fullDiskAccess: LocalizedStringResource("Full Disk Access", bundle: #bundle, comment: "The Full Disk Access pane in System Settings > Privacy & Security.")
        }
    }

    var settingsURL: URL {
        let anchor = switch self {
        case .system(let permission): permission.paneAnchor
        case .fullDiskAccess: "Privacy_AllFiles"
        }
        return URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)")!
    }
}
#endif
