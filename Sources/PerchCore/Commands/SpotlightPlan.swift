import Foundation

public struct SpotlightItem: Equatable, Codable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
}

/// What Spotlight should hold: open tasks only, and the minimal changes to get there.
public enum SpotlightPlan {
    public static func items(for tasks: [TaskItem], today: DayKey, calendar: Calendar = .current) -> [SpotlightItem] {
        tasks.filter { !$0.isDone }.sorted { $0.order < $1.order }.map { t in
            var parts: [String] = []
            if let d = t.day {
                parts.append(d == today ? "Today" : d == today.adding(days: 1, calendar: calendar) ? "Tomorrow"
                             : d < today ? "Overdue" : d.string)
            } else {
                parts.append("Inbox")
            }
            if let time = t.time { parts.append(String(format: "%02d:%02d", time.hour, time.minute)) }
            return SpotlightItem(id: t.id.uuidString, title: t.title, detail: parts.joined(separator: " · "))
        }
    }

    public static func diff(old: [SpotlightItem], new: [SpotlightItem]) -> (upsert: [SpotlightItem], delete: [String]) {
        let oldByID = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let newIDs = Set(new.map(\.id))
        return (new.filter { oldByID[$0.id] != $0 }, old.map(\.id).filter { !newIDs.contains($0) })
    }
}
