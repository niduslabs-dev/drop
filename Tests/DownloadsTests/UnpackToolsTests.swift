import Darwin
import Extractor
import Foundation
import Testing

@testable import Downloads

/// What a quit does to an unpack in progress.
@Suite struct UnpackToolsTests {
    @Test func stoppingKillsTheToolAndRemovesTheArea() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "drop-unpack-tools-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { Extractor.removeTree(root.path) }
        let area = root.appending(path: "area", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: area, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: root.appending(path: "src/Tiny.app"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: root.appending(path: "src/Tiny.app/file"))
        let archive = root.appending(path: "Tiny.zip")
        let ditto = Process()
        ditto.executableURL = URL(filePath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", root.appending(path: "src").path, archive.path]
        try ditto.run()
        ditto.waitUntilExit()

        // Stands in for the sandboxed tool: notes its PID, then never finishes by itself.
        let started = root.appending(path: "pid")
        let tool = root.appending(path: "slow-sandbox")
        try "#!/bin/sh\necho $$ >'\(started.path)'\nexec sleep 60\n".write(to: tool, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tool.path)
        let tools = UnpackTools()
        var options = UnzipOptions(quarantine: nil)
        options.sandboxTool = tool.path
        options.tools = tools

        let unpack = Task.detached { [options] in
            try Unzipper.unpack(archive, into: StagingArea(url: area), options: options)
        }
        var pid: pid_t?
        while pid == nil {
            try await Task.sleep(for: .milliseconds(20))
            let text = (try? String(contentsOf: started, encoding: .utf8)) ?? ""
            pid = text.hasSuffix("\n") ? pid_t(text.dropLast()) : nil
        }
        tools.stopAll()
        #expect(kill(try #require(pid), 0) != 0)
        #expect(!FileManager.default.fileExists(atPath: area.path))
        await #expect(throws: ExtractorError.cancelled) { try await unpack.value }
        // Nothing starts after a stop.
        #expect(throws: ExtractorError.cancelled) { try tools.run(Process()) {} }
    }
}
