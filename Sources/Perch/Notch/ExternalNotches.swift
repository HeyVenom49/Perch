import AppKit
import SwiftUI
import PerchCore
import PerchUI

/// Draws a virtual notch at the top centre of every display other than the home (built-in) one.
/// It shows the same live display as the MacBook notch (timer, music) and opens Perch on that display.
@MainActor @Observable final class ExternalNotches {
    var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "externalNotches.enabled"); rebuild() }
    }

    @ObservationIgnored private let controller: NotchController
    @ObservationIgnored private let music: MusicController
    @ObservationIgnored private let look: LookStore
    /// Each external panel with its bare notch rect (no ears) and the cover glow below it.
    @ObservationIgnored private var panels: [(panel: NSPanel, notch: CGRect, glow: GlowPanel)] = []

    init(controller: NotchController, music: MusicController, look: LookStore) {
        self.controller = controller
        self.music = music
        self.look = look
        enabled = UserDefaults.standard.object(forKey: "externalNotches.enabled") as? Bool ?? true
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
        rebuild()
        followEars()
    }

    /// Ears appear/disappear on the MacBook → every external notch widens/narrows with them.
    private func followEars() {
        withObservationTracking { _ = controller.ears } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.layout(); self?.followEars() } }
        }
    }

    private func layout() {
        let ear = controller.ears == .none ? 0 : NotchController.earWidth
        for p in panels { p.panel.setFrame(p.notch.insetBy(dx: -ear, dy: 0), display: true) }
    }

    private func rebuild() {
        panels.forEach { p in
            for w in [p.panel, p.glow] as [NSWindow] { w.orderOut(nil); w.close() }
        }
        panels.removeAll()
        guard enabled, let home = NotchController.homeScreen() else { return }
        for screen in NSScreen.screens where screen != home {
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            let rect = NotchGeometry.notchRect(screenFrame: screen.frame, safeAreaTop: 0, auxLeft: nil, auxRight: nil,
                                               menuBarHeight: menuBar > 0 ? menuBar : NSStatusBar.system.thickness).rect
            let panel = NotchPanel()
            let controller = controller
            let host = FirstMouseHostingView(rootView: AnyView(
                ExternalNotchView().environment(controller).environment(music)
            ))
            host.sizingOptions = []
            host.onPointerEntered = { controller.pointerEntered() }
            panel.contentView = host
            let glow = GlowPanel()
            glow.anchor = panel
            glow.setFrame(GlowGeometry.frame(notch: rect, earWidth: NotchController.earWidth), display: false)
            // External notches don't swell: the glow is as wide as the notch with its ears.
            glow.setContent(CoverGlowView(shown: glow.shown, notchWidth: rect.width + 2 * NotchController.earWidth)
                .environment(controller).environment(music).environment(look))
            panels.append((panel, rect, glow))
        }
        layout()
        let controller = controller, music = music, look = look
        for p in panels {
            p.panel.orderFrontRegardless()
            p.glow.follow { CoverGlowView.isVisible(controller: controller, music: music, look: look) }
        }
    }
}

/// The external notch: black shape plus the shared live display.
private struct ExternalNotchView: View {
    @Environment(NotchController.self) private var controller
    @Environment(MusicController.self) private var music

    var body: some View {
        ZStack {
            NotchPanelShape(top: 6, bottom: 10).fill(Ink.panel)
            if let model = ears {
                EarsView(model: model, earWidth: NotchController.earWidth).transition(.opacity)
            }
        }
        .contentShape(NotchPanelShape(top: 6, bottom: 10))
        .onTapGesture { controller.open(place: controller.earsPlace) }
        .dropDestination(for: URL.self) { _, _ in false } isTargeted: { over in
            if over { controller.openForDrop() }
        }
        .help("Open Perch")
        .preferredColorScheme(.dark)
    }

    private var ears: EarsModel? {
        switch controller.ears {
        case .none: nil
        case .focus(let text, let paused, let last, let progress): .focus(text: text, paused: paused, lastMinute: last, progress: progress)
        case .music: .music(artwork: music.artwork, playing: music.nowPlaying?.isPlaying ?? false, levels: nil)
        }
    }
}
