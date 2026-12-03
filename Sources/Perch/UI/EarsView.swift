import SwiftUI

/// What shows beside the closed notch while a focus timer is active.
struct EarsView: View {
    @Environment(NotchController.self) private var controller
    @Environment(MusicController.self) private var music
    @ViewState private var pulse = false

    var body: some View {
        if case .focus(let text, let paused) = controller.ears {
            HStack(spacing: 0) {
                Image(systemName: "timer")
                    .font(.system(size: Theme.s(12), weight: .semibold))
                    .foregroundStyle(Theme.amber)
                    .opacity(paused ? (pulse ? 0.35 : 1) : 1)
                    .frame(width: NotchController.earWidth - 12)
                Spacer(minLength: 0)
                Text(text)
                    .font(Theme.numeral(size: 12))
                    .foregroundStyle(paused ? Theme.secondary : Theme.amber)
                    .frame(width: NotchController.earWidth - 12)
            }
            .padding(.horizontal, 6)
            .frame(maxHeight: .infinity)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }
            }
        } else if controller.ears == .music {
            HStack(spacing: 0) {
                ArtworkView(image: music.artwork, size: 20)
                    .frame(width: NotchController.earWidth - 12)
                Spacer(minLength: 0)
                LevelBars().frame(width: NotchController.earWidth - 12)
            }
            .padding(.horizontal, 6)
            .frame(maxHeight: .infinity)
        }
    }
}

/// Three bars bouncing gently while music plays.
struct LevelBars: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<3, id: \.self) { i in
                    let phase = t * (2.6 + Double(i) * 0.9) + Double(i) * 1.7
                    Capsule().fill(Theme.amber)
                        .frame(width: 3, height: 5 + 9 * abs(sin(phase)))
                }
            }
            .frame(height: 16)
        }
    }
}
