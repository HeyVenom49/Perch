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
        .onTapGesture { if !open { controller.open() } }
        .offset(x: open ? 0 : controller.shapeOffsetX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
    }
}

/// Placeholder until the tabs land (Task 8).
struct PanelContent: View {
    var body: some View {
        Text("Perch").font(.headline).foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Placeholder until the focus ears land (Task 9).
struct EarsView: View {
    var body: some View { EmptyView() }
}
