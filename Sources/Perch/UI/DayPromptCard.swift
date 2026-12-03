import SwiftUI
import PerchCore

struct DayPromptCard: View {
    let kind: DayPrompts.Kind
    @Environment(PlannerStore.self) private var store
    @Environment(CalendarService.self) private var calendar
    @Environment(DayPrompts.self) private var prompts

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch kind {
            case .plan: planBody
            case .wrapUp: wrapBody
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.amber.opacity(0.3)))
    }

    @ViewBuilder private var planBody: some View {
        let plan = DayPlanner.plan(tasks: store.data.tasks, events: calendar.events, now: store.currentDate)
        header("sun.horizon", "Plan my day")
        if plan.isEmpty {
            Text(store.todayTasks().contains { !$0.isDone && $0.time == nil }
                 ? "No free half-hour left before 18:00 today." : "Nothing to schedule. Every task already has a time.")
                .font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary)
            HStack { Spacer(); SecondaryButton(title: "OK", symbol: nil) { prompts.dismiss() } }
        } else {
            ForEach(plan.prefix(5), id: \.id) { p in
                HStack(spacing: 8) {
                    Text(String(format: "%02d:%02d", p.time.hour, p.time.minute)).font(Theme.numeral(size: 12))
                        .foregroundStyle(Theme.amber)
                    Text(store.data.tasks.first { $0.id == p.id }?.title ?? "").font(.system(size: Theme.s(12)))
                        .foregroundStyle(Theme.text).lineLimit(1)
                }
            }
            if plan.count > 5 { Text("and \(plan.count - 5) more").font(.system(size: Theme.s(11))).foregroundStyle(Theme.secondary) }
            HStack {
                Text("Each gets 30 minutes and a reminder.").font(.system(size: Theme.s(10))).foregroundStyle(Theme.secondary)
                Spacer()
                SecondaryButton(title: "Not now", symbol: nil) { prompts.dismiss() }
                PrimaryButton(title: "Schedule", symbol: "checkmark") {
                    for p in plan { store.updateTask(p.id) { $0.time = p.time; if $0.day == nil || $0.day! < store.today { $0.day = store.today } } }
                    prompts.dismiss()
                }
            }
        }
    }

    @ViewBuilder private var wrapBody: some View {
        let w = DayPlanner.wrapUp(tasks: store.data.tasks, today: store.today)
        header("moon.stars", "Wrap up")
        Text(w.completed.isEmpty ? "Nothing ticked off today. Tomorrow's a fresh start."
             : "You finished \(w.completed.count) task\(w.completed.count == 1 ? "" : "s") today.")
            .font(.system(size: Theme.s(12))).foregroundStyle(Theme.text)
        if w.leftover.isEmpty {
            HStack { Spacer(); PrimaryButton(title: "Good night", symbol: nil) { prompts.dismiss() } }
        } else {
            Text("Still open: " + w.leftover.prefix(3).map(\.title).joined(separator: ", ")
                 + (w.leftover.count > 3 ? " and \(w.leftover.count - 3) more" : ""))
                .font(.system(size: Theme.s(11))).foregroundStyle(Theme.secondary).lineLimit(2)
            HStack {
                Spacer()
                SecondaryButton(title: "Keep", symbol: nil) { prompts.dismiss() }
                SecondaryButton(title: "To Inbox", symbol: nil) {
                    for t in w.leftover { store.updateTask(t.id) { $0.day = nil; $0.time = nil } }
                    prompts.dismiss()
                }
                PrimaryButton(title: "Move to tomorrow", symbol: "arrow.right") {
                    let tomorrow = store.today.adding(days: 1)
                    for t in w.leftover { store.updateTask(t.id) { $0.day = tomorrow; $0.time = nil } }
                    prompts.dismiss()
                }
            }
        }
    }

    private func header(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(Theme.amber)
            Text(title).font(.system(size: Theme.s(13), weight: .semibold)).foregroundStyle(Theme.text)
            Spacer()
            Button { prompts.dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: Theme.s(10), weight: .semibold)).foregroundStyle(Theme.secondary)
            }.buttonStyle(.plain)
        }
    }
}
