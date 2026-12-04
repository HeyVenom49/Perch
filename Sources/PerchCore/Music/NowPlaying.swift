import Foundation

public enum PlayerApp: String, Sendable, CaseIterable {
    case music = "com.apple.Music"
    case spotify = "com.spotify.client"
    /// Media playing in Brave, reported by the Perch extension.
    case browser = "local.perch.browser"
    public var displayName: String {
        switch self {
        case .music: "Music"
        case .spotify: "Spotify"
        case .browser: "Brave"
        }
    }
}

public struct NowPlaying: Equatable, Sendable {
    public var app: PlayerApp
    public var title: String
    public var artist: String
    public var album: String
    public var isPlaying: Bool
    public var duration: TimeInterval?
    public var position: TimeInterval?
    public var positionAt: Date?

    public init(app: PlayerApp, title: String, artist: String, album: String, isPlaying: Bool,
                duration: TimeInterval? = nil, position: TimeInterval? = nil, positionAt: Date? = nil) {
        self.app = app; self.title = title; self.artist = artist; self.album = album; self.isPlaying = isPlaying
        self.duration = duration; self.position = position; self.positionAt = positionAt
    }

    /// Current position, advanced by wall time while playing and clamped to the duration.
    public func position(at date: Date) -> TimeInterval? {
        guard let position else { return nil }
        var p = position
        if isPlaying, let at = positionAt { p += max(0, date.timeIntervalSince(at)) }
        if let duration { p = min(p, duration) }
        return max(0, p)
    }

    public mutating func setPosition(_ p: TimeInterval, at date: Date) {
        position = p
        positionAt = date
    }

    /// Same track (ignoring play state and position).
    public func isSameTrack(as other: NowPlaying?) -> Bool {
        guard let other else { return false }
        return app == other.app && title == other.title && artist == other.artist && album == other.album
    }
}

public enum NowPlayingParser {
    /// Parses the userInfo of `com.apple.Music.playerInfo` / `com.spotify.client.PlaybackStateChanged`.
    public static func parse(app: PlayerApp, userInfo: [String: Any], now: Date) -> NowPlaying? {
        let state = (userInfo["Player State"] as? String) ?? ""
        guard state != "Stopped", let title = userInfo["Name"] as? String, !title.isEmpty else { return nil }
        let ms = number(userInfo[app == .music ? "Total Time" : "Duration"])
        var np = NowPlaying(app: app, title: title,
                            artist: userInfo["Artist"] as? String ?? "",
                            album: userInfo["Album"] as? String ?? "",
                            isPlaying: state == "Playing",
                            duration: ms.map { $0 / 1000 })
        if let pos = number(userInfo["Playback Position"]) { np.setPosition(pos, at: now) }
        return np
    }

    static func number(_ v: Any?) -> Double? {
        switch v {
        case let d as Double: d
        case let i as Int: Double(i)
        case let n as NSNumber: n.doubleValue
        default: nil
        }
    }
}
