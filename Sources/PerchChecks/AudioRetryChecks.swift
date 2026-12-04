import Foundation
import PerchCore

@MainActor func runAudioRetryChecks() {
    let t0 = Date(timeIntervalSinceReferenceDate: 0)
    suite("audio retry: single silence shows no note") {
        var p = AudioRetryPolicy()
        expect(p.mayStart(now: t0), "fresh may start")
        p.failed(.silence, now: t0)
        expect(p.suspended, "suspended after silence")
        expect(!p.showsNote, "one silence, no note")
    }
    suite("audio retry: second consecutive failure shows the note") {
        var p = AudioRetryPolicy()
        p.failed(.silence, now: t0)
        p.failed(.startError, now: t0.addingTimeInterval(61))
        expect(p.showsNote, "silence then start error")
        var q = AudioRetryPolicy()
        q.failed(.startError, now: t0)
        q.failed(.startError, now: t0.addingTimeInterval(61))
        expect(q.showsNote, "two start errors")
    }
    suite("audio retry: no retry before 60 s") {
        var p = AudioRetryPolicy()
        p.failed(.silence, now: t0)
        expect(!p.mayStart(now: t0.addingTimeInterval(59)), "59 s")
        expect(p.mayStart(now: t0.addingTimeInterval(60)), "60 s")
        p.failed(.startError, now: t0.addingTimeInterval(60))
        expect(!p.mayStart(now: t0.addingTimeInterval(100)), "start error 40 s ago")
        expect(p.mayStart(now: t0.addingTimeInterval(120)), "both causes 60 s old")
    }
    suite("audio retry: real audio clears") {
        var p = AudioRetryPolicy()
        p.failed(.silence, now: t0)
        p.failed(.silence, now: t0.addingTimeInterval(60))
        p.reset()
        expect(!p.suspended && !p.showsNote, "cleared")
        expect(p.mayStart(now: t0.addingTimeInterval(61)), "may start right away")
        p.failed(.silence, now: t0.addingTimeInterval(200))
        expect(!p.showsNote, "count restarted")
    }
}
