import AppKit
import EventKit
import PerchCore

/// Two-way sync between Perch tasks and a "Perch" list in Apple Reminders (off by default).
@MainActor @Observable final class RemindersSync {
    private(set) var status: String?
    private(set) var lastSynced: Date?
    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "reminders.sync")
            if enabled { Task { await enable() } } else { status = nil }
        }
    }

    static let listName = "Perch"
    @ObservationIgnored private let ek = EKEventStore()
    @ObservationIgnored private let planner: PlannerStore
    @ObservationIgnored private var state: SyncState
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var debounce: DispatchWorkItem?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastSeenTasks: [TaskItem] = []

    static var stateURL: URL {
        PlannerFile.defaultURL.deletingLastPathComponent().appendingPathComponent("reminders-sync.json")
    }

    init(planner: PlannerStore) {
        self.planner = planner
        state = (try? JSONDecoder().decode(SyncState.self, from: Data(contentsOf: Self.stateURL))) ?? SyncState()
        enabled = UserDefaults.standard.bool(forKey: "reminders.sync")
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: ek, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.schedule() }
        }
        let t = Timer(timeInterval: 300, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.schedule() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        observePlanner()
        if enabled { schedule() }
    }

    private func observePlanner() {
        withObservationTracking { _ = planner.data.tasks } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    // Any write to the data fires this (e.g. a focus session); only tasks matter for sync.
                    if self.planner.data.tasks != self.lastSeenTasks {
                        self.lastSeenTasks = self.planner.data.tasks
                        self.schedule()
                    }
                    self.observePlanner()
                }
            }
        }
    }

    private func enable() async {
        do {
            if EKEventStore.authorizationStatus(for: .reminder) != .fullAccess {
                guard try await ek.requestFullAccessToReminders() else {
                    status = "Reminders access is off. Turn on Perch in System Settings › Privacy & Security › Reminders."
                    return
                }
            }
            await syncNow()
        } catch {
            status = "Couldn't access Reminders: \(error.localizedDescription)"
        }
    }

    /// Debounced trigger (2 s) for store changes, Reminders changes and the 5-minute timer.
    func schedule() {
        guard enabled else { return }
        debounce?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { Task { await self?.syncNow() } } }
        debounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    func syncNow() async {
        guard enabled, EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return }
        // If Perch couldn't load your data it starts empty and won't save; syncing then would look like
        // "everything was deleted in Perch" and empty the Reminders list.
        guard !planner.isReadOnly else {
            status = "Sync paused: Perch couldn't load your data file, so it isn't changing Reminders."
            return
        }
        if running { again = true; return }
        running = true
        defer {
            running = false
            if again { again = false; schedule() }
        }
        do {
            let list = try perchList()
            guard let snapshots = await fetch(in: list) else {
                status = "Couldn't read your Reminders list. Sync paused; nothing was changed."
                return
            }
            if ReminderSync.looksLikeBadRead(reminders: snapshots, state: state) {
                status = "Reminders returned far fewer items than expected (iCloud may still be loading). Sync paused; nothing was changed."
                return
            }
            let (actions, newState) = ReminderSync.reconcile(tasks: planner.data.tasks, reminders: snapshots, state: state)
            var next = newState
            // Phase 1: write to Reminders and commit. If that fails, nothing in Perch or the sync state changes.
            var created: [(UUID, EKReminder, SyncFingerprint)] = []
            do {
                for action in actions {
                    switch action {
                    case .createReminder(let tid):
                        guard let t = planner.data.tasks.first(where: { $0.id == tid }) else { continue }
                        let r = EKReminder(eventStore: ek)
                        r.calendar = list
                        fill(r, from: t)
                        try ek.save(r, commit: false)
                        created.append((tid, r, SyncFingerprint(task: t)))
                    case .updateReminder(let tid, let rid):
                        guard let t = planner.data.tasks.first(where: { $0.id == tid }),
                              let r = ek.calendarItem(withIdentifier: rid) as? EKReminder else { continue }
                        fill(r, from: t)
                        try ek.save(r, commit: false)
                    case .deleteReminder(let rid):
                        if let r = ek.calendarItem(withIdentifier: rid) as? EKReminder { try ek.remove(r, commit: false) }
                    default: break
                    }
                }
                try ek.commit()
            } catch {
                ek.reset()
                throw error
            }
            for (tid, r, fp) in created { next.link(taskID: tid, reminderID: r.calendarItemIdentifier, fingerprint: fp) }
            // Phase 2: apply Reminders' changes to Perch.
            for action in actions {
                switch action {
                case .createTask(let snap):
                    let t = TaskItem(title: snap.title.isEmpty ? "Untitled" : snap.title, day: snap.day, time: snap.time,
                                     isDone: snap.isCompleted, completedAt: snap.completedAt, createdAt: Date(), order: 0,
                                     updatedAt: snap.modifiedAt)
                    planner.insertSynced(t)
                    next.link(taskID: t.id, reminderID: snap.id, fingerprint: SyncFingerprint(reminder: snap))
                case .updateTask(let tid, let snap):
                    planner.applySynced(tid, { t in
                        t.title = snap.title; t.isDone = snap.isCompleted; t.completedAt = snap.completedAt
                        t.day = snap.day; t.time = snap.time
                    }, at: snap.modifiedAt)
                case .deleteTask(let tid):
                    planner.deleteTask(tid)
                default: break
                }
            }
            state = next
            saveState()
            lastSynced = Date()
            status = nil
        } catch {
            status = "Sync failed: \(error.localizedDescription). Nothing was changed."
        }
    }

    // MARK: EventKit

    private func perchList() throws -> EKCalendar {
        let savedID = UserDefaults.standard.string(forKey: "reminders.listID")
        if let savedID, let cal = ek.calendar(withIdentifier: savedID) { return cal }
        if let existing = ek.calendars(for: .reminder).first(where: { $0.title == Self.listName }) {
            if existing.calendarIdentifier != savedID { resetState() }   // a different list: links don't apply
            UserDefaults.standard.set(existing.calendarIdentifier, forKey: "reminders.listID")
            return existing
        }
        // Don't quietly create a fresh empty list while tasks are linked: it would look like
        // everything was deleted on the phone. iCloud may simply not have loaded yet.
        guard state.links.isEmpty else {
            throw NSError(domain: "Perch", code: 2, userInfo: [NSLocalizedDescriptionKey:
                "The \"Perch\" list isn't in Reminders right now (iCloud may still be loading)"])
        }
        let cal = EKCalendar(for: .reminder, eventStore: ek)
        cal.title = Self.listName
        guard let source = ek.defaultCalendarForNewReminders()?.source ?? ek.sources.first(where: { $0.sourceType == .local }) else {
            throw NSError(domain: "Perch", code: 1, userInfo: [NSLocalizedDescriptionKey: "No Reminders account found."])
        }
        cal.source = source
        try ek.saveCalendar(cal, commit: true)
        UserDefaults.standard.set(cal.calendarIdentifier, forKey: "reminders.listID")
        return cal
    }

    private func resetState() {
        state = SyncState()
        saveState()
    }

    /// nil when EventKit couldn't read the list (never treated as "empty").
    private func fetch(in list: EKCalendar) async -> [ReminderSnapshot]? {
        let predicate = ek.predicateForReminders(in: [list])
        return await withCheckedContinuation { c in
            // @Sendable: EventKit calls this on its own queue, not the main actor.
            ek.fetchReminders(matching: predicate) { @Sendable reminders in
                c.resume(returning: reminders?.map(Self.snapshot))
            }
        }
    }

    nonisolated static func snapshot(_ r: EKReminder) -> ReminderSnapshot {
        let due = r.dueDateComponents
        var day: DayKey?
        var time: TimeOfDay?
        if let y = due?.year, let m = due?.month, let d = due?.day {
            day = DayKey(string: String(format: "%04d-%02d-%02d", y, m, d))
            if let h = due?.hour { time = TimeOfDay(hour: h, minute: due?.minute ?? 0) }
        }
        return ReminderSnapshot(id: r.calendarItemIdentifier, title: r.title ?? "", isCompleted: r.isCompleted,
                                completedAt: r.completionDate, day: day, time: time,
                                modifiedAt: r.lastModifiedDate ?? r.creationDate ?? .distantPast)
    }

    private func fill(_ r: EKReminder, from t: TaskItem) {
        r.title = t.title
        r.isCompleted = t.isDone
        if let day = t.day {
            var c = DateComponents(year: day.year, month: day.month, day: day.day)
            if let time = t.time { c.hour = time.hour; c.minute = time.minute }
            r.dueDateComponents = c
        } else {
            r.dueDateComponents = nil
        }
    }

    private func saveState() {
        if let data = try? JSONEncoder().encode(state) { try? data.write(to: Self.stateURL, options: .atomic) }
    }
}
