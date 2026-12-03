import Foundation
import PerchCore

/// A pretend Perch + Reminders pair that applies sync actions the way the app does.
struct SyncWorld {
    var tasks: [TaskItem] = []
    var reminders: [ReminderSnapshot] = []
    var state = SyncState()
    var nextID = 1
    var lastActions: [SyncAction] = []

    mutating func sync(at now: Date) {
        let (actions, newState) = ReminderSync.reconcile(tasks: tasks, reminders: reminders, state: state)
        state = newState
        lastActions = actions
        for a in actions {
            switch a {
            case .createReminder(let tid):
                guard let t = tasks.first(where: { $0.id == tid }) else { continue }
                let r = ReminderSnapshot(id: "r\(nextID)", title: t.title, isCompleted: t.isDone, completedAt: t.completedAt,
                                         day: t.day, time: t.time, modifiedAt: now)
                nextID += 1
                reminders.append(r)
                state.link(taskID: tid, reminderID: r.id, fingerprint: SyncFingerprint(task: t))
            case .updateReminder(let tid, let rid):
                guard let t = tasks.first(where: { $0.id == tid }), let i = reminders.firstIndex(where: { $0.id == rid }) else { continue }
                reminders[i].title = t.title; reminders[i].isCompleted = t.isDone; reminders[i].day = t.day
                reminders[i].time = t.time; reminders[i].modifiedAt = now
            case .deleteReminder(let rid):
                reminders.removeAll { $0.id == rid }
            case .createTask(let r):
                let t = TaskItem(title: r.title, day: r.day, time: r.time, isDone: r.isCompleted, completedAt: r.completedAt,
                                 createdAt: now, order: 99, updatedAt: r.modifiedAt)
                tasks.append(t)
                state.link(taskID: t.id, reminderID: r.id, fingerprint: SyncFingerprint(reminder: r))
            case .updateTask(let tid, let r):
                guard let i = tasks.firstIndex(where: { $0.id == tid }) else { continue }
                tasks[i].title = r.title; tasks[i].isDone = r.isCompleted; tasks[i].completedAt = r.completedAt
                tasks[i].day = r.day; tasks[i].time = r.time; tasks[i].updatedAt = r.modifiedAt
            case .deleteTask(let tid):
                tasks.removeAll { $0.id == tid }
            }
        }
    }
}

@MainActor func runSyncChecks() {
    let t0 = local("2026-12-03 09:00")
    func task(_ title: String, done: Bool = false, at: Date = t0) -> TaskItem {
        TaskItem(title: title, day: DayKey(string: "2026-12-03"), isDone: done, completedAt: done ? at : nil,
                 createdAt: at, order: 1, updatedAt: at)
    }
    func rem(_ id: String, _ title: String, done: Bool = false, at: Date = t0) -> ReminderSnapshot {
        ReminderSnapshot(id: id, title: title, isCompleted: done, completedAt: done ? at : nil,
                         day: DayKey(string: "2026-12-03"), time: nil, modifiedAt: at)
    }

    suite("first sync pushes, pulls, links duplicates") {
        var w = SyncWorld()
        w.tasks = [task("perch only"), task("both"), task("done in perch", done: true)]
        w.reminders = [rem("x1", "phone only"), rem("x2", "both"), rem("x3", "done on phone", done: true)]
        w.sync(at: t0)
        expectEqual(w.tasks.map(\.title).sorted(), ["both", "done in perch", "perch only", "phone only"])
        expectEqual(w.reminders.map(\.title).sorted(), ["both", "done on phone", "perch only", "phone only"])
        expectEqual(w.state.links.count, 3, "perch only, both, phone only")
        w.sync(at: t0.addingTimeInterval(60))
        expect(w.lastActions.isEmpty, "no echo: \(w.lastActions)")
    }
    suite("edits flow both ways") {
        var w = SyncWorld()
        w.tasks = [task("a")]
        w.sync(at: t0)
        let rid = w.reminders[0].id
        w.tasks[0].title = "a edited"; w.tasks[0].updatedAt = t0.addingTimeInterval(100)
        w.sync(at: t0.addingTimeInterval(110))
        expectEqual(w.lastActions, [.updateReminder(taskID: w.tasks[0].id, reminderID: rid)])
        expectEqual(w.reminders[0].title, "a edited")
        w.reminders[0].isCompleted = true; w.reminders[0].completedAt = t0.addingTimeInterval(200)
        w.reminders[0].modifiedAt = t0.addingTimeInterval(200)
        w.sync(at: t0.addingTimeInterval(210))
        expect(w.tasks[0].isDone, "completed on phone")
        w.sync(at: t0.addingTimeInterval(220))
        expect(w.lastActions.isEmpty, "settled")
    }
    suite("both edited: newer wins") {
        var w = SyncWorld()
        w.tasks = [task("a")]
        w.sync(at: t0)
        w.tasks[0].title = "perch"; w.tasks[0].updatedAt = t0.addingTimeInterval(100)
        w.reminders[0].title = "phone"; w.reminders[0].modifiedAt = t0.addingTimeInterval(200)
        w.sync(at: t0.addingTimeInterval(300))
        expectEqual(w.tasks[0].title, "phone")
        expectEqual(w.reminders[0].title, "phone")
    }
    suite("deletes respect changes on the other side") {
        var w = SyncWorld()
        w.tasks = [task("keep-deleting"), task("survive")]
        w.sync(at: t0)
        // Deleted in Perch, untouched on phone → reminder deleted.
        w.tasks.removeAll { $0.title == "keep-deleting" }
        w.sync(at: t0.addingTimeInterval(10))
        expect(!w.reminders.contains { $0.title == "keep-deleting" }, "reminder deleted")
        // Deleted in Perch, but edited on phone → comes back as a task.
        let survivor = w.reminders.first { $0.title == "survive" }!
        w.tasks.removeAll { $0.title == "survive" }
        if let i = w.reminders.firstIndex(where: { $0.id == survivor.id }) {
            w.reminders[i].title = "survive (edited)"; w.reminders[i].modifiedAt = t0.addingTimeInterval(20)
        }
        w.sync(at: t0.addingTimeInterval(30))
        expect(w.tasks.contains { $0.title == "survive (edited)" }, "recreated task")
        w.sync(at: t0.addingTimeInterval(40))
        expect(w.lastActions.isEmpty, "settled after recreate")
    }
    suite("reminder deleted on phone") {
        var w = SyncWorld()
        w.tasks = [task("gone"), task("edited")]
        w.sync(at: t0)
        w.reminders.removeAll { $0.title == "gone" }
        w.sync(at: t0.addingTimeInterval(10))
        expect(!w.tasks.contains { $0.title == "gone" }, "task deleted")
        w.reminders.removeAll { $0.title == "edited" }
        if let i = w.tasks.firstIndex(where: { $0.title == "edited" }) {
            w.tasks[i].title = "edited in perch"; w.tasks[i].updatedAt = t0.addingTimeInterval(20)
        }
        w.sync(at: t0.addingTimeInterval(30))
        expect(w.reminders.contains { $0.title == "edited in perch" }, "reminder recreated")
        w.sync(at: t0.addingTimeInterval(40))
        expect(w.lastActions.isEmpty, "settled")
    }
}

@MainActor func runSyncSafetyChecks() {
    let t0 = local("2026-12-03 09:00")
    func task(_ title: String) -> TaskItem {
        TaskItem(title: title, day: DayKey(string: "2026-12-03"), createdAt: t0, order: 1, updatedAt: t0)
    }
    suite("empty or failed read never deletes everything") {
        var w = SyncWorld()
        w.tasks = [task("a"), task("b"), task("c")]
        w.sync(at: t0)
        expect(ReminderSync.looksLikeBadRead(reminders: [], state: w.state), "all linked reminders missing → bad read")
        var partial = w.reminders; partial.removeFirst()
        expect(!ReminderSync.looksLikeBadRead(reminders: partial, state: w.state), "one deleted on phone is normal")
        expect(!ReminderSync.looksLikeBadRead(reminders: [], state: SyncState()), "nothing linked yet is fine")
        var big = SyncWorld()
        big.tasks = (0..<10).map { task("t\($0)") }
        big.sync(at: t0)
        expect(ReminderSync.looksLikeBadRead(reminders: Array(big.reminders.prefix(4)), state: big.state),
               "most of many missing → bad read")
        var one = SyncWorld()
        one.tasks = [task("solo")]
        one.sync(at: t0)
        expect(!ReminderSync.looksLikeBadRead(reminders: [], state: one.state), "a single link can really be deleted")
    }
    suite("clearing completed reminders keeps done tasks") {
        var w = SyncWorld()
        w.tasks = [task("finish")]
        w.sync(at: t0)
        w.tasks[0].isDone = true; w.tasks[0].completedAt = t0.addingTimeInterval(10); w.tasks[0].updatedAt = t0.addingTimeInterval(10)
        w.sync(at: t0.addingTimeInterval(20))
        expect(w.reminders[0].isCompleted, "completion synced")
        w.reminders.removeAll()   // "Clear completed" on iPhone
        w.sync(at: t0.addingTimeInterval(30))
        expect(w.tasks.contains { $0.title == "finish" && $0.isDone }, "done task kept for history")
        expect(w.state.links.isEmpty, "unlinked")
        w.sync(at: t0.addingTimeInterval(40))
        expect(w.lastActions.isEmpty, "not re-pushed")
    }
}
