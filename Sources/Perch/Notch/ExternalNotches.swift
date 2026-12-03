import AppKit
import SwiftUI
import PerchCore
import PerchUI

/// Draws a virtual notch at the top centre of every display other than the home (built-in) one.
/// Clicking it opens Perch on that display.
@MainActor @Observable final class ExternalNotches {
    var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "externalNotches.enabled"); rebuild() }
    }

    @ObservationIgnored private let controller: NotchController
    @ObservationIgnored private var panels: [NSPanel] = []

    init(controller: NotchController) {
        self.controller = controller
        enabled = UserDefaults.standard.object(forKey: "externalNotches.enabled") as? Bool ?? true
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
        rebuild()
    }

    private func rebuild() {
        panels.forEach { $0.orderOut(nil); $0.close() }
        panels.removeAll()
        guard enabled, let home = NotchController.homeScreen() else { return }
        for screen in NSScreen.screens where screen != home {
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            let rect = NotchGeometry.notchRect(screenFrame: screen.frame, safeAreaTop: 0, auxLeft: nil, auxRight: nil,
                                               menuBarHeight: menuBar > 0 ? menuBar : NSStatusBar.system.thickness).rect
            let panel = NotchPanel()
            let controller = controller
            let host = FirstMouseHostingView(rootView: AnyView(
                NotchPanelShape(top: 6, bottom: 10)
                    .fill(Color.black)
                    .contentShape(NotchPanelShape(top: 6, bottom: 10))
                    .onTapGesture { controller.open() }
                    .dropDestination(for: URL.self) { _, _ in false } isTargeted: { over in
                        if over { controller.openForDrop() }
                    }
                    .help("Open Perch")
            ))
            host.sizingOptions = []
            host.onPointerEntered = { controller.pointerEntered() }
            panel.contentView = host
            panel.setFrame(rect, display: true)
            panel.orderFrontRegardless()
            panels.append(panel)
        }
    }
}
