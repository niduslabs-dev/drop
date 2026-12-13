import Foundation
import ReaderCore
import Testing

@testable import Downloads
@testable import Extractor

/// `ParallelUnzip` against `ditto -x -k`: the same tree, or the zip left to `ditto`.
@Suite struct ParallelUnzipTests {
    private typealias Item = ZipBuilder.Item

    /// What `ditto` and `ParallelUnzip` must agree on, by path. A time set while unpacking
    /// reads as `now`.
    private func tree(_ root: URL, since start: Int) throws -> [String: String] {
        var out: [String: String] = [:]
        let base = try #require(Unzipper.realPath(root.path))
        try Extractor.forEachItem(under: base) { path in
            guard path != base else { return }
            var info = stat()
            try #require(lstat(path, &info) == 0)
            func when(_ time: timespec) -> String { time.tv_sec >= start ? "now" : "\(time.tv_sec).\(time.tv_nsec)" }
            var line = "mode \(String(info.st_mode, radix: 8)) flags \(info.st_flags)"
            line += " modified \(when(info.st_mtimespec)) born \(when(info.st_birthtimespec))"
            switch info.st_mode & S_IFMT {
            case S_IFLNK: line += " to " + (try FileManager.default.destinationOfSymbolicLink(atPath: path))
            case S_IFREG: line += " data \(try Data(contentsOf: URL(filePath: path)).base64EncodedString())"
            default: break
            }
            line += " xattrs \(attributes(of: path))"
            out[String(path.dropFirst(base.count + 1))] = line
        }
        return out
    }

    private func attributes(of path: String) -> [String] {
        let size = listxattr(path, nil, 0, XATTR_NOFOLLOW)
        guard size > 0 else { return [] }
        var names = [CChar](repeating: 0, count: size)
        let length = listxattr(path, &names, size, XATTR_NOFOLLOW)
        return names[0..<max(length, 0)].split(separator: 0).compactMap { name in
            let name = String(decoding: name.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            guard name != "com.apple.provenance", name != "com.apple.quarantine" else { return nil }
            var value = [UInt8](repeating: 0, count: max(getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW), 0))
            _ = getxattr(path, name, &value, value.count, 0, XATTR_NOFOLLOW)
            return "\(name)=\(Data(value).base64EncodedString())"
        }.sorted()
    }

    private func expectSame(_ zip: URL, _ scratch: Scratch) throws {
        let theirs = try scratch.folder("ditto-\(UUID().uuidString)")
        let ours = try scratch.folder("ours-\(UUID().uuidString)")
        defer {
            Extractor.removeTree(theirs.path)
            Extractor.removeTree(ours.path)
        }
        let start = Int(Date().timeIntervalSince1970) - 1
        try #require(try run("/usr/bin/ditto", ["-x", "-k", zip.path, theirs.path]) == 0)
        try ParallelUnzip.run(zip: zip, into: ours)
        let expected = try tree(theirs, since: start)
        let actual = try tree(ours, since: start)
        #expect(actual.keys.sorted() == expected.keys.sorted())
        for (path, line) in expected {
            #expect(actual[path] == line, "\(path)")
        }
    }

    /// Both of `ditto`'s zip styles, with metadata on files, folders and framework links.
    @Test(arguments: [[String](), ["--sequesterRsrc"]]) func matchesDittoOnASignedApp(style: [String]) throws {
        let scratch = try Scratch("parallel-app")
        defer { scratch.remove() }
        let app = try scratch.folder("src").appending(path: "Tiny.app")
        try makeSignedApp(at: app)
        let resources = try scratch.folder("src/Tiny.app/Contents/Resources")
        let file = resources.appending(path: "café.txt")
        try Data("text".utf8).write(to: file)
        try #require(setxattr(file.path, "com.apple.ResourceFork", "fork", 4, 0, 0) == 0)
        try #require(setxattr(resources.path, "test.drop.folder", "on", 2, 0, 0) == 0)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        let archive = scratch.root.appending(path: "Tiny.zip")
        try #require(try run("/usr/bin/ditto", ["-c", "-k"] + style + ["--keepParent", app.path, archive.path]) == 0)
        try expectSame(archive, scratch)
    }

    /// The orders in which `ditto` sets a folder's times and then adds to the folder.
    private static var folderOrders: [(String, [Item])] {
        let folder = Item.folder("d")
        let other = Item.folder("e")
        let readOnly = Item(name: "d/", mode: UInt16(S_IFDIR) | 0o555)
        return [
            ("left alone", [folder, .file("d/f"), other]),
            ("file added later", [folder, other, .file("d/late")]),
            ("link", [folder, .link("d/s", "f"), .file("d/f")]),
            ("read-only", [readOnly, other, .file("d/f")]),
            ("implicit", [.file("p/q/f")]),
        ]
    }

    @Test(arguments: folderOrders.map(\.0)) func matchesDittoOnFolderTimes(name: String) throws {
        let scratch = try Scratch("parallel-folders")
        defer { scratch.remove() }
        let items = try #require(Self.folderOrders.first { $0.0 == name }).1
        try expectSame(try zip(items, in: scratch), scratch)
    }

    private static var leftToDitto: [(String, [Item])] {
        let folder = Item.folder("d")
        return [
            ("folder after its contents", [.file("d/f"), folder]),
            ("not AppleDouble", [folder, .file("d/x"), .file("d/._x", "text")]),
            ("other files in __MACOSX", [folder, .file("__MACOSX/d/readme")]),
            ("metadata without a name", [folder, .file("d/._")]),
        ]
    }

    @Test(arguments: leftToDitto.map(\.0)) func leavesOddZipsToDittoBeforeWriting(name: String) throws {
        let scratch = try Scratch("parallel-unsupported")
        defer { scratch.remove() }
        let items = try #require(Self.leftToDitto.first { $0.0 == name }).1
        let archive = try zip(items, in: scratch)
        let folder = try scratch.folder("out")
        #expect(throws: ParallelUnzip.Unsupported.self) { try ParallelUnzip.run(zip: archive, into: folder) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    private static var hostile: [(String, [Item])] {
        [
            ("traversal", [.file("../escaped")]),
            ("file through a link", [.link("d", ".."), .file("d/escaped")]),
            ("link through a link", [.link("d", ".."), .link("d/escaped", "x")]),
            ("file under a file", [.file("f"), .file("f/x")]),
            ("listed twice", [.file("f"), .file("f")]),
        ]
    }

    /// The helper's own refusals, behind `Unzipper.validate` and the sandbox.
    @Test(arguments: hostile.map(\.0)) func writesNothingOutside(name: String) throws {
        let scratch = try Scratch("parallel-hostile")
        defer { scratch.remove() }
        let items = try #require(Self.hostile.first { $0.0 == name }).1
        let archive = try zip(items, in: scratch)
        let folder = try scratch.folder("out/in")
        #expect(throws: (any Error).self) { try ParallelUnzip.run(zip: archive, into: folder) }
        #expect(!FileManager.default.fileExists(atPath: scratch.root.appending(path: "out/escaped").path))
    }

    /// Damaged data is an error, so the caller unpacks with `ditto` instead.
    @Test func aWrongSizeIsAnError() throws {
        let scratch = try Scratch("parallel-size")
        defer { scratch.remove() }
        var item = Item.file("f", String(repeating: "a", count: 100))
        item.deflate = true
        item.claimedSize = 50
        let archive = try zip([item], in: scratch)
        let folder = try scratch.folder("out")
        #expect(throws: ReaderError.self) { try ParallelUnzip.run(zip: archive, into: folder) }
    }
}
