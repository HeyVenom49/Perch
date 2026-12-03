import SwiftUI

/// The black shape that grows out of the notch, with the panel content (open) or ears (closed).
struct NotchRootView: View {
    @Environment(NotchController.self) private var controller

    var body: some View {
        let open = controller.isOpen
        let size = open ? CGSize(width: max(controller.openSize.width, controller.closedSize.width),
                                 height: controller.openSize.height)
                        : controller.closedSize
        ZStack(alignment: .top) {
            NotchShape(topRadius: open ? 10 : 6, bottomRadius: open ? 22 : 10)
                .fill(Color.black)
            if open {
                PanelContent()
                    .padding(.horizontal, 26)
                    .padding(.top, controller.closedSize.height + 4)
                    .padding(.bottom, 16)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            } else if controller.ears != .none {
                EarsView()
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(NotchShape(topRadius: 6, bottomRadius: 10))
        .onTapGesture {
            guard !open else { return }
            switch controller.ears {        // tapping the ears opens the matching tab
            case .focus: UserDefaults.standard.set(PanelTab.focus.rawValue, forKey: PanelTab.defaultsKey)
            case .music: UserDefaults.standard.set(PanelTab.music.rawValue, forKey: PanelTab.defaultsKey)
            case .none: break
            }
            controller.open()
        }
        .offset(x: open ? 0 : controller.shapeOffsetX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
    }
}

