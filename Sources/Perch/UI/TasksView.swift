import SwiftUI
import PerchCore

/// Today on the left, Inbox on the right.
struct TasksView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(NotchController.self) private var controller
    @Environment(DayPrompts.self) private var prompts
    @AppStorage("tasks.mode") private var mode = "day"
    @FocusState private var focusedColumn: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Picker("", selection: $mode) {
                    Text("Day").tag("day")
                    Text("Week").tag("week")
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(width: 110)
                Spacer()
                Button { prompts.show(.plan) } label: {
                    Label("Plan my day", systemImage: "sun.horizon").font(.system(size: Theme.s(11), weight: .medium))
                }.buttonStyle(.plain).foregroundStyle(Theme.secondary)
                Button { prompts.show(.wrapUp) } label: {
                    Label("Wrap up", systemImage: "moon.stars").font(.system(size: Theme.s(11), weight: .medium))
                }.buttonStyle(.plain).foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 6)
            if let kind = prompts.active {
                DayPromptCard(kind: kind).padding(.horizontal, 6)
            }
            if mode == "week" {
                WeekView(focus: $focusedColumn)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    TaskColumn(title: "Today", day: store.today, tasks: store.todayTasks(), focus: $focusedColumn)
                        .frame(maxWidth: .infinity)
                    Rectangle().fill(Theme.hairline).frame(width: 1).padding(.vertical, 4)
                    TaskColumn(title: "Inbox", day: nil, tasks: store.inboxTasks(), focus: $focusedColumn)
                        .frame(width: 220)
                }
            }
        }
        // Only put the cursor in a field when the panel has the keyboard (click / ⌥N), never on hover.
        .onAppear { if controller.panel.isKeyWindow { focusedColumn = mode == "week" ? "Inbox" : "Today" }; prompts.panelOpened() }
        .onChange(of: controller.openCount) { focusedColumn = mode == "week" ? "Inbox" : "Today"; prompts.panelOpened() }
    }
}

struct TaskColumn: View {
    let title: String
    let day: DayKey?
    let tasks: [TaskItem]
    var focus: FocusState<String?>.Binding
    @Environment(PlannerStore.self) private var store
    @ViewState private var dropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: Theme.s(10), weight: .semibold)).tracking(1.2)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                let open = tasks.filter { !$0.isDone }.count
                if open > 0 { Text("\(open)").font(Theme.numeral(size: 10)).foregroundStyle(Theme.secondary) }
            }
            .padding(.horizontal, 12)

            AddTaskField(columnDay: day, focusKey: title, focus: focus)

            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(tasks) { task in
                        TaskRow(task: task, today: store.today)
                            .draggable(task.id.uuidString)
                            .dropDestination(for: String.self) { ids, _ in
                                drop(ids, before: task.id)
                            }
                    }
                    if tasks.isEmpty {
                        Text(day == nil ? "Nothing waiting." : "Nothing planned. Enjoy it.")
                            .font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary.opacity(0.7))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).padding(.top, 8)
                    }
                    Color.clear.frame(height: 40)
                        .dropDestination(for: String.self) { ids, _ in drop(ids, before: nil) }
                }
                .padding(.horizontal, 6)
            }
            .scrollIndicators(.never)
        }
        .background(dropTargeted ? Theme.amber.opacity(0.05) : .clear, in: .rect(cornerRadius: 10))
        .dropDestination(for: String.self) { ids, _ in drop(ids, before: nil) } isTargeted: { dropTargeted = $0 }
    }

    /// Drop moves a task into this column (Today ⇄ Inbox) and positions it.
    private func drop(_ ids: [String], before: UUID?) -> Bool {
        guard let s = ids.first, let id = UUID(uuidString: s) else { return false }
        store.updateTask(id) { t in
            if t.day != day && !(day != nil && t.day.map { $0 <= day! } == true) { t.day = day }
        }
        store.move(id, before: before)
        return true
    }
}
