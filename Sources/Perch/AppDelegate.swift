import AppKit
import SwiftUI
import PerchCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var notch: NotchController!
    private var hotKey: HotKey?
    private var focus: FocusEngine!
    private var settingsWindow: SettingsWindowController!
    private var calendar: CalendarService!
    private var alerts: AlertCenter!
    private let clips = ClipWatcher()
    private let music = MusicController()
    private let dictation = Dictation()
    private var prompts: DayPrompts!
    private var reminders: RemindersSync!
    private let store = PlannerStore(file: PlannerFile(url: PlannerFile.defaultURL))
    private let focusItem = NSMenuItem(title: "Start Focus · 25 min", action: #selector(toggleFocus), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = store
        let calendar = CalendarService()
        let clips = clips
        let music = music
        let dictation = dictation
        let prompts = DayPrompts(store: store)
        self.prompts = prompts
        let reminders = RemindersSync(planner: store)
        self.reminders = reminders
        self.calendar = calendar
        var engine: FocusEngine!
        var alertCenter: AlertCenter!
        notch = NotchController { controller in
            engine = FocusEngine(store: store, controller: controller)
            alertCenter = AlertCenter(store: store, calendar: calendar, controller: controller)
            return NotchRootView().environment(controller).environment(store).environment(engine)
                .environment(calendar).environment(alertCenter).environment(clips)
                .environment(music).environment(dictation).environment(prompts)
        }
        alerts = alertCenter
        music.onChange = { [weak self] in
            guard let self else { return }
            self.notch.musicPlaying = self.music.nowPlaying?.isPlaying ?? false
        }
        notch.musicPlaying = music.nowPlaying?.isPlaying ?? false
        focus = engine
        applyPanelSize()
        observePanelSettings()

        hotKey = HotKey(keyCode: HotKey.optionN.keyCode, modifiers: HotKey.optionN.modifiers) { [weak self] in
            self?.notch.toggle()
        }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.store.dayToken += 1 }
        }
        settingsWindow = SettingsWindowController(store: store, calendar: calendar, alerts: alerts, clips: clips, prompts: prompts,
                                                    reminders: reminders) { [weak self] in self?.notch.open() }
        buildStatusItem()
    }

    private func applyPanelSize() {
        let p = AppSettings.shared.panel
        notch.openSize = CGSize(width: p.width, height: p.height)
    }

    private func observePanelSettings() {
        withObservationTracking { _ = AppSettings.shared.panel } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.applyPanelSize()
                    self?.observePanelSettings()
                }
            }
        }
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "moon.stars", accessibilityDescription: "Perch")
        let menu = NSMenu()
        menu.delegate = self
        let open = NSMenuItem(title: "Open Perch", action: #selector(openPanel), keyEquivalent: "n")
        open.keyEquivalentModifierMask = [.option]
        open.target = self
        menu.addItem(open)
        focusItem.target = self
        menu.addItem(focusItem)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Perch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        focusItem.title = focus.isActive ? "Stop Focus" : "Start Focus · 25 min"
    }

    @objc private func openPanel() { notch.open() }
    @objc private func showSettings() { settingsWindow.show() }
    @objc private func toggleFocus() {
        if focus.isActive { focus.stop() } else { focus.start(.countdown(minutes: 25)) }
    }
}
