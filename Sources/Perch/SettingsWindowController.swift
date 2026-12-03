import AppKit
import SwiftUI
import PerchCore

@MainActor final class SettingsWindowController {
    private var window: NSWindow?
    private let store: PlannerStore
    private let calendar: CalendarService
    private let alerts: AlertCenter
    private let clips: ClipWatcher
    private let prompts: DayPrompts
    private let onPreview: () -> Void

    init(store: PlannerStore, calendar: CalendarService, alerts: AlertCenter, clips: ClipWatcher,
         prompts: DayPrompts, onPreview: @escaping () -> Void) {
        self.store = store
        self.calendar = calendar
        self.alerts = alerts
        self.clips = clips
        self.prompts = prompts
        self.onPreview = onPreview
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(store: store, calendar: calendar, alerts: alerts, clips: clips,
                                                                prompts: prompts, onPreview: onPreview))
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
