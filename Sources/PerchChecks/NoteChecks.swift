import Foundation
import PerchCore

@MainActor func runNoteChecks() {
    suite("note persistence") {
        let clock = TestClock("2026-12-03 10:00")
        let url = tempFileURL()
        let store = makeStore(clock, url: url)
        let d = store.today
        store.setNote("hello", for: d)
        store.flush()   // notes save debounced; the app flushes on panel close and quit
        expectEqual(makeStore(clock, url: url).note(for: d), "hello")
        expectEqual(store.noteDays(), [d])
        store.setNote("", for: d)
        expect(store.noteDays().isEmpty, "empty note removed")
    }
    suite("noteDays newest first") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        store.setNote("old", for: DayKey(string: "2026-12-01")!)
        store.setNote("new", for: DayKey(string: "2026-12-03")!)
        expectEqual(store.noteDays().map(\.string), ["2026-12-03", "2026-12-01"])
    }
    suite("taskTitle from line") {
        expectEqual(NoteLines.taskTitle(fromLine: "- [ ] buy milk"), "buy milk")
        expectEqual(NoteLines.taskTitle(fromLine: "* call bob"), "call bob")
        expectEqual(NoteLines.taskTitle(fromLine: "• pay rent"), "pay rent")
        expectEqual(NoteLines.taskTitle(fromLine: "[ ] fix bike"), "fix bike")
        expectEqual(NoteLines.taskTitle(fromLine: "plain"), "plain")
        expect(NoteLines.taskTitle(fromLine: "- ") == nil, "bullet only")
        expect(NoteLines.taskTitle(fromLine: "   ") == nil, "blank")
    }
    suite("convert middle line") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        let d = store.today
        store.setNote("one\ntwo\nthree", for: d)
        let r = store.convertNoteLine(atUTF16Offset: 5, day: d)
        expectEqual(r?.task.title, "two")
        expectEqual(r?.task.day, d)
        expectEqual(r?.newText, "one\nthree")
        expectEqual(r?.newCaret, 4)
        expectEqual(store.note(for: d), "one\nthree", "saved")
        expectEqual(store.todayTasks().map(\.title), ["two"])
    }
    suite("convert last line") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        let d = store.today
        store.setNote("one\ntwo\nthree", for: d)
        let r = store.convertNoteLine(atUTF16Offset: 13, day: d)
        expectEqual(r?.task.title, "three")
        expectEqual(r?.newText, "one\ntwo")
    }
    suite("convert only line") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        let d = store.today
        store.setNote("solo", for: d)
        let r = store.convertNoteLine(atUTF16Offset: 2, day: d)
        expectEqual(r?.newText, "")
        expectEqual(r?.newCaret, 0)
    }
    suite("convert empty line does nothing") {
        let store = makeStore(TestClock("2026-12-03 10:00"))
        let d = store.today
        store.setNote("a\n\nb", for: d)
        expect(store.convertNoteLine(atUTF16Offset: 2, day: d) == nil, "nil")
        expectEqual(store.note(for: d), "a\n\nb")
        expect(store.data.tasks.isEmpty, "no task")
    }
    suite("note day rollover") {
        let clock = TestClock("2026-12-03 10:00")
        let store = makeStore(clock)
        store.setNote("yesterday's", for: store.today)
        clock.set("2026-12-04 00:01")
        expectEqual(store.note(for: store.today), "")
    }
    suite("lineRange with emoji") {
        let text = "a😀b\nnext"
        let r = NoteLines.lineRange(in: text, utf16Offset: 2)
        expectEqual(String(text[r]), "a😀b")
        let r2 = NoteLines.lineRange(in: text, utf16Offset: (text as NSString).length)
        expectEqual(String(text[r2]), "next")
    }
}
