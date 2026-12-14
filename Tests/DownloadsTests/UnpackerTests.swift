import Foundation
import ReaderCore
import Testing

@testable import Downloads
@testable import Extractor

/// `Unzipper` with the parallel unpacker: the same result as with `ditto` alone, which it
/// turns to when the unpacker leaves the zip or fails.
@Suite struct UnpackerTests {
    private final class Marker {}

    /// The `zip-unpack` built beside these tests.
    static let unpacker = Bundle(for: Marker.self).bundleURL.deletingLastPathComponent()
        .appending(path: "zip-unpack")

    private func unpack(_ zip: URL, _ scratch: Scratch, _ configure: (inout UnzipOptions) -> Void) throws -> URL {
        let area = try Extractor.makeStagingArea(for: try scratch.folder("Applications-\(UUID().uuidString)"))
        var options = UnzipOptions(quarantine: downloadQuarantine)
        configure(&options)
        _ = try Unzipper.unpack(zip, into: area, options: options)
        return area.url
    }

    /// Every item under `root`: mode, what it holds, when it was modified (`now` for while
    /// unpacking) and its extended attributes.
    private func tree(_ root: URL, since start: Int) throws -> [String: String] {
        var out: [String: String] = [:]
        let base = try #require(Unzipper.realPath(root.path))
        try Extractor.forEachItem(under: base) { path in
            guard path != base else { return }
            var info = stat()
            try #require(lstat(path, &info) == 0)
            var line = "mode \(String(info.st_mode, radix: 8))"
            line += " modified \(info.st_mtimespec.tv_sec >= start ? "now" : "\(info.st_mtimespec.tv_sec)")"
            switch info.st_mode & S_IFMT {
            case S_IFLNK: line += " to " + (try FileManager.default.destinationOfSymbolicLink(atPath: path))
            case S_IFREG: line += " data \(try Data(contentsOf: URL(filePath: path)).base64EncodedString())"
            default: break
            }
            line += " quarantine \(try Quarantine.read(at: URL(filePath: path)) ?? "none")"
            var value = [UInt8](repeating: 0, count: 64)
            let length = getxattr(path, "com.apple.ResourceFork", &value, value.count, 0, XATTR_NOFOLLOW)
            if length > 0 { line += " fork \(value[0..<length])" }
            out[String(path.dropFirst(base.count + 1))] = line
        }
        return out
    }

    private func signedZip(_ scratch: Scratch) throws -> URL {
        let app = try scratch.folder("src").appending(path: "Tiny.app")
        try makeSignedApp(at: app)
        let archive = scratch.root.appending(path: "Tiny.zip")
        try #require(
            try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", app.path, archive.path]) == 0)
        return archive
    }

    /// A stand-in unpacker: a shell script, run sandboxed like the real one with the zip
    /// and the folder.
    private func script(_ body: String, _ scratch: Scratch) throws -> URL {
        let url = try scratch.file("unpacker-\(UUID().uuidString).sh", "#!/bin/sh\n\(body)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    /// The same tree as `ditto`'s from an unpack with `configure`, and `ditto`'s not run
    /// over anything the unpacker left.
    private func expectAsDitto(
        _ archive: URL, _ scratch: Scratch, _ configure: (inout UnzipOptions) -> Void
    ) throws {
        let start = Int(Date().timeIntervalSince1970) - 1
        let theirs = try unpack(archive, scratch) { $0.unpacker = nil }
        let ours = try unpack(archive, scratch, configure)
        defer {
            Extractor.removeTree(theirs.path)
            Extractor.removeTree(ours.path)
        }
        #expect(try tree(ours, since: start) == tree(theirs, since: start))
    }

    @Test func theUnpackerGivesWhatDittoGives() throws {
        let scratch = try Scratch("unpacker")
        defer { scratch.remove() }
        try #require(FileManager.default.isExecutableFile(atPath: Self.unpacker.path))
        let archive = try signedZip(scratch)
        // Kept apart from `ditto`, so a silent fallback can't pass for it.
        let marker = try script("'\(Self.unpacker.path)' \"$1\" \"$2\" && exit 0\ntouch \"$2/failed\"; exit 0", scratch)
        try expectAsDitto(archive, scratch) { $0.unpacker = marker }
    }

    /// Forced fallbacks: the unpacker fails or dies part-way, can't be run, or leaves the
    /// zip to `ditto`.
    @Test(
        arguments: [
            "mkdir -p \"$2/Tiny.app\"; echo part > \"$2/Tiny.app/part\"; chmod 500 \"$2/Tiny.app\"; exit 1",
            "echo part > \"$2/.apple-double-x\"; kill -KILL $$",
            "exit 65",
            nil,
        ] as [String?]) func fallsBackToDitto(body: String?) throws
    {
        let scratch = try Scratch("fallback")
        defer { scratch.remove() }
        let unpacker = try body.map { try script($0, scratch) } ?? scratch.root.appending(path: "missing")
        try expectAsDitto(try signedZip(scratch), scratch) { $0.unpacker = unpacker }
    }

    /// The real unpacker refusing a zip (a folder listed after what it holds).
    @Test func aZipTheUnpackerRefusesGoesToDitto() throws {
        let scratch = try Scratch("refused")
        defer { scratch.remove() }
        let archive = try zip([.file("A.app/f"), .folder("A.app")], in: scratch)
        let folder = try scratch.folder("direct")
        #expect(throws: ParallelUnzip.Unsupported.self) { try ParallelUnzip.run(zip: archive, into: folder) }
        try expectAsDitto(archive, scratch) { $0.unpacker = Self.unpacker }
    }

    /// A zip neither can unpack fails as it did with `ditto` alone.
    @Test func aZipDittoRefusesStillFails() throws {
        let scratch = try Scratch("damaged")
        defer { scratch.remove() }
        var item = ZipBuilder.Item.file("A.app/f", String(repeating: "a", count: 100))
        item.deflate = true
        item.claimedSize = 50
        let archive = try zip([item], in: scratch)
        for unpacker in [nil, Self.unpacker] {
            #expect(throws: (any Error).self) { try unpack(archive, scratch) { $0.unpacker = unpacker } }
        }
    }

    @Test func cancellingStopsTheUnpackerAndClearsTheArea() throws {
        let scratch = try Scratch("cancel")
        defer { scratch.remove() }
        let started = scratch.root.appending(path: "started").path
        // Writes into the folder, then never finishes.
        let slow = try script("echo part > \"$2/part\"; exec sleep 60", scratch)
        let archive = try zip([.file("A.app/f")], in: scratch)
        let area = try Extractor.makeStagingArea(for: try scratch.folder("Applications"))
        var options = UnzipOptions(quarantine: nil, isCancelled: { FileManager.default.fileExists(atPath: started) })
        options.unpacker = slow
        options.progress = { _ in FileManager.default.createFile(atPath: started, contents: nil) }
        let begun = Date()
        #expect(throws: ExtractorError.cancelled) { try Unzipper.unpack(archive, into: area, options: options) }
        #expect(Date().timeIntervalSince(begun) < 10)
        #expect(!FileManager.default.fileExists(atPath: area.url.path))
    }

    @Test func aFullDiskIsNotRetried() throws {
        let scratch = try Scratch("full")
        defer { scratch.remove() }
        let ran = try script("echo part > \"$2/part\"; exit 1", scratch)
        let archive = try zip([.file("A.app/f")], in: scratch)
        let area = try Extractor.makeStagingArea(for: try scratch.folder("Applications"))
        var options = UnzipOptions(
            quarantine: nil,
            availableSpace: { url in url.lastPathComponent == "unzipped" ? 0 : .max })
        options.unpacker = ran
        #expect(throws: UnzipError.notEnoughSpace(needed: Unzipper.spaceReserve, available: 0)) {
            try Unzipper.unpack(archive, into: area, options: options)
        }
        #expect(!FileManager.default.fileExists(atPath: area.url.path))
    }

    /// The unpacker never runs without the sandbox.
    @Test(arguments: ["/usr/bin/no-such-sandbox-exec", "/usr/bin/false"]) func failsClosed(sandbox: String) throws {
        let scratch = try Scratch("unpacker-closed")
        defer { scratch.remove() }
        let ran = scratch.root.appending(path: "ran")
        let unpacker = try script("touch '\(ran.path)'", scratch)
        let archive = try zip([.file("A.app/f")], in: scratch)
        #expect(throws: (any Error).self) {
            try unpack(archive, scratch) {
                $0.sandboxTool = sandbox
                $0.unpacker = unpacker
            }
        }
        #expect(!FileManager.default.fileExists(atPath: ran.path))
    }

    /// The unpacker can write only inside its folder.
    @Test func theUnpackerIsConfined() throws {
        let scratch = try Scratch("confined")
        defer { scratch.remove() }
        let outside = scratch.root.appending(path: "outside")
        let escaping = try script("echo x > '\(outside.path)'; exit 1", scratch)
        let area = try unpack(try zip([.file("A.app/f")], in: scratch), scratch) { $0.unpacker = escaping }
        Extractor.removeTree(area.path)
        #expect(!FileManager.default.fileExists(atPath: outside.path))
    }
}
