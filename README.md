<img src="Resources/Icons/AppIcon.png" align="right" width="88" height="88" alt="Upkeep app icon">

# Upkeep

A macOS menu bar app for disk cleanup, app removal, Homebrew, keeping your Mac awake, and locking the keyboard while you clean it.

**[Download the latest release](https://github.com/manavo-o/Upkeep/releases/latest)** · [Release notes](RELEASE_NOTES.md) · [User guide](docs/usage.md)

Requires **macOS 26 or later** and **Apple silicon**.

## Features

- **[Cleaner](docs/usage.md#cleaner)** — Scan caches, logs, old installers, and build artifacts. Review paths and sizes before deleting selected files.
- **[Uninstaller](docs/usage.md#uninstaller)** — Review an app alongside its preferences, caches, support files, and other leftovers. Move the app and selected user files to Trash.
- **[Homebrew](docs/usage.md#homebrew)** — Search formulae and casks in a floating window. Install, upgrade, uninstall, and pin packages; inspect command output in Activity.
- **[Caffeinate](docs/usage.md#caffeinate)** — Prevent idle sleep for a timed session or until stopped. Keep the display awake too, or let it sleep. Optional closed-lid mode is available in Settings.
- **[Clean Keys](docs/usage.md#clean-keys)** — Lock keyboard input for 30 seconds to 2 minutes, with optional screen dimming and pointer locking. Hold **⌘ + Esc** for one second to unlock early.

## Install

1. Download `Upkeep-v*.zip` from [GitHub Releases](https://github.com/manavo-o/Upkeep/releases/latest).
2. Extract it and move **Upkeep.app** to **Applications**.
3. Launch Upkeep. Click the cup icon in the menu bar and choose **Open Upkeep…**.

Upkeep starts in the menu bar without opening a window or adding a Dock icon. The cup fills in while Caffeinate is active.

Homebrew is optional. Cleaner and native app removal work with the bundled engine. Homebrew package management and cask removal use your existing `brew` installation.

Use **Check for Updates…** to check for new releases, then **Install & Relaunch** to update.

## Usage

Open tools directly from the menu bar or from Settings. Press **⌘F** in Settings to find a setting; use **⌘K** in floating Homebrew search to open package actions.

The [user guide](docs/usage.md) covers each tool, cleanup categories, removal behavior, and [keyboard shortcuts](docs/usage.md#keyboard-shortcuts).

Cleaner permanently deletes selected files. Native app removal sends the app and selected user leftovers to Trash; selected system leftovers are permanently deleted. Both show the paths for review before removal.

## Permissions and privacy

Clean Keys needs **Accessibility** access in **System Settings → Privacy & Security → Accessibility**. Closed-lid Caffeinate asks for administrator approval to install its helper. Removing selected system files also requires administrator authorization.

File scans and cached package searches run locally. Upkeep has no analytics or telemetry. It contacts GitHub for updates and `formulae.brew.sh` for package metadata. Homebrew commands may contact taps, registries, and download hosts.

## Build from source

Use an Apple silicon Mac with **Xcode 27**, the **macOS 27 SDK**, and a Rust toolchain with `cargo`.

```sh
git clone https://github.com/manavo-o/Upkeep.git
cd Upkeep
rustup target add aarch64-apple-darwin
./Scripts/build-app.sh
```

The script builds the Rust core, compiles the Swift executable, and packages `dist/Upkeep.app`.

For a build you intend to launch, run the script from a Terminal session with access to your login keychain. Verify the signature before replacing your running copy:

```sh
codesign --verify --deep --strict dist/Upkeep.app
codesign -dv --verbose=4 dist/Upkeep.app
```

Look for `Authority=Upkeep Local Signing` or `Authority=Apple Development: …`, then run:

```sh
open dist/Upkeep.app
```

Sandboxed builds can fall back to ad-hoc signing, which invalidates saved Accessibility permission between builds. After switching from an ad-hoc build to a persistent signature, toggle Upkeep off and back on once in Accessibility settings if Clean Keys still asks for access.

### Tests

Build the Rust library before invoking SwiftPM directly:

```sh
./Scripts/build-rust-cabi.sh
cargo test --manifest-path rust/upkeep_core/Cargo.toml
swift test
```

The [release workflow](.github/workflows/release.yml) runs both test suites, builds the app, and packages the ZIP. Tags beginning with `v` publish GitHub Releases. CI uses ad-hoc signing.

### Source layout

The interface uses Swift 6, SwiftUI, and AppKit. A Rust library provides filesystem scanning, app discovery, and indexed package search through a C ABI.

| Directory | Contents |
| --- | --- |
| [Sources/Upkeep/App](Sources/Upkeep/App) | Status menu, window coordination, and idle memory recovery |
| [Sources/Upkeep/UI](Sources/Upkeep/UI) | Settings, shared controls, and floating panels |
| [Sources/Upkeep/Services](Sources/Upkeep/Services) | Power and input control, Homebrew, cleanup, app removal, and updates |
| [rust/upkeep_core](rust/upkeep_core) | Cleaner rules, filesystem sizing, app discovery, and package indexing |
| [Scripts](Scripts) | Build, Rust integration, and app packaging |
| [Tests/UpkeepTests](Tests/UpkeepTests) | Swift unit tests |

## Contributing

For bugs and feature requests, [open an issue](https://github.com/manavo-o/Upkeep/issues). Include the Upkeep version, macOS version, and steps to reproduce the problem. For Homebrew issues, include relevant Activity output with private paths and credentials removed.

For code changes, follow [AGENTS.md](AGENTS.md), run the tests above, and describe what changed and how you verified it in your pull request.
