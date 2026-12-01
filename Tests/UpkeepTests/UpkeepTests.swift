import XCTest
@testable import UpkeepCore

final class UpkeepTests: XCTestCase {
    func testStripANSI() {
        let raw = "\u{001B}[32m✓ User app cache · 18 items, 2.4GB\u{001B}[0m"
        let clean = CLIExecutor.stripANSI(raw)
        XCTAssertEqual(clean, "✓ User app cache · 18 items, 2.4GB")
    }

    func testParseMoleOutput() {
        let sample = """
        ➤ User essentials
        ✓ User app cache · 18 items, 2.4GB
        ✓ User app logs · 7 items, 12.8MB
        Removed: 4.5GB · 97 items
        """
        let summary = MoleService.parseCleanOutput(sample, isDryRun: false)
        XCTAssertEqual(summary.totalReclaimed, "4.5GB")
        XCTAssertEqual(summary.itemCount, 97)
        XCTAssertEqual(summary.lines.count, 3)
    }

    func testFuzzyRanking() {
        let exact = SwiftFuzzyMatcher.score(query: "ripgrep", candidate: "ripgrep") ?? -1
        let prefix = SwiftFuzzyMatcher.score(query: "rip", candidate: "ripgrep") ?? -1
        let loose = SwiftFuzzyMatcher.score(query: "rip", candidate: "archive-zip") ?? -1
        XCTAssertGreaterThan(exact, prefix)
        XCTAssertGreaterThan(prefix, loose)
    }

    @MainActor
    func testKeepAwakeLifecycle() {
        let manager = KeepAwakeManager.shared
        manager.start(durationMinutes: 30, mode: .displayAndSystem)
        XCTAssertTrue(manager.isActive)
        XCTAssertNotNil(manager.remainingSeconds)
        manager.stop()
        XCTAssertFalse(manager.isActive)
        XCTAssertEqual(manager.formattedRemaining, "Off")
    }

    func testRustBrewIndexMmapCacheAndBinarySearchFFI() {
        let index = UpkeepEngine.RustBrewIndex()
        let sample = [
            BrewPackageItem(
                name: "ripgrep",
                description: "Search tool like grep and The Silver Searcher",
                version: "14.1.0",
                isCask: false,
                isInstalled: true,
                isOutdated: false,
                isPinned: false,
                homepage: "https://github.com/BurntSushi/ripgrep"
            ),
            BrewPackageItem(
                name: "bat",
                description: "Clone of cat with syntax highlighting",
                version: "0.24.0",
                isCask: false,
                isInstalled: false,
                isOutdated: false,
                isPinned: false,
                homepage: "https://github.com/sharkdp/bat"
            ),
            BrewPackageItem(
                name: "visual-studio-code",
                description: "Open-source code editor",
                version: "1.95.0",
                isCask: true,
                isInstalled: false,
                isOutdated: false,
                isPinned: false,
                homepage: "https://code.visualstudio.com"
            )
        ]
        index.load(items: sample)
        XCTAssertEqual(index.count, 3)

        let hits = index.searchJSON(query: "rg", filterCasks: nil, limit: 10)
        XCTAssertEqual(hits.first?.name, "ripgrep")

        let descHits = index.searchJSON(query: "highlighting", filterCasks: false, limit: 10)
        XCTAssertEqual(descHits.first?.name, "bat")

        let installed = index.installedPackages()
        XCTAssertEqual(installed.map(\.name), ["ripgrep"])

        let cacheURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("upkeep_test_catalog_\(ProcessInfo.processInfo.processIdentifier).bin")
        let emptyPrefix = FileManager.default.temporaryDirectory
            .appendingPathComponent("upkeep_test_prefix_\(ProcessInfo.processInfo.processIdentifier)")
        try? FileManager.default.createDirectory(at: emptyPrefix, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: cacheURL)
            try? FileManager.default.removeItem(at: emptyPrefix)
        }

        XCTAssertTrue(index.saveBinaryCache(path: cacheURL.path))
        let reloaded = UpkeepEngine.RustBrewIndex()
        XCTAssertEqual(reloaded.loadBinaryCache(path: cacheURL.path, prefix: emptyPrefix.path), 3)
        XCTAssertEqual(reloaded.searchJSON(query: "rg", filterCasks: nil, limit: 10).first?.name, "ripgrep")
    }
}
