import AppKit
import SwiftUI
import PerchCore

enum EarsContent: Equatable {
    case none
    case focus(text: String, paused: Bool)
    case music
}

/// Owns the notch panel: where it sits, whether it's open, and what shows beside the notch.
@MainActor @Observable final class NotchController {
    private(set) var isOpen = false
    private(set) var ears: EarsContent = .none { didSet { if oldValue != ears, !isOpen { layoutClosed() } } }
    /// The focus timer wins over music.
    var focusEars: EarsContent = .none { didSet { updateEars() } }
    var musicPlaying = false { didSet { updateEars() } }
    private func updateEars() { ears = focusEars != .none ? focusEars : (musicPlaying ? .music : .none) }
    var openSize = CGSize(width: 640, height: 380) { didSet { if isOpen { layoutOpen() } } }
    /// Size of the closed black shape (notch plus ears).
    private(set) var closedSize = CGSize(width: 200, height: 32)
    /// Horizontal offset of the notch centre from the window centre (non-zero when the open panel is clamped).
    private(set) var shapeOffsetX: CGFloat = 0
    /// Bumped on every open so views can grab focus.
    private(set) var openCount = 0
    /// Called when the user clicks an ear.
    var onEarTap: (() -> Void)?

    static let earWidth: CGFloat = 80

    @ObservationIgnored let panel = NotchPanel()
    @ObservationIgnored private var screen: NSScreen?
    @ObservationIgnored private var notch: CGRect = .zero
    @ObservationIgnored private var monitors: [Any] = []
    @ObservationIgnored private var closeWork: DispatchWorkItem?

    init<Content: View>(@ViewBuilder content: (NotchController) -> Content) {
        panel.allowsKey = { [weak self] in self?.isOpen ?? false }
        let host = FirstMouseHostingView(rootView: AnyView(content(self)))
        host.sizingOptions = []
        panel.contentView = host
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenChanged() }
        }
        screen = Self.homeScreen()
        layoutClosed()
        panel.orderFrontRegardless()
    }

    // MARK: Open / close

    func toggle() { isOpen ? close() : open() }

    /// `takeFocus: false` shows the panel without taking the keyboard (used by alerts, so
    /// typing in another app is never hijacked). A click or ⌥N gives it focus.
    func open(takeFocus: Bool = true) {
        closeWork?.cancel()
        screen = Self.screenUnderPointer() ?? Self.homeScreen()
        layoutOpen()
        withAnimation(Theme.spring) { isOpen = true }   // must precede makeKey: canBecomeKey checks isOpen
        panel.orderFrontRegardless()
        if takeFocus {
            panel.makeKey()
            openCount += 1
        }
        installMonitors()
    }

    func close() {
        guard isOpen else { return }
        removeMonitors()
        withAnimation(Theme.spring) { isOpen = false }
        panel.resignKey()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isOpen else { return }
                self.screen = Self.homeScreen()
                self.layoutClosed()
            }
        }
        closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    // MARK: Layout

    private func computeNotch(on screen: NSScreen) -> CGRect {
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return NotchGeometry.notchRect(screenFrame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                                       auxLeft: screen.auxiliaryTopLeftArea, auxRight: screen.auxiliaryTopRightArea,
                                       menuBarHeight: menuBar > 0 ? menuBar : NSStatusBar.system.thickness).rect
    }

    private func layoutClosed() {
        guard let screen else { return }
        notch = computeNotch(on: screen)
        let ear = ears == .none ? 0 : Self.earWidth
        let frame = notch.insetBy(dx: -ear, dy: 0)
        closedSize = frame.size
        shapeOffsetX = 0
        panel.setFrame(frame, display: true)
    }

    private func layoutOpen() {
        guard let screen else { return }
        notch = computeNotch(on: screen)
        let ear = ears == .none ? 0 : Self.earWidth
        closedSize = CGSize(width: notch.width + 2 * ear, height: notch.height)
        let size = CGSize(width: max(openSize.width, closedSize.width), height: openSize.height)
        let frame = NotchGeometry.openFrame(notch: notch, size: size, screenFrame: screen.frame)
        shapeOffsetX = notch.midX - frame.midX
        panel.setFrame(frame, display: true)
    }

    private func screenChanged() {
        if isOpen { layoutOpen() } else { screen = Self.homeScreen(); layoutClosed() }
    }

    // MARK: Screens

    /// The built-in (notched) screen if present, else the main screen.
    static func homeScreen() -> NSScreen? {
        // Fallback is the primary display (stable), not NSScreen.main (follows keyboard focus).
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first
    }

    static func screenUnderPointer() -> NSScreen? {
        let p = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) }
    }

    // MARK: Dismissal monitors

    private func installMonitors() {
        removeMonitors()
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
            guard let self, self.isOpen, event.keyCode == 53 else { return event } // Esc
            MainActor.assumeIsolated { self.close() }
            return nil
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown], handler: { [weak self] event in
            // Clicks in Perch's regular windows (Settings) close the panel. Popovers, menus and the
            // file picker belong to the panel's own interactions, so clicks there must not close it.
            if let self, let w = event.window, w !== self.panel, w.styleMask.contains(.titled), !(w is NSPanel) {
                MainActor.assumeIsolated { self.close() }
            }
            return event
        }) { monitors.append(m) }
    }

    private func removeMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }
}
