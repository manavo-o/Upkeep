# Developing Upkeep

[Build](#build) · [Signing](#signing) · [Tests](#tests) · [Source layout](#source-layout)

## Build

Use an Apple silicon Mac with **Xcode 27**, the **macOS 27 SDK**, and a Rust toolchain with `cargo`.

```sh
git clone https://github.com/manavo-o/Upkeep.git
cd Upkeep
rustup target add aarch64-apple-darwin
./Scripts/build-app.sh
```

The script builds the Rust core, compiles the Swift executable, and packages `dist/Upkeep.app`.

## Signing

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

## Tests

Build the Rust library before invoking SwiftPM directly:

```sh
./Scripts/build-rust-cabi.sh
cargo test --manifest-path rust/upkeep_core/Cargo.toml
swift test
```

The [release workflow](../.github/workflows/release.yml) runs both test suites, builds the app, and packages the ZIP. Tags beginning with `v` publish GitHub Releases. CI uses ad-hoc signing.

## Source layout

The interface uses Swift 6, SwiftUI, and AppKit. A Rust library provides filesystem scanning, app discovery, and indexed package search through a C ABI.

| Directory | Contents |
| --- | --- |
| [Sources/Upkeep/App](../Sources/Upkeep/App) | Status menu, window coordination, and idle memory recovery |
| [Sources/Upkeep/UI](../Sources/Upkeep/UI) | Settings, shared controls, and floating panels |
| [Sources/Upkeep/Services](../Sources/Upkeep/Services) | Power and input control, Homebrew, cleanup, app removal, and updates |
| [rust/upkeep_core](../rust/upkeep_core) | Cleaner rules, filesystem sizing, app discovery, and package indexing |
| [Scripts](../Scripts) | Build, Rust integration, and app packaging |
| [Tests/UpkeepTests](../Tests/UpkeepTests) | Swift unit tests |

[Back to the README](../README.md)
