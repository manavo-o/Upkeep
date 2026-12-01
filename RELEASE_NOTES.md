## What’s new in Upkeep v1.6.3

- Homebrew search now uses ARM64 NEON bitmask pre-filtering, zero-copy memory-mapped `catalog.bin` v2 caching, and packed binary FFI instead of JSON decoding on every keystroke.
- Cleaner and Uninstaller directory sizing now skips empty folders via `ATTR_DIR_ENTRYCOUNT`, opens directories directly before falling back to `lstat`, steals work across wide directory trees, and uses `getattrlistbulk` modification times and fast XML plist scanning.
- Accessibility permission prompts now register `Upkeep.app` directly, and the standalone `UpkeepSelfTest` binary has been removed in favor of standard Swift unit tests.
- Added optional Profile-Guided Optimization (`UPKEEP_PGO`) support for `upkeep_core` builds.

The release archive supports Apple silicon Macs running macOS 26 or later. The Homebrew package browser uses native tabs on macOS 27.

[Previous releases](https://github.com/manavo-o/Upkeep/releases)
