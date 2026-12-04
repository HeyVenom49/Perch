import Foundation
import PerchUI
import PerchCore

@MainActor func runInkChecks() {
    suite("text colours are readable on black") {
        expect(Ink.contrastOnBlack(Ink.Level.secondary) >= 4.5, "secondary \(Ink.contrastOnBlack(Ink.Level.secondary))")
        expect(Ink.contrastOnBlack(Ink.Level.tertiary) >= 4.5, "tertiary \(Ink.contrastOnBlack(Ink.Level.tertiary))")
        expect(Ink.contrastOnBlack(Ink.Level.decorative) < 3, "decorative is non-text only")
        expect(abs(Ink.contrastOnBlack(1.0) - 21) < 0.01, "white on black is 21:1")
    }
}

@MainActor func runUIModelChecks() {
    let now = local("2026-12-04 10:42")
    suite("relative meeting times") {
        func r(_ start: String, _ end: String) -> String { Format.relative(to: local(start), end: local(end), now: now) }
        expectEqual(Format.relative(to: now.addingTimeInterval(59), end: now.addingTimeInterval(600), now: now), "In 1 min")
        expectEqual(r("2026-12-04 11:41", "2026-12-04 12:00"), "In 59 min")
        expectEqual(r("2026-12-04 11:42", "2026-12-04 12:00"), "In 1 h")
        expectEqual(r("2026-12-04 14:30", "2026-12-04 15:00"), "In 3 h 48 min")
        expectEqual(r("2026-12-04 10:30", "2026-12-04 11:00"), "Now")
        expectEqual(r("2026-12-04 09:00", "2026-12-04 10:00"), "Ended")
        expectEqual(r("2026-12-05 09:00", "2026-12-05 10:00"), "Tomorrow")
    }
    suite("date wording") {
        expectEqual(Format.homeDate(now), "Friday 4 December")
        let today = DayKey(string: "2026-12-04")!
        expectEqual(Format.dayHeading(today, today: today), "Today")
        expectEqual(Format.dayHeading(DayKey(string: "2026-12-05")!, today: today), "Tomorrow")
        expectEqual(Format.dayHeading(DayKey(string: "2026-12-06")!, today: today), "Sunday 6 December")
        expectEqual(Format.timeRange(local("2026-12-04 14:30"), local("2026-12-04 15:00")), "14:30 – 15:00")
    }
    suite("places") {
        expectEqual(Place.from(tab: "tasks"), .today)
        expectEqual(Place.from(tab: "calendar"), .upNext)
        expectEqual(Place.from(tab: "focus"), .focus)
        expectEqual(Place.from(tab: "music"), .playing)
        expectEqual(Place.from(tab: "shelf"), .shelf)
        expect(Place.from(tab: "bogus") == nil, "unknown")
        expectEqual(Place.allCases.map(\.shortcut), [1, 2, 3, 4, 5, 6, 7, 8, 9])
        expectEqual(Place.home.height, 205); expectEqual(Place.notes.height, 380)
        expectEqual(Place.playing.title, "Music")
        expectEqual(Place.focus.title, "Focus")
        expectEqual(Place.insights.shortcut, 9, "⌘1…⌘9")
        expectEqual(FocusModel(display: "25:00", idleLabel: "25 min").idleLabel, "25 min")
    }
    suite("task and event rows") {
        let today = DayKey(string: "2026-12-04")!
        let timed = TaskItem(title: "Send invoice", day: today, time: TimeOfDay(hour: 11, minute: 0), createdAt: now, order: 1)
        let carried = TaskItem(title: "Review", day: DayKey(string: "2026-12-02"), createdAt: now, order: 2)
        expectEqual(TaskRowModel(task: timed, today: today).time, "11:00")
        expect(TaskRowModel(task: carried, today: today).carried, "carried")
        let tasks = (0..<7).map { TaskItem(title: "t\($0)", day: today, createdAt: now, order: Double($0)) }
        let (rows, more) = TaskRowModel.todayPreview(tasks, today: today, limit: 4)
        expectEqual(rows.count, 4); expectEqual(more, 3)
        let live = EventModel(event: ev("Standup", "2026-12-04 10:30", "2026-12-04 11:00"), now: now)
        expect(live.isLive, "live"); expectEqual(live.relative, "Now"); expectEqual(live.timeRange, "10:30 – 11:00")
    }
}

@MainActor func runSweepChecks() {
    suite("focus time reads like the rest of Perch") {
        expectEqual(Format.focusTime(minutes: 0), "0 min")
        expectEqual(Format.focusTime(minutes: 45), "45 min")
        expectEqual(Format.focusTime(minutes: 60), "1 h")
        expectEqual(Format.focusTime(minutes: 260), "4 h 20 min")
    }
}
