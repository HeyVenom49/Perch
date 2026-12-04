import Foundation

/// Pure focus timer. Time only accrues while `.running`; callers pass the current date.
public struct FocusTimer: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        case running(since: Date)
        case paused
        case finished
    }

    public private(set) var mode: FocusMode
    public private(set) var phase: Phase = .idle
    public private(set) var startedAt: Date?
    /// Active seconds banked before the current running stretch.
    private var banked: TimeInterval = 0

    public static func countdown(minutes: Int) -> FocusTimer {
        FocusTimer(mode: .countdown(seconds: TimeInterval(minutes * 60)))
    }
    public static func stopwatch() -> FocusTimer { FocusTimer(mode: .stopwatch) }

    private init(mode: FocusMode) { self.mode = mode }

    private var target: TimeInterval? {
        if case .countdown(let s) = mode { return s }
        return nil
    }

    public var isRunning: Bool { if case .running = phase { return true }; return false }

    public mutating func start(at date: Date) {
        guard phase == .idle else { return }
        startedAt = date
        phase = .running(since: date)
    }

    public mutating func pause(at date: Date) {
        guard case .running(let since) = phase else { return }
        banked += max(0, date.timeIntervalSince(since))
        if let target { banked = min(banked, target) }
        phase = .paused
    }

    public mutating func resume(at date: Date) {
        guard phase == .paused else { return }
        phase = .running(since: date)
    }

    /// The session's length in seconds (nil for a stopwatch).
    public var targetSeconds: TimeInterval? { target }

    public mutating func addFiveMinutes() { addMinutes(5) }

    /// Lengthens a countdown; a finished one becomes paused so it can carry on.
    public mutating func addMinutes(_ minutes: Int) {
        guard let target, minutes > 0 else { return }
        mode = .countdown(seconds: target + TimeInterval(minutes * 60))
        if phase == .finished { phase = .paused }
    }

    public mutating func stop(at date: Date) -> FocusSession? {
        guard let startedAt else { return nil }
        let session = FocusSession(startedAt: startedAt, activeSeconds: elapsed(at: date),
                                   mode: mode, completed: phase == .finished)
        self = FocusTimer(mode: mode)
        return session
    }

    public func elapsed(at date: Date) -> TimeInterval {
        var e = banked
        if case .running(let since) = phase { e += max(0, date.timeIntervalSince(since)) }
        if let target { e = min(e, target) }
        return e
    }

    public func remaining(at date: Date) -> TimeInterval? {
        target.map { max(0, $0 - elapsed(at: date)) }
    }

    /// True exactly once: when a running countdown reaches zero.
    public mutating func checkFinished(at date: Date) -> Bool {
        guard isRunning, let target, elapsed(at: date) >= target else { return false }
        banked = target
        phase = .finished
        return true
    }
}
