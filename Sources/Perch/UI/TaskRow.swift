import SwiftUI
import AppKit
import PerchCore

struct TaskRow: View {
    let task: TaskItem
    let today: DayKey
    @Environment(PlannerStore.self) private var store
    @ViewState private var editing = false
    @ViewState private var editText = ""
    @ViewState private var hovering = false
    @ViewState private var showTime = false
    @ViewState private var showLink = false
    @ViewState private var timeValue = Date()
    @ViewState private var linkText = ""
    @FocusState private var editFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Button { store.setDone(task.id, !task.isDone) } label: {
                ZStack {
                    Circle().strokeBorder(task.isDone ? Theme.amber : Theme.secondary.opacity(0.7), lineWidth: 1.3)
                    if task.isDone {
                        Circle().fill(Theme.amber).padding(3)
                    }
                }
                .frame(width: 15, height: 15)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if editing {
                TextField("", text: $editText)
                    .textFieldStyle(.plain)
                    .font(.system(size: Theme.s(13)))
                    .focused($editFocused)
                    .onSubmit(commitEdit)
                    .onExitCommand { editing = false }
                    .onAppear { editFocused = true }
            } else {
                Text(task.title)
                    .font(.system(size: Theme.s(13)))
                    .strikethrough(task.isDone, color: Theme.secondary)
                    .foregroundStyle(task.isDone ? Theme.secondary : Theme.text)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture(count: 2) { editText = task.title; editing = true }
            }

            if TaskQueries.isCarriedOver(task, today: today) {
                Text("↩ carried").font(.system(size: Theme.s(9), weight: .semibold))
                    .foregroundStyle(Theme.amber)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Theme.amber.opacity(0.12), in: .capsule)
            }
            if let time = task.time {
                Text(String(format: "%02d:%02d", time.hour, time.minute))
                    .font(Theme.numeral(size: 11)).foregroundStyle(Theme.secondary)
            }
            if !task.attachments.isEmpty || hovering {
                attachmentMenu
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(hovering ? Theme.surface : .clear, in: .rect(cornerRadius: 7))
        .opacity(task.isDone ? 0.65 : 1)
        .onHover { hovering = $0 }
        .contextMenu { contextItems }
        .popover(isPresented: $showTime, arrowEdge: .bottom) { timePopover }
        .popover(isPresented: $showLink, arrowEdge: .bottom) { linkPopover }
    }

    private func commitEdit() {
        if TaskQueries.normalizedTitle(editText) != nil {
            store.updateTask(task.id) { $0.title = editText }
        }
        editing = false
    }

    // MARK: Attachments

    private var attachmentMenu: some View {
        Menu {
            ForEach(task.attachments) { a in
                Button { open(a) } label: {
                    Label(a.title, systemImage: a.kind == .link ? "link" : "doc")
                }
            }
            if !task.attachments.isEmpty { Divider() }
            Button("Add link…") { linkText = ""; showLink = true }
            Button("Add file…", action: addFile)
            if !task.attachments.isEmpty {
                Menu("Remove") {
                    ForEach(task.attachments) { a in
                        Button(a.title) { store.updateTask(task.id) { $0.attachments.removeAll { $0.id == a.id } } }
                    }
                }
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: "paperclip")
                if !task.attachments.isEmpty { Text("\(task.attachments.count)").font(Theme.numeral(size: 10)) }
            }
            .font(.system(size: Theme.s(11)))
            .foregroundStyle(task.attachments.isEmpty ? Theme.secondary : Theme.amber)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func open(_ a: Attachment) {
        var url = a.url
        if a.kind == .file, let data = a.bookmark {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: data, options: [], bookmarkDataIsStale: &stale) {
                url = resolved
            }
        }
        NSWorkspace.shared.open(url)
    }

    private func addFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        NSApp.activate()
        let id = task.id
        panel.begin { response in
            defer { MainActor.assumeIsolated { FocusReturn.shared.handBack() } }
            guard response == .OK, let url = panel.url else { return }
            let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            MainActor.assumeIsolated {
                store.updateTask(id) {
                    $0.attachments.append(Attachment(kind: .file, url: url, title: url.lastPathComponent, bookmark: bookmark))
                }
            }
        }
    }

    private var linkPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add link").font(.headline)
            TextField("https://…", text: $linkText)
                .textFieldStyle(.roundedBorder).frame(width: 260)
                .onSubmit(saveLink)
            HStack { Spacer(); Button("Cancel") { showLink = false }; Button("Add", action: saveLink).keyboardShortcut(.defaultAction) }
        }
        .padding(14)
    }

    private func saveLink() {
        var s = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { showLink = false; return }
        if !s.contains("://") { s = "https://" + s }
        if let url = URL(string: s), url.host() != nil {
            store.updateTask(task.id) {
                $0.attachments.append(Attachment(kind: .link, url: url, title: url.host() ?? s))
            }
        }
        showLink = false
    }

    // MARK: Time & moves

    private var timePopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            DatePicker("Time", selection: $timeValue, displayedComponents: .hourAndMinute)
                .datePickerStyle(.field)
            HStack {
                if task.time != nil {
                    Button("Clear") { store.updateTask(task.id) { $0.time = nil }; showTime = false }
                }
                Spacer()
                Button("Set") {
                    let c = Calendar.current.dateComponents([.hour, .minute], from: timeValue)
                    store.updateTask(task.id) {
                        $0.time = TimeOfDay(hour: c.hour ?? 9, minute: c.minute ?? 0)
                        if $0.day == nil { $0.day = today }
                    }
                    showTime = false
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14).frame(width: 220)
    }

    @ViewBuilder private var contextItems: some View {
        Button("Edit") { editText = task.title; editing = true }
        Button(task.isDone ? "Mark not done" : "Mark done") { store.setDone(task.id, !task.isDone) }
        Divider()
        Button("Move to Today") { store.updateTask(task.id) { $0.day = today } }
        Button("Move to Tomorrow") { store.updateTask(task.id) { $0.day = today.adding(days: 1) } }
        Button("Move to Inbox") { store.updateTask(task.id) { $0.day = nil; $0.time = nil } }
        Button("Set time…") {
            let base = Calendar.current.startOfDay(for: Date())
            timeValue = task.time.map { Calendar.current.date(bySettingHour: $0.hour, minute: $0.minute, second: 0, of: base)! }
                ?? Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: base)!
            showTime = true
        }
        Divider()
        Button("Delete", role: .destructive) { store.deleteTask(task.id) }
    }
}
