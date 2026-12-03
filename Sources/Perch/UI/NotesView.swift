import SwiftUI
import PerchCore

struct NotesView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(NotchController.self) private var controller
    @ViewState private var selected: DayKey?     // nil = today (follows midnight)
    @ViewState private var toast: String?

    private var day: DayKey { selected ?? store.today }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(days, id: \.self) { d in
                        Button { selected = d == store.today ? nil : d } label: {
                            Text(label(for: d))
                                .font(.system(size: Theme.s(12), weight: d == day ? .semibold : .regular))
                                .foregroundStyle(d == day ? Theme.amber : Theme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .background(d == day ? Theme.surface : .clear, in: .rect(cornerRadius: 6))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.never)
            .frame(width: 130)

            ZStack(alignment: .bottomTrailing) {
                if controller.hasKeyboard || controller.hadKeyboardThisOpen {
                NoteTextView(
                    text: Binding(get: { store.note(for: day) }, set: { store.setNote($0, for: day) }),
                    fontSize: Theme.s(13),
                    focusToken: controller.openCount,
                    onCommandReturn: { caret in
                        guard let r = store.convertNoteLine(atUTF16Offset: caret, day: day) else { return nil }
                        showToast(day == store.today ? "→ added to Today" : "→ added to \(label(for: day))")
                        return (r.newText, r.newCaret)
                    }
                )
                .id(day)
                .padding(6)
                .background(Theme.surface, in: .rect(cornerRadius: 10))
                } else {
                    // Hover is for glancing: show the note as text; clicking in brings the editor.
                    ScrollView {
                        Text(store.note(for: day))
                            .font(.system(size: Theme.s(13))).foregroundStyle(Theme.text)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(10)
                    }
                    .scrollIndicators(.never)
                    .background(Theme.surface, in: .rect(cornerRadius: 10))
                    .contentShape(.rect)
                    .onTapGesture { controller.panel.makeKey() }
                }

                if let toast {
                    Text(toast).font(.system(size: Theme.s(11), weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.amber, in: .capsule)
                        .padding(10)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                if store.note(for: day).isEmpty {
                    Text("Write anything. ⌘↩ turns a line into a task.")
                        .font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary.opacity(0.6))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(16).allowsHitTesting(false)
                }
            }
        }
    }

    private var days: [DayKey] {
        var all = store.noteDays()
        if !all.contains(store.today) { all.insert(store.today, at: 0) }
        return all.sorted(by: >)
    }

    private func label(for d: DayKey) -> String {
        if d == store.today { return "Today" }
        if d == store.today.adding(days: -1) { return "Yesterday" }
        return d.startDate().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    private func showToast(_ s: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
}
