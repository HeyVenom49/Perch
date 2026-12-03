import Foundation
import PerchCore

@MainActor func samplePlannerData(title: String = "Call mom") -> PlannerData {
    var d = PlannerData.empty
    let created = Date(timeIntervalSince1970: 1_780_000_000)
    d.tasks = [TaskItem(id: UUID(), title: title, day: DayKey(string: "2026-12-03"),
                        time: TimeOfDay(hour: 17, minute: 5), isDone: false, completedAt: nil,
                        createdAt: created, order: 1,
                        attachments: [Attachment(id: UUID(), kind: .link, url: URL(string: "https://example.com")!,
                                                 title: "example", bookmark: nil)])]
    d.notes = [DayNote(day: DayKey(string: "2026-12-03")!, text: "hello", updatedAt: created)]
    d.focusSessions = [FocusSession(id: UUID(), startedAt: created, activeSeconds: 1500,
                                    mode: .countdown(seconds: 1500), completed: true)]
    return d
}

@MainActor func runPersistenceChecks() {
    suite("DayKey") {
        expectEqual(DayKey(string: "2026-12-03")!.string, "2026-12-03")
        expectEqual(DayKey(string: "2026-12-31")!.adding(days: 1).string, "2027-01-01")
        expect(DayKey(string: "2026-13-01") == nil, "invalid month rejected")
        expect(DayKey(string: "nope") == nil, "garbage rejected")
        expect(DayKey(string: "2026-12-03")! < DayKey(string: "2026-12-04")!, "ordering")
        let cal = Calendar.current
        let d = DayKey(string: "2026-12-03")!
        expectEqual(DayKey(d.startDate(calendar: cal), calendar: cal), d, "startDate round trip")
    }
    suite("PlannerFile round trip") {
        let url = tempFileURL()
        let file = PlannerFile(url: url)
        let a = samplePlannerData()
        try file.save(a)
        expectEqual(file.load(), .loaded(a))
    }
    suite("PlannerFile keeps sub-second dates") {
        let url = tempFileURL()
        var a = samplePlannerData()
        a.tasks[0].createdAt = Date(timeIntervalSince1970: 1_780_000_000.123)
        try PlannerFile(url: url).save(a)
        expectEqual(PlannerFile(url: url).load(), .loaded(a))
    }
    suite("PlannerFile unrecoverable keeps unreadable backup safe") {
        let url = tempFileURL()
        try Data("{truncated".utf8).write(to: url)
        try Data("{\"future\":\"schema\"}".utf8).write(to: url.appendingPathExtension("bak"))
        let file = PlannerFile(url: url)
        guard case .unrecoverable = file.load() else { expect(false, "expected unrecoverable"); return }
        try file.save(.empty)
        try file.save(samplePlannerData())
        let dir = url.deletingLastPathComponent()
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        let kept = names.filter { $0.hasPrefix("perch.bak-corrupt-") }
        expectEqual(kept.count, 1, "old backup moved aside: \(names)")
        if let k = kept.first {
            expectEqual(try? String(contentsOf: dir.appendingPathComponent(k), encoding: .utf8), "{\"future\":\"schema\"}")
        }
    }
    suite("PlannerFile missing") {
        expectEqual(PlannerFile(url: tempFileURL()).load(), .missing)
    }
    suite("PlannerFile backup") {
        let url = tempFileURL()
        let file = PlannerFile(url: url)
        let a = samplePlannerData(title: "A"), b = samplePlannerData(title: "B")
        try file.save(a); try file.save(b)
        expectEqual(PlannerFile(url: url.appendingPathExtension("bak")).load(), .loaded(a), "bak holds previous")
        expectEqual(file.load(), .loaded(b), "main holds latest")
    }
    suite("PlannerFile corruption recovers from backup") {
        let url = tempFileURL()
        let file = PlannerFile(url: url)
        let a = samplePlannerData(title: "A"), b = samplePlannerData(title: "B")
        try file.save(a); try file.save(b)
        try Data("{not json".utf8).write(to: url)
        let result = file.load()
        if case .recoveredFromBackup(let data, let corrupt) = result {
            expectEqual(data, a)
            expectEqual(try? String(contentsOf: corrupt, encoding: .utf8), "{not json", "corrupt copy kept")
            expect(corrupt.lastPathComponent.hasPrefix("perch.corrupt-"), "corrupt name")
        } else { expect(false, "expected recoveredFromBackup, got \(result)") }
    }
    suite("PlannerFile unrecoverable") {
        let url = tempFileURL()
        try Data("{not json".utf8).write(to: url)
        let result = PlannerFile(url: url).load()
        if case .unrecoverable(let corrupt) = result {
            expect(FileManager.default.fileExists(atPath: corrupt.path), "corrupt copy exists")
        } else { expect(false, "expected unrecoverable, got \(result)") }
    }
}
