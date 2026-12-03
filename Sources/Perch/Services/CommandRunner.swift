import AppKit
import PerchCore

/// Runs perch:// commands from Shortcuts, Siri (via Shortcuts), scripts or links.
@MainActor final class CommandRunner {
    private let store: PlannerStore
    private let focus: FocusEngine
    private let controller: NotchController
    private let calendar: CalendarService
    /// Recent perch://add times, to stop a runaway page or script flooding the task list.
    private var recentAdds: [Date] = []
    static let maxAddsPerMinute = 20

    init(store: PlannerStore, focus: FocusEngine, controller: NotchController, calendar: CalendarService) {
        self.store = store
        self.focus = focus
        self.controller = controller
        self.calendar = calendar
        _ = FocusReturn.shared
    }

    func handle(_ url: URL) {
        // If you were typing in Perch itself, keep focus there afterwards.
        let perchHadFocus = controller.panel.isKeyWindow
            || NSApp.windows.contains { $0.isKeyWindow && $0.styleMask.contains(.titled) }
        guard let command = PerchCommand.parse(url) else {
            NSLog("Perch: ignored URL \(url.absoluteString)")
            return
        }
        switch command {
        case .add(let text, let inbox):
            let now = Date()
            recentAdds = recentAdds.filter { now.timeIntervalSince($0) < 60 }
            guard recentAdds.count < Self.maxAddsPerMinute else {
                NSLog("Perch: ignored perch://add (more than \(Self.maxAddsPerMinute) a minute)")
                return
            }
            recentAdds.append(now)
            let parsed = TaskPhraseParser.parse(text, now: store.currentDate)
            guard !parsed.title.isEmpty else { return }
            let day = parsed.day ?? (inbox ? nil : store.today)
            if store.addTask(title: parsed.title, day: day, time: parsed.time) != nil { NSSound(named: "Pop")?.play() }
        case .focusStart(let minutes):
            focus.start(minutes.map { FocusTimer.countdown(minutes: $0) } ?? .stopwatch())
        case .focusStop:
            focus.stop()
        case .open(let tab):
            let panelTab: PanelTab? = switch tab {
            case "tasks": .today
            case let t?: PanelTab(rawValue: t)
            case nil: nil
            }
            if let panelTab { UserDefaults.standard.set(panelTab.rawValue, forKey: PanelTab.defaultsKey) }
            controller.open()
            return   // opening is the point: keep Perch in front
        case .today:
            Task {
                // Launched by this link? Load the calendar first so events are included.
                if calendar.events.isEmpty, calendar.access == .granted || !calendar.icsURLs.isEmpty {
                    await calendar.refresh()
                }
                let text = TodaySummary.text(tasks: store.data.tasks, events: calendar.events, now: store.currentDate)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                NSSound(named: "Pop")?.play()
                if !perchHadFocus { FocusReturn.shared.handBack() }
            }
            return
        }
        // Handling a link may have activated Perch; hand focus straight back to the previous app.
        // (Not NSApp.hide: that would hide the notch panel too.)
        if !perchHadFocus { FocusReturn.shared.handBack() }
    }
}
