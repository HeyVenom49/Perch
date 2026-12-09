import AppKit
import SwiftUI
import PerchCore
import CoreSpotlight
import PerchUI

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
    private let outputs = AudioOutputs()
    private var prompts: DayPrompts!
    private var reminders: RemindersSync!
    private var commands: CommandRunner!
    private var spotlight: SpotlightIndexer!
    private var externalNotches: ExternalNotches!
    private var lookStore: LookStore!
    private var audioLevels: AudioLevels!
    private var appVolumes: AppVolumes!
    private var appAudio: AppAudioList!
    private var powerWatcher: PowerWatcher!
    private let presence = ScreenPresence()
    /// URLs that arrive before launch finishes (Perch opened by a link).
    private var pendingURLs: [URL] = []
    private let store = PlannerStore(file: PlannerFile(url: PlannerFile.defaultURL))
    private let focusItem = NSMenuItem(title: "Start Focus · 25 min", action: #selector(toggleFocus), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Someone who already uses Perch (data on disk) doesn't need the welcome.
        if !UserDefaults.standard.bool(forKey: "welcome.done"),
           FileManager.default.fileExists(atPath: PlannerFile.defaultURL.path) {
            UserDefaults.standard.set(true, forKey: "welcome.done")
        }
        BrowserBridge.install()   // keeps the Brave extension and its messaging host up to date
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
        let lookStore = LookStore()
        let audioLevels = AudioLevels()
        self.lookStore = lookStore
        self.audioLevels = audioLevels
        // Per-app volume: the levels come first (the list keeps turned-down apps listed), then the live list.
        let appVolumes = AppVolumes(outputs: outputs)
        let appAudio = AppAudioList { [weak appVolumes] id in
            guard let levels = appVolumes?.levels else { return (1, false) }
            return (levels.level(id), levels.muted.contains(id))
        }
        appVolumes.attach(appAudio)
        self.appVolumes = appVolumes
        self.appAudio = appAudio
        var engine: FocusEngine!
        var alertCenter: AlertCenter!
        notch = NotchController { controller in
            engine = FocusEngine(store: store, controller: controller)
            alertCenter = AlertCenter(store: store, calendar: calendar, controller: controller)
            return NotchRootView().environment(controller).environment(store).environment(engine)
                .environment(calendar).environment(alertCenter).environment(clips)
                .environment(music).environment(dictation).environment(prompts).environment(shelf)
                .environment(reminders).environment(outputs).environment(lookStore).environment(audioLevels)
                .environment(appVolumes).environment(appAudio)
        }
        alerts = alertCenter
        var lastTrack: String?
        music.onChange = { [weak self] in
            guard let self else { return }
            self.notch.musicPlaying = self.music.nowPlaying?.isPlaying ?? false
            let track = self.music.nowPlaying.map { $0.title + "\u{1F}" + $0.artist }
            if track != lastTrack {
                lastTrack = track
                self.audioLevels?.trackChanged()   // a failed tap retries on a new track (back-off permitting)
            }
        }
        notch.musicPlaying = music.nowPlaying?.isPlaying ?? false
        focus = engine

        hotKey = HotKey(keyCode: HotKey.optionN.keyCode, modifiers: HotKey.optionN.modifiers) { [weak self] in
            self?.notch.toggle()
        }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.store.dayToken += 1 }
        }
        commands = CommandRunner(store: store, focus: focus, controller: notch, calendar: calendar)
        spotlight = SpotlightIndexer(store: store)
        let notch = notch!
        notch.setGlow(CoverGlowView(shown: notch.glowPanel.shown).environment(notch).environment(music).environment(lookStore)) {
            CoverGlowView.isVisible(controller: notch, music: music, look: lookStore)
        }
        externalNotches = ExternalNotches(controller: notch, music: music, look: lookStore, audio: audioLevels)
        powerWatcher = PowerWatcher(controller: notch, look: lookStore)
        alerts.onChange = { [weak self] in self?.updateCountdown() }
        updateCountdown()
        observeLook()
        updateLevelsWanted()
        settingsWindow = SettingsWindowController(store: store, calendar: calendar, alerts: alerts, clips: clips, prompts: prompts,
                                                  reminders: reminders, spotlight: spotlight,
                                                  externalNotches: externalNotches,
                                                  notch: notch, music: music, lookStore: lookStore,
                                                  audioLevels: audioLevels) { [weak self] in self?.notch.open() }
        notch.openSettings = { [weak self] in self?.settingsWindow.show() }
        notch.openSettingsPane = { [weak self] pane in self?.settingsWindow.show(pane) }
        buildStatusItem()
        installEditMenu()
        observePanelForNoteFlush()
        if notch.showingWelcome { notch.open() }   // first start: say hello
        pendingURLs.forEach { commands.handle($0) }
        pendingURLs.removeAll()
    }

    /// The meeting countdown ears: the next event within ten minutes, unless its alert card is showing.
    private func updateCountdown() {
        let next = lookStore.settings.countdown
            ? NotchMoments.countdown(events: calendar.events, now: Date(),
                                     suppressedEventIDs: Set([alerts.currentMeetingEventID].compactMap { $0 }))
            : nil
        if notch.meetingEars != next { notch.meetingEars = next }   // only when the minutes (or meeting) change
    }

    /// Switching the countdown on or off applies right away, not at the next tick.
    private func observeLook() {
        withObservationTracking { _ = lookStore.settings.countdown } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.updateCountdown(); self?.observeLook() } }
        }
    }

    /// The tap runs only while its bars can be seen: visualiser on, music playing, displays awake and unlocked,
    /// and either the settled closed notch shows the music ears or the open panel is on Music.
    /// The 3 s charging moment counts as music ears (they come straight back), so plugging in doesn't
    /// rebuild the tap twice. A full-screen app on the home display hides the notch, unless external
    /// notches on other displays may still show the bars.
    private func updateLevelsWanted() {
        let notch = notch!, look = lookStore!, presence = presence, external = externalNotches!
        let wanted = withObservationTracking {
            let musicEars: Bool
            switch notch.ears {
            case .music, .charging: musicEars = true
            default: musicEars = false
            }
            let fullScreenHides = presence.homeFullScreen && (!external.enabled || NSScreen.screens.count == 1)
            return look.settings.visualiser && notch.musicPlaying
                && !presence.displaysAsleep && !presence.locked && !fullScreenHides
                && ((!notch.isOpen && !notch.closing && musicEars) || (notch.isOpen && notch.place == .playing))
        } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.updateLevelsWanted() } }
        }
        if audioLevels.wanted != wanted { audioLevels.wanted = wanted }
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
        notch.open(place: .today)
        return true
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = Self.menuBarBird()
        let menu = NSMenu()
        menu.delegate = self
        let open = NSMenuItem(title: "Open Perch", action: #selector(openPanel), keyEquivalent: "n")
        open.keyEquivalentModifierMask = [.option]
        open.target = self
        menu.addItem(open)
        focusItem.target = self
        menu.addItem(focusItem)
        menu.addItem(.separator())
        let about = NSMenuItem(title: "About Perch", action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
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

    @objc private func showAbout() { settingsWindow.show(.about) }

    /// The bird from the app icon as a template image, so macOS tints it for light and dark menu bars.
    private static func menuBarBird() -> NSImage? {
        let r = ImageRenderer(content: BirdShape().fill(Color.black).frame(width: 20, height: 16))
        r.scale = 2
        guard let cg = r.cgImage else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: 20, height: 16))
        img.isTemplate = true
        img.accessibilityDescription = "Perch"
        return img
    }
    @objc private func toggleFocus() {
        if focus.isActive { focus.stop() } else { focus.start(.countdown(minutes: 25)) }
    }
}
