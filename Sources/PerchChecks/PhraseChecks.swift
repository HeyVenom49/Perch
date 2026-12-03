import Foundation
import PerchCore

@MainActor func runPhraseChecks() {
    let now = local("2026-12-03 10:00")   // Thursday
    func p(_ s: String) -> ParsedTask { TaskPhraseParser.parse(s, now: now) }
    func t(_ h: Int, _ m: Int) -> TimeOfDay { TimeOfDay(hour: h, minute: m) }
    func d(_ s: String) -> DayKey { DayKey(string: s)! }

    suite("phrases: day + time") {
        expectEqual(p("call mom tomorrow at 5pm"), ParsedTask(title: "call mom", day: d("2026-12-04"), time: t(17, 0)))
        expectEqual(p("pay rent on 5 dec"), ParsedTask(title: "pay rent", day: d("2026-12-05"), time: nil))
        expectEqual(p("dentist dec 15th 3:30pm"), ParsedTask(title: "dentist", day: d("2026-12-15"), time: t(15, 30)))
        expectEqual(p("standup monday 9am"), ParsedTask(title: "standup", day: d("2026-12-07"), time: t(9, 0)))
        expectEqual(p("gym thursday"), ParsedTask(title: "gym", day: d("2026-12-10"), time: nil))
        expectEqual(p("review next monday"), ParsedTask(title: "review", day: d("2026-12-07"), time: nil))
        expectEqual(p("read in 2 weeks"), ParsedTask(title: "read", day: d("2026-12-17"), time: nil))
        expectEqual(p("ship it in 3 days"), ParsedTask(title: "ship it", day: d("2026-12-06"), time: nil))
        expectEqual(p("drinks tonight"), ParsedTask(title: "drinks", day: d("2026-12-03"), time: t(20, 0)))
        expectEqual(p("plan Jan 3"), ParsedTask(title: "plan", day: d("2027-01-03"), time: nil))
        expectEqual(p("call bob tomorrow morning"), ParsedTask(title: "call bob", day: d("2026-12-04"), time: t(9, 0)))
        expectEqual(p("submit report by fri 17:30"), ParsedTask(title: "submit report", day: d("2026-12-04"), time: t(17, 30)))
    }
    suite("phrases: time only") {
        expectEqual(p("email at 9"), ParsedTask(title: "email", day: d("2026-12-04"), time: t(9, 0)))
        expectEqual(p("call at 5"), ParsedTask(title: "call", day: d("2026-12-03"), time: t(17, 0)))
        expectEqual(p("lunch noon"), ParsedTask(title: "lunch", day: d("2026-12-03"), time: t(12, 0)))
        expectEqual(p("sync 14:00"), ParsedTask(title: "sync", day: d("2026-12-03"), time: t(14, 0)))
    }
    suite("phrases: not dates") {
        expectEqual(p("Monday.com invoice"), ParsedTask(title: "Monday.com invoice", day: nil, time: nil))
        expectEqual(p("May review"), ParsedTask(title: "May review", day: nil, time: nil))
        expectEqual(p("morning run"), ParsedTask(title: "morning run", day: nil, time: nil))
        expectEqual(p("buy milk"), ParsedTask(title: "buy milk", day: nil, time: nil))
        expectEqual(p("read 5 books"), ParsedTask(title: "read 5 books", day: nil, time: nil))
        expectEqual(p("   ").title, "")
    }
    suite("phrases: last date phrase wins") {
        expectEqual(p("prep the Monday meeting on friday"),
                    ParsedTask(title: "prep the Monday meeting", day: d("2026-12-04"), time: nil))
    }
    suite("phrases: preserves original case") {
        expectEqual(p("Call Mom TOMORROW").title, "Call Mom")
    }
}

@MainActor func runPhraseFixChecks() {
    let now = local("2026-12-03 10:00")
    func p(_ s: String) -> ParsedTask { TaskPhraseParser.parse(s, now: now) }
    suite("phrases: words that look like dates") {
        expectEqual(p("lunch at 5 guys"), ParsedTask(title: "lunch at 5 guys", day: nil, time: nil))
        expectEqual(p("buy sun cream"), ParsedTask(title: "buy sun cream", day: nil, time: nil))
        expectEqual(p("SAT prep"), ParsedTask(title: "SAT prep", day: nil, time: nil))
        expectEqual(p("wed planning"), ParsedTask(title: "wed planning", day: nil, time: nil))
        expectEqual(p("gym sat"), ParsedTask(title: "gym", day: DayKey(string: "2026-12-05"), time: nil))
        expectEqual(p("brunch on sun at 11am"), ParsedTask(title: "brunch", day: DayKey(string: "2026-12-06"),
                                                           time: TimeOfDay(hour: 11, minute: 0)))
        expectEqual(p("call at 5, then email"), ParsedTask(title: "call, then email", day: DayKey(string: "2026-12-03"),
                                                           time: TimeOfDay(hour: 17, minute: 0)))
        expectEqual(p("call at 5 tomorrow"), ParsedTask(title: "call", day: DayKey(string: "2026-12-04"),
                                                        time: TimeOfDay(hour: 17, minute: 0)))
    }
    suite("phrases: tonight means pm") {
        expectEqual(p("movie tonight at 9"), ParsedTask(title: "movie", day: DayKey(string: "2026-12-03"),
                                                        time: TimeOfDay(hour: 21, minute: 0)))
        expectEqual(p("movie tonight 9:30"), ParsedTask(title: "movie", day: DayKey(string: "2026-12-03"),
                                                        time: TimeOfDay(hour: 21, minute: 30)))
    }
}
