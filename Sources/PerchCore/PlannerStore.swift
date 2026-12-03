import Foundation
import Observation

/// The app's single source of truth. Every mutation is saved to disk immediately.
@MainActor @Observable public final class PlannerStore {
    public private(set) var data: PlannerData
    public private(set) var lastError: String?
    /// True when the data file couldn't be read or moved aside; saving would destroy it.
    public private(set) var isReadOnly = false
    /// Notes save this long after the last keystroke (other changes save immediately).
    @ObservationIgnored public var noteSaveDelay: TimeInterval = 0.5
    @ObservationIgnored private var pendingNoteSave: DispatchWorkItem?
    /// Bumped when the calendar day changes so views recompute "today".
    public var dayToken = 0

    @ObservationIgnored private let file: PlannerFile
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored public let calendar: Calendar

    public init(file: PlannerFile, now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.file = file
        self.now = now
        self.calendar = calendar
        switch file.load() {
        case .loaded(let d): data = d
        case .missing: data = .empty
        case .recoveredFromBackup(let d, let corrupt):
            data = d
            lastError = "Your data file was damaged, so Perch restored the previous version. The damaged copy is saved as \(corrupt.lastPathComponent)."
        case .unrecoverable(let corrupt):
            data = .empty
            lastError = "Your data file couldn't be read, so Perch started fresh. The damaged copy is saved as \(corrupt.lastPathComponent)."
        case .unreadableInPlace:
            data = .empty
            isReadOnly = true
            lastError = "Your data file couldn't be read and couldn't be moved aside, so Perch isn't saving anything until it's fixed. Open Settings › Show data folder."
        }
    }

    public var today: DayKey { _ = dayToken; return DayKey(now(), calendar: calendar) }
    public var currentDate: Date { now() }

    public func dismissError() { lastError = nil }

    // MARK: Tasks

    @discardableResult
    public func addTask(title: String, day: DayKey?, time: TimeOfDay? = nil) -> TaskItem? {
        guard let clean = TaskQueries.normalizedTitle(title) else { return nil }
        let order = (data.tasks.map(\.order).max() ?? 0) + 1
        let t = TaskItem(title: clean, day: day, time: time, createdAt: now(), order: order, updatedAt: now())
        data.tasks.append(t)
        save()
        return t
    }

    public func setDone(_ id: UUID, _ done: Bool) {
        updateTask(id) { t in
            t.isDone = done
            t.completedAt = done ? self.now() : nil
        }
    }

    public func updateTask(_ id: UUID, _ change: (inout TaskItem) -> Void) {
        guard let i = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        let before = data.tasks[i].attachments
        change(&data.tasks[i])
        if let clean = TaskQueries.normalizedTitle(data.tasks[i].title) { data.tasks[i].title = clean }
        data.tasks[i].updatedAt = now()
        let kept = Set(data.tasks[i].attachments.map(\.id))
        removeOwnedFiles(before.filter { !kept.contains($0.id) })
        save()
    }

    /// Applies a change that came from Reminders, stamping the remote modification time
    /// (so it doesn't look like a fresh local edit to the next sync).
    public func applySynced(_ id: UUID, _ change: (inout TaskItem) -> Void, at date: Date) {
        guard let i = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        change(&data.tasks[i])
        if let clean = TaskQueries.normalizedTitle(data.tasks[i].title) { data.tasks[i].title = clean }
        data.tasks[i].updatedAt = date
        save()
    }

    /// Adds a task created elsewhere (Reminders), placed at the end of the list.
    public func insertSynced(_ task: TaskItem) {
        var t = task
        t.order = (data.tasks.map(\.order).max() ?? 0) + 1
        data.tasks.append(t)
        save()
    }

    public func deleteTask(_ id: UUID) {
        let attachments = data.tasks.first { $0.id == id }?.attachments ?? []
        data.tasks.removeAll { $0.id == id }
        removeOwnedFiles(attachments)
        save()
    }

    /// Moves a task to just before `other` (or to the end when nil), by giving it an `order`
    /// between its new neighbours.
    public func move(_ id: UUID, before other: UUID?) {
        guard let i = data.tasks.firstIndex(where: { $0.id == id }), id != other else { return }
        let sorted = data.tasks.filter { $0.id != id }.sorted { $0.order < $1.order }
        let newOrder: Double
        if let other, let j = sorted.firstIndex(where: { $0.id == other }) {
            let next = sorted[j].order
            let prev = j > 0 ? sorted[j - 1].order : next - 2
            newOrder = (prev + next) / 2
        } else {
            newOrder = (sorted.last?.order ?? 0) + 1
        }
        data.tasks[i].order = newOrder
        data.tasks[i].updatedAt = now()
        save()
    }

    public func todayTasks() -> [TaskItem] { TaskQueries.today(data.tasks, today: today, calendar: calendar) }
    public func inboxTasks() -> [TaskItem] { TaskQueries.inbox(data.tasks) }

    // MARK: Focus

    public func logFocus(_ session: FocusSession) {
        mutateData { $0.focusSessions.append(session) }
    }

    // MARK: Export

    public func exportJSON(to url: URL) throws {
        try PlannerFile.encoder().encode(data).write(to: url, options: .atomic)
    }

    // MARK: Saving

    /// Applies a change now and saves it shortly after (notes).
    func mutateDataDeferred(_ change: (inout PlannerData) -> Void) {
        change(&data)
        scheduleNoteSave()
    }

    /// Applies a change to the data and saves it.
    func mutateData(_ change: (inout PlannerData) -> Void) {
        change(&data)
        save()
    }

    /// Folder for files Perch itself creates for attachments (e.g. saved clip images).
    public var attachmentsDirectory: URL { file.url.deletingLastPathComponent().appendingPathComponent("attachments", isDirectory: true) }

    /// Deletes attachment files Perch created (never the user's own files), once no task still uses them.
    func removeOwnedFiles(_ attachments: [Attachment]) {
        let dir = attachmentsDirectory.standardizedFileURL.path + "/"
        let stillUsed = Set(data.tasks.flatMap(\.attachments).map { $0.url.standardizedFileURL.path })
        for a in attachments where a.kind == .file && a.url.isFileURL && a.url.standardizedFileURL.path.hasPrefix(dir)
            && !stillUsed.contains(a.url.standardizedFileURL.path) {
            try? FileManager.default.removeItem(at: a.url)
        }
    }

    /// Writes any pending (debounced) note changes now.
    public func flush() {
        guard pendingNoteSave != nil else { return }
        save()
    }

    func scheduleNoteSave() {
        pendingNoteSave?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.save() } }
        pendingNoteSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + noteSaveDelay, execute: work)
    }

    func save() {
        pendingNoteSave?.cancel()
        pendingNoteSave = nil
        guard !isReadOnly else { return }
        do { try file.save(data) } catch {
            lastError = "Couldn't save your changes: \(error.localizedDescription)"
        }
    }
}
