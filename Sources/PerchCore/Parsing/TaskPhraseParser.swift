import Foundation

public struct ParsedTask: Equatable, Sendable {
    public var title: String
    public var day: DayKey?
    public var time: TimeOfDay?
    public init(title: String, day: DayKey?, time: TimeOfDay?) { self.title = title; self.day = day; self.time = time }
}

/// Pulls a day and time out of a typed task ("call mom tomorrow at 5pm"). Only the last day phrase
/// and the last time phrase are used; everything else stays in the title.
public enum TaskPhraseParser {
    private enum Kind { case day, time }
    private struct Match {
        var range: NSRange
        var kind: Kind
        var resolve: (Date, Calendar) -> (DayKey?, TimeOfDay?)
        /// When set, the match only counts if the text after it looks like the rest of a date/time
        /// (end of text, punctuation or another date word) — so "at 5 guys" and "SAT prep" stay titles.
        var needsDateTail = false
    }

    static let abbreviations: Set<String> = ["sun", "mon", "tue", "tues", "wed", "thu", "thur", "thurs", "fri", "sat"]
    static var tailRegex: NSRegularExpression {
        try! NSRegularExpression(pattern: #"^\s*($|[,.;!?)]|(at\s+)?\d|noon\b|midday\b|morning\b|afternoon\b|evening\b|tonight\b|today\b|tomorrow\b|tmrw\b|on\b|by\b|next\b|in\s+\d|("# + weekdayAlt + "|" + monthAlt + #")\b)"#, options: [.caseInsensitive])
    }

    static let weekdayNames: [(String, Int)] = [
        ("sunday", 1), ("sun", 1), ("monday", 2), ("mon", 2), ("tuesday", 3), ("tues", 3), ("tue", 3),
        ("wednesday", 4), ("wed", 4), ("thursday", 5), ("thurs", 5), ("thur", 5), ("thu", 5),
        ("friday", 6), ("fri", 6), ("saturday", 7), ("sat", 7),
    ]
    static let monthNames: [(String, Int)] = [
        ("january", 1), ("jan", 1), ("february", 2), ("feb", 2), ("march", 3), ("mar", 3), ("april", 4), ("apr", 4),
        ("may", 5), ("june", 6), ("jun", 6), ("july", 7), ("jul", 7), ("august", 8), ("aug", 8),
        ("september", 9), ("sept", 9), ("sep", 9), ("october", 10), ("oct", 10), ("november", 11), ("nov", 11),
        ("december", 12), ("dec", 12),
    ]

    static let end = #"(?!\w|\.\w)"#          // word end, but "Monday.com" isn't a word end
    static let start = #"(?<![\w.])"#
    static var weekdayAlt: String { weekdayNames.map(\.0).joined(separator: "|") }
    static var monthAlt: String { monthNames.map(\.0).joined(separator: "|") }

    static func rx(_ p: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: start + p + end, options: [.caseInsensitive])
    }

    public static func parse(_ text: String, now: Date, calendar: Calendar = .current) -> ParsedTask {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        var matches: [Match] = []
        func each(_ p: String, _ kind: Kind, needsTail: (([String?]) -> Bool)? = nil,
                  _ make: @escaping ([String?]) -> ((Date, Calendar) -> (DayKey?, TimeOfDay?))?) {
            for m in rx(p).matches(in: text, range: full) {
                let groups = (0..<m.numberOfRanges).map { i -> String? in
                    let r = m.range(at: i)
                    return r.location == NSNotFound ? nil : ns.substring(with: r).lowercased()
                }
                if let f = make(groups) {
                    matches.append(Match(range: m.range, kind: kind, resolve: f, needsDateTail: needsTail?(groups) ?? false))
                }
            }
        }
        let today = DayKey(now, calendar: calendar)

        // Days
        each(#"(?:(?:on|by)\s+)?(today|tonight|tomorrow|tmrw|tmr)"#, .day) { g in
            { _, _ in
                switch g[1] {
                case "today": (today, nil)
                case "tonight": (today, TimeOfDay(hour: 20, minute: 0))
                default: (today.adding(days: 1, calendar: calendar), nil)
                }
            }
        }
        // Short forms ("sat", "sun", "wed") are also ordinary words; without "on/by/next" they need a date-like tail.
        each(#"(?:(on|by|next|this)\s+)?("# + weekdayAlt + ")", .day,
             needsTail: { g in g[1] == nil && abbreviations.contains(g[2] ?? "") }) { g in
            let g = [g[0], g[2]]
            guard let wd = weekdayNames.first(where: { $0.0 == g[1] })?.1 else { return nil }
            return { now, cal in
                let current = cal.component(.weekday, from: now)
                var delta = (wd - current + 7) % 7
                if delta == 0 { delta = 7 }
                return (today.adding(days: delta, calendar: cal), nil)
            }
        }
        each(#"in\s+(\d{1,3})\s+(day|days|week|weeks)"#, .day) { g in
            guard let n = Int(g[1] ?? "") else { return nil }
            let days = (g[2]?.hasPrefix("week") == true) ? n * 7 : n
            return { _, cal in (today.adding(days: days, calendar: cal), nil) }
        }
        each(#"(?:(?:on|by)\s+)?(\d{1,2})(?:st|nd|rd|th)?\s+("# + monthAlt + ")", .day) { g in
            dateResolver(day: g[1], month: g[2], today: today)
        }
        each(#"(?:(?:on|by)\s+)?("# + monthAlt + #")\s+(\d{1,2})(?:st|nd|rd|th)?"#, .day) { g in
            dateResolver(day: g[2], month: g[1], today: today)
        }

        // Times
        each(#"(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)"#, .time) { g in
            guard var h = Int(g[1] ?? ""), (1...12).contains(h) else { return nil }
            let m = Int(g[2] ?? "0") ?? 0
            guard m < 60 else { return nil }
            if g[3] == "pm" && h != 12 { h += 12 }
            if g[3] == "am" && h == 12 { h = 0 }
            return { _, _ in (nil, TimeOfDay(hour: h, minute: m)) }
        }
        each(#"(?:at\s+)?([01]?\d|2[0-3]):([0-5]\d)"#, .time) { g in
            guard var h = Int(g[1] ?? ""), let m = Int(g[2] ?? "") else { return nil }
            let hasAt = g[0]?.hasPrefix("at") == true
            if !hasAt && h < 6 { return nil }               // "John 3:16" is a verse, not a time
            if hasAt && (1...7).contains(h) { h += 12 }     // "at 3:15" means the afternoon, like "at 3"
            return { _, _ in (nil, TimeOfDay(hour: h, minute: m)) }
        }
        each(#"at\s+(\d{1,2})"#, .time, needsTail: { _ in true }) { g in
            guard var h = Int(g[1] ?? ""), (0...23).contains(h) else { return nil }
            if (1...7).contains(h) { h += 12 }     // "at 5" means 5pm
            return { _, _ in (nil, TimeOfDay(hour: h, minute: 0)) }
        }
        each(#"(?:at\s+)?(noon|midday)"#, .time) { _ in { _, _ in (nil, TimeOfDay(hour: 12, minute: 0)) } }
        each(#"(?:this\s+|in\s+the\s+)?(morning|afternoon|evening)"#, .time) { g in
            let h = ["morning": 9, "afternoon": 14, "evening": 18][g[1] ?? ""] ?? 9
            return { _, _ in (nil, TimeOfDay(hour: h, minute: 0)) }
        }

        let tail = tailRegex
        matches.removeAll { m in
            guard m.needsDateTail else { return false }
            let after = ns.substring(from: m.range.location + m.range.length)
            return tail.firstMatch(in: after, range: NSRange(location: 0, length: (after as NSString).length)) == nil
        }

        // Drop matches overlapping an earlier-starting longer match (e.g. "17:30" inside "5:30pm").
        matches.sort { ($0.range.location, -$0.range.length) < ($1.range.location, -$1.range.length) }
        var kept: [Match] = []
        for m in matches where !kept.contains(where: { NSIntersectionRange($0.range, m.range).length > 0 }) { kept.append(m) }

        let dayMatch = kept.last { $0.kind == .day }
        var timeMatch = kept.last { $0.kind == .time }
        // "morning/afternoon/evening" alone ("morning run") is a title word, not a time.
        if let t = timeMatch, dayMatch == nil, isLooseDayPart(ns.substring(with: t.range)) { timeMatch = nil }

        var day = dayMatch.map { $0.resolve(now, calendar) }?.0
        var time = timeMatch.map { $0.resolve(now, calendar) }?.1
        if let dm = dayMatch, time == nil { time = dm.resolve(now, calendar).1 }   // "tonight"
        // "tonight at 9" / "tonight 9:30" mean the evening.
        if let dm = dayMatch, ns.substring(with: dm.range).lowercased().contains("tonight"), var t = time,
           (1...11).contains(t.hour), let tm = timeMatch, !ns.substring(with: tm.range).lowercased().contains("am") {
            t.hour += 12
            time = t
        }
        if day == nil, let t = time {
            let comps = calendar.dateComponents([.hour, .minute], from: now)
            let passed = (t.hour, t.minute) <= (comps.hour ?? 0, comps.minute ?? 0)
            day = passed ? today.adding(days: 1, calendar: calendar) : today
        }

        var title = ns
        for r in [dayMatch?.range, timeMatch?.range].compactMap({ $0 }).sorted(by: { $0.location > $1.location }) {
            title = title.replacingCharacters(in: r, with: " ") as NSString
        }
        let cleaned = (title as String)
            .components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
            .replacingOccurrences(of: " ,", with: ",")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,;-–"))
        return ParsedTask(title: stripDangling(cleaned), day: day, time: time)
    }

    static func isLooseDayPart(_ s: String) -> Bool {
        ["morning", "afternoon", "evening"].contains(s.lowercased().trimmingCharacters(in: .whitespaces))
    }

    /// Removes a trailing "at"/"on"/"by" left behind ("call mom at" → "call mom").
    static func stripDangling(_ s: String) -> String {
        var words = s.split(separator: " ").map(String.init)
        while let last = words.last, ["at", "on", "by"].contains(last.lowercased()), words.count > 1 { words.removeLast() }
        return words.joined(separator: " ")
    }

    static func dateResolver(day: String?, month: String?, today: DayKey) -> ((Date, Calendar) -> (DayKey?, TimeOfDay?))? {
        guard let d = Int(day ?? ""), (1...31).contains(d),
              let m = monthNames.first(where: { $0.0 == month })?.1 else { return nil }
        return { _, _ in
            for year in [today.year, today.year + 1] {
                if let k = DayKey(string: String(format: "%04d-%02d-%02d", year, m, d)), k >= today { return (k, nil) }
            }
            return (nil, nil)
        }
    }
}

