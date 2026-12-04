import Foundation

/// What the Perch Brave extension reports about the tab that's playing.
public struct BrowserMedia: Equatable, Sendable {
    public enum State: String, Sendable { case playing, paused, none }
    public var state: State
    public var title: String
    public var artist: String
    public var site: String
    public var artwork: URL?
    public var duration: TimeInterval?
    public var position: TimeInterval?
    public var canNext: Bool
    public var canPrevious: Bool
    public var tab: Int?

    static let maxText = 300

    /// Parses one JSON message from the extension; nil for anything malformed.
    public static func parse(_ data: Data) -> BrowserMedia? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let state = (obj["state"] as? String).flatMap(State.init(rawValue:)) else { return nil }
        func text(_ k: String) -> String {
            String(((obj[k] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxText))
        }
        func number(_ k: String) -> Double? {
            guard let n = obj[k] as? NSNumber, !(obj[k] is Bool) else { return nil }
            let d = n.doubleValue
            return d.isFinite && d >= 0 ? d : nil
        }
        var art: URL?
        if let s = obj["artwork"] as? String, let u = URL(string: s), ["http", "https"].contains(u.scheme?.lowercased() ?? "") {
            art = u
        }
        return BrowserMedia(state: state, title: text("title"), artist: text("artist"), site: text("site"), artwork: art,
                            duration: number("duration").flatMap { $0 > 0 ? $0 : nil }, position: number("position"),
                            canNext: obj["canNext"] as? Bool ?? false, canPrevious: obj["canPrevious"] as? Bool ?? false,
                            tab: (obj["tab"] as? NSNumber)?.intValue)
    }

    /// As a notch "now playing" item (site on the album line); nil when nothing worth showing.
    public func nowPlaying(at now: Date) -> NowPlaying? {
        guard state != .none, !title.isEmpty else { return nil }
        var np = NowPlaying(app: .browser, title: title, artist: artist, album: site, isPlaying: state == .playing,
                            duration: duration)
        if let position { np.setPosition(position, at: now) }
        return np
    }
}

/// Commands Perch sends to the extension.
public enum BrowserCommand: Equatable, Sendable {
    case toggle, next, previous
    case seek(TimeInterval)

    public var json: Data {
        var obj: [String: Any]
        switch self {
        case .toggle: obj = ["action": "toggle"]
        case .next: obj = ["action": "next"]
        case .previous: obj = ["action": "previous"]
        case .seek(let t): obj = ["action": "seek", "value": t]
        }
        return (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
    }
}
