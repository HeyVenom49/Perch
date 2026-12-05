import SwiftUI
import PerchCore

public struct TodayActions {
    public var setWeek: (Bool) -> Void = { _ in }
    public var toggle: (UUID) -> Void = { _ in }
    public var plan: () -> Void = {}
    public var wrapUp: () -> Void = {}
    public var cardPrimary: () -> Void = {}
    public var cardSecondary: () -> Void = {}
    public var cardDismiss: () -> Void = {}
    public init() {}
}

/// Today + Inbox (Day) or the next seven days (Week). The add fields are injected by the app
/// (they hold the plain-English parser, mic and focus handling); snapshots show a quiet row.
public struct TodayView: View {
    let model: TodayModel
    let actions: TodayActions
    let addField: (_ inbox: Bool) -> AnyView
    let row: (TaskRowModel) -> AnyView
    /// Drop a dragged task (its UUID string) onto a day (nil = Inbox). Returns whether it was accepted.
    let dropTask: (UUID, DayKey?) -> Bool
    let today: DayKey?

    public init(model: TodayModel, actions: TodayActions = TodayActions(),
                addField: @escaping (Bool) -> AnyView = { inbox in AnyView(AddFieldPlaceholder(inbox: inbox)) },
                row: ((TaskRowModel) -> AnyView)? = nil, today: DayKey? = nil,
                dropTask: @escaping (UUID, DayKey?) -> Bool = { _, _ in false }) {
        self.model = model; self.actions = actions; self.addField = addField
        self.row = row ?? { m in AnyView(TaskLine(m)) }
        self.today = today; self.dropTask = dropTask
    }

    private func drop(_ ids: [String], to day: DayKey?) -> Bool {
        guard let s = ids.first, let id = UUID(uuidString: s) else { return false }
        return dropTask(id, day)
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(model.isWeek ? "This week" : "Today").ptype(.heading).foregroundStyle(Ink.primary)
                    if model.openCount > 0 { Text("\(model.openCount) left").ptype(.meta).foregroundStyle(Ink.tertiary) }
                    Spacer()
                    SegmentedText(options: ["Day", "Week"],
                                  selection: Binding(get: { model.isWeek ? "Week" : "Day" }, set: { actions.setWeek($0 == "Week") }))
                }
                .padding(.bottom, 10)
                if let card = model.card { DayCard(card: card, actions: actions).padding(.bottom, 10) }
                if !model.isWeek { addField(false).padding(.bottom, 6) }
                PScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        if model.isWeek {
                            ForEach(model.week) { day in
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(day.heading).ptype(.sectionTitle).foregroundStyle(Ink.secondary)
                                        .padding(.top, 10).padding(.bottom, 2)
                                    if day.tasks.isEmpty {
                                        Text("Nothing planned").ptype(.meta).foregroundStyle(Ink.tertiary).frame(height: 22)
                                    }
                                    ForEach(day.tasks) { row($0) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                                .taskDrop { ids in drop(ids, to: day.day) }
                            }
                        } else {
                            if model.today.isEmpty {
                                Text("Nothing left today. Add something, or enjoy it.").ptype(.body)
                                    .foregroundStyle(Ink.secondary).padding(.top, 6)
                            }
                            ForEach(model.today) { row($0) }
                        }
                    }
                }
                if !model.isWeek {
                    HStack(spacing: 16) {
                        TextButton("Plan my day", symbol: "sun.horizon", action: actions.plan)
                        TextButton("Wrap up", symbol: "moon", action: actions.wrapUp)
                    }
                    .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .contentShape(.rect)
            .taskDrop { ids in
                guard !model.isWeek else { return false }
                return drop(ids, to: today)
            }

            Spacer().frame(width: 16)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Inbox").ptype(.heading).foregroundStyle(Ink.primary)
                    if !model.inbox.isEmpty { Text("\(model.inbox.count)").ptype(.meta).foregroundStyle(Ink.tertiary) }
                }
                .padding(.bottom, 10)
                addField(true).padding(.bottom, 6)
                PScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        if model.inbox.isEmpty {
                            Text("Things without a day land here.").ptype(.meta).foregroundStyle(Ink.tertiary).padding(.top, 6)
                        }
                        ForEach(model.inbox) { row($0) }
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .frame(width: 210, alignment: .topLeading)
            .glass()
            .contentShape(.rect)
            .taskDrop { ids in drop(ids, to: nil) }
        }
    }
}

public struct AddFieldPlaceholder: View {
    let inbox: Bool
    public init(inbox: Bool) { self.inbox = inbox }
    public var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").font(.system(size: 12, weight: .medium)).frame(width: 15)
            Text(inbox ? "Add" : "Add task, like “call mom tomorrow at 5pm”").ptype(.body).lineLimit(1)
            Spacer(minLength: 4)
            if !inbox { Image(systemName: "mic").font(.system(size: 12)) }
        }
        .foregroundStyle(Ink.tertiary)
        .padding(.horizontal, 10).frame(height: 32)
        .background(Ink.fill, in: .rect(cornerRadius: 9, style: .continuous))
    }
}

struct DayCard: View {
    let card: DayCardModel
    let actions: TodayActions
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(card.kind == .plan ? "Plan my day" : "Wrap up").ptype(.itemTitle).foregroundStyle(Ink.primary)
                Spacer()
                Button(action: actions.cardDismiss) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.tertiary)
                }.buttonStyle(.plain).accessibilityLabel("Close")
            }
            Text(card.message).ptype(.meta).foregroundStyle(Ink.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(card.lines.prefix(4).enumerated()), id: \.offset) { _, l in
                Text(l).ptype(.meta).monospacedDigit().foregroundStyle(Ink.primary).lineLimit(1)
            }
            if card.lines.count > 4 {
                Text("and \(card.lines.count - 4) more").ptype(.meta).foregroundStyle(Ink.tertiary)
            }
            HStack(spacing: 8) {
                Spacer()
                if card.kind == .plan {
                    PillButton("Not now", action: actions.cardDismiss)
                    if !card.lines.isEmpty { PillButton("Schedule", style: .prominent, action: actions.cardPrimary) }
                } else {
                    PillButton("To Inbox", action: actions.cardSecondary)
                    PillButton("Move to tomorrow", style: .prominent, action: actions.cardPrimary)
                }
            }
            .padding(.top, 2)
        }
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Ink.hairline).frame(height: 1) }
    }
}

/// Dropping a dragged task (its UUID string). Left out of snapshots, which can't draw drop targets.
struct TaskDrop: ViewModifier {
    let perform: ([String]) -> Bool
    @Environment(\.perchSnapshotMode) private var snapshot
    func body(content: Content) -> some View {
        if snapshot { content } else { content.dropDestination(for: String.self) { ids, _ in perform(ids) } }
    }
}

extension View {
    func taskDrop(_ perform: @escaping ([String]) -> Bool) -> some View { modifier(TaskDrop(perform: perform)) }
}
