import DMGReader
import DiskImage
import Dispatch
import Downloads
import Extractor
import Foundation
import Mounter
import Synchronization
import Verifier

/// How a session stages and installs.
public struct InstallOptions: Sendable {
    /// Where the app goes, usually `/Applications`. Staging happens on its volume, so
    /// installing is a rename.
    public var destination: URL
    /// `.background` while the popup shows ("ready before you click"); `.userInitiated`
    /// when the user already asked to install (a manual open). Low Power Mode and heat are
    /// handled by `conditions`, not here.
    public var stagingPriority: StageOptions.Priority
    /// The image's decode policy while a background session reads and stages (from the
    /// catalog walk on). Install boosts it to `.fast`. `.utility` by default; injectable so
    /// the impact benchmark can compare presets.
    public var backgroundDecodePolicy: DecodePolicy
    /// The "Skip the 'downloaded from the Internet' prompt" setting. When on, a notarized
    /// app that passes the check gets its quarantine written pre-approved.
    public var skipFirstLaunchPrompt: Bool
    /// Moves the replaced copy on an update to the Trash. The app passes
    /// `FileManager.trashItem`; tests pass a folder of their own.
    public var trash: @Sendable (URL) throws -> Void
    /// Told when the session falls back to the hidden mount, with the reader's reason. For
    /// diagnostics only; the session carries on by itself.
    public var mountFallback: (@Sendable (_ dmg: URL, _ reason: ReaderError) -> Void)?
    /// Low Power Mode and thermal pressure: while constrained, a background session waits
    /// in `waitingToPrepare` instead of staging. `.system` in the app; tests inject their own.
    public var conditions: StagingConditions
    /// Background staging's write tuning (`StageOptions.uncachedBackgroundWrites` and
    /// `backgroundWriteRate`). Injectable so the impact benchmark can compare them.
    public var uncachedBackgroundWrites: Bool
    public var backgroundWriteRate: Int?
    /// When Install is clicked while the signature check runs at utility QoS, cancel it
    /// and start again at user-initiated rather than wait for it. A running check's thread
    /// can't be raised from outside, and Code Signing's hashing inherits its QoS.
    public var reissuesVerificationOnBoost: Bool
    /// Stage at full speed (user-initiated QoS, the fast decode policy, no write pacing) while
    /// the panel waits, except in Low Power Mode or at a serious thermal state, which still
    /// wait in `waitingToPrepare` (`conditions`). The app sets it for the popup, so the full
    /// check usually ends before the user reaches Install (decided 2026-11-26). Off by
    /// default, so the impact benchmark and the gentle-staging tests keep the background path.
    public var fullSpeedWhenUnconstrained: Bool
    /// The "Faster zip installs" setting: unzip with the parallel unpacker, with `ditto` behind
    /// it. Off unzips with `ditto` alone.
    public var fasterZipInstalls: Bool
    /// Whether the Mac has a network path, before asking Apple's ticket service.
    public var network: NetworkPath
    /// How long a notarization lookup may take before it counts as no answer. The panel
    /// shows "Couldn't reach Apple" sooner (its own give-up); a later answer still counts
    /// until this. No default: the app passes `Theme.Timing.notarizationLateAnswer`, the
    /// one copy of the value.
    public var notarizationLookupTimeout: Duration
    /// Asks Apple's ticket service by cdhash. Tests replace it with a scripted answer.
    var lookUpTicket: @Sendable (_ cdhashes: [CDHash], _ timeout: Duration) async -> TicketAnswer = {
        await Verifier.lookUpTicket(for: $0, timeout: $1)
    }
    /// Where the fast signer read writes its skeleton bundles (`SignerPeek`).
    var peekRoot: URL = SignerPeek.defaultRoot
    /// The fast signer read. Tests replace it to play a Developer ID signer, which no
    /// fixture can carry (fixtures are never signed with a real identity).
    var peek:
        @Sendable (_ app: Entry, _ fileSystem: any FileSystem, _ dmgTicket: NotarizationTicket?, _ root: URL)
            -> SignerPeek.Result? = { SignerPeek.read(app: $0, in: $1, dmgTicket: $2, root: $3) }
    /// Where hidden mounts go: `HiddenMount.defaultRoot` in the app; tests use their own,
    /// so a test sweep never touches the app's mounts.
    public var mountRoot: URL = HiddenMount.defaultRoot
    /// For timing tests: take the hidden mount even for an image the reader handles.
    var forceMountFallback = false
    /// What confines unzipping (`UnzipOptions.sandboxTool`). Tests replace it.
    var unzipSandbox = Unzipper.sandboxExec
    /// The parallel unpacker `fasterZipInstalls` uses. Tests replace it.
    var unpacker = Unzipper.bundledUnpacker
    /// How Safari's app is cloned. Tests replace it.
    var clone = Extractor.cloneFile
    /// The signature check. Tests replace it to hold a check open; the app never does.
    var verify: @Sendable (_ app: URL, _ qos: DispatchQoS.QoSClass) async -> Verdict = {
        await Verifier.verdict(app: $0, qos: $1)
    }
    /// Which volume a folder is on, for `changeDestination`: two folders with the same value
    /// can share a staged copy. `URLResourceKey.volumeIdentifierKey` in the app; tests
    /// replace it to pretend a scratch folder is another volume (tests never mount one).
    var volumeIdentity: @Sendable (URL) -> String? = { url in
        // A fresh URL, so no cached resource value from an earlier lookup is reused.
        let fresh = URL(filePath: url.path, directoryHint: .isDirectory)
        return (try? fresh.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier.map {
            String(describing: $0)
        }
    }

    public init(
        destination: URL, stagingPriority: StageOptions.Priority = .background,
        backgroundDecodePolicy: DecodePolicy = .utility, skipFirstLaunchPrompt: Bool = false,
        trash: @escaping @Sendable (URL) throws -> Void,
        mountFallback: (@Sendable (_ dmg: URL, _ reason: ReaderError) -> Void)? = nil,
        conditions: StagingConditions = .system, uncachedBackgroundWrites: Bool = false,
        backgroundWriteRate: Int? = Extractor.defaultBackgroundWriteRate, reissuesVerificationOnBoost: Bool = true,
        fullSpeedWhenUnconstrained: Bool = false, network: NetworkPath = .system,
        notarizationLookupTimeout: Duration, fasterZipInstalls: Bool = false
    ) {
        self.fasterZipInstalls = fasterZipInstalls
        self.fullSpeedWhenUnconstrained = fullSpeedWhenUnconstrained
        self.network = network
        self.notarizationLookupTimeout = notarizationLookupTimeout
        self.destination = destination
        self.stagingPriority = stagingPriority
        self.backgroundDecodePolicy = backgroundDecodePolicy
        self.skipFirstLaunchPrompt = skipFirstLaunchPrompt
        self.trash = trash
        self.mountFallback = mountFallback
        self.conditions = conditions
        self.uncachedBackgroundWrites = uncachedBackgroundWrites
        self.backgroundWriteRate = backgroundWriteRate
        self.reissuesVerificationOnBoost = reissuesVerificationOnBoost
    }
}

/// One download on its way into the destination (a disk image, a zip or Safari's unzipped
/// app; what follows is the disk image's path, the others share it from identification on): reads it, asks for the licence when there is
/// one, stages and checks the app in the background, then installs it on `install()`.
///
/// **Threading.** An actor: every state change and command is serialised on it, and any
/// thread may call it. Nothing blocking runs on the actor or the cooperative pool: opening
/// the image, staging and the rename run on threads of their own (`Extractor.stage` and
/// the reader block), and the signature check uses the Verifier's `async` overloads.
/// The panel reads `state` or iterates `updates` (one consumer; every state, in order,
/// with progress coalesced to `progressSteps` updates per stage) and hops to the main
/// actor itself.
///
/// **Lifetime.** `start()` once. A `ready` or `warning` session keeps its staged copy
/// until `install()` or `cancel()`; call `cancel()` (or `notNow()`) whenever the panel
/// closes without installing, or the staged copy stays until the next launch's sweep.
public actor InstallSession {
    public nonisolated let download: Download
    public nonisolated let options: InstallOptions
    /// Every state the session enters, in order. Finishes after the final state.
    public nonisolated let updates: AsyncStream<InstallState>

    /// Progress updates per stage at most: one per percent.
    public static let progressSteps = 100

    /// Every state is published with the installed copy as it is at the current
    /// destination, once `changeDestination` has looked there (`installedCopy`).
    public private(set) var state: InstallState {
        get { published }
        set {
            var value = installedCopy.map { newValue.replacingUpdate($0) } ?? newValue
            if let earlyTrust { value = value.replacingSummary { earlyTrust.overlay(on: &$0) } }
            published = value
            continuation.yield(published)
            if published.isFinal {
                continuation.finish()
                lookupTask?.cancel()
                networkTask?.cancel()
            }
        }
    }
    private var published: InstallState = .reading
    /// Where the app goes: `options.destination` until `changeDestination(_:)`.
    public private(set) var destination: URL
    /// The installed copy at `destination`, read again after each destination change (and
    /// once the verdict is known); nil until the first change, when the pipeline's own read
    /// stands. `.some(nil)` means no copy there.
    private var installedCopy: AppSummary.Update??
    /// The staged copy's verdict, kept so a destination change never checks again.
    private var verdict: Verdict?
    /// True once the pipeline has published `ready` or `warning`: from then on a destination
    /// change moves the staged copy itself, instead of leaving it to the pipeline's end.
    private var settled = false
    /// The rename into place has begun; the destination is fixed from here.
    private var moving = false
    /// Destination changes run one after another; `install()` and `cancel()` wait for them.
    private var switchTask: Task<Void, Never>?
    /// For tests and the app's log: how long the last `changeDestination` took, and how many
    /// times the staged copy was copied to another volume.
    public private(set) var lastDestinationChange: Duration?
    private(set) var relocations = 0
    public private(set) var timings = InstallTimings()

    private let continuation: AsyncStream<InstallState>.Continuation
    private let job = StagingJob()
    private let stopFlag = Flag()
    private let clock = ContinuousClock()
    private var startedAt: ContinuousClock.Instant?
    private var runTask: Task<Void, Never>?
    private var installTask: Task<Void, Never>?
    private var licenceAnswer: CheckedContinuation<Bool, Never>?
    /// The user agreed to the licence Drop showed; the hidden mount may then answer the
    /// attach tool's licence prompt.
    private var licenceAccepted = false
    private var passwordAnswer: CheckedContinuation<MountPassword?, Never>?
    /// The hidden mount while the image is attached.
    private(set) var mount: HiddenMount?
    /// Set once the user clicked Install; `run` installs as soon as the verdict allows.
    private var installRequested = false
    private var summary: AppSummary?
    /// The licence screen's early read, reused once the licence is accepted.
    private var early: EarlyRead?
    private var staged: StagedApp?
    /// For tests: the area being written.
    private(set) var stagingArea: StagingArea?
    /// The image's device, for a boost and for tests. Weak: nothing reads the image once the
    /// app is staged, so the session must not keep its decoded-chunk cache (up to the decode
    /// policy's budget, ~30 MiB) and file descriptor alive while the panel waits on `ready`.
    /// The pipeline's own frames hold it until the verdict is in.
    private weak var device: UDIFDevice?
    /// The latest progress, kept while `waitingToPrepare` hides it.
    private var lastProgress = InstallProgress(bytesDone: 0, bytesTotal: 0)
    /// Watches `options.conditions` while staging and the check run.
    private var conditionsTask: Task<Void, Never>?
    /// `run` waiting for the constraint to lift (or Install) before the signature check.
    private var unconstrainedWaiters: [CheckedContinuation<Void, Never>] = []
    /// The signature check in flight and its QoS, so a boost can reissue it.
    private var verification: (task: Task<Verdict, Never>, qos: DispatchQoS.QoSClass)?
    private var reissueVerification = false
    /// For tests: the QoS of every signature check started, in order.
    private(set) var verificationQoS: [DispatchQoS.QoSClass] = []
    /// What the fast signer read found, laid over every published summary until the full
    /// check has run (`EarlyTrust.overlay`).
    private(set) var earlyTrust: EarlyTrust?
    private var peekTask: Task<Void, Never>?
    /// The notarization lookup in flight, and how many have started (`Notarization.asking`).
    private var lookupTask: Task<Void, Never>?
    private var lookupAttempt = 0
    /// For tests: how many lookups reached `options.lookUpTicket`.
    private(set) var lookupsStarted = 0
    /// Waits for a network path to come back after "Couldn't reach Apple".
    private var networkTask: Task<Void, Never>?

    public init(download: Download, options: InstallOptions) {
        self.download = download
        self.options = options
        destination = options.destination
        (updates, continuation) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
    }

    public init(dmg: URL, options: InstallOptions) {
        self.init(download: .diskImage(dmg), options: options)
    }

    /// The disk image, when that is what's being installed.
    private nonisolated var diskImage: URL? {
        if case .diskImage(let url) = download { url } else { nil }
    }

    /// The disk image. Only the disk image path reads it.
    private nonisolated var dmg: URL { download.url }

    /// Starts reading the image. Later calls do nothing.
    public func start() {
        guard runTask == nil else { return }
        startedAt = clock.now
        continuation.yield(state)
        runTask = Task { await self.run() }
    }

    /// Accepts the licence shown in `needsLicence`; staging starts.
    public func acceptLicence() { answerLicence(true) }

    /// Declines the licence: the session ends `cancelled` with nothing written.
    public func decline() { answerLicence(false) }

    /// Answers `needsPassword`: attaches the encrypted image with it. A wrong one comes back
    /// as `needsPassword` with the next attempt number. The password is zeroed once the
    /// attach tool has read it. Does nothing in any other state.
    public func providePassword(_ password: MountPassword) {
        guard case .needsPassword = state, let answer = passwordAnswer else { return }
        passwordAnswer = nil
        answer.resume(returning: password)
    }

    /// `providePassword(_:)` from a string, for a text field's value.
    public func providePassword(_ password: String) { providePassword(MountPassword(password)) }

    /// Installs. While identified or preparing, this boosts staging to full speed and installs once the
    /// app is staged and checked (unless the check ends in a warning or refusal: see
    /// `InstallState`). In `warning` it is Install Anyway. Elsewhere it does nothing.
    /// Returns once the session settles: installed, failed, or waiting in `warning`.
    public func install() async {
        // A destination change in flight finishes first: the staged copy may be on its way
        // to the new volume.
        await switchTask?.value
        switch state {
        case .identified(let summary), .preparing(let summary, _), .waitingToPrepare(let summary):
            installRequested = true
            timings.boosted = elapsed()
            job.boost()
            state = .installing(summary, lastProgress)
            wakeUnconstrainedWaiters()
            if let verification, verification.qos != .userInitiated, options.reissuesVerificationOnBoost {
                reissueVerification = true
                verification.task.cancel()
            }
            await runTask?.value
        case .ready, .warning:
            guard installTask == nil else { break }
            let task = Task { await self.moveIntoPlace() }
            installTask = task
            await task.value
        default:
            break
        }
        await installTask?.value
    }

    /// Stops whatever is running and deletes the staged copy, then ends `cancelled`.
    /// Returns once the staged copy is gone from disk. Does nothing once installed.
    public func cancel() async {
        guard !state.isFinal else { return }
        stopFlag.set()
        job.resume()
        wakeUnconstrainedWaiters()
        answerLicence(false)
        answerPassword(nil)
        runTask?.cancel()
        lookupTask?.cancel()
        networkTask?.cancel()
        await switchTask?.value
        await runTask?.value
        await installTask?.value
        if let staged {
            self.staged = nil
            await Self.discard(staged.area)
        }
        if !state.isFinal { state = .cancelled }
    }

    /// Returns once the pipeline has stopped, including the hidden mount's detach, which
    /// runs just after the final state is published.
    public func waitUntilDone() async {
        await runTask?.value
        await installTask?.value
    }

    /// The popup's Not now: the same as `cancel()`.
    public func notNow() async { await cancel() }

    /// The download went away: stops as `cancel()` does, without waiting for the cleanup.
    /// False, changing nothing, once the app is being moved into place.
    public func withdraw() -> Bool {
        guard !moving else { return false }
        // Set before returning, so an install already asked for can't reach the move.
        stopFlag.set()
        Task { await cancel() }
        return true
    }

    /// Installs into `url` instead, without starting over: the licence is never asked again
    /// and the image isn't read again.
    ///
    /// - Always looks at the installed copy in `url` (its version, and once the verdict is
    ///   known its developer against the staged app's) and publishes the current state with
    ///   it, so the panel switches between a new install and an update.
    /// - Staged copy on the same volume as `url`: kept as it is, with its ticket, quarantine
    ///   and verdict. Nothing else runs; the rename at install works from any folder there.
    /// - Another volume: copied into a new staging area there (`Extractor.copy`), its
    ///   cdhashes checked against the verdict's, then the old area is deleted. No new
    ///   signature check.
    /// - Still staging or checking: the pipeline carries on into the area it has, and moves
    ///   the copy (by the rule above) when the verdict is in, before `ready` or `warning`.
    ///
    /// Changes run one at a time, in order; `install()` and `cancel()` wait for the one in
    /// flight, and `cancel()` stops a copy between files and deletes both areas. Ignored
    /// once installing has begun or the session has ended.
    public func changeDestination(_ url: URL) async {
        guard !state.isFinal, !moving, installTask == nil, url.standardizedFileURL != destination.standardizedFileURL
        else { return }
        let started = clock.now
        destination = url
        let previous = switchTask
        let task = Task {
            await previous?.value
            await self.applyDestination()
        }
        switchTask = task
        await task.value
        lastDestinationChange = clock.now - started
    }

    private func applyDestination() async {
        guard !stopFlag.isSet, !state.isFinal, !moving else { return }
        if settled {
            guard await settleDestination() else { return }
        } else {
            guard let bundleName = summary?.bundleName ?? early?.app.name else { return }
            let target = destination
            let update = await Self.readInstalledCopy(
                in: target, bundleName: bundleName, verdict: verdict, earlySigning: earlyTrust?.signing)
            // A later change reads again, and a pipeline that settled meanwhile read this
            // destination itself, against the verdict.
            guard target == destination, !settled, !state.isFinal else { return }
            installedCopy = .some(update)
            summary?.update = update
            early?.summary.update = update
        }
        // Publish the current state again, with the installed copy at the new destination.
        state = state
    }

    /// Moves the staged copy to the destination's volume if it isn't there, then reads the
    /// installed copy against the verdict. Loops while the destination changes under it.
    /// False when the move failed (the session is then `failed`) or the session stopped.
    private func settleDestination() async -> Bool {
        while true {
            let target = destination
            if let staged, !onSameVolume(staged.area.url, target) {
                guard await relocate(staged, to: target) else { return false }
            }
            guard let bundleName = summary?.bundleName else { return true }
            let update = await Self.readInstalledCopy(
                in: target, bundleName: bundleName, verdict: verdict)
            guard !stopFlag.isSet else { return false }
            guard target == destination else { continue }
            installedCopy = .some(update)
            summary?.update = update
            return true
        }
    }

    private func onSameVolume(_ a: URL, _ b: URL) -> Bool {
        guard let first = options.volumeIdentity(a), let second = options.volumeIdentity(b) else { return false }
        return first == second
    }

    /// Copies the staged app to `target`'s volume, checks the copy is the code the verdict
    /// covers, and swaps it in for the old area, which is deleted.
    private func relocate(_ old: StagedApp, to target: URL) async -> Bool {
        let stop = stopFlag
        let expected = verdict?.signing?.cdhashes ?? []
        let qos: QualityOfService = runsFast ? .userInitiated : .utility
        let moved: StagedApp
        do {
            moved = try await Self.onThread(qos: qos) {
                try Extractor.copy(old, toVolumeOf: target, isCancelled: { stop.isSet })
            }
        } catch {
            if stop.isSet { return false }
            await fail(InstallFailure(error))
            return false
        }
        let url = moved.url
        let copied = (try? await Self.onThread(qos: qos) { try Verifier.signingInfo(app: url) })?.cdhashes ?? []
        guard copied == expected else {
            await Self.discard(moved.area)
            await fail(.other("The copy on the new volume doesn't match the checked app."))
            return false
        }
        guard !stop.isSet else {
            await Self.discard(moved.area)
            return false
        }
        staged = moved
        stagingArea = moved.area
        relocations += 1
        await Self.discard(old.area)
        return true
    }

    /// Ends the session `failed`, deleting the staged copy first.
    private func fail(_ failure: InstallFailure) async {
        if let staged {
            self.staged = nil
            await Self.discard(staged.area)
        }
        if !state.isFinal { state = .failed(failure) }
    }

    /// The installed copy named `bundleName` in `destination`: nil when there is none,
    /// else its version and, once there is a `verdict`, whether the same developer signed it.
    /// Before the verdict, `earlySigning` (the fast signer read) answers the developer
    /// question when it has a Team ID; the verdict's answer replaces it later.
    static func readInstalledCopy(
        in destination: URL, bundleName: String, verdict: Verdict?, earlySigning: SigningInfo? = nil
    ) async -> AppSummary.Update? {
        let installed = destination.appending(path: bundleName, directoryHint: .isDirectory)
        return try? await onThread(qos: .userInitiated) { () -> AppSummary.Update? in
            var status = stat()
            guard lstat(installed.path, &status) == 0, status.st_mode & S_IFMT == S_IFDIR else { return nil }
            var update = AppSummary.Update(
                installedVersion: BundleInfo.read(installedApp: installed)?.shortVersion, developer: nil)
            if let verdict {
                if let new = verdict.signing, let signing = try? Verifier.signingInfo(app: installed) {
                    update.developer = Verifier.sameDeveloper(new: new, installed: signing)
                } else {
                    // The installed copy's signature couldn't be read: nothing to compare against.
                    update.developer = .installedUnsigned
                }
            } else if let earlySigning, earlySigning.teamID != nil,
                let signing = try? Verifier.signingInfo(app: installed)
            {
                update.developer = Verifier.sameDeveloper(new: earlySigning, installed: signing)
            }
            return update
        } ?? nil
    }

    /// The image device's decode policy right now; nil for raw images, before staging, and
    /// once the pipeline has settled and released the image.
    var decodePolicy: DecodePolicy? { device?.decodePolicy }

    // MARK: - The pipeline

    private func run() async {
        switch download {
        case .diskImage: break
        case .zip(let url): return await runZip(url)
        case .app(let found): return await runApp(found)
        }
        if options.forceMountFallback { return await runMounted(.unsupportedContainer("forced by the options")) }
        let opened: OpenedImage
        let app: Entry
        do {
            let path = dmg.path
            // Opening and the first reads are small and the popup is already up waiting for
            // them: user-initiated, at the device's fast policy. The background policy starts
            // once the app is named (`identify`).
            opened = try await Self.onThread(qos: .userInitiated) { try DMGReader.open(path: path) }
            timings.opened = elapsed()
            if let licence = opened.image.licence {
                let fileSystem = opened.fileSystem
                let destination = self.destination
                let read = try? await Self.onThread(qos: .userInitiated) {
                    Self.identifySingleApp(in: fileSystem, destination: destination)
                }
                early = read
                state = .needsLicence(licence, preview: read.map { AppPreview($0.summary) })
                if !runsFast { opened.image.udif?.decodePolicy = options.backgroundDecodePolicy }
                if let read {
                    let size = try? await Self.onThread(qos: .utility) { try Self.size(of: read.app, in: fileSystem) }
                    if let size, case .needsLicence(let shown, var preview?) = state {
                        preview.size = size
                        early?.summary.size = size
                        state = .needsLicence(shown, preview: preview)
                    }
                }
                guard await waitForLicence() else { return finishCancelled() }
                licenceAccepted = true
            }
            guard !stopFlag.isSet else { return finishCancelled() }
            guard let chosen = try chooseApp(in: opened.fileSystem) else { return }
            app = chosen
        } catch let error as ReaderError where error.wantsMountFallback {
            return await runMounted(error)
        } catch {
            return finish(with: error)
        }
        await identifyAndStage(app, from: opened.fileSystem, udif: opened.image.udif)
    }

    /// A zip: its table of contents says what it holds, and the app is read out of it until
    /// it is unpacked into staging.
    private func runZip(_ url: URL) async {
        let app: Entry
        let fileSystem: ZipFileSystem
        do {
            let archive = try await Self.onThread(qos: .userInitiated) { try ZipArchive(url: url) }
            timings.opened = elapsed()
            guard !stopFlag.isSet else { return finishCancelled() }
            switch ZipContents.of(archive) {
            case .nothing: state = .cannotInstall(.noApp)
            case .cannotInstall(.locked): state = .cannotInstall(.locked)
            case .cannotInstall(.appAndPackage): state = .cannotInstall(.appAndPackage)
            case .cannotInstall(.multipleApps(let names)): state = .cannotInstall(.multipleApps(names: names))
            case .packages(let paths, _):
                state = .cannotInstall(.packageOnly(names: paths.map { ($0 as NSString).lastPathComponent }))
            case .app(let path, _):
                let folder = (path as NSString).deletingLastPathComponent
                fileSystem = try ZipFileSystem(archive, folder: folder)
                guard let found = try fileSystem.lookup([(path as NSString).lastPathComponent]) else {
                    throw ReaderError.corrupt("\(path) isn't in the zip")
                }
                app = found
                return await identifyAndStage(app, from: fileSystem, udif: nil)
            }
        } catch {
            finish(with: error)
        }
    }

    /// Safari's unzipped app: staged straight from the folder it sits in.
    private func runApp(_ found: AppDownload) async {
        guard !found.hasPackage else {
            state = .cannotInstall(.appAndPackage)
            return
        }
        let parent = found.app.deletingLastPathComponent()
        let fileSystem: MountedFileSystem
        let app: Entry
        do {
            fileSystem = try await Self.onThread(qos: .userInitiated) {
                try MountedFileSystem(mountPoint: parent, volumeName: parent.lastPathComponent)
            }
            let name = found.app.lastPathComponent
            guard let entry = try await Self.onThread(qos: .userInitiated, { try fileSystem.lookup([name]) }) else {
                throw ReaderError.corrupt("\(name) has gone")
            }
            app = entry
        } catch {
            return finish(with: error)
        }
        timings.opened = elapsed()
        await identifyAndStage(app, from: fileSystem, udif: nil)
    }

    /// Unpacks the zip into `area`. `ditto` can't be paused, so in Low Power Mode or heat
    /// this waits before it starts.
    private func unzip(_ zip: URL, app: Entry, into area: StagingArea, quarantine: String?) async throws -> StagedApp {
        await waitUntilUnconstrained()
        guard !stopFlag.isSet else {
            Extractor.discard(area)
            throw ExtractorError.cancelled
        }
        timings.stagingStarted = elapsed()
        let stop = stopFlag
        let total = summary?.size ?? 0
        let name = app.name
        let sandbox = options.unzipSandbox
        let unpacker = options.fasterZipInstalls ? options.unpacker : nil
        return try await Self.onThread(qos: .userInitiated) {
            var options = UnzipOptions(
                quarantine: quarantine, isCancelled: { stop.isSet },
                progress: { done in
                    // The zip can hold more than the app: full only once it is staged.
                    let progress = InstallProgress(bytesDone: min(done, total - min(total, 1)), bytesTotal: total)
                    Task { await self.progressed(progress) }
                })
            options.sandboxTool = sandbox
            options.unpacker = unpacker
            guard case .app(let staged) = try Unzipper.unpack(zip, into: area, options: options), staged.name == name
            else { throw ReaderError.corrupt("the zip changed while it was read") }
            return staged
        }
    }

    /// The hidden-mount fallback: licence (when readable), password (when encrypted),
    /// attach, then the same staging and check as the direct path. The image is detached
    /// once staged, and whatever happens before then, when this returns.
    private func runMounted(_ reason: ReaderError) async {
        options.mountFallback?(dmg, reason)
        await attachAndStage()
        await detachMount()
    }

    private func attachAndStage() async {
        let path = dmg.path
        if !licenceAccepted,
            let licence = try? await Self.onThread(qos: .utility, { try DiskImage.licence(atPath: path) })
        {
            state = .needsLicence(licence, preview: nil)
            guard await waitForLicence() else { return finishCancelled() }
            licenceAccepted = true
        }
        let encrypted = DiskImage.isEncrypted(path: path)
        let image = dmg
        let root = options.mountRoot
        let accepted = licenceAccepted
        var attempt = 0
        let mount: HiddenMount
        while true {
            guard !stopFlag.isSet else { return finishCancelled() }
            var password: MountPassword?
            if encrypted {
                attempt += 1
                state = .needsPassword(attempt: attempt)
                guard let given = await waitForPassword(), !stopFlag.isSet else { return finishCancelled() }
                password = given
                state = .reading
            }
            do {
                let secret = password
                mount = try await Self.onThread(qos: runsFast ? .userInitiated : .utility) {
                    defer { secret?.wipe() }
                    return try HiddenMount.attach(image, password: secret, licenceAccepted: accepted, root: root)
                }
                break
            } catch MountError.wrongPassword where encrypted {
                continue
            } catch MountError.licenceNotShown {
                state = .cannotInstall(.licenceNotShown)
                return
            } catch {
                state = .cannotInstall(.wontAttach(String(describing: error)))
                return
            }
        }
        self.mount = mount
        timings.mounted = elapsed()
        timings.opened = timings.opened ?? timings.mounted
        guard !stopFlag.isSet else { return finishCancelled() }
        let app: Entry
        let fileSystem: MountedFileSystem
        do {
            fileSystem = try await Self.onThread(qos: .userInitiated) { try mount.fileSystem() }
            guard let chosen = try chooseApp(in: fileSystem) else { return }
            app = chosen
        } catch {
            return finish(with: error)
        }
        await identifyAndStage(app, from: fileSystem, udif: nil)
    }

    /// Detaches the hidden mount, if one is attached. A detach that fails even when forced
    /// leaves the image to `HiddenMount.sweepLeftoverMounts()` at the next launch.
    private func detachMount() async {
        guard let mount else { return }
        self.mount = nil
        _ = try? await Self.onThread(qos: .utility) { try mount.detach() }
        timings.unmounted = elapsed()
    }

    /// Names the app (`identified`), then stages and checks it, from whichever filesystem
    /// holds it. The first read is small and runs at user-initiated priority on the device's
    /// current policy; the size walk and everything after run at the background policy.
    private func identifyAndStage(_ app: Entry, from fileSystem: any FileSystem, udif: UDIFDevice?) async {
        // Beside the name read, not after it: the signer then lands with the name or just after.
        startPeek(app, in: fileSystem)
        let destination = self.destination
        var summary: AppSummary
        if let early, early.app.name == app.name, mount == nil {
            summary = early.summary
        } else {
            summary =
                await
                (try? Self.onThread(qos: .userInitiated) {
                    Self.identify(app: app, in: fileSystem, destination: destination)
                })
                ?? AppSummary(
                    bundleName: app.name, name: app.name.trimmingAppSuffix, version: nil, bundleIdentifier: nil,
                    size: nil)
        }
        early = nil
        if destination != self.destination {
            // Changed while naming the app: look at the installed copy where it now goes.
            let update = await Self.readInstalledCopy(in: self.destination, bundleName: app.name, verdict: nil)
            installedCopy = .some(update)
            summary.update = update
        }
        self.summary = summary
        timings.identified = elapsed()
        state =
            installRequested
            ? .installing(summary, InstallProgress(bytesDone: 0, bytesTotal: summary.size ?? 0))
            : .identified(summary)
        if earlyTrust != nil { Task { await self.readEarlyDeveloper() } }
        if !runsFast { udif?.decodePolicy = options.backgroundDecodePolicy }
        guard !stopFlag.isSet else { return finishCancelled() }
        await prepareAndStage(app, summary: summary, from: fileSystem, udif: udif)
    }

    /// Staging, the check and the verdict, from whichever filesystem holds the app.
    private func prepareAndStage(
        _ app: Entry, summary identified: AppSummary, from fileSystem: any FileSystem, udif: UDIFDevice?
    ) async {
        let destination = self.destination
        let ticketSource = diskImage
        let quarantineSource = download.appSource
        let prepared: Prepared
        do {
            prepared = try await Self.onThread(qos: runsFast ? .userInitiated : .utility) {
                try Prepared.make(
                    app: app, summary: identified, fileSystem: fileSystem, destination: destination,
                    ticketSource: ticketSource, quarantineSource: quarantineSource)
            }
        } catch {
            return finish(with: error)
        }
        var summary = prepared.summary
        self.summary = summary
        stagingArea = prepared.area
        guard !stopFlag.isSet else {
            Extractor.discard(prepared.area)
            return finishCancelled()
        }
        lastProgress = InstallProgress(bytesDone: 0, bytesTotal: summary.size ?? 0)
        state = installRequested ? .installing(summary, lastProgress) : .preparing(summary, lastProgress)
        watchConditions()
        defer {
            conditionsTask?.cancel()
            conditionsTask = nil
        }

        let staged: StagedApp
        do {
            if case .zip(let url) = download {
                staged = try await unzip(url, app: app, into: prepared.area, quarantine: prepared.quarantine)
            } else {
                staged = try await stage(
                    app, from: fileSystem, udif: udif, into: prepared.area, quarantine: prepared.quarantine)
            }
        } catch let error as ReaderError where error.wantsMountFallback && mount == nil && diskImage != nil {
            // A decmpfs file found while planning: nothing was written yet.
            conditionsTask?.cancel()
            conditionsTask = nil
            return await runMounted(error)
        } catch {
            return finish(with: error)
        }
        self.staged = staged
        timings.staged = elapsed()
        // The staged copy is complete: the image isn't needed for the check or the install.
        await detachMount()
        await waitUntilUnconstrained()
        guard !stopFlag.isSet else { return finishCancelled() }

        // Staple before the check, so Gatekeeper's answer (and an offline first launch)
        // sees the ticket. Best effort: a failure only means macOS fetches it online.
        if let ticket = prepared.ticket {
            let url = staged.url
            _ = try? await Self.onThread(qos: runsFast ? .userInitiated : .utility) {
                try Verifier.staple(ticket, into: url)
            }
        }

        let verdict = await verifyBoostable(staged.url)
        timings.verified = elapsed()
        guard !stopFlag.isSet, !Task.isCancelled else { return finishCancelled() }

        // The fast read is a few ms of work; it has finished long before a full check, but
        // the comparison below must see it.
        await peekTask?.value
        self.verdict = verdict
        let decision = Self.decision(for: verdict, early: earlyTrust)
        summary.signer = verdict.signing?.organisation ?? verdict.signing?.signer
        summary.teamID = verdict.signing?.teamID
        summary.notarization = Self.notarization(after: verdict, decision: decision, early: earlyTrust?.notarization)
        summary.isNotarized =
            verdict.assessment?.assessment?.isCheckedByApple == true || summary.notarization.isNotarized
        summary.isSignatureChecked = true
        self.summary = summary

        if options.skipFirstLaunchPrompt, decision == .install, verdict.allowsPreApproval {
            // On failure the app keeps plain quarantine: macOS shows its usual prompt.
            _ = try? await Self.onThread(qos: runsFast ? .userInitiated : .utility) {
                try Extractor.markApproved(staged)
            }
        }

        if case .refuse = decision {
            self.staged = nil
            Extractor.discard(staged)
        }
        // Reads the installed copy's developer against the verdict. The destination may also
        // have changed while staging and checking: then the staged copy goes to its volume
        // and the installed copy is read there (`changeDestination`).
        guard await settleDestination(), let latest = self.summary else { return }
        summary = latest
        switch decision {
        case .install:
            // Install already clicked: stay in `installing` rather than flash `ready`.
            if installRequested {
                await moveIntoPlace()
            } else {
                state = .ready(summary)
                settled = true
            }
        case .warn(let warning):
            installRequested = false
            state = .warning(summary, warning)
            settled = true
        case .refuse(let refusal):
            state = .refused(summary, refusal)
        }
    }

    /// True once nothing should hold back: Install was clicked, or the session was made
    /// to run at user-initiated priority from the start.
    private var isFast: Bool { installRequested || options.stagingPriority == .userInitiated }

    /// `isFast`, or a session told to stage at full speed while nothing constrains it
    /// (`InstallOptions.fullSpeedWhenUnconstrained`). Low Power Mode and heat still hold it
    /// back through `applyConditions`, which only `isFast` overrides.
    private var runsFast: Bool {
        isFast || (options.fullSpeedWhenUnconstrained && !options.conditions.isConstrained())
    }

    /// What the session does with a verdict, given what the fast read showed.
    ///
    /// - The fast read and the full check name different signers (Team ID or organisation):
    ///   the full check wins, and a signer that changed between two reads of the same image
    ///   means the image changed under Drop, so it is refused as damaged.
    /// - Developer ID, intact, but Gatekeeper couldn't be asked (offline, timed out): installs
    ///   as normal, and the panel says "Couldn't reach Apple. macOS checks on first open."
    ///   (replacing the amber warning, decided 2026-11-26), or "Notarized by Apple" when a
    ///   ticket said so. Never for other signers, which can't be notarized at all.
    static func decision(for verdict: Verdict, early: EarlyTrust?) -> Verdict.Decision {
        if let early, let checked = verdict.signing, checked.hasSigner,
            checked.teamID != early.signing.teamID || checked.organisation != early.signing.organisation
        {
            return .refuse(
                .damaged(
                    reason: "The signer read from the disk image isn't the staged copy's.",
                    status: errSecCSSignatureFailed, path: nil))
        }
        if case .warn(.notarizationUnknown) = verdict.decision, verdict.signing?.kind == .developerID,
            early?.notarization != .notFound
        {
            return .install
        }
        return verdict.decision
    }

    /// The notarization row once the full check has run: Gatekeeper's acceptance confirms
    /// it; a ticket the fast read found still counts when Gatekeeper couldn't be asked.
    /// When the full check refuses or warns, the fast read's value stands as it was:
    /// `.notFound` only ever means Apple answered that it has no ticket, so a lookup that is
    /// still asking, or never got an answer, is never turned into it here.
    static func notarization(after verdict: Verdict, decision: Verdict.Decision, early: Notarization?)
        -> Notarization
    {
        if verdict.assessment?.assessment?.isCheckedByApple == true { return early == .stapled ? .stapled : .confirmed }
        guard decision == .install else { return early ?? .unknown }
        if let early, early.isNotarized { return early }
        return .unreachable
    }

    // MARK: - The fast signer read and Apple's ticket service

    /// Reads the signer straight from the image (`SignerPeek`) beside staging, and publishes
    /// it as soon as it's in: "Signed by …" about 150 ms after the popup instead of after
    /// the whole app is staged and checked.
    private func startPeek(_ app: Entry, in fileSystem: any FileSystem) {
        let ticketSource = diskImage
        let root = options.peekRoot
        let peek = options.peek
        peekTask = Task {
            let result = try? await Self.onThread(qos: .userInitiated) { () -> SignerPeek.Result? in
                let dmgTicket = ticketSource.flatMap { (try? Verifier.ticket(fromDMG: $0.path)) ?? nil }
                return peek(app, fileSystem, dmgTicket, root)
            }
            await self.applyPeek(result ?? nil)
        }
    }

    private func applyPeek(_ result: SignerPeek.Result?) async {
        guard let result, result.signing.hasSigner, !stopFlag.isSet, !state.isFinal, verdict == nil else { return }
        timings.signerRead = elapsed()
        // Without cdhashes there is nothing to ask Apple about, so the full check decides.
        let canAsk = result.signing.kind == .developerID && !result.signing.cdhashes.isEmpty
        let notarization: Notarization =
            result.hasStapledTicket ? .stapled : canAsk ? .asking(attempt: 0) : .unknown
        earlyTrust = EarlyTrust(signing: result.signing, notarization: notarization)
        if case .asking = notarization { beginLookup() }
        state = state
        await readEarlyDeveloper()
    }

    /// "Same developer as the installed copy" from the fast read's Team ID, on updates. Runs
    /// once both the fast read and the name read are in, whichever finishes last.
    private func readEarlyDeveloper() async {
        guard let signing = earlyTrust?.signing, signing.teamID != nil, summary?.update != nil,
            let bundleName = summary?.bundleName
        else { return }
        let target = destination
        let update = await Self.readInstalledCopy(
            in: target, bundleName: bundleName, verdict: nil, earlySigning: signing)
        guard target == destination, verdict == nil, !state.isFinal, !stopFlag.isSet else { return }
        installedCopy = .some(update)
        summary?.update = update
        state = state
    }

    /// Asks Apple's ticket service for the fast read's cdhashes, or with no network path
    /// says "Couldn't reach Apple" at once and waits for a path to come back.
    private func beginLookup() {
        guard var trust = earlyTrust, !stopFlag.isSet else { return }
        lookupAttempt += 1
        guard options.network.isSatisfied() else {
            trust.notarization = .unreachable
            earlyTrust = trust
            watchNetwork()
            return
        }
        trust.notarization = .asking(attempt: lookupAttempt)
        earlyTrust = trust
        let attempt = lookupAttempt
        let hashes = trust.signing.cdhashes
        let lookup = options.lookUpTicket
        let timeout = options.notarizationLookupTimeout
        lookupsStarted += 1
        lookupTask = Task {
            let answer = await lookup(hashes, timeout)
            self.applyLookup(answer, attempt: attempt)
        }
    }

    private func applyLookup(_ answer: TicketAnswer, attempt: Int) {
        guard attempt == lookupAttempt, var trust = earlyTrust, !stopFlag.isSet, !Task.isCancelled else { return }
        switch answer {
        case .notarized: trust.notarization = .confirmed
        case .notFound: trust.notarization = .notFound
        case .unreachable:
            trust.notarization = .unreachable
            watchNetwork()
        }
        earlyTrust = trust
        if !state.isFinal { state = state }
    }

    /// While the row says "Couldn't reach Apple", a network path coming back starts the
    /// lookup again, with the same timing as the first.
    private func watchNetwork() {
        guard networkTask == nil else { return }
        let changes = options.network.changes
        networkTask = Task { [weak self] in
            for await satisfied in changes() where satisfied {
                guard let self else { return }
                await self.networkReturned()
            }
        }
    }

    private func networkReturned() {
        guard earlyTrust?.notarization == .unreachable, !state.isFinal, !stopFlag.isSet else { return }
        beginLookup()
        state = state
    }

    /// Runs the signature check at the session's current priority. If Install boosts the
    /// session while a utility-QoS check runs, `install()` cancels it and this starts it
    /// again at user-initiated (measured faster than waiting: `impact-bench.md`, round 2).
    private func verifyBoostable(_ app: URL) async -> Verdict {
        let verify = options.verify
        while true {
            let qos: DispatchQoS.QoSClass = runsFast ? .userInitiated : .utility
            let task = Task { await verify(app, qos) }
            verification = (task, qos)
            verificationQoS.append(qos)
            let verdict = await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
            verification = nil
            guard reissueVerification, !stopFlag.isSet, !Task.isCancelled else { return verdict }
            reissueVerification = false
        }
    }

    // MARK: - Low Power Mode and thermal state

    /// Starts following `options.conditions` for a background session, and applies the
    /// current value at once.
    private func watchConditions() {
        guard !isFast else { return }
        let conditions = options.conditions
        applyConditions()
        conditionsTask = Task { [weak self] in
            for await _ in conditions.changes() {
                guard let self else { return }
                await self.applyConditions()
            }
        }
    }

    /// Pauses the job between files and shows `waitingToPrepare` while constrained;
    /// resumes and goes back to `preparing` when not. Nothing once Install was clicked.
    private func applyConditions() {
        guard !isFast, !stopFlag.isSet else { return }
        if options.conditions.isConstrained() {
            job.pause()
            if case .preparing(let summary, _) = state { state = .waitingToPrepare(summary) }
        } else {
            job.resume()
            if case .waitingToPrepare(let summary) = state { state = .preparing(summary, lastProgress) }
            wakeUnconstrainedWaiters()
        }
    }

    /// Returns at once unless the job is paused; then waits for the constraint to lift,
    /// Install or cancel.
    private func waitUntilUnconstrained() async {
        guard job.isPaused, !isFast, !stopFlag.isSet else { return }
        await withCheckedContinuation { unconstrainedWaiters.append($0) }
    }

    private func wakeUnconstrainedWaiters() {
        let waiters = unconstrainedWaiters
        unconstrainedWaiters = []
        for waiter in waiters { waiter.resume() }
    }

    /// The early read: the app's `Info.plist` and icon from the image, and the installed
    /// copy's version from the destination (an `lstat` and a small plist). No size (nil),
    /// no signatures. Shown as `identified`, and on the licence screen as its preview.
    static func identify(app: Entry, in fileSystem: any FileSystem, destination: URL) -> AppSummary {
        let info = BundleInfo.read(app: app, in: fileSystem)
        var summary = AppSummary(
            bundleName: app.name, name: info?.displayName ?? app.name.trimmingAppSuffix, version: info?.shortVersion,
            bundleIdentifier: info?.identifier, size: nil, iconData: info?.iconData(app: app, in: fileSystem),
            buildVersion: info?.buildVersion)
        let installed = destination.appending(path: app.name, directoryHint: .isDirectory)
        var status = stat()
        if lstat(installed.path, &status) == 0, status.st_mode & S_IFMT == S_IFDIR {
            summary.update = AppSummary.Update(
                installedVersion: BundleInfo.read(installedApp: installed)?.shortVersion, developer: nil)
        }
        return summary
    }

    /// `identify` for the licence screen, when the image holds exactly one app.
    static func identifySingleApp(in fileSystem: any FileSystem, destination: URL) -> EarlyRead? {
        guard let apps = try? DMGReader.apps(in: fileSystem), apps.count == 1, let app = apps.first else {
            return nil
        }
        return EarlyRead(app: app, summary: identify(app: app, in: fileSystem, destination: destination))
    }

    /// Sum of the app's file sizes, from the catalog.
    static func size(of app: Entry, in fileSystem: any FileSystem) throws -> UInt64 {
        var size: UInt64 = 0
        try DMGReader.walk(fileSystem, from: app) { _, entry in
            if entry.kind == .file { size &+= entry.size }
        }
        return size
    }

    /// The single top-level app, or nil after setting `cannotInstall`.
    private func chooseApp(in fileSystem: any FileSystem) throws -> Entry? {
        let apps = try DMGReader.apps(in: fileSystem)
        if apps.count == 1, let app = apps.first { return app }
        if apps.count > 1 {
            state = .cannotInstall(.multipleApps(names: apps.map(\.name).sorted()))
            return nil
        }
        let packages = try DMGReader.packages(in: fileSystem)
        state = .cannotInstall(packages.isEmpty ? .noApp : .packageOnly(names: packages.map(\.name).sorted()))
        return nil
    }

    private func stage(
        _ app: Entry, from fileSystem: any FileSystem, udif device: UDIFDevice?, into area: StagingArea,
        quarantine: String?
    ) async throws -> StagedApp {
        self.device = device
        // Safari's app is already on disk, so it is cloned where the volume can.
        var cloneSource: URL?
        if case .app(let found) = download {
            cloneSource = found.app
            await waitUntilUnconstrained()
            guard !stopFlag.isSet else {
                Extractor.discard(area)
                throw ExtractorError.cancelled
            }
        }
        let source = cloneSource
        let clone = options.clone
        let background =
            options.stagingPriority == .background && !job.isBoosted && !options.fullSpeedWhenUnconstrained
        device?.decodePolicy = background ? options.backgroundDecodePolicy : .fast
        timings.stagingStarted = elapsed()

        let stop = stopFlag
        let throttle = ProgressThrottle(steps: Self.progressSteps)
        let stageOptions = StageOptions(
            quarantine: quarantine,
            priority: options.fullSpeedWhenUnconstrained ? .userInitiated : options.stagingPriority,
            isCancelled: { stop.isSet }, job: job,
            onBoost: { device?.decodePolicy = .fast }, uncachedBackgroundWrites: options.uncachedBackgroundWrites,
            backgroundWriteRate: options.backgroundWriteRate)
        return try await Self.onThread(qos: background ? .background : .userInitiated) {
            let report: @Sendable (StageProgress) -> Void = { progress in
                guard throttle.shouldEmit(progress) else { return }
                let next = InstallProgress(bytesDone: progress.bytesDone, bytesTotal: progress.bytesTotal)
                Task { await self.progressed(next) }
            }
            if let source,
                let staged = try Extractor.stageByCloning(
                    source, into: area, options: stageOptions, progress: report, clone: clone)
            {
                return staged
            }
            return try Extractor.stage(app: app, from: fileSystem, into: area, options: stageOptions, progress: report)
        }
    }

    private func progressed(_ next: InstallProgress) {
        if next.bytesDone > lastProgress.bytesDone { lastProgress = next }
        switch state {
        case .preparing(let summary, let current) where next.bytesDone > current.bytesDone:
            state = .preparing(summary, next)
        case .installing(let summary, let current) where next.bytesDone > current.bytesDone:
            state = .installing(summary, next)
        default:
            break
        }
    }

    /// Renames the staged app into the destination; an existing copy is swapped out and
    /// handed to `options.trash`.
    private func moveIntoPlace() async {
        guard let staged, let summary, !stopFlag.isSet else { return }
        moving = true
        state = .installing(summary, InstallProgress(bytesDone: summary.size ?? 0, bytesTotal: summary.size ?? 0))
        let destination = self.destination
        let trash = options.trash
        do {
            let url = try await Self.onThread(qos: .userInitiated) {
                try Extractor.install(staged, into: destination, trash: trash)
            }
            self.staged = nil
            state = .installed(url)
        } catch ExtractorError.trashFailed(let oldCopy, let reason) {
            // The new app is in place; the old copy is still in the staging area. Keep it
            // (it is the user's previous app) and report, rather than deleting it.
            self.staged = nil
            state = .failed(.extractor(.trashFailed(oldCopy: oldCopy, reason: reason)))
        } catch {
            state = .failed(InstallFailure(error))
        }
    }

    private func finish(with error: any Error) {
        switch error {
        case ExtractorError.cancelled:
            finishCancelled()
        case ExtractorError.nameCollision(let paths, _):
            state = .cannotInstall(.nameCollision(paths: paths))
        case let error as MountError:
            state = .cannotInstall(.wontAttach(String(describing: error)))
        case let error as ReaderError:
            state = .cannotInstall(.unreadable(String(describing: error)))
        default:
            state = .failed(InstallFailure(error))
        }
    }

    private func finishCancelled() {
        if !state.isFinal { state = .cancelled }
    }

    private func waitForLicence() async -> Bool {
        guard !stopFlag.isSet else { return false }
        return await withCheckedContinuation { licenceAnswer = $0 }
    }

    private func waitForPassword() async -> MountPassword? {
        guard !stopFlag.isSet else { return nil }
        return await withCheckedContinuation { passwordAnswer = $0 }
    }

    private func answerPassword(_ password: MountPassword?) {
        guard let answer = passwordAnswer else { return }
        passwordAnswer = nil
        answer.resume(returning: password)
    }

    private func answerLicence(_ accepted: Bool) {
        guard let answer = licenceAnswer else { return }
        licenceAnswer = nil
        answer.resume(returning: accepted)
    }

    private func elapsed() -> Double? {
        guard let startedAt else { return nil }
        let duration = clock.now - startedAt
        return Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    // MARK: - Helpers

    /// Runs blocking work on a thread of its own, so it never parks a cooperative thread.
    /// The QoS is set from inside the thread with `pthread_set_qos_class_self_np` rather than
    /// `Thread.qualityOfService`, which fixes it for the thread's life: `Extractor.stage`
    /// raises its calling thread on a boost (see `WorkerPriority` in the Extractor).
    static func onThread<T: Sendable>(
        qos: QualityOfService, _ body: @escaping @Sendable () throws -> T
    ) async throws -> T {
        let qosClass = qosClass(qos)
        return try await withCheckedThrowingContinuation { continuation in
            let thread = Thread {
                pthread_set_qos_class_self_np(qosClass, 0)
                continuation.resume(with: Result { try body() })
            }
            thread.start()
        }
    }

    private static func qosClass(_ qos: QualityOfService) -> qos_class_t {
        switch qos {
        case .userInteractive: QOS_CLASS_USER_INTERACTIVE
        case .userInitiated: QOS_CLASS_USER_INITIATED
        case .utility: QOS_CLASS_UTILITY
        case .background: QOS_CLASS_BACKGROUND
        default: QOS_CLASS_DEFAULT
        }
    }

    static func discard(_ area: StagingArea) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            Extractor.discard(area) { continuation.resume() }
        }
    }
}

/// The fast signer read's findings (`SignerPeek`) and what Apple's ticket service said.
struct EarlyTrust: Sendable, Equatable {
    var signing: SigningInfo
    var notarization: Notarization

    /// Fills in what the full check hasn't yet: the signer, Team ID and notarization from the
    /// fast read. After the full check its answers stand, except that Apple's ticket service
    /// may still turn "Couldn't reach Apple" into "Notarized by Apple" (or start asking again
    /// once the network is back): Apple's answer counts whenever it comes.
    func overlay(on summary: inout AppSummary) {
        if !summary.isSignatureChecked {
            summary.signer = signing.organisation ?? signing.signer
            summary.teamID = signing.teamID
            summary.notarization = notarization
            summary.isNotarized = notarization.isNotarized
        } else if summary.notarization == .unreachable || summary.notarization.isAsking {
            switch notarization {
            case .confirmed:
                summary.notarization = .confirmed
                summary.isNotarized = true
            case .asking:
                summary.notarization = notarization
            case .unreachable, .notFound, .unknown, .stapled:
                summary.notarization = .unreachable
            }
        }
    }
}

/// The app chosen in an image and what `InstallSession.identify` read about it.
struct EarlyRead: Sendable {
    var app: Entry
    var summary: AppSummary
}

/// Everything read after `identified` and before staging starts, in one blocking pass off
/// the actor at the background policy: the size walk, the ticket, the quarantine and the
/// staging area. The installed copy's signature is read once the verdict is in.
private struct Prepared: Sendable {
    var summary: AppSummary
    var ticket: NotarizationTicket?
    var quarantine: String?
    var area: StagingArea

    static func make(
        app: Entry, summary identified: AppSummary, fileSystem: any FileSystem, destination: URL, ticketSource: URL?,
        quarantineSource: URL
    ) throws -> Prepared {
        var summary = identified
        summary.size = try summary.size ?? InstallSession.size(of: app, in: fileSystem)

        // A DMG without a ticket, or one this code can't parse, just means nothing to staple.
        let ticket = ticketSource.flatMap { (try? Verifier.ticket(fromDMG: $0.path)) ?? nil }
        let quarantine = try Quarantine.read(at: quarantineSource)
        let area = try Extractor.makeStagingArea(for: destination)
        return Prepared(
            summary: summary, ticket: ticket,
            quarantine: quarantine, area: area)
    }
}

/// A one-way flag read from worker threads (`StageOptions.isCancelled`).
final class Flag: Sendable {
    private let value = Atomic<Bool>(false)
    var isSet: Bool { value.load(ordering: .acquiring) }
    func set() { value.store(true, ordering: .releasing) }
}

/// Lets through one progress report per step (1/steps of the total), from any thread.
final class ProgressThrottle: Sendable {
    private let steps: UInt64
    private let lastStep = Atomic<Int>(-1)

    init(steps: Int) { self.steps = UInt64(max(1, steps)) }

    func shouldEmit(_ progress: StageProgress) -> Bool {
        let step =
            progress.bytesTotal == 0
            ? Int(steps)
            : Int(
                min(
                    steps,
                    progress.bytesDone.multipliedReportingOverflow(by: steps).partialValue
                        / progress.bytesTotal))
        var last = lastStep.load(ordering: .relaxed)
        while step > last {
            let (exchanged, original) = lastStep.compareExchange(
                expected: last, desired: step, ordering: .relaxed)
            if exchanged { return true }
            last = original
        }
        return false
    }
}

extension String {
    /// "Rectangle.app" → "Rectangle".
    var trimmingAppSuffix: String { hasSuffix(".app") ? String(dropLast(".app".count)) : self }
}
