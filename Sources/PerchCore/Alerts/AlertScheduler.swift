import Foundation

public struct PerchAlert: Hashable, Identifiable, Sendable {
    public enum Kind: Hashable, Sendable {
        case meeting(eventID: String, joinURL: URL?)
        case task(taskID: UUID)
    }
    /// Includes the subject time, so a moved event or task gets a fresh alert.
    public var id: String
    public var kind: Kind
    public var title: String
    public var fireAt: Date
    public var subjectTime: Date

    public init(id: String, kind: Kind, title: String, fireAt: Date, subjectTime: Date) {
        self.id = id; self.kind = kind; self.title = title; self.fireAt = fireAt; self.subjectTime = subjectTime
    }
}

/// Decides which alerts are due. Each alert fires once; snoozed alerts come back once.
public struct AlertScheduler: Sendable {
    public var leadTime: TimeInterval
    /// Alerts whose subject is older than this when first seen (e.g. at launch) are skipped.
    public static let staleAfter: TimeInterval = 600

    private var firedAt: [String: Date] = [:]      // id → subject time
    public private(set) var snoozed: [String: Date] = [:]
    public var fired: Set<String> { Set(firedAt.keys) }

    public init(leadTime: TimeInterval = 120) { self.leadTime = leadTime }

    public mutating func due(events: [CalendarEvent], tasks: [TaskItem], now: Date,
                             calendar: Calendar = .current) -> [PerchAlert] {
        firedAt = firedAt.filter { $0.value > now.addingTimeInterval(-86_400) }
        snoozed = snoozed.filter { $0.value > now.addingTimeInterval(-86_400) }   // e.g. the event was deleted
        var out: [PerchAlert] = []
        for a in candidates(events: events, tasks: tasks, calendar: calendar) {
            if let until = snoozed[a.id] {
                if now >= until { snoozed[a.id] = nil; out.append(a) }
                continue
            }
            guard firedAt[a.id] == nil, a.fireAt <= now else { continue }
            firedAt[a.id] = a.subjectTime
            if a.subjectTime < now.addingTimeInterval(-Self.staleAfter) { continue }
            out.append(a)
        }
        return out.sorted { ($0.fireAt, $0.title) < ($1.fireAt, $1.title) }
    }

    public mutating func snooze(_ id: String, until: Date) {
        snoozed[id] = until
    }

    func candidates(events: [CalendarEvent], tasks: [TaskItem], calendar: Calendar) -> [PerchAlert] {
        var out: [PerchAlert] = []
        for e in events where !e.isAllDay {
            out.append(PerchAlert(id: "meeting:\(e.id):\(Int(e.start.timeIntervalSince1970))",
                                  kind: .meeting(eventID: e.id, joinURL: e.joinURL), title: e.title,
                                  fireAt: e.start.addingTimeInterval(-leadTime), subjectTime: e.start))
        }
        for t in tasks where !t.isDone {
            guard let day = t.day, let time = t.time,
                  let due = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0,
                                          of: day.startDate(calendar: calendar)) else { continue }
            out.append(PerchAlert(id: "task:\(t.id.uuidString):\(Int(due.timeIntervalSince1970))",
                                  kind: .task(taskID: t.id), title: t.title, fireAt: due, subjectTime: due))
        }
        return out
    }
}
