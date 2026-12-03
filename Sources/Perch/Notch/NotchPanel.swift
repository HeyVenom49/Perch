import AppKit
import SwiftUI

/// Borderless, non-activating panel that sits over the notch. It only takes keyboard
/// focus while open, never activates Perch, and never appears on full-screen Spaces.
final class NotchPanel: NSPanel {
    var allowsKey: () -> Bool = { false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        // Deliberately no .fullScreenAuxiliary: stay out of full-screen apps.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { allowsKey() }
    override var canBecomeMain: Bool { false }
    /// Allow placement over the menu bar / notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Hosting view that accepts the first click (the app is never active).
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

