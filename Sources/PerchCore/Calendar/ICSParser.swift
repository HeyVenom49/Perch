import Foundation

/// Minimal RFC 5545 reader: VEVENTs with time zones, all-day dates, common RRULEs, EXDATE and overrides.
public enum ICSParser {
    static let maxOccurrencesPerEvent = 1000
    static let maxIterations = 100_000

    struct Prop {
        var name: String
        var params: [String: String]
        var value: String
    }

    struct RawEvent {
        var props: [String: [Prop]] = [:]
        func first(_ n: String) -> Prop? { props[n]?.first }
        func all(_ n: String) -> [Prop] { props[n] ?? [] }
    }

    /// A parsed date-time with the time zone its wall-clock lives in.
    struct ICSDate {
        var date: Date
        var isDateOnly: Bool
        var timeZone: TimeZone
    }

    public static func parse(_ text: String, calendarTitle: String, sourceURL: URL, window: DateInterval) -> [CalendarEvent] {
        let events = rawEvents(in: text)
        var masters: [RawEvent] = []
        var overrides: [String: [Date: RawEvent]] = [:]   // uid → original start → override
        for e in events {
            if let rid = e.first("RECURRENCE-ID"), let uid = e.first("UID")?.value, let d = parseDate(rid) {
                overrides[uid, default: [:]][d.date] = e
            } else {
                masters.append(e)
            }
        }
        var out: [CalendarEvent] = []
        var usedOverrides = Set<String>()
        for m in masters {
            guard let uid = m.first("UID")?.value ?? m.first("SUMMARY")?.value,
                  let startProp = m.first("DTSTART"), let start = parseDate(startProp) else { continue }
            if m.first("STATUS")?.value.uppercased() == "CANCELLED" { continue }
            let duration = eventDuration(m, start: start)
            let exdates = Set(m.all("EXDATE").flatMap { p in
                p.value.split(separator: ",").compactMap { parseDate(Prop(name: p.name, params: p.params, value: String($0)))?.date }
            })
            let starts: [Date]
            if let rule = m.first("RRULE") {
                starts = expand(rule: rule.value, start: start, window: window, duration: duration)
            } else {
                starts = [start.date]
            }
            var count = 0
            for s in starts where !exdates.contains(s) {
                let key = "\(uid)@\(s.timeIntervalSince1970)"
                if let o = overrides[uid]?[s] {
                    usedOverrides.insert(key)
                    if let ev = makeEvent(o, id: "\(uid)@\(iso(s))", fallbackTitle: m, calendarTitle: calendarTitle,
                                          sourceURL: sourceURL), overlaps(ev, window) {
                        out.append(ev)
                    }
                } else {
                    // All-day: add whole calendar days, so a DST change doesn't shift the end by an hour.
                    let end = start.isDateOnly
                        ? Calendar.current.date(byAdding: .day, value: max(1, Int((duration / 86_400).rounded())), to: s) ?? s
                        : s.addingTimeInterval(duration)
                    let ev = buildEvent(m, id: "\(uid)@\(iso(s))", start: s, end: end,
                                        isAllDay: start.isDateOnly, calendarTitle: calendarTitle, sourceURL: sourceURL)
                    if overlaps(ev, window) { out.append(ev); count += 1 }
                }
                if count >= maxOccurrencesPerEvent { break }
            }
        }
        // Overrides whose master is missing or whose occurrence wasn't generated still count on their own.
        for (uid, byStart) in overrides {
            for (s, o) in byStart where !usedOverrides.contains("\(uid)@\(s.timeIntervalSince1970)") {
                if let ev = makeEvent(o, id: "\(uid)@\(iso(s))", fallbackTitle: nil, calendarTitle: calendarTitle,
                                      sourceURL: sourceURL), overlaps(ev, window) {
                    out.append(ev)
                }
            }
        }
        return out.sorted { ($0.start, $0.title) < ($1.start, $1.title) }
    }

    // MARK: Lines and components

    static func rawEvents(in text: String) -> [RawEvent] {
        let unfolded = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n ", with: "")
            .replacingOccurrences(of: "\n\t", with: "")
        var events: [RawEvent] = []
        var current: RawEvent?
        var nested = 0
        for line in unfolded.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let p = parseLine(String(line)) else { continue }
            switch (p.name, p.value.uppercased()) {
            case ("BEGIN", "VEVENT"): current = RawEvent(); nested = 0
            case ("END", "VEVENT"): if let c = current { events.append(c) }; current = nil
            case ("BEGIN", _): if current != nil { nested += 1 }
            case ("END", _): if current != nil { nested = max(0, nested - 1) }
            default:
                if current != nil && nested == 0 { current!.props[p.name, default: []].append(p) }
            }
        }
        return events
    }

    static func parseLine(_ line: String) -> Prop? {
        var inQuotes = false
        var colon: String.Index?
        for i in line.indices {
            let c = line[i]
            if c == "\"" { inQuotes.toggle() }
            if c == ":" && !inQuotes { colon = i; break }
        }
        guard let colon else { return nil }
        let head = line[..<colon].split(separator: ";").map(String.init)
        guard let name = head.first?.uppercased(), !name.isEmpty else { return nil }
        var params: [String: String] = [:]
        for p in head.dropFirst() {
            let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { params[kv[0].uppercased()] = kv[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
        }
        return Prop(name: name, params: params, value: String(line[line.index(after: colon)...]))
    }

    static func unescape(_ s: String) -> String {
        var out = ""
        var it = s.makeIterator()
        while let c = it.next() {
            if c == "\\", let n = it.next() {
                switch n {
                case "n", "N": out.append("\n")
                default: out.append(n)
                }
            } else { out.append(c) }
        }
        return out
    }

    // MARK: Dates

    /// Common Windows zone names (Outlook/Exchange ICS) → IANA.
    static let windowsZones: [String: String] = [
        "Dateline Standard Time": "Etc/GMT+12", "Hawaiian Standard Time": "Pacific/Honolulu",
        "Alaskan Standard Time": "America/Anchorage", "Pacific Standard Time": "America/Los_Angeles",
        "Mountain Standard Time": "America/Denver", "US Mountain Standard Time": "America/Phoenix",
        "Central Standard Time": "America/Chicago", "Eastern Standard Time": "America/New_York",
        "Atlantic Standard Time": "America/Halifax", "Newfoundland Standard Time": "America/St_Johns",
        "E. South America Standard Time": "America/Sao_Paulo", "SA Pacific Standard Time": "America/Bogota",
        "Argentina Standard Time": "America/Buenos_Aires", "Mexico Standard Time": "America/Mexico_City",
        "Central Standard Time (Mexico)": "America/Mexico_City", "UTC": "UTC", "Coordinated Universal Time": "UTC",
        "GMT Standard Time": "Europe/London", "Greenwich Standard Time": "Atlantic/Reykjavik",
        "W. Europe Standard Time": "Europe/Berlin", "Romance Standard Time": "Europe/Paris",
        "Central Europe Standard Time": "Europe/Budapest", "Central European Standard Time": "Europe/Warsaw",
        "E. Europe Standard Time": "Europe/Chisinau", "FLE Standard Time": "Europe/Kiev",
        "GTB Standard Time": "Europe/Bucharest", "Russian Standard Time": "Europe/Moscow",
        "Turkey Standard Time": "Europe/Istanbul", "Israel Standard Time": "Asia/Jerusalem",
        "South Africa Standard Time": "Africa/Johannesburg", "Egypt Standard Time": "Africa/Cairo",
        "Arabian Standard Time": "Asia/Dubai", "Arab Standard Time": "Asia/Riyadh",
        "Iran Standard Time": "Asia/Tehran", "Pakistan Standard Time": "Asia/Karachi",
        "India Standard Time": "Asia/Kolkata", "Sri Lanka Standard Time": "Asia/Colombo",
        "Nepal Standard Time": "Asia/Kathmandu", "Bangladesh Standard Time": "Asia/Dhaka",
        "SE Asia Standard Time": "Asia/Bangkok", "China Standard Time": "Asia/Shanghai",
        "Singapore Standard Time": "Asia/Singapore", "Taipei Standard Time": "Asia/Taipei",
        "Tokyo Standard Time": "Asia/Tokyo", "Korea Standard Time": "Asia/Seoul",
        "AUS Eastern Standard Time": "Australia/Sydney", "E. Australia Standard Time": "Australia/Brisbane",
        "Cen. Australia Standard Time": "Australia/Adelaide", "W. Australia Standard Time": "Australia/Perth",
        "New Zealand Standard Time": "Pacific/Auckland",
    ]

    static func timeZone(for tzid: String?) -> TimeZone {
        guard var id = tzid?.trimmingCharacters(in: .whitespaces) else { return .current }
        if id.hasPrefix("/") { id.removeFirst() }
        if let tz = TimeZone(identifier: id) { return tz }
        if let iana = windowsZones[id], let tz = TimeZone(identifier: iana) { return tz }
        return .current
    }

    /// Parses `yyyyMMdd` or `yyyyMMddTHHmmss[Z]` by hand (no DateFormatter per value — large feeds have thousands).
    static func parseDate(_ p: Prop) -> ICSDate? {
        let v = Array(p.value.trimmingCharacters(in: .whitespaces).utf8)
        func num(_ r: Range<Int>) -> Int? {
            guard r.upperBound <= v.count else { return nil }
            var n = 0
            for c in v[r] { guard c >= 48 && c <= 57 else { return nil }; n = n * 10 + Int(c - 48) }
            return n
        }
        guard let y = num(0..<4), let mo = num(4..<6), let d = num(6..<8) else { return nil }
        let dateOnly = p.params["VALUE"]?.uppercased() == "DATE" || v.count == 8
        let tz: TimeZone
        var comps = DateComponents(year: y, month: mo, day: d)
        if dateOnly {
            tz = .current
        } else {
            guard v.count >= 15, v[8] == UInt8(ascii: "T"), let h = num(9..<11), let mi = num(11..<13),
                  let sec = num(13..<15) else { return nil }
            comps.hour = h; comps.minute = mi; comps.second = sec
            tz = v.last == UInt8(ascii: "Z") ? TimeZone(identifier: "UTC")! : timeZone(for: p.params["TZID"])
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        guard (1...12).contains(mo), (1...31).contains(d), let date = cal.date(from: comps) else { return nil }
        return ICSDate(date: date, isDateOnly: dateOnly, timeZone: tz)
    }

    static func parseDuration(_ s: String) -> TimeInterval? {
        var str = s.uppercased()
        var sign = 1.0
        if str.hasPrefix("-") { sign = -1; str.removeFirst() } else if str.hasPrefix("+") { str.removeFirst() }
        guard str.hasPrefix("P") else { return nil }
        str.removeFirst()
        var total = 0.0, num = "", inTime = false
        for c in str {
            if c == "T" { inTime = true; continue }
            if c.isNumber { num.append(c); continue }
            guard let n = Double(num) else { return nil }
            num = ""
            switch (c, inTime) {
            case ("W", _): total += n * 604_800
            case ("D", _): total += n * 86_400
            case ("H", true): total += n * 3_600
            case ("M", true): total += n * 60
            case ("S", true): total += n
            default: return nil
            }
        }
        return sign * total
    }

    static func eventDuration(_ e: RawEvent, start: ICSDate) -> TimeInterval {
        if let endP = e.first("DTEND"), let end = parseDate(endP) { return max(0, end.date.timeIntervalSince(start.date)) }
        if let d = e.first("DURATION").flatMap({ parseDuration($0.value) }) { return max(0, d) }
        return start.isDateOnly ? 86_400 : 0
    }

    static func iso(_ d: Date) -> String { String(Int(d.timeIntervalSince1970)) }

    static func overlaps(_ e: CalendarEvent, _ w: DateInterval) -> Bool {
        e.end > e.start ? (e.end > w.start && e.start < w.end) : (e.start >= w.start && e.start < w.end)
    }

    // MARK: Events

    static func buildEvent(_ e: RawEvent, id: String, start: Date, end: Date, isAllDay: Bool,
                           calendarTitle: String, sourceURL: URL) -> CalendarEvent {
        CalendarEvent(id: id,
                      title: e.first("SUMMARY").map { unescape($0.value) } ?? "Untitled",
                      start: start, end: end, isAllDay: isAllDay,
                      location: e.first("LOCATION").map { unescape($0.value) }.flatMap { $0.isEmpty ? nil : $0 },
                      notes: e.first("DESCRIPTION").map { unescape($0.value) }.flatMap { $0.isEmpty ? nil : $0 },
                      url: e.first("URL").flatMap { URL(string: $0.value.trimmingCharacters(in: .whitespaces)) },
                      calendarTitle: calendarTitle, colorHex: nil, source: .ics(sourceURL))
    }

    /// An override (RECURRENCE-ID) occurrence; nil if cancelled.
    static func makeEvent(_ o: RawEvent, id: String, fallbackTitle master: RawEvent?, calendarTitle: String,
                          sourceURL: URL) -> CalendarEvent? {
        if o.first("STATUS")?.value.uppercased() == "CANCELLED" { return nil }
        guard let sp = o.first("DTSTART"), let s = parseDate(sp) else { return nil }
        var ev = buildEvent(o, id: id, start: s.date, end: s.date.addingTimeInterval(eventDuration(o, start: s)),
                            isAllDay: s.isDateOnly, calendarTitle: calendarTitle, sourceURL: sourceURL)
        if o.first("SUMMARY") == nil, let t = master?.first("SUMMARY") { ev.title = unescape(t.value) }
        return ev
    }

    // MARK: Recurrence

    static let weekdays = ["SU": 1, "MO": 2, "TU": 3, "WE": 4, "TH": 5, "FR": 6, "SA": 7]

    static func expand(rule: String, start: ICSDate, window: DateInterval, duration: TimeInterval) -> [Date] {
        var parts: [String: String] = [:]
        for p in rule.split(separator: ";") {
            let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { parts[kv[0].uppercased()] = kv[1].uppercased() }
        }
        let freq = parts["FREQ"] ?? "DAILY"
        // Anything outside the supported subset shows only the first occurrence rather than wrong dates.
        let supportedKeys: Set<String> = ["FREQ", "INTERVAL", "COUNT", "UNTIL", "WKST", "BYDAY", "BYMONTHDAY"]
        let supportedFreq = ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"].contains(freq)
        let byDayOK = parts["BYDAY"] == nil || freq == "WEEKLY" || freq == "MONTHLY"
        let byMonthDayOK = parts["BYMONTHDAY"] == nil || freq == "MONTHLY"
        guard supportedFreq, byDayOK, byMonthDayOK, Set(parts.keys).isSubset(of: supportedKeys) else {
            return start.date >= window.start.addingTimeInterval(-duration) && start.date < window.end ? [start.date] : []
        }
        let interval = max(1, Int(parts["INTERVAL"] ?? "1") ?? 1)
        let count = parts["COUNT"].flatMap(Int.init)
        let until = parts["UNTIL"].flatMap { parseDate(Prop(name: "UNTIL", params: [:], value: $0))?.date }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = start.timeZone
        cal.firstWeekday = 2   // WKST=MO

        var byDay: [Int] = []
        if freq == "WEEKLY", let b = parts["BYDAY"] {
            byDay = b.split(separator: ",").compactMap { weekdays[String($0.suffix(2))] }
                .sorted { (($0 + 5) % 7) < (($1 + 5) % 7) }   // Monday-first order
        }

        var out: [Date] = []
        var produced = 0
        func accept(_ d: Date) -> Bool {   // returns false to stop
            if let until, d > until { return false }
            if d > window.end { return false }
            if d < start.date { return true }
            produced += 1
            if d.addingTimeInterval(duration) > window.start || d >= window.start { out.append(d) }
            if let count, produced >= count { return false }
            return out.count < maxOccurrencesPerEvent
        }

        let comps = cal.dateComponents([.hour, .minute, .second], from: start.date)
        // Monthly rules by weekday ordinal (2TU, -1FR) or month day (1,15,-1).
        let monthlyByDay: [(ordinal: Int, weekday: Int)] = freq == "MONTHLY" ? (parts["BYDAY"] ?? "")
            .split(separator: ",").compactMap { item in
                let s = String(item)
                guard s.count >= 2, let wd = weekdays[String(s.suffix(2))] else { return nil }
                let ord = Int(s.dropLast(2)) ?? 0
                return (ord, wd)
            } : []
        let monthDays: [Int] = (parts["BYMONTHDAY"] ?? "").split(separator: ",").compactMap { Int($0) }

        var k = 0
        while k < maxIterations {
            defer { k += 1 }
            switch freq {
            case "MONTHLY" where !monthlyByDay.isEmpty || !monthDays.isEmpty:
                guard let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: start.date)),
                      let thisMonth = cal.date(byAdding: .month, value: k * interval, to: monthStart),
                      let dayCount = cal.range(of: .day, in: .month, for: thisMonth)?.count else { return out }
                var days = Set<Int>()
                for md in monthDays {
                    let day = md > 0 ? md : dayCount + md + 1
                    if (1...dayCount).contains(day) { days.insert(day) }
                }
                for (ord, wd) in monthlyByDay {
                    let matching = (1...dayCount).filter { day in
                        cal.component(.weekday, from: cal.date(byAdding: .day, value: day - 1, to: thisMonth)!) == wd
                    }
                    if ord == 0 { days.formUnion(matching) }
                    else if ord > 0, ord <= matching.count { days.insert(matching[ord - 1]) }
                    else if ord < 0, -ord <= matching.count { days.insert(matching[matching.count + ord]) }
                }
                for day in days.sorted() {
                    guard let dayDate = cal.date(byAdding: .day, value: day - 1, to: thisMonth),
                          let d = cal.date(bySettingHour: comps.hour ?? 0, minute: comps.minute ?? 0,
                                           second: comps.second ?? 0, of: dayDate) else { continue }
                    if !accept(d) { return out }
                }
            case "WEEKLY" where !byDay.isEmpty:
                guard let weekStart = cal.dateInterval(of: .weekOfYear, for: start.date)?.start,
                      let thisWeek = cal.date(byAdding: .weekOfYear, value: k * interval, to: weekStart) else { return out }
                for wd in byDay {
                    let offset = (wd - cal.firstWeekday + 7) % 7
                    guard let day = cal.date(byAdding: .day, value: offset, to: thisWeek),
                          let d = cal.date(bySettingHour: comps.hour ?? 0, minute: comps.minute ?? 0,
                                           second: comps.second ?? 0, of: day) else { continue }
                    if !accept(d) { return out }
                }
            default:
                let unit: Calendar.Component
                switch freq {
                case "WEEKLY": unit = .weekOfYear
                case "MONTHLY": unit = .month
                case "YEARLY": unit = .year
                default: unit = .day
                }
                guard let d = cal.date(byAdding: unit, value: k * interval, to: start.date) else { return out }
                // RFC 5545: skip invalid dates (e.g. the 31st in a 30-day month) instead of clamping.
                if (unit == .month || unit == .year),
                   cal.component(.day, from: d) != cal.component(.day, from: start.date) { continue }
                if !accept(d) { return out }
            }
        }
        return out
    }
}
