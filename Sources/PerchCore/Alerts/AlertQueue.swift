import Foundation

/// Which alert is on screen. New alerts always show right away (an ignored card can't swallow
/// later ones); the one they replace waits its turn; alerts expire 10 minutes after their time.
public struct AlertQueue: Sendable {
    public static let expiry: TimeInterval = 600
    public private(set) var current: PerchAlert?
    public private(set) var pending: [PerchAlert] = []

    public init() {}

    static func isExpired(_ a: PerchAlert, now: Date) -> Bool {
        now >= a.subjectTime.addingTimeInterval(expiry)
    }

    /// Returns true when `current` changed (the caller presents it: chime, card or banner).
    @discardableResult
    public mutating func receive(_ alerts: [PerchAlert], now: Date) -> Bool {
        let fresh = alerts.filter { a in
            a.id != current?.id && !pending.contains { $0.id == a.id } && !Self.isExpired(a, now: now)
        }
        guard let first = fresh.first else { return false }
        var waiting = Array(fresh.dropFirst())
        if let current, !Self.isExpired(current, now: now) { waiting.append(current) }
        pending = (waiting + pending).filter { !Self.isExpired($0, now: now) }
        current = first
        return true
    }

    /// Clears the current alert and returns the next one to show, if any.
    @discardableResult
    public mutating func dismiss(now: Date) -> PerchAlert? {
        pending.removeAll { Self.isExpired($0, now: now) }
        current = pending.isEmpty ? nil : pending.removeFirst()
        return current
    }

    /// Drops an expired current alert (moving on to the next). Returns true if it changed.
    @discardableResult
    public mutating func expire(now: Date) -> Bool {
        guard let current, Self.isExpired(current, now: now) else { return false }
        dismiss(now: now)
        return true
    }
}
