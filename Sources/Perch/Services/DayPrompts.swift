import Foundation
import PerchCore

/// Offers "Plan my day" (first open after 06:00) and "Wrap up" (first open after 17:00), once a day each.
@MainActor @Observable final class DayPrompts {
    enum Kind: Equatable { case plan, wrapUp }
    private(set) var active: Kind?
    var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "prompts.enabled"); if !enabled { active = nil } }
    }

    @ObservationIgnored private let store: PlannerStore

    init(store: PlannerStore) {
        self.store = store
        enabled = UserDefaults.standard.object(forKey: "prompts.enabled") as? Bool ?? true
    }

    func panelOpened() {
        guard enabled, active == nil else { return }
        let d = UserDefaults.standard
        let today = store.today.string
        let hour = Calendar.current.component(.hour, from: store.currentDate)
        if hour >= 17, d.string(forKey: "prompts.lastWrap") != today {
            d.set(today, forKey: "prompts.lastWrap")
            if !DayPlanner.wrapUp(tasks: store.data.tasks, today: store.today).completed.isEmpty
                || !DayPlanner.wrapUp(tasks: store.data.tasks, today: store.today).leftover.isEmpty { active = .wrapUp }
        } else if hour >= 6, hour < 17, d.string(forKey: "prompts.lastPlan") != today {
            d.set(today, forKey: "prompts.lastPlan")
            if store.todayTasks().contains(where: { !$0.isDone && $0.time == nil }) { active = .plan }
        }
    }

    func show(_ kind: Kind) { active = kind }
    func dismiss() { active = nil }
}
