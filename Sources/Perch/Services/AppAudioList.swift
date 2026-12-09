import AppKit
import CoreAudio
import PerchCore

/// The apps making sound right now, live from Core Audio's process objects (helpers grouped under their app).
/// Rows stay a short grace after an app goes quiet, and while the app is turned down.
@MainActor @Observable final class AppAudioList {
    private(set) var apps: [AudioApp] = []
    /// Called when apps start or stop playing or their processes change (a new Brave tab helper), so sessions follow.
    @ObservationIgnored var onChanged: (() -> Void)?

    /// Every grouped app, listed or not (sessions need to know about running apps that are quiet too).
    @ObservationIgnored private(set) var allApps: [AudioApp] = []
    @ObservationIgnored private let levels: @MainActor (String) -> (level: Double, muted: Bool)
    @ObservationIgnored private var objectsByPID: [Int32: AudioObjectID] = [:]
    @ObservationIgnored private var quietSince: [String: Date] = [:]
    /// When each app was last heard playing (or first seen, if it hasn't played since): for idle sessions.
    @ObservationIgnored private var lastActive: [String: Date] = [:]
    /// When each playing app started playing: for spotting a silent (blocked) tap.
    @ObservationIgnored private var playingSince: [String: Date] = [:]
    @ObservationIgnored private var outputListeners: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]
    @ObservationIgnored private var graceTask: Task<Void, Never>?
    @ObservationIgnored private let ownPID = getpid()

    init(levels: @escaping @MainActor (String) -> (level: Double, muted: Bool)) {
        self.levels = levels
        var addr = Self.address(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        // Apps launching or quitting change which helpers group under which app.
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reload() }
            }
        }
        reload()
    }

    func processObjects(for app: AudioApp) -> [AudioObjectID] {
        app.pids.compactMap { objectsByPID[$0] }
    }

    /// How long the app has been quiet (0 while playing).
    func quietFor(_ id: String, now: Date = Date()) -> TimeInterval {
        if allApps.first(where: { $0.id == id })?.playing == true { return 0 }
        return now.timeIntervalSince(lastActive[id] ?? now)
    }

    /// How long the app has been playing without a break (0 when quiet).
    func playingFor(_ id: String, now: Date = Date()) -> TimeInterval {
        playingSince[id].map { now.timeIntervalSince($0) } ?? 0
    }

    /// Re-applies the list rule (a level changed, so a quiet app may now stay or go).
    func refilter() { publish(now: Date()) }

    // MARK: Reading Core Audio

    private func reload() {
        let objects = Self.processObjectList()
        var infos: [AudioProcessInfo] = []
        var byPID: [Int32: AudioObjectID] = [:]
        for object in objects {
            guard let pid: pid_t = try? CA.read(object, kAudioProcessPropertyPID, "pid") else { continue }
            let bundleID = (try? CA.readCF(object, kAudioProcessPropertyBundleID, "bundle ID")).map { $0 as String }
            let running: UInt32 = (try? CA.read(object, kAudioProcessPropertyIsRunningOutput, "running output")) ?? 0
            infos.append(AudioProcessInfo(pid: pid, bundleID: bundleID?.isEmpty == true ? nil : bundleID, isRunningOutput: running != 0))
            byPID[pid] = object
        }
        objectsByPID = byPID
        watchOutput(of: Set(objects))

        let regular = NSWorkspace.shared.runningApplications.compactMap { app -> RegularApp? in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier else { return nil }
            return RegularApp(pid: app.processIdentifier, bundleID: id, name: app.localizedName ?? id)
        }
        let grouped = AppVolumeRules.group(processes: infos, apps: regular, ownPID: ownPID)
        let changed = grouped != allApps
        let now = Date()
        for app in grouped {
            if app.playing || lastActive[app.id] == nil { lastActive[app.id] = now }
            if app.playing { if playingSince[app.id] == nil { playingSince[app.id] = now } } else { playingSince[app.id] = nil }
            quietSince[app.id] = AppVolumeRules.quietSince(previous: quietSince[app.id],
                                                           wasPlaying: allApps.first { $0.id == app.id }?.playing,
                                                           playing: app.playing, now: now)
        }
        let ids = Set(grouped.map(\.id))
        quietSince = quietSince.filter { ids.contains($0.key) }
        lastActive = lastActive.filter { ids.contains($0.key) }
        playingSince = playingSince.filter { ids.contains($0.key) }
        allApps = grouped
        publish(now: now)
        if changed { onChanged?() }
    }

    private func publish(now: Date) {
        let listed = allApps.filter { app in
            let l = levels(app.id)
            return AppVolumeRules.listed(app: app, quietSince: quietSince[app.id], now: now, level: l.level, muted: l.muted)
        }
        if listed != apps { apps = listed }
        // A quiet app leaves once its grace is up: check again then.
        graceTask?.cancel()
        let pending = quietSince.values.map { $0.addingTimeInterval(AppVolumeRules.grace).timeIntervalSince(now) }.filter { $0 > 0 }
        if let wait = pending.min() {
            graceTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait + 0.05))
                guard !Task.isCancelled else { return }
                self?.publish(now: Date())
            }
        }
    }

    /// Listens to each process's "running output" so the list follows play/pause; drops listeners for gone processes.
    private func watchOutput(of objects: Set<AudioObjectID>) {
        for (object, block) in outputListeners where !objects.contains(object) {
            var addr = Self.address(kAudioProcessPropertyIsRunningOutput)
            AudioObjectRemovePropertyListenerBlock(object, &addr, .main, block)
            outputListeners[object] = nil
        }
        for object in objects where outputListeners[object] == nil {
            var addr = Self.address(kAudioProcessPropertyIsRunningOutput)
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { self?.reload() }
            }
            if AudioObjectAddPropertyListenerBlock(object, &addr, .main, block) == noErr { outputListeners[object] = block }
        }
    }

    private static func processObjectList() -> [AudioObjectID] {
        var addr = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}
