import Foundation
import PerchCore

public extension TaskRowModel {
    init(task: TaskItem, today: DayKey) {
        self.init(id: task.id, title: task.title,
                  time: task.time.map { String(format: "%02d:%02d", $0.hour, $0.minute) },
                  carried: TaskQueries.isCarriedOver(task, today: today), done: task.isDone)
    }

    /// Home's short list: open tasks for today (carried first by the usual order), then the count left over.
    static func todayPreview(_ tasks: [TaskItem], today: DayKey, limit: Int = 4) -> ([TaskRowModel], more: Int) {
        let open = TaskQueries.today(tasks, today: today).filter { !$0.isDone }
        return (open.prefix(limit).map { TaskRowModel(task: $0, today: today) }, max(0, open.count - limit))
    }

    /// Done out of total for today's list (open tasks due by today plus tasks finished today).
    static func todayProgress(_ tasks: [TaskItem], today: DayKey) -> (done: Int, total: Int) {
        let all = TaskQueries.today(tasks, today: today)
        return (all.filter(\.isDone).count, all.count)
    }
}

public extension EventModel {
    init(event e: CalendarEvent, now: Date) {
        self.init(id: e.id, title: e.title,
                  timeRange: e.isAllDay ? "All day" : Format.timeRange(e.start, e.end),
                  relative: e.isAllDay ? "All day" : Format.relative(to: e.start, end: e.end, now: now),
                  colorHex: e.colorHex, joinURL: e.joinURL, isLive: !e.isAllDay && e.start <= now && now < e.end,
                  isAllDay: e.isAllDay, location: e.location)
    }
}
