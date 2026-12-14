import Foundation
import ReaderCore

/// One item of a zip, as its table of contents lists it.
public struct ZipEntry: Sendable, Hashable {
    /// The path inside the zip, without a trailing slash.
    public let path: String
    public let kind: Entry.Kind
    /// POSIX permission bits; 0 when the zip records none.
    public let mode: UInt16
    /// The size the zip says the item unpacks to.
    public let size: UInt64
    public let isEncrypted: Bool
    let crc: UInt32
    /// Whether the recorded mode says what kind of item it is; without that `ditto` ignores it.
    let hasUnixType: Bool
    let compressedSize: UInt64
    let method: UInt16
    let flags: UInt16
    let headerOffset: UInt64

    public var components: [String] { path.split(separator: "/", omittingEmptySubsequences: false).map(String.init) }
}

/// A zip file's table of contents (the central directory, with zip64), read without
/// unpacking anything. Single entries can be read into memory or checked.
///
/// The zip is untrusted: every field is bounds-checked and a damaged one throws
/// `ReaderError.corrupt`.
public struct ZipArchive: Sendable {
    public let url: URL
    public let entries: [ZipEntry]
    let fileSize: UInt64
    let directoryOffset: UInt64

    /// Bounds on what Drop will read from a table of contents.
    static let maxDirectorySize: UInt64 = 128 << 20
    static let maxEntries: UInt64 = 500_000
    static let maxSymlinkTarget: UInt64 = 1024

    enum Signature {
        static let localHeader: UInt32 = 0x0403_4B50
        static let centralHeader: UInt32 = 0x0201_4B50
        static let endOfDirectory: UInt32 = 0x0605_4B50
        static let zip64Locator: UInt32 = 0x0706_4B50
        static let zip64EndOfDirectory: UInt32 = 0x0606_4B50
        static let dataDescriptor: UInt32 = 0x0807_4B50
    }

    private enum Size {
        static let localHeader = 30
        static let centralHeader = 46
        static let endOfDirectory = 22
        static let zip64Locator = 20
        static let zip64EndOfDirectory = 56
        static let maxComment = 0xFFFF
        /// Without and with the signature, with 4 and 8 byte sizes.
        static let dataDescriptors: [UInt64] = [12, 16, 20, 24]
    }

    enum Method {
        static let stored: UInt16 = 0
        static let deflated: UInt16 = 8
    }

    enum Flag {
        static let encrypted: UInt16 = 1 << 0
        static let dataDescriptor: UInt16 = 1 << 3
    }

    private static let saturated32: UInt64 = 0xFFFF_FFFF
    private static let saturated16: UInt64 = 0xFFFF
    static let zip64Extra: UInt16 = 0x0001
    private static let unixHost: UInt16 = 3
    private static let darwinHost: UInt16 = 19
    private static let dosDirectory: UInt32 = 0x10
    private static let pipeMode: UInt16 = 0o600

    public init(url: URL) throws {
        self.url = url
        let file = try ZipFile(url: url)
        fileSize = file.size
        let end = try Self.endOfDirectory(file)
        guard end.size <= Self.maxDirectorySize, end.count <= Self.maxEntries else {
            throw ReaderError.corrupt("table of contents too large")
        }
        let (stop, overflow) = end.offset.addingReportingOverflow(end.size)
        guard !overflow, stop <= file.size else { throw ReaderError.corrupt("table of contents past the end") }
        directoryOffset = end.offset
        let reader = ByteReader(try file.read(at: end.offset, count: Int(end.size)))
        var offset = 0
        var entries: [ZipEntry] = []
        for _ in 0..<end.count {
            guard try reader.le32(offset) == Signature.centralHeader else {
                throw ReaderError.corrupt("bad entry in the table of contents")
            }
            let host = try reader.le16(offset + 4) >> 8
            let flags = try reader.le16(offset + 8)
            let method = try reader.le16(offset + 10)
            let crc = try reader.le32(offset + 16)
            var compressed = UInt64(try reader.le32(offset + 20))
            var size = UInt64(try reader.le32(offset + 24))
            let nameLength = Int(try reader.le16(offset + 28))
            let extraLength = Int(try reader.le16(offset + 30))
            let commentLength = Int(try reader.le16(offset + 32))
            let attributes = try reader.le32(offset + 38)
            var headerOffset = UInt64(try reader.le32(offset + 42))
            var name = try reader.slice(offset + Size.centralHeader, nameLength)

            var extra = offset + Size.centralHeader + nameLength
            let extraEnd = extra + extraLength
            while extra + 4 <= extraEnd {
                let id = try reader.le16(extra)
                let length = Int(try reader.le16(extra + 2))
                if id == Self.zip64Extra {
                    var field = extra + 4
                    func next() throws -> UInt64 {
                        guard field + 8 <= extra + 4 + length else { throw ReaderError.corrupt("short zip64 field") }
                        defer { field += 8 }
                        return try reader.le64(field)
                    }
                    if size == Self.saturated32 { size = try next() }
                    if compressed == Self.saturated32 { compressed = try next() }
                    if headerOffset == Self.saturated32 { headerOffset = try next() }
                }
                extra += 4 + length
            }
            offset = extraEnd + commentLength

            let isFolderName = name.last == UInt8(ascii: "/")
            while name.last == UInt8(ascii: "/") { name.removeLast() }
            guard let path = String(validating: name, as: UTF8.self), !path.isEmpty, !name.contains(0) else {
                throw ReaderError.corrupt("an entry's name can't be read")
            }
            // As `ditto`, a mode that says what the item is counts whatever system wrote it,
            // so a link is never taken for a file.
            let recorded = UInt16(truncatingIfNeeded: attributes >> 16)
            let fromUnix = host == Self.unixHost || host == Self.darwinHost
            let unix = fromUnix || mode_t(recorded) & S_IFMT != 0 ? recorded : 0
            let kind: Entry.Kind
            switch mode_t(unix) & S_IFMT {
            case S_IFLNK: kind = .symlink
            case S_IFDIR: kind = .directory
            case S_IFREG: kind = isFolderName ? .directory : .file
            // Input piped into `zip`; `ditto` writes it as a plain file.
            case S_IFIFO: kind = .file
            case 0: kind = isFolderName || attributes & Self.dosDirectory != 0 ? .directory : .file
            default: kind = .other
            }
            // `ditto` never sets a pipe's mode, so its file stays private.
            let mode = mode_t(unix) & S_IFMT == S_IFIFO ? Self.pipeMode : unix & 0o7777
            entries.append(
                ZipEntry(
                    path: path, kind: kind, mode: mode, size: kind == .directory ? 0 : size,
                    isEncrypted: flags & Flag.encrypted != 0, crc: crc,
                    hasUnixType: mode_t(unix) & S_IFMT != 0,
                    compressedSize: compressed, method: method,
                    flags: flags, headerOffset: headerOffset))
        }
        guard offset == Int(end.size) else { throw ReaderError.corrupt("table of contents has extra bytes") }
        self.entries = entries
    }

    private static func endOfDirectory(_ file: ZipFile) throws -> (offset: UInt64, size: UInt64, count: UInt64) {
        let tail = Int(min(file.size, UInt64(Size.endOfDirectory + Size.maxComment)))
        guard tail >= Size.endOfDirectory else { throw ReaderError.corrupt("not a zip") }
        let base = file.size - UInt64(tail)
        let reader = ByteReader(try file.read(at: base, count: tail))
        var position = tail - Size.endOfDirectory
        while position >= 0 {
            // The record whose comment runs exactly to the end of the file.
            if try reader.le32(position) == Signature.endOfDirectory,
                position + Size.endOfDirectory + Int(try reader.le16(position + 20)) == tail
            {
                break
            }
            position -= 1
        }
        guard position >= 0 else { throw ReaderError.corrupt("not a zip") }
        var count = UInt64(try reader.le16(position + 10))
        var size = UInt64(try reader.le32(position + 12))
        var offset = UInt64(try reader.le32(position + 16))
        let recordOffset = base + UInt64(position)
        var directoryEnd = recordOffset
        // `zip` writes the zip64 record with or without a field that overflowed.
        if recordOffset >= UInt64(Size.zip64Locator) {
            let locator = ByteReader(
                try file.read(at: recordOffset - UInt64(Size.zip64Locator), count: Size.zip64Locator))
            if try locator.le32(0) == Signature.zip64Locator {
                let at = try locator.le64(8)
                let record = ByteReader(try file.read(at: at, count: Size.zip64EndOfDirectory))
                guard try record.le32(0) == Signature.zip64EndOfDirectory else {
                    throw ReaderError.corrupt("bad zip64 record")
                }
                let (fullCount, fullSize, fullOffset) = (try record.le64(32), try record.le64(40), try record.le64(48))
                // A field that fits must say the same, so no tool can read it another way.
                guard count == saturated16 || count == fullCount, size == saturated32 || size == fullSize,
                    offset == saturated32 || offset == fullOffset
                else { throw ReaderError.corrupt("two tables of contents") }
                (count, size, offset) = (fullCount, fullSize, fullOffset)
                directoryEnd = at
            }
        }
        let (stop, overflow) = offset.addingReportingOverflow(size)
        // Nothing may sit between the table of contents and its end record.
        guard !overflow, stop == directoryEnd else { throw ReaderError.corrupt("table of contents out of place") }
        return (offset, size, count)
    }

    // MARK: - Entry data

    /// Where `entry`'s data starts, after checking that its local header names the same item.
    func dataOffset(of entry: ZipEntry, in file: ZipFile) throws -> UInt64 {
        let header = ByteReader(try file.read(at: entry.headerOffset, count: Size.localHeader))
        guard try header.le32(0) == Signature.localHeader else { throw ReaderError.corrupt("bad local header") }
        let nameLength = Int(try header.le16(26))
        let extraLength = Int(try header.le16(28))
        var name = try file.read(at: entry.headerOffset + UInt64(Size.localHeader), count: nameLength)
        while name.last == UInt8(ascii: "/") { name.removeLast() }
        guard name.elementsEqual(entry.path.utf8), try header.le16(8) == entry.method else {
            throw ReaderError.corrupt("\(entry.path) is listed differently inside the zip")
        }
        let start = entry.headerOffset + UInt64(Size.localHeader + nameLength + extraLength)
        let (end, overflow) = start.addingReportingOverflow(entry.compressedSize)
        guard !overflow, end <= directoryOffset else { throw ReaderError.corrupt("\(entry.path) runs past the data") }
        return start
    }

    /// Checks that the items' data fills the file from its start to the table of contents,
    /// each local header matching its listing, so an unpacker reading the file front to
    /// back finds nothing the table of contents doesn't name.
    func checkLayout() throws {
        let file = try ZipFile(url: url)
        var expected: UInt64 = 0
        var previousHasDescriptor = false
        let ordered = entries.sorted { $0.headerOffset < $1.headerOffset }
        func check(next: UInt64) throws {
            guard next >= expected else { throw ReaderError.corrupt("entries overlap") }
            let gap = next - expected
            guard previousHasDescriptor ? Size.dataDescriptors.contains(gap) : gap == 0 else {
                throw ReaderError.corrupt("the zip holds data its table of contents doesn't list")
            }
        }
        for entry in ordered {
            try check(next: entry.headerOffset)
            expected = try dataOffset(of: entry, in: file) + entry.compressedSize
            previousHasDescriptor = entry.flags & Flag.dataDescriptor != 0
        }
        try check(next: directoryOffset)
    }

    /// The whole of one item (a symlink's is its target), refusing more than `limit` bytes.
    public func contents(of entry: ZipEntry, limit: UInt64 = maxInMemoryContents) throws -> [UInt8] {
        guard entry.size <= limit else { throw ReaderError.corrupt("\(entry.path) is too large to read") }
        let stream = try ZipStream(self, entry)
        var out = [UInt8](repeating: 0, count: Int(entry.size))
        try out.withUnsafeMutableBytes { try stream.read($0) }
        return out
    }
}

/// Positioned reads from the zip on disk, never following a final symlink.
final class ZipFile {
    private let fd: Int32
    let size: UInt64

    init(url: URL) throws {
        fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw ReaderError.io(errno: errno, context: "open \(url.path)") }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            close(fd)
            throw ReaderError.corrupt("not a file")
        }
        size = UInt64(info.st_size)
    }

    deinit { close(fd) }

    func read(into buffer: UnsafeMutableRawBufferPointer, at offset: UInt64) throws {
        let (end, overflow) = offset.addingReportingOverflow(UInt64(buffer.count))
        guard !overflow, end <= size, let base = buffer.baseAddress else {
            if buffer.count == 0 { return }
            throw ReaderError.corrupt("read past the end of the zip")
        }
        var done = 0
        while done < buffer.count {
            let count = pread(fd, base + done, buffer.count - done, off_t(offset) + off_t(done))
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { throw ReaderError.io(errno: errno, context: "read zip") }
            done += count
        }
    }

    func read(at offset: UInt64, count: Int) throws -> [UInt8] {
        guard count >= 0, UInt64(count) <= size else { throw ReaderError.corrupt("read past the end of the zip") }
        var bytes = [UInt8](repeating: 0, count: count)
        try bytes.withUnsafeMutableBytes { try read(into: $0, at: offset) }
        return bytes
    }
}
