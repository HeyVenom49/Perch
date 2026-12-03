import Foundation

public enum CalendarQueries {
    /// Events not yet ended within `days` days (today counts as day 1), grouped by local start day.
    /// In-progress events sit under today. All-day events first, then by start.
    public static func upcoming(_ events: [CalendarEvent], now: Date, days: Int = 14,
                                calendar: Calendar = .current) -> [(day: DayKey, events: [CalendarEvent])] {
        let today = DayKey(now, calendar: calendar)
        let limit = today.adding(days: days, calendar: calendar)
        var seen = Set<String>()
        var groups: [DayKey: [CalendarEvent]] = [:]
        for e in events where e.end > now || (e.end == e.start && e.start >= now) {
            guard seen.insert(e.id).inserted else { continue }
            let startDay = DayKey(e.start, calendar: calendar)
            let day = max(startDay, today)
            guard day < limit else { continue }
            groups[day, default: []].append(e)
        }
        return groups.keys.sorted().map { day in
            (day, groups[day]!.sorted { a, b in
                if a.isAllDay != b.isAllDay { return a.isAllDay }
                return (a.start, a.title) < (b.start, b.title)
            })
        }
    }

    /// The next timed event that hasn't ended yet.
    public static func next(_ events: [CalendarEvent], now: Date) -> CalendarEvent? {
        events.filter { !$0.isAllDay && $0.end > now }.min { $0.start < $1.start }
    }
}
