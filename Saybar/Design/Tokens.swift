import AppKit
import SwiftUI

/// Design tokens. Views use these and nothing else for colour, size and motion.
enum Tokens {

    // MARK: Colour

    enum Palette {
        static let accent = Color("AccentColor")
        static let accentInk = Color("AccentInk")
        static let surfaceSolid = Color("SurfaceSolid")
        static let ink = Color("Ink")
        /// Quiet text keeps 4.5:1 on cards and glass; 60% fell short on light cards.
        static let quietOpacity: Double = 0.7
        static let inkQuiet = ink.opacity(quietOpacity)
        static let hairline = Color("Hairline")
        static let danger = Color(nsColor: .systemRed)
        static let floatingShadow = Color.black.opacity(0.18)
        static let shimmerHighlight = ink.opacity(0.12)

        // The scene and what sits on it
        static let sceneBase = Color("SceneBase")
        static let sceneBaseNS = NSColor(named: "SceneBase") ?? .windowBackgroundColor
        /// Quiet text straight on the scene: stronger than `inkQuiet` so it keeps 4.5:1 over blooms.
        static let sceneQuietOpacity: Double = 0.86
        static let inkOnSceneQuiet = ink.opacity(sceneQuietOpacity)
        static let selectionNeutral = ink.opacity(0.1)
        static let selectionTintOpacity: Double = 0.3
        static let hoverFill = ink.opacity(0.06)
        static let badgeFill = ink.opacity(0.08)
        static let dangerFillOpacity: Double = 0.12
        /// The glow on marigold things that are alive: the waveform and the toast's bar.
        static let accentGlowOpacity: Double = 0.7
        static let highContrastEdge = ink.opacity(0.5)

        // Note cards: a veil over the scene that keeps text readable.
        static let cardFill = Color("CardFill")
        static let cardFillNS = NSColor(named: "CardFill") ?? .controlBackgroundColor
        static let cardFillOpacity: Double = 0.72
        static let cardHoverOpacity: Double = 0.84
        /// How much of the category colour tints a selected card.
        static let cardSelectedTint: Double = 0.14
        static let cardEdgeGlowOpacity: Double = 0.35
        static let cardFlashOpacity: Double = 0.4

        static let categoryCount = 8

        static func category(_ index: Int) -> Color {
            let slot = ((index % categoryCount) + categoryCount) % categoryCount
            return Color("Category\(slot + 1)")
        }

        // AppKit equivalents for text views.
        static let inkNS = NSColor(named: "Ink") ?? .labelColor
        static let accentNS = NSColor(named: "AccentColor") ?? .controlAccentColor
        static let hairlineNS = NSColor(named: "Hairline") ?? .separatorColor

        static func categoryNS(_ index: Int) -> NSColor {
            let slot = ((index % categoryCount) + categoryCount) % categoryCount
            return NSColor(named: "Category\(slot + 1)") ?? .systemGray
        }

        /// A colour's sRGB components in light or dark appearance, for the scene's arithmetic.
        static func sRGB(_ color: NSColor, dark: Bool) -> SIMD3<Double> {
            var components = SIMD3<Double>(0, 0, 0)
            NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
                if let resolved = color.usingColorSpace(.sRGB) {
                    components = SIMD3(Double(resolved.redComponent), Double(resolved.greenComponent), Double(resolved.blueComponent))
                }
            }
            return components
        }
    }

    // MARK: Type: the system font's rounded design throughout

    enum Typography {
        static let displaySize: CGFloat = 30
        static let titleSize: CGFloat = 22
        static let noteLargeSize: CGFloat = 20
        static let noteSize: CGFloat = 17
        static let nameSize: CGFloat = 14
        static let controlSize: CGFloat = 14
        static let captionSize: CGFloat = 12

        static let display = Font.system(size: displaySize, weight: .bold, design: .rounded)
        static let title = Font.system(size: titleSize, weight: .bold, design: .rounded)
        static let noteLarge = Font.system(size: noteLargeSize, weight: .medium, design: .rounded)
        static let note = Font.system(size: noteSize, design: .rounded)
        static let name = Font.system(size: nameSize, weight: .semibold, design: .rounded)
        static let control = Font.system(size: controlSize, weight: .medium, design: .rounded)
        static let caption = Font.system(size: captionSize, weight: .medium, design: .rounded)

        static let noteNS = rounded(.systemFont(ofSize: noteSize))
        static let graphLabelNS = rounded(.systemFont(ofSize: nameSize, weight: .semibold))

        private static func rounded(_ font: NSFont) -> NSFont {
            font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: font.pointSize) } ?? font
        }
    }

    // MARK: Shape and spacing

    enum Metrics {
        static let unit: CGFloat = 4
        static let floatingRadius: CGFloat = 28
        static let cardRadius: CGFloat = 18
        /// Buttons and fields.
        static let controlHeight: CGFloat = 34
        static let floatingPadding: CGFloat = 16
        static let shadowRadius: CGFloat = 18
        static let shadowY: CGFloat = 6
        /// Transparent room around a floating surface so its shadow is not clipped by the window.
        static let shadowMargin: CGFloat = 28

        // Toast
        static let toastWidth: CGFloat = 340
        static let toastEdgeInset: CGFloat = 16
        static let toastSpacing: CGFloat = 8
        static let toastRowSpacing: CGFloat = 8
        static let progressBarHeight: CGFloat = 4
        static let accentGlowRadius: CGFloat = 4
        static let chipHeight: CGFloat = 26
        static let chipDot: CGFloat = 7
        static let chipHorizontalPadding: CGFloat = 10
        static let chipShimmerWidth: CGFloat = 72
        static let closeControlSize: CGFloat = 20
        static let closeGlyphSize: CGFloat = 9
        static let pickerWidth: CGFloat = 220
        static let pickerRowHeight: CGFloat = 26
        static let pickerRowSpacing: CGFloat = 2
        static let pickerRowRadius: CGFloat = 8
        static let pickerPadding: CGFloat = 6
        static let pickerMaxHeight: CGFloat = 240
        static let swipeDismissDistance: CGFloat = 80
        static let swipeMinimumDistance: CGFloat = 6
        /// How far the toast follows a drag away from the edge, as a fraction of the drag.
        static let swipeResistance: CGFloat = 0.2
        static let swipePredictedDistance: CGFloat = 160

        // Capture pill and field
        static let capturePillHeight: CGFloat = 56
        static let captureFieldWidth: CGFloat = 560
        static let captureHorizontalPadding: CGFloat = 22
        static let captureTopInset: CGFloat = 80
        static let captureMaxLines = 5
        static let voicePillWidth: CGFloat = 360
        static let voicePillTopInset: CGFloat = 8
        static let wordsFadeFraction: CGFloat = 0.18

        // Waveform
        static let waveformBarCount = 7
        static let waveformBarWidth: CGFloat = 4
        static let waveformBarSpacing: CGFloat = 3
        static let waveformMinHeight: CGFloat = 3
        static let waveformMaxHeight: CGFloat = 22

        // Accent pill button (toast actions)
        static let actionButtonHorizontalPadding: CGFloat = 10

        // Notes window
        static let windowDefaultWidth: CGFloat = 1_180
        static let windowDefaultHeight: CGFloat = 760
        static let windowMinWidth: CGFloat = 760
        static let windowMinHeight: CGFloat = 460
        static let sidebarMinWidth: CGFloat = 220
        static let sidebarIdealWidth: CGFloat = 250
        static let sidebarMaxWidth: CGFloat = 300
        static let sidebarRowHeight: CGFloat = 36
        static let sidebarRowSpacing: CGFloat = 2
        static let sidebarRowPadding: CGFloat = 12
        static let sidebarPadding: CGFloat = 10
        static let sidebarIconWidth: CGFloat = 18
        static let sidebarSectionGap: CGFloat = 18
        static let beadSize: CGFloat = 10
        static let beadGlowRadius: CGFloat = 5
        static let badgeHeight: CGFloat = 20
        static let badgeHorizontalPadding: CGFloat = 7
        static let dashedLineWidth: CGFloat = 1.2
        static let dashPattern: [CGFloat] = [4, 3]
        static let contentHorizontalPadding: CGFloat = 28
        static let headerTopPadding: CGFloat = 8
        static let headerBottomPadding: CGFloat = 12
        static let rowVerticalPadding: CGFloat = 6
        static let rowLineLimit = 3

        // Note cards and the list column
        static let cardPadding: CGFloat = 16
        static let cardSpacing: CGFloat = 10
        static let listColumnMaxWidth: CGFloat = 720
        /// In a narrow window the column keeps this width and the detail card overlaps it.
        static let listColumnMinWidth: CGFloat = 380
        static let listBottomPadding: CGFloat = 28
        static let dayHeaderTopPadding: CGFloat = 26
        static let dayHeaderBottomPadding: CGFloat = 10
        static let cardEdgeWidth: CGFloat = 3
        static let cardEdgeInset: CGFloat = 14
        static let cardEdgeGlowWidth: CGFloat = 28
        static let cardRingWidth: CGFloat = 2

        // Floating detail card
        static let detailCardWidth: CGFloat = 360
        static let detailCardInset: CGFloat = 12
        static let editorMinHeight: CGFloat = 60
        static let editorMaxHeight: CGFloat = 280
        /// TextEditor's own inset around its text, so a hidden copy can size it.
        static let editorTextInset: CGFloat = 5
        static let relatedCardRadius: CGFloat = 14
        static let relatedCardPadding: CGFloat = 10

        // Mascot sizes
        static let emptyMascotSize: CGFloat = 120
        static let welcomeMascotSize: CGFloat = 76
        static let aboutMascotSize: CGFloat = 48

        // Empty states
        static let keyCapHeight: CGFloat = 30
        static let keyCapPadding: CGFloat = 10
        static let keyCapRadius: CGFloat = 8
        static let tagHeight: CGFloat = 24
        static let tagDot: CGFloat = 7
        static let tagHorizontalPadding: CGFloat = 9
        static let pillSwitchHeight: CGFloat = 34
        static let pillSwitchPadding: CGFloat = 16
        static let pillSwitchInset: CGFloat = 3
        static let disabledOpacity: Double = 0.4
        static let smallControlSize: CGFloat = 18

        // Settings
        static let settingsWidth: CGFloat = 580
        static let settingsPadding: CGFloat = 28
        /// Room for the window's buttons above the title.
        static let settingsTopPadding: CGFloat = 44

        // Welcome window
        static let welcomeWidth: CGFloat = 560
        static let welcomeDemoHeight: CGFloat = 150
        static let welcomeStepDot: CGFloat = 7
        static let demoPillWidth: CGFloat = 300
        static let demoToastWidth: CGFloat = 260

        // Graph
        static let graphNoteDiameter: CGFloat = 6
        static let graphNoteHoverDiameter: CGFloat = 9
        static let graphHubMinDiameter: CGFloat = 22
        static let graphHubMaxDiameter: CGFloat = 44
        /// A hub reaches its largest size at this many notes.
        static let graphHubFullAt = 40
        /// Sprite size against the dot or orb it surrounds: the rest is glow.
        static let graphNoteGlowScale: CGFloat = 3
        static let graphHubBloomScale: CGFloat = 2.2
        static let graphNoteGlowAlpha: CGFloat = 0.4
        static let graphHubBloomAlpha: CGFloat = 0.5
        /// Pixels per point when sprites are drawn, so they stay sharp when zoomed in.
        static let graphNoteSpriteScale: CGFloat = 8
        static let graphHubSpriteScale: CGFloat = 4
        static let graphSpokeWidth: CGFloat = 1.2
        static let graphSpokeAlpha: CGFloat = 0.7
        static let graphFocusSpokeAlpha: CGFloat = 0.85
        static let graphSparkDiameter: CGFloat = 8
        static let graphDriftAmplitude: Double = 1.5
        static let graphDriftShortestPeriod: Double = 7
        static let graphDriftLongestPeriod: Double = 11
        static let graphPulseScale: CGFloat = 2.2
        static let graphHoverCardMaxWidth: CGFloat = 240
        static let graphHoverCardOffset: CGFloat = 10
        static let graphHoverCardRadius: CGFloat = 14
        static let graphLabelGap: CGFloat = 6
        static let graphLabelPadding: CGFloat = 2
        static let graphSelectionGap: CGFloat = 3
        static let graphSelectionWidth: CGFloat = 2
        static let graphLineWidth: CGFloat = 1
        static let graphDash: CGFloat = 3
        static let graphInboxNoteAlpha: CGFloat = 0.45
        static let graphSuggestedAlpha: CGFloat = 0.45
        static let graphConfirmedAlpha: CGFloat = 0.4
        static let graphDimmedAlpha: CGFloat = 0.15
        static let graphFitMargin: CGFloat = 40
        static let graphMinZoom: CGFloat = 0.05
        static let graphMaxZoom: CGFloat = 6
        static let graphFitMaxZoom: CGFloat = 1.6
        static let graphHitSlop: CGFloat = 4
        static let graphDragThreshold: CGFloat = 3
        static let graphScrollZoomPrecise: CGFloat = 0.01
        static let graphScrollZoomWheel: CGFloat = 0.1
    }

    // MARK: Motion

    enum Motion {
        static let riseDistance: CGFloat = 12
        static let captureEnterScale: CGFloat = 0.96
        static let shimmerBandFraction: CGFloat = 0.6
        static let shimmerStillOpacity: Double = 0.7
        static let enterDuration: TimeInterval = 0.22
        static let leaveDuration: TimeInterval = 0.18
        static let enter = Animation.spring(duration: enterDuration, bounce: 0.25)
        static let leave = Animation.easeIn(duration: leaveDuration)
        static let settle = Animation.spring(duration: 0.28, bounce: 0.15)
        static let fade = Animation.easeOut(duration: 0.15)
        /// Nothing the user sees takes longer than this, except the scene's slow colour ease.
        static let longest: TimeInterval = 0.45

        // Hover and press
        static let pressScale: CGFloat = 0.97
        static let cardPressScale: CGFloat = 0.98
        static let cardArrival = Animation.spring(duration: 0.38, bounce: 0.25)
        static let cardFlash = Animation.easeOut(duration: 0.45)
        /// The detail card grows out of the note it shows, from this scale.
        static let detailRiseScale: CGFloat = 0.25
        static let detailRise = Animation.spring(duration: 0.4, bounce: 0.15)
        static let crossfade = Animation.easeInOut(duration: 0.2)
        /// The capture pill growing out of the menu-bar icon, and collapsing back into it.
        static let pillLaunch = Animation.spring(duration: 0.38, bounce: 0.2)
        static let pillCollapseDuration: TimeInterval = 0.24
        /// How long the menu-bar mascot's eyes stay shut when a note lands.
        static let menuBarBlink: TimeInterval = 0.18
        /// The welcome demo: words arriving, then the toast rising, then a rest before it loops.
        static let demoWordStep: TimeInterval = 0.22
        static let demoToastHold: TimeInterval = 1.6
        static let pillCollapse = Animation.easeIn(duration: pillCollapseDuration)
        static let hoverLift: CGFloat = 1
        static let press = Animation.spring(duration: 0.2, bounce: 0.35)
        static let hover = Animation.easeOut(duration: 0.15)
        static let selectionMove = Animation.spring(duration: 0.32, bounce: 0.2)
        /// The List / Graph thumb: the edge in the direction of travel leads, the other follows,
        /// so the thumb stretches and then settles like liquid.
        static let liquidLead = Animation.spring(duration: 0.24, bounce: 0.15)
        static let liquidFollow = Animation.spring(duration: 0.42, bounce: 0.2)
        static let shimmerPeriod: TimeInterval = 1.2
        static let graphSettleDuration: TimeInterval = 0.3
        // Graph entrance: hubs fade in, then notes bloom outward; all within 450 ms.
        static let graphHubFadeIn: TimeInterval = 0.2
        static let graphBloomStart: TimeInterval = 0.12
        static let graphBloomSpread: TimeInterval = 0.2
        static let graphBloomDuration: TimeInterval = 0.13
        static let graphBloomFromScale: CGFloat = 0.2
        static let graphPulseDuration: TimeInterval = 0.45
        static let graphCentreDuration: TimeInterval = 0.4
        static let graphSparkDuration: TimeInterval = 0.45
        static let graphHoverGrow: TimeInterval = 0.15
        /// One dash length of travel for a suggested link's soft march.
        static let graphDashCycle: TimeInterval = 1.2
    }

    // MARK: Scene

    enum Scene {
        /// One full drift loop.
        static let cyclePeriod: TimeInterval = 75
        /// How far a bloom wanders from its anchor, as a fraction of the window.
        static let drift: Double = 0.07
        static let driftKeyframes = 48
        /// Bloom radius as a fraction of the window's diagonal.
        static let bloomRadius: Double = 0.32
        /// Easing toward a chosen category's colour.
        static let transitionDuration: TimeInterval = 0.6
        static let maxCategoryBlooms = 5
        static let minimumBlooms = 4
        static let darkStrength = ScenePalette.Strength(minimum: 0.24, maximum: 0.38, accent: 0.22)
        static let lightStrength = ScenePalette.Strength(minimum: 0.26, maximum: 0.5, accent: 0.3)
        /// Category colour slots used when there are no categories yet.
        static let defaultBloomSlots = [0, 2, 3, 4]
        static let minimumTextContrast = 4.5
    }

    // MARK: Artwork

    /// Names in the asset catalog.
    enum Artwork {
        /// The idle pose is always drawn from the large image: scaled down, it's sharper than the small one.
        static let mascotIdle = "mascot-idle-large"
        static let mascotListening = "mascot-listening"
        static let mascotDone = "mascot-done"
        static let mascotAsleep = "mascot-asleep"
        /// Template images, so macOS tints them for light and dark menu bars.
        static let menuBarIcon = "menubar-bubble-outline"
        static let menuBarIconFilled = "menubar-bubble-filled"
    }

    // MARK: Timing

    enum Timing {
        static let toastDurations: [TimeInterval] = [3, 5, 8]
        static let defaultToastDuration: TimeInterval = 5
        static let maxVisibleToasts = 3
        static let waveformStep: TimeInterval = 0.08
        static let recentlyDeletedDays = 30
        static let editSaveDelay: TimeInterval = 0.6
        /// A note this new flashes its category colour when it lands or is filed.
        static let cardFlashWindow: TimeInterval = 10
    }
}
