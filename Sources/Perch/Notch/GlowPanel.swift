import AppKit
import SwiftUI
import PerchCore
import PerchUI

/// Whether a glow window is showing its light (its view fades with this).
@MainActor @Observable final class GlowShown {
    var on = false
}

/// Click-through window that sits just below a closed notch and holds its cover glow. It never takes
/// the pointer, the keyboard or focus: everything under it (menu bar items, title bars) stays usable.
/// It is on screen only while the glow shows (and while it fades out), so it costs nothing when idle.
final class GlowPanel: NSPanel {
    let shown = GlowShown()
    /// The notch panel this glow sits directly below.
    weak var anchor: NSWindow?
    /// Bumped on every show/hide, so a fade-out's delayed order-out never hides a glow that came back.
    private var generation = 0
    private var stopped = false
    /// A little longer than the 0.15 s fade-out.
    private static let hideDelay: TimeInterval = 0.25

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        // Same Spaces behaviour as NotchPanel: on every Space, never on full-screen ones.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    /// Allow placement over the menu bar / notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Shows `content` in the panel (sized by the panel, not the content).
    func setContent<Content: View>(_ content: Content) {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        contentView = host
    }

    override func close() {
        stopped = true
        super.close()
    }

    /// Shows or hides the glow whenever `isVisible`'s observed inputs change.
    func follow(_ isVisible: @escaping @MainActor @Sendable () -> Bool) {
        guard !stopped else { return }
        let on = withObservationTracking { isVisible() } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.follow(isVisible) } }
        }
        setShown(on)
    }

    /// Puts a showing glow back directly below its notch panel (after the panel was ordered front).
    func reorder() {
        guard shown.on, let anchor else { return }
        order(.below, relativeTo: anchor.windowNumber)
    }

    /// In: order the window in below the notch, then fade up. Out: fade down, then order the window out.
    private func setShown(_ on: Bool) {
        guard on != shown.on else { return }
        generation += 1
        if on {
            shown.on = true
            reorder()
        } else {
            shown.on = false
            let g = generation
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hideDelay) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.generation == g, !self.shown.on else { return }
                    self.orderOut(nil)
                }
            }
        }
    }
}

/// The cover's colour glowing out from under the closed notch. Shown only while the notch is closed and
/// settled, music is playing, and "Colour from album art" is on and the cover gives a colour — also while
/// a focus timer or meeting countdown holds the ears.
/// The charging moment glows too, in steady green (the charging setting already gates the moment).
struct CoverGlowView: View {
    static func isVisible(controller: NotchController, music: MusicController, look: LookStore) -> Bool {
        glow(controller: controller, music: music, look: look) != .none
    }

    /// The music keeps its glow while a timer or meeting countdown holds the ears.
    static func glow(controller: NotchController, music: MusicController, look: LookStore) -> NotchMoments.Glow {
        let ears: EarsKind = switch controller.ears {
        case .none: .none
        case .music: .music
        case .focus: .focus
        case .meeting: .meeting
        case .charging: .charging
        }
        return NotchMoments.glow(ears: ears, panelOpen: controller.isOpen || controller.closing,
                                 musicPlaying: music.nowPlaying?.isPlaying == true,
                                 hasCoverColour: palette(music: music, look: look) != nil)
    }

    static func palette(music: MusicController, look: LookStore) -> (primary: Color, secondary: Color)? {
        look.settings.coverColour ? ArtPalette.palette(for: music.artwork) : nil
    }

    let shown: GlowShown
    @Environment(NotchController.self) private var controller
    @Environment(MusicController.self) private var music
    @Environment(LookStore.self) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The closed notch's width (ears included). Nil follows the MacBook notch, swell included.
    var notchWidth: CGFloat? = nil

    var body: some View {
        let visible = shown.on
        let charging = if case .charging = controller.ears { true } else { false }
        NotchGlow(color: charging ? Ink.charging : Self.palette(music: music, look: look)?.primary,
                  width: notchWidth ?? controller.closedSize.width, breathing: visible && !charging && !reduceMotion)
            // Out with the open; back in once the close has settled.
            .animation(visible ? .easeOut(duration: 0.3) : .easeOut(duration: 0.15)) { $0.opacity(visible ? 1 : 0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
    }
}
