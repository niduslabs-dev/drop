import Downloads
import Extractor
import Foundation
import Synchronization
import Testing

@testable import Installer

/// Zips and Safari's unzipped apps through a whole session, with the synthetic ad hoc app.
@Suite struct DownloadSessionTests {
    private static let synthetic = packageRoot.appending(path: ".build/fixtures/verifier/synthetic")
    private static let quarantine = "0081;67000000;Safari;11111111-2222-3333-4444-555555555555"

    private func app(at url: URL) throws {
        let source = Self.synthetic.appending(path: "AdHoc.app")
        try #require(FileManager.default.fileExists(atPath: source.path), "\(Fixtures.missing) (AdHoc.app)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: url)
    }

    private func setQuarantine(_ url: URL) throws {
        let bytes = Array(Self.quarantine.utf8)
        let result = bytes.withUnsafeBytes {
            setxattr(url.path, Quarantine.attributeName, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW)
        }
        try #require(result == 0)
    }

    private func zip(_ folder: URL, to archive: URL) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--sequesterRsrc", folder.path, archive.path]
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
    }

    /// Runs to the end, pressing Install (Anyway) when asked.
    private func finalState(of session: InstallSession) async -> InstallState {
        await session.start()
        for await state in session.updates {
            switch state {
            case .identified, .warning: Task { await session.install() }
            default: break
            }
            if state.isFinal { return state }
        }
        return await session.state
    }

    private func expectInstalled(_ state: InstallState, in scratch: Scratch) throws {
        guard case .installed(let app) = state else {
            Issue.record("\(state)")
            return
        }
        #expect(scratch.installed() == [app.lastPathComponent])
        let value = try Quarantine.read(at: app)
        #expect(try value == Quarantine.staged(from: Self.quarantine))
    }

    @Test(arguments: ["Tiny.app", "Tiny-1.2/Tiny.app"]) func installsFromAZip(path: String) async throws {
        let scratch = try Scratch("zip")
        defer { scratch.remove() }
        try app(at: scratch.root.appending(path: "src/\(path)"))
        let archive = scratch.root.appending(path: "Tiny.zip")
        try zip(scratch.root.appending(path: "src"), to: archive)
        try setQuarantine(archive)
        let session = InstallSession(download: .zip(archive), options: scratch.options())
        try expectInstalled(await finalState(of: session), in: scratch)
        #expect(FileManager.default.fileExists(atPath: archive.path))
    }

    /// Safari's app is cloned, and written file by file where the volume can't clone.
    @Test(arguments: [false, true], [true, false]) func installsSafarisApp(wrapped: Bool, canClone: Bool) async throws {
        let scratch = try Scratch("safari")
        defer { scratch.remove() }
        let watch = scratch.root.appending(path: "watch")
        let url = watch.appending(path: wrapped ? "Tiny-1.2/Tiny.app" : "Tiny.app")
        try app(at: url)
        try setQuarantine(url)
        let item = wrapped ? watch.appending(path: "Tiny-1.2") : url
        let found = try #require(AppDownload.inspect(item, addedSince: .distantPast))
        var options = scratch.options()
        let cloned = Mutex<[String]>([])
        options.clone = { source, target in
            cloned.withLock { $0.append(source) }
            if canClone { return Extractor.cloneFile(source, target) }
            errno = EXDEV
            return -1
        }
        let session = InstallSession(download: .app(found), options: options)
        try expectInstalled(await finalState(of: session), in: scratch)
        #expect(cloned.withLock { $0 } == [found.app.path])
        // The download stays; what happens to it is the app's Trash setting.
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func zipsDropCannotInstall() async throws {
        let scratch = try Scratch("zip-cannot")
        defer { scratch.remove() }
        func reason(_ files: [String], password: Bool = false) async throws -> InstallState {
            let source = scratch.root.appending(path: UUID().uuidString)
            for file in files {
                let url = source.appending(path: file)
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data("x".utf8).write(to: url)
            }
            let archive = scratch.root.appending(path: UUID().uuidString + ".zip")
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/zip")
            process.arguments = (password ? ["-P", "pw"] : []) + ["-qr", archive.path, "."]
            process.currentDirectoryURL = source
            try process.run()
            process.waitUntilExit()
            return await finalState(of: InstallSession(download: .zip(archive), options: scratch.options()))
        }
        #expect(
            try await reason(["A.app/x", "B.app/x"])
                == .cannotInstall(.multipleApps(names: ["A.app", "B.app"])))
        #expect(try await reason(["A.app/x", "B.pkg"]) == .cannotInstall(.appAndPackage))
        #expect(try await reason(["A.app/x"], password: true) == .cannotInstall(.locked))
        #expect(try await reason(["W/B.pkg"]) == .cannotInstall(.packageOnly(names: ["B.pkg"])))
        #expect(try await reason(["notes.txt"]) == .cannotInstall(.noApp))
        #expect(scratch.installed() == [])
    }

    /// No sandbox, no install: the session ends on the ordinary failure.
    @Test func aZipFailsWithoutTheSandbox() async throws {
        let scratch = try Scratch("zip-closed")
        defer { scratch.remove() }
        try app(at: scratch.root.appending(path: "src/Tiny.app"))
        let archive = scratch.root.appending(path: "Tiny.zip")
        try zip(scratch.root.appending(path: "src"), to: archive)
        var options = scratch.options()
        options.unzipSandbox = "/usr/bin/no-such-sandbox-exec"
        let session = InstallSession(download: .zip(archive), options: options)
        guard case .failed = await finalState(of: session) else {
            Issue.record("\(await session.state)")
            return
        }
        #expect(scratch.installed() == [])
    }

    /// Off, `ditto` alone runs. On, the unpacker goes first; this one fails, so `ditto` follows.
    @Test(arguments: [false, true]) func unzipsWithTheUnpackerOnlyWhenAsked(faster: Bool) async throws {
        let scratch = try Scratch("zip-unpacker")
        defer { scratch.remove() }
        try app(at: scratch.root.appending(path: "src/Tiny.app"))
        let archive = scratch.root.appending(path: "Tiny.zip")
        try zip(scratch.root.appending(path: "src"), to: archive)
        try setQuarantine(archive)
        let tools = scratch.root.appending(path: "tools")
        let sandbox = scratch.root.appending(path: "sandbox")
        // The fifth argument is the tool `sandbox-exec` is asked to run.
        try "#!/bin/sh\necho \"$5\" >>'\(tools.path)'\nexec /usr/bin/sandbox-exec \"$@\"\n"
            .write(to: sandbox, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: sandbox.path)
        var options = scratch.options()
        options.fasterZipInstalls = faster
        options.unpacker = URL(filePath: "/usr/bin/false")
        options.unzipSandbox = sandbox.path
        let session = InstallSession(download: .zip(archive), options: options)
        try expectInstalled(await finalState(of: session), in: scratch)
        let ran = try String(contentsOf: tools, encoding: .utf8).split(separator: "\n").map(String.init)
        #expect(ran == (faster ? ["/usr/bin/false", "/usr/bin/ditto"] : ["/usr/bin/ditto"]))
    }

    @Test func cancellingAZipLeavesNothing() async throws {
        let scratch = try Scratch("zip-cancel")
        defer { scratch.remove() }
        try app(at: scratch.root.appending(path: "src/Tiny.app"))
        let archive = scratch.root.appending(path: "Tiny.zip")
        try zip(scratch.root.appending(path: "src"), to: archive)
        let session = InstallSession(download: .zip(archive), options: scratch.options())
        await session.start()
        await session.cancel()
        #expect(await session.state == .cancelled)
        #expect(scratch.installed() == [])
        if let area = await session.stagingArea {
            #expect(!FileManager.default.fileExists(atPath: area.url.path))
        }
    }
}
