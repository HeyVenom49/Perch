import Foundation

public struct MeetingCountdown: Equatable, Sendable {
    public var eventID: String
    public var title: String
    public var minutes: Int
    public var colorHex: String?

    public init(eventID: String, title: String, minutes: Int, colorHex: String?) {
        self.eventID = eventID; self.title = title; self.minutes = minutes; self.colorHex = colorHex
    }
}

public enum PowerState: Equatable, Sendable {
    case battery(percent: Int)
    case ac(percent: Int, charging: Bool)
}

/// What the closed notch's ears show; the highest case wins.
public enum EarsKind: Comparable, Sendable {
    case none, music, meeting, focus, charging

    public static func winner(_ candidates: [EarsKind]) -> EarsKind {
        candidates.max() ?? .none
    }
}

public enum NotchMoments {
    public static let countdownLead: TimeInterval = 600

    /// The soonest timed event starting within the lead window, skipping events whose alert is on screen.
    public static func countdown(events: [CalendarEvent], now: Date, suppressedEventIDs: Set<String>) -> MeetingCountdown? {
        let next = events
            .filter { !$0.isAllDay && !suppressedEventIDs.contains($0.id)
                && $0.start > now && $0.start.timeIntervalSince(now) <= countdownLead }
            .min { $0.start < $1.start }
        guard let e = next else { return nil }
        let minutes = max(1, Int((e.start.timeIntervalSince(now) / 60).rounded(.up)))
        return MeetingCountdown(eventID: e.id, title: e.title, minutes: minutes, colorHex: e.colorHex)
    }

    /// What glows out from under the closed notch.
    public enum Glow: Equatable, Sendable { case none, cover, charging }

    /// The charging moment glows green; otherwise playing music glows in the cover's colour, whatever the
    /// ears show (a timer or meeting countdown takes the ears, not the music's light). Nothing while open.
    public static func glow(ears: EarsKind, panelOpen: Bool, musicPlaying: Bool, hasCoverColour: Bool) -> Glow {
        guard !panelOpen else { return .none }
        if ears == .charging { return .charging }
        return musicPlaying && hasCoverColour ? .cover : .none
    }

    /// The Mac's output volume as the volume bar shows it: empty while muted; nil when the output has no volume.
    public static func shownVolume(_ volume: Double?, muted: Bool) -> Double? {
        guard let volume else { return nil }
        return muted ? 0 : min(1, max(0, volume))
    }

    /// True when the Mac was just plugged in (not on first sample at launch).
    public static func chargingStarted(previous: PowerState?, current: PowerState) -> Bool {
        guard case .battery = previous, case .ac = current else { return false }
        return true
    }
}
