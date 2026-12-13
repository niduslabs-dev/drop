import AppKit
import DiskImage
import Downloads
import Installer
import Observation
import SwiftUI
import Verifier

/// Everything a button on the panel can ask for. The views only send these; the
/// controller (or the demo) decides what they do.
enum PanelAction: Sendable, Equatable {
    case install
    case installAnyway
    case notNow
    case close
    case cancelInstall
    case openImage
    case openInstaller
    case showDownloadInFinder
    case showAppInFinder
    case openApp
    case undoTrash
    case agreeLicence
    case disagreeLicence
    case saveLicence
    case submitPassword
    /// Drop's own newer disk image: close and run Drop's update check (`UpdateCheck`).
    case checkForUpdates
}

/// Which approved board the panel is showing.
enum Board: Equatable {
    case main
    case installing
    case done
    case update
    case warning
    case refused
    case fallback
    case licence
    case password
    /// Drop's own disk image (`SelfImage`): never Install, never Quit and Update.
    case selfImage
    case hidden
}

/// What the panel draws in the icon slot: the app's own icon once known, or a tile.
enum PanelIcon {
    case image(NSImage)
    /// A coloured tile with a symbol, for demo fixtures.
    case tile(Color, symbol: String)
    /// The grey tile on the Fallback and Password boards.
    case placeholder(symbol: String)
}

/// One download's panel: the session's latest state plus the choices made on the panel.
@MainActor
@Observable
final class PanelModel: Identifiable {
    enum Origin: Equatable {
        /// Found by the watcher in the folder with this name ("New in Downloads").
        case watched(folderName: String)
        /// Opened explicitly: Open With, a double-click when Drop is the default, or dropped
        /// on the app icon. Shown in the centred window, which takes focus.
        case opened
    }

    let id = UUID()
    let download: Download
    let origin: Origin
    var state: InstallState = .reading {
        didSet {
            if let summary = state.summary { self.summary = summary }
            if case .needsLicence(_, let preview?) = state { self.preview = preview }
            if appIcon == nil, let data = summary?.iconData ?? preview?.iconData { appIcon = NSImage(data: data) }
            followNotarization()
            if case .installed = state, installDuration == nil, let installStartedAt {
                installDuration = ContinuousClock.now - installStartedAt
            }
        }
    }
    /// What the image said about the app before the licence was agreed to.
    private(set) var preview: AppPreview?
    /// The app's icon, decoded once from the early read's bytes (summary or preview).
    private(set) var appIcon: NSImage?
    /// When Install was clicked, and how long it took until installed, for the install
    /// window's "Installed in Applications · 1.2 s".
    var installStartedAt: ContinuousClock.Instant?
    var installDuration: Duration?
    /// Install was clicked with so little work left (`Theme.Motion.skipProgressBelow`) that
    /// the button goes straight to done instead of showing a fill that would only flash.
    var skipsProgress = false
    /// The first staging progress seen and when, to estimate how long the rest will take.
    @ObservationIgnored private var firstProgress: (at: ContinuousClock.Instant, bytes: UInt64)?

    /// Notes staging progress for `estimatedRemaining`.
    func noteProgress() {
        guard let progress, firstProgress == nil else { return }
        firstProgress = (.now, progress.bytesDone)
    }

    /// How long the rest of staging should take, from the rate seen so far: the background
    /// rate, which Install only raises, so the estimate errs towards showing progress. Nil
    /// before there's a rate to go on. Zero once staged and checked.
    var estimatedRemaining: Duration? {
        switch state {
        case .ready, .warning: return .zero
        default: break
        }
        guard let progress, let firstProgress, progress.bytesDone > firstProgress.bytes else { return nil }
        let elapsed = ContinuousClock.now - firstProgress.at
        let rate = Double(progress.bytesDone - firstProgress.bytes) / max(elapsed.seconds, .leastNonzeroMagnitude)
        return .seconds(Double(progress.bytesTotal - progress.bytesDone) / rate)
    }
    /// The latest summary seen, kept across states that carry none (installed, failed).
    private(set) var summary: AppSummary?
    /// Where the app goes and whether the image is trashed after: Settings' values, read when
    /// the panel opens. Neither surface offers them any more (Ready on arrival boards,
    /// 2026-11-26); they live in Settings only.
    let location: InstallLocation
    /// Where the destination is shown as, such as "Applications". Set from `--destination`
    /// in tests so the copy matches what really happens.
    var destinationName: String
    let trashImage: Bool
    /// The notarized row's clock (`NotarizationRow`), restarted for each lookup.
    let notarizationClock: NotarizationRowClock
    /// Which lookup the clock is timing: the `asking` attempt, or 0 for the full check.
    @ObservationIgnored private var clockedLookup: Int?
    /// Where the download went after install, and where it was, for Undo.
    var trashedImage: URL?
    var trashedFrom: URL?
    var installedApp: URL?
    /// The installed copy of the app being updated is running (Update board).
    var appIsRunning = false
    /// Quit and Update asked the running copy to quit and is waiting for it to go: the
    /// primary reads "Quitting …" and the controls are dimmed.
    var isQuitting = false
    /// Quit and Update asked the app to quit and it didn't.
    var quitFailed = false
    var licenceAccepted = false
    /// Agree and Install was clicked: install as soon as the session can.
    var installWhenReady = false
    /// Quit and Update quit the running copy: open the new one once installed.
    var reopenAfterInstall = false
    var licenceLanguage = 0
    var password = ""
    /// Set while a button's work runs, so it can't be pressed twice.
    var isBusy = false
    /// The pointer is over the panel: board 3 waits before closing.
    var isHovered = false
    /// Set when the image holds Drop itself; the board then shows `SelfImage` whatever the
    /// session's state, and the session is stopped.
    var selfImage: SelfImage?
    /// Demo fixtures set this; real sessions use the app's icon.
    var iconOverride: PanelIcon?
    /// The first-time milestones logged for this panel (popup, summary, icon, size, verified).
    @ObservationIgnored var latency: LatencyMarks?

    @ObservationIgnored var send: (PanelAction) -> Void = { _ in }

    init(
        download: Download, origin: Origin, location: InstallLocation, trashImage: Bool,
        notarizationClock: NotarizationRowClock = NotarizationRowClock()
    ) {
        self.notarizationClock = notarizationClock
        self.download = download
        self.origin = origin
        self.location = location
        self.destinationName = location.shortName
        self.trashImage = trashImage
    }

    /// A panel for a disk image.
    convenience init(
        dmg: URL, origin: Origin, location: InstallLocation, trashImage: Bool,
        notarizationClock: NotarizationRowClock = NotarizationRowClock()
    ) {
        self.init(
            download: .diskImage(dmg), origin: origin, location: location, trashImage: trashImage,
            notarizationClock: notarizationClock)
    }

    /// The label for `PanelAction.openImage`, the other way out: a disk image opens, a zip
    /// or Safari's download is shown in Finder.
    var openTitle: String {
        if case .diskImage = download { "Open disk image" } else { "Show in Finder" }
    }

    var board: Board {
        if selfImage != nil { return .selfImage }
        return switch state {
        case .reading: summary?.update == nil ? .main : .update
        case .needsLicence: .licence
        case .needsPassword: .password
        case .identified, .preparing, .waitingToPrepare, .ready: summary?.update == nil ? .main : .update
        case .installing: .installing
        case .installed: .done
        case .warning: .warning
        case .refused: .refused
        case .cannotInstall, .failed: .fallback
        case .cancelled: .hidden
        }
    }

    /// The app's name for copy: from the app itself once read (or from the licence
    /// screen's preview), else a cleaned guess from the file name, for images Drop can only
    /// read by mounting (locked, mount-only) whose licence and password come first.
    var appName: String { summary?.name ?? preview?.name ?? ImageName.appName(fromImage: download.appSource) }

    /// True while the signer isn't known yet: neither the fast read nor the full check has
    /// named one.
    var isChecking: Bool {
        switch state {
        case .reading, .identified, .preparing, .waitingToPrepare: summary?.signer == nil
        default: false
        }
    }

    /// The signer card's second row, once a signer is shown; nil before.
    var notarizationRow: NotarizationRow? {
        guard let summary, summary.signer != nil else { return nil }
        return NotarizationRow.resolve(summary, phase: notarizationClock.phase)
    }

    /// Starts the row's clock when the signer first shows, and again for each new lookup
    /// (the network came back), so every lookup gets the same delay and give-up.
    private func followNotarization() {
        guard let summary = state.summary, summary.signer != nil else { return }
        let lookup: Int = if case .asking(let attempt) = summary.notarization { attempt } else { clockedLookup ?? 0 }
        guard lookup != clockedLookup else { return }
        clockedLookup = lookup
        notarizationClock.restart()
    }

    var progress: InstallProgress? {
        switch state {
        case .preparing(_, let progress), .installing(_, let progress): progress
        default: nil
        }
    }

    var icon: PanelIcon {
        if let iconOverride { return iconOverride }
        if let installedApp { return .image(NSWorkspace.shared.icon(forFile: installedApp.path)) }
        if let appIcon { return .image(appIcon) }
        switch board {
        case .fallback: return .placeholder(symbol: fallbackSymbol)
        case .password: return .placeholder(symbol: "lock")
        default: return .image(NSWorkspace.shared.icon(for: .applicationBundle))
        }
    }
}

extension PanelModel {
    /// The tile's glyph when Drop can't install: what kind of thing arrived.
    fileprivate var fallbackSymbol: String {
        switch download {
        case .diskImage: "externaldrive"
        case .zip: state == .cannotInstall(.locked) ? "lock.doc" : "doc.zipper"
        case .app: "folder"
        }
    }
}

extension InstallState {
    var summary: AppSummary? {
        switch self {
        case .identified(let summary), .preparing(let summary, _), .waitingToPrepare(let summary), .ready(let summary),
            .warning(let summary, _), .refused(let summary, _), .installing(let summary, _):
            summary
        case .reading, .needsLicence, .cannotInstall, .needsPassword, .installed, .cancelled, .failed: nil
        }
    }
}

enum Format {
    /// "Version 2.4.1 · 84 MB"; either part is left out while unknown.
    static func versionAndSize(version: String?, size: UInt64?) -> String {
        [version.map { "Version \($0)" }, size.map(Format.size)].compactMap(\.self).joined(separator: " \u{00B7} ")
    }

    /// "84 MB", in decimal units as Finder shows.
    static func size(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
    }

    /// "44.0 of 84.0 MB": both in the total's unit, always with one decimal. The fixed decimal
    /// keeps the copied number's width steady (9.5 to 10 would drop it), so `RollingNumber`
    /// slides the line's unchanged characters as one plain `Text` instead of falling back to
    /// `RollBaseRenderer` and its 100 MB. The copied number rounds down, so it reads the total
    /// only once everything is copied.
    static func progress(_ progress: InstallProgress, locale: Locale = .current) -> String {
        var exponent = 1
        while exponent < byteUnits.count - 1,
            Double(progress.bytesTotal) / pow(1000, Double(exponent + 1)) >= 1 - tenthRoundingMargin
        {
            exponent += 1
        }
        let divisor = pow(1000, Double(exponent))
        let number = NumberFormatter()
        number.locale = locale
        number.numberStyle = .decimal
        number.minimumFractionDigits = 1
        number.maximumFractionDigits = 1
        let total = number.string(from: Double(progress.bytesTotal) / divisor as NSNumber) ?? ""
        number.roundingMode = .down
        let done = number.string(from: Double(progress.bytesDone) / divisor as NSNumber) ?? ""
        let unit = ByteCountFormatter()
        unit.countStyle = .file
        unit.allowedUnits = byteUnits[exponent]
        unit.includesCount = false
        let name = unit.string(fromByteCount: Int64(clamping: progress.bytesTotal))
        return "\(done) of \(total) \(name)"
    }

    /// The decimal units `progress` can show, by power of 1,000.
    private static let byteUnits: [ByteCountFormatter.Units] = [.useBytes, .useKB, .useMB, .useGB, .useTB]
    /// A total within half a tenth of the next unit (999.96 MB) shows in that unit (1.0 GB),
    /// not as "1,000.0 MB".
    private static let tenthRoundingMargin = 0.00005
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Duration {
    /// The duration in seconds, as a `Double`.
    var seconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}
