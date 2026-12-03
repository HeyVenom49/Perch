import SwiftUI
import PerchCore

/// The next seven days in one scrolling list, with the Inbox beside it. Drag tasks onto a day.
struct WeekView: View {
    @Environment(PlannerStore.self) private var store
    var focus: FocusState<String?>.Binding

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(TaskQueries.week(store.data.tasks, from: store.today), id: \.day) { entry in
                        DaySection(day: entry.day, tasks: entry.tasks)
                    }
                }
                .padding(.horizontal, 6)
            }
            .scrollIndicators(.never)
            .frame(maxWidth: .infinity)
            Rectangle().fill(Theme.hairline).frame(width: 1).padding(.vertical, 4)
            TaskColumn(title: "Inbox", day: nil, tasks: store.inboxTasks(), focus: focus)
                .frame(width: 200)
        }
    }
}

private struct DaySection: View {
    let day: DayKey
    let tasks: [TaskItem]
    @Environment(PlannerStore.self) private var store
    @ViewState private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack {
                Text(label.uppercased()).font(.system(size: Theme.s(10), weight: .semibold)).tracking(1.2)
                    .foregroundStyle(day == store.today ? Theme.amber : Theme.secondary)
                Spacer()
                let open = tasks.filter { !$0.isDone }.count
                if open > 0 { Text("\(open)").font(Theme.numeral(size: 10)).foregroundStyle(Theme.secondary) }
            }
            .padding(.horizontal, 8).padding(.bottom, 2)
            ForEach(tasks) { t in
                TaskRow(task: t, today: store.today).draggable(t.id.uuidString)
            }
            if tasks.isEmpty {
                Text("—").font(.system(size: Theme.s(11))).foregroundStyle(Theme.secondary.opacity(0.5))
                    .padding(.horizontal, 8).padding(.vertical, 2)
            }
        }
        .padding(.vertical, 4)
        .background(targeted ? Theme.amber.opacity(0.06) : .clear, in: .rect(cornerRadius: 8))
        .dropDestination(for: String.self) { ids, _ in
            guard let s = ids.first, let id = UUID(uuidString: s) else { return false }
            store.updateTask(id) { $0.day = day }
            return true
        } isTargeted: { targeted = $0 }
    }

    private var label: String {
        if day == store.today { return "Today" }
        if day == store.today.adding(days: 1) { return "Tomorrow" }
        return day.startDate().formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}
