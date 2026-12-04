import AppKit
import SwiftUI

/// The Updates board's popup: "Drop 1.1 is ready", the version step and size, up to three
/// release-note lines, Release notes, Later and Restart to Update (Download before an
/// update is downloaded, when automatic installs are off). The same card as the install
/// popup (`PanelCard`), in the same top-right panel.
struct UpdatePopupView: View {
    let model: UpdateModel

    var body: some View {
        PanelCard {
            HStack(spacing: Theme.Header.spacing) {
                DropIcon(size: Theme.Header.appIcon)
                (Text("Drop").font(Theme.Font.captionStrong).foregroundStyle(Theme.Colour.bodyText)
                    + Text(" \u{00B7} Update").foregroundStyle(Theme.Colour.secondaryText))
                    .lineLimit(1)
            }
            .font(Theme.Font.caption)
            .accessibilityElement(children: .combine)
            HStack(spacing: Theme.Icon.titleSpacing) {
                DropIcon(size: Theme.Icon.size)
                VStack(alignment: .leading, spacing: Theme.Update.titleSpacing) {
                    Text(model.popupTitle).font(Theme.Font.title).tracking(Theme.Font.titleTracking)
                        .accessibilityAddTraits(.isHeader)
                    VersionStep(model: model).font(Theme.Font.subtitle)
                }
            }
            if let notes = model.update?.notes, !notes.isEmpty {
                NotesCard(lines: Array(notes.prefix(ReleaseNotes.popupLimit)))
            }
            ButtonRow {
                if model.update?.releaseNotesURL != nil {
                    Button("Release notes") { model.openReleaseNotes() }.buttonStyle(.nidusLink())
                }
            } trailing: {
                Button("Later") { model.perform(.later, from: .popup) }.buttonStyle(.nidusSecondary)
                    .keyboardShortcut(.cancelAction)
                if case .available = model.phase {
                    Button("Download") { model.perform(.download, from: .popup) }.buttonStyle(.nidusPrimary)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Restart to update") { model.perform(.restart, from: .popup) }.buttonStyle(.nidusPrimary)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, Theme.Panel.buttonRowTopPadding)
        }
    }
}

/// "1.0 → 1.1 · 4 MB, downloaded", the new version in the body colour.
private struct VersionStep: View {
    let model: UpdateModel

    var body: some View {
        let new = model.update?.version ?? ""
        let size = model.sizeDetail.map { " \u{00B7} \($0)" } ?? ""
        (Text("\(model.currentVersion) \u{2192} ").foregroundStyle(Theme.Colour.secondaryText)
            + Text(new).fontWeight(.semibold).foregroundStyle(Theme.Colour.bodyText)
            + Text(size).foregroundStyle(Theme.Colour.secondaryText))
            .monospacedDigit()
            .lineLimit(1)
            .accessibilityLabel("\(model.currentVersion) to \(new)\(size)")
    }
}

/// The release-note lines as a bulleted list on the info fill.
private struct NotesCard: View {
    let lines: [String]

    var body: some View {
        InfoCard(spacing: Theme.Update.noteSpacing) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: Theme.Update.bulletGap) {
                    Text("\u{2022}").accessibilityHidden(true)
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .foregroundStyle(Theme.Colour.bodyText)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(lines.joined(separator: ". "))
    }
}

/// The update popup's window: the same non-activating `PopupPanel` as an install popup, at
/// the same top-right spot. An install popup or window wins: while one is up (or an install
/// popup is still fading out) the update popup waits, and comes back when it closes. It
/// slides in like an install popup and disappears in place like one, whatever closes it
/// (Restart to update, Download, Later, Esc, Settings opening, an install popup taking the
/// corner): the shared `PopupPanel.playExit`.
@MainActor
final class UpdatePopupController {
    private let model: UpdateModel
    private let installPanel: PanelWindowController
    private let popup = PopupPanel()
    private var hosting: NSHostingView<AnyView>?
    private var slide: FrameSlide?

    init(model: UpdateModel, installPanel: PanelWindowController) {
        self.model = model
        self.installPanel = installPanel
        popup.title = "Drop Update"
        popup.onCancel = { [weak self, weak model] in
            guard self?.isClosing == false else { return }
            model?.perform(.later, from: .popup)
        }
        observe()
    }

    var windowNumber: Int { popup.windowNumber }
    /// Shown, or waiting for its first size to slide in.
    private var isPresented = false
    private var entrancePending = false
    /// Closed and still fading out. It stays on screen until the fade ends, and a refresh
    /// meanwhile waits for that end, so it never comes back over its own fade.
    private(set) var isClosing = false
    /// On screen and not on its way out.
    var isVisible: Bool { popup.isVisible && !isClosing }
    /// Takes clicks: false from the first frame of its exit until it shows again.
    var takesClicks: Bool { popup.takesClicks }

    /// Shows or hides the popup to match the model and the install panel.
    func refresh() {
        guard !isClosing else { return }
        let shows = model.wantsPopup && model.update != nil && !installPanel.isShowingModel
        if shows, !isPresented {
            present()
        } else if !shows, isPresented {
            close()
        }
    }

    /// Plays the exit when the popup is on screen, or hides it at once while it still
    /// waits for its first size, then drops the views and refreshes, in case it's wanted
    /// again by then.
    private func close() {
        isPresented = false
        entrancePending = false
        slide?.stop()
        slide = nil
        guard popup.isVisible else {
            finishClose()
            return
        }
        isClosing = true
        popup.playExit { [weak self] in
            guard let self else { return }
            self.isClosing = false
            self.finishClose()
            self.refresh()
        }
    }

    private func finishClose() {
        popup.orderOut(nil)
        popup.clearExit()
        // Drop the views, so their tasks and timers stop while nothing is shown.
        hosting?.rootView = AnyView(EmptyView())
    }

    private func observe() {
        withObservationTracking {
            _ = model.wantsPopup
            _ = model.phase
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.refresh()
                self?.observe()
            }
        }
    }

    /// Hosts the popup view; the entrance waits for SwiftUI's first size, as the install
    /// popup's does (`fittingSize` is zero until the content has laid out).
    private func present() {
        isPresented = true
        entrancePending = true
        let root = AnyView(
            UpdatePopupView(model: model)
                .environment(\.panelPresentation, .popup)
                .modifier(PopupExit(state: popup.exitState))
                .fixedSize()
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { [weak self] size in self?.resize(to: size) }
                .displayOptions()
                .reducesMotionForChecks())
        if let hosting {
            hosting.rootView = root
        } else {
            let hosting = NSHostingView(rootView: root)
            hosting.sizingOptions = []
            popup.contentView = hosting
            self.hosting = hosting
        }
        if let hosting { resize(to: hosting.fittingSize) }
    }

    private func resize(to size: CGSize) {
        guard isPresented, let frame = PanelWindowController.popupFrame(for: size) else { return }
        if entrancePending {
            entrancePending = false
            beginEntrance(at: frame)
        } else if let slide, slide.isRunning {
            slide.target = frame
        } else {
            popup.setFrame(frame, display: true)
        }
        popup.invalidateShadow()
    }

    /// The install popup's entrance: the spring slide from the right edge, or a fade with
    /// Reduce Motion.
    private func beginEntrance(at frame: NSRect) {
        popup.clearExit()
        if DisplayOptions.reduceMotion {
            popup.setFrame(frame, display: true)
            popup.alphaValue = 0
            WindowPresence.presentWithoutFocus(popup)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Theme.Motion.fadeDuration
                popup.animator().alphaValue = 1
            }
        } else {
            popup.alphaValue = 1
            let slide = FrameSlide(window: popup, target: frame, offset: frame.width + Theme.Popup.screenInset)
            slide.start()
            WindowPresence.presentWithoutFocus(popup)
            self.slide = slide
        }
        Log.updates.info("Update popup shown")
    }
}
