import AppKit
import CoreServices
import Foundation

/// Passive, coalesced macOS FSEvents monitor that keeps Rust's persistent APFS directory-size
/// cache coherent across app launches with near-zero idle CPU.
public final class APFSSizeCacheMonitor: @unchecked Sendable {
    public static let shared = APFSSizeCacheMonitor()

    private let queue = DispatchQueue(label: "com.local.Upkeep.fsevents", qos: .utility)
    private var stream: FSEventStreamRef?
    private var isStarted = false
    private var idleObserver: NSObjectProtocol?

    private static let cacheFileURL: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("com.local.Upkeep/apfs_size_cache.bin")
    }()

    private init() {}

    public func start() {
        queue.async { [weak self] in
            self?.startOnQueue()
        }
    }

    public func persistNow() {
        let path = Self.cacheFileURL.path
        queue.async {
            _ = UpkeepEngine.saveSizeCache(path: path)
        }
    }

    public func stop() {
        let path = Self.cacheFileURL.path
        queue.sync {
            _ = UpkeepEngine.saveSizeCache(path: path)
            UpkeepEngine.setSizeCacheFSEventsActive(false)
            if let stream = self.stream {
                FSEventStreamStop(stream)
                FSEventStreamInvalidate(stream)
                FSEventStreamRelease(stream)
                self.stream = nil
            }
            if let observer = self.idleObserver {
                NotificationCenter.default.removeObserver(observer)
                self.idleObserver = nil
            }
            self.isStarted = false
        }
    }

    private func startOnQueue() {
        guard !isStarted else { return }
        isStarted = true

        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidatePaths = [
            "/Applications",
            "\(home)/Applications",
            "\(home)/Library/Caches",
            "\(home)/Library/Developer/Xcode/DerivedData",
            "\(home)/Library/Logs",
            "\(home)/Library/Application Support"
        ].filter { FileManager.default.fileExists(atPath: $0) }

        guard !candidatePaths.isEmpty else {
            UpkeepEngine.setSizeCacheFSEventsActive(false)
            return
        }

        _ = UpkeepEngine.loadSizeCache(path: Self.cacheFileURL.path)

        var context = FSEventStreamContext(
            version: 0,
            info: nil,
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer
        )

        let callback: FSEventStreamCallback = { _, _, numEvents, eventPaths, _, _ in
            guard numEvents > 0 else { return }
            let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as? [String] ?? []
            for path in paths {
                UpkeepEngine.invalidateSizeCachePrefix(path)
            }
        }

        guard let created = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            candidatePaths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            2.0,
            flags
        ) else {
            UpkeepEngine.setSizeCacheFSEventsActive(false)
            return
        }

        FSEventStreamSetDispatchQueue(created, queue)
        if FSEventStreamStart(created) {
            self.stream = created
            UpkeepEngine.setSizeCacheFSEventsActive(true)
            self.idleObserver = NotificationCenter.default.addObserver(
                forName: IdleMemoryRecovery.workDidBecomeIdle,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                self?.persistNow()
            }
        } else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
            UpkeepEngine.setSizeCacheFSEventsActive(false)
        }
    }
}
