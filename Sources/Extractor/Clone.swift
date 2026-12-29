import Darwin
import Foundation
import ReaderCore
import Synchronization

extension Extractor {
    /// Makes `target` an APFS clone of `source`, as `clonefile(2)` does: 0 when done, else -1
    /// with `errno` set and nothing made.
    package typealias CloneCall = @Sendable (_ source: String, _ target: String) -> Int32

    package static let cloneFile: CloneCall = { source, target in
        // No `CLONE_ACL`: the source's access rules stay behind, as when files are written.
        clonefile(source, target, UInt32(CLONE_NOFOLLOW | CLONE_NOOWNERCOPY))
    }

    /// The BSD flags a user can set, minus the one that marks a compressed file.
    private static let clearedFlags = UInt32(UF_SETTABLE) & ~UInt32(UF_COMPRESSED)

    /// Stages a `.app` already on disk as an APFS clone, which writes no file data. The result
    /// matches what `stage` writes: the same modes (no setuid, setgid or sticky), times, xattrs
    /// and quarantine, with no ACLs or file flags. Hard links become separate files.
    ///
    /// Returns nil, with `area` still empty, when the volume can't clone `source` (another
    /// volume, not APFS): use `stage` then. Changes to `source` after this never reach the
    /// staged copy. On any error, including cancellation, the area is discarded.
    public static func stageByCloning(
        _ source: URL, into area: StagingArea, options: StageOptions = StageOptions(),
        progress: (@Sendable (StageProgress) -> Void)? = nil
    ) throws -> StagedApp? {
        try stageByCloning(source, into: area, options: options, progress: progress, clone: cloneFile)
    }

    package static func stageByCloning(
        _ source: URL, into area: StagingArea, options: StageOptions,
        progress: (@Sendable (StageProgress) -> Void)?, clone: CloneCall
    ) throws -> StagedApp? {
        let target = area.url.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        let callerQoS = qos_class_self()
        defer { pthread_set_qos_class_self_np(callerQoS, 0) }
        do {
            let quarantine = try options.quarantine.map(Quarantine.staged(from:))
            var priority = WorkerPriority(job: options.job, background: options.priority == .background)
            if options.job.isPaused { options.job.waitWhilePaused(isCancelled: options.isCancelled) }
            priority.update()
            if options.isCancelled() { throw ExtractorError.cancelled }
            guard clone(source.path, target.path) == 0 else {
                removeTree(target.path)
                return nil
            }
            // Everything from here changes the clone, never the source.
            let tree = try StagedTree(at: target.path, isCancelled: options.isCancelled)
            try forEachInParallel(
                tree.items, job: options.job, background: options.priority == .background,
                isCancelled: options.isCancelled
            ) { item in
                try normalise(item, quarantine: quarantine)
                if item.isFolder {
                    try copyModificationTime(
                        from: source.path + item.path.dropFirst(target.path.count), to: item.path)
                }
            }
            progress?(StageProgress(bytesDone: tree.totalBytes, bytesTotal: tree.totalBytes))
            return StagedApp(url: target, area: area)
        } catch {
            discard(area)
            throw error
        }
    }

    /// Gives a cloned item what a written one would have.
    private static func normalise(_ item: StagedTree.Item, quarantine: String?) throws {
        let path = item.path
        // First: a locked (`uchg`) item refuses every other change.
        if item.flags & clearedFlags != 0 {
            guard lchflags(path, item.flags & ~clearedFlags) == 0 else {
                throw ExtractorError.io(errno: errno, operation: "chflags", path: path)
            }
        }
        if item.mode & ~mode_t(Writer.permissionMask) != 0 {
            guard fchmodat(AT_FDCWD, path, item.mode & mode_t(Writer.permissionMask), AT_SYMLINK_NOFOLLOW) == 0 else {
                throw ExtractorError.io(errno: errno, operation: "chmod", path: path)
            }
        }
        try withOwnerWrite(path) {
            for name in try xattrNames(path) where name != Quarantine.attributeName && !Writer.copies(name) {
                // The kernel may refuse to give up its own bookkeeping; it stays then.
                _ = removexattr(path, name, XATTR_NOFOLLOW)
            }
            try writeQuarantine(quarantine, to: path)
        }
    }

    /// Gives a cloned folder its source's modification time: `clonefile` keeps a file's times
    /// but sets every folder's to now. A folder gone from the source keeps the clone's time.
    private static func copyModificationTime(from source: String, to path: String) throws {
        var original = stat()
        guard lstat(source, &original) == 0, original.st_mode & S_IFMT == S_IFDIR else { return }
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw ExtractorError.io(errno: errno, operation: "open", path: path) }
        defer { close(fd) }
        var cloned = stat()
        guard fstat(fd, &cloned) == 0 else { throw ExtractorError.io(errno: errno, operation: "fstat", path: path) }
        try Writer.setTimes(
            fd, created: timestamp(cloned.st_birthtimespec), modified: timestamp(original.st_mtimespec), path: path)
    }

    private static func timestamp(_ time: timespec) -> Entry.Timestamp {
        Entry.Timestamp(seconds: Int64(time.tv_sec), nanoseconds: UInt32(clamping: time.tv_nsec))
    }

    private static func xattrNames(_ path: String) throws -> [String] {
        let size = listxattr(path, nil, 0, XATTR_NOFOLLOW)
        guard size >= 0 else { throw ExtractorError.io(errno: errno, operation: "listxattr", path: path) }
        guard size > 0 else { return [] }
        var names = [CChar](repeating: 0, count: size)
        let got = listxattr(path, &names, size, XATTR_NOFOLLOW)
        guard got >= 0 else { throw ExtractorError.io(errno: errno, operation: "listxattr", path: path) }
        return names[0..<got].split(separator: 0).map {
            String(decoding: $0.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
    }

    /// Sets the quarantine `value` on one item, or removes quarantine when it is nil. The
    /// item must be owner-writable.
    static func writeQuarantine(_ value: String?, to path: String) throws {
        let result: Int32
        if let value {
            let bytes = Array(value.utf8)
            result = bytes.withUnsafeBytes {
                setxattr(path, Quarantine.attributeName, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW)
            }
        } else {
            result = removexattr(path, Quarantine.attributeName, XATTR_NOFOLLOW)
            if result != 0, errno == ENOATTR { return }
        }
        guard result == 0 else { throw ExtractorError.io(errno: errno, operation: "setxattr", path: path) }
    }
}

/// A tree on disk, listed for a pass over all of it without following symlinks.
struct StagedTree {
    struct Item: Sendable {
        let path: String
        let mode: mode_t
        let flags: UInt32
        let isFolder: Bool
    }

    /// One entry per inode, so two threads never work on the same hard-linked file.
    private(set) var items: [Item] = []
    private(set) var totalBytes: UInt64 = 0

    /// Throws `ReaderError.corrupt` for devices, sockets and FIFOs, and for folders nested
    /// deeper than `StagePlan.maxDepth`.
    init(at root: String, isCancelled: () -> Bool = { false }) throws {
        var linked: Set<UInt64> = []
        try walk(root, depth: 0, linked: &linked, isCancelled: isCancelled)
    }

    private mutating func walk(_ path: String, depth: Int, linked: inout Set<UInt64>, isCancelled: () -> Bool) throws {
        if isCancelled() { throw ExtractorError.cancelled }
        var info = stat()
        guard lstat(path, &info) == 0 else { throw ExtractorError.io(errno: errno, operation: "lstat", path: path) }
        let kind = info.st_mode & S_IFMT
        guard kind == S_IFDIR || kind == S_IFREG || kind == S_IFLNK else {
            throw ReaderError.corrupt("\(path) is a device, socket or FIFO")
        }
        if kind != S_IFDIR, info.st_nlink > 1, !linked.insert(UInt64(info.st_ino)).inserted { return }
        items.append(Item(path: path, mode: info.st_mode & 0o7777, flags: info.st_flags, isFolder: kind == S_IFDIR))
        if kind == S_IFREG { totalBytes += UInt64(info.st_size) }
        guard kind == S_IFDIR else { return }
        guard depth < StagePlan.maxDepth else {
            throw ReaderError.corrupt("folders nested deeper than \(StagePlan.maxDepth) at \(path)")
        }
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: path)
        } catch {
            throw ExtractorError.io(errno: EACCES, operation: "list", path: path)
        }
        for name in names {
            try walk(path + "/" + name, depth: depth + 1, linked: &linked, isCancelled: isCancelled)
        }
    }
}

extension Extractor {
    /// Runs `body` once per item on `defaultWorkerCount` threads at the job's priority, and
    /// returns when all are done. Throws the first error; the other threads then stop.
    static func forEachInParallel<Item: Sendable>(
        _ items: [Item], job: StagingJob = StagingJob(), background: Bool = false,
        isCancelled: @escaping @Sendable () -> Bool = { false },
        _ body: @escaping @Sendable (Item) throws -> Void
    ) throws {
        let run = ParallelRun()
        let group = DispatchGroup()
        for _ in 0..<min(defaultWorkerCount, items.count) {
            group.enter()
            let thread = Thread {
                defer { group.leave() }
                var priority = WorkerPriority(job: job, background: background)
                while run.failure.withLock({ $0 == nil }) {
                    let index = run.next.add(1, ordering: .relaxed).oldValue
                    guard index < items.count else { return }
                    do {
                        priority.update()
                        if job.isPaused { job.waitWhilePaused(isCancelled: isCancelled) }
                        if isCancelled() { throw ExtractorError.cancelled }
                        try body(items[index])
                    } catch {
                        run.failure.withLock { if $0 == nil { $0 = error } }
                    }
                }
            }
            thread.start()
        }
        group.wait()
        if let error = run.failure.withLock({ $0 }) { throw error }
    }
}

/// What the threads of one `forEachInParallel` share.
private final class ParallelRun: Sendable {
    let next = Atomic<Int>(0)
    let failure = Mutex<(any Error)?>(nil)
}
