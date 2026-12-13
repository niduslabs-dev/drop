import Foundation
import ReaderCore
import Testing

@testable import Downloads

@Suite struct ZipContentsTests {
    private func contents(_ items: [ZipBuilder.Item]) throws -> ZipContents {
        let scratch = try Scratch("contents")
        defer { scratch.remove() }
        return ZipContents.of(try ZipArchive(url: try zip(items, in: scratch)))
    }

    private let binary = ZipBuilder.Item.file("Linea.app/Contents/MacOS/Linea", "1234")

    @Test func oneAppAtTheTop() throws {
        #expect(try contents([binary, .file("README.txt", "hi")]) == .app(path: "Linea.app", size: 6))
    }

    @Test func oneAppInAWrappingFolderBesideMetadata() throws {
        let found = try contents([
            .folder("Linea-2.4.1"), .file("Linea-2.4.1/Linea.app/Contents/Info.plist"),
            .file("Linea-2.4.1/README.txt"), .folder("__MACOSX"), .file("__MACOSX/Linea-2.4.1/._Linea.app"),
            .file("__MACOSX/Fake.app/x"), .file(".DS_Store"),
        ])
        #expect(found == .app(path: "Linea-2.4.1/Linea.app", size: 5))
    }

    @Test func deeperThanOneFolderShowsNothing() throws {
        #expect(try contents([.file("a/b/Linea.app/Contents/Info.plist")]) == .nothing)
        // Two top-level folders: neither wraps the zip.
        #expect(try contents([.file("a/Linea.app/x"), .file("b/notes.txt")]) == .nothing)
    }

    @Test func documentsAndDiskImagesShowNothing() throws {
        #expect(try contents([.file("src/main.swift"), .file("src/README")]) == .nothing)
        #expect(try contents([.file("Linea.dmg")]) == .nothing)
        #expect(try contents([.file("Fake.app", "a file, not a folder")]) == .nothing)
        #expect(try contents([]) == .nothing)
        #expect(try contents([.file("__MACOSX/Linea.app/x")]) == .nothing)
    }

    @Test func packageOnly() throws {
        #expect(try contents([.file("Tiny.pkg")]) == .packages(paths: ["Tiny.pkg"], size: 1))
        #expect(try contents([.file("W/Tiny.mpkg/Contents/x")]) == .packages(paths: ["W/Tiny.mpkg"], size: 1))
    }

    @Test func cannotInstall() throws {
        #expect(
            try contents([.file("A.app/x"), .file("B.app/x")])
                == .cannotInstall(.multipleApps(names: ["A.app", "B.app"])))
        #expect(try contents([.file("A.app/x"), .file("Tools.pkg")]) == .cannotInstall(.appAndPackage))
        var locked = ZipBuilder.Item.file("A.app/x")
        locked.flags = 1
        #expect(try contents([locked]) == .cannotInstall(.locked))
        var document = ZipBuilder.Item.file("notes.txt")
        document.flags = 1
        #expect(try contents([document]) == .nothing)
    }

    @Test func aZipMadeByPasswordIsLocked() throws {
        let scratch = try Scratch("password")
        defer { scratch.remove() }
        try scratch.file("src/Tiny.app/Contents/Info.plist")
        let url = scratch.root.appending(path: "locked.zip")
        try #require(
            try run("/usr/bin/zip", ["-qry", "-P", "pw", url.path, "Tiny.app"], in: scratch.folder("src")) == 0)
        #expect(ZipContents.of(try ZipArchive(url: url)) == .cannotInstall(.locked))
    }

    @Test func damagedFilesThrow() throws {
        let scratch = try Scratch("damaged")
        defer { scratch.remove() }
        #expect(throws: ReaderError.self) { try ZipArchive(url: try scratch.file("a.zip", "not a zip at all")) }
        let good = try zip([.file("A.app/x", String(repeating: "y", count: 200))], in: scratch)
        let data = try Data(contentsOf: good)
        for length in [data.count - 1, data.count / 2, 3, 0] {
            try data.prefix(length).write(to: good)
            #expect(throws: ReaderError.self) { try ZipArchive(url: good) }
        }
    }

    @Test func readsTheAppBeforeUnpacking() throws {
        let scratch = try Scratch("filesystem")
        defer { scratch.remove() }
        var plist = ZipBuilder.Item.file("W/Tiny.app/Contents/Info.plist", String(repeating: "plist ", count: 500))
        plist.deflate = true
        let url = try zip([plist, .link("W/Tiny.app/Current", "Contents")], in: scratch)
        let fileSystem = try ZipFileSystem(try ZipArchive(url: url), folder: "W")
        let found = try #require(try fileSystem.lookup(["Tiny.app", "Contents", "Info.plist"]))
        #expect(try fileSystem.contents(of: found) == Array(plist.data))
        // Going back and forth in a compressed file.
        var bytes = [UInt8](repeating: 0, count: 6)
        let extent = try #require(try fileSystem.extents(of: found).first)
        for offset in [UInt64(1200), 6, 2400] {
            try bytes.withUnsafeMutableBytes { try fileSystem.readData(of: found, in: extent, at: offset, into: $0) }
            #expect(bytes == Array("plist ".utf8))
        }
        let link = try #require(try fileSystem.lookup(["Tiny.app", "Current"]))
        #expect(try fileSystem.symlinkTarget(of: link) == "Contents")
    }
}
