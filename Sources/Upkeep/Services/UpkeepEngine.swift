import Foundation
import CUpkeepCore

/// Swift bindings for the Rust `upkeep_core` C ABI.
public enum UpkeepEngine {

    private static let sharedJSONDecoder = JSONDecoder()

    /// Decodes a NUL-terminated UTF-8 JSON buffer returned by Rust without intermediate String/Data copies.
    @inline(__always)
    fileprivate static func decodeRustJSON<T: Decodable>(
        _ type: T.Type,
        from rawPtr: UnsafeMutablePointer<CChar>
    ) -> T? {
        let length = strlen(rawPtr)
        let data = Data(bytesNoCopy: rawPtr, count: length, deallocator: .none)
        return try? sharedJSONDecoder.decode(type, from: data)
    }

    /// Zero-JSON decoder for packed binary `UpkeepBinaryBuffer` returned by Rust Brew search / installed FFI.
    fileprivate static func decodeBrewBinaryBuffer(_ buf: UpkeepBinaryBuffer) -> [BrewPackageItem] {
        guard let ptr = buf.ptr, buf.len >= 4 else { return [] }
        let raw = UnsafeRawBufferPointer(start: ptr, count: buf.len)
        let count = Int(raw.loadUnaligned(fromByteOffset: 0, as: UInt32.self).littleEndian)
        var cursor = 4
        var results: [BrewPackageItem] = []
        results.reserveCapacity(count)

        @inline(__always)
        func readString() -> String? {
            guard cursor + 2 <= buf.len else { return nil }
            let len = Int(raw.loadUnaligned(fromByteOffset: cursor, as: UInt16.self).littleEndian)
            cursor += 2
            guard cursor + len <= buf.len else { return nil }
            let str: String
            if len == 0 {
                str = ""
            } else {
                let slice = UnsafeBufferPointer(start: ptr.advanced(by: cursor), count: len)
                str = String(decoding: slice, as: UTF8.self)
            }
            cursor += len
            return str
        }

        for _ in 0..<count {
            guard cursor < buf.len else { break }
            let flags = ptr[cursor]
            cursor += 1
            guard let name = readString(),
                  let desc = readString(),
                  let ver = readString(),
                  let hp = readString() else { break }
            results.append(BrewPackageItem(
                name: name,
                description: desc,
                version: ver,
                isCask: (flags & 0x01) != 0,
                isInstalled: (flags & 0x02) != 0,
                isOutdated: (flags & 0x04) != 0,
                isPinned: (flags & 0x08) != 0,
                homepage: hp
            ))
        }
        return results
    }

    /// Parallel Rust scan of Homebrew Cellar, Caskroom, and pinned kegs on disk.
    public static func scanBrewDirs(prefix: String = "/opt/homebrew") -> [BrewPackageItem]? {
        struct WireBrewPackage: Decodable {
            let name: String
            let description: String
            let version: String
            let is_cask: Bool
            let is_installed: Bool
            let is_outdated: Bool
            let is_pinned: Bool
            let homepage: String
        }
        let rawPtr: UnsafeMutablePointer<CChar>? = prefix.withCString { pPtr in
            upkeep_scan_brew_dirs_json(pPtr)
        }
        guard let rawPtr else { return nil }
        defer { upkeep_string_free(rawPtr) }
        guard let decoded = decodeRustJSON([WireBrewPackage].self, from: rawPtr) else { return nil }
        return decoded.map {
            BrewPackageItem(
                name: $0.name,
                description: $0.description,
                version: $0.version,
                isCask: $0.is_cask,
                isInstalled: $0.is_installed,
                isOutdated: $0.is_outdated,
                isPinned: $0.is_pinned,
                homepage: $0.homepage
            )
        }
    }

    // MARK: - Persistent Rust Brew Search Index

    public final class RustBrewIndex: @unchecked Sendable {
        private let itemsLock = NSLock()
        private let ptr: OpaquePointer?
        private var items: [BrewPackageItem] = []

        private struct WireBrewPackage: Codable {
            let name: String
            let description: String
            let version: String
            let is_cask: Bool
            let is_installed: Bool
            let is_outdated: Bool
            let is_pinned: Bool
            let homepage: String

            func toItem() -> BrewPackageItem {
                BrewPackageItem(
                    name: name,
                    description: description,
                    version: version,
                    isCask: is_cask,
                    isInstalled: is_installed,
                    isOutdated: is_outdated,
                    isPinned: is_pinned,
                    homepage: homepage
                )
            }
        }

        public init() {
            self.ptr = upkeep_brew_index_new()
        }

        deinit {
            if let ptr {
                upkeep_brew_index_free(ptr)
            }
        }

        public var count: Int {
            guard let ptr else { return 0 }
            return Int(upkeep_brew_index_count(ptr))
        }

        /// Immediately evicts the in-memory Rust slab and Swift snapshot to minimize idle RAM.
        public func clear() {
            itemsLock.lock()
            items.removeAll()
            itemsLock.unlock()
            if let ptr {
                upkeep_brew_index_clear(ptr)
            }
        }

        public func load(items: [BrewPackageItem]) {
            let wire = items.map {
                WireBrewPackage(
                    name: $0.name,
                    description: $0.description,
                    version: $0.version,
                    is_cask: $0.isCask,
                    is_installed: $0.isInstalled,
                    is_outdated: $0.isOutdated,
                    is_pinned: $0.isPinned,
                    homepage: $0.homepage
                )
            }
            guard let data = try? JSONEncoder().encode(wire),
                  let jsonStr = String(data: data, encoding: .utf8),
                  let ptr else { return }

            itemsLock.lock()
            self.items = items
            itemsLock.unlock()

            // Rust index uses its own internal RwLock; no outer Swift lock needed.
            _ = jsonStr.withCString { cstr in
                upkeep_brew_index_load_json(ptr, cstr)
            }
        }

        /// Streaming disk-file loader for Homebrew `formula.json` and `cask.json`.
        /// Streams directly into Rust's contiguous byte slab without loading raw JSON into Swift RAM.
        @discardableResult
        public func loadAPIFiles(formulaePath: String?, casksPath: String?, prefix: String = "/opt/homebrew") -> Int {
            guard let ptr else { return 0 }
            let fPath = formulaePath ?? ""
            let cPath = casksPath ?? ""
            let loadedCount: UInt32 = fPath.withCString { fPtr in
                cPath.withCString { cPtr in
                    prefix.withCString { pPtr in
                        upkeep_brew_index_load_api_files(ptr, fPtr, cPtr, pPtr)
                    }
                }
            }
            return Int(loadedCount)
        }

        /// Zero-copy raw-byte loader for Homebrew `formula.json` and `cask.json`.
        /// Parses both files and merges local Cellar/Caskroom state in parallel inside Rust.
        @discardableResult
        public func loadAPI(formulaeData: Data?, casksData: Data?, prefix: String = "/opt/homebrew") -> Int {
            guard let ptr else { return 0 }
            let fData = formulaeData ?? Data()
            let cData = casksData ?? Data()
            let loadedCount: UInt32 = fData.withUnsafeBytes { fBuf in
                cData.withUnsafeBytes { cBuf in
                    prefix.withCString { pPtr in
                        upkeep_brew_index_load_api_bytes(
                            ptr,
                            fBuf.bindMemory(to: UInt8.self).baseAddress,
                            fData.count,
                            cBuf.bindMemory(to: UInt8.self).baseAddress,
                            cData.count,
                            pPtr
                        )
                    }
                }
            }
            return Int(loadedCount)
        }

        /// Loads the compact binary Homebrew catalog cache (<5ms) and merges local Cellar/Caskroom state in parallel.
        @discardableResult
        public func loadBinaryCache(path: String, prefix: String = "/opt/homebrew") -> Int {
            guard let ptr else { return 0 }
            let loaded: UInt32 = path.withCString { cPtr in
                prefix.withCString { pPtr in
                    upkeep_brew_index_load_binary_cache(ptr, cPtr, pPtr)
                }
            }
            return Int(loaded)
        }

        /// Persists the current Homebrew catalog index to a compact binary cache file atomically.
        @discardableResult
        public func saveBinaryCache(path: String) -> Bool {
            guard let ptr else { return false }
            return path.withCString { cPtr in
                upkeep_brew_index_save_binary_cache(ptr, cPtr)
            }
        }

        /// Refreshes local Cellar/Caskroom/pinned state in-place (~5ms) without re-parsing API JSON.
        @discardableResult
        public func refreshLocal(prefix: String = "/opt/homebrew") -> Int {
            guard let ptr else { return 0 }
            let count: UInt32 = prefix.withCString { pPtr in
                upkeep_brew_index_refresh_local(ptr, pPtr)
            }
            return Int(count)
        }

        /// Returns installed packages (with outdated/pinned/description metadata) via zero-JSON binary FFI.
        public func installedPackages() -> [BrewPackageItem] {
            guard let ptr else { return [] }
            let buf = upkeep_brew_index_installed_bin(ptr)
            defer { upkeep_buffer_free(buf) }
            return UpkeepEngine.decodeBrewBinaryBuffer(buf)
        }

        /// Searches directly inside the Rust index and decodes top-N hits via zero-JSON binary FFI.
        public func searchJSON(
            query: String,
            filterCasks: Bool?,
            limit: Int = 80,
            installedOnly: Bool = false
        ) -> [BrewPackageItem] {
            searchJSON(query: query, filterCasks: filterCasks, limit: limit, installedOnly: installedOnly, token: nil)
        }

        private func searchJSON(
            query: String,
            filterCasks: Bool?,
            limit: Int,
            installedOnly: Bool,
            token: OpaquePointer?
        ) -> [BrewPackageItem] {
            guard let ptr else { return [] }
            let filterMode: Int32 = filterCasks == nil ? -1 : (filterCasks! ? 1 : 0)
            let buf = query.withCString { qPtr in
                upkeep_brew_index_search_cancellable_bin(ptr, qPtr, UInt32(max(1, limit)), filterMode, installedOnly, token)
            }
            defer { upkeep_buffer_free(buf) }
            return UpkeepEngine.decodeBrewBinaryBuffer(buf)
        }

        private final class SearchCancellation: @unchecked Sendable {
            let token = upkeep_brew_search_cancellation_new()
            func cancel() { upkeep_brew_search_cancel(token) }
            deinit { upkeep_brew_search_cancellation_free(token) }
        }

        func searchCancellable(query: String, filterCasks: Bool?, limit: Int) async throws -> [BrewPackageItem] {
            let cancellation = SearchCancellation()
            return try await withTaskCancellationHandler {
                try Task.checkCancellation()
                let hits = await Task.detached(priority: .userInitiated) {
                    self.searchJSON(query: query, filterCasks: filterCasks, limit: limit,
                                    installedOnly: false, token: cancellation.token)
                }.value
                try Task.checkCancellation()
                return hits
            } onCancel: {
                cancellation.cancel()
            }
        }

        /// Zero-allocation index search when Swift already holds the matching `items` slice.
        public func search(query: String, filterCasks: Bool?, limit: Int = 120) -> [BrewPackageItem] {
            guard let ptr else { return [] }
            let filterMode: Int32 = filterCasks == nil ? -1 : (filterCasks! ? 1 : 0)
            var matches = [UpkeepMatch](repeating: UpkeepMatch(index: 0, score: 0), count: max(1, limit))

            let count = query.withCString { qPtr in
                matches.withUnsafeMutableBufferPointer { buf in
                    upkeep_brew_index_search_fast(ptr, qPtr, filterMode, buf.baseAddress, UInt32(buf.count))
                }
            }

            itemsLock.lock()
            let snapshot = items
            itemsLock.unlock()

            var results: [BrewPackageItem] = []
            results.reserveCapacity(Int(count))
            for i in 0..<Int(count) {
                let idx = Int(matches[i].index)
                if idx < snapshot.count {
                    results.append(snapshot[idx])
                }
            }
            return results
        }
    }

    // MARK: - Zero-Allocation Fuzzy Matcher

    /// UTF-8 fuzzy matching with Rust’s thread-local nucleo matcher.
    public static func scoreFuzzy(query: String, candidate: String) -> Int? {
        if query.isEmpty { return 0 }

        let s = query.withCString { qPtr in
            candidate.withCString { cPtr in
                upkeep_fuzzy_score(qPtr, cPtr)
            }
        }
        return s >= 0 ? Int(s) : nil
    }

    // MARK: - Fast Byte-Stream ANSI Escape Stripper

    public static func stripANSI(_ input: String) -> String {
        // Fast path: zero allocations and zero FFI overhead when no ESC (0x1B) byte is present.
        guard input.utf8.contains(0x1B) else { return input }

        return input.withCString { cstr in
            guard let out = upkeep_strip_ansi(cstr) else { return input }
            defer { upkeep_string_free(out) }
            return String(cString: out)
        }
    }

    // MARK: - Mole Clean Parser (Dual Delimiters: '·' and '|')

    public static func parseMoleCleanOutput(_ raw: String, isDryRun: Bool) -> MoleCleanSummary {
        struct WireSummary: Decodable {
            let total_reclaimed: String
            let item_count: Int
            let lines: [String]
            let is_dry_run: Bool
        }
        let decoded: WireSummary? = raw.withCString { cstr in
            guard let out = upkeep_parse_mole_clean_json(cstr, isDryRun) else { return nil }
            defer { upkeep_string_free(out) }
            return decodeRustJSON(WireSummary.self, from: out)
        }
        if let decoded {
            return MoleCleanSummary(
                totalReclaimed: decoded.total_reclaimed,
                itemCount: decoded.item_count,
                lines: decoded.lines,
                isDryRun: decoded.is_dry_run
            )
        }

        let cleaned = stripANSI(raw)
        var lines: [String] = []
        var totalReclaimed = "0 B"
        var parsedItemCount: Int? = nil
        var fallbackItemCount = 0

        for line in cleaned.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            if trimmed.hasPrefix("✓") || trimmed.hasPrefix("○") || trimmed.hasPrefix("➤") || trimmed.hasPrefix("◎") {
                lines.append(trimmed)
                if (trimmed.hasPrefix("✓") && !trimmed.contains("Nothing to clean")) || trimmed.hasPrefix("○") {
                    fallbackItemCount += 1
                }
            }

            for marker in ["Removed:", "Would remove:", "Potential space:"] {
                if let range = trimmed.range(of: marker) {
                    let tail = String(trimmed[range.upperBound...])
                    let parts: [String]
                    if tail.contains("|") {
                        parts = tail.components(separatedBy: "|")
                    } else {
                        parts = tail.components(separatedBy: "·")
                    }

                    if let first = parts.first {
                        totalReclaimed = first.trimmingCharacters(in: .whitespaces)
                    }

                    for part in parts {
                        let lower = part.lowercased().trimmingCharacters(in: .whitespaces)
                        if lower.contains("items") {
                            let digits = lower.filter { $0.isNumber }
                            if let num = Int(digits) {
                                parsedItemCount = num
                            }
                        }
                    }
                }
            }
        }

        return MoleCleanSummary(
            totalReclaimed: totalReclaimed,
            itemCount: parsedItemCount ?? fallbackItemCount,
            lines: lines,
            isDryRun: isDryRun
        )
    }

    // MARK: - Two-Phase & Parallel Application Scanner

    /// Phase 1 instant app discovery (<15ms): reads app names, paths, and Info.plist bundle IDs
    /// without blocking on recursive directory size walks.
    public static func scanInstalledApplicationsMetadata() async -> [MoleInstalledApp] {
        return await Task.detached(priority: .userInitiated) {
            struct AppMetadata: Decodable {
                let name: String
                let bundle_id: String
                let path: String
            }

            guard let raw = upkeep_scan_applications_metadata_json() else { return [] }
            defer { upkeep_string_free(raw) }
            return (decodeRustJSON([AppMetadata].self, from: raw) ?? []).map { app in
                MoleInstalledApp(
                    name: app.name,
                    bundleId: app.bundle_id.isEmpty ? nil : app.bundle_id,
                    source: "Applications",
                    uninstallName: app.name,
                    path: app.path,
                    size: nil
                )
            }
        }.value
    }

    /// Full parallel scanner of /Applications and ~/Applications with APFS-accurate bundle sizes.
    public static func scanInstalledApplications() async -> [MoleInstalledApp] {
        await sizeInstalledApplications(scanInstalledApplicationsMetadata())
    }

    static func sizeInstalledApplications(_ apps: [MoleInstalledApp]) async -> [MoleInstalledApp] {
        let paths = apps.map(\.path)
        let sizes = await calculatePathSizes(paths)
        return zip(apps, sizes).map { app, size in
            MoleInstalledApp(
                name: app.name,
                bundleId: app.bundleId,
                source: app.source,
                uninstallName: app.uninstallName,
                path: app.path,
                size: size
            )
        }
    }

    private static func calculatePathSizes(_ paths: [String]) async -> [Int64] {
        guard !paths.isEmpty else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let allocated = paths.map { strdup($0) }
            defer { for pointer in allocated { free(pointer) } }
            if allocated.allSatisfy({ $0 != nil }) {
                let input = allocated.map { $0.map { UnsafePointer($0) } }
                var output = [UInt64](repeating: 0, count: input.count)
                if upkeep_calculate_path_sizes(input, &output, input.count) {
                    return output.map { Int64(clamping: $0) }
                }
            }
            return paths.map { calculatePathSize(atPath: $0) }
        }.value
    }

    /// Computes accurate physical disk usage for a single file or directory path.
    public static func calculatePathSize(atPath path: String) -> Int64 {
        return path.withCString { cstr in
            Int64(upkeep_calculate_path_size(cstr))
        }
    }

    // MARK: - Persistent APFS Directory-Size Cache (FSEvents-Coherent)

    @discardableResult
    public static func loadSizeCache(path: String) -> Int {
        Int(path.withCString { upkeep_size_cache_load($0) })
    }

    @discardableResult
    public static func saveSizeCache(path: String) -> Bool {
        path.withCString { upkeep_size_cache_save($0) }
    }

    public static func setSizeCacheFSEventsActive(_ active: Bool) {
        upkeep_size_cache_set_fsevents_active(active)
    }

    public static func invalidateSizeCachePrefix(_ path: String) {
        path.withCString { upkeep_size_cache_invalidate_prefix($0) }
    }

    public static func clearSizeCache() {
        upkeep_size_cache_clear()
    }

    /// Parallel Rust Uninstaller inspector (Mole-parity leftovers + APFS sizes + Caskroom match)
    /// decoded via zero-JSON packed binary FFI.
    public static func inspectAppForUninstallRust(
        app: MoleInstalledApp,
        brewPrefix: String = "/opt/homebrew"
    ) async -> UninstallInspection? {
        return await Task.detached(priority: .userInitiated) {
            let buf: UpkeepBinaryBuffer = app.name.withCString { namePtr in
                (app.bundleId ?? "").withCString { bidPtr in
                    app.path.withCString { pathPtr in
                        brewPrefix.withCString { prefixPtr in
                            upkeep_inspect_app_uninstall_bin(namePtr, bidPtr, pathPtr, prefixPtr)
                        }
                    }
                }
            }
            defer { upkeep_buffer_free(buf) }
            guard let ptr = buf.ptr, buf.len >= 9 else { return nil }
            let raw = UnsafeRawBufferPointer(start: ptr, count: buf.len)
            var cursor = 0

            @inline(__always)
            func readU8() -> UInt8? {
                guard cursor + 1 <= buf.len else { return nil }
                let v = ptr[cursor]
                cursor += 1
                return v
            }
            @inline(__always)
            func readU32() -> UInt32? {
                guard cursor + 4 <= buf.len else { return nil }
                let v = raw.loadUnaligned(fromByteOffset: cursor, as: UInt32.self).littleEndian
                cursor += 4
                return v
            }
            @inline(__always)
            func readU64() -> UInt64? {
                guard cursor + 8 <= buf.len else { return nil }
                let v = raw.loadUnaligned(fromByteOffset: cursor, as: UInt64.self).littleEndian
                cursor += 8
                return v
            }
            @inline(__always)
            func readString() -> String? {
                guard cursor + 2 <= buf.len else { return nil }
                let len = Int(raw.loadUnaligned(fromByteOffset: cursor, as: UInt16.self).littleEndian)
                cursor += 2
                guard cursor + len <= buf.len else { return nil }
                let s = len == 0 ? "" : String(decoding: UnsafeBufferPointer(start: ptr.advanced(by: cursor), count: len), as: UTF8.self)
                cursor += len
                return s
            }
            @inline(__always)
            func readOptString() -> String?? {
                guard cursor + 2 <= buf.len else { return nil }
                let rawLen = raw.loadUnaligned(fromByteOffset: cursor, as: UInt16.self).littleEndian
                cursor += 2
                if rawLen == UInt16.max { return .some(nil) }
                let len = Int(rawLen)
                guard cursor + len <= buf.len else { return nil }
                let s = len == 0 ? "" : String(decoding: UnsafeBufferPointer(start: ptr.advanced(by: cursor), count: len), as: UTF8.self)
                cursor += len
                return .some(s)
            }

            guard let topFlags = readU8(),
                  let caskOpt = readOptString(),
                  let vendorOpt = readOptString(),
                  let count = readU32() else { return nil }
            let hasSiblingApp = (topFlags & 0x01) != 0

            var leftovers: [UninstallLeftoverItem] = []
            leftovers.reserveCapacity(Int(count))
            for _ in 0..<Int(count) {
                guard let sizeBytes = readU64(),
                      let flags = readU8(),
                      let path = readString(),
                      let displayPath = readString(),
                      let category = readString(),
                      let holdbackOpt = readOptString() else { break }
                leftovers.append(UninstallLeftoverItem(
                    path: path,
                    displayPath: displayPath,
                    category: category,
                    sizeBytes: Int64(clamping: sizeBytes),
                    isSystem: (flags & 0x01) != 0,
                    defaultSelected: (flags & 0x02) != 0,
                    holdbackReason: holdbackOpt
                ))
            }
            return UninstallInspection(
                app: app,
                leftovers: leftovers,
                homebrewCaskToken: caskOpt,
                hasSiblingApp: hasSiblingApp,
                officialUninstallerVendor: vendorOpt
            )
        }.value
    }

    /// Comprehensive native macOS Cleaner dry-run scanner via Rust getattrlistbulk + Rayon
    /// and zero-JSON packed binary FFI.
    public static func scanCleanerNative() async -> CleanerScanResult {
        return await Task.detached(priority: .userInitiated) {
            let buf = upkeep_scan_cleaner_bin()
            defer { upkeep_buffer_free(buf) }
            guard let ptr = buf.ptr, buf.len >= 32 else {
                return CleanerScanResult.empty
            }
            let raw = UnsafeRawBufferPointer(start: ptr, count: buf.len)
            var cursor = 0

            @inline(__always)
            func readU8() -> UInt8? {
                guard cursor + 1 <= buf.len else { return nil }
                let v = ptr[cursor]
                cursor += 1
                return v
            }
            @inline(__always)
            func readU32() -> UInt32? {
                guard cursor + 4 <= buf.len else { return nil }
                let v = raw.loadUnaligned(fromByteOffset: cursor, as: UInt32.self).littleEndian
                cursor += 4
                return v
            }
            @inline(__always)
            func readU64() -> UInt64? {
                guard cursor + 8 <= buf.len else { return nil }
                let v = raw.loadUnaligned(fromByteOffset: cursor, as: UInt64.self).littleEndian
                cursor += 8
                return v
            }
            @inline(__always)
            func readString() -> String? {
                guard cursor + 2 <= buf.len else { return nil }
                let len = Int(raw.loadUnaligned(fromByteOffset: cursor, as: UInt16.self).littleEndian)
                cursor += 2
                guard cursor + len <= buf.len else { return nil }
                let s = len == 0 ? "" : String(decoding: UnsafeBufferPointer(start: ptr.advanced(by: cursor), count: len), as: UTF8.self)
                cursor += len
                return s
            }
            @inline(__always)
            func readOptString() -> String?? {
                guard cursor + 2 <= buf.len else { return nil }
                let rawLen = raw.loadUnaligned(fromByteOffset: cursor, as: UInt16.self).littleEndian
                cursor += 2
                if rawLen == UInt16.max { return .some(nil) }
                let len = Int(rawLen)
                guard cursor + len <= buf.len else { return nil }
                let s = len == 0 ? "" : String(decoding: UnsafeBufferPointer(start: ptr.advanced(by: cursor), count: len), as: UTF8.self)
                cursor += len
                return .some(s)
            }

            guard let totalBytes = readU64(),
                  let selectedBytes = readU64(),
                  let itemCount = readU32(),
                  let scanDurationMs = readU64(),
                  let catCount = readU32() else {
                return CleanerScanResult.empty
            }

            var categories: [CleanerCategory] = []
            categories.reserveCapacity(Int(catCount))
            for _ in 0..<Int(catCount) {
                guard let catId = readString(),
                      let catTitle = readString(),
                      let catTotal = readU64(),
                      let itemsLen = readU32() else { break }
                var items: [CleanerItem] = []
                items.reserveCapacity(Int(itemsLen))
                for _ in 0..<Int(itemsLen) {
                    guard let sizeBytes = readU64(),
                          let flags = readU8(),
                          let id = readString(),
                          let category = readString(),
                          let name = readString(),
                          let path = readString(),
                          let displayPath = readString(),
                          let holdbackOpt = readOptString() else { break }
                    items.append(CleanerItem(
                        id: id,
                        category: category,
                        name: name,
                        path: path,
                        displayPath: displayPath,
                        sizeBytes: Int64(clamping: sizeBytes),
                        defaultSelected: (flags & 0x01) != 0,
                        holdbackReason: holdbackOpt,
                        requiresAdmin: (flags & 0x02) != 0
                    ))
                }
                categories.append(CleanerCategory(
                    id: catId,
                    title: catTitle,
                    totalBytes: Int64(clamping: catTotal),
                    items: items
                ))
            }

            return CleanerScanResult(
                totalBytes: Int64(clamping: totalBytes),
                selectedBytes: Int64(clamping: selectedBytes),
                itemCount: Int(itemCount),
                scanDurationMs: Int(scanDurationMs),
                categories: categories
            )
        }.value
    }

    /// Safe parallel native Rust Cleaner executor with strict allowlist & symlink guards.
    public static func cleanPathsNative(_ paths: [String], dryRun: Bool = false) async -> CleanExecutionResult {
        return await Task.detached(priority: .userInitiated) {
            struct WireFailedItem: Decodable {
                let path: String
                let error: String
            }
            struct WireExecPayload: Decodable {
                let reclaimed_bytes: UInt64
                let removed_count: Int
                let failed_items: [WireFailedItem]
                let duration_ms: UInt64
                let dry_run: Bool
            }
            guard let jsonData = try? JSONEncoder().encode(paths),
                  let jsonStr = String(data: jsonData, encoding: .utf8) else {
                return CleanExecutionResult.empty(dryRun: dryRun)
            }
            let rawPtr: UnsafeMutablePointer<CChar>? = jsonStr.withCString { cstr in
                upkeep_clean_paths_json(cstr, dryRun)
            }
            guard let rawPtr else {
                return CleanExecutionResult.empty(dryRun: dryRun)
            }
            defer { upkeep_string_free(rawPtr) }
            guard let payload = decodeRustJSON(WireExecPayload.self, from: rawPtr) else {
                return CleanExecutionResult.empty(dryRun: dryRun)
            }
            return CleanExecutionResult(
                reclaimedBytes: Int64(payload.reclaimed_bytes),
                removedCount: payload.removed_count,
                failedItems: payload.failed_items.map { CleanFailedItem(path: $0.path, error: $0.error) },
                durationMs: Int(payload.duration_ms),
                dryRun: payload.dry_run
            )
        }.value
    }
}
