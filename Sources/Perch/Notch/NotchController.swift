import AppKit
import SwiftUI
import PerchCore
import PerchUI

enum EarsContent: Equatable {
    case none
    case focus(text: String, paused: Bool, lastMinute: Bool, progress: Double)
    case music
    case charging(percent: Int)
    case meeting(MeetingCountdown)

    /// What the ears draw: music takes the live cover and bars, a meeting its calendar's colour.
    /// Shared by the MacBook notch and every external one.
    @MainActor func model(music: MusicController, audio: AudioLevels) -> EarsModel? {
        switch self {
        case .none: nil
        case .focus(let text, let paused, let last, let progress):
            .focus(text: text, paused: paused, lastMinute: last, progress: progress)
        case .music: .music(artwork: music.artwork, playing: music.nowPlaying?.isPlaying ?? false, levels: audio.levels)
        case .charging(let percent): .charging(percent: percent)
        case .meeting(let m): .meeting(title: m.title, minutes: m.minutes, color: Color(hex: m.colorHex) ?? Ink.secondary)
        }
    }
}

/// The ears beside a closed notch, live with the music and the audio levels. Its own view, so 30 Hz
/// level updates redraw only the ears.
struct LiveEarsView: View {
    @Environment(NotchController.self) private var controller
    @Environment(MusicController.self) private var music
    @Environment(AudioLevels.self) private var audio
    @Environment(LookStore.self) private var look

    var body: some View {
        if let model = controller.ears.model(music: music, audio: audio) {
            EarsView(model: model, earWidth: NotchController.earWidth, coverColour: look.settings.coverColour)
        }
    }
}

/// Owns the notch panel: where it sits, whether it's open, and what shows beside the notch.
@MainActor @Observable final class NotchController {
    private(set) var isOpen = false
    private(set) var ears: EarsContent = .none { didSet { if oldValue != ears, !isOpen { layoutClosed() } } }
    /// The ears' inputs; `EarsKind.winner` picks one (charging > focus > meeting > music).
    var focusEars: EarsContent = .none { didSet { updateEars() } }
    var musicPlaying = false { didSet { updateEars() } }
    /// Battery percent for the 3 s after the Mac is plugged in.
    var chargingEars: Int? { didSet { updateEars() } }
    /// The next meeting within ten minutes (countdown setting on, its alert not on screen).
    var meetingEars: MeetingCountdown? { didSet { updateEars() } }
    private func updateEars() {
        var candidates: [EarsKind] = []
        if chargingEars != nil { candidates.append(.charging) }
        if focusEars != .none { candidates.append(.focus) }
        if meetingEars != nil { candidates.append(.meeting) }
        if musicPlaying { candidates.append(.music) }
        let next: EarsContent = switch EarsKind.winner(candidates) {
        case .none: .none
        case .music: .music
        case .meeting: meetingEars.map { .meeting($0) } ?? .none
        case .focus: focusEars
        case .charging: chargingEars.map { .charging(percent: $0) } ?? .none
        }
        if next != ears { ears = next }
    }
    /// Where you are in the open panel.
    private(set) var place: Place = .home
    /// Home hugs its content; RootView reports the measured height.
    private(set) var homeHeight: CGFloat = Place.home.height

    /// Home measured a new height (content or an alert changed): spring to it like every other resize.
    func setHomeHeight(_ h: CGFloat) {
        guard abs(h - homeHeight) > 0.5 else { return }
        let growing = h > homeHeight
        withAnimation(Feel.open) { homeHeight = h }
        if isOpen, place == .home, !showingWelcome { resizeWindow(growing: growing) }
    }

    /// While open, the window stays at its full height and only the shape animates inside it (resizing a window
    /// mid-animation makes macOS draw the content in the wrong place for a few frames). It grows only if Home
    /// ever needs more room than the tallest place.
    private func resizeWindow(growing: Bool) {
        if growing, openWindowHeight > panel.frame.height { layoutOpen() }
        updateClickThrough()
    }

    private var openWindowHeight: CGFloat { max(Place.today.height, homeHeight, openSize.height) }

    /// The black shape's rectangle on screen while open.
    private var shapeFrame: NSRect {
        let f = panel.frame
        let w = openSize.width, h = openSize.height
        return NSRect(x: f.midX + shapeOffsetX - w / 2, y: f.maxY - h, width: w, height: h)
    }

    /// The empty part of the open window lets clicks through to whatever is underneath.
    private func updateClickThrough() {
        let through = isOpen && !NSMouseInRect(NSEvent.mouseLocation, shapeFrame, false)
        if panel.ignoresMouseEvents != through { panel.ignoresMouseEvents = through }
    }
    /// Something in the panel wants Esc for itself (renaming a task).
    @ObservationIgnored var escCapture = 0
    /// Opens the Settings window (set by the app delegate).
    @ObservationIgnored var openSettings: () -> Void = {}
    /// Opens Settings on a given pane (set by the app delegate).
    @ObservationIgnored var openSettingsPane: (SettingsPane) -> Void = { _ in }
    /// The first-run welcome is showing (until it's finished).
    var showingWelcome = !UserDefaults.standard.bool(forKey: "welcome.done") {
        didSet { if isOpen { layoutOpen() } }
    }
    var openSize: CGSize {
        CGSize(width: 720, height: showingWelcome ? Place.today.height : (place == .home ? homeHeight : Place.today.height))
    }

    /// Opens the panel on the welcome (Settings → "Show welcome again").
    /// The welcome's place, kept while the panel closes and reopens (a permission prompt takes focus).
    var welcome = WelcomeFlow()

    func showWelcome() {
        welcome.restart()
        showingWelcome = true
        open()
    }

    func finishWelcome() {
        welcome.restart()
        UserDefaults.standard.set(true, forKey: "welcome.done")
        withAnimation(Self.spring) { showingWelcome = false }
        if isOpen { layoutOpen() }
    }
    var notchWidth: CGFloat { notch.width }
    static var spring: Animation { Feel.open }
    /// The pointer is resting on the closed notch: it swells a little before opening.
    private(set) var leaning = false
    /// The panel is animating closed: its content stays on screen (fading with the shape) until the close finishes.
    private(set) var closing = false
    @ObservationIgnored private var closedLayoutGeneration = 0
    /// Size of the closed black shape (notch plus ears).
    private(set) var closedSize = CGSize(width: 200, height: 32)
    /// Horizontal offset of the notch centre from the window centre (non-zero when the open panel is clamped).
    private(set) var shapeOffsetX: CGFloat = 0
    /// Bumped on every open so views can grab focus.
    private(set) var openCount = 0
    /// Whether the panel has the keyboard (you clicked in or used ⌥N). False while only hovering.
    private(set) var hasKeyboard = false
    /// True once the panel had the keyboard during this open (editors stay editable after that).
    private(set) var hadKeyboardThisOpen = false
    /// Open when the pointer rests on the notch (Settings).
    var hoverEnabled = UserDefaults.standard.object(forKey: "hover.enabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(hoverEnabled, forKey: "hover.enabled") }
    }
    static let hoverDelay: TimeInterval = 0.25
    static let leaveDelay: TimeInterval = 0.4

    static let earWidth: CGFloat = 80

    @ObservationIgnored let panel = NotchPanel()
    /// The cover glow under the closed notch (its content is set by the app delegate).
    @ObservationIgnored let glowPanel = GlowPanel()
    @ObservationIgnored private var screen: NSScreen?
    @ObservationIgnored private var notch: CGRect = .zero
    @ObservationIgnored private var monitors: [Any] = []
    @ObservationIgnored private var closeWork: DispatchWorkItem?
    @ObservationIgnored private var hoverWork: DispatchWorkItem?
    @ObservationIgnored private var leaveTimer: Timer?
    @ObservationIgnored private var outsideSince: Date?
    /// True while the panel is open only because the pointer is over it.
    @ObservationIgnored private var openedByHover = false
    /// After a close with the pointer still on the notch, wait until it leaves before hover can reopen.
    @ObservationIgnored private var hoverSuppressedUntilLeave = false
    /// A system window Perch opened (AirDrop picker) is in use: clicks there mustn't close the panel.
    static var systemWindowActive = false
    /// A context menu from the panel is open (it sits outside the panel's frame).
    @ObservationIgnored private var menuOpen = false

    init<Content: View>(@ViewBuilder content: (NotchController) -> Content) {
        panel.allowsKey = { [weak self] in self?.isOpen ?? false }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(forName: name, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.hasKeyboard = self.panel.isKeyWindow
                    if self.hasKeyboard { self.hadKeyboardThisOpen = true }
                }
            }
        }
        let host = FirstMouseHostingView(rootView: AnyView(content(self)))
        host.sizingOptions = []
        host.onPointerEntered = { [weak self] in self?.pointerEntered() }
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil,
                                               queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.menuOpen = true } }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuOpen = false; self?.outsideSince = nil }
        }
        panel.contentView = host
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenChanged() }
        }
        screen = Self.homeScreen()
        layoutClosed()
        orderFront()
    }

    /// Fills the glow window under the closed notch; it shows whenever `isVisible` says so.
    func setGlow<Content: View>(_ content: Content, isVisible: @escaping @MainActor @Sendable () -> Bool) {
        glowPanel.anchor = panel
        glowPanel.setContent(content)
        glowPanel.follow(isVisible)
    }

    /// Brings the notch to the front, with its glow directly below it.
    private func orderFront() {
        panel.orderFrontRegardless()
        glowPanel.reorder()
    }

    // MARK: Open / close

    /// ⌥N: opens; on a hover-opened panel, gives it the keyboard instead of closing it.
    /// Where the ears lead: the timer to Focus, music to Music, a meeting to Up next, charging and nothing to Home.
    var earsPlace: Place {
        switch ears {
        case .none, .charging: .home
        case .focus: .focus
        case .music: .playing
        case .meeting: .upNext
        }
    }

    func toggle() {
        if isOpen && panel.isKeyWindow { close() } else { open(place: isOpen ? place : .home) }
    }

    /// Moves between places, springing the panel to the new size.
    func navigate(to p: Place) {
        guard p != place else { return }
        // The screen being left may hold a text field with input; let it go first, or macOS leaves its
        // text-input helper window behind (and it takes the keyboard).
        releaseTextInput()
        let growing = (p == .home ? homeHeight : Place.today.height) > openSize.height
        withAnimation(Self.spring) { place = p }
        guard isOpen else { return }
        resizeWindow(growing: growing)
    }

    /// Files are being dragged over the notch: open on the Shelf so they can be dropped.
    func openForDrop() {
        guard !isOpen else { return }   // already open (e.g. dragging a clip out): stay where you are
        open(takeFocus: false, place: .shelf)
        startHoverTracking()   // closes again if the drag leaves without dropping
    }

    /// Keeps a hover-opened panel open (e.g. an alert card arrived).
    func holdOpen() { stopHoverTracking() }

    /// `takeFocus: false` shows the panel without taking the keyboard (used by alerts, so
    /// typing in another app is never hijacked). A click or ⌥N gives it focus.
    func open(takeFocus: Bool = true, place target: Place = .home) {
        let wasOpen = isOpen
        closing = false
        if wasOpen { navigate(to: target) } else { place = target }
        closeWork?.cancel()
        hoverWork?.cancel()
        if takeFocus { stopHoverTracking() }   // a click or ⌥N means you want it to stay
        if !wasOpen {   // already open: navigate(to:) handles the resize (with its shrink delay)
            screen = Self.screenUnderPointer() ?? Self.homeScreen()
            layoutOpen()
        }
        withAnimation(Self.spring) { isOpen = true }   // must precede makeKey: canBecomeKey checks isOpen
        orderFront()
        if takeFocus {
            panel.makeKey()
            openCount += 1
        } else {
            // Opened by hover or an alert: no text field may hold input, or macOS shows (and leaves
            // behind) its text-input helper window. SwiftUI assigns a first responder as content
            // appears, so clear it now and again once the content has loaded.
            releaseTextInput()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                MainActor.assumeIsolated { if self?.panel.isKeyWindow == false { self?.releaseTextInput() } }
            }
        }
        installMonitors()
        panel.acceptsMouseMovedEvents = true
        updateClickThrough()
    }

    func close() {
        guard isOpen else { return }
        hadKeyboardThisOpen = false
        stopHoverTracking()
        releaseTextInput()
        if NSMouseInRect(NSEvent.mouseLocation, notch.insetBy(dx: -4, dy: -4), false) {
            hoverSuppressedUntilLeave = true
            startSuppressionWatch()
        }
        removeMonitors()
        closing = true
        withAnimation(Feel.close) { isOpen = false }
        panel.ignoresMouseEvents = false
        panel.resignKey()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isOpen else { return }
                self.closing = false
                self.screen = Self.homeScreen()
                self.layoutClosed()
            }
        }
        closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private func releaseTextInput() {
        // Switch the text system off for the field first, so macOS also removes its typing indicator.
        if let editor = panel.firstResponder as? NSTextView { editor.inputContext?.deactivate() }
        panel.makeFirstResponder(nil)
        NSTextInputContext.current?.discardMarkedText()
    }

    // MARK: Hover

    /// The pointer reached the notch (or an ear, or another display's notch): open after a short rest.
    func pointerEntered() {
        // No hover while a mouse button is held (a drag passing over the notch).
        guard hoverEnabled, !isOpen, !hoverSuppressedUntilLeave, NSEvent.pressedMouseButtons == 0 else { return }
        hoverWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isOpen, self.pointerIsOverNotchArea(), NSEvent.pressedMouseButtons == 0 else { return }
                self.open(takeFocus: false, place: self.earsPlace)
                self.startHoverTracking()
            }
        }
        hoverWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hoverDelay, execute: work)
        // Only this notch swells (not when the pointer is on another display's notch).
        if NSMouseInRect(NSEvent.mouseLocation, panel.frame, false) { setLeaning(true) }
    }

    /// Swells the closed notch while the pointer rests on it; relaxes when it leaves or the panel opens.
    private func setLeaning(_ on: Bool) {
        guard on != leaning else { return }
        leaning = on
        if !isOpen { layoutClosed() }
        if on { watchLean() }
    }

    private func watchLean() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.leaning else { return }
                if self.isOpen || !self.pointerIsOverNotchArea() { self.setLeaning(false) } else { self.watchLean() }
            }
        }
    }

    /// Hover target: the closed notch (with ears) on this screen, or any other display's notch strip.
    private func pointerIsOverNotchArea() -> Bool {
        let p = NSEvent.mouseLocation
        if NSMouseInRect(p, panel.frame, false) { return true }
        // Another display's virtual notch: the strip it occupies at the top centre.
        guard let s = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }),
              !NSMouseInRect(panel.frame.origin, s.frame, false) else { return false }
        let menuBar = max(24, s.frame.maxY - s.visibleFrame.maxY)
        let half = NotchGeometry.virtualNotchWidth / 2 + (ears == .none ? 0 : Self.earWidth)   // ears widen it
        return p.y >= s.frame.maxY - menuBar && abs(p.x - s.frame.midX) <= half
    }

    /// While open by hover: close once the pointer has been outside for `leaveDelay`, unless you
    /// clicked into the panel (it became key) or a button is held (e.g. dragging a clip out).
    private func startHoverTracking() {
        openedByHover = true
        outsideSince = nil
        leaveTimer?.invalidate()
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.checkHover() } }
        RunLoop.main.add(t, forMode: .common)
        leaveTimer = t
    }

    private func checkHover() {
        guard isOpen, openedByHover else { stopHoverTracking(); return }
        if panel.isKeyWindow { stopHoverTracking(); return }   // you clicked in: it stays like a normal open
        if panel.firstResponder is NSText { releaseTextInput() }  // no text input until you click in
        let inside = NSMouseInRect(NSEvent.mouseLocation, shapeFrame.insetBy(dx: -6, dy: -6), false)
        if inside || menuOpen || NSEvent.pressedMouseButtons != 0 { outsideSince = nil; return }
        if outsideSince == nil { outsideSince = Date(); return }
        if Date().timeIntervalSince(outsideSince!) >= Self.leaveDelay { close() }
    }

    private func stopHoverTracking() {
        openedByHover = false
        leaveTimer?.invalidate()
        leaveTimer = nil
        outsideSince = nil
    }

    /// Clears the post-close suppression once the pointer has moved off the notch.
    private func startSuppressionWatch() {
        guard hoverSuppressedUntilLeave else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.pointerIsOverNotchArea() { self.startSuppressionWatch() } else { self.hoverSuppressedUntilLeave = false }
            }
        }
    }

    // MARK: Layout

    private func computeNotch(on screen: NSScreen) -> CGRect {
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return NotchGeometry.notchRect(screenFrame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                                       auxLeft: screen.auxiliaryTopLeftArea, auxRight: screen.auxiliaryTopRightArea,
                                       menuBarHeight: menuBar > 0 ? menuBar : NSStatusBar.system.thickness).rect
    }

    /// How far the closed notch swells under the pointer (each side, and downward).
    static let leanWidth: CGFloat = 6
    static let leanDepth: CGFloat = 3

    private func layoutClosed() {
        guard let screen else { return }
        notch = computeNotch(on: screen)
        let ear = ears == .none ? 0 : Self.earWidth
        let lean = leaning && !isOpen
        var frame = notch.insetBy(dx: -ear - (lean ? Self.leanWidth : 0), dy: 0)
        if lean { frame.origin.y -= Self.leanDepth; frame.size.height += Self.leanDepth }
        shapeOffsetX = 0
        glowPanel.setFrame(GlowGeometry.frame(notch: notch, earWidth: Self.earWidth), display: false)
        closedLayoutGeneration += 1
        let generation = closedLayoutGeneration
        let grows = frame.width > panel.frame.width || frame.height > panel.frame.height
        if grows || isOpen || closedSize == frame.size {
            // Make room first, then let the shape spring out into it (ears slide out, the notch swells).
            setPanelFrame(frame)
            withAnimation(Feel.lean) { closedSize = frame.size }
        } else {
            // Shrink the shape first; shrink the window once it has settled, so nothing is cut off.
            withAnimation(Feel.lean) { closedSize = frame.size }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, !self.isOpen, self.closedLayoutGeneration == generation else { return }
                    self.setPanelFrame(frame)
                }
            }
        }
    }

    private func layoutOpen() {
        guard let screen else { return }
        notch = computeNotch(on: screen)
        let ear = ears == .none ? 0 : Self.earWidth
        closedSize = CGSize(width: notch.width + 2 * ear, height: notch.height)
        let size = CGSize(width: max(openSize.width, closedSize.width), height: openWindowHeight)
        let frame = NotchGeometry.openFrame(notch: notch, size: size, screenFrame: screen.frame)
        shapeOffsetX = notch.midX - frame.midX
        setPanelFrame(frame)
    }

    /// Resizes the window and settles SwiftUI's layout right away, outside any animation. Otherwise the size
    /// change lands in the next animated update and the shape slides in from the window's old centre.
    private func setPanelFrame(_ frame: NSRect) {
        guard frame != panel.frame else { return }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            panel.setFrame(frame, display: false)
            panel.contentView?.layoutSubtreeIfNeeded()
        }
        panel.displayIfNeeded()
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
        // Pointer moves decide whether the empty part of the window takes clicks (see updateClickThrough).
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.updateClickThrough() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] event in
            MainActor.assumeIsolated { self?.updateClickThrough() }
            return event
        }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
            guard let self, self.isOpen, event.keyCode == 53 else { return event } // Esc
            // Esc goes to a popover/menu or a task being renamed first; otherwise: back to Home, then close.
            if event.window !== self.panel || self.escCapture > 0 { return event }
            MainActor.assumeIsolated {
                if self.place != .home { self.navigate(to: .home) } else { self.close() }
            }
            return nil
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown], handler: { [weak self] event in
            // Clicks in Perch's regular windows (Settings) close the panel. Popovers, menus and the
            // file picker belong to the panel's own interactions, so clicks there must not close it.
            if let self, !NotchController.systemWindowActive, let w = event.window, w !== self.panel,
               w.styleMask.contains(.titled), !(w is NSPanel) {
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
