import AppKit
import PerchCore

/// Turns due meetings and task reminders into alerts: chime, notch card or full-screen banner, queue.
@MainActor @Observable final class AlertCenter {
    private(set) var current: PerchAlert?
    private(set) var queue: [PerchAlert] = []

    var leadMinutes: Int {
        didSet {
            UserDefaults.standard.set(leadMinutes, forKey: "alerts.leadMinutes")
            scheduler.leadTime = TimeInterval(leadMinutes * 60)
        }
    }
    var taskReminders: Bool {
        didSet { UserDefaults.standard.set(taskReminders, forKey: "alerts.taskReminders") }
    }

    @ObservationIgnored private var scheduler: AlertScheduler
    @ObservationIgnored private let store: PlannerStore
    @ObservationIgnored private let calendar: CalendarService
    @ObservationIgnored private let controller: NotchController
    @ObservationIgnored private let banner = BannerPanel()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var openedPanel = false

    init(store: PlannerStore, calendar: CalendarService, controller: NotchController) {
        self.store = store
        self.calendar = calendar
        self.controller = controller
        let d = UserDefaults.standard
        leadMinutes = d.object(forKey: "alerts.leadMinutes") as? Int ?? 2
        taskReminders = d.object(forKey: "alerts.taskReminders") as? Bool ?? true
        scheduler = AlertScheduler(leadTime: TimeInterval((d.object(forKey: "alerts.leadMinutes") as? Int ?? 2) * 60))
        let t = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        timer = t
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        banner.onJoin = { [weak self] in self?.join() }
        banner.onDismiss = { [weak self] in self?.dismiss() }
    }

    func tick() {
        let new = scheduler.due(events: calendar.events, tasks: taskReminders ? store.data.tasks : [], now: Date())
        guard !new.isEmpty else { return }
        queue.append(contentsOf: new.filter { a in a.id != current?.id && !queue.contains { $0.id == a.id } })
        if current == nil { advance() }
    }

    private func advance() {
        guard !queue.isEmpty else {
            if openedPanel { controller.close(); openedPanel = false }
            return
        }
        let alert = queue.removeFirst()
        current = alert
        NSSound(named: "Glass")?.play()
        let screen = NotchController.screenUnderPointer() ?? NotchController.homeScreen()
        if let screen, FullScreenDetector.isFullScreenAppFrontmost(on: screen) {
            // Full screen: meetings get a small banner; task reminders only chime.
            if case .meeting = alert.kind { banner.show(alert, on: screen) }
        } else if !controller.isOpen {
            controller.open(takeFocus: false)
            openedPanel = true
        }
    }

    func dismiss() {
        banner.hide()
        current = nil
        advance()
    }

    func snooze(minutes: Int) {
        guard let current else { return }
        scheduler.snooze(current.id, until: Date().addingTimeInterval(TimeInterval(minutes * 60)))
        dismiss()
    }

    func markDone() {
        if case .task(let id) = current?.kind { store.setDone(id, true) }
        dismiss()
    }

    func join() {
        if case .meeting(_, let url?) = current?.kind { NSWorkspace.shared.open(url) }
        dismiss()
    }
}
