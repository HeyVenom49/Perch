import Foundation
import PerchCore

/// UI wording for dates and times (sentence case, no "·" joins).
public enum Format {
    /// Formatters are expensive to create; keep one per format (formatting is thread-safe on macOS).
    nonisolated(unsafe) private static var cache: [String: DateFormatter] = [:]
    private static let lock = NSLock()
    static func formatter(_ format: String) -> DateFormatter {
        lock.lock(); defer { lock.unlock() }
        if let f = cache[format] { return f }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = format
        cache[format] = f
        return f
    }

    /// "Thursday 4 December"
    /// "0 min", "45 min", "1 h", "4 h 20 min" (the same style as "In 3 h 48 min").
    public static func focusTime(minutes m: Int) -> String {
        let h = m / 60, r = m % 60
        if h == 0 { return "\(r) min" }
        return r == 0 ? "\(h) h" : "\(h) h \(r) min"
    }

    /// The Up next tile's countdown: "In 3 h 48 min" → "3h 48m". Anything that isn't "In …" stays as it is.
    public static func countdown(_ relative: String) -> String {
        guard relative.hasPrefix("In ") else { return relative }
        return String(relative.dropFirst(3))
            .replacingOccurrences(of: " min", with: "m")
            .replacingOccurrences(of: " h", with: "h")
    }

    /// Chart label: "45m", "1h", "1h 35"; empty for nothing.
    public static func shortFocus(minutes m: Int) -> String {
        guard m > 0 else { return "" }
        let h = m / 60, r = m % 60
        if h == 0 { return "\(r)m" }
        return r == 0 ? "\(h)h" : "\(h)h \(r)"
    }

    /// The note's first line (UTF-16, without its line break), shown larger as a title. Empty when the first line is blank.
    public static func noteTitleRange(_ text: String) -> NSRange {
        let ns = text as NSString
        let line = ns.lineRange(for: NSRange(location: 0, length: 0))
        var end = line.location + line.length
        while end > line.location, let u = UnicodeScalar(ns.character(at: end - 1)),
              CharacterSet.newlines.contains(u) { end -= 1 }
        return NSRange(location: 0, length: end)
    }

    /// A note's first non-empty line, without a leading list dash, for the Notes sidebar.
    public static func notePreview(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        for marker in ["- ", "* ", "• "] where line.hasPrefix(marker) {
            return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
        }
        return line
    }

    public static func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.filter { $0.contains { $0.isLetter || $0.isNumber } }.count
    }

    /// Shelf tile detail: "2.1 MB", "Folder", or nothing when the size is unknown.
    public static func fileDetail(bytes: Int64?, isFolder: Bool) -> String? {
        if isFolder { return "Folder" }
        guard let bytes else { return nil }
        let f = ByteCountFormatter(); f.countStyle = .file
        return f.string(fromByteCount: bytes)
    }

    public static func homeDate(_ d: Date) -> String { formatter("EEEE d MMMM").string(from: d) }

    /// "14:30 – 15:00"
    public static func timeRange(_ s: Date, _ e: Date) -> String {
        let f = formatter("HH:mm")
        return "\(f.string(from: s)) – \(f.string(from: e))"
    }

    /// "Now", "In 1 min", "In 3 h 48 min", "Ended", "Tomorrow", "Saturday".
    public static func relative(to start: Date, end: Date, now: Date, calendar: Calendar = .current) -> String {
        if now >= end { return "Ended" }
        if start <= now { return "Now" }
        let startDay = DayKey(start, calendar: calendar), today = DayKey(now, calendar: calendar)
        if startDay != today {
            return startDay == today.adding(days: 1, calendar: calendar) ? "Tomorrow" : formatter("EEEE").string(from: start)
        }
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes < 60 { return "In \(minutes) min" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "In \(h) h" : "In \(h) h \(m) min"
    }

    /// "Today", "Tomorrow", "Saturday 6 December"
    public static func dayHeading(_ d: DayKey, today: DayKey, calendar: Calendar = .current) -> String {
        if d == today { return "Today" }
        if d == today.adding(days: 1, calendar: calendar) { return "Tomorrow" }
        return formatter("EEEE d MMMM").string(from: d.startDate(calendar: calendar))
    }

    /// "1:05" / "1:02:03"
    public static func duration(_ seconds: TimeInterval) -> String {
        let t = max(0, Int(seconds))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }
}
