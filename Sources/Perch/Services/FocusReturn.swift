import AppKit

/// Remembers the last app (other than Perch) that was active, so Perch can hand focus back
/// after something briefly activated it (a perch:// link, a file picker).
@MainActor final class FocusReturn {
    static let shared = FocusReturn()
    private(set) var previousApp: NSRunningApplication? = NSWorkspace.shared.frontmostApplication

    private init() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                if let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                    FocusReturn.shared.previousApp = app
                }
            }
        }
    }

    /// Re-activates the previous app if Perch is active (no-op otherwise).
    func handBack() {
        if NSApp.isActive { previousApp?.activate() }
    }
}
