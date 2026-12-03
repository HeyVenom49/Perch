import SwiftUI

/// What shows beside the closed notch while a focus timer is active.
struct EarsView: View {
    @Environment(NotchController.self) private var controller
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
        }
    }
}
