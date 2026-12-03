import Foundation
import PerchCore

func timedTask(_ title: String, day: String, hour: Int, minute: Int, done: Bool = false) -> TaskItem {
    TaskItem(title: title, day: DayKey(string: day), time: TimeOfDay(hour: hour, minute: minute), isDone: done,
             createdAt: local("2026-12-01 09:00"), order: 1)
}

@MainActor func runAlertChecks() {
    let meeting = ev("m1", "2026-12-04 10:00", "2026-12-04 10:30")
    suite("meeting alert fires once at lead time") {
        var s = AlertScheduler()
        expect(s.due(events: [meeting], tasks: [], now: local("2026-12-04 09:57")).isEmpty, "too early")
        let a = s.due(events: [meeting], tasks: [], now: local("2026-12-04 09:58"))
        expectEqual(a.count, 1)
        expectEqual(a.first?.title, "m1")
        expectEqual(a.first?.subjectTime, local("2026-12-04 10:00"))
        expect(s.due(events: [meeting], tasks: [], now: local("2026-12-04 09:59")).isEmpty, "not again")
    }
    suite("meeting alert carries join link") {
        var s = AlertScheduler()
        var m = meeting
        m.notes = "https://meet.google.com/abc-defg-hij"
        let a = s.due(events: [m], tasks: [], now: local("2026-12-04 09:58"))
        expectEqual(a.first?.kind, .meeting(eventID: "m1", joinURL: URL(string: "https://meet.google.com/abc-defg-hij")))
    }
    suite("task alert at due time") {
        var s = AlertScheduler()
        let t = timedTask("pay", day: "2026-12-04", hour: 14, minute: 30)
        expect(s.due(events: [], tasks: [t], now: local("2026-12-04 14:29")).isEmpty, "early")
        expectEqual(s.due(events: [], tasks: [t], now: local("2026-12-04 14:30")).map(\.title), ["pay"])
        expect(s.due(events: [], tasks: [t], now: local("2026-12-04 14:31")).isEmpty, "once")
    }
    suite("no alerts for done, untimed, all-day") {
        var s = AlertScheduler()
        let done = timedTask("done", day: "2026-12-04", hour: 9, minute: 0, done: true)
        let untimed = TaskItem(title: "u", day: DayKey(string: "2026-12-04"), createdAt: local("2026-12-01 09:00"), order: 1)
        let allDay = ev("ad", "2026-12-04 00:00", "2026-12-05 00:00", allDay: true)
        expect(s.due(events: [allDay], tasks: [done, untimed], now: local("2026-12-04 09:05")).isEmpty, "none")
    }
    suite("moved event alerts again at new time") {
        var s = AlertScheduler()
        _ = s.due(events: [meeting], tasks: [], now: local("2026-12-04 09:58"))
        let moved = ev("m1", "2026-12-04 10:30", "2026-12-04 11:00")
        expect(s.due(events: [moved], tasks: [], now: local("2026-12-04 10:27")).isEmpty, "not yet")
        expectEqual(s.due(events: [moved], tasks: [], now: local("2026-12-04 10:28")).count, 1)
    }
    suite("stale alerts at launch are skipped") {
        var s = AlertScheduler()
        expect(s.due(events: [meeting], tasks: [], now: local("2026-12-04 11:00")).isEmpty, "old meeting")
        let t = timedTask("t", day: "2026-12-04", hour: 8, minute: 0)
        expect(s.due(events: [], tasks: [t], now: local("2026-12-04 11:00")).isEmpty, "old task")
    }
    suite("in-window after short sleep still fires") {
        var s = AlertScheduler()
        expectEqual(s.due(events: [meeting], tasks: [], now: local("2026-12-04 10:05")).count, 1, "5 min late ok")
    }
    suite("snooze") {
        var s = AlertScheduler()
        let a = s.due(events: [meeting], tasks: [], now: local("2026-12-04 09:58"))
        s.snooze(a[0].id, until: local("2026-12-04 10:03"))
        expect(s.due(events: [meeting], tasks: [], now: local("2026-12-04 10:02")).isEmpty, "snoozed")
        expectEqual(s.due(events: [meeting], tasks: [], now: local("2026-12-04 10:03")).count, 1, "back")
        expect(s.due(events: [meeting], tasks: [], now: local("2026-12-04 10:04")).isEmpty, "once")
    }
    suite("long snooze survives staleness") {
        var s = AlertScheduler()
        let a = s.due(events: [meeting], tasks: [], now: local("2026-12-04 09:58"))
        s.snooze(a[0].id, until: local("2026-12-04 10:30"))
        expectEqual(s.due(events: [meeting], tasks: [], now: local("2026-12-04 10:30")).count, 1)
    }
    suite("simultaneous alerts ordered") {
        var s = AlertScheduler()
        let m2 = ev("m2", "2026-12-04 10:01", "2026-12-04 10:30")
        let a = s.due(events: [m2, meeting], tasks: [], now: local("2026-12-04 10:00"))
        expectEqual(a.map(\.title), ["m1", "m2"])
    }
    suite("lead time setting") {
        var s = AlertScheduler(leadTime: 600)
        expectEqual(s.due(events: [meeting], tasks: [], now: local("2026-12-04 09:50")).count, 1)
    }
}

func alert(_ id: String, at s: String) -> PerchAlert {
    PerchAlert(id: id, kind: .task(taskID: UUID()), title: id, fireAt: local(s), subjectTime: local(s))
}

@MainActor func runAlertQueueChecks() {
    suite("new alert is never swallowed by an ignored one") {
        var q = AlertQueue()
        expect(q.receive([alert("a", at: "2026-12-04 09:00")], now: local("2026-12-04 09:00")), "show a")
        expectEqual(q.current?.id, "a")
        expect(q.receive([alert("b", at: "2026-12-04 09:03")], now: local("2026-12-04 09:03")), "show b")
        expectEqual(q.current?.id, "b")
        expectEqual(q.pending.map(\.id), ["a"], "a kept for later")
        expectEqual(q.dismiss(now: local("2026-12-04 09:04"))?.id, "a", "a comes back after b")
    }
    suite("ignored alerts expire") {
        var q = AlertQueue()
        _ = q.receive([alert("a", at: "2026-12-04 09:00")], now: local("2026-12-04 09:00"))
        expect(!q.expire(now: local("2026-12-04 09:09")), "still fresh")
        expect(q.expire(now: local("2026-12-04 09:10")), "expired")
        expect(q.current == nil, "gone")
        _ = q.receive([alert("b", at: "2026-12-04 10:00")], now: local("2026-12-04 10:00"))
        _ = q.receive([alert("c", at: "2026-12-04 10:20")], now: local("2026-12-04 10:20"))
        expect(q.dismiss(now: local("2026-12-04 10:21")) == nil, "stale b dropped, not re-shown")
    }
    suite("simultaneous alerts queue in order") {
        var q = AlertQueue()
        _ = q.receive([alert("a", at: "2026-12-04 09:00"), alert("b", at: "2026-12-04 09:00")], now: local("2026-12-04 09:00"))
        expectEqual(q.current?.id, "a")
        expectEqual(q.dismiss(now: local("2026-12-04 09:01"))?.id, "b")
        expect(q.dismiss(now: local("2026-12-04 09:02")) == nil, "empty")
    }
    suite("duplicate receive ignored") {
        var q = AlertQueue()
        let a = alert("a", at: "2026-12-04 09:00")
        _ = q.receive([a], now: local("2026-12-04 09:00"))
        expect(!q.receive([a], now: local("2026-12-04 09:00")), "no change")
        expect(q.pending.isEmpty, "not queued twice")
    }
}

