import AppKit
import SwiftUI

/// Perch's motion in one place. Motion explains what happened; with Reduce Motion it becomes plain fades.
@MainActor enum Feel {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The notch growing open, and the panel resizing between places.
    static var open: Animation { reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.38, dampingFraction: 0.82) }
    /// Tucking back into the notch: quicker, no bounce.
    static var close: Animation { reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.3, dampingFraction: 1) }
    /// The closed notch reacting to the pointer, and ears sliding out.
    static var lean: Animation { reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.28, dampingFraction: 0.7) }

    /// Panel content: follows the shape a beat later, settling down into place; leaves quickly.
    static var panelContent: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: -6)).combined(with: .scale(scale: 0.985, anchor: .top))
                .animation(.spring(response: 0.34, dampingFraction: 0.86).delay(0.06)),
            removal: .opacity.animation(.easeOut(duration: 0.1)))
    }

    /// Switching places inside the open panel.
    static var crossFade: AnyTransition { .opacity.animation(.easeInOut(duration: reduceMotion ? 0.1 : 0.18)) }

    /// A light trackpad tap (felt only when a finger is on the trackpad).
    static func tap() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
}
