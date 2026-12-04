import AppKit
import SwiftUI

private typealias T = ThemeTokens

/// Sizes, spacing, colours and motion from the approved design boards and the Nidus component
/// kit. Views read every number from here; none adds its own. Every shared value reads
/// `ThemeTokens` (`Theme/ThemeTokens.swift`, Drop's palette from the assets repo, copied by
/// `scripts/sync-tokens.sh`): change one in `assets/tokens.json`, never here. The kit half
/// (Space to Row, Colour, Motion) matches Pane's `Kit.swift` name for name; the values written
/// out are Drop's own, with no token yet (`studio/drop/adoption.md`, item 8).
enum Theme {
    /// The studio spacing scale (`studio/design/mac-apps.md` 1.1). Every gap and inset is one of
    /// these; anything off the scale says which optical fix it is where it's declared.
    enum Space {
        static let xxxs = T.Space.xxxs
        static let xxs = T.Space.xxs
        static let xs = T.Space.xs
        static let s = T.Space.s
        static let m = T.Space.m
        static let l = T.Space.l
        static let xl = T.Space.xl
        static let xxl = T.Space.xxl
    }

    /// The studio radii (`studio/design/mac-apps.md` 1.4): capsules for actions, `control` for
    /// value controls, `card` for containers at window scale.
    enum Radius {
        static let control = T.Radius.control
        static let card = T.Radius.card
        /// The thin hairline every card and sheet list carries, with no shadow.
        static let cardHairline = T.Border.hairline
        /// Every hairline under Increase Contrast.
        static let hairlineIncreasedContrast = T.Border.hairlineIncreasedContrast
    }

    /// The install panel's content inset, the same on all four sides (every panel board).
    /// The centred window keeps it on the left, right and bottom; its top is the title bar.
    static let panelInset = T.Size.NotificationPanel.inset
    /// The onboarding window's content inset on the left, right and bottom (boards
    /// Onboarding1 to Onboarding5); the top is the title bar band.
    static let onboardingInset = T.Space.xl

    /// The panel card (boards 1-3, Update, Warning, Fallback, Password, Licence).
    enum Panel {
        static let width = T.Size.NotificationPanel.width
        static let spacing = T.Space.l
        /// The Licence board packs its taller content a little closer.
        static let licenceSpacing = T.Space.m
        static let cornerRadius = T.Radius.panel
        /// The boards' card is the surface at 92% over the popover material (Drop's own).
        static let surfaceOpacity: Double = 0.92
        /// The popup card's edge, a full point (the window-scale cards use `cardHairline`).
        static let hairline = T.Border.control
        static let titleSpacing = T.Space.xxxs
        static let updateTitleSpacing = T.Space.xxs
        static let buttonRowTopPadding = T.Space.xxxs
    }

    /// Dark mode's glass: a dark behind-window material with the palette's ground tinted over
    /// it. Reduce Transparency gets the solid ground instead. Light mode is the white surface
    /// (over the popover material for the popup).
    enum Glass {
        static let darkMaterial = NSVisualEffectView.Material.hudWindow
        static let lightPopupMaterial = NSVisualEffectView.Material.popover
        /// The popup and the centred window, and onboarding.
        static let panelTint = T.Colour.Role.glassTint.swiftUI
        static let panelTintOpacity = T.Opacity.glassTint
        /// Settings' window behind its groups: the window ground (`surfaceBase` dark), a step
        /// deeper than the popup's tint, as Settings always was.
        static let settingsTint = T.Colour.Role.surfaceBase.dark.opaque.swiftUI
        static let settingsTintOpacity = Double(T.Colour.Role.surfaceBase.dark.alpha)
        /// Reduce Transparency or Increase Contrast: the solid ground (`surfaceBaseSolid`), the
        /// popup and the windows alike, as in Pane.
        static let solid = T.Colour.Role.surfaceBaseSolid.dark.swiftUI
    }

    /// The Updates board: the update popup.
    enum Update {
        /// Title to the "1.0 → 1.1" line (Drop's own, off the scale).
        static let titleSpacing: CGFloat = 3
        /// Between release-note lines.
        static let noteSpacing = T.Space.xxs
        static let bulletGap = T.Space.xs
    }

    /// The UpdatesInRow board: the version row in Settings.
    enum UpdateRow {
        /// Between What's new and the row's action.
        static let buttonGap: CGFloat = Button.spacing
        /// The mini spinner to the line it leads.
        static let spinnerGap: CGFloat = Space.xs
    }

    /// The Sheet primitive, list state (`size.sheet`): What's new.
    enum Sheet {
        static let width: CGFloat = T.Size.Sheet.width
        static let height: CGFloat = T.Size.Sheet.height
        static let inset: CGFloat = Space.xl
        /// Title to description, description to the body card, body card to the footer.
        static let descriptionGap: CGFloat = Space.s
        static let bodyGap: CGFloat = Space.l
        static let footerGap: CGFloat = Space.xl
        /// A version group inside the body card.
        static let groupHorizontalPadding: CGFloat = Space.l
        static let groupVerticalPadding: CGFloat = Space.m
        /// Version to its tag, and to its first line.
        static let tagGap: CGFloat = Space.s
        static let versionToLines: CGFloat = Space.xs
        /// The tag pill: group label type, a hairline, padded 8 × 2.
        static let tagHorizontalPadding: CGFloat = Space.s
        static let tagVerticalPadding: CGFloat = Space.xxxs
        /// Between note lines, the bullet's indent, and the board's 1.45 line height on
        /// 12 pt notes (0.45 × 12).
        static let lineGap: CGFloat = Space.xxs
        static let bulletIndent: CGFloat = Space.l
        static let noteLineSpacing: CGFloat = 5.4
        /// Arrow keys and Page keys scroll the focused list by these.
        static let arrowScroll: CGFloat = 40
        static let pageOverlap: CGFloat = 40
    }

    /// Where the popup sits: the Arrival board's top right, this far inside the visible
    /// frame (below the menu bar, left of the Dock if it's on the right).
    enum Popup {
        static let screenInset = T.Space.m
    }

    enum Icon {
        static let size = T.Size.NotificationPanel.media
        static let cornerRadius: CGFloat = 14
        static let licenceSize: CGFloat = 48
        static let licenceCornerRadius: CGFloat = 12
        static let glyph: CGFloat = 30
        static let placeholderGlyphScale: CGFloat = 0.9
        static let placeholderFillOpacity: Double = 0.5
        static let licenceGlyph: CGFloat = 26
        /// The NotificationPanel row's icon-to-title gap, which optically balances the 60 pt tile
        /// against 17 pt text.
        static let titleSpacing = T.Size.NotificationPanel.mediaGap
        /// The green check on board 3's icon.
        static let badge: CGFloat = 24
        static let badgeBorder: CGFloat = 2
        static let badgeOffset: CGFloat = 6
        static let badgeStroke: CGFloat = 2.2
    }

    enum Font {
        static let title = T.TypeScale.panelTitle.font
        static let licenceTitle = T.TypeScale.sectionTitle.font
        static let subtitle = T.TypeScale.callout.font
        static let body = T.TypeScale.body.font
        static let small = T.TypeScale.callout.font
        static let caption = T.TypeScale.caption.font
        static let captionStrong = SwiftUI.Font.system(size: 11, weight: .semibold)
        static let calloutTitle = T.TypeScale.bodyEmphasis.font
        static let button = T.TypeScale.bodyMedium.font
        static let primaryButton = T.TypeScale.bodyEmphasis.font
        /// The hero capsules (240 × 38) on the install window and onboarding: 14 pt, as on
        /// the InstallWindow board (Drop's own; no 14 in the type scale).
        static let heroButton = SwiftUI.Font.system(size: 14)
        static let heroPrimaryButton = SwiftUI.Font.system(size: 14, weight: .semibold)
        /// An app's name centred in the install window.
        static let windowTitle = T.TypeScale.windowTitle.font
        /// "Settings".
        static let pageTitle = T.TypeScale.pageTitle.font
        /// Sheet titles.
        static let sectionTitle = T.TypeScale.sectionTitle.font
        /// The label above a Settings card.
        static let groupLabel = T.TypeScale.groupLabel.font
        /// The disclosure chevron and the ⓘ glyph.
        static let chevron = SwiftUI.Font.system(size: 11, weight: .semibold)
        static let link = T.TypeScale.callout.font
        static let titleTracking = T.TypeScale.panelTitle.tracking
    }

    /// The kit's info cards: neutral (ok), warn and error.
    enum Card {
        static let verticalPadding = T.Size.NotificationPanel.detailsPadY
        static let horizontalPadding = T.Space.m
        /// The popup's 400 pt scale keeps a smaller radius than window cards (guide, InfoCard).
        static let cornerRadius = T.Size.InfoCard.panelRadius
        static let rowSpacing = T.Size.NotificationPanel.detailsRowGap
        static let iconSpacing = T.Space.s
        static let calloutSpacing: CGFloat = 10
        static let calloutLineSpacing: CGFloat = 4
        static let rowIcon = T.Size.Icon.row
        static let rowGlyph: CGFloat = 12
        static let calloutIcon = T.Size.Icon.rowLarge
        static let calloutGlyph = T.Size.Icon.body
        static let lineSpacing: CGFloat = 2.5
        /// Onboarding's drawn cards mix this much ink into the surface (Drop's own, for the
        /// art only; the kit's cards draw `surfaceCard`).
        static let fillOpacity: Double = 0.04
        static let darkFillOpacity: Double = 0.06
    }

    /// The kit's buttons: capsules for actions, radius 8 for value controls (select, field).
    enum Button {
        /// The three heights: small 28, standard 30, hero 38 (guide, Controls).
        static let height = T.Size.Button.height
        static let padding = T.Size.Button.paddingX
        static let heroHeight = T.Size.Button.heroHeight
        static let heroWidth = T.Size.Button.heroWidth
        /// Settings' Change… and Quit Drop.
        static let smallHeight = T.Size.Button.smallHeight
        static let smallPadding = T.Size.Button.smallPaddingX
        static let spacing = T.Space.s
        static let linkPadding = T.Space.xxxs
        static let linkFocusRadius = T.Radius.xs
        /// Secondary hover and press: ink over the paper, as on the board.
        static let hoverShade = T.Opacity.hoverShade
        static let pressShade = T.Opacity.pressShade
        static let hairline = T.Border.control
    }

    /// The kit's value controls.
    enum Control {
        static let cornerRadius = T.Radius.control
        /// The focusVisible ring: solid moss, 2 pt, 2 pt outside the control's shape.
        static let focusRing = T.Border.focusRing
        static let focusRingOffset = T.Border.focusOffset
        static let disabledOpacity = T.Opacity.disabled
        static let switchWidth = T.Size.Switch.width
        static let switchHeight = T.Size.Switch.height
        static let switchKnob = T.Size.Switch.knob
        static let switchInset = T.Size.Switch.inset
        static let switchBorder = T.Border.control
        static let knobShadowOpacity = Double(T.Shadow.knob.colour.light.alpha)
        /// SwiftUI's shadow radius is half the token's blur.
        static let knobShadowRadius = T.Shadow.knob.blur / 2
        static let knobShadowY = T.Shadow.knob.y
        static let switchLabelSpacing = T.Space.l
        static let captionSpacing = T.Space.xxxs
        static let fieldVerticalPadding = T.Size.Field.paddingY
        static let fieldHorizontalPadding = T.Size.Field.paddingX
        static let fieldBorder = T.Border.control
    }

    /// The Nidus select (`NidusSelect`) and its menu (SelectMenu board).
    enum Select {
        static let height = T.Size.Select.height
        static let minWidth = T.Size.Select.minWidth
        static let cornerRadius = T.Radius.control
        static let leading = T.Size.Select.paddingLeading
        static let trailing = T.Space.s
        /// Between the value and the chevron.
        static let spacing = T.Space.s
        /// Between the folder icon and the path, in the closed select.
        static let iconSpacing = T.Space.xs
        static let icon = T.Size.Select.icon
        static let chevron = T.Size.Select.chevron
        static let fontSize = T.TypeScale.body.size
        /// The soft moss ring the select wears while its menu is open, outside its edge.
        static let openRing = T.Border.openRing

        /// Between the select's bottom edge and the menu's top edge.
        static let menuGap = T.Space.xxs
        static let menuRadius = T.Radius.menu
        static let menuPadding = T.Space.xs
        static let menuHairline = T.Border.hairline
        static let rowHeight = T.Size.Select.rowHeight
        static let rowRadius = T.Radius.menuRow
        static let rowGap = T.Space.xxxs
        static let rowPadding = T.Size.Select.rowPaddingX
        static let rowIconSpacing = T.Size.Select.rowIconGap
        /// The tick's slot, and the tick itself.
        static let check = T.Size.Select.checkSlot
        static let checkWeight: SwiftUI.Font.Weight = .bold
        static let checkSize = T.Size.Select.check
        /// Typed letters count as one search while they come this close together.
        static let typeaheadWindow = T.Motion.Duration.typeahead
    }

    enum Header {
        static let spacing = T.Space.xs
        static let icon = T.Size.NotificationPanel.header
        /// Drop's own app icon before the "Drop" label.
        static let appIcon = T.Size.Icon.row
    }

    enum Progress {
        static let height = T.Size.Progress.height
        static let spacing = T.Space.s
    }

    /// The centred window an opened disk image gets (Arrival board, right).
    enum CentredWindow {
        /// Space between the title bar (read from the window) and the first line.
        static let titleGap = T.Space.xxs
    }

    enum Licence {
        static let textHeight: CGFloat = 250
        static let textPadding = T.Space.m
        static let textCornerRadius = T.Radius.control
    }

    enum Password {
        static let spacing = T.Space.xs
    }

    /// The SettingsWindow primitive (SettingsV2 board).
    enum Settings {
        static let width = T.Size.SettingsWindow.width
        /// Taller content scrolls inside the window.
        static let maxHeight = T.Size.SettingsWindow.maxHeight
        /// Left, right and bottom of the page: the last card ends this far above the
        /// window's bottom edge, as the cards sit this far in from the sides.
        static let inset = T.Space.xl
        /// From the title bar's bottom (read from the window) to the page title, as the
        /// board draws it: 28 + 12 on today's title bar.
        static let titleBarGap = T.Space.m
        /// How far the scroll-edge fade runs below the title bar: rows scrolled up under it
        /// fade out over this distance and are gone under the traffic lights. Equal to
        /// `titleBarGap`, so at rest the fade ends exactly at the title.
        static let scrollEdgeFade: CGFloat = titleBarGap
        static let titleToGroups = T.Space.xxl
        static let groupSpacing = T.Space.l
        static let labelToCard = T.Space.xs
        static let labelInset = T.Space.xxs
        /// Between a row's controls (the popup's Install to row).
        static let rowSpacing = T.Space.s
        /// The ⓘ popover's text width.
        static let infoWidth: CGFloat = 260
    }

    /// The SettingsRow primitive: one setting, label left, control right.
    enum Row {
        static let horizontalPadding = T.Space.l
        static let verticalPadding = T.Space.m
        static let labelControlGap = T.Space.l
        static let titleInfoGap = T.Space.xs
        static let captionGap = T.Space.xxxs
        static let dividerInset = T.Space.l
    }

    /// The AppWindow primitive: the centred install window an opened image gets
    /// (InstallWindow board).
    enum InstallWindow {
        static let width: CGFloat = 440
        static let sideInset: CGFloat = Space.xxl
        static let bottomInset: CGFloat = Space.xl
        /// Below the title bar (read from the window) to the icon: the board's 4 pt.
        static let titleBarGap: CGFloat = Space.xxs
        static let icon: CGFloat = 96
        /// The tile's corner, for the placeholder and demo tiles (Apple's 22.5% at 96).
        static let iconCornerRadius: CGFloat = 22
        static let iconGlyph: CGFloat = 44
        static let iconToTitle: CGFloat = Space.l
        static let titleToMeta: CGFloat = Space.xxs
        static let metaToDetails: CGFloat = Space.xl
        static let detailsToOptions: CGFloat = Space.l
        static let optionsToActions: CGFloat = Space.xl
        static let actionSpacing: CGFloat = Space.m
        /// A details row's height: rows sit 24 apart.
        static let detailRow: CGFloat = 24
        static let detailIcon: CGFloat = 14
        static let detailIconGap: CGFloat = Space.xs
        /// The licence card's height; its text scrolls inside.
        static let licenceHeight: CGFloat = 220
        /// The tick badge on the tile's corner: 34 with a 3 pt surface border, 6 pt past it.
        static let badge: CGFloat = 34
        static let badgeBorder: CGFloat = 3
        static let badgeOffset: CGFloat = 6
        static let badgeStroke: CGFloat = 3
    }

    /// The onboarding window (boards Onboarding1 to Onboarding5).
    enum Onboarding {
        static let width: CGFloat = 600
        /// 540, not the first boards' 480: two stacked 240 × 38 capsules need the room.
        static let height: CGFloat = 540

        /// The one fixed rhythm every page keeps, read from the bottom edge up (Onboarding1
        /// to Onboarding5, Jatin 2026-11-16): dots, actions, the line under the body, body,
        /// heading, then the art panel, which takes whatever height is left.
        enum Rhythm {
            /// The page dots' bottom edge above the window's.
            static let dotsBottom: CGFloat = Space.xl
            /// From the lowest capsule to the dots. Off the scale by Jatin's spec: 16
            /// crowded the dots, 24 split them from the buttons.
            static let actionsToDots: CGFloat = 20
            /// Between the primary and the secondary capsule.
            static let actionSpacing: CGFloat = Space.m
            /// From the text's last line (info line, or body) to the primary capsule.
            static let textToActions: CGFloat = Space.xl
            /// From the body to the line under it (info, denied note or byline).
            static let bodyToInfo: CGFloat = Space.m
            static let headingToBody: CGFloat = Space.s
            /// From the art panel's bottom edge to the heading.
            static let artToHeading: CGFloat = Space.xxl

            /// The art panel's height: the window less the title bar, the fixed gaps, the
            /// text, the capsules and the dots. Pages with fewer elements get a taller panel.
            static func artHeight(titleBar: CGFloat, textHeight: CGFloat, actions: Int) -> CGFloat {
                let capsules = CGFloat(actions) * Button.heroHeight + CGFloat(max(actions - 1, 0)) * actionSpacing
                let fixed = artToHeading + textToActions + actionsToDots + dot + dotsBottom
                return height - titleBar - fixed - textHeight - capsules
            }

            /// The dots' top edge from the window's top: the same on every page.
            static var dotsTop: CGFloat { height - dotsBottom - dot }
        }

        static let artCornerRadius: CGFloat = 12
        static let textHorizontalPadding: CGFloat = 48
        static let bodyMaxWidth: CGFloat = 420
        /// Line height 1.5 on 13 pt: 19.5 pt less the font's own 16 pt line (measured), split
        /// between lines and, halved, above and below the paragraph as CSS does.
        static let bodyLineSpacing: CGFloat = 3.5
        static let infoIconSpacing: CGFloat = 6
        static let dot: CGFloat = 6
        static let activeDotWidth: CGFloat = 18
        static let dotSpacing: CGFloat = 6
        /// `#D1D1D6` dots and placeholder bars: ink at this opacity in both modes.
        static let mutedOpacity: Double = 0.18
        /// `#E5E5EA` tiles, the off switch and the screen in the page 2 drawing.
        static let faintOpacity: Double = 0.1
        static let hairlineOpacity: Double = 0.08
        static let rowDividerOpacity: Double = 0.06
        static let shadowOpacity: Double = 0.1
        static let shadowRadius: CGFloat = 9
        static let shadowY: CGFloat = 6

        /// Manrope 22 bold (Components board, Type row).
        static let titleSize: CGFloat = 22
        static let titleWeight: NSFont.Weight = .bold
        /// -0.01em of 22 pt.
        static let titleTracking: CGFloat = -0.22
        static let infoFont = SwiftUI.Font.system(size: 11)
        /// Board 5's byline: Manrope 12, secondary text colour.
        static let bylineSize: CGFloat = 12
        static let infoIcon: CGFloat = 12

        /// The drawings, in the boards' SVG units (1 unit = 1 pt).
        enum Art {
            /// Board 1: disk image, arrow, Applications folder.
            static let diskImage: CGFloat = 72
            static let glyphStroke: CGFloat = 2
            static let largeDiskImage: CGFloat = 88
            static let arrowWidth: CGFloat = 48
            static let arrowHeight: CGFloat = 20
            static let arrowStroke: CGFloat = 2.6
            static let rowSpacing: CGFloat = 22
            static let diskImageLabel = SwiftUI.Font.system(size: 12, weight: .bold)
            /// Board 2: a screen corner with the popup at its top right.
            static let screenWidth: CGFloat = 320
            static let screenHeight: CGFloat = 150
            static let screenRadius: CGFloat = 10
            static let screenBar: CGFloat = 14
            static let screenBarOpacity: Double = 0.8
            static let popupInset: CGFloat = 8
            static let popupTop: CGFloat = 22
            static let bar: CGFloat = 6
            static let thinBar: CGFloat = 5
            static let panelWidth: CGFloat = 190
            static let panelRadius: CGFloat = 10
            static let panelPadding: CGFloat = 10
            static let panelSpacing: CGFloat = 8
            static let panelTile: CGFloat = 28
            static let panelTileRadius: CGFloat = 7
            static let panelLineSpacing: CGFloat = 4
            static let panelTitleWidth: CGFloat = 60
            static let panelSubtitleWidth: CGFloat = 90
            static let panelButtonWidth: CGFloat = 36
            static let panelButtonHeight: CGFloat = 16
            /// The sample app's icon colour on the boards (Linea's blue).
            static let sampleAppTile = ThemeColour(fixed: .init(0x2F6FEB)).swiftUI
            /// Board 3: the Drop badge on the disk image.
            static let badgeFrame: CGFloat = 96
            static let badge: CGFloat = 32
            static let badgeBorder: CGFloat = 3
            static let badgeTrailing: CGFloat = 2
            static let badgeBottom: CGFloat = 6
            /// Board 4: two Login Items rows, Drop's switch on.
            static let listWidth: CGFloat = 260
            static let listVerticalPadding: CGFloat = 6
            static let listHorizontalPadding: CGFloat = 12
            static let listRowPadding: CGFloat = 8
            static let listRowSpacing: CGFloat = 10
            static let listIcon: CGFloat = 22
            static let listIconRadius: CGFloat = 6
            static let listLineWidth: CGFloat = 80
            static let listNameFont = SwiftUI.Font.system(size: 12, weight: .semibold)
            static let switchWidth: CGFloat = 26
            static let switchHeight: CGFloat = 15
            static let switchKnob: CGFloat = 11
            static let switchInset: CGFloat = 2
            /// Board 5: the green check, drawn in.
            static let check: CGFloat = 72
            static let checkStroke: CGFloat = 5
            static let lineWidth: CGFloat = 1
        }
    }

    /// The kit's colours: the shared roles, each with its Increase Contrast values, resolved
    /// through `ColourLook`.
    enum Colour {
        /// The solid accent: moss in light, a glowing light moss in dark with the ground as its
        /// label (`onAccent`).
        static let accent = T.Colour.Role.actionPrimary.swiftUI
        static let accentHover = T.Colour.Role.actionPrimaryHover.swiftUI
        static let accentPressed = T.Colour.Role.actionPrimaryPressed.swiftUI
        /// Links and accent icons: a shade under moss on light, light moss on dark.
        static let link = T.Colour.Role.link.swiftUI
        static let onAccent = T.Colour.Role.onAction.swiftUI
        /// White in both modes: the glyph on an app's coloured tile, and an off switch's knob on
        /// `switchOff`. The dark glow's `onAccent` turns dark, which these must not.
        static let onTile = T.Colour.Role.onAction.light.swiftUI
        /// An on switch's knob, on the solid: white in light, the solid's own label colour in dark,
        /// where a white knob on the glowing solid was about 2.3:1.
        static let switchKnob = T.Colour.Role.switchKnob.swiftUI
        /// Body text.
        static let bodyText = T.Colour.Role.textPrimary.swiftUI
        /// Captions, subtitles, info lines.
        static let secondaryText = T.Colour.Role.textSecondary.swiftUI
        /// Decoration and pending-step glyphs only, never text: 3:1 against the surface.
        static let tertiaryText = T.Colour.Role.controlBoundary.swiftUI
        /// The panel and window surface.
        static let surface = T.Colour.Role.surfaceBaseSolid.swiftUI
        /// Secondary buttons, the select and fields.
        static let paper = T.Colour.Role.surfaceRaised.swiftUI
        /// Ink: the hover and press shade over paper controls (`opacity.hoverShade`, `pressShade`).
        static let ink = T.Colour.Brand.ink.swiftUI
        /// The shade over a borderless row: ink in light, paper in dark.
        static let shade = T.Colour.Role.toolbarShade.swiftUI
        /// The thin edge on cards and controls; the boundary colour under Increase Contrast.
        static let hairline = T.Colour.Role.hairline.swiftUI
        /// Boundaries that carry a control's state (the off switch track, fields): 3:1.
        static let controlBoundary = T.Colour.Role.controlBoundary.swiftUI
        static let focusRing = T.Colour.Role.focusRing.swiftUI
        /// The soft ring a select wears while its menu is open.
        static let openRing = T.Colour.Role.openRing.swiftUI
        /// The hovered or keyboard-highlighted menu row.
        static let highlight = T.Colour.Role.highlight.swiftUI
        /// The select's menu panel: blurred in dark, `menuSurfaceSolid` where no blur is drawn.
        static let menuSurface = T.Colour.Role.surfaceMenu.swiftUI
        static let menuSurfaceSolid = T.Colour.Role.surfaceMenu.opaque.swiftUI
        /// The dim over a window behind a sheet (`color.role.scrim`).
        static let scrim = T.Colour.Role.scrim.swiftUI
        /// A progress bar's and the progress capsule's unfilled part.
        static let track = T.Colour.Role.track.swiftUI
        static let switchOff = T.Colour.Role.switchOff.swiftUI
        /// The neutral info card's fill.
        static let infoFill = T.Colour.Role.surfaceCard.swiftUI
        /// Green status icons (signed, notarized, done steps).
        static let good = T.Colour.Role.Status.good.swiftUI
        /// The Installed check's fill (teal), with `onAccent` on it.
        static let success = T.Colour.Role.Status.success.swiftUI
        static let warnFill = T.Colour.Role.Status.warningFill.swiftUI
        static let warnText = T.Colour.Role.Status.warningText.swiftUI
        /// The info callout's tint: nothing is wrong, here is what happens. Accent step 3, a
        /// step stronger (step 4) under Increase Contrast.
        static let mossFill = ThemeColour(
            light: T.Scale.Accent.step3.light, dark: T.Scale.Accent.step3.dark,
            lightContrast: T.Scale.Accent.step4.lightContrast, darkContrast: T.Scale.Accent.step4.darkContrast
        ).swiftUI
        /// The info callout's icon.
        static let mossIcon = focusRing
        /// The warn card's title, a step darker than `warnText` (Drop's own, no token yet).
        static let warnTitle = ThemeColour(
            light: .init(0x4A2F00), dark: .init(0xF5D3A1), lightContrast: .init(0x2E1D00),
            darkContrast: .init(0xFFE7C4)
        ).swiftUI
        /// Install Anyway: the warning text step in light, where the warning hue itself is
        /// under 4.5:1 on white, and the warning hue in dark, where it clears 4.5:1.
        static let warnLink = ThemeColour(
            light: T.Colour.Role.Status.warningText.light, dark: T.Colour.Role.Status.warning.dark,
            lightContrast: T.Colour.Role.Status.warningText.lightContrast,
            darkContrast: T.Colour.Role.Status.warning.darkContrast
        ).swiftUI
        /// The warn icon (3:1, not text).
        static let warning = T.Colour.Role.Status.warning.swiftUI
        static let errorFill = T.Colour.Role.Status.dangerFill.swiftUI
        /// The error icon and error text.
        static let error = T.Colour.Role.Status.danger.swiftUI
        static let placeholderTile = Color(nsColor: .quaternaryLabelColor)
        static let separator = hairline
        static let textBackground = Color(nsColor: .textBackgroundColor)
        static let folder = link
    }

    /// Motion values from Purge (`.claude/research/purge-design.md`), re-implemented. Every
    /// animation has a Reduce Motion path, written beside its use.
    enum Motion {
        /// Popup entrance: the window slides in by its width, the content sharpens and settles.
        static let popupResponse = T.Motion.Spring.slideIn.response
        static let popupDamping = T.Motion.Spring.slideIn.dampingFraction
        static let popupBlur: CGFloat = 6
        static let popupOffset = T.Motion.Distance.slideOffset
        static var popup: Animation { T.Motion.Spring.slideIn.animation }
        /// Reduce Motion: a fade, no slide or blur.
        static let fadeDuration = T.Motion.Duration.fade
        static var fade: Animation { .easeOut(duration: fadeDuration) }
        /// How close to its target the window frame spring counts as settled, in points.
        static let settleEpsilon: Double = 0.001

        /// Status line swap: blur, drift and fade (Purge's blurFade).
        static let swapBlur = T.Motion.Distance.swapBlur
        static let swapOffset = T.Motion.Distance.swapOffset
        static var swap: Animation { T.Motion.Spring.swap.animation }

        /// The progress bar never passes this until the install is done.
        static let progressCeiling = T.Motion.progressCeiling
        static var progress: Animation { .easeInOut(duration: 0.3) }
        /// The filling button stays up at least this long, so a fast install doesn't flash past.
        /// Drop's 900 ms, not `minDwell` (600 ms), until Drop decides (MIGRATION, Drop row 5).
        static let installingHold: Duration = .milliseconds(900)
        /// Less work than this left at the click: no fill at all, straight to done (Progress
        /// board, "Usual case").
        static let skipProgressBelow: Duration = .milliseconds(400)
        /// The capsule while Drop waits for an app to quit: a band this share of its width,
        /// moss at this opacity at its middle, crossing once per `shimmerDuration` seconds.
        static let shimmerBand: Double = 0.45
        static let shimmerOpacity: Double = 0.3
        static let shimmerDuration: Double = 1.4

        /// The drawn Installed check.
        static var checkDraw: Animation { .easeInOut(duration: 0.6) }
        static let checkScaleFrom: CGFloat = 0.85
        static var checkScale: Animation { T.Motion.Spring.check.animation }
        /// The beat between the badge scaling in and the stroke starting.
        static let checkBeat: Double = 0.15

        /// With "Open the app when it's installed" on, Installed stays up this long before
        /// the surface closes and the app opens, so the tick lands and the result reads.
        static let installedHold: Duration = .milliseconds(800)
        /// The install window's exit before the app opens: it fades and shrinks a little,
        /// easing in, so the app's own launch follows without a gap. Reduce Motion: the
        /// fade alone. The popup's exit shrinks by the same scale.
        static let windowExitDuration: Double = 0.22
        static let windowExitScale: CGFloat = 0.97
        /// The popup's exit, whatever closes it (Done, Esc, the auto-close, the close before
        /// an app opens): it disappears where it is, fading while it shrinks to
        /// `windowExitScale` and blurs by `popupExitBlur`, on an ease-out (Jatin, 2026-12-04;
        /// until 1.0.8 it slid back off the edge it came in from). Quicker than the entrance,
        /// so closing never feels like waiting. Reduce Motion: the fade alone.
        static let popupExitDuration: Double = 0.18
        static var popupExit: Animation { .easeOut(duration: popupExitDuration) }
        /// Lighter than the entrance's `popupBlur`: the content softens as it goes rather
        /// than smearing, since it's also fading.
        static let popupExitBlur: CGFloat = 3

        /// Numbers that change roll: progress, sizes. Also how a rolling number's width
        /// and its unchanged characters follow the change.
        static var numbers: Animation { .easeInOut(duration: T.Motion.Duration.numbers) }
        /// Each changed character of a rolling number (`RollingNumber`), after `.numericText()`:
        /// it arrives from `rollRise` points below (above, when the value falls) at `rollScale`
        /// and settles on `rollSpring`, overshooting a little. It fades in evenly over
        /// `rollFadeDuration`, and its `rollBlur` clears sooner, over `rollBlurDuration`. The
        /// character it replaces leaves the same way, in reverse. Drop's values, not tokens yet.
        static let rollRise: CGFloat = 6
        static let rollScale: CGFloat = 0.8
        static let rollBlur: CGFloat = 1.5
        static let rollBlurDuration: Double = 0.15
        static let rollFadeDuration: Double = 0.22
        static let rollSpring = Spring(duration: 0.35, bounce: 0.4)
        /// Changed characters start left to right `rollStaggerMax` apart, closer when there
        /// are many, so the last one starts within `rollStaggerSpan`.
        static let rollStaggerMax: Double = 0.07
        static let rollStaggerSpan: Double = 0.15
        static func rollStagger(slots: Int) -> Double {
            guard slots > 1 else { return 0 }
            return min(rollStaggerMax, rollStaggerSpan / Double(slots - 1))
        }
        /// From a character's start until both its move and its fade are done.
        static var rollSettle: Double { max(rollSpring.settlingDuration, rollFadeDuration) }
        /// A change whose layout hasn't been measured by then (nothing drew it) shows at
        /// once, unrolled.
        static let rollMeasureLimit: Duration = .milliseconds(250)

        /// Onboarding: the old page blurs out, the new page's elements blur in in turn.
        static let pageBlur = T.Motion.Distance.pageBlur
        static var page: Animation { .easeInOut(duration: T.Motion.Duration.page) }
        static let staggerBlur = T.Motion.Distance.staggerBlur
        static let staggerDuration = T.Motion.Duration.stagger
        static let staggerStep = T.Motion.Duration.staggerStep

        /// Control states (Purge's button rules).
        static var hover: Animation { .easeOut(duration: T.Motion.Duration.hover) }
        static var enable: Animation { .easeInOut(duration: T.Motion.Duration.enable) }
        static var toggle: Animation { T.Motion.Spring.toggle.animation }
    }

    /// How long things linger. Named so the timings can be tuned in one place.
    enum Timing {
        /// Board 3: "Closes on its own in a few seconds."
        static let doneAutoClose: Duration = .seconds(6)
        /// A `.dmg` that appears without a rename (a Finder copy, `curl -o`) must keep the
        /// same size this long before Drop reads it. A rename into the name is a finished
        /// download and skips the wait.
        static let stableSize: Duration = .milliseconds(400)
        /// FSEvents coalescing latency, in seconds.
        static let eventLatency: CFTimeInterval = 0.1
        /// How long Quit and Update waits for the running app to quit by itself.
        static let quitTimeout: Duration = .seconds(30)
        /// While the pointer rests on board 3, how often it looks whether it has left.
        static let hoverRecheck: Duration = .milliseconds(500)
        /// Ready on arrival: with no stapled ticket, how long the notarized row stays empty
        /// (its space kept) while Apple's ticket service answers, before the WaitingRow
        /// "Checking with Apple…". A fast answer swaps "Notarized by Apple" straight in, so a
        /// good connection never sees a spinner flicker. Decided by Jatin, 2026-11-26.
        static let notarizationCheckingDelay: Duration = .milliseconds(400)
        /// With no answer by now the row says "Couldn't reach Apple. macOS checks on first
        /// open." The lookup itself carries on until `notarizationLateAnswer`.
        static let notarizationGiveUp: Duration = .seconds(3)
        /// How long, from the start, a lookup may still answer: a "notarized" that comes after
        /// the give-up still swaps the line to "Notarized by Apple". Decided by Jatin, 2026-11-26.
        static let notarizationLateAnswer: Duration = .seconds(15)
    }
}

/// Which of its four values a dynamic colour draws with. Increase Contrast counts when the
/// appearance asks for it, and also whenever the system setting (or, in a debug build,
/// `--increase-contrast`) is on: SwiftUI resolves `Color(nsColor:)` with a plain light or dark
/// appearance even when its environment's contrast is increased, so the appearance alone never
/// picks the high-contrast values.
enum ColourLook {
    case light, dark, lightContrast, darkContrast

    init(_ appearance: NSAppearance) {
        let match = appearance.bestMatch(from: [
            .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
        ])
        let isDark = match == .darkAqua || match == .accessibilityHighContrastDarkAqua
        let increased =
            match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua
            || DisplayOptions.increaseContrast
        switch (isDark, increased) {
        case (true, true): self = .darkContrast
        case (true, false): self = .dark
        case (false, true): self = .lightContrast
        case (false, false): self = .light
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let channel = { (shift: UInt32) in CGFloat((hex >> shift) & 0xFF) / 255 }
        self.init(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: alpha)
    }
}
