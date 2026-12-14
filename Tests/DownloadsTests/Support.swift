import Foundation
import ReaderCore
import Testing
import zlib

@testable import Downloads
@testable import Extractor

/// A scratch folder under the system's temporary folder, removed by `remove()`.
struct Scratch {
    let root: URL

    init(_ label: String) throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "drop-downloads-tests/\(label)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func folder(_ path: String) throws -> URL {
        let url = root.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @discardableResult
    func file(_ path: String, _ text: String = "x") throws -> URL {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }

    func remove() { Extractor.removeTree(root.path) }
}

/// Runs a tool and returns its exit status.
@discardableResult
func run(_ tool: String, _ arguments: [String], in folder: URL? = nil) throws -> Int32 {
    let process = Process()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    process.currentDirectoryURL = folder
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
}

let downloadQuarantine = "0081;67000000;Safari;11111111-2222-3333-4444-555555555555"

func setQuarantine(_ url: URL, _ value: String = downloadQuarantine) throws {
    let bytes = Array(value.utf8)
    let result = bytes.withUnsafeBytes {
        setxattr(url.path, Quarantine.attributeName, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW)
    }
    try #require(result == 0)
}

/// Writes a small zip byte by byte, so tests can make what no tool will.
struct ZipBuilder {
    struct Item {
        var name: String
        var data: [UInt8] = []
        var mode: UInt16 = UInt16(S_IFREG) | 0o644
        var flags: UInt16 = 0
        /// The size the zip claims, when it lies.
        var claimedSize: Int?
        /// The name in the local header, when it differs from the table of contents.
        var localName: String?
        var deflate = false
        /// The system the zip says made the item: Unix.
        var host = 3
        /// Written to the file but left out of the table of contents.
        var unlisted = false

        static func file(_ name: String, _ text: String = "x", mode: UInt16 = 0o644) -> Item {
            Item(name: name, data: Array(text.utf8), mode: UInt16(S_IFREG) | mode)
        }
        static func folder(_ name: String) -> Item { Item(name: name + "/", mode: UInt16(S_IFDIR) | 0o755) }
        static func link(_ name: String, _ target: String) -> Item {
            Item(name: name, data: Array(target.utf8), mode: UInt16(S_IFLNK) | 0o755)
        }
    }

    var items: [Item]

    func write(to url: URL) throws {
        var out: [UInt8] = []
        var directory: [UInt8] = []
        var count = 0
        func le16(_ value: Int, _ bytes: inout [UInt8]) {
            bytes += [UInt8(value & 0xFF), UInt8(value >> 8 & 0xFF)]
        }
        func le32(_ value: Int, _ bytes: inout [UInt8]) {
            le16(value & 0xFFFF, &bytes)
            le16(value >> 16 & 0xFFFF, &bytes)
        }
        for item in items {
            let stored = item.deflate ? Self.deflated(item.data) : item.data
            let method = item.deflate ? 8 : 0
            let size = item.claimedSize ?? item.data.count
            let checksum = item.data.withUnsafeBufferPointer { Int(crc32(0, $0.baseAddress, uInt($0.count))) }
            let offset = out.count
            let localName = Array((item.localName ?? item.name).utf8)
            le32(0x0403_4B50, &out)
            for value in [20, Int(item.flags), method, 0, 0] { le16(value, &out) }
            for value in [checksum, stored.count, size] { le32(value, &out) }
            le16(localName.count, &out)
            le16(0, &out)
            out += localName + stored
            if item.unlisted { continue }
            count += 1
            let name = Array(item.name.utf8)
            le32(0x0201_4B50, &directory)
            for value in [item.host << 8 | 20, 20, Int(item.flags), method, 0, 0] { le16(value, &directory) }
            for value in [checksum, stored.count, size] { le32(value, &directory) }
            for value in [name.count, 0, 0, 0, 0] { le16(value, &directory) }
            le32(Int(item.mode) << 16, &directory)
            le32(offset, &directory)
            directory += name
        }
        let start = out.count
        out += directory
        le32(0x0605_4B50, &out)
        for value in [0, 0, count, count] { le16(value, &out) }
        le32(directory.count, &out)
        le32(start, &out)
        le16(0, &out)
        try Data(out).write(to: url)
    }

    static func deflated(_ data: [UInt8]) -> [UInt8] {
        var stream = z_stream()
        deflateInit2_(
            &stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size))
        defer { deflateEnd(&stream) }
        var input = data
        var output = [UInt8](repeating: 0, count: data.count + 1024)
        input.withUnsafeMutableBufferPointer { source in
            output.withUnsafeMutableBufferPointer { target in
                stream.next_in = source.baseAddress
                stream.avail_in = uInt(source.count)
                stream.next_out = target.baseAddress
                stream.avail_out = uInt(target.count)
                _ = deflate(&stream, Z_FINISH)
            }
        }
        return Array(output[0..<Int(stream.total_out)])
    }
}

/// A scratch folder with a zip built from `items`.
func zip(_ items: [ZipBuilder.Item], in scratch: Scratch, name: String = "Test.zip") throws -> URL {
    let url = scratch.root.appending(path: name)
    try ZipBuilder(items: items).write(to: url)
    return url
}

/// A small ad hoc signed app with a versioned framework (symlinks) and a script helper,
/// whose signature lives in extended attributes.
func makeSignedApp(at app: URL) throws {
    let files = FileManager.default
    let contents = app.appending(path: "Contents")
    let framework = contents.appending(path: "Frameworks/Kit.framework")
    let version = framework.appending(path: "Versions/A")
    for folder in [contents.appending(path: "MacOS"), version.appending(path: "Resources")] {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    func plist(_ values: [String: String], to url: URL) throws {
        try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0).write(to: url)
    }
    try plist(
        [
            "CFBundleIdentifier": "test.drop.tiny", "CFBundleName": "Tiny", "CFBundleExecutable": "Tiny",
            "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "1.2",
        ], to: contents.appending(path: "Info.plist"))
    try files.copyItem(at: URL(filePath: "/usr/bin/true"), to: contents.appending(path: "MacOS/Tiny"))
    let helper = contents.appending(path: "MacOS/helper.sh")
    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: helper)
    try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
    try files.copyItem(at: URL(filePath: "/usr/bin/false"), to: version.appending(path: "Kit"))
    try plist(
        ["CFBundleIdentifier": "test.drop.kit", "CFBundleName": "Kit", "CFBundlePackageType": "FMWK"],
        to: version.appending(path: "Resources/Info.plist"))
    try files.createSymbolicLink(
        atPath: framework.appending(path: "Versions/Current").path, withDestinationPath: "A")
    for name in ["Kit", "Resources"] {
        try files.createSymbolicLink(
            atPath: framework.appending(path: name).path, withDestinationPath: "Versions/Current/\(name)")
    }
    for target in [framework, helper, app] {
        try #require(try run("/usr/bin/codesign", ["--force", "--sign", "-", target.path]) == 0)
    }
    try #require(try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]) == 0)
}
