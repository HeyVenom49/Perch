import Foundation
import SwiftUI
import AppKit
import PerchUI
import PerchCore

/// Slate and glass look: tokens, contrast, kit pieces.
@MainActor func runSlateChecks() {
    suite("text stays readable on slate and glass") {
        let corner = Ink.Slate.cornerRGB, tile = Ink.overGlass(corner)
        for (name, a) in [("secondary", Ink.Level.secondary), ("tertiary", Ink.Level.tertiary)] {
            expect(Ink.contrast(whiteAlpha: a, on: corner) >= 4.5, "\(name) on wash \(Ink.contrast(whiteAlpha: a, on: corner))")
            expect(Ink.contrast(whiteAlpha: a, on: tile) >= 4.5, "\(name) on glass \(Ink.contrast(whiteAlpha: a, on: tile))")
        }
        expect(abs(Ink.contrast(whiteAlpha: 1, on: (0, 0, 0)) - 21) < 0.01, "white on black is 21:1")
    }

    suite("progress ring fraction") {
        expectEqual(ProgressRing.fraction(done: 0, total: 0), 0)
        expectEqual(ProgressRing.fraction(done: 2, total: 5), 0.4)
        expectEqual(ProgressRing.fraction(done: 7, total: 5), 1)
    }

    suite("today progress") {
        func task(_ day: String, done: Bool, order: Double) -> TaskItem {
            TaskItem(title: "t\(Int(order))", day: DayKey(string: day), isDone: done,
                     completedAt: done ? local("\(day) 09:00") : nil, createdAt: local("2026-12-01 09:00"), order: order)
        }
        let today = DayKey(string: "2026-12-04")!
        let tasks = [task("2026-12-04", done: true, order: 1), task("2026-12-04", done: false, order: 2),
                     task("2026-12-04", done: false, order: 3), task("2026-12-03", done: true, order: 4)]
        let p = TaskRowModel.todayProgress(tasks, today: today)
        expectEqual(p.done, 1); expectEqual(p.total, 3)
        let none = TaskRowModel.todayProgress([], today: today)
        expectEqual(none.done, 0); expectEqual(none.total, 0)
    }

    suite("compact countdown for the Up next tile") {
        expectEqual(Format.countdown("In 3 h 48 min"), "3h 48m")
        expectEqual(Format.countdown("In 25 min"), "25m")
        expectEqual(Format.countdown("In 1 h"), "1h")
        expectEqual(Format.countdown("All day"), "All day")
        expectEqual(Format.countdown("Tomorrow 09:30"), "Tomorrow 09:30")
    }

    suite("note title is the first line") {
        expectEqual(Format.noteTitleRange("Ideas for Q4\n- one\n- two"), NSRange(location: 0, length: 12))
        expectEqual(Format.noteTitleRange("Only one line"), NSRange(location: 0, length: 13))
        expectEqual(Format.noteTitleRange(""), NSRange(location: 0, length: 0))
        expectEqual(Format.noteTitleRange("\nSecond"), NSRange(location: 0, length: 0), "blank first line: no title")
        expectEqual(Format.noteTitleRange("Café ☕️ plan\nx").length, ("Café ☕️ plan" as NSString).length, "UTF-16 length")
    }

    suite("review: song title readable on a white cover") {
        // The title's baseline sits about 62% down the music tile; the scrim must darken a white cover enough there.
        let a = HomeView.scrimAlpha(at: 0.62)
        let bg = (255 * (1 - a), 255 * (1 - a), 255 * (1 - a))
        expect(Ink.contrast(whiteAlpha: Ink.Level.secondary, on: bg) >= 4.5, "artist on white cover \(Ink.contrast(whiteAlpha: Ink.Level.secondary, on: bg))")
    }
    suite("review: offline Shelf text stays readable") {
        expect(Ink.contrastOnBlack(Ink.Level.tertiary * ShelfView.textDimming(offline: true)) >= 4.5)
    }
    suite("review: Home music bars are plain (Home tiles are slate)") {
        let img = NSImage(size: NSSize(width: 16, height: 16))
        img.lockFocus(); NSColor.systemRed.setFill(); NSRect(x: 0, y: 0, width: 16, height: 16).fill(); img.unlockFocus()
        expect(HomeView.musicBarTint(for: img) == Ink.primary)
    }
    suite("review: Today tile keeps the daily nudge") {
        expectEqual(HomeView.todaySubtitle(done: 2, total: 5, hint: nil), "2 of 5 done")
        expectEqual(HomeView.todaySubtitle(done: 0, total: 0, hint: nil), "No tasks")
        expectEqual(HomeView.todaySubtitle(done: 2, total: 5, hint: "Plan my day"), "Plan my day")
    }
}
