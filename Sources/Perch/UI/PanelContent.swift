import SwiftUI
import PerchCore

/// The open panel: tab bar + date, error banner, and the selected tab.
struct PanelContent: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AlertCenter.self) private var alerts
    @AppStorage(PanelTab.defaultsKey) private var tab: PanelTab = .today

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TabBar(selection: $tab)
                Spacer()
                Text(store.currentDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.system(size: Theme.s(12), weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    .id(store.dayToken)
            }
            if let alert = alerts.current {
                AlertCard(alert: alert).transition(.move(edge: .top).combined(with: .opacity))
            }
            if let error = store.lastError {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber)
                    Text(error).font(.system(size: Theme.s(11))).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Dismiss") { store.dismissError() }.buttonStyle(.plain).font(.system(size: Theme.s(11), weight: .semibold))
                        .foregroundStyle(Theme.amber)
                }
                .padding(8)
                .background(Theme.amber.opacity(0.1), in: .rect(cornerRadius: 8))
            }
            Group {
                switch tab {
                case .today: TasksView()
                case .notes: NotesView()
                case .focus: FocusView()
                case .calendar: CalendarView()
                case .clips: ClipsView()
                case .music: MusicView()
                case .insights: InsightsView()
                case .shelf: ShelfView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
