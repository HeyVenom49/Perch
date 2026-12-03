import Foundation
import PerchCore

@MainActor func runSpotlightChecks() {
    let now = local("2026-12-04 10:00")
    let today = DayKey(string: "2026-12-04")!
    let open = TaskItem(title: "call mom", day: today, time: TimeOfDay(hour: 17, minute: 0), createdAt: now, order: 1)
    let inbox = TaskItem(title: "read book", day: nil, createdAt: now, order: 2)
    let done = TaskItem(title: "done", day: today, isDone: true, completedAt: now, createdAt: now, order: 3)
    suite("spotlight items") {
        let items = SpotlightPlan.items(for: [open, inbox, done], today: today)
        expectEqual(items.map(\.title), ["call mom", "read book"])
        expectEqual(items.first?.id, open.id.uuidString)
        expectEqual(items.first?.detail, "Today · 17:00")
        expectEqual(items.last?.detail, "Inbox")
    }
    suite("spotlight diff") {
        let old = SpotlightPlan.items(for: [open, inbox], today: today)
        var renamed = open; renamed.title = "call dad"
        let new = SpotlightPlan.items(for: [renamed, done], today: today)
        let d = SpotlightPlan.diff(old: old, new: new)
        expectEqual(d.upsert.map(\.title), ["call dad"])
        expectEqual(d.delete, [inbox.id.uuidString])
        let same = SpotlightPlan.diff(old: new, new: new)
        expect(same.upsert.isEmpty && same.delete.isEmpty, "no-op")
    }
}
