import Downloads
import Extractor
import Foundation
import Synchronization
import Testing
import Verifier

@testable import Installer

/// `withdraw()`, for a download that goes away: it stops staging, but never an install that
/// is already moving the app into place.
@Suite struct WithdrawTests {
    private static let synthetic = packageRoot.appending(path: ".build/fixtures/verifier/synthetic/AdHoc.app")

    private enum Source: String, CaseIterable { case diskImage, zip, app, folder }

    private func download(_ source: Source, in scratch: Scratch) throws -> Download {
        if source == .diskImage { return .diskImage(try Fixtures.dmg("one-app")) }
        let folder = scratch.root.appending(path: "watch/Tiny-1.2")
        let app = folder.appending(path: "Tiny.app")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try #require(FileManager.default.fileExists(atPath: Self.synthetic.path), "\(Fixtures.missing) (AdHoc.app)")
        try FileManager.default.copyItem(at: Self.synthetic, to: app)
        switch source {
        case .diskImage: fatalError()
        case .app: return .app(AppDownload(item: .app(app)))
        case .folder: return .app(AppDownload(item: .folder(folder, app: app)))
        case .zip:
            let archive = scratch.root.appending(path: "Tiny.zip")
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/ditto")
            process.arguments = ["-c", "-k", folder.path, archive.path]
            try process.run()
            process.waitUntilExit()
            return .zip(archive)
        }
    }

    private func expectWithdrawn(_ session: InstallSession, in scratch: Scratch) async throws {
        #expect(await session.withdraw())
        #expect(await waitFor(session, timeout: .seconds(20)) { $0.isFinal } == .cancelled)
        await session.waitUntilDone()
        let area = try #require(await session.stagingArea)
        let deadline = ContinuousClock.now + .seconds(10)
        while FileManager.default.fileExists(atPath: area.url.path), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!FileManager.default.fileExists(atPath: area.url.path))
        #expect(scratch.installed() == [])
    }

    /// Install already clicked, the app staged and its check still running.
    @Test(arguments: Source.allCases.map(\.rawValue)) func stopsAnInstallThatIsStillStaging(source: String)
        async throws
    {
        let scratch = try Scratch("withdraw-\(source)")
        defer { scratch.remove() }
        var options = scratch.options()
        let checking = Mutex(false)
        options.verify = { url, qos in
            checking.withLock { $0 = true }
            try? await Task.sleep(for: .seconds(60))
            return await Verifier.verdict(app: url, qos: qos)
        }
        let session = InstallSession(
            download: try download(try #require(Source(rawValue: source)), in: scratch), options: options)
        await session.start()
        await waitFor(session) { if case .preparing = $0 { true } else { false } }
        let install = Task { await session.install() }
        while !checking.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(20)) }
        try await expectWithdrawn(session, in: scratch)
        await install.value
    }

    /// The unpacking tool is killed, not waited for.
    @Test func stopsAZipMidUnpack() async throws {
        let scratch = try Scratch("withdraw-unpack")
        defer { scratch.remove() }
        let started = scratch.root.appending(path: "started")
        let tool = scratch.root.appending(path: "slow-sandbox")
        try "#!/bin/sh\ntouch '\(started.path)'\nexec sleep 60\n".write(to: tool, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tool.path)
        var options = scratch.options()
        options.unzipSandbox = tool.path
        let session = InstallSession(download: try download(.zip, in: scratch), options: options)
        await session.start()
        await waitFor(session) { if case .preparing = $0 { true } else { false } }
        let install = Task { await session.install() }
        while !FileManager.default.fileExists(atPath: started.path) { try await Task.sleep(for: .milliseconds(20)) }
        let clock = ContinuousClock()
        let from = clock.now
        try await expectWithdrawn(session, in: scratch)
        #expect(clock.now - from < .seconds(20))
        await install.value
    }

    /// Replacing an installed copy: once the move has begun it runs to its end.
    @Test func leavesAnInstallThatIsSwapping() async throws {
        let scratch = try Scratch("withdraw-swap")
        defer { scratch.remove() }
        let download = try download(.app, in: scratch)
        try FileManager.default.copyItem(at: Self.synthetic, to: scratch.destination.appending(path: "Tiny.app"))
        var options = scratch.options()
        let trash = scratch.trashItem
        let swapping = Mutex(false)
        let release = DispatchSemaphore(value: 0)
        options.trash = { url in
            swapping.withLock { $0 = true }
            release.wait()
            try trash(url)
        }
        let session = InstallSession(download: download, options: options)
        await session.start()
        await waitFor(session) { if case .preparing = $0 { true } else { false } }
        let install = Task {
            await session.install()
            // An update of an unsigned copy asks first.
            if case .warning = await session.state { await session.install() }
        }
        while !swapping.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!(await session.withdraw()))
        release.signal()
        await install.value
        guard case .installed = await session.state else {
            Issue.record("\(await session.state)")
            return
        }
        #expect(scratch.installed() == ["Tiny.app"])
        #expect(!(await session.withdraw()))
    }
}
