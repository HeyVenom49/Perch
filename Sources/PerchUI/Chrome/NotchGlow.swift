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
            .opacity(breathing ? level : 0.8)
            .animation(.easeInOut(duration: 0.6), value: color)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { startBreathing() }
            .onChange(of: breathing) { _, _ in startBreathing() }
    }

    private func startBreathing() {
        guard breathing else { return }
        level = 0.55
        withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { level = 1 }
    }
}
