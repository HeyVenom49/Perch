import SwiftUI

/// Soft light in the cover's colour, leaking out from behind the closed notch.
public struct NotchGlow: View {
    let color: Color?
    let width: CGFloat
    let breathing: Bool
    @ViewState private var level = 0.775   // mid opacity: what a static render shows

    public init(color: Color?, width: CGFloat, breathing: Bool) {
        self.color = color; self.width = width; self.breathing = breathing
    }

    public var body: some View {
        Ellipse()
            .fill(color ?? .clear)
            .frame(width: width + 40, height: 70)
            .blur(radius: 28)
            .opacity(animates ? level : 0.8)
            .animation(.easeInOut(duration: 0.6), value: color)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { updateBreathing() }
            .onChange(of: animates) { _, _ in updateBreathing() }
    }

    /// Breathing only when asked to and there is light to breathe (no colour → nothing to animate).
    private var animates: Bool { breathing && color != nil }

    /// Starts the breath, or stops it: a plain (non-repeating) animation to the resting level replaces the
    /// repeating one, so nothing keeps ticking while the glow is hidden.
    private func updateBreathing() {
        if animates {
            level = 0.55
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { level = 1 }
        } else {
            withAnimation(.linear(duration: 0.01)) { level = 0.775 }
        }
    }
}
