import Foundation

public struct InsightSummary: Equatable, Sendable {
    public var completedToday: Int
    public var completedThisWeek: Int
    public var focusToday: TimeInterval
    public var focusThisWeekMinutes: Int
    public var streakDays: Int
    /// Start hours of the best 2-hour focus window (e.g. 10...11 means 10:00–12:00).
    public var bestHours: ClosedRange<Int>?
    public var dailyCompleted: [DayCount]
    /// Whole focus minutes per day, last 7 days ending today.
    public var dailyFocusMinutes: [DayCount] = []

    public struct DayCount: Equatable, Sendable {
        public var day: DayKey
        public var count: Int
    }
}

public enum Insights {
    public static func summary(tasks: [TaskItem], sessions: [FocusSession], now: Date,
                               calendar: Calendar = .current) -> InsightSummary {
        let today = DayKey(now, calendar: calendar)
        let weekStart = today.adding(days: -6, calendar: calendar)
        let doneDays = tasks.compactMap { t in t.isDone ? t.completedAt.map { DayKey($0, calendar: calendar) } : nil }
        let focusByDay = Dictionary(grouping: sessions) { DayKey($0.startedAt, calendar: calendar) }
            .mapValues { $0.reduce(0) { $0 + $1.activeSeconds } }

        let daily = (0..<7).map { i -> InsightSummary.DayCount in
            let d = weekStart.adding(days: i, calendar: calendar)
            return .init(day: d, count: doneDays.filter { $0 == d }.count)
        }
        let dailyFocus = (0..<7).map { i -> InsightSummary.DayCount in
            let d = weekStart.adding(days: i, calendar: calendar)
            return .init(day: d, count: Int((focusByDay[d] ?? 0) / 60))
        }
        let focusWeek = focusByDay.filter { $0.key >= weekStart && $0.key <= today }.values.reduce(0, +)

        // Streak: consecutive active days ending today, or yesterday if today has nothing yet.
        let active = Set(doneDays).union(focusByDay.filter { $0.value > 0 }.keys)
        var day = active.contains(today) ? today : today.adding(days: -1, calendar: calendar)
        var streak = 0
        while active.contains(day) { streak += 1; day = day.adding(days: -1, calendar: calendar) }

        return InsightSummary(completedToday: doneDays.filter { $0 == today }.count,
                              completedThisWeek: doneDays.filter { $0 >= weekStart && $0 <= today }.count,
                              focusToday: focusByDay[today] ?? 0,
                              focusThisWeekMinutes: Int(focusWeek / 60),
                              streakDays: streak,
                              bestHours: bestHours(sessions, now: now, calendar: calendar),
                              dailyCompleted: daily, dailyFocusMinutes: dailyFocus)
    }

    /// The 2-hour window with the most focus time over the last 30 days (sessions spread across the hours they cover).
    static func bestHours(_ sessions: [FocusSession], now: Date, calendar: Calendar) -> ClosedRange<Int>? {
        let since = now.addingTimeInterval(-30 * 86_400)
        var perHour = [TimeInterval](repeating: 0, count: 24)
        for s in sessions where s.startedAt >= since {
            var t = s.startedAt
            var left = s.activeSeconds
            while left > 0 {
                let hour = calendar.component(.hour, from: t)
                let nextHour = calendar.dateInterval(of: .hour, for: t)?.end ?? t.addingTimeInterval(3600)
                let chunk = min(left, nextHour.timeIntervalSince(t))
                perHour[hour] += chunk
                left -= chunk
                t = nextHour
            }
        }
        guard perHour.reduce(0, +) >= 30 * 60 else { return nil }
        let best = (0..<23).max { perHour[$0] + perHour[$0 + 1] < perHour[$1] + perHour[$1 + 1] }!
        return best...(best + 1)
    }
}
