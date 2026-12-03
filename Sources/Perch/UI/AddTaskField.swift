import SwiftUI
import PerchCore

/// "Add task…" with plain-English dates ("call mom tomorrow at 5pm") and a mic button.
struct AddTaskField: View {
    let columnDay: DayKey?
    let focusKey: String
    var focus: FocusState<String?>.Binding
    @Environment(PlannerStore.self) private var store
    @Environment(NotchController.self) private var controller
    @Environment(Dictation.self) private var dictation
    @ViewState private var draft = ""
    @ViewState private var dictating = false

    var body: some View {
        let parsed = TaskPhraseParser.parse(draft, now: store.currentDate)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: Theme.s(11), weight: .semibold)).foregroundStyle(Theme.amber)
                TextField(dictating && dictation.isListening ? "Listening…" : "Add task…", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: Theme.s(13)))
                    .foregroundStyle(Theme.text)
                    .focused(focus, equals: focusKey)
                    .onSubmit(submit)
                Button {
                    dictating = true
                    dictation.toggle { text in draft = text }
                } label: {
                    Image(systemName: dictating && dictation.isListening ? "mic.fill" : "mic")
                        .font(.system(size: Theme.s(11), weight: .semibold))
                        .foregroundStyle(dictating && dictation.isListening ? Theme.amber : Theme.secondary)
                        .symbolEffect(.pulse, isActive: dictating && dictation.isListening)
                        .frame(width: 18, height: 18).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Add by voice (on this Mac only)")
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Theme.surface, in: .rect(cornerRadius: 9))

            if parsed.day != nil || parsed.time != nil, !parsed.title.isEmpty {
                Text(preview(parsed))
                    .font(.system(size: Theme.s(10), weight: .semibold)).foregroundStyle(Theme.amber)
                    .padding(.horizontal, 12)
            } else if dictating, let err = dictation.error {
                Text(err).font(.system(size: Theme.s(10))).foregroundStyle(Theme.amber).padding(.horizontal, 12)
            }
        }
        .padding(.horizontal, 6)
        .onChange(of: controller.isOpen) { _, open in if !open { dictation.stop() } }
        .onChange(of: dictation.isListening) { _, listening in if !listening { dictating = dictation.error != nil && dictating } }
    }

    private func submit() {
        let parsed = TaskPhraseParser.parse(draft, now: store.currentDate)
        if dictation.isListening { dictation.stop() }
        guard !parsed.title.isEmpty else { return }
        let day = parsed.day ?? columnDay
        if store.addTask(title: parsed.title, day: day, time: parsed.time) != nil { draft = "" }
    }

    private func preview(_ p: ParsedTask) -> String {
        var parts: [String] = []
        if let d = p.day {
            parts.append(d == store.today ? "Today" : d == store.today.adding(days: 1) ? "Tomorrow"
                         : d.startDate().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
        }
        if let t = p.time { parts.append(String(format: "%02d:%02d", t.hour, t.minute)) }
        return "→ " + parts.joined(separator: " · ")
    }
}
