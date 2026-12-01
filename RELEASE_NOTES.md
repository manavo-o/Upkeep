## What’s new in Upkeep v1.6.4

- **Instant Homebrew HUD & Search**: Removed blocking Ruby `brew` calls from the HUD/search critical path using Rust's `var/homebrew/linked` keg resolution and `catalog.bin` (`<5 ms`), with non-blocking background Ruby reconciliation.
- **Persistent FSEvents-Coherent APFS Size Cache**: Added a CRC32-verified `apfs_size_cache.bin` paired with a passive coalesced `FSEventStream` monitor (`APFSSizeCacheMonitor`) so repeat Cleaner and Uninstaller scans skip unchanged directory trees.
- **Parallel SIMD Homebrew JSON Ingestion**: Replaced `serde_json` ingestion of the 30 MB `formula.json` and `cask.json` catalogs with read-only `mmap` and a parallel `memchr`/`memchr2` field-skipping parser.
- **Parallel `openat` + `getattrlistbulk` + `unlinkat` Deletion**: Accelerated Cleaner directory purges on APFS by fanning out top-level subdirectories across the bounded worker pool with `openat` and `unlinkat`.
- **Zero-JSON Binary FFI**: Switched Cleaner scans (`upkeep_scan_cleaner_bin`) and Uninstaller inspections (`upkeep_inspect_app_uninstall_bin`) to packed binary buffers decoded directly in Swift.
- **Lower Icon Memory Footprint**: `AppIconView` now pre-rasterizes 64×64px `@2x` `CGImage` thumbnails off the main thread instead of retaining full-resolution `NSImage` drawing closures.

The release archive supports Apple silicon Macs running macOS 26 or later. The Homebrew package browser uses native tabs on macOS 27.

[Previous releases](https://github.com/manavo-o/Upkeep/releases)
