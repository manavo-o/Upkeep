## What’s new in Upkeep v1.6.5

- **Fixed Homebrew Upgrades & Live Reconciliation**: Allowed Homebrew to refresh stale local formula and cask metadata during package upgrades and installs, and added automatic UI refresh when background catalog reconciliation or package actions finish.
- **Instant Homebrew HUD & Search**: Removed blocking Ruby calls from the HUD and search critical path using Rust's linked-keg resolution and `catalog.bin` (`<5 ms`), with non-blocking background reconciliation.
- **Persistent FSEvents-Coherent APFS Size Cache**: Added a CRC32-verified `apfs_size_cache.bin` paired with a passive coalesced `FSEventStream` monitor (`APFSSizeCacheMonitor`) so repeat Cleaner and Uninstaller scans skip unchanged directory trees.
- **Parallel SIMD Catalog Ingestion & Fast APFS Deletion**: Added read-only `mmap` + parallel field-skipping JSON parsing for Homebrew catalog files, parallel `openat` + `getattrlistbulk` + `unlinkat` Cleaner deletion, zero-JSON binary FFI for Cleaner and Uninstaller, and pre-rasterized 64×64px `CGImage` app icons.

The release archive supports Apple silicon Macs running macOS 26 or later. The Homebrew package browser uses native tabs on macOS 27.

[Previous releases](https://github.com/manavo-o/Upkeep/releases)
