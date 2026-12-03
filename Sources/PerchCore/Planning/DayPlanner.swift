import Foundation

public struct WrapUp: Equatable, Sendable {
    public var completed: [TaskItem]
    public var leftover: [TaskItem]
}

/// Fits today's untimed tasks into free time around meetings, most important (highest in the list) first.
public enum DayPlanner {
    public static let dayStartHour = 9
    public static let dayEndHour = 18
    public static let taskMinutes = 30
    public static let bufferAfterMeeting: TimeInterval = 5 * 60

    public static func plan(tasks: [TaskItem], events: [CalendarEvent], now: Date,
                            calendar: Calendar = .current) -> [(id: UUID, time: TimeOfDay)] {
        let today = DayKey(now, calendar: calendar)
        let candidates = TaskQueries.today(tasks, today: today, calendar: calendar).filter { !$0.isDone && $0.time == nil }
        guard !candidates.isEmpty else { return [] }
        let dayStart = today.startDate(calendar: calendar)
        guard let workStart = calendar.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: dayStart),
              let workEnd = calendar.date(bySettingHour: dayEndHour, minute: 0, second: 0, of: dayStart) else { return [] }
        var cursor = max(workStart, roundUp(now, minutes: 15, calendar: calendar))
        let busy = events.filter { !$0.isAllDay && $0.end > cursor && $0.start < workEnd }
            .map { ($0.start, $0.end.addingTimeInterval(bufferAfterMeeting)) }
            .sorted { $0.0 < $1.0 }
        let length = TimeInterval(taskMinutes * 60)
        var out: [(UUID, TimeOfDay)] = []
        var remaining = candidates[...]
        var busyIndex = 0
        while let task = remaining.first, cursor.addingTimeInterval(length) <= workEnd {
            // Skip past meetings overlapping the slot [cursor, cursor+length).
            if busyIndex < busy.count, busy[busyIndex].0 < cursor.addingTimeInterval(length) {
                cursor = max(cursor, busy[busyIndex].1)
                busyIndex += 1
                continue
            }
            let c = calendar.dateComponents([.hour, .minute], from: cursor)
            out.append((task.id, TimeOfDay(hour: c.hour ?? 0, minute: c.minute ?? 0)))
            remaining = remaining.dropFirst()
            cursor = cursor.addingTimeInterval(length)
        }
        return out
    }

    static func roundUp(_ date: Date, minutes: Int, calendar: Calendar) -> Date {
        let c = calendar.dateComponents([.minute, .second, .nanosecond], from: date)
        let m = c.minute ?? 0
        let extra = (minutes - m % minutes) % minutes
        let floored = calendar.date(bySetting: .second, value: 0, of: date) ?? date
        let base = calendar.date(byAdding: .nanosecond, value: -(c.nanosecond ?? 0), to: floored) ?? floored
        if extra == 0 && (c.second ?? 0) == 0 { return base }
        return calendar.date(byAdding: .minute, value: extra == 0 ? minutes : extra, to: base) ?? date
    }

    public static func wrapUp(tasks: [TaskItem], today: DayKey, calendar: Calendar = .current) -> WrapUp {
        let completed = tasks.filter { t in t.isDone && t.completedAt.map { DayKey($0, calendar: calendar) == today } == true }
            .sorted { $0.completedAt! < $1.completedAt! }
        let leftover = tasks.filter { t in !t.isDone && t.day.map { $0 <= today } == true }
            .sorted { ($0.day!, $0.order) < ($1.day!, $1.order) }
        return WrapUp(completed: completed, leftover: leftover)
    }
}
