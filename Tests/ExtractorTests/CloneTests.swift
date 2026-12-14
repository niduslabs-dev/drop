import Darwin
import Foundation
import Mounter
import ReaderCore
import Testing

@testable import Extractor

/// Staging an app that is already on disk as a clone, against the copy it replaces.
@Suite struct CloneTests {
    private static let quarantine = "0081;67000000;Safari;11111111-2222-3333-4444-555555555555"
    private static let stagedQuarantine = "0181;67000000;Safari;11111111-2222-3333-4444-555555555555"

    /// An ad hoc signed app with what a clone would carry over and a written copy wouldn't:
    /// its own quarantine, special mode bits, file flags, an ACL, a read-only folder.
    private func makeSource(in folder: URL) throws -> URL {
        let app = folder.appending(path: "Tiny.app")
        let contents = app.appending(path: "Contents")
        let resources = contents.appending(path: "Resources")
        try FileManager.default.createDirectory(
            at: contents.appending(path: "MacOS"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: URL(filePath: "/usr/bin/true"), to: contents.appending(path: "MacOS/Tiny"))
        let plist = ["CFBundleIdentifier": "test.drop.clone", "CFBundleExecutable": "Tiny"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: contents.appending(path: "Info.plist"))
        for name in ["plain", "locked", "readonly", "special"] {
            try Data(name.utf8).write(to: resources.appending(path: name))
        }
        try FileManager.default.createSymbolicLink(
            atPath: resources.appending(path: "link").path, withDestinationPath: "plain")
        #expect(link(resources.appending(path: "plain").path, resources.appending(path: "hard").path) == 0)
        try tool("/usr/bin/codesign", "--force", "--sign", "-", app.path)

        func xattr(_ path: URL, _ name: String, _ value: String) {
            let bytes = Array(value.utf8)
            let result = bytes.withUnsafeBytes {
                setxattr(path.path, name, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW)
            }
            #expect(result == 0, "setxattr \(name) on \(path.lastPathComponent)")
        }
        for item in try StagedTree(at: app.path).items {
            xattr(URL(filePath: item.path), Quarantine.attributeName, "0083;66000000;Chrome;other")
        }
        xattr(resources.appending(path: "plain"), "dev.niduslabs.test", "kept")
        #expect(chmod(resources.appending(path: "special").path, 0o4755) == 0)
        #expect(chmod(resources.path, 0o1755) == 0)
        try tool("/bin/chmod", "+a", "everyone deny delete", resources.appending(path: "plain").path)
        #expect(chmod(resources.appending(path: "readonly").path, 0o444) == 0)
        #expect(chmod(contents.appending(path: "MacOS").path, 0o555) == 0)
        #expect(chflags(resources.appending(path: "locked").path, UInt32(UF_IMMUTABLE | UF_HIDDEN)) == 0)
        return app
    }

    private func tool(_ path: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: path)
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0, "\(path) \(arguments)")
    }

    private func info(_ url: URL) throws -> stat {
        var info = stat()
        try #require(lstat(url.path, &info) == 0, "lstat \(url.path)")
        return info
    }

    private func hasACL(_ url: URL) -> Bool {
        guard let acl = acl_get_link_np(url.path, ACL_TYPE_EXTENDED) else { return false }
        acl_free(UnsafeMutableRawPointer(acl))
        return true
    }

    private func scratch(_ label: String, _ body: (_ root: URL, _ source: URL, _ area: StagingArea) throws -> Void)
        throws
    {
        let root = try scratchFolder(label)
        defer {
            // The source's "deny delete" rule would keep it on disk.
            try? tool("/bin/chmod", "-R", "-N", root.path)
            Extractor.removeTree(root.path)
        }
        let source = try makeSource(in: root.appending(path: "watch"))
        let destination = root.appending(path: "dest")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let area = try Extractor.makeStagingArea(for: destination, root: root.appending(path: "staging"))
        try body(root, source, area)
    }

    @Test func theCloneMatchesAWrittenCopy() throws {
        try scratch("clone") { root, source, area in
            let options = StageOptions(quarantine: Self.quarantine)
            let cloned = try #require(try Extractor.stageByCloning(source, into: area, options: options))
            let other = try Extractor.makeStagingArea(
                for: root.appending(path: "dest"), root: root.appending(path: "staging"))
            // The copy Drop writes when it can't clone, from the same folder.
            let fileSystem = try MountedFileSystem(
                mountPoint: source.deletingLastPathComponent(), volumeName: "watch")
            let entry = try #require(try fileSystem.lookup([source.lastPathComponent]))
            let written = try Extractor.stage(app: entry, from: fileSystem, into: other, options: options)

            let a = try snapshot(cloned.url)
            let b = try snapshot(written.url)
            #expect(a.keys.sorted() == b.keys.sorted())
            for (path, item) in a {
                let expected = try #require(b[path], "\(path)")
                #expect(item.kind == expected.kind, "\(path)")
                #expect(item.mode == expected.mode, "mode of \(path)")
                #expect(item.sha256 == expected.sha256, "\(path)")
                #expect(item.target == expected.target, "\(path)")
                #expect(item.xattrs == expected.xattrs, "xattrs of \(path)")
                #expect(item.mtime.tv_sec == expected.mtime.tv_sec, "mtime of \(path)")
                #expect(item.crtime.tv_sec == expected.crtime.tv_sec, "crtime of \(path)")
            }
            let quarantine = Array(Self.stagedQuarantine.utf8)
            for url in [cloned.url] + a.keys.map({ cloned.url.appending(path: $0.description) }) {
                var value = [UInt8](repeating: 0, count: 256)
                let count = getxattr(url.path, Quarantine.attributeName, &value, value.count, 0, XATTR_NOFOLLOW)
                #expect(Array(value.prefix(max(count, 0))) == quarantine, "quarantine of \(url.path)")
                let flags = try info(url).st_flags
                #expect(flags & UInt32(UF_IMMUTABLE | UF_HIDDEN) == 0, "flags of \(url.path)")
                #expect(!hasACL(url), "ACL on \(url.path)")
            }
            let rootModes = (try info(cloned.url).st_mode, try info(source).st_mode)
            #expect(rootModes.0 & 0o7777 == rootModes.1 & 0o777)
            try tool("/usr/bin/codesign", "--verify", "--deep", "--strict", cloned.url.path)
            discardAndWait(cloned)
            discardAndWait(written)
        }
    }

    @Test func changesToTheSourceDontReachTheClone() throws {
        try scratch("clone-after") { _, source, area in
            let cloned = try #require(try Extractor.stageByCloning(source, into: area))
            let file = "Contents/Resources/plain"
            try Data("swapped".utf8).write(to: source.appending(path: file))
            try Data("new".utf8).write(to: source.appending(path: "Contents/Resources/added"))
            #expect(try Data(contentsOf: cloned.url.appending(path: file)) == Data("plain".utf8))
            #expect(!exists(cloned.url.appending(path: "Contents/Resources/added")))
            try tool("/usr/bin/codesign", "--verify", "--deep", "--strict", cloned.url.path)
            discardAndWait(cloned)
        }
    }

    @Test(arguments: [EXDEV, ENOTSUP]) func saysWhenItCantClone(code: Int32) throws {
        try scratch("clone-cant") { _, source, area in
            let staged = try Extractor.stageByCloning(
                source, into: area, options: StageOptions(), progress: nil,
                clone: { _, _ in
                    errno = code
                    return -1
                })
            #expect(staged == nil)
            // The area is kept, empty, for the copy.
            #expect(try FileManager.default.contentsOfDirectory(atPath: area.url.path) == [])
            discardAndWait(area)
        }
    }

    @Test func refusesWhatAnAppCantHold() throws {
        try scratch("clone-fifo") { _, source, area in
            #expect(mkfifo(source.appending(path: "Contents/pipe").path, 0o644) == 0)
            #expect(throws: (any Error).self) {
                // Either the clone itself is refused, and the copy says why, or the pass is.
                if try Extractor.stageByCloning(source, into: area) == nil {
                    throw ReaderError.corrupt("not cloned")
                }
            }
            discardAndWait(area)
        }
    }

    @Test func cancellingDiscardsTheClone() throws {
        try scratch("clone-cancel") { _, source, area in
            let options = StageOptions(isCancelled: { exists(area.url.appending(path: "Tiny.app")) })
            #expect(throws: ExtractorError.cancelled) {
                try Extractor.stageByCloning(source, into: area, options: options)
            }
            #expect(waitForDiscard(area))
        }
    }

    @Test func quarantinesEveryItemOfABigTree() throws {
        let root = try scratchFolder("quarantine")
        defer { Extractor.removeTree(root.path) }
        for folder in 0..<20 {
            let url = root.appending(path: "tree/\(folder)")
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            for file in 0..<20 { try Data("x".utf8).write(to: url.appending(path: "\(file)")) }
            #expect(link(url.appending(path: "0").path, url.appending(path: "hard").path) == 0)
            #expect(chmod(url.appending(path: "hard").path, 0o444) == 0)
            #expect(chmod(url.path, 0o555) == 0)
        }
        let tree = root.appending(path: "tree")
        try Extractor.setQuarantine(Self.stagedQuarantine, under: tree)
        var seen = 0
        try Extractor.forEachItem(under: tree.path) { path in
            seen += 1
            let value = try Quarantine.read(at: URL(filePath: path))
            #expect(value == Self.stagedQuarantine)
        }
        #expect(seen == 1 + 20 * 22)
        let modes = (try info(tree.appending(path: "3/hard")).st_mode, try info(tree.appending(path: "3")).st_mode)
        #expect(modes.0 & 0o777 == 0o444)
        #expect(modes.1 & 0o777 == 0o555)
        try Extractor.setQuarantine(nil, under: tree)
        try Extractor.forEachItem(under: tree.path) { path in
            let value = try Quarantine.read(at: URL(filePath: path))
            #expect(value == nil)
        }
    }
}
