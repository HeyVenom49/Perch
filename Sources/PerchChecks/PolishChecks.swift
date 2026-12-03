import Foundation
import PerchCore

@MainActor func runPolishChecks() {
    suite("unmovable corrupt file is never overwritten") {
        let url = tempFileURL()
        let dir = url.deletingLastPathComponent()
        try Data("{broken".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)   // can't move/create
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path) }
        let store = PlannerStore(file: PlannerFile(url: url))
        expect(store.isReadOnly, "store refuses to save")
        expect(store.lastError?.contains("couldn't be moved") == true, "honest message: \(store.lastError ?? "")")
        store.addTask(title: "new", day: nil)
        expectEqual(try? String(contentsOf: url, encoding: .utf8), "{broken", "original untouched")
    }
    suite("recurring all-day events keep whole days across DST") {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/London")!
        let e = ICSParser.parse(ics("""
        BEGIN:VEVENT
        UID:ad1
        SUMMARY:Daily all-day
        DTSTART;VALUE=DATE:20270327
        DTEND;VALUE=DATE:20270328
        RRULE:FREQ=DAILY;COUNT=3
        END:VEVENT
        """), calendarTitle: "T", sourceURL: icsURL,
           window: DateInterval(start: utc("2027-03-01 00:00"), end: utc("2027-04-30 00:00")))
        for occ in e {
            let startDay = Calendar.current.component(.day, from: occ.start)
            let endDay = Calendar.current.component(.day, from: occ.end)
            expectEqual(Calendar.current.component(.hour, from: occ.end), 0, "ends at midnight: \(occ.end)")
            expectEqual(endDay, startDay + 1)
        }
        expectEqual(e.count, 3)
    }
    suite("planner rounds to the quarter hour") {
        let task = TaskItem(title: "a", day: DayKey(string: "2026-12-03"), createdAt: local("2026-12-03 08:00"), order: 1)
        let p1 = DayPlanner.plan(tasks: [task], events: [], now: local("2026-12-03 09:14").addingTimeInterval(30))
        expectEqual(p1.first?.time, TimeOfDay(hour: 9, minute: 15))
        let p2 = DayPlanner.plan(tasks: [task], events: [], now: local("2026-12-03 09:00").addingTimeInterval(20))
        expectEqual(p2.first?.time, TimeOfDay(hour: 9, minute: 15))
        let p3 = DayPlanner.plan(tasks: [task], events: [], now: local("2026-12-03 09:30"))
        expectEqual(p3.first?.time, TimeOfDay(hour: 9, minute: 30))
    }
    suite("verse-like numbers aren't times") {
        let now = local("2026-12-03 10:00")
        expectEqual(TaskPhraseParser.parse("read John 3:16", now: now), ParsedTask(title: "read John 3:16", day: nil, time: nil))
        expectEqual(TaskPhraseParser.parse("sync 14:00", now: now).time, TimeOfDay(hour: 14, minute: 0))
        expectEqual(TaskPhraseParser.parse("call at 3:15", now: now).time, TimeOfDay(hour: 15, minute: 15))
        expectEqual(TaskPhraseParser.parse("wake 6:30", now: now).time, TimeOfDay(hour: 6, minute: 30))
    }
    suite("stale snoozes are pruned") {
        var s = AlertScheduler()
        s.snooze("meeting:gone:1", until: local("2026-12-01 10:00"))
        _ = s.due(events: [], tasks: [], now: local("2026-12-03 10:00"))
        expect(s.snoozed.isEmpty, "old snooze for a deleted event dropped")
    }
    suite("very long titles are capped") {
        let long = String(repeating: "x", count: 5000)
        expectEqual(TaskQueries.normalizedTitle(long)?.count, TaskQueries.maxTitleLength)
    }
    suite("deleting a task removes Perch-owned attachment files") {
        let url = tempFileURL()
        let attachDir = url.deletingLastPathComponent().appendingPathComponent("attachments")
        try FileManager.default.createDirectory(at: attachDir, withIntermediateDirectories: true)
        let owned = attachDir.appendingPathComponent("clip-1.png")
        let foreign = url.deletingLastPathComponent().appendingPathComponent("mine.txt")
        try Data("x".utf8).write(to: owned); try Data("y".utf8).write(to: foreign)
        let store = PlannerStore(file: PlannerFile(url: url))
        let t = store.addTask(title: "with files", day: nil)!
        store.updateTask(t.id) {
            $0.attachments = [Attachment(kind: .file, url: owned, title: "clip"), Attachment(kind: .file, url: foreign, title: "mine")]
        }
        store.updateTask(t.id) { $0.attachments.removeAll { $0.title == "mine" } }
        expect(FileManager.default.fileExists(atPath: foreign.path), "user's own file never deleted")
        store.deleteTask(t.id)
        expect(!FileManager.default.fileExists(atPath: owned.path), "owned clip file deleted")
    }
    suite("notes save is debounced but flushes") {
        let clock = TestClock("2026-12-03 10:00")
        let url = tempFileURL()
        let store = makeStore(clock, url: url)
        store.addTask(title: "seed", day: nil)    // creates the file
        store.noteSaveDelay = 60
        store.setNote("typing…", for: store.today)
        expectEqual(makeStore(clock, url: url).note(for: store.today), "", "not written on every keystroke")
        store.flush()
        expectEqual(makeStore(clock, url: url).note(for: store.today), "typing…", "flush writes it")
    }
}

@MainActor func runSharedAttachmentChecks() {
    suite("a clip file shared by two tasks survives deleting one") {
        let url = tempFileURL()
        let store = PlannerStore(file: PlannerFile(url: url))
        try FileManager.default.createDirectory(at: store.attachmentsDirectory, withIntermediateDirectories: true)
        let shared = store.attachmentsDirectory.appendingPathComponent("clip-shared.png")
        try Data("img".utf8).write(to: shared)
        let a = store.addTask(title: "a", day: nil)!, b = store.addTask(title: "b", day: nil)!
        for t in [a, b] { store.updateTask(t.id) { $0.attachments = [Attachment(kind: .file, url: shared, title: "clip")] } }
        store.deleteTask(a.id)
        expect(FileManager.default.fileExists(atPath: shared.path), "still used by b")
        store.updateTask(b.id) { $0.attachments = [] }
        expect(!FileManager.default.fileExists(atPath: shared.path), "deleted once nobody uses it")
    }
}
