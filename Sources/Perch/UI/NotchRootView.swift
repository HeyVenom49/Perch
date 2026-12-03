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
            if open {
                PanelRoot()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                        if controller.place == .home { controller.homeHeight = h }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            } else if let ears = earsModel {
                EarsView(model: ears, earWidth: NotchController.earWidth)
                    .transition(.opacity)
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
        case .focus(let text, let paused, let last): .focus(text: text, paused: paused, lastMinute: last)
        case .music: .music(artwork: music.artwork, playing: music.nowPlaying?.isPlaying ?? false)
        }
    }
}
