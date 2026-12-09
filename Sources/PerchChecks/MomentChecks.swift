import Foundation
import PerchCore

@MainActor func runMomentChecks() {
    let now = local("2026-12-04 09:00")
    func at(_ id: String, _ offset: TimeInterval, allDay: Bool = false) -> CalendarEvent {
        let s = now.addingTimeInterval(offset)
        return CalendarEvent(id: id, title: id, start: s, end: s.addingTimeInterval(1800), isAllDay: allDay,
                             calendarTitle: "Work", colorHex: "#FF0000", source: .eventKit)
    }
    suite("countdown window") {
        let c = NotchMoments.countdown(events: [at("a", 540)], now: now, suppressedEventIDs: [])
        expectEqual(c?.minutes, 9)
        expectEqual(c?.eventID, "a")
        expectEqual(c?.colorHex, "#FF0000")
        expect(NotchMoments.countdown(events: [at("a", 660)], now: now, suppressedEventIDs: []) == nil, "11 min")
        expect(NotchMoments.countdown(events: [at("a", -1)], now: now, suppressedEventIDs: []) == nil, "started")
        expectEqual(NotchMoments.countdown(events: [at("a", 30)], now: now, suppressedEventIDs: [])?.minutes, 1)
    }
    suite("countdown ignores all-day") {
        expect(NotchMoments.countdown(events: [at("a", 300, allDay: true)], now: now, suppressedEventIDs: []) == nil, "all-day")
    }
    suite("countdown picks soonest, skips suppressed") {
        let evs = [at("late", 480), at("soon", 240)]
        expectEqual(NotchMoments.countdown(events: evs, now: now, suppressedEventIDs: [])?.eventID, "soon")
        expectEqual(NotchMoments.countdown(events: evs, now: now, suppressedEventIDs: ["soon"])?.eventID, "late")
    }
    suite("chargingStarted") {
        expect(!NotchMoments.chargingStarted(previous: nil, current: .ac(percent: 50, charging: true)), "launch")
        expect(NotchMoments.chargingStarted(previous: .battery(percent: 50), current: .ac(percent: 50, charging: true)), "plug in")
        expect(!NotchMoments.chargingStarted(previous: .ac(percent: 50, charging: true), current: .ac(percent: 51, charging: true)), "stay")
        expect(!NotchMoments.chargingStarted(previous: .ac(percent: 50, charging: true), current: .battery(percent: 50)), "unplug")
    }
    suite("ears precedence") {
        expectEqual(EarsKind.winner([.music, .meeting]), .meeting)
        expectEqual(EarsKind.winner([.focus, .meeting, .music]), .focus)
        expectEqual(EarsKind.winner([.charging, .focus]), .charging)
        expectEqual(EarsKind.winner([]), .none)
    }
    suite("cover glow keeps showing under other ears") {
        func glow(_ ears: EarsKind, playing: Bool = true, colour: Bool = true, open: Bool = false) -> NotchMoments.Glow {
            NotchMoments.glow(ears: ears, panelOpen: open, musicPlaying: playing, hasCoverColour: colour)
        }
        expectEqual(glow(.music), .cover)
        expectEqual(glow(.focus), .cover, "a running timer keeps the music glow")
        expectEqual(glow(.meeting), .cover, "a meeting countdown keeps the music glow")
        expectEqual(glow(.charging), .charging)
        expectEqual(glow(.focus, playing: false), .none)
        expectEqual(glow(.music, colour: false), .none)
        expectEqual(glow(.music, open: true), .none)
        expectEqual(glow(.charging, open: true), .none)
    }
    suite("system volume shown") {
        expectEqual(NotchMoments.shownVolume(0.4, muted: false), 0.4)
        expectEqual(NotchMoments.shownVolume(0.4, muted: true), 0, "muted reads as empty")
        expectEqual(NotchMoments.shownVolume(1.3, muted: false), 1, "clamped")
        expectEqual(NotchMoments.shownVolume(nil, muted: false), nil, "no volume control on this output")
    }
}
