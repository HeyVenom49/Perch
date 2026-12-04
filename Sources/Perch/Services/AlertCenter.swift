import AppKit
import PerchCore

/// Turns due meetings and task reminders into alerts: chime, notch card or full-screen banner, queue.
@MainActor @Observable final class AlertCenter {
    private var alertQueue = AlertQueue()
    var current: PerchAlert? { alertQueue.current }
    /// The meeting whose alert is on screen; its countdown ears step aside while the card shows.
    var currentMeetingEventID: String? {
        if case .meeting(let id, _) = current?.kind { id } else { nil }
    }
    /// Runs after every tick (about every 10 s) and whenever the current alert changes: the countdown follows it.
    @ObservationIgnored var onChange: () -> Void = {}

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
    @ObservationIgnored private var openCountWhenOpened = 0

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
        watchPanel()
        banner.onJoin = { [weak self] in self?.join() }
        banner.onDismiss = { [weak self] in self?.dismiss() }
    }

    func tick() {
        let now = Date()
        let new = scheduler.due(events: calendar.events, tasks: taskReminders ? store.data.tasks : [], now: now)
        if alertQueue.receive(new, now: now) {
            present()
        } else if alertQueue.expire(now: now) {
            banner.hide()
            current == nil ? closeIfWeOpened() : present()
        }
        onChange()
    }

    /// Shows the current alert: chime, then notch card, or a banner over a full-screen app.
    private func present() {
        guard let alert = current else { return }
        NSSound(named: "Glass")?.play()
        banner.hide()
        let screen = NotchController.screenUnderPointer() ?? NotchController.homeScreen()
        if let screen, FullScreenDetector.isFullScreenAppFrontmost(on: screen) {
            // Full screen: meetings get a small banner; task reminders only chime (and expire on their own).
            if case .meeting = alert.kind { banner.show(alert, on: screen) }
        } else if !controller.isOpen {
            controller.open(takeFocus: false)
            openedPanel = true
            openCountWhenOpened = controller.openCount
        } else {
            controller.holdOpen()   // open by hover: don't let it close on leave while the alert is showing
        }
    }

    /// Closes the panel only if the alert opened it and you haven't since opened it yourself or clicked into it.
    private func closeIfWeOpened() {
        defer { openedPanel = false }
        // Clicking the card's own buttons makes the panel key, so "took over" is judged by a fresh
        // click-on-notch / ⌥N open (openCount), not by key status.
        guard openedPanel, controller.openCount == openCountWhenOpened else { return }
        controller.close()
    }

    private func watchPanel() {
        withObservationTracking { _ = controller.isOpen } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    // The card in the panel takes over, but only when the panel can actually be seen.
                    if self.controller.isOpen, let screen = NotchController.screenUnderPointer() ?? NotchController.homeScreen(),
                       !FullScreenDetector.isFullScreenAppFrontmost(on: screen) { self.banner.hide() }
                    self.watchPanel()
                }
            }
        }
    }

    func dismiss() {
        banner.hide()
        if alertQueue.dismiss(now: Date()) != nil { present() } else { closeIfWeOpened() }
        onChange()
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
