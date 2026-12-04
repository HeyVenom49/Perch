import Foundation

public enum RepeatMode: String, Equatable, Sendable {
    case off, all, one
    /// The next mode a repeat button moves to, within what the app supports.
    public func next(in modes: [RepeatMode]) -> RepeatMode {
        guard let i = modes.firstIndex(of: self), !modes.isEmpty else { return modes.first ?? .off }
        return modes[(i + 1) % modes.count]
    }
}

/// Which extra controls a player offers (Brave's extension only does play/skip/scrub).
public struct PlayerFeatures: Equatable, Sendable {
    public var shuffle: Bool
    public var repeatModes: [RepeatMode]
    public var favorite: Bool
    public var volume: Bool

    public static func of(_ app: PlayerApp) -> PlayerFeatures {
        switch app {
        case .music: PlayerFeatures(shuffle: true, repeatModes: [.off, .all, .one], favorite: true, volume: true)
        case .spotify: PlayerFeatures(shuffle: true, repeatModes: [.off, .all], favorite: false, volume: true)
        case .browser: PlayerFeatures(shuffle: false, repeatModes: [], favorite: false, volume: false)
        }
    }
}

/// What the player reports for those controls; nil = not available or not known yet.
public struct PlayerControlsState: Equatable, Sendable {
    public var shuffle: Bool?
    public var repeatMode: RepeatMode?
    public var favorite: Bool?
    public var volume: Double?
    public init(shuffle: Bool? = nil, repeatMode: RepeatMode? = nil, favorite: Bool? = nil, volume: Double? = nil) {
        self.shuffle = shuffle; self.repeatMode = repeatMode; self.favorite = favorite; self.volume = volume
    }
}

/// AppleScript bodies (run inside `tell application id …`) for the extra controls.
public enum PlayerScript {
    public static func setShuffle(_ on: Bool, app: PlayerApp) -> String {
        app == .spotify ? "set shuffling to \(on)" : "set shuffle enabled to \(on)"
    }

    public static func setRepeat(_ mode: RepeatMode, app: PlayerApp) -> String {
        app == .spotify ? "set repeating to \(mode != .off)" : "set song repeat to \(mode.rawValue)"
    }

    public static func setVolume(_ level: Double, app: PlayerApp) -> String {
        "set sound volume to \(Int((min(1, max(0, level)) * 100).rounded()))"
    }

    /// Apple Music only ("favorited" replaced "loved").
    public static func setFavorite(_ on: Bool) -> String { "set favorited of current track to \(on)" }

    /// Returns {shuffle, repeat, favorite-or-missing, volume}; nil when the app can't be scripted.
    public static func query(app: PlayerApp) -> String? {
        switch app {
        case .music:
            // The like is read on its own: if it fails (no track, older Music), the other controls still show.
            """
            set f to missing value
            try
            set f to favorited of current track
            end try
            return {shuffle enabled, (song repeat as string), f, sound volume}
            """
        case .spotify:
            "return {shuffling, (repeating as string), missing value, sound volume}"
        case .browser: nil
        }
    }

    public static func parseState(app: PlayerApp, shuffle: Bool?, repeatRaw: String?, favorite: Bool?, volume: Int?) -> PlayerControlsState {
        let repeatMode: RepeatMode? = switch (app, repeatRaw?.lowercased()) {
        case (.spotify, "true"): .all
        case (.spotify, "false"): .off
        case (_, let r?): RepeatMode(rawValue: r)
        default: nil
        }
        return PlayerControlsState(shuffle: shuffle, repeatMode: repeatMode,
                                   favorite: PlayerFeatures.of(app).favorite ? favorite : nil,
                                   volume: volume.map { Double(min(100, max(0, $0))) / 100 })
    }
}
