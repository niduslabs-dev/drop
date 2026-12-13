import Darwin
import Foundation
import ReaderCore
import Synchronization
import zlib

/// Unpacks a zip on several threads with the same result as `ditto -x -k`: files, modes,
/// links, extended attributes and times.
///
/// The whole zip is checked before anything is written. A zip holding a case this can't
/// match throws `Unsupported`, and the caller runs `ditto` instead. Any other error can
/// leave partial output, which the caller removes before running `ditto`.
///
/// It runs in a helper process under the same sandbox as `ditto`; the caller still checks
/// the archive before (`Unzipper.validate`) and the tree after. Every open refuses
/// symlinks on the way and every item is created exclusively.
package enum ParallelUnzip {
    /// Why the zip is left to `ditto`. Nothing has been written.
    package struct Unsupported: Error, CustomStringConvertible {
        package let description: String
    }

    private static let sequester = "__MACOSX"
    private static let doublePrefix = "._"
    private static let appleDoubleMagic: [UInt8] = [0x00, 0x05, 0x16, 0x07, 0x00, 0x02, 0x00, 0x00]
    private static let aclAttribute = Array("com.apple.acl.text".utf8)
    private static let bufferSize = 1 << 20
    private static let workerCount = 6

    private enum Mode {
        static let permissions: UInt16 = 0o777
        static let file: UInt16 = 0o644
        static let folder: UInt16 = 0o755
        static let implicitFolder: mode_t = 0o777
        static let whileWriting: mode_t = 0o700
    }

    /// Info-ZIP's old Unix extra field (access and modification time), the only timestamp
    /// field `ditto` reads.
    private static let unixTimesExtra: UInt16 = 0x5855
    private static let localHeaderSize = 30

    private struct Item: Sendable {
        var path: String
        var entry: ZipEntry
        var local: Local
    }

    /// What an item's local header adds to the table of contents.
    private struct Local: Sendable {
        var accessed: Int
        var modified: Int
    }

    private struct Plan {
        /// Folders with an entry of their own, and parents that only appear in paths.
        var folders: [String: Item?] = [:]
        var files: [Item] = []
        var links: [Item] = []
        var doubles: [Item] = []
        /// Folders whose modification time `ditto` leaves at the time of unpacking.
        var touched: Set<String> = []
    }

    /// Throws `Unsupported` for a zip that is left to `ditto`.
    package static func run(zip: URL, into folder: URL) throws {
        let archive = try ZipArchive(url: zip)
        let plan = try makePlan(archive)
        try write(plan, of: archive, into: folder)
    }

    // MARK: - Before writing

    private static func makePlan(_ archive: ZipArchive) throws -> Plan {
        let file = try ZipFile(url: archive.url)
        var plan = Plan()
        /// Every item that will exist, as a case and normalisation insensitive volume names it.
        var existing: [String: String] = [:]
        var notFolders = Set<String>()
        var doubleTargets = Set<String>()
        /// Folders with an entry that the entries after it are still inside, innermost last.
        var open: [String] = []
        var closed = Set<String>()

        func unsupported(_ reason: String) -> Unsupported { Unsupported(description: reason) }
        func folded(_ path: String) -> String { path.decomposedStringWithCanonicalMapping.lowercased() }
        func parent(of path: String) -> String { (path as NSString).deletingLastPathComponent }
        /// Records `path` and its parents, noting a folder that gets a new item after `ditto`
        /// has set its times.
        func create(_ path: String) throws {
            let up = parent(of: path)
            if !up.isEmpty {
                guard !notFolders.contains(up) else { throw unsupported("an item under a file or link: \(path)") }
                if plan.folders[up] == nil {
                    try create(up)
                    plan.folders[up] = .some(nil)
                }
                if closed.contains(up) { plan.touched.insert(up) }
            }
            existing[folded(path)] = path
        }

        // `ditto` works through the zip front to back.
        for entry in archive.entries.sorted(by: { $0.headerOffset < $1.headerOffset }) {
            var parts = entry.components
            guard !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else {
                throw ReaderError.corrupt("unsafe entry \(entry.path)")
            }
            guard entry.kind != .other else { throw ReaderError.corrupt("unsafe entry \(entry.path)") }
            guard !entry.isEncrypted else { throw unsupported("encrypted") }
            guard !entry.hasForeignMode else { throw unsupported("a mode from another system: \(entry.path)") }
            guard entry.method == ZipArchive.Method.stored || entry.method == ZipArchive.Method.deflated else {
                throw unsupported("compression method \(entry.method)")
            }
            while let last = open.last, !entry.path.hasPrefix(last + "/") {
                closed.insert(open.removeLast())
            }
            let local = try readLocal(entry, in: file)
            let sequestered = parts.first == sequester
            if sequestered {
                parts.removeFirst()
                if entry.kind == .directory { continue }
                guard entry.kind == .file, parts.last?.hasPrefix(doublePrefix) == true else {
                    throw unsupported("something other than metadata in \(sequester)")
                }
            }
            // An AppleDouble file carries the metadata of the item it is named after.
            if entry.kind == .file, let last = parts.last, last.hasPrefix(doublePrefix) {
                let name = String(last.dropFirst(doublePrefix.count))
                guard !name.isEmpty, !name.hasPrefix(doublePrefix) else {
                    throw unsupported("metadata with an unusual name: \(entry.path)")
                }
                let target = (parts.dropLast() + [name]).joined(separator: "/")
                guard doubleTargets.insert(folded(target)).inserted else {
                    throw unsupported("metadata listed twice: \(target)")
                }
                // Outside `__MACOSX`, `ditto` writes it beside its item and removes it again.
                if !sequestered, closed.contains(parent(of: entry.path)) {
                    plan.touched.insert(parent(of: entry.path))
                }
                plan.doubles.append(Item(path: target, entry: entry, local: local))
                continue
            }
            let item = Item(path: entry.path, entry: entry, local: local)
            if entry.kind == .directory {
                guard plan.folders[entry.path] == nil, !notFolders.contains(entry.path) else {
                    throw unsupported("a folder listed twice or after its contents: \(entry.path)")
                }
                try create(entry.path)
                plan.folders[entry.path] = .some(item)
                open.append(entry.path)
                continue
            }
            guard plan.folders[entry.path] == nil, notFolders.insert(entry.path).inserted else {
                throw unsupported("listed twice: \(entry.path)")
            }
            try create(entry.path)
            if entry.kind == .symlink {
                // `ditto` makes links last.
                if !parent(of: entry.path).isEmpty { plan.touched.insert(parent(of: entry.path)) }
                plan.links.append(item)
            } else {
                plan.files.append(item)
            }
        }

        // Metadata for nothing is dropped, as `ditto` drops it.
        var doubles: [Item] = []
        for item in plan.doubles {
            guard let found = existing[folded(item.path)] else { continue }
            guard found.utf8.elementsEqual(item.path.utf8) else {
                throw unsupported("metadata named unlike its item: \(item.path)")
            }
            let bytes: [UInt8]
            do { bytes = try archive.contents(of: item.entry) } catch {
                throw unsupported("unreadable metadata: \(item.path)")
            }
            guard bytes.starts(with: appleDoubleMagic) else { throw unsupported("not AppleDouble: \(item.path)") }
            guard !contains(bytes, aclAttribute) else { throw unsupported("an access control list: \(item.path)") }
            doubles.append(item)
        }
        plan.doubles = doubles
        return plan
    }

    private static func contains(_ bytes: [UInt8], _ part: [UInt8]) -> Bool {
        bytes.withUnsafeBytes { all in
            part.withUnsafeBytes { memmem(all.baseAddress, all.count, $0.baseAddress, $0.count) != nil }
        }
    }

    /// The item's times, from its local header as `ditto` takes them. `ditto` also reads
    /// sizes and flags there, so anything out of step with the table of contents is left
    /// to it.
    private static func readLocal(_ entry: ZipEntry, in file: ZipFile) throws -> Local {
        func unsupported(_ reason: String) -> Unsupported { Unsupported(description: "\(reason): \(entry.path)") }
        let header = ByteReader(try file.read(at: entry.headerOffset, count: localHeaderSize))
        guard try header.le16(6) == entry.flags else { throw unsupported("two sets of flags") }
        let nameLength = Int(try header.le16(26))
        let extraLength = Int(try header.le16(28))
        let extraStart = entry.headerOffset + UInt64(localHeaderSize + nameLength)
        let extra = ByteReader(try file.read(at: extraStart, count: extraLength))

        var compressed = UInt64(try header.le32(18))
        var size = UInt64(try header.le32(22))
        var unixTimes: (Int, Int)?
        var offset = 0
        while offset < extraLength {
            guard offset + 4 <= extraLength else { throw unsupported("a damaged extra field") }
            let id = try extra.le16(offset)
            let length = Int(try extra.le16(offset + 2))
            guard offset + 4 + length <= extraLength else { throw unsupported("a damaged extra field") }
            if id == unixTimesExtra, length >= 8 {
                unixTimes = (Int(try extra.le32(offset + 4)), Int(try extra.le32(offset + 8)))
            }
            if id == ZipArchive.zip64Extra {
                var field = offset + 4
                for isSize in [true, false] where (isSize ? size : compressed) == UInt64(UInt32.max) {
                    guard field + 8 <= offset + 4 + length else { throw unsupported("a short zip64 field") }
                    if isSize { size = try extra.le64(field) } else { compressed = try extra.le64(field) }
                    field += 8
                }
            }
            offset += 4 + length
        }
        if entry.flags & ZipArchive.Flag.dataDescriptor == 0 {
            guard compressed == entry.compressedSize, entry.kind == .directory || size == entry.size else {
                throw unsupported("two sizes")
            }
        } else {
            try checkDescriptor(of: entry, at: extraStart + UInt64(extraLength) + entry.compressedSize, in: file)
        }

        var time = tm()
        let clock = Int32(try header.le16(10))
        let date = Int32(try header.le16(12))
        time.tm_sec = (clock & 31) * 2
        time.tm_min = (clock >> 5) & 63
        time.tm_hour = clock >> 11
        time.tm_mday = date & 31
        time.tm_mon = ((date >> 5) & 15) - 1
        time.tm_year = (date >> 9) + 80
        time.tm_isdst = -1
        let dos = mktime(&time)
        return Local(accessed: unixTimes?.0 ?? dos, modified: unixTimes?.1 ?? dos)
    }

    /// The record after an item's data, with its signature, checksum and sizes (of 4 or 8
    /// bytes).
    private static func checkDescriptor(of entry: ZipEntry, at offset: UInt64, in file: ZipFile) throws {
        let count = offset < file.size ? Int(min(file.size - offset, 24)) : 0
        let record = ByteReader(try file.read(at: offset, count: count))
        func matches() throws -> Bool {
            guard count >= 16, try record.le32(0) == ZipArchive.Signature.dataDescriptor,
                try record.le32(4) == entry.crc
            else { return false }
            if try record.le32(8) == UInt32(truncatingIfNeeded: entry.compressedSize),
                try record.le32(12) == UInt32(truncatingIfNeeded: entry.size)
            {
                return true
            }
            return try count >= 24 && record.le64(8) == entry.compressedSize && record.le64(16) == entry.size
        }
        guard try matches() else { throw Unsupported(description: "a damaged data descriptor: \(entry.path)") }
    }

    // MARK: - Writing

    private static func write(_ plan: Plan, of archive: ZipArchive, into folder: URL) throws {
        let root = Darwin.open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard root >= 0 else { throw failure("open root", folder.path) }
        defer { close(root) }

        // Parents before what they hold.
        let folders = plan.folders.keys.sorted { $0.utf8.count < $1.utf8.count }
        for path in folders {
            let mode = (plan.folders[path] ?? nil) == nil ? Mode.implicitFolder : Mode.whileWriting
            guard path.withCString({ mkdirat(root, $0, mode) }) == 0 else { throw failure("mkdir", path) }
        }
        try parallel(plan.files) { item, buffer in
            try write(item, of: archive, at: root, buffer: buffer)
        }
        let scratch = folder.appending(path: ".apple-double-\(UUID().uuidString)").path
        // Before the links, so none is there to be followed.
        try parallel(plan.doubles) { item, _ in
            let name = "\(scratch)-\(pthread_mach_thread_np(pthread_self()))"
            defer { unlink(name) }
            try apply(item, of: archive, at: root, scratch: name)
        }
        for item in plan.links {
            try link(item, of: archive, at: root)
        }
        // Deepest first, so a folder's times and mode are set after everything inside.
        for path in folders.reversed() {
            guard let item = plan.folders[path] ?? nil else { continue }
            let fd = try openAt(root, path, O_RDONLY | O_DIRECTORY)
            defer { close(fd) }
            guard fchmod(fd, mode_t(permissions(item.entry, or: Mode.folder))) == 0 else {
                throw failure("chmod", path)
            }
            try setTimes(fd, item)
            if plan.touched.contains(path) {
                var now = [timespec(tv_sec: 0, tv_nsec: Int(UTIME_OMIT)), timespec(tv_sec: 0, tv_nsec: Int(UTIME_NOW))]
                guard futimens(fd, &now) == 0 else { throw failure("set time", path) }
            }
        }
    }

    private static func permissions(_ entry: ZipEntry, or fallback: UInt16) -> UInt16 {
        let mode = entry.hasUnixType ? entry.mode & Mode.permissions : 0
        return mode == 0 ? fallback : mode
    }

    private static func write(
        _ item: Item, of archive: ZipArchive, at root: Int32, buffer: UnsafeMutableRawBufferPointer
    ) throws {
        let entry = item.entry
        let flags = O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW_ANY | O_CLOEXEC
        let fd = item.path.withCString { openat(root, $0, flags, mode_t(0o600)) }
        guard fd >= 0 else { throw failure("create", item.path) }
        defer { close(fd) }
        let stream = try ZipStream(archive, entry)
        var left = entry.size
        var crc: uLong = 0
        while left > 0 {
            let count = Int(min(UInt64(buffer.count), left))
            let window = UnsafeMutableRawBufferPointer(rebasing: buffer[0..<count])
            try stream.read(window)
            crc = crc32(crc, window.baseAddress!.assumingMemoryBound(to: UInt8.self), uInt(count))
            var done = 0
            while done < count {
                let n = Darwin.write(fd, window.baseAddress! + done, count - done)
                if n < 0, errno == EINTR { continue }
                guard n > 0 else { throw failure("write", item.path) }
                done += n
            }
            left -= UInt64(count)
        }
        try stream.finish()
        try check(crc, entry)
        guard fchmod(fd, mode_t(permissions(entry, or: Mode.file))) == 0 else { throw failure("chmod", item.path) }
        try setTimes(fd, item)
    }

    private static func link(_ item: Item, of archive: ZipArchive, at root: Int32) throws {
        let target = try archive.contents(of: item.entry, limit: ZipArchive.maxSymlinkTarget)
        try check(crc32(0, target, uInt(target.count)), item.entry)
        let link = item.path as NSString
        let parent = link.deletingLastPathComponent.isEmpty ? "." : link.deletingLastPathComponent
        let parentFD = try openAt(root, parent, O_RDONLY | O_DIRECTORY)
        defer { close(parentFD) }
        let text = String(decoding: target, as: UTF8.self)
        guard text.withCString({ t in link.lastPathComponent.withCString { symlinkat(t, parentFD, $0) } }) == 0 else {
            throw failure("symlink", item.path)
        }
    }

    /// Lets `copyfile` merge an AppleDouble file into its item, on descriptors opened
    /// without following symlinks. A link is left without metadata, as `ditto` leaves it.
    private static func apply(_ item: Item, of archive: ZipArchive, at root: Int32, scratch: String) throws {
        let target = item.path.withCString { openat(root, $0, O_RDONLY | O_NOFOLLOW_ANY | O_CLOEXEC) }
        // Links aren't made yet.
        if target < 0, errno == ENOENT { return }
        guard target >= 0 else { throw failure("open", item.path) }
        defer { close(target) }
        let bytes = try archive.contents(of: item.entry)
        try check(crc32(0, bytes, uInt(bytes.count)), item.entry)
        let source = open(scratch, O_RDWR | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard source >= 0 else { throw failure("scratch", scratch) }
        defer { close(source) }
        guard bytes.withUnsafeBytes({ pwrite(source, $0.baseAddress, $0.count, 0) }) == bytes.count else {
            throw failure("write scratch", scratch)
        }
        var info = stat()
        guard fstat(target, &info) == 0 else { throw failure("stat", item.path) }
        let mode = info.st_mode & 0o777
        if mode & S_IWUSR == 0 { fchmod(target, mode | S_IWUSR) }
        defer { if mode & S_IWUSR == 0 { fchmod(target, mode) } }
        guard fcopyfile(source, target, nil, copyfile_flags_t(COPYFILE_UNPACK | COPYFILE_XATTR)) == 0 else {
            throw failure("unpack metadata", item.path)
        }
        var times = [info.st_atimespec, info.st_mtimespec]
        guard futimens(target, &times) == 0 else { throw failure("set time", item.path) }
    }

    private static func parallel(
        _ items: [Item], _ body: @escaping @Sendable (Item, UnsafeMutableRawBufferPointer) throws -> Void
    ) throws {
        final class Shared: Sendable {
            let next = Atomic<Int>(0)
            let error = Mutex<(any Error)?>(nil)
        }
        let shared = Shared()
        DispatchQueue.concurrentPerform(iterations: workerCount) { _ in
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bufferSize, alignment: 16384)
            defer { buffer.deallocate() }
            while shared.error.withLock({ $0 == nil }) {
                let index = shared.next.add(1, ordering: .relaxed).oldValue
                guard index < items.count else { return }
                do { try body(items[index], buffer) } catch {
                    shared.error.withLock { $0 = error }
                }
            }
        }
        if let error = shared.error.withLock({ $0 }) { throw error }
    }

    private static func check(_ crc: uLong, _ entry: ZipEntry) throws {
        guard UInt32(truncatingIfNeeded: crc) == entry.crc else { throw ReaderError.corrupt("\(entry.path): bad CRC") }
    }

    private static func openAt(_ root: Int32, _ path: String, _ flags: Int32) throws -> Int32 {
        let fd = path.withCString { openat(root, $0, flags | O_NOFOLLOW_ANY | O_CLOEXEC) }
        guard fd >= 0 else { throw failure("open", path) }
        return fd
    }

    private static func setTimes(_ fd: Int32, _ item: Item) throws {
        var times = [
            timespec(tv_sec: item.local.accessed, tv_nsec: 0), timespec(tv_sec: item.local.modified, tv_nsec: 0),
        ]
        guard futimens(fd, &times) == 0 else { throw failure("set time", item.path) }
    }

    private static func failure(_ operation: String, _ path: String) -> any Error {
        ReaderError.io(errno: errno, context: "\(operation) \(path)")
    }
}
