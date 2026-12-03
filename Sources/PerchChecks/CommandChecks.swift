import Foundation
import PerchCore

@MainActor func runCommandChecks() {
    func c(_ s: String) -> PerchCommand? { URL(string: s).flatMap(PerchCommand.parse) }
    suite("perch:// add") {
        expectEqual(c("perch://add?text=call%20mom%20tomorrow%20at%205pm"), .add(text: "call mom tomorrow at 5pm", inbox: false))
        expectEqual(c("perch://add?text=read+book&inbox=1"), .add(text: "read book", inbox: true))
        expectEqual(c("PERCH://ADD?text=x"), .add(text: "x", inbox: false))
        expect(c("perch://add") == nil, "missing text")
        expect(c("perch://add?text=%20%20") == nil, "blank text")
        expectEqual(c("perch:add?text=y"), .add(text: "y", inbox: false), "no slashes")
        expectEqual(c("perch://add?text=learn%20C%2B%2B"), .add(text: "learn C++", inbox: false), "encoded plus kept")
    }
    suite("perch:// focus") {
        expectEqual(c("perch://focus/start?minutes=45"), .focusStart(minutes: 45))
        expectEqual(c("perch://focus/start"), .focusStart(minutes: 25))
        expectEqual(c("perch://focus/start?minutes=9999"), .focusStart(minutes: 180))
        expectEqual(c("perch://focus/start?minutes=-3"), .focusStart(minutes: 1))
        expectEqual(c("perch://focus/start?minutes=abc"), .focusStart(minutes: 25))
        expectEqual(c("perch://focus/start?minutes=0"), .focusStart(minutes: nil))
        expectEqual(c("perch://focus/start?mode=stopwatch"), .focusStart(minutes: nil))
        expectEqual(c("perch://focus/stop"), .focusStop)
        expect(c("perch://focus") == nil, "bare focus")
    }
    suite("perch:// open and today") {
        expectEqual(c("perch://open"), .open(tab: nil))
        expectEqual(c("perch://open?tab=Calendar"), .open(tab: "calendar"))
        expectEqual(c("perch://open?tab=bogus"), .open(tab: nil))
        expectEqual(c("perch://today"), .today)
        expect(c("perch://launch-missiles") == nil, "unknown")
        expect(c("https://add?text=x") == nil, "other scheme")
    }
    suite("today summary") {
        let now = local("2026-12-04 10:00")
        let tasks = [
            TaskItem(title: "carried", day: DayKey(string: "2026-12-03"), createdAt: now, order: 1),
            TaskItem(title: "call", day: DayKey(string: "2026-12-04"), time: TimeOfDay(hour: 17, minute: 0), createdAt: now, order: 2),
            TaskItem(title: "done", day: DayKey(string: "2026-12-04"), isDone: true, completedAt: now, createdAt: now, order: 3),
        ]
        let events = [ev("Standup", "2026-12-04 09:30", "2026-12-04 09:45"), ev("Review", "2026-12-04 14:00", "2026-12-04 15:00"),
                      ev("Tomorrow", "2026-12-05 09:00", "2026-12-05 10:00")]
        let text = TodaySummary.text(tasks: tasks, events: events, now: now)
        let lines = text.components(separatedBy: "\n")
        expect(lines.first?.hasPrefix("Today — ") == true, "header: \(lines.first ?? "")")
        expect(text.contains("• 17:00 call"), "timed task")
        expect(text.contains("• carried ↩"), "carried")
        expect(text.contains("✓ done"), "done")
        expect(text.contains("Review"), "remaining event")
        expect(!text.contains("Standup"), "past event left out")
        expect(!text.contains("Tomorrow"), "tomorrow left out")
        expect(TodaySummary.text(tasks: [], events: [], now: now).contains("Nothing planned."), "empty")
    }
}
