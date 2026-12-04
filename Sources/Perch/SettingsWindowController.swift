import AppKit
import SwiftUI
import PerchUI
import PerchCore

@MainActor final class SettingsWindowController {
    private var window: NSWindow?
    private let store: PlannerStore
    private let calendar: CalendarService
    private let alerts: AlertCenter
    private let clips: ClipWatcher
    private let prompts: DayPrompts
    private let reminders: RemindersSync
    private let spotlight: SpotlightIndexer
    private let externalNotches: ExternalNotches
    private let notch: NotchController
    private let music: MusicController
    private let lookStore: LookStore
    private let audioLevels: AudioLevels
    private let onPreview: () -> Void

    init(store: PlannerStore, calendar: CalendarService, alerts: AlertCenter, clips: ClipWatcher,
         prompts: DayPrompts, reminders: RemindersSync, spotlight: SpotlightIndexer,
         externalNotches: ExternalNotches, notch: NotchController, music: MusicController, lookStore: LookStore,
         audioLevels: AudioLevels, onPreview: @escaping () -> Void) {
        self.notch = notch
        self.music = music
        self.lookStore = lookStore
        self.audioLevels = audioLevels
        self.spotlight = spotlight
        self.externalNotches = externalNotches
        self.store = store
        self.calendar = calendar
        self.alerts = alerts
        self.clips = clips
        self.prompts = prompts
        self.reminders = reminders
        self.onPreview = onPreview
    }

    private let selection = SettingsSelection()

    func show(_ pane: SettingsPane? = nil) {
        if let pane { selection.pane = pane }
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(store: store, calendar: calendar, alerts: alerts, clips: clips,
                                                                prompts: prompts, reminders: reminders,
                                                                spotlight: spotlight, externalNotches: externalNotches, notch: notch, music: music, lookStore: lookStore,
                                                                audioLevels: audioLevels,
                                                                onPreview: onPreview, selection: selection))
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
