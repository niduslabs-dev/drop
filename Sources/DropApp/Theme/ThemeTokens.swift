// Generated from tokens.json by scripts/tokens/build.mjs (assets repo). Do not edit.
// tokens-stamp: source=99d5d064cd40 body=f2c90a9b4132
// swift-format-ignore-file

import SwiftUI

/// The studio's shared design tokens. An app's own `Theme` reads these and adds only what is its own.
enum ThemeTokens {
    enum Colour {
        enum Brand {
            /// The tile, text, dark grounds.
            static let ink = ThemeColour(fixed: .init(0x17161C))
            /// Light grounds; the tile on dark.
            static let paper = ThemeColour(fixed: .init(0xF4F4F6))
            /// The seed on light; the one action colour.
            static let moss = ThemeColour(fixed: .init(0x4F7A4A))
            /// The seed, links and accent icons on dark.
            static let mossOnDark = ThemeColour(fixed: .init(0x8DBB82))
            /// 'Labs' in the wordmark and brand secondary text on light. UI secondary text is role.textSecondary.
            static let muted = ThemeColour(fixed: .init(0x6B6A73))
            /// The same, on dark.
            static let mutedOnDark = ThemeColour(fixed: .init(0xB9B8C2))
        }
        enum Role {
            /// Body text and titles.
            static let textPrimary = ThemeColour(light: .init(0x191B19), dark: .init(0xEDEFEE), lightContrast: .init(0x0F1110), darkContrast: .init(0xEDEFEE))
            /// Captions, meta, group labels. Muted darkened until 4.5:1 is measured on every surface.
            static let textSecondary = ThemeColour(light: .init(0x535754), dark: .init(0xBEC1BE), lightContrast: .init(0x4A4E4B), darkContrast: .init(0xC9CCC9))
            /// Links and accent icons. A moss shade that clears 4.5:1. Dark lifted from #8DBB82 on 2026-12-04: 4.26:1 on a card over dark glass.
            static let link = ThemeColour(light: .init(0x41653C), dark: .init(0xA9C9A5), lightContrast: .init(0x365B32), darkContrast: .init(0xB1D1AD))
            /// The fill of the one primary action per surface.
            static let actionPrimary = ThemeColour(light: .init(0x4C7747), dark: .init(0x89B584), lightContrast: .init(0x477142), darkContrast: .init(0x91BC8B))
            /// Primary fill under the pointer. Lighter on dark.
            static let actionPrimaryHover = ThemeColour(light: .init(0x436C3E), dark: .init(0x96C091), lightContrast: .init(0x3D6639), darkContrast: .init(0x9EC898))
            /// Primary fill while pressed.
            static let actionPrimaryPressed = ThemeColour(light: .init(0x386134), dark: .init(0x7FA87A), lightContrast: .init(0x335B2E), darkContrast: .init(0x86B081))
            /// Label on the primary fill. 4.9:1 on moss.
            static let onAction = ThemeColour(light: .init(0xFFFFFF), dark: .init(0x0C0E0D), lightContrast: .init(0xFFFFFF), darkContrast: .init(0x0C0E0D))
            /// Secondary button fill, with a hairline.
            static let actionSecondary = ThemeColour(light: .init(0xF2F3F2), dark: .init(0x262826, alpha: 0.9), lightContrast: .init(0xF2F3F2), darkContrast: .init(0x262826))
            /// Window and panel background, including the title bar. Dark is ink glass over a behind-window blur.
            static let surfaceBase = ThemeColour(light: .init(0xFFFFFF), dark: .init(0x0C0E0D, alpha: 0.86), lightContrast: .init(0xFFFFFF), darkContrast: .init(0x0C0E0D))
            /// surfaceBase with Reduce Transparency on, or where no blur is drawn.
            static let surfaceBaseSolid = ThemeColour(light: .init(0xFFFFFF), dark: .init(0x0C0E0D), lightContrast: .init(0xFFFFFF), darkContrast: .init(0x0C0E0D))
            /// Cards inside a window and info cards: ink at 4% over the surface (Drop's shipped fill). No shadow.
            static let surfaceCard = ThemeColour(light: .init(0xF9F9F9), dark: .init(0xEDEFEE, alpha: 0.044), lightContrast: .init(0xF9F9F9), darkContrast: .init(0xEDEFEE, alpha: 0.044))
            /// Selects and fields: paper on light (Drop's shipped fill), with a hairline.
            static let surfaceRaised = ThemeColour(light: .init(0xF2F3F2), dark: .init(0x1F211F), lightContrast: .init(0xF2F3F2), darkContrast: .init(0x1F211F))
            /// Menu panels. Dark sits over a behind-window blur.
            static let surfaceMenu = ThemeColour(light: .init(0xFFFFFF), dark: .init(0x1F211F, alpha: 0.96), lightContrast: .init(0xFFFFFF), darkContrast: .init(0x1F211F))
            /// The thin edge on cards and controls.
            static let hairline = ThemeColour(light: .init(0xDCDFDC), dark: .init(0x373A38), lightContrast: .init(0x797C7A), darkContrast: .init(0x868A87))
            /// Edges that carry a control's state. 3:1 against the surface. Dark lifted from #7A7983 on 2026-12-04: 2.59:1 on dark glass.
            static let controlBoundary = ThemeColour(light: .init(0x828583), dark: .init(0x7D817E), lightContrast: .init(0x797C7A), darkContrast: .init(0x868A87))
            /// The keyboard focus ring. Solid, at least 3:1.
            static let focusRing = ThemeColour(light: .init(0x4C7747), dark: .init(0xA9C9A5), lightContrast: .init(0x477142), darkContrast: .init(0xB1D1AD))
            /// An off switch's track.
            static let switchOff = ThemeColour(light: .init(0xD1D4D1), dark: .init(0x464846), lightContrast: .init(0xCACDCB), darkContrast: .init(0x4F5250))
            /// An on switch's knob, on the solid (actionPrimary): white in light; in a palette with a glowing dark solid, the solid's own label colour (onAction) in dark, since white on a light fill is about 2.3:1. The off knob stays white on switchOff.
            static let switchKnob = ThemeColour(light: .init(0xFFFFFF), dark: .init(0x0C0E0D), lightContrast: .init(0xFFFFFF), darkContrast: .init(0x0C0E0D))
            /// An on switch's track where the platform draws the knob white and can't recolour it (SwiftUI's Toggle on iOS): the solid in light; in a palette with a glowing dark solid, the accent's step 8 in dark, so the white knob stands 3:1 off it. The shared moss solid already carries white, so here it is the solid.
            static let switchTrackWhiteKnob = ThemeColour(light: .init(0x4C7747), dark: .init(0x5F7C5B), lightContrast: .init(0x477142), darkContrast: .init(0x688664))
            /// Hovered or keyboard-highlighted menu row.
            static let highlight = ThemeColour(light: .init(0xE2EEE4), dark: .init(0x253328), lightContrast: .init(0xD6E7D9), darkContrast: .init(0x2A3C2E))
            /// The soft ring a select wears while its menu is open.
            static let openRing = ThemeColour(light: .init(0xB5CFB9), dark: .init(0x39533E), lightContrast: .init(0x829F7E), darkContrast: .init(0x688664))
            /// A progress bar's unfilled part.
            static let track = ThemeColour(light: .init(0xEBEDEC), dark: .init(0x262826), lightContrast: .init(0xEBEDEC), darkContrast: .init(0x262826))
            /// The ink the dark glass is tinted with, at opacity.glassTint. surfaceBase dark is this pair.
            static let glassTint = ThemeColour(fixed: .init(0x161816))
            /// Dim over a window behind a sheet.
            static let scrim = ThemeColour(light: .init(0x191B19, alpha: 0.2), dark: .init(0x000000, alpha: 0.36), lightContrast: .init(0x0F1110, alpha: 0.2), darkContrast: .init(0x000000, alpha: 0.36))
            /// A disabled primary on the kit board. In code, disabled is opacity.disabled on the live control.
            static let disabledFill = ThemeColour(light: .init(0xD1D4D1), dark: .init(0x464846), lightContrast: .init(0xCACDCB), darkContrast: .init(0x4F5250))
            /// Glyphs on a GlassToolbar, a ModePill and an app's title row.
            static let toolbarIcon = ThemeColour(light: .init(0x535754), dark: .init(0xBEC1BE), lightContrast: .init(0x0F1110), darkContrast: .init(0xEDEFEE))
            /// The GlassToolbar capsule and circle, and the ModePill.
            static let surfacePill = ThemeColour(light: .init(0xFFFFFF), dark: .init(0x373A38), lightContrast: .init(0xFFFFFF), darkContrast: .init(0x4F5250))
            /// Hover and press shade on glass buttons, at opacity.toolbarHover or opacity.toolbarPressed.
            static let toolbarShade = ThemeColour(light: .init(0x191B19), dark: .init(0xEDEFEE), lightContrast: .init(0x0F1110), darkContrast: .init(0xEDEFEE))
            /// A recording in progress: GlassToolbar's recording state.
            static let recording = ThemeColour(light: .init(0xBE4233), dark: .init(0xFF9583), lightContrast: .init(0xB83D2E), darkContrast: .init(0xFFA090))
            enum Status {
                /// Fill of a done badge. White on it is 5.3:1.
                static let success = ThemeColour(light: .init(0x007A6F), dark: .init(0x43BBAD), lightContrast: .init(0x00746A), darkContrast: .init(0x4DC3B4))
                /// Green status icons and text. Dark is mossOnDark's Increase Contrast step, so a success chip (on highlight) clears 4.5:1 over glass on any wallpaper.
                static let good = ThemeColour(light: .init(0x00685F), dark: .init(0x51C7B8), lightContrast: .init(0x005D55), darkContrast: .init(0x59CEBF))
                /// Warning icons and a warning action's label.
                static let warning = ThemeColour(light: .init(0xAA7F00), dark: .init(0xD5AE57), lightContrast: .init(0xA17800), darkContrast: .init(0xDCB55E))
                /// Text on a warning fill.
                static let warningText = ThemeColour(light: .init(0x765700), dark: .init(0xFFEDC7), lightContrast: .init(0x694D00), darkContrast: .init(0xFFEDC7))
                /// A warning card's fill.
                static let warningFill = ThemeColour(light: .init(0xF8F2E5), dark: .init(0x2D220C), lightContrast: .init(0xF8F2E5), darkContrast: .init(0x2D220C))
                /// Error icons and error text. Dark clears 4.5:1 on dangerFill over glass on any wallpaper.
                static let danger = ThemeColour(light: .init(0xA63225), dark: .init(0xFF9583), lightContrast: .init(0x9A261A), darkContrast: .init(0xFFA090))
                /// An error card's fill, and a field's error halo.
                static let dangerFill = ThemeColour(light: .init(0xFFEEEB), dark: .init(0x381A16), lightContrast: .init(0xFFEEEB), darkContrast: .init(0x381A16))
            }
        }
    }
    enum Fonts {
        enum Family {
            /// Wordmark, byline and onboarding headings only.
            static let brand = "Manrope"
            /// Everything else. SF Pro on Apple platforms.
            static let system = "-apple-system"
            /// Numbers that change, and big figures.
            static let rounded = "ui-rounded"
            /// File paths, and values shown as is (type.mono).
            static let mono = "ui-monospace"
        }
        enum Wordmark {
            static let nidus: SwiftUI.Font.Weight = .heavy
            static let labs: SwiftUI.Font.Weight = .medium
        }
    }
    enum Space {
        /// hairline gaps; caption under title
        static let xxxs: CGFloat = 2
        /// group-label inset
        static let xxs: CGFloat = 4
        /// label to card; title to info icon
        static let xs: CGFloat = 6
        /// between buttons and list cards
        static let s: CGFloat = 8
        /// row vertical padding; stacked buttons
        static let m: CGFloat = 12
        /// row horizontal padding; between groups; divider inset
        static let l: CGFloat = 16
        /// window content inset; sheet padding
        static let xl: CGFloat = 24
        /// page title to first group
        static let xxl: CGFloat = 32
    }
    enum TypeScale {
        static let display = ThemeType(size: 56, weight: .bold, family: .rounded)
        static let hero = ThemeType(size: 36, weight: .bold, family: .rounded)
        static let title = ThemeType(size: 26, weight: .semibold, family: .system)
        static let windowTitle = ThemeType(size: 22, weight: .semibold, family: .system)
        static let pageTitle = ThemeType(size: 20, weight: .semibold, family: .system)
        static let panelTitle = ThemeType(size: 17, weight: .semibold, family: .system, tracking: -0.17)
        static let sectionTitle = ThemeType(size: 15, weight: .semibold, family: .system)
        static let sectionTitleRegular = ThemeType(size: 15, weight: .regular, family: .system)
        static let body = ThemeType(size: 13, weight: .regular, family: .system)
        static let bodyMedium = ThemeType(size: 13, weight: .medium, family: .system)
        static let bodyEmphasis = ThemeType(size: 13, weight: .semibold, family: .system)
        static let callout = ThemeType(size: 12, weight: .regular, family: .system)
        static let calloutMedium = ThemeType(size: 12, weight: .medium, family: .system)
        static let caption = ThemeType(size: 11, weight: .regular, family: .system)
        static let captionMono = ThemeType(size: 11, weight: .regular, family: .mono)
        static let groupLabel = ThemeType(size: 11, weight: .medium, family: .system)
        static let micro = ThemeType(size: 10, weight: .semibold, family: .system)
        static let mono = ThemeType(size: 13, weight: .regular, family: .mono)
        static let reading = ThemeType(size: 17, weight: .regular, family: .system)
    }
    enum LineHeight {
        /// type.reading paragraphs, lists and tables
        static let reading: Double = 1.5
        /// headings and page titles in reading text
        static let heading: Double = 1.25
        /// chrome: bars, lists, menus, buttons and labels
        static let interface: Double = 1.4
    }
    enum Radius {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 6
        /// value-holding controls: select, field, segmented track
        static let control: CGFloat = 8
        /// a row inside a menu panel
        static let menuRow: CGFloat = 7
        /// menu panels; cards inside a 400 pt panel
        static let menu: CGFloat = 10
        /// containers at window scale, continuous corners
        static let card: CGFloat = 14
        /// notification panels
        static let panel: CGFloat = 18
        /// capsules: every action
        static let pill: CGFloat = 999
        /// an icon tile's radius as a share of its size
        static let iconTileRatio: Double = 0.26
    }
    enum Border {
        /// cards and menu panels
        static let hairline: CGFloat = 0.5
        /// selects, fields, secondary buttons
        static let control: CGFloat = 1
        /// the hairline with Increase Contrast on
        static let hairlineIncreasedContrast: CGFloat = 1
        /// ring width
        static let focusRing: CGFloat = 2
        /// gap between a control and its ring
        static let focusOffset: CGFloat = 2
        /// a select's ring while open
        static let openRing: CGFloat = 3
    }
    enum Opacity {
        /// a disabled or dependent control, in place
        static let disabled: Double = 0.45
        /// ink over a secondary control under the pointer
        static let hoverShade: Double = 0.04
        /// ink over a secondary control while pressed
        static let pressShade: Double = 0.08
        static let menuIdleText: Double = 0.78
        static let menuDisabledText: Double = 0.35
        /// the ink tint over the behind-window blur in dark mode
        static let glassTint: Double = 0.86
        /// toolbarShade over a GlassToolbar button under the pointer
        static let toolbarHover: Double = 0.06
        /// toolbarShade over a GlassToolbar button while pressed
        static let toolbarPressed: Double = 0.12
    }
    enum Shadow {
        static let window = ThemeShadow(colour: ThemeColour(fixed: .init(0x000000, alpha: 0.28)), x: 0, y: 20, blur: 50)
        static let menu = ThemeShadow(colour: ThemeColour(fixed: .init(0x000000, alpha: 0.22)), x: 0, y: 10, blur: 28)
        static let knob = ThemeShadow(colour: ThemeColour(fixed: .init(0x000000, alpha: 0.25)), x: 0, y: 1, blur: 2)
    }
    enum Motion {
        /// determinate progress never passes this until the work is done
        static let progressCeiling: Double = 0.9
        enum Spring {
            static let swap = ThemeSpring(response: 0.4, dampingFraction: 0.9)
            static let slideIn = ThemeSpring(response: 0.4, dampingFraction: 0.9)
            static let thumb = ThemeSpring(response: 0.34, dampingFraction: 0.86)
            static let toggle = ThemeSpring(response: 0.25, dampingFraction: 0.85)
            static let check = ThemeSpring(response: 0.35, dampingFraction: 0.7)
        }
        enum Duration {
            /// hover and press on controls, easeOut
            static let hover: TimeInterval = 0.12
            /// the Reduce Motion fallback: an opacity crossfade
            static let fade: TimeInterval = 0.2
            /// a control enabling or disabling, easeInOut
            static let enable: TimeInterval = 0.28
            /// an onboarding step change, easeInOut
            static let page: TimeInterval = 0.35
            /// stagedReveal: one item arriving, easeOut
            static let reveal: TimeInterval = 0.4
            /// numericRoll, easeInOut
            static let numbers: TimeInterval = 0.45
            /// onboarding content arriving
            static let stagger: TimeInterval = 0.45
            /// delay added per item
            static let staggerStep: TimeInterval = 0.08
            /// onboarding leaving
            static let exit: TimeInterval = 0.45
            /// stagedReveal: between items
            static let revealCadence: TimeInterval = 0.55
            /// progressHold: a finished state stays at least this long
            static let minDwell: TimeInterval = 0.6
            /// typed letters count as one search while they come this close together
            static let typeahead: TimeInterval = 1
            /// dismissible: a finished panel closes itself after this (Drop's shipped value)
            static let afterDone: TimeInterval = 6
            /// a confirmation (Copied) stays this long, then the control returns
            static let confirm: TimeInterval = 1.5
            /// a revealed secret (a value, a one-time code) hides again after this
            static let revealed: TimeInterval = 30
        }
        enum Easing {
            static let easeOut = Animation.timingCurve(0, 0, 0.58, 1, duration: 1)
            static let easeInOut = Animation.timingCurve(0.42, 0, 0.58, 1, duration: 1)
        }
        enum Distance {
            static let swapBlur: CGFloat = 6
            static let swapOffset: CGFloat = 5
            /// slideIn: outer padding and travel
            static let slideOffset: CGFloat = 8
            static let revealOffset: CGFloat = 8
            static let revealBlur: CGFloat = 8
            static let pageBlur: CGFloat = 8
            static let staggerBlur: CGFloat = 10
            static let exitBlur: CGFloat = 12
        }
        enum Roll {
            /// how far a character travels in
            static let rise: CGFloat = 6
            /// a character's scale as it starts
            static let scale: Double = 0.8
            /// a character's blur as it starts
            static let blur: CGFloat = 1.5
            /// the blur clears over this
            static let blurDuration: TimeInterval = 0.15
            /// a character fades in evenly over this
            static let fadeDuration: TimeInterval = 0.22
            /// SwiftUI Spring(duration:bounce:)
            static let springDuration: TimeInterval = 0.35
            /// a little overshoot
            static let springBounce: Double = 0.4
            static let staggerMax: TimeInterval = 0.07
            static let staggerSpan: TimeInterval = 0.15
        }
    }
    enum Size {
        enum Button {
            static let smallHeight: CGFloat = 28
            static let smallPaddingX: CGFloat = 14
            static let inListHeight: CGFloat = 24
            static let inListPaddingX: CGFloat = 10
            static let height: CGFloat = 30
            static let paddingX: CGFloat = 16
            static let heroHeight: CGFloat = 38
            static let heroWidth: CGFloat = 240
        }
        enum Switch {
            static let width: CGFloat = 34
            static let height: CGFloat = 20
            static let knob: CGFloat = 16
            static let inset: CGFloat = 2
        }
        enum Select {
            static let height: CGFloat = 28
            static let minWidth: CGFloat = 144
            static let paddingLeading: CGFloat = 10
            static let icon: CGFloat = 16
            static let chevron: CGFloat = 9
            static let rowHeight: CGFloat = 32
            static let rowPaddingX: CGFloat = 10
            static let rowIconGap: CGFloat = 10
            static let check: CGFloat = 12
            static let checkSlot: CGFloat = 14
        }
        enum Field {
            static let height: CGFloat = 28
            static let paddingX: CGFloat = 11
            static let paddingY: CGFloat = 7
            static let searchHeight: CGFloat = 29
        }
        enum Icon {
            static let body: CGFloat = 13
            static let row: CGFloat = 14
            static let rowLarge: CGFloat = 16
            static let sidebar: CGFloat = 16
            static let info: CGFloat = 14
            static let disclosure: CGFloat = 11
            static let emptyStateMin: CGFloat = 32
            static let emptyStateMax: CGFloat = 44
            /// An app or file icon on a list row (Pane's drop card); the notification panel's media is 60
            static let list: CGFloat = 32
            /// The stroke of a drawn line icon (SVG, at any icon size). SF Symbols bring their own weight.
            static let stroke: CGFloat = 1.5
        }
        /// The least height (and width) of anything tapped on a phone: rows, buttons, chips, fields, tabs, sheet rows
        static let touchTarget: CGFloat = 44
        /// The longest line of type.reading text, in characters: CSS takes calc(var(--size-reading-measure) * 1ch); a count, so it has no unit
        static let readingMeasure: Double = 68
        enum Progress {
            static let height: CGFloat = 6
            static let radius: CGFloat = 3
            static let width: CGFloat = 240
        }
        enum NotificationPanel {
            static let width: CGFloat = 400
            static let inset: CGFloat = 18
            static let header: CGFloat = 11
            static let media: CGFloat = 60
            static let mediaGap: CGFloat = 14
            /// Drop's shipped panel card
            static let detailsPadY: CGFloat = 12
            /// Drop's shipped panel card
            static let detailsRowGap: CGFloat = 8
        }
        enum AppWindow {
            static let width: CGFloat = 440
            static let column: CGFloat = 376
            static let media: CGFloat = 96
            static let detailRowGap: CGFloat = 24
        }
        enum MainWindow {
            static let width: CGFloat = 980
            static let height: CGFloat = 700
            static let sidebarWidth: CGFloat = 240
            static let sidebarRowWidth: CGFloat = 216
            static let sidebarRowHeight: CGFloat = 29
            static let statusCapsuleHeight: CGFloat = 40
            static let brandY: CGFloat = 42
            static let headerY: CGFloat = 20
        }
        enum SettingsWindow {
            static let width: CGFloat = 560
            static let maxHeight: CGFloat = 720
            static let titleTop: CGFloat = 40
        }
        enum SettingsRow {
            static let switchHeight: CGFloat = 48
            static let selectHeight: CGFloat = 52
            static let captionSwitchHeight: CGFloat = 58.5
            static let disclosureHeight: CGFloat = 41
            static let listItemHeight: CGFloat = 44
        }
        enum Sheet {
            static let width: CGFloat = 560
            static let height: CGFloat = 480
            static let confirmationWidth: CGFloat = 420
        }
        enum MenuBarPanel {
            static let width: CGFloat = 240
            static let rowMinHeight: CGFloat = 24
        }
        enum Onboarding {
            static let width: CGFloat = 600
            static let height: CGFloat = 480
            static let textWidth: CGFloat = 420
            static let bottomInset: CGFloat = 40
            static let artIcon: CGFloat = 120
            static let artMaxHeight: CGFloat = 190
            static let dot: CGFloat = 6
            static let dotActive: CGFloat = 18
        }
        enum InfoCard {
            static let panelRadius: CGFloat = 10
        }
        enum Chip {
            static let textMin: CGFloat = 11
            static let textMax: CGFloat = 12
        }
        enum GlassToolbar {
            static let band: CGFloat = 54
            static let capsule: CGFloat = 36
            static let buttonWidth: CGFloat = 32
            static let buttonHeight: CGFloat = 28
            static let circle: CGFloat = 36
            static let icon: CGFloat = 15
        }
        enum ModePill {
            static let height: CGFloat = 36
            static let minWidth: CGFloat = 216
            static let icon: CGFloat = 13
        }
        enum MenuPanel {
            static let width: CGFloat = 232
            static let tallRowHeight: CGFloat = 44
            static let headerHeight: CGFloat = 22
            /// Pane's emulator switcher
            static let switcherWidth: CGFloat = 262
            static let submenuWidth: CGFloat = 150
            static let switcherSubmenuWidth: CGFloat = 242
            /// between a tall row's two lines
            static let lineSpacing: CGFloat = 1
        }
        enum InfoPopover {
            /// the ⓘ popover's card, padding included. Fits Pane's and Drop's longest text without a lone last word (measured 2026-12-13)
            static let width: CGFloat = 296
            static let paddingX: CGFloat = 14
            /// 12 pt text at a 1.45 line height
            static let lineSpacing: CGFloat = 5.4
        }
    }
    enum App {
        enum Pane {
            enum Colour {
                /// Pane's colour: signal blue, its palette's actionPrimary (chosen 2026-12-04, after berry). The build fails if it drifts from the palette. Like every app.pane token it reaches every output. Its tile on the artifacts viewer's Apps home.
                static let accent = ThemeColour(light: .init(0x1873B0), dark: .init(0x1873B0), lightContrast: .init(0x125787), darkContrast: .init(0x1873B0))
                /// Pane's light window: paper glass. A recorded deviation from solid light surfaces. 93% keeps textSecondary at 4.5:1 with pure black behind the glass (92% measured 4.496:1).
                static let glassLight = ThemeColour(fixed: .init(0xF4F4F6, alpha: 0.93))
                static let frameBody = ThemeColour(light: .init(0x1F1E25), dark: .init(0x0E0E12), lightContrast: .init(0x1F1E25), darkContrast: .init(0x0E0E12))
                static let frameEdge = ThemeColour(light: .init(0x17161C, alpha: 0.55), dark: .init(0xF4F4F6, alpha: 0.22), lightContrast: .init(0x17161C, alpha: 0.55), darkContrast: .init(0xF4F4F6, alpha: 0.22))
                static let frameButton = ThemeColour(light: .init(0x2B2A32), dark: .init(0x3A3943), lightContrast: .init(0x2B2A32), darkContrast: .init(0x3A3943))
                static let frameButtonNear = ThemeColour(light: .init(0x3A3943), dark: .init(0x4A4953), lightContrast: .init(0x3A3943), darkContrast: .init(0x4A4953))
                static let frameButtonEdge = ThemeColour(light: .init(0xFFFFFF, alpha: 0.22), dark: .init(0xFFFFFF, alpha: 0.26), lightContrast: .init(0xFFFFFF, alpha: 0.5), darkContrast: .init(0xFFFFFF, alpha: 0.55))
                /// The device screen with nothing on it (no emulator, starting, booting). Dark in both modes: a phone that is off.
                static let screenEmpty = ThemeColour(fixed: .init(0x111116))
                /// Behind the live picture, before its first frame arrives.
                static let screenOff = ThemeColour(fixed: .init(0x000000))
                /// Tool outlines and lines. One fixed set: tools draw over the device screen.
                static let toolSelect = ThemeColour(fixed: .init(0x4F7A4A))
                static let toolFill = ThemeColour(fixed: .init(0x4F7A4A, alpha: 0.16))
                /// Distances and snap guides, always dashed.
                static let toolGuide = ThemeColour(fixed: .init(0xB25E00))
                static let toolHalo = ThemeColour(fixed: .init(0xF4F4F6, alpha: 0.9))
                static let toolChip = ThemeColour(fixed: .init(0x17161C, alpha: 0.92))
                static let toolChipText = ThemeColour(fixed: .init(0xF4F4F6))
                static let toolChipEdge = ThemeColour(fixed: .init(0xF4F4F6, alpha: 0.3))
                /// The faint ring inside the frame body's edge.
                static let frameInnerEdge = ThemeColour(light: .init(0xFFFFFF, alpha: 0.08), dark: .init(0xFFFFFF, alpha: 0.06), lightContrast: .init(0xFFFFFF, alpha: 0.08), darkContrast: .init(0xFFFFFF, alpha: 0.06))
                /// The screenshot flash: white in both modes, as the device's own camera flash (captureFlash).
                static let captureFlash = ThemeColour(fixed: .init(0xFFFFFF))
            }
            enum Opacity {
                /// the flash's peak (captureFlash)
                static let captureFlash: Double = 0.5
            }
            enum Shadow {
                /// the notice pill over the device screen
                static let notice = ThemeShadow(colour: ThemeColour(fixed: .init(0x000000, alpha: 0.3)), x: 0, y: 3, blur: 16)
                /// the tool pill under the device
                static let modePill = ThemeShadow(colour: ThemeColour(fixed: .init(0x000000, alpha: 0.1)), x: 0, y: 1, blur: 3)
                /// the inspect card over the device screen
                static let toolCard = ThemeShadow(colour: ThemeColour(fixed: .init(0x000000, alpha: 0.3)), x: 0, y: 8, blur: 20)
                /// Pick colour's loupe
                static let loupe = ThemeShadow(colour: ThemeColour(fixed: .init(0x000000, alpha: 0.35)), x: 0, y: 8, blur: 20)
            }
            enum Motion {
                enum Spring {
                    static let frameButton = ThemeSpring(response: 0.25, dampingFraction: 0.85)
                }
            }
            enum Size {
                /// Pane's confirmation sheets, narrower than size.sheet.confirmationWidth (420) to fit its window. A recorded deviation (tools/design/MIGRATION.md row 13).
                static let confirmationSheetWidth: CGFloat = 355
                enum TitleRow {
                    static let height: CGFloat = 52
                    /// past the traffic lights
                    static let titleLeading: CGFloat = 28
                    static let more: CGFloat = 36
                    /// the title's leading until the window reports where its traffic lights end
                    static let fallbackLeading: CGFloat = 108
                    /// kept clear of the title for More
                    static let trailingPadding: CGFloat = 56
                }
                enum Window {
                    /// a new window opens this far down and right of the one in front
                    static let cascadeStep: CGFloat = 28
                }
                enum Screen {
                    /// above Start on the empty screen: off the scale on purpose (board 3)
                    static let actionGap: CGFloat = 20
                    /// Start on the empty screen, a little wider than a standard capsule (board 3)
                    static let startPaddingX: CGFloat = 20
                }
                enum ErrorCard {
                    static let glyph: CGFloat = 40
                }
                enum TitleButton {
                    static let paddingX: CGFloat = 9
                    static let chevron: CGFloat = 8
                }
                enum Notice {
                    static let height: CGFloat = 28
                }
                /// DeviceStatus: the dot on the switcher's device glyph
                static let statusDot: CGFloat = 8
                enum InfoPopover {
                    /// Settings' ⓘ popover sits this far in from its card's left edge
                    static let leading: CGFloat = 150
                }
                enum Frame {
                    static let bezel: CGFloat = 10
                    static let bodyRadius: CGFloat = 46
                    static let screenRadius: CGFloat = 36
                    static let buttonDepth: CGFloat = 3
                    static let buttonDepthNear: CGFloat = 7
                    static let buttonDepthPressed: CGFloat = 1
                    static let buttonProximity: CGFloat = 24
                    static let buttonHitDepth: CGFloat = 14
                    /// the body's outer hairline
                    static let edgeWidth: CGFloat = 1
                    static let innerEdgeInset: CGFloat = 3
                    static let innerEdgeWidth: CGFloat = 0.5
                    static let buttonEdgeWidth: CGFloat = 0.75
                    static let buttonRadius: CGFloat = 2
                    static let buttonHitOutset: CGFloat = 4
                    enum Power {
                        static let offset: CGFloat = 150
                        static let length: CGFloat = 56
                    }
                    enum VolumeUp {
                        static let offset: CGFloat = 232
                        static let length: CGFloat = 46
                    }
                    enum VolumeDown {
                        static let offset: CGFloat = 278
                        static let length: CGFloat = 46
                    }
                }
                enum Chip {
                    static let height: CGFloat = 20
                    static let paddingX: CGFloat = 7
                    static let outline: CGFloat = 1.5
                }
                enum Tools {
                    /// paper on each side of an outline or line
                    static let halo: CGFloat = 1
                    static let guideDash: CGFloat = 4
                    static let guideGap: CGFloat = 3
                    static let cardWidth: CGFloat = 250
                    static let cardPaddingY: CGFloat = 10
                    static let cardRowGap: CGFloat = 5
                    static let cardColumnGap: CGFloat = 10
                    static let cardKeyWidth: CGFloat = 52
                    /// one line of the card's 11 pt text, for placing the card
                    static let cardLineHeight: CGFloat = 14
                    /// from the outline to the card
                    static let cardGap: CGFloat = 14
                    /// the measured line's end caps
                    static let capLength: CGFloat = 12
                    static let loupeCell: CGFloat = 12
                    static let loupePaperRing: CGFloat = 1.5
                    static let loupeInkRing: CGFloat = 1.5
                    /// from the pointer to the loupe, and the loupe to its chip
                    static let loupeOffset: CGFloat = 14
                    static let swatch: CGFloat = 10
                    static let swatchRadius: CGFloat = 3
                }
            }
        }
        enum Drop {
            enum Colour {
                /// Drop's colour: teal, hue 205, water for an app named Drop. Moss turned round the colour wheel at moss's own OKLCH lightness and chroma (dark: moss-on-dark turned the same way), so the apps read as one family; 4.5:1 with white on it and on paper. Its tile on the artifacts viewer's Apps home (studio/artifacts/boards/tiles-home.html).
                static let accent = ThemeColour(light: .init(0x137B85), dark: .init(0x5ABDC8), lightContrast: .init(0x137B85), darkContrast: .init(0x5ABDC8))
            }
        }
    }
    enum Scale {
        enum Accent {
            /// Step 1 of its accent scale (palette.mjs).
            static let step1 = ThemeColour(light: .init(0xFCFEFC), dark: .init(0x0C100D), lightContrast: .init(0xFCFEFC), darkContrast: .init(0x0C100D))
            /// Step 2 of its accent scale (palette.mjs).
            static let step2 = ThemeColour(light: .init(0xF7FBF7), dark: .init(0x131914), lightContrast: .init(0xF7FBF7), darkContrast: .init(0x131914))
            /// Step 3 of its accent scale (palette.mjs).
            static let step3 = ThemeColour(light: .init(0xEDF5EE), dark: .init(0x1D271F), lightContrast: .init(0xEDF5EE), darkContrast: .init(0x1D271F))
            /// Step 4 of its accent scale (palette.mjs).
            static let step4 = ThemeColour(light: .init(0xE2EEE4), dark: .init(0x253328), lightContrast: .init(0xE2EEE4), darkContrast: .init(0x253328))
            /// Step 5 of its accent scale (palette.mjs).
            static let step5 = ThemeColour(light: .init(0xD6E7D9), dark: .init(0x2A3C2E), lightContrast: .init(0xD6E7D9), darkContrast: .init(0x2A3C2E))
            /// Step 6 of its accent scale (palette.mjs).
            static let step6 = ThemeColour(light: .init(0xC8DDCB), dark: .init(0x304434), lightContrast: .init(0xC2D7C5), darkContrast: .init(0x384D3C))
            /// Step 7 of its accent scale (palette.mjs).
            static let step7 = ThemeColour(light: .init(0xB5CFB9), dark: .init(0x39533E), lightContrast: .init(0xADC7B1), darkContrast: .init(0x435E48))
            /// Step 8 of its accent scale (palette.mjs).
            static let step8 = ThemeColour(light: .init(0x89A685), dark: .init(0x5F7C5B), lightContrast: .init(0x829F7E), darkContrast: .init(0x688664))
            /// Step 9 of its accent scale (palette.mjs).
            static let step9 = ThemeColour(light: .init(0x4C7747), dark: .init(0x89B584), lightContrast: .init(0x477142), darkContrast: .init(0x91BC8B))
            /// Step 10 of its accent scale (palette.mjs).
            static let step10 = ThemeColour(light: .init(0x436C3E), dark: .init(0x96C091), lightContrast: .init(0x3D6639), darkContrast: .init(0x9EC898))
            /// Step 11 of its accent scale (palette.mjs).
            static let step11 = ThemeColour(light: .init(0x41653C), dark: .init(0xA9C9A5), lightContrast: .init(0x365B32), darkContrast: .init(0xB1D1AD))
            /// Step 12 of its accent scale (palette.mjs).
            static let step12 = ThemeColour(light: .init(0x1C2E1A), dark: .init(0xE5F3E3), lightContrast: .init(0x11220F), darkContrast: .init(0xE5F3E3))
        }
        enum Neutral {
            /// Step 1 of its neutral scale (palette.mjs).
            static let step1 = ThemeColour(light: .init(0xFFFFFF), dark: .init(0x0C0E0D), lightContrast: .init(0xFFFFFF), darkContrast: .init(0x0C0E0D))
            /// Step 2 of its neutral scale (palette.mjs).
            static let step2 = ThemeColour(light: .init(0xF9F9F9), dark: .init(0x161816), lightContrast: .init(0xF9F9F9), darkContrast: .init(0x161816))
            /// Step 3 of its neutral scale (palette.mjs).
            static let step3 = ThemeColour(light: .init(0xF2F3F2), dark: .init(0x1F211F), lightContrast: .init(0xF2F3F2), darkContrast: .init(0x1F211F))
            /// Step 4 of its neutral scale (palette.mjs).
            static let step4 = ThemeColour(light: .init(0xEBEDEC), dark: .init(0x262826), lightContrast: .init(0xEBEDEC), darkContrast: .init(0x262826))
            /// Step 5 of its neutral scale (palette.mjs).
            static let step5 = ThemeColour(light: .init(0xE5E7E5), dark: .init(0x2D302E), lightContrast: .init(0xE5E7E5), darkContrast: .init(0x2D302E))
            /// Step 6 of its neutral scale (palette.mjs).
            static let step6 = ThemeColour(light: .init(0xDCDFDC), dark: .init(0x373A38), lightContrast: .init(0xD7DAD7), darkContrast: .init(0x3F413F))
            /// Step 7 of its neutral scale (palette.mjs).
            static let step7 = ThemeColour(light: .init(0xD1D4D1), dark: .init(0x464846), lightContrast: .init(0xCACDCB), darkContrast: .init(0x4F5250))
            /// Step 8 of its neutral scale (palette.mjs).
            static let step8 = ThemeColour(light: .init(0x828583), dark: .init(0x7D817E), lightContrast: .init(0x797C7A), darkContrast: .init(0x868A87))
            /// Step 9 of its neutral scale (palette.mjs).
            static let step9 = ThemeColour(light: .init(0x717572), dark: .init(0x939693), lightContrast: .init(0x686C69), darkContrast: .init(0x9DA09D))
            /// Step 10 of its neutral scale (palette.mjs).
            static let step10 = ThemeColour(light: .init(0x616462), dark: .init(0xA9ADAA), lightContrast: .init(0x585B59), darkContrast: .init(0xB4B7B4))
            /// Step 11 of its neutral scale (palette.mjs).
            static let step11 = ThemeColour(light: .init(0x535754), dark: .init(0xBEC1BE), lightContrast: .init(0x4A4E4B), darkContrast: .init(0xC9CCC9))
            /// Step 12 of its neutral scale (palette.mjs).
            static let step12 = ThemeColour(light: .init(0x191B19), dark: .init(0xEDEFEE), lightContrast: .init(0x0F1110), darkContrast: .init(0xEDEFEE))
        }
    }
}

/// One colour token: a value per appearance, including Increase Contrast.
struct ThemeColour: Sendable {
    struct RGBA: Sendable {
        let hex: UInt32
        let alpha: CGFloat
        init(_ hex: UInt32, alpha: CGFloat = 1) {
            self.hex = hex
            self.alpha = alpha
        }
    }

    let light: RGBA
    let dark: RGBA
    let lightContrast: RGBA
    let darkContrast: RGBA

    init(light: RGBA, dark: RGBA, lightContrast: RGBA, darkContrast: RGBA) {
        self.light = light
        self.dark = dark
        self.lightContrast = lightContrast
        self.darkContrast = darkContrast
    }

    init(fixed: RGBA) {
        self.init(light: fixed, dark: fixed, lightContrast: fixed, darkContrast: fixed)
    }

    /// The dark values in every mode, Increase Contrast kept: for text and controls drawn over
    /// something that is dark whatever the app's mode (a device screen, a photo, a video).
    var alwaysDark: ThemeColour {
        ThemeColour(light: dark, dark: dark, lightContrast: darkContrast, darkContrast: darkContrast)
    }

    var color: Color { Color(platformColor) }
}

#if canImport(AppKit)
    import AppKit

    extension ThemeColour {
        /// Follows the view's appearance, so it changes with dark mode and Increase Contrast.
        var platformColor: NSColor {
            NSColor(name: nil) { appearance in
                let match = appearance.bestMatch(from: [
                    .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
                ])
                switch match {
                case .darkAqua: return NSColor(self.dark)
                case .accessibilityHighContrastAqua: return NSColor(self.lightContrast)
                case .accessibilityHighContrastDarkAqua: return NSColor(self.darkContrast)
                default: return NSColor(self.light)
                }
            }
        }
    }

    extension NSColor {
        fileprivate convenience init(_ value: ThemeColour.RGBA) {
            let channel = { (shift: UInt32) in CGFloat((value.hex >> shift) & 0xFF) / 255 }
            self.init(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: value.alpha)
        }
    }
#elseif canImport(UIKit)
    import UIKit

    extension ThemeColour {
        /// Follows the trait collection, so it changes with dark mode and Increase Contrast.
        var platformColor: UIColor {
            UIColor { traits in
                let dark = traits.userInterfaceStyle == .dark
                let contrast = traits.accessibilityContrast == .high
                switch (dark, contrast) {
                case (true, true): return UIColor(self.darkContrast)
                case (true, false): return UIColor(self.dark)
                case (false, true): return UIColor(self.lightContrast)
                case (false, false): return UIColor(self.light)
                }
            }
        }
    }

    extension UIColor {
        fileprivate convenience init(_ value: ThemeColour.RGBA) {
            let channel = { (shift: UInt32) in CGFloat((value.hex >> shift) & 0xFF) / 255 }
            self.init(red: channel(16), green: channel(8), blue: channel(0), alpha: value.alpha)
        }
    }
#endif

/// A SwiftUI spring by its response and damping fraction.
struct ThemeSpring: Sendable {
    let response: Double
    let dampingFraction: Double
    var animation: Animation { .spring(response: response, dampingFraction: dampingFraction) }
}

/// One step of the type scale.
struct ThemeType: Sendable {
    enum Family: Sendable { case system, rounded, mono, brand }

    let size: CGFloat
    let weight: SwiftUI.Font.Weight
    let family: Family
    var tracking: CGFloat = 0

    /// The brand family needs the app to have registered Manrope; until then this is the system font.
    var font: SwiftUI.Font {
        switch family {
        case .system: .system(size: size, weight: weight)
        case .rounded: .system(size: size, weight: weight, design: .rounded)
        case .mono: .system(size: size, weight: weight, design: .monospaced)
        case .brand: .custom(ThemeTokens.Fonts.Family.brand, size: size).weight(weight)
        }
    }
}

/// A shadow for surfaces the system doesn't shadow itself.
struct ThemeShadow: Sendable {
    let colour: ThemeColour
    let x: CGFloat
    let y: CGFloat
    let blur: CGFloat
}
