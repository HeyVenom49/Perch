import SwiftUI

enum PanelTab: String, CaseIterable, Identifiable {
    case today, notes, focus
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .today: "checklist"
        case .notes: "note.text"
        case .focus: "timer"
        }
    }
    var title: String {
        switch self {
        case .today: "Tasks"
        case .notes: "Notes"
        case .focus: "Focus"
        }
    }
    static let defaultsKey = "panel.lastTab"
}

struct TabBar: View {
    @Binding var selection: PanelTab
    var body: some View {
        HStack(spacing: 4) {
            ForEach(PanelTab.allCases) { tab in
                Button { selection = tab } label: {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 30, height: 24)
                        .foregroundStyle(selection == tab ? Theme.amber : Theme.secondary)
                        .background(selection == tab ? Theme.surface : .clear, in: .rect(cornerRadius: 7))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(tab.title)
            }
        }
    }
}
