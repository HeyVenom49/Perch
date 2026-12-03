import Foundation
import PerchCore

@MainActor func runPlanningChecks() {
    let today = DayKey(string: "2026-12-03")!
    func task(_ title: String, _ day: String?, time: TimeOfDay? = nil, order: Double, done: Date? = nil) -> TaskItem {
        TaskItem(title: title, day: day.flatMap(DayKey.init(string:)), time: time, isDone: done != nil,
                 completedAt: done, createdAt: local("2026-12-01 09:00"), order: order)
    }
    suite("week grouping") {
        let tasks = [
            task("carried", "2026-12-02", order: 1),
            task("today", "2026-12-03", order: 2),
            task("tomorrow-b", "2026-12-04", order: 4),
            task("tomorrow-a", "2026-12-04", time: TimeOfDay(hour: 8, minute: 0), order: 5),
            task("done-tomorrow", "2026-12-04", order: 3, done: local("2026-12-04 09:00")),
            task("inbox", nil, order: 6),
            task("far", "2026-12-20", order: 7),
        ]
        let w = TaskQueries.week(tasks, from: today, days: 3)
        expectEqual(w.map(\.day.string), ["2026-12-03", "2026-12-04", "2026-12-05"])
        expectEqual(w[0].tasks.map(\.title), ["carried", "today"])
        expectEqual(w[1].tasks.map(\.title), ["tomorrow-a", "tomorrow-b", "done-tomorrow"])
        expect(w[2].tasks.isEmpty, "empty day")
    }
    suite("plan my day around meetings") {
        let tasks = [task("a", "2026-12-03", order: 1), task("b", "2026-12-03", order: 2),
                     task("c", "2026-12-03", order: 3), task("d", "2026-12-03", order: 4),
                     task("timed", "2026-12-03", time: TimeOfDay(hour: 16, minute: 0), order: 0),
                     task("done", "2026-12-03", order: 5, done: local("2026-12-03 08:00"))]
        let events = [ev("m1", "2026-12-03 10:00", "2026-12-03 11:00"), ev("m2", "2026-12-03 11:35", "2026-12-03 12:00"),
                      ev("allday", "2026-12-03 00:00", "2026-12-04 00:00", allDay: true)]
        let plan = DayPlanner.plan(tasks: tasks, events: events, now: local("2026-12-03 09:40"))
        let byTitle = Dictionary(uniqueKeysWithValues: plan.map { p in (tasks.first { $0.id == p.id }!.title, p.time) })
        // Free: 09:45–10:00 (too short), 11:05–11:35 (30 min), 12:05–18:00.
        expectEqual(byTitle["a"], TimeOfDay(hour: 11, minute: 5))
        expectEqual(byTitle["b"], TimeOfDay(hour: 12, minute: 5))
        expectEqual(byTitle["c"], TimeOfDay(hour: 12, minute: 35))
        expectEqual(byTitle["d"], TimeOfDay(hour: 13, minute: 5))
        expect(byTitle["timed"] == nil && byTitle["done"] == nil, "timed/done untouched")
    }
    suite("plan skips short gaps") {
        let tasks = [task("a", "2026-12-03", order: 1), task("b", "2026-12-03", order: 2)]
        let events = [ev("m1", "2026-12-03 10:00", "2026-12-03 11:00"), ev("m2", "2026-12-03 11:30", "2026-12-03 12:00")]
        let plan = DayPlanner.plan(tasks: tasks, events: events, now: local("2026-12-03 09:00"))
        expectEqual(plan.map(\.time), [TimeOfDay(hour: 9, minute: 0), TimeOfDay(hour: 9, minute: 30)])
        let later = DayPlanner.plan(tasks: tasks, events: events, now: local("2026-12-03 09:40"))
        expectEqual(later.map(\.time), [TimeOfDay(hour: 12, minute: 5), TimeOfDay(hour: 12, minute: 35)],
                    "09:45–10:00 and 11:05–11:30 too short")
    }
    suite("plan after workday or nothing to plan") {
        let tasks = [task("a", "2026-12-03", order: 1)]
        expect(DayPlanner.plan(tasks: tasks, events: [], now: local("2026-12-03 17:50")).isEmpty, "too late")
        expect(DayPlanner.plan(tasks: [], events: [], now: local("2026-12-03 09:00")).isEmpty, "nothing")
        let early = DayPlanner.plan(tasks: tasks, events: [], now: local("2026-12-03 06:10"))
        expectEqual(early.first?.time, TimeOfDay(hour: 9, minute: 0), "not before 09:00")
    }
    suite("wrap up") {
        let tasks = [task("done", "2026-12-03", order: 1, done: local("2026-12-03 15:00")),
                     task("old-done", "2026-12-01", order: 2, done: local("2026-12-01 15:00")),
                     task("open", "2026-12-03", order: 3), task("carried", "2026-12-01", order: 4),
                     task("tomorrow", "2026-12-04", order: 5), task("inbox", nil, order: 6)]
        let w = DayPlanner.wrapUp(tasks: tasks, today: today)
        expectEqual(w.completed.map(\.title), ["done"])
        expectEqual(w.leftover.map(\.title), ["carried", "open"])
    }
}
