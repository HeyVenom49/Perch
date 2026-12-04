import Foundation

/// When the live-levels tap may start again after a failure, and when the failure is worth telling the user about.
///
/// Two causes: the tap failed to start (a Core Audio error) or it ran but stayed silent while music played
/// (most likely a declined permission, but also a quiet intro or a muted player). Either one keeps the bars
/// procedural; each cause retries at most once a minute; the settings note shows only once a retry has failed
/// too. Hearing real audio clears everything.
public struct AudioRetryPolicy: Equatable, Sendable {
    public enum Cause: Hashable, Sendable { case startError, silence }

    public static let backoff: TimeInterval = 60

    /// Failures since the tap last delivered real audio (or since the visualiser was switched on).
    public private(set) var consecutiveFailures = 0
    private var lastFailure: [Cause: Date] = [:]

    public init() {}

    /// Something failed and nothing has been heard since: the bars stay procedural.
    public var suspended: Bool { consecutiveFailures > 0 }
    /// The failure has outlasted a retry: show the settings note.
    public var showsNote: Bool { consecutiveFailures >= 2 }

    /// Whether the tap may (re)start now: no cause failed within the last `backoff` seconds.
    public func mayStart(now: Date) -> Bool {
        lastFailure.values.allSatisfy { now.timeIntervalSince($0) >= Self.backoff }
    }

    public mutating func failed(_ cause: Cause, now: Date) {
        consecutiveFailures += 1
        lastFailure[cause] = now
    }

    /// The tap delivered non-silent audio, or the user switched the visualiser on: start over.
    public mutating func reset() {
        consecutiveFailures = 0
        lastFailure = [:]
    }
}
