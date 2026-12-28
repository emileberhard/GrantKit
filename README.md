# GrantKit

macOS and iOS permission onboarding: check a privacy permission with one
property, request it with one call. Permissions macOS can prompt for use the
system prompt; the rest open the exact System Settings pane with a floating
panel that the user drags the app from straight into the permission list —
the flow popularized by OpenAI's Codex app (and Sky before it).

Requires macOS 26+ or iOS 26+, with the Swift toolchain in Xcode 27.2.
The macOS Accessibility and Input Monitoring flows require an unsandboxed host.
GrantKit does not grant permissions itself; the user and operating system decide.

On iOS, `SystemPermission` and `PermissionGuide` cover the microphone: a
`.notDetermined` request shows the system prompt, a `.denied` one opens the
app's Settings page. iOS terminates the app when the toggle flips, so derive
onboarding from persistent state and resume on relaunch. `StepScaffold` and
`HeroSymbol` give an app's onboarding steps one shared layout and inherit its
button style and tint.

## Installation

Add `https://github.com/emileberhard/GrantKit.git` as a Swift package
dependency, pinned with `exact:` to a version tag, and link the `GrantKit`
product. It has no external dependencies.

## Usage

```swift
import GrantKit

// Check
if SystemPermission.accessibility.isGranted { ... }

// Guided request — resolves when granted, dismissed, or timed out
let granted = await PermissionGuide.request(.inputMonitoring)

// Observe for a settings screen (macOS)
for await granted in PermissionMonitor.updates(for: .accessibility) {
    ...
}
```

`request` checks the calling app only. For another permission owner, use
`PermissionGuide.guide(to:app:check:)`. Supply its `AppIdentity` and an async,
throwing check executed by that owner, such as a protected-file probe for
`.fullDiskAccess`. `PermissionPane` is a settings destination; it does not
imply that the presenting app can query another app's authorization. Owner
checks must bound their own work and cooperate with cancellation, and their
errors propagate. The wait ends after three minutes.

Microphone requests require `NSMicrophoneUsageDescription` in the host app's
Info.plist.

## What it does under the hood

- Opens the exact privacy pane via `x-apple.systempreferences:` deep links.
- Shows a borderless, non-activating panel that flies in with a damped-spring
  Bézier arc and follows the System Settings window (window metadata via
  `CGWindowListCopyWindowInfo` — no Screen Recording permission needed).
- The drag chip is an `NSDraggingSource` providing the app bundle's file URL,
  which System Settings' permission lists accept as a drop.
- Grant detection polls every 0.5 s. The undocumented
  `com.apple.accessibility.api` distributed notification was deliberately
  skipped: it fires unreliably per pane and the apps that use it keep a
  polling backstop anyway.
- Existing grants are never reset during onboarding.
- Screen Recording's preflight is frozen per-process: a fresh grant reads as
  granted only after relaunch. macOS shows its own "Quit & Reopen" dialog in
  that flow.

## Demo

```bash
swift run GrantKitDemo
```

Prior art studied: [zats/permiso](https://github.com/zats/permiso),
[jaywcjlove/PermissionFlow](https://github.com/jaywcjlove/PermissionFlow),
[riko2chen/AskForPermission](https://github.com/riko2chen/AskForPermission),
plus the permission handling in alt-tab-macos, Loop, Ice, and DockDoor.

## Development

Select Xcode matching `.xcode-version`, then run `just test` and `just build-ios`.
The demo is macOS-only and microphone status-only because a bare executable
has no usage-description Info.plist. Tests do not request real permissions.

See [PRIVACY.md](PRIVACY.md) for the package’s local data handling and the
responsibilities of host apps.

## License and support

MIT; see [LICENSE](LICENSE). Questions and reproducible bugs belong in
[GitHub issues](https://github.com/emileberhard/GrantKit/issues).
Report vulnerabilities through
[private vulnerability reporting](https://github.com/emileberhard/GrantKit/security/advisories/new)
or contact eberhard.emil@gmail.com.
