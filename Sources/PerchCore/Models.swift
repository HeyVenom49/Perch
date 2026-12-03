import Foundation

public struct TimeOfDay: Codable, Hashable, Comparable, Sendable {
    public var hour: Int
    public var minute: Int
    public init(hour: Int, minute: Int) { self.hour = hour; self.minute = minute }
    public static func < (a: TimeOfDay, b: TimeOfDay) -> Bool { (a.hour, a.minute) < (b.hour, b.minute) }
}

public struct Attachment: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case link, file }
    public var id: UUID
    public var kind: Kind
    public var url: URL
    public var title: String
    public var bookmark: Data?
    public init(id: UUID = UUID(), kind: Kind, url: URL, title: String, bookmark: Data? = nil) {
        self.id = id; self.kind = kind; self.url = url; self.title = title; self.bookmark = bookmark
    }
}

/// A task. `day == nil` means it lives in the Inbox.
public struct TaskItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var day: DayKey?
    public var time: TimeOfDay?
    public var isDone: Bool
    public var completedAt: Date?
    public var createdAt: Date
    public var order: Double
    public var attachments: [Attachment]
    /// Last modification (nil in files written before Stage 3). Used to resolve sync conflicts.
    public var updatedAt: Date?
    public init(id: UUID = UUID(), title: String, day: DayKey?, time: TimeOfDay? = nil, isDone: Bool = false,
                completedAt: Date? = nil, createdAt: Date, order: Double, attachments: [Attachment] = [],
                updatedAt: Date? = nil) {
        self.id = id; self.title = title; self.day = day; self.time = time; self.isDone = isDone
        self.completedAt = completedAt; self.createdAt = createdAt; self.order = order; self.attachments = attachments
        self.updatedAt = updatedAt
    }
}

public struct DayNote: Codable, Hashable, Sendable {
    public var day: DayKey
    public var text: String
    public var updatedAt: Date
    public init(day: DayKey, text: String, updatedAt: Date) { self.day = day; self.text = text; self.updatedAt = updatedAt }
}

public enum FocusMode: Codable, Hashable, Sendable {
    case countdown(seconds: TimeInterval)
    case stopwatch
}

public struct FocusSession: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var startedAt: Date
    public var activeSeconds: TimeInterval
    public var mode: FocusMode
    public var completed: Bool
    public init(id: UUID = UUID(), startedAt: Date, activeSeconds: TimeInterval, mode: FocusMode, completed: Bool) {
        self.id = id; self.startedAt = startedAt; self.activeSeconds = activeSeconds; self.mode = mode; self.completed = completed
    }
}

public struct PlannerData: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version: Int
    public var tasks: [TaskItem]
    public var notes: [DayNote]
    public var focusSessions: [FocusSession]
    public static let empty = PlannerData(version: currentVersion, tasks: [], notes: [], focusSessions: [])
}
