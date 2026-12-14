import Darwin
import Extractor
import Foundation
import ReaderCore
import os

/// Why a zip couldn't be unpacked. Damage and unsafe contents come as `ReaderError.corrupt`,
/// cancellation as `ExtractorError.cancelled`.
public enum UnzipError: Error, Sendable, Equatable {
    case locked
    /// The zip holds no single app and no package (`ZipContents`).
    case nothingToInstall
    case notEnoughSpace(needed: UInt64, available: UInt64)
    /// `ditto` exited with this status.
    case unpackFailed(status: Int32)
    /// Something on disk the table of contents doesn't account for.
    case unexpectedItem(path: String)
}

/// What came out of a zip, inside its staging area. Discard the area when done with it.
public enum Unzipped: Sendable, Equatable {
    case app(StagedApp)
    case packages([URL], area: StagingArea)
}

public struct UnzipOptions: Sendable {
    /// The zip's raw `com.apple.quarantine` value; every unpacked item gets it with the
    /// do-not-translocate flag. Nil leaves them without quarantine.
    public var quarantine: String?
    public var isCancelled: @Sendable () -> Bool
    /// Free bytes on the volume holding a path; nil when unknown.
    public var availableSpace: @Sendable (URL) -> UInt64?
    /// Called with the bytes on disk so far while the zip unpacks.
    public var progress: (@Sendable (_ bytesDone: UInt64) -> Void)?

    /// What confines `ditto` and the unpacker. Without it nothing is unpacked; tests point
    /// it elsewhere.
    package var sandboxTool = Unzipper.sandboxExec
    /// The parallel unpacker tried before `ditto`; nil uses `ditto` alone.
    package var unpacker: URL?
    /// Where running tools are listed for a quit. Tests use their own.
    package var tools = UnpackTools.shared

    public init(
        quarantine: String?, parallel: Bool = false, isCancelled: @escaping @Sendable () -> Bool = { false },
        availableSpace: @escaping @Sendable (URL) -> UInt64? = Unzipper.freeSpace,
        progress: (@Sendable (_ bytesDone: UInt64) -> Void)? = nil
    ) {
        self.progress = progress
        self.quarantine = quarantine
        unpacker = parallel ? Unzipper.bundledUnpacker : nil
        self.isCancelled = isCancelled
        self.availableSpace = availableSpace
    }
}

/// Unpacks a zip into a staging area, treating the zip as untrusted:
///
/// - a private copy is checked and unpacked, so the download can't change in between;
/// - names, symlinks and the file's layout are checked before anything is unpacked;
/// - the one link allowed to point outside is an `Applications` shortcut beside the app,
///   which is deleted once unpacked;
/// - `ditto` unpacks it. When asked (`UnzipOptions`), the bundled `zip-unpack`
///   (`ParallelUnzip`) goes first and `ditto` does where that leaves the zip to it or fails;
/// - both run under a sandbox that only lets them write inside the area. There is no
///   unsandboxed way through: if `sandbox-exec` is missing or fails, the unpack fails;
/// - what landed on disk is compared with the table of contents.
public enum Unzipper {
    /// Free space kept beyond what the zip says it unpacks to.
    public static let spaceReserve: UInt64 = 256 << 20
    static let timeout: TimeInterval = 15 * 60
    private static let pollInterval: DispatchTimeInterval = .milliseconds(100)
    private static let unpackFolder = "unzipped"
    /// The target of the disk-image-style shortcut, the only outside link accepted.
    private static let shortcutTarget = "/Applications"
    private static let progressInterval: TimeInterval = 0.5
    private static let copyName = "download.zip"
    private static let ditto = "/usr/bin/ditto"
    private static let unpackerName = "zip-unpack"
    /// Says which of the two unpacked each zip.
    private static let log = Logger(subsystem: "dev.niduslabs.drop", category: "unzip")
    /// The unpacker in the app's bundle; nil outside one that carries it.
    package static var bundledUnpacker: URL? { Bundle.main.url(forAuxiliaryExecutable: unpackerName) }
    package static let sandboxExec = "/usr/bin/sandbox-exec"
    private static let sandboxProfile = """
        (version 1)
        (allow default)
        (deny network*)
        (deny file-write*)
        (allow file-write* (subpath (param "ROOT")) (literal "/dev/null"))
        """
    private static let specialModeBits = mode_t(S_ISUID | S_ISGID | S_ISVTX)

    public static let freeSpace: @Sendable (URL) -> UInt64? = { url in
        let values = try? URL(filePath: url.path).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        )
        return values?.volumeAvailableCapacityForImportantUsage.map { UInt64(max($0, 0)) }
    }

    /// Unpacks `zip` into `area` and leaves only the app (or the packages) at its top. On
    /// any error the area is discarded.
    public static func unpack(_ zip: URL, into area: StagingArea, options: UnzipOptions) throws -> Unzipped {
        try options.tools.unpacking(into: area.url) { try unpackChecked(zip, into: area, options: options) }
    }

    private static func unpackChecked(_ zip: URL, into area: StagingArea, options: UnzipOptions) throws -> Unzipped {
        do {
            let copy = area.url.appending(path: copyName)
            // A clone where the volume allows it, so it costs no time or space.
            guard copyfile(zip.path, copy.path, nil, copyfile_flags_t(COPYFILE_CLONE | COPYFILE_NOFOLLOW_SRC)) == 0
            else { throw ExtractorError.io(errno: errno, operation: "copyfile", path: zip.path) }
            let archive = try ZipArchive(url: copy)
            let contents = ZipContents.of(archive)
            let paths: [String]
            let size: UInt64
            switch contents {
            case .app(let path, let total): (paths, size) = ([path], total)
            case .packages(let found, let total): (paths, size) = (found, total)
            case .cannotInstall(.locked): throw UnzipError.locked
            case .cannotInstall, .nothing: throw UnzipError.nothingToInstall
            }
            let listing = try validate(archive, rules: NameRules.ofVolume(at: area.url.path))
            try checkSpace(for: size, at: area.url, options: options)

            let folder = area.url.appending(path: unpackFolder, directoryHint: .isDirectory)
            guard mkdir(folder.path, 0o700) == 0 else {
                throw ExtractorError.io(errno: errno, operation: "mkdir", path: folder.path)
            }
            try extract(copy, into: folder, options: options)
            try removeShortcuts(listing.shortcuts, in: folder)
            try verify(folder, against: listing.keys, limit: size)
            unlink(copy.path)

            let items = try paths.map { try move($0, from: folder, to: area.url) }
            Extractor.removeTree(folder.path)
            let quarantine = try options.quarantine.map(Quarantine.staged(from:))
            for item in items { try Extractor.setQuarantine(quarantine, under: item) }
            if options.isCancelled() { throw ExtractorError.cancelled }
            if case .app = contents { return .app(StagedApp(url: items[0], area: area)) }
            return .packages(items, area: area)
        } catch {
            Extractor.discard(area)
            throw error
        }
    }

    // MARK: - Before unpacking

    struct Listing {
        /// Everything the zip may create, by key (as the volume sees names).
        var keys: Set<[UInt8]>
        /// Paths of the `Applications` shortcuts to delete.
        var shortcuts: [String]
    }

    /// Checks every name, symlink and the file's layout.
    static func validate(_ archive: ZipArchive, rules: NameRules) throws -> Listing {
        // Every path and its parents, by key.
        var listed: [[UInt8]: (path: String, kind: Entry.Kind, isEntry: Bool)] = [:]
        for entry in archive.entries {
            guard !entry.isEncrypted else { throw UnzipError.locked }
            let parts = entry.components
            guard !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }), entry.kind != .other else {
                throw ReaderError.corrupt("unsafe entry \(entry.path.debugDescription)")
            }
            for depth in 1...parts.count {
                let path = parts[0..<depth].joined(separator: "/")
                let isEntry = depth == parts.count
                let kind = isEntry ? entry.kind : .directory
                let key = rules.key(path)
                guard let old = listed[key] else {
                    listed[key] = (path, kind, isEntry)
                    continue
                }
                guard old.path.utf8.elementsEqual(path.utf8) else {
                    throw ExtractorError.nameCollision(
                        paths: [old.path, path].sorted(), volumeIsCaseSensitive: rules.caseSensitive)
                }
                // A folder may be listed after what it holds; nothing may be listed twice,
                // and nothing may sit under a file or a symlink.
                guard old.kind == .directory, kind == .directory, !(old.isEntry && isEntry) else {
                    throw ReaderError.corrupt("\(path) is listed twice or through a file or link")
                }
                if isEntry { listed[key] = (path, kind, true) }
            }
        }
        try archive.checkLayout()
        var shortcuts: [String] = []
        for entry in archive.entries where entry.kind == .symlink {
            let bytes = try archive.contents(of: entry, limit: ZipArchive.maxSymlinkTarget)
            let target = String(decoding: bytes, as: UTF8.self)
            if target == shortcutTarget, !isInsideBundle(entry) {
                shortcuts.append(entry.path)
                continue
            }
            guard !bytes.contains(0), stays(target, from: entry.components.dropLast().count) else {
                throw ReaderError.corrupt("\(entry.path) links outside the zip")
            }
        }
        return Listing(keys: Set(listed.keys), shortcuts: shortcuts)
    }

    /// Whether the item is, or sits in, an app or package.
    private static func isInsideBundle(_ entry: ZipEntry) -> Bool {
        entry.components.contains { name in
            let lower = name.lowercased()
            return ([ZipContents.appSuffix] + ZipContents.packageSuffixes).contains { lower.hasSuffix($0) }
        }
    }

    /// Whether a symlink `depth` folders down, pointing at `target`, stays inside the root.
    static func stays(_ target: String, from depth: Int) -> Bool {
        guard !target.isEmpty, !target.hasPrefix("/") else { return false }
        var level = depth
        for part in target.split(separator: "/") {
            if part == ".." { level -= 1 } else if part != "." { level += 1 }
            if level < 0 { return false }
        }
        return true
    }

    private static func checkSpace(for size: UInt64, at url: URL, options: UnzipOptions) throws {
        let (needed, overflow) = size.addingReportingOverflow(spaceReserve)
        guard let available = options.availableSpace(url) else { return }
        guard !overflow, needed <= available else {
            throw UnzipError.notEnoughSpace(needed: overflow ? .max : needed, available: available)
        }
    }

    // MARK: - Unpacking

    /// Fills the empty `folder` from `zip`: with the unpacker if there is one, else with `ditto -x -k`.
    /// Whatever the unpacker leaves behind when it doesn't succeed is removed first.
    static func extract(_ zip: URL, into folder: URL, options: UnzipOptions) throws {
        var run = ToolRun(folder: folder, options: options, deadline: Date(timeIntervalSinceNow: timeout))
        if let unpacker = options.unpacker {
            // The sandbox matches resolved paths, and so does the unpacker's own check.
            let resolved = try resolve(folder)
            let status = try run.status(of: unpacker.path, [zip.path, resolved], in: resolved)
            if status == 0 {
                log.notice("unpacked with zip-unpack")
                return
            }
            log.notice("zip-unpack exited \(status), using ditto")
            // A full disk fails `ditto` too: say what it is.
            if let available = options.availableSpace(folder), available < spaceReserve {
                throw UnzipError.notEnoughSpace(needed: spaceReserve, available: available)
            }
            Extractor.removeTree(folder.path)
            guard mkdir(folder.path, 0o700) == 0 else {
                throw ExtractorError.io(errno: errno, operation: "mkdir", path: folder.path)
            }
        }
        let resolved = try resolve(folder)
        let status = try run.status(of: ditto, ["-x", "-k", zip.path, resolved], in: resolved)
        guard status == 0 else { throw UnzipError.unpackFailed(status: status) }
        log.notice("unpacked with ditto")
    }

    private static func resolve(_ folder: URL) throws -> String {
        guard let resolved = realPath(folder.path) else {
            throw ExtractorError.io(errno: errno, operation: "realpath", path: folder.path)
        }
        return resolved
    }

    /// One unpack's run of its tools: a deadline and a progress count they share.
    private struct ToolRun {
        let folder: URL
        let options: UnzipOptions
        let deadline: Date
        /// The most reported so far, so progress never goes back when `ditto` starts over.
        var reportedBytes: UInt64 = 0

        /// Runs `tool`, confined to `root`, and returns its exit status. Stops it on
        /// cancel, when free space falls under the reserve (the zip's sizes lied), or at
        /// the deadline.
        mutating func status(of tool: String, _ arguments: [String], in root: String) throws -> Int32 {
            if options.isCancelled() { throw ExtractorError.cancelled }
            let process = Unzipper.confined(tool, arguments, to: root, with: options.sandboxTool)
            let exited = DispatchSemaphore(value: 0)
            try options.tools.run(process) { exited.signal() }
            let guardian = UnpackTools.guardTool(process.processIdentifier)
            defer { guardian?.terminate() }

            var reported = Date.distantPast
            var failure: (any Error)?
            while exited.wait(timeout: .now() + pollInterval) == .timedOut {
                if options.isCancelled() {
                    failure = ExtractorError.cancelled
                } else if let available = options.availableSpace(folder), available < spaceReserve {
                    failure = UnzipError.notEnoughSpace(needed: spaceReserve, available: available)
                } else if Date() > deadline {
                    failure = UnzipError.unpackFailed(status: SIGKILL)
                }
                if failure == nil, let progress = options.progress,
                    Date().timeIntervalSince(reported) >= progressInterval
                {
                    reportedBytes = max(reportedBytes, Unzipper.bytes(under: folder))
                    progress(reportedBytes)
                    reported = Date()
                }
                if failure != nil {
                    kill(process.processIdentifier, SIGKILL)
                    exited.wait()
                    break
                }
            }
            if let failure { throw failure }
            // A quit killed the tool: its status means nothing, and nothing else may start.
            if options.isCancelled() || options.tools.isStopped { throw ExtractorError.cancelled }
            return process.terminationStatus
        }
    }

    /// A tool that can write only under `root` (a resolved path) and has no network.
    static func confined(
        _ tool: String, _ arguments: [String], to root: String, with sandbox: String = sandboxExec
    ) -> Process {
        let process = Process()
        process.executableURL = URL(filePath: sandbox)
        process.arguments = ["-D", "ROOT=\(root)", "-p", sandboxProfile, tool] + arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    private static func bytes(under folder: URL) -> UInt64 {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        var total: UInt64 = 0
        while let file = files?.nextObject() as? URL {
            total += UInt64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return total
    }

    // MARK: - After unpacking

    /// Deletes each `Applications` shortcut, never following it.
    private static func removeShortcuts(_ paths: [String], in folder: URL) throws {
        for path in paths {
            let link = folder.appending(path: path, directoryHint: .notDirectory).path
            var info = stat()
            guard lstat(link, &info) == 0, info.st_mode & S_IFMT == S_IFLNK else {
                throw UnzipError.unexpectedItem(path: path)
            }
            guard unlink(link) == 0 else { throw ExtractorError.io(errno: errno, operation: "unlink", path: path) }
        }
    }

    /// Everything under `folder` must be listed, symlinks must resolve inside it and the
    /// files must be no bigger in total than listed. Drops setuid, setgid and sticky bits.
    static func verify(_ folder: URL, against listed: Set<[UInt8]>, limit: UInt64) throws {
        guard let root = realPath(folder.path) else {
            throw ExtractorError.io(errno: errno, operation: "realpath", path: folder.path)
        }
        let rules = NameRules.ofVolume(at: root)
        var total: UInt64 = 0
        try Extractor.forEachItem(under: root) { path in
            guard path != root else { return }
            let relative = String(path.dropFirst(root.count + 1))
            guard listed.contains(rules.key(relative)) else { throw UnzipError.unexpectedItem(path: relative) }
            var info = stat()
            guard lstat(path, &info) == 0 else {
                throw ExtractorError.io(errno: errno, operation: "lstat", path: relative)
            }
            switch info.st_mode & S_IFMT {
            case S_IFDIR, S_IFREG:
                if info.st_mode & specialModeBits != 0 {
                    fchmodat(AT_FDCWD, path, info.st_mode & 0o777, AT_SYMLINK_NOFOLLOW)
                }
                guard info.st_mode & S_IFMT == S_IFREG else { return }
                total += UInt64(info.st_size)
                guard total <= limit else { throw ReaderError.corrupt("the zip unpacks to more than it lists") }
            case S_IFLNK:
                // A dangling link was already checked by its text.
                if let target = realPath(path), target != root, !target.hasPrefix(root + "/") {
                    throw UnzipError.unexpectedItem(path: relative)
                }
            default:
                throw UnzipError.unexpectedItem(path: relative)
            }
        }
    }

    /// Moves `path` (inside `folder`) to the top of `area`.
    private static func move(_ path: String, from folder: URL, to area: URL) throws -> URL {
        let source = folder.appending(path: path).path
        let target = area.appending(path: (path as NSString).lastPathComponent)
        var info = stat()
        guard lstat(source, &info) == 0, info.st_mode & S_IFMT != S_IFLNK else {
            throw UnzipError.unexpectedItem(path: path)
        }
        // A read-only folder can't be moved to another parent.
        let mode = info.st_mode & 0o777
        if mode & S_IWUSR == 0 { chmod(source, mode | S_IWUSR) }
        guard renamex_np(source, target.path, UInt32(RENAME_EXCL)) == 0 else {
            throw ExtractorError.io(errno: errno, operation: "rename", path: path)
        }
        if mode & S_IWUSR == 0 { chmod(target.path, mode) }
        return target
    }

    static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
