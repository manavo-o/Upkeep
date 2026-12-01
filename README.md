<p align="center">
  <a href="https://github.com/manavo-o/Upkeep/releases/latest">
    <img src="Resources/Icons/AppIcon.png" width="112" height="112" alt="Upkeep">
  </a>
</p>

<h1 align="center">Upkeep</h1>

<p align="center">
  A native macOS menu bar app for cleanup, Homebrew, and power controls.
</p>

<p align="center">
  <a href="https://github.com/manavo-o/Upkeep/releases/latest"><strong>Download for macOS</strong></a>
  &nbsp;·&nbsp;
  <a href="docs/usage.md">User guide</a>
  &nbsp;·&nbsp;
  <a href="RELEASE_NOTES.md">Release notes</a>
</p>

<p align="center">macOS 26 or later · Apple silicon</p>

## Installation

1. Download `Upkeep-v*.zip` from the [latest release](https://github.com/manavo-o/Upkeep/releases/latest).
2. Unzip it and move **Upkeep.app** to **Applications**.
3. Launch Upkeep, then choose **Open Upkeep…** from its menu bar icon.

Upkeep runs in the menu bar. It does not open a window or appear in the Dock on launch.

Homebrew is optional. Package management uses your existing `brew` installation; Cleaner and native app removal work without it.

## Features

| Tool | What it does |
| :--- | :--- |
| **[Cleaner](docs/usage.md#cleaner)** | Scan caches, logs, installers, and build artifacts. Review paths and sizes before deletion. |
| **[Uninstaller](docs/usage.md#uninstaller)** | Review an app and its related files, then choose what to remove. |
| **[Homebrew](docs/usage.md#homebrew)** | Search formulae and casks. Install, upgrade, uninstall, and pin packages from a floating window. |
| **[Caffeinate](docs/usage.md#caffeinate)** | Keep your Mac awake for a timed session or until stopped, with optional display and closed-lid controls. |
| **[Clean Keys](docs/usage.md#clean-keys)** | Temporarily lock keyboard and optional pointer input while you clean your Mac. |

Press **⌘F** to search Settings or **⌘K** for package actions in floating Homebrew search. During Clean Keys, hold **⌘ + Esc** for one second to unlock early.

See the [user guide](docs/usage.md) for tool settings, removal behavior, updates, and [keyboard shortcuts](docs/usage.md#keyboard-shortcuts).

## Permissions

- **Clean Keys** needs Accessibility access under **System Settings → Privacy & Security → Accessibility**.
- **Closed-lid Caffeinate** asks for administrator approval to install its helper.
- **System file removal** requires administrator authorization.

Cleaner permanently deletes selected files. Native app removal moves the app and selected user leftovers to Trash; selected system leftovers are permanently deleted. Review the paths before confirming removal.

## Privacy

File scans and cached package searches run locally. Upkeep has no analytics or telemetry.

Network requests include GitHub update checks and downloads, plus package metadata from `formulae.brew.sh`. Homebrew commands may contact taps, registries, and download hosts.

## Development

The app uses Swift 6, SwiftUI, and AppKit, with a Rust core for scanning, app discovery, and package search. Building requires an Apple silicon Mac, Xcode 27 with the macOS 27 SDK, and Rust.

```sh
git clone https://github.com/manavo-o/Upkeep.git
cd Upkeep
rustup target add aarch64-apple-darwin
./Scripts/build-app.sh
```

The app is built at `dist/Upkeep.app`. Before launching a local build, follow the [signing instructions](docs/development.md#signing) to preserve Accessibility permissions across builds.

[Development guide](docs/development.md) · [Running tests](docs/development.md#tests) · [Source layout](docs/development.md#source-layout)

## Support and contributions

[Open an issue](https://github.com/manavo-o/Upkeep/issues) with your Upkeep version, macOS version, and steps to reproduce the problem. For Homebrew issues, include relevant Activity output with private information removed.

For pull requests, follow [AGENTS.md](AGENTS.md), run the [tests](docs/development.md#tests), and describe what changed and how you verified it.
