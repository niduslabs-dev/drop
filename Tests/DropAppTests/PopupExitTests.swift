import AppKit
import Testing

@testable import DropApp

/// The popup disappearing in place: while a closed popup fades it takes no clicks, the next
/// popup waits for the fade instead of sharing the corner, closing again during the fade
/// drops the waiting one, and the exit before an app opens leaves the frame where it is.
/// The update popup closes the same way, and still waits for an install popup's fade. Runs
/// real panels as a background test, so they order in behind every window and never take
/// focus.
@MainActor
@Suite(.serialized)
struct PopupExitTests {
    init() {
        _ = NSApplication.shared
        WindowPresence.isBackgroundTest = true
    }

    private func model(_ name: String) -> PanelModel {
        PanelModel(
            dmg: URL(filePath: "/tmp/\(name).dmg"), origin: .watched(folderName: "Downloads"), location: .applications,
            trashImage: false)
    }

    /// Polls the main actor until `condition` holds, or fails after `limit`.
    private func waitUntil(
        _ what: String, limit: Duration = .seconds(3), _ condition: () -> Bool
    ) async {
        let deadline = ContinuousClock.now + limit
        while !condition() {
            guard ContinuousClock.now < deadline else {
                Issue.record("Timed out waiting for \(what)")
                return
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private var exit: Duration { .seconds(Theme.Motion.popupExitDuration) }

    @Test func aPopupShownDuringTheExitWaitsForItThenShows() async {
        let panel = PanelWindowController()
        let first = model("first")
        panel.show(first)
        await waitUntil("the first popup") { panel.isVisible }
        #expect(panel.popupTakesClicks)

        let closedAt = ContinuousClock.now
        panel.close()
        #expect(!panel.isVisible)
        #expect(panel.isShowingModel, "the fade still holds the corner, so the update popup waits")
        #expect(!panel.popupTakesClicks, "clicks pass through the fading popup")

        let second = model("second")
        panel.show(second)
        #expect(panel.model === second)
        #expect(!panel.isVisible, "the second popup waits for the fade")

        // The fade's end hands the panel to the second popup. Its slide-in then waits for
        // SwiftUI's first size, which a test process (no running app, so no display cycle)
        // never delivers for a reused panel; `--demo close-next` shows it arriving.
        await waitUntil("the fade to end") { panel.popupTakesClicks }
        #expect(ContinuousClock.now - closedAt >= exit * 0.8)
        #expect(panel.model === second)
        #expect(panel.isShowingModel)
        panel.close()
        #expect(panel.model == nil)
    }

    @Test func closingAgainDuringTheExitDropsTheWaitingPopup() async {
        let panel = PanelWindowController()
        panel.show(model("first"))
        await waitUntil("the first popup") { panel.isVisible }
        panel.close()
        panel.show(model("second"))
        panel.close()
        #expect(panel.model == nil)
        await waitUntil("the exit to end") { !panel.isShowingModel }
        try? await Task.sleep(for: exit)
        #expect(!panel.isVisible)
        #expect(panel.model == nil)
    }

    @Test func theExitBeforeAnAppOpensHidesInPlaceAndComesBack() async {
        let panel = PanelWindowController()
        panel.show(model("first"))
        await waitUntil("the first popup") { panel.isVisible }
        let frame = panel.frame
        #expect(await panel.hideForOpen())
        #expect(!panel.isVisible)
        #expect(panel.frame == frame, "it fades where it is; the frame doesn't move")
        panel.restoreHidden()
        await waitUntil("the popup back") { panel.isVisible }
        #expect(panel.popupTakesClicks)
        panel.close()
        await waitUntil("the exit to end") { !panel.isShowingModel }
    }

    // MARK: Update popup

    private let update = AvailableUpdate(version: "1.1", size: 4_000_000, notes: ["One"], releaseNotesURL: nil)

    /// The update popup as `AppDelegate` wires it: it refreshes when the install panel shows
    /// or closes. Wants the popup for a ready update.
    private func updatePopup(_ panel: PanelWindowController) -> (UpdatePopupController, UpdateModel) {
        let updates = UpdateModel(currentVersion: "1.0", isEnabled: true)
        updates.requestCheck = {}
        let popup = UpdatePopupController(model: updates, installPanel: panel)
        panel.onVisibilityChange = { popup.refresh() }
        updates.demo(.ready(update, afterLater: false), popup: true)
        popup.refresh()
        return (popup, updates)
    }

    @Test func laterFadesTheUpdatePopupInPlace() async {
        let panel = PanelWindowController()
        let (popup, updates) = updatePopup(panel)
        await waitUntil("the update popup") { popup.isVisible }
        #expect(popup.takesClicks)

        let closedAt = ContinuousClock.now
        updates.perform(.later, from: .popup)
        popup.refresh()
        #expect(popup.isClosing, "it fades where it is instead of vanishing")
        #expect(!popup.isVisible)
        #expect(!popup.takesClicks, "clicks pass through the fading popup")

        await waitUntil("the fade to end") { !popup.isClosing }
        #expect(ContinuousClock.now - closedAt >= exit * 0.8)
        #expect(popup.takesClicks)
        #expect(!popup.isVisible)
    }

    @Test func anInstallPopupClosesTheUpdatePopupWithTheSameExit() async {
        let panel = PanelWindowController()
        let (popup, _) = updatePopup(panel)
        await waitUntil("the update popup") { popup.isVisible }

        panel.show(model("download"))
        #expect(popup.isClosing)
        #expect(!popup.takesClicks)
        await waitUntil("the update popup's fade to end") { !popup.isClosing }
        #expect(!popup.isVisible, "it stays away while the install popup is up")
        panel.close()
        await waitUntil("the install popup's exit to end") { !panel.isShowingModel }
    }

    @Test func theUpdatePopupWaitsForAnInstallPopupsFade() async {
        let panel = PanelWindowController()
        panel.show(model("download"))
        await waitUntil("the install popup") { panel.isVisible }
        let (popup, _) = updatePopup(panel)
        #expect(!popup.isVisible, "an install popup wins the corner")

        panel.close()
        #expect(panel.isShowingModel)
        popup.refresh()
        #expect(!popup.isVisible, "it waits for the install popup's fade")
        await waitUntil("the install popup's fade to end") { !panel.isShowingModel }
        await waitUntil("the update popup") { popup.isVisible }
    }

    @Test func wantedAgainDuringItsFadeItWaitsForTheEnd() async {
        let panel = PanelWindowController()
        let (popup, updates) = updatePopup(panel)
        await waitUntil("the update popup") { popup.isVisible }
        updates.perform(.later, from: .popup)
        popup.refresh()
        #expect(popup.isClosing)

        updates.demo(.ready(update, afterLater: false), popup: true)
        popup.refresh()
        #expect(popup.isClosing, "a refresh during the fade doesn't cut it short")
        #expect(!popup.isVisible)
        await waitUntil("the fade to end") { !popup.isClosing }
        // The fade's end presents it again; its slide-in then waits for SwiftUI's first
        // size, which a test process never delivers for a reused panel (see above).
        #expect(popup.takesClicks)
    }
}
