import AppKit

/// Whether anyone can see the notch right now: displays awake, session unlocked, and whether the home
/// (built-in) display is showing a full-screen app, where the notch panel never appears.
/// Live audio levels use it so the tap doesn't capture for bars nobody can see.
@MainActor @Observable final class ScreenPresence {
    private(set) var displaysAsleep = false
    private(set) var locked = false
    /// The frontmost app is full screen on the home display (its Space hides the notch).
    private(set) var homeFullScreen = false

    @ObservationIgnored private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

    init() {
        let ws = NSWorkspace.shared.notificationCenter
        let dist = DistributedNotificationCenter.default()
        observe(ws, NSWorkspace.screensDidSleepNotification) { $0.displaysAsleep = true }
        observe(ws, NSWorkspace.screensDidWakeNotification) { $0.displaysAsleep = false }
        observe(dist, Notification.Name("com.apple.screenIsLocked")) { $0.locked = true }
        observe(dist, Notification.Name("com.apple.screenIsUnlocked")) { $0.locked = false }
        observe(ws, NSWorkspace.activeSpaceDidChangeNotification) { $0.checkFullScreenSoon() }
        observe(ws, NSWorkspace.didActivateApplicationNotification) { $0.checkFullScreenSoon() }
        checkFullScreen()
    }

    isolated deinit {
        for (center, token) in tokens { center.removeObserver(token) }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ apply: @escaping @MainActor (ScreenPresence) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { apply(self) } }
        }
        tokens.append((center, token))
    }

    /// Now, and once more after a Space switch or full-screen transition has had time to settle.
    private func checkFullScreenSoon() {
        checkFullScreen()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            MainActor.assumeIsolated { self?.checkFullScreen() }
        }
    }

    private func checkFullScreen() {
        let now = NotchController.homeScreen().map { FullScreenDetector.isFullScreenAppFrontmost(on: $0) } ?? false
        if now != homeFullScreen { homeFullScreen = now }
    }
}
