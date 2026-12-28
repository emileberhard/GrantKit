# GrantKit

Public MIT Swift package for permission guidance on macOS 26+ and iOS 26+.
Keep secrets, personal data, private infrastructure and real user fixtures out
of every committed file and message. Read the
[architecture record](docs/architecture.md) before changing a boundary below.
`CLAUDE.md` is a symlink to this file.

## Invariants

- `SystemPermission` reads only the calling process's authorization.
  `PermissionPane` names a Settings destination and says nothing about another
  app's authorization, so `guide(to:app:timeout:check:)` requires a check
  executed by the real owner.
- Owner checks must bound their work and cooperate with cancellation. Their
  errors propagate, but a dismissed or cancelled wait returns false when its
  check returns or throws CancellationError; polling checks its deadline between completed checks.
- Never reset existing permission grants as an onboarding side effect.
- iOS onboarding views stay theme-neutral; the host owns sequencing and style.
- Public titles are `LocalizedStringResource`, so host literals resolve in the
  host's catalog. The package's own text resolves with `bundle: #bundle`; a new
  string needs every language in `Localizable.xcstrings`, which tests check.
- No microphone capture, networking, analytics or persistent permission store
  belongs in this package. The host declares usage descriptions and entitlements.
- Tests use synthetic identities and raise no permission prompts.

## Commands

| Command | Purpose |
| --- | --- |
| `just test` | Compile the macOS library and demo and run the tests |
| `just build-ios` | Compile the iOS library without signing; tests do not cover iOS |
| `just demo` | Open interactive macOS UI; only when asked |

Recipes and CI select the Xcode that `.xcode-version` names through
`scripts/select-xcode`.

## Release

Push an annotated plain `MAJOR.MINOR.PATCH` tag on `main`, newer than every
version tag, at a commit a push to `main` ended on. `release.yml` rejects any
other tag, waits for that commit's push CI and publishes the tag message as the
GitHub release notes. SwiftPM consumers resolve the immutable source tag; there
is nothing to build, sign or deploy.
