import Foundation
import PerchCore

@MainActor func runInsightChecks() {
    func doneTask(_ at: String) -> TaskItem {
        TaskItem(title: at, day: DayKey(local(at), calendar: .current), isDone: true, completedAt: local(at),
                 createdAt: local("2026-11-01 09:00"), order: 1)
    }
    func session(_ start: String, minutes: Double) -> FocusSession {
        FocusSession(startedAt: local(start), activeSeconds: minutes * 60, mode: .stopwatch, completed: true)
    }
    let now = local("2026-12-03 16:00")
    suite("insight counts") {
        let tasks = [doneTask("2026-12-03 09:00"), doneTask("2026-12-03 11:00"), doneTask("2026-11-29 10:00"),
                     doneTask("2026-11-20 10:00"),
                     TaskItem(title: "open", day: DayKey(string: "2026-12-03"), createdAt: now, order: 2)]
        let sessions = [session("2026-12-03 10:00", minutes: 25), session("2026-12-01 10:00", minutes: 50),
                        session("2026-11-10 10:00", minutes: 60)]
        let s = Insights.summary(tasks: tasks, sessions: sessions, now: now)
        expectEqual(s.completedToday, 2)
        expectEqual(s.completedThisWeek, 3)
        expectEqual(s.focusToday, 25 * 60)
        expectEqual(s.focusThisWeekMinutes, 75)
        expectEqual(s.dailyCompleted.map(\.count), [0, 0, 1, 0, 0, 0, 2])
        expectEqual(s.dailyCompleted.last?.day.string, "2026-12-03")
    }
    suite("streak") {
        let tasks = [doneTask("2026-12-03 09:00"), doneTask("2026-12-02 09:00")]
        let sessions = [session("2026-12-01 10:00", minutes: 10)]
        expectEqual(Insights.summary(tasks: tasks, sessions: sessions, now: now).streakDays, 3)
        let gap = [doneTask("2026-12-03 09:00"), doneTask("2026-12-01 09:00")]
        expectEqual(Insights.summary(tasks: gap, sessions: [], now: now).streakDays, 1, "broken by gap")
        let fromYesterday = [doneTask("2026-12-02 09:00"), doneTask("2026-12-01 09:00")]
        expectEqual(Insights.summary(tasks: fromYesterday, sessions: [], now: now).streakDays, 2, "today not done yet")
        expectEqual(Insights.summary(tasks: [], sessions: [], now: now).streakDays, 0)
    }
    suite("best hours") {
        let sessions = [session("2026-12-01 10:30", minutes: 60), session("2026-12-02 10:00", minutes: 90),
                        session("2026-12-02 15:00", minutes: 20)]
        expectEqual(Insights.summary(tasks: [], sessions: sessions, now: now).bestHours, 10...11)
        expect(Insights.summary(tasks: [], sessions: [session("2026-12-02 10:00", minutes: 20)], now: now).bestHours == nil,
               "under 30 min total")
        let old = [session("2026-10-01 10:00", minutes: 200)]
        expect(Insights.summary(tasks: [], sessions: old, now: now).bestHours == nil, "older than 30 days ignored")
    }
}
