import Foundation

/// Pure task list logic.
public enum TaskQueries {
    /// Open tasks due today or earlier (carried over), timed first by time, then by order;
    /// followed by tasks completed today, in completion order.
    public static func today(_ tasks: [TaskItem], today: DayKey, calendar: Calendar = .current) -> [TaskItem] {
        let open = tasks.filter { !$0.isDone && $0.day.map { $0 <= today } == true }
            .sorted { a, b in
                switch (a.time, b.time) {
                case let (x?, y?) where x != y: return x < y
                case (.some, nil): return true
                case (nil, .some): return false
                default: return a.order < b.order
                }
            }
        let done = tasks.filter { t in
            t.isDone && t.completedAt.map { DayKey($0, calendar: calendar) == today } == true
        }.sorted { $0.completedAt! < $1.completedAt! }
        return open + done
    }

    /// Day 0 is `today(…)` (with carried-over tasks); later days show their own open tasks
    /// (timed first) followed by tasks completed that day.
    public static func week(_ tasks: [TaskItem], from today: DayKey, days: Int = 7,
                            calendar: Calendar = .current) -> [(day: DayKey, tasks: [TaskItem])] {
        (0..<days).map { i in
            let day = today.adding(days: i, calendar: calendar)
            if i == 0 { return (day, Self.today(tasks, today: today, calendar: calendar)) }
            let open = tasks.filter { !$0.isDone && $0.day == day }.sorted(by: timedThenOrder)
            let done = tasks.filter { t in t.isDone && t.completedAt.map { DayKey($0, calendar: calendar) == day } == true }
                .sorted { $0.completedAt! < $1.completedAt! }
            return (day, open + done)
        }
    }

    static func timedThenOrder(_ a: TaskItem, _ b: TaskItem) -> Bool {
        switch (a.time, b.time) {
        case let (x?, y?) where x != y: return x < y
        case (.some, nil): return true
        case (nil, .some): return false
        default: return a.order < b.order
        }
    }

    public static func inbox(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.filter { !$0.isDone && $0.day == nil }.sorted { $0.order < $1.order }
    }

    public static func isCarriedOver(_ t: TaskItem, today: DayKey) -> Bool {
        !t.isDone && t.day.map { $0 < today } == true
    }

    public static let maxTitleLength = 500

    /// Trimmed single-line title (capped at `maxTitleLength`), or nil if nothing is left.
    public static func normalizedTitle(_ s: String) -> String? {
        let joined = s.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : String(joined.prefix(maxTitleLength))
    }
}
