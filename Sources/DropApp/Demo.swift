#if DEBUG
    import AppKit
    import DiskImage
    import Downloads
    import Installer
    import Onboarding
    import SwiftUI
    import Verifier

    /// `--demo <state>`: shows one board with the boards' sample data (Linea, Tinkerpad,
    /// Vaultr, Ledgerly), no real DMG, so every state can be screenshotted. Debug builds
    /// only. Prints `DEMO_WINDOW <id>` for `screencapture -l`.
    ///
    /// States: reading, main, preparing, waiting, installing, done, update, update-running,
    /// warning, unsigned, refused, pkg, case, wontattach, licence, licence-one, password,
    /// password-wrong, settings,
    /// settings-mid and settings-bottom (the page scrolled there), settings-reopen
    /// (closed and opened again), done-long (a
    /// 30-character app name), window (the install window an opened image gets) and its
    /// states window-licence, window-licence-one, window-installing, window-done,
    /// window-warning, window-refused and window-update, and onboarding
    /// pages onboarding-1 to onboarding-5 and onboarding-2-denied (fakes, so no request
    /// reaches macOS; closing the window quits). `select-settings` opens Settings' Install
    /// apps to menu, plain, with `-hover` (the pointer's highlight on the second row) or
    /// `-key` (Down pressed once); it also prints `DEMO_MENU <id>` and both frames for
    /// measuring. Ready on arrival (each also as `window-…`): `arriving` (the fast read's
    /// signer and a stapled ticket while staging), `checking-apple` (no answer after the
    /// delay), `apple-offline` (the grey line), `apple-no-ticket` (Apple's "no ticket": the amber row
    /// while staging), `early-install` (Install pressed during the
    /// check), `arriving-update` (Same developer from the fast read), and `late-warning` and
    /// `late-refused`, which show `arriving` or `early-install`, then blur-swap to the warning
    /// or damaged board when the full check disagrees (`DEMO_STEP late`), and report after. `open-after` (the popup) and
    /// `window-open-after` play ready, working, done, then the close before the app opens
    /// ("Open the app when it's installed"), with an opener that opens nothing; `-fail`
    /// makes it fail, so Installed comes back. They print `DEMO_STEP <name> <frame> visible|hidden`
    /// at each step. `update-flow` and `window-update-flow` play Quit and Update as one
    /// press through the real `QuitThenInstall`, with a stand-in app that quits after a
    /// moment (`-timeout`: never, with a short timeout) and a stand-in install. `self-newer`,
    /// `self-same` and their `window-` forms show Drop's own disk image (1.0.1 and 1.0.0
    /// against a running 1.0.0); `done-update` is the Update board at done, after a quit.
    /// `size-lands` and `window-size-lands` show the version line gaining the size.
    /// `close` closes the popup as Done does, so its exit can be recorded; `close-next`
    /// also shows a second popup halfway through that exit. Both print `DEMO_STEP` lines.
    /// `update-close` closes Drop's update popup as Later does; `update-close-install` has a
    /// download's popup take the corner from it instead.
    /// `roll-soak` plays the popup's number rolls over and over for a memory soak.
    @MainActor
    enum Demo {
        static let states =
            [
                "reading", "main", "identified", "preparing", "waiting", "installing", "done", "update",
                "update-running",
                "warning",
                "unsigned", "refused", "pkg", "case", "wontattach", "licence", "licence-one", "password",
                "password-wrong",
                "progress-30", "progress-62", "settings", "settings-mid",
                "settings-bottom", "settings-reopen", "done-long", "window", "window-licence",
                "window-licence-one",
                "window-installing", "window-progress-30", "window-progress-62", "window-done", "window-warning",
                "window-refused", "window-update", "onboarding-1",
                "onboarding-2", "onboarding-2-denied", "onboarding-3",
                "onboarding-4", "onboarding-5", "select-settings", "select-settings-hover", "select-settings-key",
                "arriving", "checking-apple", "apple-offline", "apple-no-ticket", "early-install", "arriving-update",
                "late-warning",
                "late-refused", "window-arriving", "window-checking-apple", "window-apple-offline",
                "window-apple-no-ticket",
                "window-early-install", "window-arriving-update", "window-late-warning", "window-late-refused",
                "update-ready",
                "update-available", "update-ready-plain", "settings-update", "settings-update-idle",
                "settings-update-bottom", "settings-update-idle-bottom", "open-after", "open-after-fail",
                "window-open-after", "window-open-after-fail", "update-flow", "update-flow-timeout",
                "window-update-flow", "window-update-flow-timeout", "self-newer", "self-same", "window-self-newer",
                "window-self-same", "done-update", "size-lands", "window-size-lands", "roll-soak",
                "row-downloading-roll", "notes", "notes-idle", "notes-empty", "close", "close-next",
                "update-close", "update-close-install", "multiple", "noapp",
            ] + rowStates.map { "row-\($0)" } + downloadStates.flatMap { [$0.name, "window-\($0.name)"] }

        /// Zip and Safari states (the zip-and-app board): what arrived, and the state it
        /// borrows. Safari's have no window in the app; the forms exist for checks only.
        private static let downloadStates: [(name: String, file: String, state: String)] = [
            ("zip-reading", "Linea-2.4.1.zip", "reading"), ("zip-found", "Linea-2.4.1.zip", "arriving"),
            ("zip-done", "Linea-2.4.1.zip", "done"), ("zip-pkg", "Vaultr-Setup.zip", "pkg"),
            ("zip-two-apps", "Vaultr-Suite.zip", "two-apps"), ("zip-app-pkg", "Vaultr-2.0.zip", "app-pkg"),
            ("zip-locked", "Vaultr-Pro.zip", "locked"), ("zip-no-app", "Photos.zip", "noapp"),
            ("safari-app", "Linea.app", "arriving"),
            ("safari-folder", "Linea-2.4.1", "arriving"), ("safari-done", "Linea.app", "done"),
            ("safari-reading", "Linea.app", "reading"), ("safari-app-pkg", "Linea-2.4.1", "app-pkg"),
            ("zip-unreadable", "Linea-2.4.1.zip", "unreadable"), ("zip-failed", "Linea-2.4.1.zip", "failed"),
            ("safari-failed", "Linea.app", "failed"), ("zip-unwritable", "Linea-2.4.1.zip", "unwritable"),
            ("safari-unwritable", "Linea.app", "unwritable"), ("zip-case", "Vaultr-2.0.zip", "case"),
        ]

        private static func download(_ name: String) -> Download {
            let url = URL(filePath: "/Users/Shared/Downloads/\(name)")
            if name.hasSuffix(".zip") { return .zip(url) }
            if name.hasSuffix(".app") { return .app(AppDownload(item: .app(url))) }
            if name.hasSuffix(".dmg") { return .diskImage(url) }
            return .app(AppDownload(item: .folder(url, app: url.appending(path: "Linea.app"))))
        }

        private static let lineaBlue = Color(red: 0x2F / 255, green: 0x6F / 255, blue: 0xEB / 255)
        private static let tinkerPurple = Color(red: 0x8E / 255, green: 0x5B / 255, blue: 0xD8 / 255)
        private static let megabyte: UInt64 = 1_000_000

        private static var linea: AppSummary {
            AppSummary(
                bundleName: "Linea.app", name: "Linea", version: "2.4.1", bundleIdentifier: "com.example.linea",
                size: 84 * megabyte, signer: "Linea Software Ltd", teamID: "ABCDE12345", isNotarized: true)
        }

        static func run(_ state: String, app: AppDelegate) {
            // Before the `update-` states, which are Drop's own update popup.
            if state.contains("update-flow") {
                runUpdateFlow(state, app: app)
                return
            }
            if state.hasPrefix("update-close") {
                runUpdateClose(install: state == "update-close-install", app: app)
                return
            }
            if state.hasPrefix("select-") {
                runSelect(state, app: app)
                return
            }
            if state.hasPrefix("onboarding-") {
                runOnboarding(state, app: app)
                return
            }
            if state.hasPrefix("update-") || state.hasPrefix("settings-update") || state.hasPrefix("row-")
                || state.hasPrefix("notes")
            {
                runUpdate(state, app: app)
                return
            }
            if state.contains("open-after") {
                runOpenAfter(state, app: app)
                return
            }
            if state == "close" || state == "close-next" {
                runClose(next: state == "close-next", app: app)
                return
            }
            if state.hasSuffix("size-lands") {
                runSizeLands(state, app: app)
                return
            }
            if state.hasSuffix("late-warning") || state.hasSuffix("late-refused") {
                runLateFailure(state, app: app)
                return
            }
            if state == "roll-soak" {
                runRollSoak(app: app)
                return
            }
            if state.hasPrefix("settings") {
                app.settings.show()
                let scroll: SettingsWindowController.DemoScroll? =
                    switch state {
                    case "settings-mid": .middle
                    case "settings-bottom": .bottom
                    default: nil
                    }
                if scroll != nil || state == "settings-reopen" {
                    Task {
                        try? await Task.sleep(for: settle)
                        if let scroll { app.settings.demoScroll(scroll) } else { app.settings.demoReopen() }
                        try? await Task.sleep(for: redraw)
                        print("DEMO_TITLEBAR \(app.settings.titleBarHeight)")
                        report(app.settings.windowNumber ?? 0)
                    }
                    return
                }
                print("DEMO_TITLEBAR \(app.settings.titleBarHeight)")
                report(app.settings.windowNumber ?? 0)
                return
            }
            let model = makeModel(state)
            model.send = { action in
                if action == .checkForUpdates { UpdateCheck.live(app.updates) { app.settings.showAtUpdates() }.run() }
                if [.close, .notNow, .checkForUpdates].contains(action) { NSApp.terminate(nil) }
            }
            Task {
                app.panel.show(model)
                // Report once the slide-in and the content's blur have settled.
                try? await Task.sleep(for: settle)
                report(app.panel.windowNumber)
            }
        }

        /// The Updates board's sample: 1.0 to 1.1, 4 MB, three notes, checked today at 09:12.
        private static let sampleUpdate = AvailableUpdate(
            version: "1.1", size: 4 * megabyte,
            notes: [
                "Faster popups for big disk images", "Install to remembers your choice", "Fixes for licence screens",
            ],
            releaseNotesURL: URL(string: "https://github.com/niduslabs-dev/drop/releases"))

        /// The UpdatesInRow board's example update: 1.0.6, over an installed 1.0.5 (build the
        /// demo copy with `VERSION=1.0.5`).
        private static let rowUpdate = AvailableUpdate(
            version: "1.0.6", size: 4 * megabyte,
            notes: ["Settings shows an update in the version row", "What's new opens from Settings"],
            releaseNotesURL: URL(string: "https://github.com/niduslabs-dev/drop/releases/tag/v1.0.6"))

        /// The version row's states (UpdatesInRow board), Settings scrolled to the Drop group.
        static let rowStates = [
            "idle", "notchecked", "checking", "uptodate", "available", "downloading", "nosize", "preparing", "ready",
            "later", "laterfail", "installing", "failed", "dlfailed", "verifyfailed", "disabled", "updated",
        ]

        /// Update surfaces with a sample on the app's model (Sparkle never runs):
        /// `update-ready` and `update-available` (automatic installs off) are the popup,
        /// `update-ready-plain` the popup without notes; `settings-update` is Settings with an
        /// update ready, `settings-update-idle` with nothing pending (a `-bottom` suffix scrolls
        /// to the Drop group); `row-<state>` is each version row state (`rowStates`), scrolled to
        /// the Drop group; `row-downloading-roll` counts the percentage up; `notes`,
        /// `notes-idle` and `notes-empty` open What's new from Ready, Idle and with no notes
        /// (it prints the sheet's window).
        private static func runUpdate(_ state: String, app: AppDelegate) {
            let model = app.updates
            model.isEnabled = true
            var morning = Calendar.current.dateComponents([.year, .month, .day], from: .now)
            morning.hour = 9
            morning.minute = 12
            model.lastChecked = Calendar.current.date(from: morning)
            model.requestCheck = {}
            let row = state.hasPrefix("row-") ? String(state.dropFirst(4)) : nil
            switch row ?? state {
            case "update-available":
                model.automatic = false
                model.demo(.available(sampleUpdate), popup: true)
            case "update-ready-plain":
                let plain = AvailableUpdate(version: "1.1", size: 4 * megabyte, notes: [], releaseNotesURL: nil)
                model.demo(.ready(plain, afterLater: false), popup: true)
            case "update-ready": model.demo(.ready(sampleUpdate, afterLater: false), popup: true)
            case "settings-update", "settings-update-bottom", "ready", "notes":
                model.demo(.ready(rowUpdate, afterLater: false), popup: false)
            case "notchecked":
                model.lastChecked = nil
                model.demo(.idle, popup: false)
            case "checking": model.demo(.checking, popup: false)
            case "uptodate":
                model.lastChecked = .now
                model.demo(.idle, popup: false)
            case "available":
                model.automatic = false
                model.demo(.available(rowUpdate), popup: false)
            case "downloading", "downloading-roll": model.demo(.downloading(rowUpdate, fraction: 0.42), popup: false)
            case "nosize": model.demo(.downloading(rowUpdate, fraction: nil), popup: false)
            case "preparing": model.demo(.preparing(rowUpdate), popup: false)
            case "later": model.demo(.ready(rowUpdate, afterLater: true), popup: false)
            case "laterfail": model.demo(.failed(.restart(rowUpdate)), popup: false)
            case "installing": model.demo(.installing(rowUpdate), popup: false)
            case "failed": model.demo(.failed(.check), popup: false)
            case "dlfailed": model.demo(.failed(.download(rowUpdate)), popup: false)
            case "verifyfailed": model.demo(.failed(.verify(rowUpdate)), popup: false)
            case "disabled":
                model.isEnabled = false
                model.demo(.idle, popup: false)
            case "updated":
                model.justUpdated = true
                model.demo(.idle, popup: false)
            case "notes-empty":
                model.bundledNotes = []
                model.demo(.idle, popup: false)
            default: model.demo(.idle, popup: false)
            }
            let opensNotes = state.hasPrefix("notes")
            Task {
                if state.hasPrefix("settings") || row != nil || opensNotes {
                    app.settings.demoOpensNotes = opensNotes
                    app.settings.show()
                    if state.hasSuffix("-bottom") || row != nil || opensNotes {
                        try? await Task.sleep(for: settle)
                        app.settings.demoScroll(.bottom)
                    }
                    try? await Task.sleep(for: redraw)
                    if opensNotes {
                        try? await Task.sleep(for: settle)
                        report(app.settings.sheetWindowNumber ?? 0)
                    } else {
                        report(app.settings.windowNumber ?? 0)
                    }
                    if row == "downloading-roll" { await rollPercent(model) }
                } else {
                    app.updatePopup.refresh()
                    try? await Task.sleep(for: settle)
                    report(app.updatePopup.windowNumber)
                }
            }
        }

        /// Counts the row's percentage up from 42, one step per `rollStep`, so a recording
        /// shows the roll.
        private static func rollPercent(_ model: UpdateModel) async {
            for percent in 43...100 {
                try? await Task.sleep(for: rollStep)
                model.demo(.downloading(rowUpdate, fraction: Double(percent) / 100), popup: false)
            }
            model.demo(.preparing(rowUpdate), popup: false)
        }

        private static let rollStep: Duration = .milliseconds(250)

        /// The full check landing after the fast read looked fine: the surface shows the
        /// arriving state (or Install pressed early), then blur-swaps to the warning or
        /// damaged board. Reports the window once the swap has settled.
        private static func runLateFailure(_ state: String, app: AppDelegate) {
            let opened = state.hasPrefix("window")
            let refused = state.hasSuffix("refused")
            let prefix = opened ? "window-" : ""
            let model = makeModel(prefix + (refused ? "early-install" : "arriving"))
            model.send = { action in
                if [.close, .notNow].contains(action) { NSApp.terminate(nil) }
            }
            Task {
                app.panel.show(model)
                try? await Task.sleep(for: settle)
                guard var summary = model.summary else { return }
                summary.isSignatureChecked = true
                summary.isNotarized = false
                summary.notarization = .notFound
                model.state =
                    refused
                    ? .refused(
                        summary,
                        .damaged(
                            reason: "The signer read from the disk image isn't the staged copy's.", status: -67_061,
                            path: nil))
                    : .warning(summary, .notNotarized)
                print("DEMO_STEP late")
                fflush(stdout)
                try? await Task.sleep(for: settle)
                report(app.panel.windowNumber)
            }
        }

        /// Opens Settings' Install apps to select through `SelectDemo`, never a click.
        private static func runSelect(_ state: String, app: AppDelegate) {
            let parts = state.split(separator: "-").map(String.init)
            let mode = parts.count > 2 ? parts[2] : ""
            let label = "Install apps to"
            app.settings.show()
            let window = { app.settings.windowNumber ?? 0 }
            Task {
                try? await Task.sleep(for: settle)
                guard let menu = SelectDemo.openers[label]?(mode == "key") else {
                    print("DEMO_ERROR no select named \(label)")
                    report(window())
                    return
                }
                switch mode {
                case "hover": menu.hover(1)
                case "key": menu.handle(.down)
                default: break
                }
                try? await Task.sleep(for: redraw)
                let frame = { (rect: NSRect) in "\(rect.minX) \(rect.minY) \(rect.width) \(rect.height)" }
                print("DEMO_SELECT_FRAME \(frame(menu.selectFrame))")
                print("DEMO_MENU_FRAME \(frame(menu.menuFrame))")
                print("DEMO_MENU \(menu.windowNumber)")
                report(window())
            }
        }

        /// An onboarding page on its own defaults domain with fakes for every request.
        private static func runOnboarding(_ state: String, app: AppDelegate) {
            let parts = state.split(separator: "-")
            guard parts.count >= 2, let number = Int(parts[1]), let page = OnboardingPage(rawValue: number) else {
                return
            }
            let defaults = UserDefaults(suiteName: demoSuite) ?? .standard
            OnboardingCoordinator.reset(in: defaults)
            let coordinator = OnboardingCoordinator(
                defaults: defaults, folderAccess: DeniedFolderAccess(), defaultHandler: TestDefaultHandler(),
                loginItem: TestLoginItem())
            coordinator.onEnd = { NSApp.terminate(nil) }
            app.showOnboarding(coordinator)
            Task {
                if state.hasSuffix("-denied") {
                    coordinator.preview(.downloads)
                    await coordinator.allowFolder(URL(filePath: "/Users/Shared/Downloads"))
                } else {
                    coordinator.preview(page)
                }
                try? await Task.sleep(for: settle)
                report(app.onboardingWindow?.windowNumber ?? 0)
            }
        }

        /// The whole install on one surface, through the real `AfterInstall` and the real
        /// exit, with a stand-in opener: ready, working at 30% and 62%, done, the hold, the
        /// close. Quits when it's over.
        private static func runOpenAfter(_ state: String, app: AppDelegate) {
            let fails = state.hasSuffix("-fail")
            let model = makeModel(state.hasPrefix("window") ? "window" : "main")
            let total = 84 * megabyte
            func step(_ name: String) {
                let frame = app.panel.frame
                let shown = app.panel.isVisible ? "visible" : "hidden"
                print("DEMO_STEP \(name) \(frame.minX) \(frame.minY) \(frame.width) \(frame.height) \(shown)")
                fflush(stdout)
            }
            Task {
                app.panel.show(model)
                try? await Task.sleep(for: settle)
                report(app.panel.windowNumber)
                step("ready")
                try? await Task.sleep(for: openAfterLead)
                for percent: UInt64 in [30, 62] {
                    model.state = .installing(
                        linea, InstallProgress(bytesDone: total * percent / 100, bytesTotal: total))
                    step("working-\(percent)")
                    try? await Task.sleep(for: openAfterBeat)
                }
                model.state = .installed(URL(filePath: "/Applications/Linea.app"))
                step("done")
                let flow = AfterInstall(
                    hold: { try? await Task.sleep(for: Theme.Motion.installedHold) },
                    hideSurface: {
                        step("closing")
                        return await app.panel.hideForOpen()
                    },
                    restoreSurface: { app.panel.restoreHidden() },
                    open: { _ in
                        step("open")
                        return !fails
                    })
                let outcome = await flow.run(.closeThenOpen, app: URL(filePath: "/Applications/Linea.app"))
                step(outcome == .closed ? "closed" : "restored")
                try? await Task.sleep(for: openAfterLead)
                step("end")
                NSApp.terminate(nil)
            }
        }

        /// The popup closing as Done closes it, after `openAfterLead` so a recorder can
        /// start on the reported window. With `next`, a second download's popup (Tinkerpad's
        /// warning) is shown halfway through the exit, as the queue would show it; it
        /// appears when the exit ends, in the same panel. Quits when it's over.
        private static func runClose(next: Bool, app: AppDelegate) {
            let model = makeModel("main")
            func step(_ name: String) {
                let shown = app.panel.isVisible ? "visible" : "hidden"
                print("DEMO_STEP \(name) \(shown) \(CACurrentMediaTime())")
                fflush(stdout)
            }
            Task {
                app.panel.show(model)
                try? await Task.sleep(for: settle)
                report(app.panel.windowNumber)
                try? await Task.sleep(for: openAfterLead)
                step("closing")
                app.panel.close()
                if next {
                    try? await Task.sleep(for: .seconds(Theme.Motion.popupExitDuration / 2))
                    app.panel.show(makeModel("warning"))
                    step("next-shown")
                }
                try? await Task.sleep(for: openAfterLead)
                step("end")
                NSApp.terminate(nil)
            }
        }

        /// Drop's update popup closing as Later closes it, after `openAfterLead` so a recorder
        /// can start on the reported window. With `install`, a download's popup (Linea) shows
        /// instead, which closes the update popup as it slides in. Quits when it's over.
        private static func runUpdateClose(install: Bool, app: AppDelegate) {
            let model = app.updates
            model.isEnabled = true
            model.requestCheck = {}
            model.demo(.ready(sampleUpdate, afterLater: false), popup: true)
            func step(_ name: String) {
                let shown = app.updatePopup.isVisible ? "visible" : "hidden"
                print("DEMO_STEP \(name) \(shown) \(CACurrentMediaTime())")
                fflush(stdout)
            }
            Task {
                app.updatePopup.refresh()
                try? await Task.sleep(for: settle)
                report(app.updatePopup.windowNumber)
                try? await Task.sleep(for: openAfterLead)
                step("closing")
                if install {
                    app.panel.show(makeModel("main"))
                } else {
                    model.perform(.later, from: .popup)
                }
                try? await Task.sleep(for: openAfterLead)
                step("end")
                NSApp.terminate(nil)
            }
        }

        /// The size walk landing: the version line shows the version alone, then gains the
        /// size, so the roll can be captured in motion. Quits when it's over.
        private static func runSizeLands(_ state: String, app: AppDelegate) {
            let model = makeModel(state.hasPrefix("window") ? "window-identified" : "identified")
            Task {
                app.panel.show(model)
                try? await Task.sleep(for: settle)
                report(app.panel.windowNumber)
                try? await Task.sleep(for: openAfterLead)
                model.state = .ready(linea)
                print("DEMO_STEP size")
                fflush(stdout)
                try? await Task.sleep(for: openAfterLead)
                NSApp.terminate(nil)
            }
        }

        /// Every number roll the popup has, `rollSoakCycles` times, for `mem-soak.sh`'s roll
        /// soak: each cycle shows a fresh popup, lands the size, counts "Copying files · N of
        /// 84 MB" and "Installing… N%" up to the progress ceiling, shows Installed and closes.
        /// Prints `DEMO_STEP soak-<n>` after each cycle and `DEMO_STEP soaked` at the end,
        /// then stays open for the measurement.
        private static func runRollSoak(app: AppDelegate) {
            let total = 84 * megabyte
            let ceiling = UInt64(Theme.Motion.progressCeiling * 100)
            Task {
                for cycle in 1...rollSoakCycles {
                    let model = makeModel("identified")
                    app.panel.show(model)
                    try? await Task.sleep(for: rollSoakBeat)
                    model.state = .ready(linea)
                    try? await Task.sleep(for: rollSoakBeat)
                    for percent in stride(from: rollSoakStep, through: ceiling, by: Int(rollSoakStep)) {
                        model.state = .installing(
                            linea, InstallProgress(bytesDone: total * percent / 100, bytesTotal: total))
                        try? await Task.sleep(for: rollSoakTick)
                    }
                    model.state = .installed(URL(filePath: "/Applications/Linea.app"))
                    try? await Task.sleep(for: rollSoakBeat)
                    app.panel.close()
                    print("DEMO_STEP soak-\(cycle)")
                    fflush(stdout)
                }
                print("DEMO_STEP soaked")
                fflush(stdout)
            }
        }

        /// Quit and Update from one press: the prompt, "Quitting …" while a stand-in app
        /// takes a moment to go, "Updating … N%", then Installed. Quits when it's over.
        private static func runUpdateFlow(_ state: String, app: AppDelegate) {
            let quits = !state.hasSuffix("-timeout")
            let model = makeModel(state.hasPrefix("window") ? "window-update-running" : "update-running")
            guard let summary = model.summary else { return }
            let total = 84 * megabyte
            func step(_ name: String) {
                let frame = app.panel.frame
                print("DEMO_STEP \(name) \(frame.minX) \(frame.minY) \(frame.width) \(frame.height) visible")
                fflush(stdout)
            }
            var gone = false
            let running = RunningApp(
                isTerminated: { gone },
                requestQuit: { true },
                terminations: {
                    AsyncStream { continuation in
                        guard quits else { return }
                        Task {
                            try? await Task.sleep(for: updateFlowQuit)
                            gone = true
                            continuation.yield()
                        }
                    }
                })
            let sequence = QuitThenInstall(
                running: running, timeout: updateFlowQuit * 2, isCurrent: { true },
                show: { shown in
                    switch shown {
                    case .quitting:
                        model.isQuitting = true
                        step("quitting")
                    case .installing:
                        model.isQuitting = false
                        model.reopenAfterInstall = true
                        model.appIsRunning = false
                    case .quitFailed:
                        model.isQuitting = false
                        model.quitFailed = true
                        step("quit-failed")
                    }
                },
                install: {
                    for percent: UInt64 in [30, 62] {
                        model.state = .installing(
                            summary, InstallProgress(bytesDone: total * percent / 100, bytesTotal: total))
                        step("updating-\(percent)")
                        try? await Task.sleep(for: openAfterBeat)
                    }
                    model.state = .installing(summary, InstallProgress(bytesDone: total, bytesTotal: total))
                    step("swapping")
                    try? await Task.sleep(for: openAfterBeat)
                    model.state = .installed(URL(filePath: "/Applications/Linea.app"))
                    step("done")
                })
            Task {
                app.panel.show(model)
                try? await Task.sleep(for: settle)
                report(app.panel.windowNumber)
                step("ready")
                try? await Task.sleep(for: openAfterLead)
                _ = await sequence.run()
                try? await Task.sleep(for: openAfterLead)
                step("end")
                NSApp.terminate(nil)
            }
        }

        /// How long the update flow's stand-in app takes to quit.
        private static let updateFlowQuit: Duration = .milliseconds(1400)

        /// Time for a capture loop to start before the sequence moves, and to see its end.
        private static let openAfterLead: Duration = .milliseconds(1500)
        /// How long each working step of the open-after sequence stays up.
        private static let openAfterBeat: Duration = .milliseconds(700)

        /// The roll soak: cycles (one per DMG of the main soak), the percent step between
        /// progress ticks, the time each tick stays up (one roll, finished), and the pause
        /// around the size landing and Installed.
        private static let rollSoakCycles = 12
        private static let rollSoakStep: UInt64 = 3
        private static let rollSoakTick: Duration = .milliseconds(500)
        private static let rollSoakBeat: Duration = .milliseconds(1200)

        /// Long enough for the popup's spring and the staged reveals to finish.
        private static let settle: Duration = .milliseconds(2600)

        /// Long enough for a scrolled or reopened window to draw before it's captured.
        private static let redraw: Duration = .milliseconds(400)

        /// Demo onboarding never reads or writes the test domain's state.
        private static let demoSuite = "dev.niduslabs.drop.demo"

        private static func report(_ window: Int) {
            print("DEMO_WINDOW \(window)")
            fflush(stdout)
        }

        static func makeModel(_ requested: String) -> PanelModel {
            let opened = requested.hasPrefix("window")
            let asked = opened ? String(requested.dropFirst("window-".count)) : requested
            let other = downloadStates.first { $0.name == asked }
            let state = other?.state ?? asked
            var image: String
            switch state {
            case "warning", "unsigned": image = "Tinkerpad-0.9.dmg"
            case "self-newer": image = "Drop-1.0.1.dmg"
            case "self-same": image = "Drop-1.0.0.dmg"
            case "pkg", "case", "wontattach": image = "Vaultr-Setup.dmg"
            case "password", "password-wrong": image = "Ledgerly-Pro.dmg"
            default: image = "Linea-2.4.1.dmg"
            }
            image = other?.file ?? image
            let model = PanelModel(
                download: download(image),
                origin: opened ? .opened : .watched(folderName: "Downloads"), location: .applications,
                trashImage: true)
            model.iconOverride = .tile(lineaBlue, symbol: "line.diagonal")
            var linea = linea
            switch state {
            case "reading":
                model.iconOverride = nil
            case "identified":
                var early = linea
                early.size = nil
                early.signer = nil
                early.isNotarized = false
                model.state = .identified(early)
            case "preparing":
                var early = linea
                early.signer = nil
                early.isNotarized = false
                model.state = .preparing(early, InstallProgress(bytesDone: 30 * megabyte, bytesTotal: 84 * megabyte))
            case "waiting":
                model.state = .waitingToPrepare(linea)
            case "arriving", "checking-apple", "apple-offline", "apple-no-ticket", "early-install", "arriving-update":
                // The fast read's answer while staging runs: signed, and notarization from a
                // stapled ticket, still asking Apple, Apple unreachable, or Apple's "no ticket".
                var early = linea
                early.isNotarized = state == "arriving" || state == "early-install" || state == "arriving-update"
                early.notarization =
                    switch state {
                    case "checking-apple": .asking(attempt: 1)
                    case "apple-offline": .unreachable
                    case "apple-no-ticket": .notFound
                    default: .stapled
                    }
                if state == "arriving-update" {
                    early.update = .init(installedVersion: "2.3.0", developer: .same(teamID: "ABCDE12345"))
                }
                let progress = InstallProgress(bytesDone: 30 * megabyte, bytesTotal: 84 * megabyte)
                model.state = state == "early-install" ? .installing(early, progress) : .preparing(early, progress)
                if state == "checking-apple" { model.notarizationClock.set(.afterCheckingDelay) }
            case "installing":
                model.state = .installing(linea, InstallProgress(bytesDone: 44 * megabyte, bytesTotal: 84 * megabyte))
            case "progress-30", "progress-62":
                let percent: UInt64 = state == "progress-30" ? 30 : 62
                model.state = .installing(
                    linea, InstallProgress(bytesDone: 84 * megabyte * percent / 100, bytesTotal: 84 * megabyte))
            case "done-long":
                linea = AppSummary(
                    bundleName: "Extraordinarily Long App Name.app", name: "Extraordinarily Long App Name",
                    version: "12.10.3", bundleIdentifier: "com.example.long", size: 84 * megabyte)
                model.state = .ready(linea)
                model.state = .installed(URL(filePath: "/Applications/Extraordinarily Long App Name.app"))
                model.trashedImage = URL(filePath: "/Users/Shared/.Trash/\(image)")
            case "two-apps", "app-pkg", "locked":
                model.iconOverride = nil
                model.state = .cannotInstall(
                    state == "locked"
                        ? .locked
                        : state == "app-pkg"
                            ? .appAndPackage : .multipleApps(names: ["Vaultr Sync.app", "Vaultr.app"]))
            case "unreadable":
                model.iconOverride = nil
                model.state = .cannotInstall(.unreadable("damaged"))
            case "failed":
                model.iconOverride = nil
                model.state = .failed(.other("stopped"))
            case "unwritable":
                model.iconOverride = nil
                model.state = .failed(.extractor(.destinationNotWritable(path: "/Applications", errno: 13)))
            case "multiple":
                model.iconOverride = nil
                model.state = .cannotInstall(.multipleApps(names: ["Vaultr Sync.app", "Vaultr.app"]))
            case "noapp":
                model.iconOverride = nil
                model.state = .cannotInstall(.noApp)
            case "done":
                model.state = .ready(linea)
                model.state = .installed(URL(filePath: "/Applications/Linea.app"))
                model.trashedImage = URL(filePath: "/Users/Shared/.Trash/\(image)")
                model.installDuration = .milliseconds(1200)
            case "self-newer", "self-same":
                model.iconOverride = .image(NSApp.applicationIconImage)
                let version = state == "self-newer" ? "1.0.1" : "1.0.0"
                let drop = AppSummary(
                    bundleName: "Drop.app", name: "Drop", version: version,
                    bundleIdentifier: SelfImage.releaseIdentifier, size: nil, buildVersion: version)
                model.state = .identified(drop)
                model.selfImage = SelfImage.offer(
                    for: drop, running: SelfImage.Running(bundleIdentifier: nil, version: "1.0.0", build: "1.0.0"))
            case "done-update":
                linea.update = .init(installedVersion: "2.3.0", developer: .same(teamID: "ABCDE12345"))
                model.state = .ready(linea)
                model.reopenAfterInstall = true
                model.state = .installed(URL(filePath: "/Applications/Linea.app"))
            case "update", "update-running":
                linea.update = .init(installedVersion: "2.3.0", developer: .same(teamID: "ABCDE12345"))
                model.state = .ready(linea)
                model.appIsRunning = state == "update-running"
            case "warning", "unsigned":
                model.iconOverride = .tile(tinkerPurple, symbol: "doc.text")
                let tinkerpad = AppSummary(
                    bundleName: "Tinkerpad.app", name: "Tinkerpad", version: "0.9",
                    bundleIdentifier: "com.example.tinkerpad", size: 22 * megabyte, signer: "Tinker Labs")
                model.state = .warning(tinkerpad, state == "warning" ? .notNotarized : .unsigned)
            case "refused":
                model.state = .refused(
                    linea, .damaged(reason: "a sealed resource is missing", status: -67_054, path: nil))
            case "pkg":
                model.iconOverride = nil
                model.state = .cannotInstall(.packageOnly(names: ["Vaultr.pkg"]))
            case "case":
                model.iconOverride = nil
                model.state = .cannotInstall(
                    .nameCollision(paths: ["Vaultr.app/Contents/README", "Vaultr.app/Contents/readme"]))
            case "wontattach":
                model.iconOverride = nil
                model.state = .cannotInstall(.wontAttach("hdiutil: attach failed"))
            case "licence", "licence-one":
                model.state = .needsLicence(
                    licence(several: state == "licence"),
                    preview: AppPreview(name: "Linea", version: "2.4.1", size: 84 * megabyte, iconData: nil))
            case "password", "password-wrong":
                model.iconOverride = nil
                model.password = "hunter22"
                model.state = .needsPassword(attempt: state == "password" ? 1 : 2)
            default:
                model.state = .ready(linea)
            }
            return model
        }

        private static func licence(several: Bool) -> LicenceAgreement {
            let text = """
                Linea Software Licence Agreement

                Please read this licence carefully before installing Linea. By clicking Agree and Install you \
                accept its terms.

                1. Licence. Linea Software Ltd grants you a personal, non-exclusive licence to use Linea on any \
                Mac you own or control.

                2. Restrictions. You may not sell, rent or sublicense Linea, or remove its notices.

                3. No warranty. Linea is provided as is, without warranty of any kind.
                """
            let english = LicenceAgreement.Language(
                regionCode: 0, resourceID: 5000, isMultiByte: false,
                body: .plain(bytes: Array(text.utf8), text: text), buttons: ["English"])
            guard several else { return LicenceAgreement(defaultLanguageIndex: 0, languages: [english]) }
            let german = LicenceAgreement.Language(
                regionCode: 3, resourceID: 5001, isMultiByte: false,
                body: .plain(bytes: [], text: "Linea Softwarelizenzvertrag"), buttons: ["Deutsch"])
            let japanese = LicenceAgreement.Language(
                regionCode: 14, resourceID: 5002, isMultiByte: true,
                body: .plain(bytes: [], text: "Linea ソフトウェア使用許諾契約"), buttons: ["日本語"])
            return LicenceAgreement(defaultLanguageIndex: 0, languages: [english, german, japanese])
        }
    }
#endif
