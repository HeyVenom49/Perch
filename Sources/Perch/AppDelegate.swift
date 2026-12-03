import AppKit
import SwiftUI
import PerchCore
import CoreSpotlight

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
    private let shelf = ShelfService()
    private var prompts: DayPrompts!
    private var reminders: RemindersSync!
    private var commands: CommandRunner!
    private var spotlight: SpotlightIndexer!
    private var externalNotches: ExternalNotches!
    /// URLs that arrive before launch finishes (Perch opened by a link).
    private var pendingURLs: [URL] = []
    private let store = PlannerStore(file: PlannerFile(url: PlannerFile.defaultURL))
    private let focusItem = NSMenuItem(title: "Start Focus · 25 min", action: #selector(toggleFocus), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = store
        let calendar = CalendarService()
        let clips = clips
        let music = music
        let dictation = dictation
        let shelf = shelf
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
                .environment(music).environment(dictation).environment(prompts).environment(shelf)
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
        commands = CommandRunner(store: store, focus: focus, controller: notch, calendar: calendar)
        spotlight = SpotlightIndexer(store: store)
        externalNotches = ExternalNotches(controller: notch)
        settingsWindow = SettingsWindowController(store: store, calendar: calendar, alerts: alerts, clips: clips, prompts: prompts,
                                                  reminders: reminders, spotlight: spotlight,
                                                  externalNotches: externalNotches,
                                                  notch: notch) { [weak self] in self?.notch.open() }
        buildStatusItem()
        installEditMenu()
        observePanelForNoteFlush()
        pendingURLs.forEach { commands.handle($0) }
        pendingURLs.removeAll()
    }

    /// Perch has no visible menu bar (no Dock icon), but text fields still need ⌘A/⌘C/⌘V/⌘X/⌘Z,
    /// which AppKit routes through the main menu's key equivalents.
    private func installEditMenu() {
        let main = NSMenu()
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    /// Notes save shortly after typing stops; make sure they're on disk when the panel closes or Perch quits.
    func applicationWillTerminate(_ notification: Notification) {
        store.flush()
    }

    private func observePanelForNoteFlush() {
        withObservationTracking { _ = notch.isOpen } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if !self.notch.isOpen { self.store.flush() }
                    self.observePanelForNoteFlush()
                }
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let commands else { pendingURLs += urls; return }
        urls.forEach { commands.handle($0) }
    }

    func application(_ application: NSApplication, continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void) -> Bool {
        guard userActivity.activityType == CSSearchableItemActionType else { return false }
        UserDefaults.standard.set(PanelTab.today.rawValue, forKey: PanelTab.defaultsKey)
        notch.open()
        return true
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
