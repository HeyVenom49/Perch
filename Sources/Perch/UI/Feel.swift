import AppKit
import SwiftUI

/// Perch's motion in one place. Motion explains what happened; with Reduce Motion it becomes plain fades.
@MainActor enum Feel {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The notch growing open, and the panel resizing between places.
    static var open: Animation { reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.76) }
    /// Tucking back into the notch: quicker, no bounce.
    static var close: Animation { reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.3, dampingFraction: 1) }
    /// The closed notch reacting to the pointer, and ears sliding out.
    static var lean: Animation { reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.3, dampingFraction: 0.82) }

    /// Panel content: follows the shape a beat later, settling down into place; leaves quickly.
    static var panelContent: AnyTransition {
        if reduceMotion { return .opacity }
        // Opening and closing mirror each other: the content grows and shrinks with the shape, toward the notch.
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .top))
                .combined(with: .modifier(active: Blur(radius: 4), identity: Blur(radius: 0)))
                .animation(.spring(response: 0.38, dampingFraction: 0.86).delay(0.06)),
            removal: .identity)   // closing is animated in NotchRootView (the content stays until the close ends)
    }

    /// The panel's content on the way out: quicker than the shape, so it's gone before the shape is small.
    static var closeContent: Animation { .easeOut(duration: reduceMotion ? 0.1 : 0.16) }

    /// Switching places inside the open panel.
    static var crossFade: AnyTransition { .opacity.animation(.easeInOut(duration: reduceMotion ? 0.1 : 0.18)) }

    /// Content rising out of a light blur as it arrives.
    private struct Blur: ViewModifier {
        let radius: CGFloat
        func body(content: Content) -> some View { content.blur(radius: radius) }
    }

    /// A light trackpad tap (felt only when a finger is on the trackpad).
    static func tap() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
}
