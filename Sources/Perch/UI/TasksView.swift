import SwiftUI
import PerchCore

/// Today on the left, Inbox on the right.
struct TasksView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(NotchController.self) private var controller
    @FocusState private var focusedColumn: String?

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            TaskColumn(title: "Today", day: store.today, tasks: store.todayTasks(), focus: $focusedColumn)
                .frame(maxWidth: .infinity)
            Rectangle().fill(Theme.hairline).frame(width: 1).padding(.vertical, 4)
            TaskColumn(title: "Inbox", day: nil, tasks: store.inboxTasks(), focus: $focusedColumn)
                .frame(width: 220)
        }
        .onAppear { focusedColumn = "Today" }
        .onChange(of: controller.openCount) { focusedColumn = "Today" }
    }
}

struct TaskColumn: View {
    let title: String
    let day: DayKey?
    let tasks: [TaskItem]
    var focus: FocusState<String?>.Binding
    @Environment(PlannerStore.self) private var store
    @ViewState private var draft = ""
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

            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: Theme.s(11), weight: .semibold)).foregroundStyle(Theme.amber)
                TextField("Add task…", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: Theme.s(13)))
                    .foregroundStyle(Theme.text)
                    .focused(focus, equals: title)
                    .onSubmit {
                        if store.addTask(title: draft, day: day) != nil { draft = "" }
                    }
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Theme.surface, in: .rect(cornerRadius: 9))
            .padding(.horizontal, 6)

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
