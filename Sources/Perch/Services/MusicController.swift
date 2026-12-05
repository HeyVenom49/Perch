import AppKit
import CoreServices
import PerchCore

/// Now playing for Apple Music and Spotify. Track changes arrive as distributed notifications;
/// AppleScript is used only for controls, artwork and position, and only when the player is running.
@MainActor @Observable final class MusicController {
    private(set) var nowPlaying: NowPlaying?
    private(set) var artwork: NSImage? {
        didSet { artworkTrack = currentTrack }
    }
    /// Bumped on every track change; `artworkTrack` says which track the shown cover belongs to.
    @ObservationIgnored private var currentTrack = 0
    @ObservationIgnored private var artworkTrack = 0
    /// Called when play state changes so the notch ears can update.
    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private let scriptQueue = DispatchQueue(label: "perch.applescript")
    /// Whether macOS lets Perch control each player. No AppleScript goes to a player until it's `.allowed`.
    private(set) var permission: [PlayerApp: PlayerPermission] = [:]
    /// Players whose permission has been settled this session (asked or answered), so a player's
    /// broadcasts never pop the prompt more than once.
    @ObservationIgnored private var permissionSettled: Set<PlayerApp> = []

    static let notifications: [(PlayerApp, String)] = [
        (.music, "com.apple.Music.playerInfo"),
        (.spotify, "com.spotify.client.PlaybackStateChanged"),
    ]

    init() {
        listenToBrowser()
        let dnc = DistributedNotificationCenter.default()
        for (app, name) in Self.notifications {
            dnc.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] note in
                // Parse here so only a Sendable value crosses into the main actor.
                let parsed = NowPlayingParser.parse(app: app, userInfo: (note.userInfo as? [String: Any]) ?? [:], now: Date())
                MainActor.assumeIsolated { self?.handle(app: app, parsed: parsed) }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] note in
            let bundle = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                guard let self, let np = self.nowPlaying, np.app.rawValue == bundle else { return }
                self.nowPlaying = nil
                self.artwork = nil
                self.onChange?()
            }
        }
        // If a player is already running at launch, find out whether Perch may talk to it (no prompt here);
        // once allowed, ask it what's playing.
        for app in [PlayerApp.music, .spotify] where Self.isRunning(app) { checkPermission(app, ask: false) }
        // Coming back to Perch (e.g. from System Settings, where the person just allowed it): re-read any player
        // that isn't allowed yet, without asking, so the note and covers recover straight away.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] note in
            let activated = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                guard let self, activated == Bundle.main.bundleIdentifier else { return }
                for app in [PlayerApp.music, .spotify] where self.permission[app] != nil && self.permission[app] != .allowed {
                    self.checkPermission(app, ask: false)
                }
            }
        }
    }

    static func isRunning(_ app: PlayerApp) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app.rawValue).isEmpty
    }

    private func handle(app: PlayerApp, parsed: NowPlaying?) {
        let previous = nowPlaying
        guard var np = parsed else {
            if previous?.app == app { nowPlaying = nil; artwork = nil; onChange?() }
            return
        }
        if np.position == nil, previous?.isSameTrack(as: np) == true, let p = previous?.position(at: Date()) {
            np.setPosition(p, at: Date())
        }
        // The first time a player is seen this session, settle its permission: ask now if it was never
        // answered (a clear moment: the person just started playing), otherwise just read it.
        if app == .music || app == .spotify {
            switch PlayerPermission.onSong(current: permission[app], settled: permissionSettled.contains(app),
                                           controlsOn: controlsEnabled) {
            case .nothing: break
            case .read: checkPermission(app, ask: false)
            case .ask: checkPermission(app, ask: true)
            }
        }
        let trackChanged = !np.isSameTrack(as: previous)
        nowPlaying = np
        if trackChanged { keepCoverUntilNew(); fetchArtwork(app); refreshControls() }
        if np.position == nil || app == .music { refreshPosition() }
        onChange?()
    }

    // MARK: Controls

    func playPause() { if fromBrowser { BrowserBridge.send(.toggle) } else { command("playpause") } }
    func next() { if fromBrowser { BrowserBridge.send(.next) } else { command("next track") } }
    func previous() { if fromBrowser { BrowserBridge.send(.previous) } else { command("previous track") } }

    /// Settings / welcome switch. Track names still show (they come from Music's own broadcasts).
    var controlsEnabled: Bool = UserDefaults.standard.object(forKey: "music.controls") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(controlsEnabled, forKey: "music.controls")
            if controlsEnabled { askForPermissions() }
        }
    }

    // MARK: Shuffle, repeat, like, volume

    /// Read from the player; optimistic while a change is on its way.
    private(set) var controls = PlayerControlsState()
    @ObservationIgnored private var volumeWork: DispatchWorkItem?

    var features: PlayerFeatures { PlayerFeatures.of(nowPlaying?.app ?? .browser) }

    func refreshControls() {
        guard let app = nowPlaying?.app, let query = PlayerScript.query(app: app) else { controls = PlayerControlsState(); return }
        run(app, query) { [weak self] d in
            guard let self, let d, d.numberOfItems >= 4, self.nowPlaying?.app == app else { return }
            let bool = { (i: Int) -> Bool? in d.atIndex(i)?.coerce(toDescriptorType: typeBoolean)?.booleanValue }
            self.controls = PlayerScript.parseState(app: app, shuffle: bool(1), repeatRaw: d.atIndex(2)?.stringValue,
                                                    favorite: bool(3), volume: d.atIndex(4).map { Int($0.int32Value) })
        }
    }

    func toggleShuffle() {
        guard let app = nowPlaying?.app, features.shuffle else { return }
        let on = !(controls.shuffle ?? false)
        controls.shuffle = on
        run(app, PlayerScript.setShuffle(on, app: app)) { _ in }
    }

    func cycleRepeat() {
        guard let app = nowPlaying?.app, !features.repeatModes.isEmpty else { return }
        let mode = (controls.repeatMode ?? .off).next(in: features.repeatModes)
        controls.repeatMode = mode
        run(app, PlayerScript.setRepeat(mode, app: app)) { _ in }
    }

    func toggleFavorite() {
        guard let app = nowPlaying?.app, features.favorite, let current = controls.favorite else { return }
        controls.favorite = !current
        run(app, PlayerScript.setFavorite(!current)) { _ in }
    }

    /// Dragging sends at most one command every 0.12 s.
    func setVolume(_ level: Double) {
        guard let app = nowPlaying?.app, features.volume else { return }
        controls.volume = level
        volumeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.run(app, PlayerScript.setVolume(level, app: app)) { _ in } }
        }
        volumeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    // MARK: Brave (via the Perch extension)

    /// Whether Brave's extension has checked in since launch.
    private(set) var browserConnected = false
    private var fromBrowser: Bool { nowPlaying?.app == .browser }

    private func listenToBrowser() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: BrowserBridge.update, object: nil, queue: .main) { [weak self] note in
            let media = (note.userInfo?["json"] as? String).flatMap { BrowserMedia.parse(Data($0.utf8)) }
            MainActor.assumeIsolated {
                self?.browserConnected = true
                if let media { self?.handleBrowser(media) }
            }
        }
        dnc.addObserver(forName: BrowserBridge.hello, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.browserConnected = true }
        }
    }

    /// The most recent thing to start playing wins, whether that's Brave or Music/Spotify.
    private func handleBrowser(_ media: BrowserMedia) {
        let np = media.nowPlaying(at: Date())
        if let np {
            guard np.isPlaying || fromBrowser || nowPlaying == nil else { return }   // a paused tab doesn't take over
            let changed = !np.isSameTrack(as: nowPlaying)
            nowPlaying = np
            if changed {
                keepCoverUntilNew()
                if let url = media.artwork {
                    Task { @MainActor [weak self] in
                        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return }
                        if self?.nowPlaying?.isSameTrack(as: np) == true { self?.artwork = NSImage(data: data) }
                    }
                }
            }
        } else if fromBrowser {
            nowPlaying = nil
            artwork = nil
        }
        onChange?()
    }

    func seek(to seconds: TimeInterval) {
        if fromBrowser { nowPlaying?.setPosition(seconds, at: Date()); BrowserBridge.send(.seek(seconds)); return }
        guard let app = nowPlaying?.app else { return }
        nowPlaying?.setPosition(seconds, at: Date())
        run(app, "set player position to \(Int(seconds))") { _ in }
    }

    func refreshPosition() {
        guard let app = nowPlaying?.app, app != .browser else { return }   // Brave reports its own position
        run(app, "get player position") { [weak self] d in
            guard let d, let self, self.nowPlaying?.app == app else { return }
            self.nowPlaying?.setPosition(d.doubleValue, at: Date())
        }
    }

    private func command(_ verb: String) {
        guard let app = nowPlaying?.app ?? PlayerApp.allCases.first(where: Self.isRunning) else { return }
        run(app, verb) { _ in }
    }

    private func queryState(_ app: PlayerApp) {
        let script = """
        if player state is stopped then return ""
        set t to current track
        return {name of t, artist of t, album of t, (player state as string), duration of t, player position}
        """
        run(app, script) { [weak self] d in
            guard let self, let d, d.numberOfItems >= 6 else { return }
            let name = d.atIndex(1)?.stringValue ?? ""
            guard !name.isEmpty, self.nowPlaying == nil else { return }
            let durationRaw = d.atIndex(5)?.doubleValue ?? 0
            var np = NowPlaying(app: app, title: name, artist: d.atIndex(2)?.stringValue ?? "",
                                album: d.atIndex(3)?.stringValue ?? "",
                                isPlaying: d.atIndex(4)?.stringValue == "playing",
                                duration: app == .spotify ? durationRaw / 1000 : durationRaw)
            np.setPosition(d.atIndex(6)?.doubleValue ?? 0, at: Date())
            self.nowPlaying = np
            self.fetchArtwork(app)
            self.onChange?()
        }
    }

    /// A new track keeps the previous cover until its own arrives, so the cover and its colours cross-fade
    /// instead of blinking through "no cover" for the ~100 ms the fetch takes. A track whose cover
    /// doesn't arrive within a second (none, or the fetch failed) clears it.
    private func keepCoverUntilNew() {
        currentTrack += 1
        let track = currentTrack
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.currentTrack == track, self.artworkTrack != track, self.artwork != nil else { return }
                self.artwork = nil
            }
        }
    }

    private func fetchArtwork(_ app: PlayerApp) {
        switch app {
        case .music:
            run(app, "if (count of artworks of current track) > 0 then return data of artwork 1 of current track") { [weak self] d in
                guard let self, let data = d?.data, self.nowPlaying?.app == .music else { return }
                self.artwork = NSImage(data: data)
            }
        case .spotify:
            run(app, "return artwork url of current track") { [weak self] d in
                guard let s = d?.stringValue, let url = URL(string: s) else { return }
                Task { @MainActor [weak self] in
                    guard let (data, _) = try? await URLSession.shared.data(from: url) else { return }
                    if self?.nowPlaying?.app == .spotify { self?.artwork = NSImage(data: data) }
                }
            }
        case .browser:
            break   // Brave sends its artwork URL with each update
        }
    }

    // MARK: Permission

    static func isInstalled(_ app: PlayerApp) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.rawValue) != nil
    }

    /// The welcome's Continue (music on) and switching controls on: ask for each installed player now.
    /// A player that isn't running answers `.notRunning`; it's asked the first time it plays.
    func askForPermissions() {
        for app in [PlayerApp.music, .spotify] where Self.isInstalled(app) {
            let current = permission[app] ?? .notAsked
            checkPermission(app, ask: PlayerPermission.shouldAsk(current, controlsOn: controlsEnabled))
        }
    }

    /// Reads (or, with `ask`, requests) the Automation permission off the main thread — the call waits while
    /// the macOS prompt is up. Publishes the result; when a player becomes allowed, Perch reads it straight away.
    func checkPermission(_ app: PlayerApp, ask: Bool) {
        guard app == .music || app == .spotify else { return }
        let bundleID = app.rawValue
        DispatchQueue.global(qos: .userInitiated).async {
            var desc = AEAddressDesc()
            let status: OSStatus = bundleID.withCString { ptr in
                guard AECreateDesc(typeApplicationBundleID, ptr, strlen(ptr), &desc) == noErr else { return -50 }
                defer { AEDisposeDesc(&desc) }
                return AEDeterminePermissionToAutomateTarget(&desc, typeWildCard, typeWildCard, ask)
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let result = PlayerPermission.from(osStatus: Int32(status))
                    let was = self.permission[app]
                    if PlayerPermission.settles(result, asked: ask) { self.permissionSettled.insert(app) }
                    // Not running says nothing about the permission: keep what was known.
                    if result != .notRunning || was == nil { self.permission[app] = result == .notRunning ? .notAsked : result }
                    if result == .allowed, was != .allowed { self.queryState(app) }
                    if self.nowPlaying?.app == app, result == .allowed, was != .allowed {
                        self.fetchArtwork(app); self.refreshControls(); self.refreshPosition()
                    }
                }
            }
        }
    }

    /// Runs `tell application … <body>` on a background queue; never launches a player that isn't running.
    private func run(_ app: PlayerApp, _ body: String, completion: @escaping @MainActor (NSAppleEventDescriptor?) -> Void) {
        // "Music and Spotify controls" off: never talk to the players (and never trigger the permission prompt).
        guard controlsEnabled, permission[app] == .allowed, Self.isRunning(app) else { completion(nil); return }
        // The `is running` guard inside the script closes the gap between this check and execution:
        // a player that quits meanwhile is never relaunched.
        let source = """
        if application id "\(app.rawValue)" is running then
        tell application id "\(app.rawValue)"
        \(body)
        end tell
        end if
        """
        let bundleID = app.rawValue
        scriptQueue.async {
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else {
                DispatchQueue.main.async { MainActor.assumeIsolated { completion(nil) } }
                return
            }
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            if let error { NSLog("Perch AppleScript (\(app.rawValue)): \(error)") }
            let sendable = SendableDescriptor(value: result)
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(sendable.value) } }
        }
    }
}

private struct SendableDescriptor: @unchecked Sendable { let value: NSAppleEventDescriptor? }
