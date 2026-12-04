import SwiftUI
import PerchCore
import PerchUI

/// The black shape that grows out of the notch, with the panel (open) or the ears (closed).
struct NotchRootView: View {
    @Environment(NotchController.self) private var controller
    @Environment(ShelfService.self) private var shelf
    @Environment(MusicController.self) private var music

    var body: some View {
        let open = controller.isOpen
        let size = open ? controller.openSize : controller.closedSize
        ZStack(alignment: .top) {
            NotchPanelShape(top: open ? 12 : 6, bottom: open ? 32 : 10)
                .fill(Ink.panel)
            if open || controller.closing {
                // Closing: the content shrinks and fades with the shape, mirroring how it arrived.
                PanelRoot()
                    .opacity(open ? 1 : 0)
                    .scaleEffect(open ? 1 : 0.94, anchor: .top)
                    .animation(open ? nil : Feel.closeContent, value: open)
                    .transition(Feel.panelContent)
            } else if let ears = earsModel {
                EarsView(model: ears, earWidth: NotchController.earWidth)
                    .transition(.opacity.animation(.easeOut(duration: 0.2).delay(0.08)))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .contentShape(NotchPanelShape(top: 6, bottom: 10))
        .onTapGesture {
            guard !open else { return }
            controller.open(place: controller.ears == .none ? .home : .playing)   // ears open Playing
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            shelf.add(files)
            controller.navigate(to: .shelf)
            return true
        } isTargeted: { over in
            if over { controller.openForDrop() }
        }
        .offset(x: open ? 0 : controller.shapeOffsetX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
    }

    private var earsModel: EarsModel? {
        switch controller.ears {
        case .none: nil
        case .focus(let text, let paused, let last, let progress): .focus(text: text, paused: paused, lastMinute: last, progress: progress)
        case .music: .music(artwork: music.artwork, playing: music.nowPlaying?.isPlaying ?? false)
        }
    }
}
