import Foundation
import PerchCore
import PerchUI

/// Fuller Home, Notes, Clips, Shelf and Insights pages.
@MainActor func runPageChecks() {
    suite("insights: focus minutes per day, last 7 days") {
        func session(_ start: String, minutes: Double) -> FocusSession {
            FocusSession(startedAt: local(start), activeSeconds: minutes * 60, mode: .stopwatch, completed: true)
        }
        let now = local("2026-12-03 16:00")
        let sessions = [session("2026-12-03 10:00", minutes: 25), session("2026-12-03 14:00", minutes: 20.5),
                        session("2026-12-01 10:00", minutes: 50), session("2026-11-20 10:00", minutes: 60)]
        let s = Insights.summary(tasks: [], sessions: sessions, now: now)
        expectEqual(s.dailyFocusMinutes.map(\.count), [0, 0, 0, 0, 50, 0, 45])
        expectEqual(s.dailyFocusMinutes.last?.day.string, "2026-12-03")
    }

    suite("format: short focus time for chart labels") {
        expectEqual(Format.shortFocus(minutes: 0), "")
        expectEqual(Format.shortFocus(minutes: 45), "45m")
        expectEqual(Format.shortFocus(minutes: 60), "1h")
        expectEqual(Format.shortFocus(minutes: 95), "1h 35")
    }

    suite("notes: preview line and word count") {
        expectEqual(Format.notePreview("\n\n  Ideas for Q4  \n- one"), "Ideas for Q4")
        expectEqual(Format.notePreview("- move pricing slide"), "move pricing slide")
        expectEqual(Format.notePreview("   \n"), "")
        expectEqual(Format.wordCount("Ideas for the Q4 review\n- ask the team"), 8)
        expectEqual(Format.wordCount(""), 0)
    }

    suite("clips: filters only for kinds present") {
        let clips = [ClipModel(kind: .text("a"), age: "1m"), ClipModel(kind: .screenshot, age: "2m"),
                     ClipModel(kind: .image, age: "3m"), ClipModel(kind: .text("b"), age: "4m")]
        expectEqual(ClipFilter.available(clips), [.all, .text, .images])
        expectEqual(ClipFilter.available([ClipModel(kind: .text("a"), age: "1m")]), [], "one kind: no filter row")
        expectEqual(ClipFilter.images.matching(clips).count, 2)
        expectEqual(ClipFilter.all.matching(clips).count, 4)
    }

    suite("shelf: file size detail") {
        expectEqual(Format.fileDetail(bytes: 2_100_000, isFolder: false), "2.1 MB")
        expectEqual(Format.fileDetail(bytes: nil, isFolder: true), "Folder")
        expectEqual(Format.fileDetail(bytes: nil, isFolder: false), nil)
    }
}
