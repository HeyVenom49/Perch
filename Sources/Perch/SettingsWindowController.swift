import AppKit
import SwiftUI
import PerchCore

@MainActor final class SettingsWindowController {
    private var window: NSWindow?
    private let store: PlannerStore
    private let onPreview: () -> Void

    init(store: PlannerStore, onPreview: @escaping () -> Void) {
        self.store = store
        self.onPreview = onPreview
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(store: store, onPreview: onPreview))
            let w = NSWindow(contentViewController: host)
            w.title = "Perch Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
