import Foundation
import ReaderCore
import Testing

@testable import Downloads
@testable import Extractor

@Suite struct UnzipperTests {
    /// Unpacks into a fresh staging area for `scratch`'s destination.
    private func unpack(
        _ zip: URL, _ scratch: Scratch, quarantine: String? = downloadQuarantine,
        availableSpace: @escaping @Sendable (URL) -> UInt64? = Unzipper.freeSpace,
        isCancelled: @escaping @Sendable () -> Bool = { false }
    ) throws -> (Unzipped, StagingArea) {
        let area = try Extractor.makeStagingArea(for: try scratch.folder("Applications"))
        let options = UnzipOptions(quarantine: quarantine, isCancelled: isCancelled, availableSpace: availableSpace)
        return (try Unzipper.unpack(zip, into: area, options: options), area)
    }

    private func listing(_ url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
    }

    /// The signature (framework symlinks, a script signed in xattrs) still verifies, only
    /// the app is left, and every item carries the quarantine.
    @Test(arguments: [false, true]) func unpacksASignedApp(wrapped: Bool) throws {
        let scratch = try Scratch("signed")
        defer { scratch.remove() }
        let source = try scratch.folder("src")
        let app = source.appending(path: wrapped ? "Tiny-1.2/Tiny.app" : "Tiny.app")
        try makeSignedApp(at: app)
        if wrapped { try scratch.file("src/Tiny-1.2/README.txt") }
        let archive = scratch.root.appending(path: "Tiny.zip")
        // What Finder's Compress makes: xattrs kept apart in __MACOSX.
        let item = wrapped ? "Tiny-1.2" : "Tiny.app"
        try #require(
            try run(
                "/usr/bin/ditto",
                ["-c", "-k", "--sequesterRsrc", "--keepParent", source.appending(path: item).path, archive.path]) == 0)
        #expect(try ZipArchive(url: archive).entries.contains { $0.path.hasPrefix("__MACOSX/") })

        let (result, area) = try unpack(archive, scratch)
        defer { Extractor.removeTree(area.url.path) }
        guard case .app(let staged) = result else {
            Issue.record("expected an app")
            return
        }
        #expect(try listing(area.url) == ["Tiny.app"])
        #expect(try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", staged.url.path]) == 0)
        let link = staged.url.appending(path: "Contents/Frameworks/Kit.framework/Versions/Current")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == "A")
        let expected = try Quarantine.staged(from: downloadQuarantine)
        try Extractor.forEachItem(under: staged.url.path) { path in
            let value = try Quarantine.read(at: URL(filePath: path))
            #expect(value == expected, "\(path)")
        }

        let installed = try Extractor.install(staged, into: try scratch.folder("Applications")) { _ in }
        #expect(try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", installed.path]) == 0)
        #expect(!FileManager.default.fileExists(atPath: area.url.path))
    }

    @Test func packagesComeOutQuarantined() throws {
        let scratch = try Scratch("pkg")
        defer { scratch.remove() }
        let (result, area) = try unpack(try zip([.file("W/Tiny.pkg", "pkg")], in: scratch), scratch)
        defer { Extractor.removeTree(area.url.path) }
        guard case .packages(let urls, _) = result else {
            Issue.record("expected a package")
            return
        }
        #expect(try listing(area.url) == ["Tiny.pkg"])
        let expected = try Quarantine.staged(from: downloadQuarantine)
        #expect(try Quarantine.read(at: urls[0]) == expected)
    }

    @Test func noQuarantineOnTheZipMeansNoneAndSpecialBitsAreDropped() throws {
        let scratch = try Scratch("plain")
        defer { scratch.remove() }
        let archive = try zip([.file("A.app/tool", mode: 0o6755)], in: scratch)
        try setQuarantine(archive)
        let (result, area) = try unpack(archive, scratch, quarantine: nil)
        defer { Extractor.removeTree(area.url.path) }
        guard case .app(let staged) = result else {
            Issue.record("expected an app")
            return
        }
        let tool = staged.url.appending(path: "tool")
        #expect(try Quarantine.read(at: tool) == nil)
        var info = stat()
        #expect(lstat(tool.path, &info) == 0)
        #expect(info.st_mode & 0o7000 == 0)
    }

    private static let app = ZipBuilder.Item.file("A.app/Contents/Info.plist")

    private static var hostile: [(String, [ZipBuilder.Item])] {
        var mismatched = ZipBuilder.Item.file("A.app/safe")
        mismatched.localName = "../out"
        var hidden = ZipBuilder.Item.file("../../escaped")
        hidden.unlisted = true
        return [
            ("traversal", [app, .file("../escaped")]),
            ("traversal inside", [app, .file("A.app/../../escaped")]),
            ("absolute", [app, .file("/tmp/drop-escaped")]),
            ("absolute link", [app, .link("A.app/out", "/tmp")]),
            ("climbing link", [app, .link("A.app/out", "../..")]),
            ("shortcut inside the app", [app, .link("A.app/Applications", "/Applications")]),
            ("shortcut in a folder of the app", [app, .link("A.app/Contents/Applications", "/Applications")]),
            ("link under Applications", [app, .link("Apps", "/Applications/Utilities")]),
            ("link elsewhere beside the app", [app, .link("Downloads", "/Users")]),
            ("file through the shortcut", [app, .link("Apps", "/Applications"), .file("Apps/x")]),
            // Each link stays inside by its text; together they climb out.
            ("chained links", [app, .link("A.app/here", ".."), .link("A.app/up", "here/..")]),
            ("file through a link", [app, .link("A.app/d", "Contents"), .file("A.app/d/x")]),
            ("file under a file", [app, .file("A.app/f"), .file("A.app/f/x")]),
            ("listed twice", [app, .file("A.app/f"), .file("A.app/f")]),
            ("local name differs", [app, mismatched]),
            ("unlisted entry", [app, hidden, .file("A.app/last")]),
        ]
    }

    @Test(arguments: hostile.map(\.0), [false, true]) func refusesHostileZips(name: String, parallel: Bool) throws {
        let scratch = try Scratch("hostile")
        defer { scratch.remove() }
        let items = try #require(Self.hostile.first { $0.0 == name }).1
        let archive = try zip(items, in: scratch)
        let area = try Extractor.makeStagingArea(for: try scratch.folder("Applications"))
        do {
            var options = UnzipOptions(quarantine: nil)
            options.unpacker = parallel ? UnpackerTests.unpacker : nil
            _ = try Unzipper.unpack(archive, into: area, options: options)
            Issue.record("\(name) unpacked")
        } catch let error as UnzipError {
            // Refused by Drop's own checks, not because `ditto` happened to fail.
            #expect(name == "chained links", "\(name): \(error)")
        } catch {
            #expect(error is ReaderError, "\(name): \(error)")
        }
        #expect(!FileManager.default.fileExists(atPath: area.url.path))
        #expect(!FileManager.default.fileExists(atPath: scratch.root.appending(path: "escaped").path))
        #expect(!FileManager.default.fileExists(atPath: "/tmp/drop-escaped"))
    }

    /// The disk-image-style `Applications` shortcut beside the app is deleted, not followed,
    /// whether the zip was written by hand or by `ditto` with its attributes kept apart.
    @Test func theApplicationsShortcutIsDropped() throws {
        let scratch = try Scratch("shortcut")
        defer { scratch.remove() }
        let source = try scratch.folder("src/Tiny")
        try makeSignedApp(at: source.appending(path: "Tiny.app"))
        try FileManager.default.createSymbolicLink(
            atPath: source.appending(path: "Applications").path, withDestinationPath: "/Applications")
        let made = scratch.root.appending(path: "made.zip")
        try #require(try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", source.path, made.path]) == 0)
        let written = try zip([Self.app, .link("Applications", "/Applications")], in: scratch)
        for archive in [made, written] {
            let (result, area) = try unpack(archive, scratch)
            defer { Extractor.removeTree(area.url.path) }
            guard case .app = result else {
                Issue.record("expected an app")
                return
            }
            #expect(try listing(area.url).count == 1)
        }
        #expect(FileManager.default.fileExists(atPath: "/Applications"))
    }

    @Test func namesDifferingOnlyByCaseAreRefused() throws {
        let scratch = try Scratch("case")
        defer { scratch.remove() }
        let archive = try zip([.file("A.app/readme"), .file("A.app/README")], in: scratch)
        #expect(throws: ExtractorError.self) { try unpack(archive, scratch) }
    }

    /// The second line of defence, should a check miss something `ditto` would follow.
    @Test func theSandboxOnlyAllowsWritesInside() throws {
        let scratch = try Scratch("sandbox")
        defer { scratch.remove() }
        let inside = try #require(Unzipper.realPath(try scratch.folder("in").path))
        let outside = try #require(Unzipper.realPath(try scratch.folder("outside").path))
        for (folder, allowed) in [(inside, true), (outside, false)] {
            let process = Unzipper.confined("/usr/bin/touch", [folder + "/file"], to: inside)
            try process.run()
            process.waitUntilExit()
            #expect((process.terminationStatus == 0) == allowed)
            #expect(FileManager.default.fileExists(atPath: folder + "/file") == allowed)
        }
    }

    /// Without a working sandbox nothing is unpacked: a missing `sandbox-exec`, or one that
    /// fails.
    @Test(arguments: ["/usr/bin/no-such-sandbox-exec", "/usr/bin/false"]) func failsClosed(sandbox: String) throws {
        let scratch = try Scratch("closed")
        defer { scratch.remove() }
        let area = try Extractor.makeStagingArea(for: try scratch.folder("Applications"))
        var options = UnzipOptions(quarantine: nil)
        options.sandboxTool = sandbox
        let archive = try zip([Self.app], in: scratch)
        #expect(throws: (any Error).self) { try Unzipper.unpack(archive, into: area, options: options) }
        #expect(!FileManager.default.fileExists(atPath: area.url.path))
        let packages = PackageStaging(root: try scratch.folder("packages"))
        let package = try zip([.file("Tiny.pkg")], in: scratch, name: "pkg.zip")
        #expect(throws: (any Error).self) { try packages.unpack(package, options: options) }
        // Discarded folders are renamed aside and deleted behind.
        #expect(try listing(packages.root).allSatisfy { $0.hasPrefix(Extractor.discardedPrefix) })
    }

    @Test func refusesAZipBiggerThanItSays() throws {
        let scratch = try Scratch("bomb")
        defer { scratch.remove() }
        var item = ZipBuilder.Item.file("A.app/big", String(repeating: "z", count: 100_000))
        item.deflate = true
        item.claimedSize = 10
        #expect(throws: (any Error).self) { try unpack(try zip([item], in: scratch), scratch) }
    }

    @Test func refusesWhenTheDiskIsTooFull() throws {
        let scratch = try Scratch("space")
        defer { scratch.remove() }
        let archive = try zip([.file("A.app/x", "12345")], in: scratch)
        let free = Unzipper.spaceReserve + 4
        #expect(throws: UnzipError.notEnoughSpace(needed: free + 1, available: free)) {
            try unpack(archive, scratch, availableSpace: { _ in free })
        }
    }

    @Test func lockedEmptyAndCancelled() throws {
        let scratch = try Scratch("refusals")
        defer { scratch.remove() }
        var locked = Self.app
        locked.flags = 1
        #expect(throws: UnzipError.locked) { try unpack(try zip([locked], in: scratch), scratch) }
        #expect(throws: UnzipError.nothingToInstall) {
            try unpack(try zip([.file("notes")], in: scratch, name: "n.zip"), scratch)
        }
        #expect(throws: ExtractorError.cancelled) {
            try unpack(try zip([Self.app], in: scratch, name: "c.zip"), scratch, isCancelled: { true })
        }
    }
}

@Suite struct PackageStagingTests {
    @Test func packagesStayWhileInstallerIsOpen() throws {
        let scratch = try Scratch("packages")
        defer { scratch.remove() }
        let staging = PackageStaging(root: try scratch.folder("packages"))
        let options = UnzipOptions(quarantine: downloadQuarantine)
        let (folder, packages) = try staging.unpack(try zip([.file("Tiny.pkg")], in: scratch), options: options)
        #expect(packages.map(\.lastPathComponent) == ["Tiny.pkg"])
        // Outside the staging areas' names, so the launch sweep can't match it.
        _ = Extractor.sweepNow(
            near: staging.root, processName: ProcessInfo.processInfo.processName,
            root: try scratch.folder("Staging"))
        staging.sweep(installerIsRunning: true)
        #expect(FileManager.default.fileExists(atPath: packages[0].path))
        staging.sweep(installerIsRunning: false)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func aZipWithAnAppIsNotAPackageZip() throws {
        let scratch = try Scratch("not-packages")
        defer { scratch.remove() }
        let staging = PackageStaging(root: try scratch.folder("packages"))
        let archive = try zip([.file("A.app/x")], in: scratch)
        #expect(throws: UnzipError.nothingToInstall) {
            try staging.unpack(archive, options: UnzipOptions(quarantine: nil))
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: staging.root.path) == [])
    }
}
