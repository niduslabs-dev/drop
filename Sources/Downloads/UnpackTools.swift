import Darwin
import Extractor
import Foundation
import Synchronization

/// The unpacks in progress: their tools and staging areas, so that quitting Drop takes them
/// with it. A tool is a process of its own and would otherwise run on to the end.
public final class UnpackTools: Sendable {
    public static let shared = UnpackTools()

    /// How long `stopAll` waits for killed tools to be gone.
    private static let exitWait: DispatchTimeInterval = .seconds(2)
    /// Kills the tool (`$2`) if Drop (`$1`) goes first, by crash or force quit, when
    /// `stopAll` never runs. Ends by itself when the tool does.
    private static let guardScript = """
        while kill -0 "$1" && kill -0 "$2"; do sleep 1; done 2>/dev/null
        kill -0 "$1" 2>/dev/null || kill -9 "$2" 2>/dev/null
        """

    private struct State {
        var stopped = false
        var areas: Set<URL> = []
        var tools: Set<pid_t> = []
    }

    private let state = Mutex(State())
    private let running = DispatchGroup()

    package init() {}

    /// Kills every running tool and removes the areas being unpacked into. No tool starts
    /// afterwards: only for a quit. Returns once the areas are gone.
    public func stopAll() {
        let areas = state.withLock { state in
            state.stopped = true
            for tool in state.tools { kill(tool, SIGKILL) }
            return state.areas
        }
        _ = running.wait(timeout: .now() + Self.exitWait)
        for area in areas {
            Extractor.removeTree(area.path)
            // The unpack's own cleanup may have just renamed it aside.
            let aside = Extractor.discardedPrefix + area.lastPathComponent
            Extractor.removeTree(area.deletingLastPathComponent().appending(path: aside).path)
        }
    }

    var isStopped: Bool { state.withLock { $0.stopped } }

    /// Counts `area` as being unpacked into while `body` runs.
    func unpacking<T>(into area: URL, _ body: () throws -> T) rethrows -> T {
        _ = state.withLock { $0.areas.insert(area) }
        // An area stays listed once stopped, for `stopAll` to remove.
        defer { state.withLock { if !$0.stopped { $0.areas.remove(area) } } }
        return try body()
    }

    /// Starts `process`; `exited` is called when it ends. Throws `cancelled` once stopped.
    func run(_ process: Process, exited: @escaping @Sendable () -> Void) throws {
        let running = running
        process.terminationHandler = { [self] process in
            let tool = process.processIdentifier
            _ = state.withLock { $0.tools.remove(tool) }
            running.leave()
            exited()
        }
        try state.withLock { state in
            guard !state.stopped else { throw ExtractorError.cancelled }
            running.enter()
            do {
                try process.run()
            } catch {
                running.leave()
                throw error
            }
            state.tools.insert(process.processIdentifier)
        }
    }

    /// A process that outlives Drop and kills `tool` if Drop dies first. Nil if it won't
    /// start; the next launch's sweep still clears the area.
    static func guardTool(_ tool: pid_t) -> Process? {
        let guardian = Process()
        guardian.executableURL = URL(filePath: "/bin/sh")
        guardian.arguments = ["-c", guardScript, "sh", String(getpid()), String(tool)]
        guardian.standardInput = FileHandle.nullDevice
        guardian.standardOutput = FileHandle.nullDevice
        guardian.standardError = FileHandle.nullDevice
        return (try? guardian.run()) == nil ? nil : guardian
    }
}
