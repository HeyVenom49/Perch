import Foundation

/// Commands Shortcuts (and Siri, via Shortcuts) can send with perch:// links.
public enum PerchCommand: Equatable, Sendable {
    case add(text: String, inbox: Bool)
    /// nil minutes = stopwatch.
    case focusStart(minutes: Int?)
    case focusStop
    case open(tab: String?)
    case today

    public static let tabs = ["tasks", "notes", "focus", "calendar", "clips", "music", "insights", "shelf"]

    public static func parse(_ url: URL) -> PerchCommand? {
        guard url.scheme?.lowercased() == "perch",
              var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        // Treat a literal "+" as a space (form encoding) before decoding, so an encoded "%2B" stays "+".
        comps.percentEncodedQuery = comps.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%20")
        let route = ([comps.host ?? ""] + comps.path.split(separator: "/").map(String.init))
            .filter { !$0.isEmpty }.joined(separator: "/").lowercased()
        var query: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            query[item.name.lowercased()] = item.value
        }
        switch route {
        case "add":
            guard let text = query["text"]?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return .add(text: text, inbox: ["1", "true", "yes"].contains(query["inbox"]?.lowercased() ?? ""))
        case "focus/start":
            if query["mode"]?.lowercased() == "stopwatch" { return .focusStart(minutes: nil) }
            guard let raw = query["minutes"], let n = Int(raw) else { return .focusStart(minutes: 25) }
            if n == 0 { return .focusStart(minutes: nil) }
            return .focusStart(minutes: min(180, max(1, n)))
        case "focus/stop":
            return .focusStop
        case "open":
            let tab = query["tab"]?.lowercased()
            return .open(tab: tab.flatMap { tabs.contains($0) ? $0 : nil })
        case "today":
            return .today
        default:
            return nil
        }
    }
}

/// Plain-text summary of today for perch://today (pasted into notes, messages, Siri replies).
public enum TodaySummary {
    public static func text(tasks: [TaskItem], events: [CalendarEvent], now: Date, calendar: Calendar = .current) -> String {
        let today = DayKey(now, calendar: calendar)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        var lines = ["Today — \(f.string(from: now))"]
        let list = TaskQueries.today(tasks, today: today, calendar: calendar)
        let todaysEvents = events.filter { e in
            !e.isAllDay && e.end > now && DayKey(e.start, calendar: calendar) == today
        }.sorted { $0.start < $1.start }
        if list.isEmpty && todaysEvents.isEmpty { return (lines + ["Nothing planned."]).joined(separator: "\n") }
        if !list.isEmpty {
            lines.append("")
            lines.append("Tasks:")
            for t in list {
                if t.isDone { lines.append("✓ \(t.title)"); continue }
                let time = t.time.map { String(format: "%02d:%02d ", $0.hour, $0.minute) } ?? ""
                lines.append("• \(time)\(t.title)\(TaskQueries.isCarriedOver(t, today: today) ? " ↩" : "")")
            }
        }
        if !todaysEvents.isEmpty {
            lines.append("")
            lines.append("Events:")
            for e in todaysEvents {
                let c = calendar.dateComponents([.hour, .minute], from: e.start)
                lines.append(String(format: "• %02d:%02d ", c.hour ?? 0, c.minute ?? 0) + e.title)
            }
        }
        return lines.joined(separator: "\n")
    }
}
