import AppKit

enum FullScreenDetector {
    /// True when the frontmost app has a window covering the whole screen (full-screen Space or
    /// borderless full-screen). Uses window bounds only, which need no Screen Recording permission.
    @MainActor static func isFullScreenAppFrontmost(on screen: NSScreen) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        // Convert the AppKit screen frame (bottom-left origin) to CG window coordinates (top-left origin).
        let target = CGRect(x: screen.frame.minX, y: primaryHeight - screen.frame.maxY,
                            width: screen.frame.width, height: screen.frame.height)
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let rect = CGRect(dictionaryRepresentation: b as CFDictionary) else { continue }
            if abs(rect.minX - target.minX) < 1, abs(rect.minY - target.minY) < 1,
               abs(rect.width - target.width) < 1, abs(rect.height - target.height) < 1 { return true }
        }
        return false
    }
}
