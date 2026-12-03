import SwiftUI

enum PanelTab: String, CaseIterable, Identifiable {
    case today, notes, focus, calendar, clips, music, insights, shelf
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .today: "checklist"
        case .notes: "note.text"
        case .focus: "timer"
        case .calendar: "calendar"
        case .clips: "paperclip"
        case .music: "music.note"
        case .insights: "chart.bar"
        case .shelf: "tray.full"
        }
    }
    var title: String {
        switch self {
        case .today: "Tasks"
        case .notes: "Notes"
        case .focus: "Focus"
        case .calendar: "Calendar"
        case .clips: "Clips"
        case .music: "Music"
        case .insights: "Insights"
        case .shelf: "Shelf"
        }
    }
    var index: Int { Self.allCases.firstIndex(of: self)! }
    static let defaultsKey = "panel.lastTab"
}

struct TabBar: View {
    @Binding var selection: PanelTab
    var body: some View {
        HStack(spacing: 4) {
            ForEach(PanelTab.allCases) { tab in
                Button { selection = tab } label: {
                    Image(systemName: tab.symbol)
                        .font(.system(size: Theme.s(13), weight: .medium))
                        .frame(width: 30, height: 24)
                        .foregroundStyle(selection == tab ? Theme.amber : Theme.secondary)
                        .background(selection == tab ? Theme.surface : .clear, in: .rect(cornerRadius: 7))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(tab.index + 1)")), modifiers: .command)
                .help("\(tab.title)  ⌘\(tab.index + 1)")
            }
        }
    }
}
