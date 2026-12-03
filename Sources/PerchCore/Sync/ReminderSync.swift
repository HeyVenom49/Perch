import Foundation

/// A reminder as read from the "Perch" list in Apple Reminders.
public struct ReminderSnapshot: Equatable, Sendable {
    public var id: String
    public var title: String
    public var isCompleted: Bool
    public var completedAt: Date?
    public var day: DayKey?
    public var time: TimeOfDay?
    public var modifiedAt: Date
    public init(id: String, title: String, isCompleted: Bool, completedAt: Date?, day: DayKey?, time: TimeOfDay?,
                modifiedAt: Date) {
        self.id = id; self.title = title; self.isCompleted = isCompleted; self.completedAt = completedAt
        self.day = day; self.time = time; self.modifiedAt = modifiedAt
    }
}

/// The fields that sync; equal fingerprints mean the two sides agree.
public struct SyncFingerprint: Codable, Equatable, Sendable {
    public var title: String
    public var isDone: Bool
    public var day: DayKey?
    public var time: TimeOfDay?
    public init(task t: TaskItem) { title = t.title; isDone = t.isDone; day = t.day; time = t.time }
    public init(reminder r: ReminderSnapshot) { title = r.title; isDone = r.isCompleted; day = r.day; time = r.time }
}

public struct SyncState: Codable, Equatable, Sendable {
    public var links: [UUID: String] = [:]
    /// What both sides looked like at the last successful sync of each pair.
    public var last: [UUID: SyncFingerprint] = [:]
    public init() {}

    public mutating func link(taskID: UUID, reminderID: String, fingerprint: SyncFingerprint) {
        links[taskID] = reminderID
        last[taskID] = fingerprint
    }

    mutating func unlink(_ taskID: UUID) {
        links[taskID] = nil
        last[taskID] = nil
    }
}

public enum SyncAction: Equatable, Sendable {
    case createReminder(taskID: UUID)
    case updateReminder(taskID: UUID, reminderID: String)
    case deleteReminder(reminderID: String)
    case createTask(from: ReminderSnapshot)
    case updateTask(taskID: UUID, from: ReminderSnapshot)
    case deleteTask(taskID: UUID)
}

/// Two-way reconciliation between Perch tasks and the Reminders list. Pure: the caller applies
/// the actions and records links for created items with `SyncState.link`.
public enum ReminderSync {
    /// True when the read looks broken rather than like real deletions: every linked reminder is
    /// missing (with 2+ links), or more than half of 6+ links are. The caller must then skip the sync.
    public static func looksLikeBadRead(reminders: [ReminderSnapshot], state: SyncState) -> Bool {
        let linked = state.links.count
        guard linked >= 2 else { return false }
        let present = Set(reminders.map(\.id))
        let missing = state.links.values.filter { !present.contains($0) }.count
        return missing == linked || (linked > 5 && missing * 2 > linked)
    }

    public static func reconcile(tasks: [TaskItem], reminders: [ReminderSnapshot],
                                 state: SyncState) -> (actions: [SyncAction], state: SyncState) {
        var s = state
        var actions: [SyncAction] = []
        let tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let remsByID = Dictionary(reminders.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        for (tid, rid) in state.links.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            let t = tasksByID[tid], r = remsByID[rid], last = state.last[tid]
            switch (t, r) {
            case (nil, nil):
                s.unlink(tid)
            case let (t?, r?):
                let tf = SyncFingerprint(task: t), rf = SyncFingerprint(reminder: r)
                if tf == rf {
                    s.last[tid] = tf
                } else if tf == last {
                    actions.append(.updateTask(taskID: tid, from: r)); s.last[tid] = rf
                } else if rf == last {
                    actions.append(.updateReminder(taskID: tid, reminderID: rid)); s.last[tid] = tf
                } else if (t.updatedAt ?? .distantPast) >= r.modifiedAt {
                    actions.append(.updateReminder(taskID: tid, reminderID: rid)); s.last[tid] = tf
                } else {
                    actions.append(.updateTask(taskID: tid, from: r)); s.last[tid] = rf
                }
            case let (nil, r?):
                s.unlink(tid)
                // Deleted in Perch: delete the reminder unless it changed since; then it comes back as a task.
                if SyncFingerprint(reminder: r) == last {
                    actions.append(.deleteReminder(reminderID: rid))
                } else {
                    actions.append(.createTask(from: r))
                }
            case let (t?, nil):
                s.unlink(tid)
                // Deleted on the phone: delete the task unless it changed since; then the reminder is recreated.
                // Done tasks are only unlinked ("Clear completed" on iPhone shouldn't erase Perch's history).
                if SyncFingerprint(task: t) == last {
                    if !t.isDone { actions.append(.deleteTask(taskID: tid)) }
                } else {
                    actions.append(.createReminder(taskID: tid))
                }
            }
        }

        let linkedTasks = Set(state.links.keys)
        let linkedRems = Set(state.links.values)
        var newTasks = tasks.filter { !linkedTasks.contains($0.id) && !$0.isDone }
        var newRems = reminders.filter { !linkedRems.contains($0.id) && !$0.isCompleted }
        // Same item on both sides (e.g. first enable after a manual copy): link instead of duplicating.
        for t in newTasks {
            let fp = SyncFingerprint(task: t)
            if let i = newRems.firstIndex(where: { SyncFingerprint(reminder: $0) == fp }) {
                s.link(taskID: t.id, reminderID: newRems[i].id, fingerprint: fp)
                newRems.remove(at: i)
                newTasks.removeAll { $0.id == t.id }
            }
        }
        actions += newTasks.map { .createReminder(taskID: $0.id) }
        actions += newRems.map { .createTask(from: $0) }
        return (actions, s)
    }
}
