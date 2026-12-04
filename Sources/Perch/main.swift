import AppKit

// Started by Brave as the "Perch for Brave" messaging host: relay only, no UI.
if BrowserBridge.isHostLaunch { BrowserHost.run() }

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
