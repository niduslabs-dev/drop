import Foundation
import ReaderCore
import zlib

/// One zip item's bytes, read forwards: stored or deflated.
final class ZipStream {
    private static let chunk = 256 << 10
    /// Raw deflate, with no zlib header.
    private static let windowBits: Int32 = -15

    private let file: ZipFile
    private let entry: ZipEntry
    private let start: UInt64
    private var consumed: UInt64 = 0
    private(set) var position: UInt64 = 0
    private var stream = z_stream()
    private var input = [UInt8]()
    private var inputOffset = 0
    private let inflating: Bool

    init(_ archive: ZipArchive, _ entry: ZipEntry) throws {
        guard !entry.isEncrypted else { throw ReaderError.encrypted }
        file = try ZipFile(url: archive.url)
        self.entry = entry
        start = try archive.dataOffset(of: entry, in: file)
        switch entry.method {
        case ZipArchive.Method.stored:
            guard entry.compressedSize == entry.size else { throw ReaderError.corrupt("\(entry.path) has two sizes") }
            inflating = false
        case ZipArchive.Method.deflated:
            inflating = true
            guard
                inflateInit2_(&stream, Self.windowBits, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK
            else { throw ReaderError.corrupt("zlib") }
        default:
            throw ReaderError.unsupportedCompression(UInt32(entry.method))
        }
    }

    deinit { if inflating { inflateEnd(&stream) } }

    /// Fills `buffer` with the next bytes of the item.
    func read(_ buffer: UnsafeMutableRawBufferPointer) throws {
        guard let base = buffer.baseAddress, buffer.count > 0 else { return }
        let (end, overflow) = position.addingReportingOverflow(UInt64(buffer.count))
        guard !overflow, end <= entry.size else { throw ReaderError.corrupt("read past the end of \(entry.path)") }
        guard inflating else {
            try file.read(into: buffer, at: start + position)
            position = end
            return
        }
        var done = 0
        while done < buffer.count {
            if inputOffset == input.count {
                let count = Int(min(UInt64(Self.chunk), entry.compressedSize - consumed))
                guard count > 0 else { throw ReaderError.corrupt("\(entry.path) ends early") }
                input = try file.read(at: start + consumed, count: count)
                consumed += UInt64(count)
                inputOffset = 0
            }
            let status: Int32 = input.withUnsafeMutableBufferPointer { bytes in
                stream.next_in = bytes.baseAddress! + inputOffset
                stream.avail_in = uInt(bytes.count - inputOffset)
                stream.next_out = base.assumingMemoryBound(to: UInt8.self) + done
                stream.avail_out = uInt(min(buffer.count - done, Int(Int32.max)))
                let before = stream.avail_out
                let status = inflate(&stream, Z_NO_FLUSH)
                inputOffset = bytes.count - Int(stream.avail_in)
                done += Int(before - stream.avail_out)
                return status
            }
            guard status == Z_OK || status == Z_BUF_ERROR || (status == Z_STREAM_END && done == buffer.count) else {
                throw ReaderError.corrupt("\(entry.path) doesn't unpack")
            }
        }
        position = end
    }

    /// Checks that the deflated data ends exactly where the item does, once all is read.
    func finish() throws {
        guard inflating else { return }
        var spare: UInt8 = 0
        var status = Z_OK
        while status != Z_STREAM_END {
            if inputOffset == input.count, consumed < entry.compressedSize {
                let count = Int(min(UInt64(Self.chunk), entry.compressedSize - consumed))
                input = try file.read(at: start + consumed, count: count)
                consumed += UInt64(count)
                inputOffset = 0
            }
            let before = inputOffset
            status = input.withUnsafeMutableBufferPointer { bytes in
                stream.next_in = bytes.baseAddress.map { $0 + inputOffset }
                stream.avail_in = uInt(bytes.count - inputOffset)
                return withUnsafeMutablePointer(to: &spare) { out in
                    stream.next_out = out
                    stream.avail_out = 1
                    let status = inflate(&stream, Z_NO_FLUSH)
                    inputOffset = bytes.count - Int(stream.avail_in)
                    return stream.avail_out == 1 ? status : Z_DATA_ERROR
                }
            }
            guard status == Z_STREAM_END || (status == Z_OK && inputOffset > before) else {
                throw ReaderError.corrupt("\(entry.path) doesn't end where it says")
            }
        }
        guard consumed == entry.compressedSize, inputOffset == input.count else {
            throw ReaderError.corrupt("\(entry.path) has data after its end")
        }
    }

    /// Reads and drops bytes up to `offset`.
    func skip(to offset: UInt64) throws {
        var scratch = [UInt8](repeating: 0, count: Self.chunk)
        while position < offset {
            let count = Int(min(UInt64(scratch.count), offset - position))
            try scratch.withUnsafeMutableBytes { try read(UnsafeMutableRawBufferPointer(rebasing: $0[0..<count])) }
        }
    }
}
