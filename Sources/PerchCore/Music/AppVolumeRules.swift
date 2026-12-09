import Foundation

/// One Core Audio process as Perch sees it.
public struct AudioProcessInfo: Equatable, Sendable {
    public var pid: Int32
    public var bundleID: String?
    public var isRunningOutput: Bool
    public init(pid: Int32, bundleID: String?, isRunningOutput: Bool) {
        self.pid = pid; self.bundleID = bundleID; self.isRunningOutput = isRunningOutput
    }
}

/// A regular (Dock) app that helper processes can belong to.
public struct RegularApp: Equatable, Sendable {
    public var pid: Int32
    public var bundleID: String
    public var name: String
    public init(pid: Int32, bundleID: String, name: String) { self.pid = pid; self.bundleID = bundleID; self.name = name }
}

/// One row of the per-app volume list: an app with all its audio processes.
public struct AudioApp: Equatable, Sendable, Identifiable {
    /// The app's bundle ID.
    public var id: String
    public var name: String
    /// Sorted.
    public var pids: [Int32]
    /// Any of its processes is sending audio out right now.
    public var playing: Bool
    public init(id: String, name: String, pids: [Int32], playing: Bool) {
        self.id = id; self.name = name; self.pids = pids; self.playing = playing
    }
}

public enum AppVolumeRules {
    /// How long a quiet app stays listed, so pauses between tracks don't make rows jump.
    public static let grace: TimeInterval = 3

    /// Groups processes into apps: a helper whose bundle ID extends a running app's (`com.brave.Browser.helper`)
    /// belongs to that app (longest match wins). Perch's own process, and processes of no app, are left out.
    public static func group(processes: [AudioProcessInfo], apps: [RegularApp], ownPID: Int32) -> [AudioApp] {
        var byID: [String: AudioApp] = [:]
        for p in processes where p.pid != ownPID {
            let owner = p.bundleID.flatMap { id in
                apps.filter { id == $0.bundleID || id.hasPrefix($0.bundleID + ".") }.max { $0.bundleID.count < $1.bundleID.count }
            }
            // Only real (Dock) apps are listed: system daemons (Siri, sound effects) and command-line players aren't
            // something to set a level for.
            guard let owner else { continue }
            let key = owner.bundleID
            var app = byID[key] ?? AudioApp(id: key, name: owner.name, pids: [], playing: false)
            app.pids.append(p.pid)
            app.playing = app.playing || p.isRunningOutput
            byID[key] = app
        }
        return byID.values
            .map { var a = $0; a.pids.sort(); return a }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// When a quiet app's grace started: only when it goes from playing to quiet (an app first seen quiet, or
    /// one that never played, gets none, so launch doesn't flash every app that has an audio connection).
    public static func quietSince(previous: Date?, wasPlaying: Bool?, playing: Bool, now: Date) -> Date? {
        if playing { return nil }
        if let previous { return previous }
        return wasPlaying == true ? now : nil
    }

    /// After this long quiet, a turned-down app's session stops so the output device can sleep (resuming after a
    /// long pause then starts it again).
    public static let idleLimit: TimeInterval = 300

    /// Apps at full volume are never touched; a session only runs for a turned-down app that is running and hasn't
    /// been quiet for longer than `idleLimit`.
    public static func needsSession(level: Double, muted: Bool, running: Bool, quietFor: TimeInterval? = nil) -> Bool {
        guard running, muted || level < 1 else { return false }
        return (quietFor ?? 0) <= idleLimit
    }

    /// Which of the aggregate's input streams the IO proc uses: only the tap's (the last `tapStreams`), so the output
    /// device's own inputs — a headset mic — are never started.
    public static func inputStreamUsage(streamCount: Int, tapStreams: Int) -> [Bool] {
        (0..<max(0, streamCount)).map { $0 >= streamCount - tapStreams }
    }

    public enum SessionChange: Equatable, Sendable { case keep, start, stop, updateProcesses, moveOutput }

    /// How a running session follows what's wanted. Never off-then-on: a new helper retargets the tap in place, a new
    /// output starts there before the old one stops, so the app never plays a moment at full volume.
    public static func sessionChange(running: (pids: [Int32], outputUID: String)?, wantPIDs: [Int32]?, outputUID: String?) -> SessionChange {
        guard let running else { return wantPIDs != nil && outputUID != nil ? .start : .keep }
        guard let wantPIDs, let outputUID else { return .stop }
        if outputUID != running.outputUID { return .moveOutput }
        return wantPIDs == running.pids ? .keep : .updateProcesses
    }

    /// A declined audio-capture permission hands back silence, not an error: a playing app whose tap has stayed
    /// silent this long is treated as a failed takeover.
    public static let blockedAfter: TimeInterval = 2.5
    public static func captureBlocked(sawSignal: Bool, playingFor: TimeInterval) -> Bool {
        !sawSignal && playingFor >= blockedAfter
    }

    /// Listed while playing, for `grace` after going quiet, and always while turned down (so it can be put back).
    public static func listed(app: AudioApp, quietSince: Date?, now: Date, level: Double, muted: Bool) -> Bool {
        if app.playing || muted || level < 1 { return true }
        guard let quietSince else { return false }
        return now.timeIntervalSince(quietSince) < grace
    }
}

/// Per-app levels as stored: only apps below 100 % are kept; mute keeps the level for unmute.
public struct AppVolumeLevels: Equatable, Sendable {
    public var levels: [String: Double]
    public var muted: Set<String>
    public init(levels: [String: Double], muted: Set<String>) { self.levels = levels; self.muted = muted }

    public func level(_ id: String) -> Double { levels[id] ?? 1 }
    public func effectiveGain(_ id: String) -> Double { muted.contains(id) ? 0 : level(id) }

    public mutating func set(_ level: Double, for id: String) {
        let v = min(1, max(0, level))
        levels[id] = v >= 1 ? nil : v
        if v > 0 { muted.remove(id) }
    }

    public mutating func toggleMute(_ id: String) {
        if muted.contains(id) { muted.remove(id) } else { muted.insert(id) }
    }
}
