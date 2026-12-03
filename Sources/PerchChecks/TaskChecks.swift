import Foundation
import PerchCore

/// Controllable clock for store checks.
@MainActor final class TestClock {
    var now: Date
    init(_ s: String) { now = TestClock.date(s) }
    static func date(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }
    func set(_ s: String) { now = TestClock.date(s) }
}

@MainActor func makeStore(_ clock: TestClock, url: URL = tempFileURL()) -> PlannerStore {
    PlannerStore(file: PlannerFile(url: url), now: { [clock] in MainActor.assumeIsolated { clock.now } })
}

@MainActor func runTaskChecks() {
    suite("addTask validation") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        expect(store.addTask(title: "   ", day: store.today) == nil, "blank rejected")
        expect(store.addTask(title: "\n\t", day: nil) == nil, "whitespace rejected")
        expect(store.data.tasks.isEmpty, "nothing created")
        expectEqual(store.addTask(title: " Call\nmom ", day: store.today)?.title, "Call mom")
    }
    suite("today ordering and inbox") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        store.addTask(title: "b", day: store.today)
        store.addTask(title: "a", day: store.today, time: TimeOfDay(hour: 9, minute: 0))
        store.addTask(title: "c", day: store.today, time: TimeOfDay(hour: 14, minute: 30))
        store.addTask(title: "inbox", day: nil)
        expectEqual(store.todayTasks().map(\.title), ["a", "c", "b"])
        expectEqual(store.inboxTasks().map(\.title), ["inbox"])
    }
    suite("carry forward across midnight") {
        let clock = TestClock("2026-12-03 10:00")
        let store = makeStore(clock)
        let open = store.addTask(title: "open", day: store.today)!
        let done = store.addTask(title: "done", day: store.today)!
        store.setDone(done.id, true)
        clock.set("2026-12-04 00:01")
        expectEqual(store.today.string, "2026-12-04")
        expectEqual(store.todayTasks().map(\.title), ["open"])
        expect(TaskQueries.isCarriedOver(store.data.tasks.first { $0.id == open.id }!, today: store.today), "carried")
    }
    suite("setDone") {
        let clock = TestClock("2026-12-03 10:00")
        let store = makeStore(clock)
        let t = store.addTask(title: "x", day: store.today)!
        store.setDone(t.id, true)
        expectEqual(store.data.tasks[0].completedAt, clock.now)
        expect(store.data.tasks[0].isDone, "done")
        expectEqual(store.todayTasks().map(\.title), ["x"], "done today still listed")
        store.setDone(t.id, false)
        expect(store.data.tasks[0].completedAt == nil && !store.data.tasks[0].isDone, "cleared")
    }
    suite("move") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        let a = store.addTask(title: "a", day: store.today)!
        store.addTask(title: "b", day: store.today)
        let c = store.addTask(title: "c", day: store.today)!
        store.move(c.id, before: a.id)
        expectEqual(store.todayTasks().map(\.title), ["c", "a", "b"])
        store.move(c.id, before: nil)
        expectEqual(store.todayTasks().map(\.title), ["a", "b", "c"])
    }
    suite("store persistence") {
        let clock = TestClock("2026-12-03 10:00")
        let url = tempFileURL()
        let store = makeStore(clock, url: url)
        let t = store.addTask(title: "keep", day: nil)!
        expectEqual(makeStore(clock, url: url).data.tasks.map(\.title), ["keep"])
        store.updateTask(t.id) { $0.title = "kept" }
        expectEqual(makeStore(clock, url: url).data.tasks.map(\.title), ["kept"])
        store.deleteTask(t.id)
        expect(makeStore(clock, url: url).data.tasks.isEmpty, "deleted on disk")
    }
    suite("store recovered load reports error") {
        let clock = TestClock("2026-12-03 10:00")
        let url = tempFileURL()
        let file = PlannerFile(url: url)
        let a = samplePlannerData(title: "A")
        try file.save(a); try file.save(samplePlannerData(title: "B"))
        try Data("{not json".utf8).write(to: url)
        let store = makeStore(clock, url: url)
        expectEqual(store.data, a)
        expect(store.lastError != nil, "lastError set")
    }
    suite("logFocus persists") {
        let clock = TestClock("2026-12-03 10:00")
        let url = tempFileURL()
        let store = makeStore(clock, url: url)
        let s = FocusSession(startedAt: clock.now, activeSeconds: 600, mode: .stopwatch, completed: false)
        store.logFocus(s)
        expectEqual(makeStore(clock, url: url).data.focusSessions, [s])
    }
    suite("export") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        store.addTask(title: "e", day: nil)
        let out = tempFileURL("export.json")
        try store.exportJSON(to: out)
        expectEqual(PlannerFile(url: out).load(), .loaded(store.data))
    }
}

@MainActor func runUpdatedAtChecks() {
    suite("old task JSON without updatedAt decodes") {
        let json = #"{"id":"6B8D6D8E-2D3B-4C1A-9C77-1A2B3C4D5E6F","title":"old","isDone":false,"createdAt":1000,"order":1,"attachments":[]}"#
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
        let t = try d.decode(TaskItem.self, from: Data(json.utf8))
        expect(t.updatedAt == nil, "nil")
    }
    suite("mutations stamp updatedAt") {
        let clock = TestClock("2026-12-03 10:00")
        let store = makeStore(clock)
        let t = store.addTask(title: "x", day: store.today)!
        expectEqual(t.updatedAt, clock.now)
        clock.set("2026-12-03 11:00")
        store.updateTask(t.id) { $0.title = "y" }
        expectEqual(store.data.tasks[0].updatedAt, clock.now)
        clock.set("2026-12-03 12:00")
        store.setDone(t.id, true)
        expectEqual(store.data.tasks[0].updatedAt, clock.now)
        let synced = TestClock.date("2026-12-01 08:00")
        store.applySynced(t.id, { $0.title = "z" }, at: synced)
        expectEqual(store.data.tasks[0].updatedAt, synced)
        expectEqual(store.data.tasks[0].title, "z")
        var n = TaskItem(title: "remote", day: nil, createdAt: synced, order: 0)
        n.updatedAt = synced
        store.insertSynced(n)
        expect(store.data.tasks.contains { $0.title == "remote" && $0.order > 1 }, "inserted at end")
    }
}
