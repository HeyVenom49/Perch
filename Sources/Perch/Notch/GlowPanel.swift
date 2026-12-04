import AppKit
import SwiftUI
import PerchUI

/// Click-through window that sits just below a closed notch and holds its cover glow. It never takes
/// the pointer, the keyboard or focus: everything under it (menu bar items, title bars) stays usable.
final class GlowPanel: NSPanel {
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

    /// Places the panel directly below `notchPanel` in the window order.
    func orderBelow(_ notchPanel: NSWindow) {
        order(.below, relativeTo: notchPanel.windowNumber)
    }
}

/// The cover's colour glowing out from under the closed notch. Shown only while the notch is closed and
/// settled, music is playing, and "Colour from album art" is on and the cover gives a colour.
struct CoverGlowView: View {
    @Environment(NotchController.self) private var controller
    @Environment(MusicController.self) private var music
    @Environment(LookStore.self) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The closed notch's width (ears included). Nil follows the MacBook notch, swell included.
    var notchWidth: CGFloat? = nil

    var body: some View {
        let palette = look.settings.coverColour ? ArtPalette.palette(for: music.artwork) : nil
        let visible = !controller.isOpen && !controller.closing && controller.ears == .music
            && music.nowPlaying?.isPlaying == true && palette != nil
        NotchGlow(color: palette?.primary, width: notchWidth ?? controller.closedSize.width, breathing: !reduceMotion)
            // Out with the open; back in once the close has settled.
            .animation(visible ? .easeOut(duration: 0.3) : .easeOut(duration: 0.15)) { $0.opacity(visible ? 1 : 0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
    }
}
