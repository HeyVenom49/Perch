import Foundation
import PerchCore

@MainActor func runFocusChecks() {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    suite("countdown basics") {
        var t = FocusTimer.countdown(minutes: 25)
        expectEqual(t.phase, .idle)
        t.start(at: t0)
        expectEqual(t.remaining(at: t0 + 60), 1440)
        expectEqual(t.startedAt, t0)
    }
    suite("sleep pause does not count") {
        var t = FocusTimer.countdown(minutes: 25)
        t.start(at: t0)
        t.pause(at: t0 + 60)
        expectEqual(t.remaining(at: t0 + 600), 1440, "frozen while paused")
        t.resume(at: t0 + 600)
        expectEqual(t.remaining(at: t0 + 660), 1380)
    }
    suite("long pause never finishes") {
        var t = FocusTimer.countdown(minutes: 25)
        t.start(at: t0)
        t.pause(at: t0 + 60)
        expect(!t.checkFinished(at: t0 + 36_000), "not finished")
        expectEqual(t.phase, .paused)
    }
    suite("finish fires once") {
        var t = FocusTimer.countdown(minutes: 25)
        t.start(at: t0)
        expect(!t.checkFinished(at: t0 + 1499), "not yet")
        expect(t.checkFinished(at: t0 + 1500), "fires")
        expect(!t.checkFinished(at: t0 + 1501), "only once")
        expectEqual(t.phase, .finished)
        expectEqual(t.remaining(at: t0 + 3000), 0)
        expectEqual(t.elapsed(at: t0 + 3000), 1500, "elapsed frozen at target")
    }
    suite("finish detected late (woke after end)") {
        var t = FocusTimer.countdown(minutes: 1)
        t.start(at: t0)
        expect(t.checkFinished(at: t0 + 500), "fires")
        expectEqual(t.elapsed(at: t0 + 500), 60)
    }
    suite("+5 after finish") {
        var t = FocusTimer.countdown(minutes: 25)
        t.start(at: t0)
        _ = t.checkFinished(at: t0 + 1500)
        t.addFiveMinutes()
        expectEqual(t.phase, .paused)
        expectEqual(t.remaining(at: t0 + 2000), 300)
        t.resume(at: t0 + 2000)
        expectEqual(t.remaining(at: t0 + 2100), 200)
    }
    suite("+5 while running") {
        var t = FocusTimer.countdown(minutes: 25)
        t.start(at: t0)
        t.addFiveMinutes()
        expectEqual(t.remaining(at: t0 + 60), 1740)
    }
    suite("stopwatch") {
        var t = FocusTimer.stopwatch()
        t.start(at: t0)
        expectEqual(t.elapsed(at: t0 + 90), 90)
        expect(t.remaining(at: t0 + 90) == nil, "no remaining")
        expect(!t.checkFinished(at: t0 + 1_000_000), "never finishes")
        t.addFiveMinutes()
        expectEqual(t.elapsed(at: t0 + 90), 90, "+5 ignored")
    }
    suite("stop") {
        var idle = FocusTimer.countdown(minutes: 25)
        expect(idle.stop(at: t0) == nil, "never started")
        var t = FocusTimer.countdown(minutes: 25)
        t.start(at: t0)
        _ = t.checkFinished(at: t0 + 1500)
        let s = t.stop(at: t0 + 1600)
        expectEqual(s?.activeSeconds, 1500)
        expectEqual(s?.completed, true)
        expectEqual(s?.startedAt, t0)
        var partial = FocusTimer.stopwatch()
        partial.start(at: t0)
        expectEqual(partial.stop(at: t0 + 42)?.completed, false)
    }
}

@MainActor func runFocusDialChecks() {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    suite("timer knows its length and can grow by any minutes") {
        var t = FocusTimer.countdown(minutes: 25)
        expectEqual(t.targetSeconds, 1500)
        t.start(at: t0)
        t.addMinutes(15)
        expectEqual(t.targetSeconds, 2400)
        expectEqual(t.remaining(at: t0 + 60), 2340)
        expectEqual(FocusTimer.stopwatch().targetSeconds, nil)
    }
    suite("dial: angle to minutes") {
        expectEqual(FocusDial.minutes(atAngle: 90, previous: 25), 15, "3 o'clock is 15")
        expectEqual(FocusDial.minutes(atAngle: 150, previous: 25), 25)
        expectEqual(FocusDial.minutes(atAngle: 151, previous: 25), 25, "snaps to the nearest minute")
        expectEqual(FocusDial.minutes(atAngle: 2, previous: 3), 1, "never below 1 minute")
        expectEqual(FocusDial.minutes(atAngle: 358, previous: 55), 60, "near 12 from the top end stays at 60")
        expectEqual(FocusDial.minutes(atAngle: 1, previous: 58), 60, "crossing 12 from 60 doesn't jump to 1")
        expectEqual(FocusDial.minutes(atAngle: 359, previous: 2), 1, "crossing 12 from 1 doesn't jump to 60")
    }
    suite("dial: angle from a point") {
        let c = CGPoint(x: 100, y: 100)
        expectEqual(FocusDial.angle(of: CGPoint(x: 100, y: 0), center: c), 0, "straight up is 0")
        expectEqual(FocusDial.angle(of: CGPoint(x: 200, y: 100), center: c), 90, "right is 90")
        expectEqual(FocusDial.angle(of: CGPoint(x: 0, y: 100), center: c), 270, "left is 270")
    }
    suite("dial: lit ticks") {
        expectEqual(FocusDial.litTicks(seconds: 18 * 60 + 42, stopwatch: false), 19, "a started minute stays lit")
        expectEqual(FocusDial.litTicks(seconds: 0, stopwatch: false), 0)
        expectEqual(FocusDial.litTicks(seconds: 90 * 60, stopwatch: false), 60, "over an hour fills the dial")
        expectEqual(FocusDial.litTicks(seconds: 75 * 60 + 5, stopwatch: true), 15, "stopwatch wraps each hour")
    }
}
