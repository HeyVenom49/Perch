import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PerchCore
import PerchUI

// MARK: Add task field

/// "Add task…" with plain-English dates and a mic, styled from the design kit.
struct AddTaskField: View {
    let columnDay: DayKey?
    let inbox: Bool
    @Environment(PlannerStore.self) private var store
    @Environment(NotchController.self) private var controller
    @Environment(Dictation.self) private var dictation
    @Environment(\.perchTextScale) private var scale
    @ViewState private var draft = ""
    @ViewState private var dictating = false
    @FocusState private var focused: Bool

    var body: some View {
        let parsed = TaskPhraseParser.parse(draft, now: store.currentDate)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 12, weight: .medium)).frame(width: 15).foregroundStyle(Ink.tertiary)
                TextField("", text: $draft, prompt: Text(placeholder).foregroundStyle(Ink.tertiary))
                    .textFieldStyle(.plain)
                    .font(PType.body.font(scale))
                    .foregroundStyle(Ink.primary)
                    .focused($focused)
                    .onSubmit(submit)
                if !inbox {
                    Button {
                        dictating = true
                        dictation.toggle { text in draft = text }
                    } label: {
                        Image(systemName: listening ? "mic.fill" : "mic").font(.system(size: 12))
                            .foregroundStyle(listening ? Ink.live : Ink.tertiary)
                            .symbolEffect(.pulse, isActive: listening)
                            .frame(width: 18, height: 18).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help("Add by voice (on this Mac only)")
                }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(Ink.fill, in: .rect(cornerRadius: 9, style: .continuous))

            if parsed.day != nil || parsed.time != nil, !parsed.title.isEmpty {
                Text(preview(parsed)).ptype(.meta).foregroundStyle(Ink.secondary).padding(.leading, 35)
            } else if dictating, let err = dictation.error {
                Text(err).ptype(.meta).foregroundStyle(Ink.secondary).padding(.leading, 35)
            }
        }
        // Arriving at Today with the keyboard (⌘2, "Add task" on Home, ⌥N): the cursor goes here.
        .onAppear {
            guard !inbox, controller.panel.isKeyWindow else { return }
            DispatchQueue.main.async { focused = true }
        }
        .onChange(of: controller.openCount) { if !inbox && controller.panel.isKeyWindow { focused = true } }
        .onChange(of: controller.isOpen) { _, open in if !open { dictation.stop() } }
        .onChange(of: dictation.isListening) { _, listening in if !listening { dictating = dictation.error != nil && dictating } }
    }

    private var listening: Bool { dictating && dictation.isListening }
    private var placeholder: String {
        listening ? "Listening…" : (inbox ? "Add" : "Add task, like “call mom tomorrow at 5pm”")
    }

    private func submit() {
        let parsed = TaskPhraseParser.parse(draft, now: store.currentDate)
        if dictation.isListening { dictation.stop() }
        guard !parsed.title.isEmpty else { return }
        if store.addTask(title: parsed.title, day: parsed.day ?? columnDay, time: parsed.time) != nil { draft = "" }
    }

    private func preview(_ p: ParsedTask) -> String {
        var parts: [String] = []
        if let d = p.day { parts.append(Format.dayHeading(d, today: store.today)) }
        if let t = p.time { parts.append(String(format: "%02d:%02d", t.hour, t.minute)) }
        return parts.joined(separator: ", ")
    }
}

// MARK: Task row

/// An interactive task row: toggle, double-click to edit, time, attachments, drag, right-click actions.
struct TaskRowView: View {
    let task: TaskItem
    let today: DayKey
    @Environment(PlannerStore.self) private var store
    @Environment(NotchController.self) private var controller
    @Environment(\.perchTextScale) private var scale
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
            Button {
                if !task.isDone { Feel.tap() }
                withAnimation(.easeOut(duration: 0.2)) { store.setDone(task.id, !task.isDone) }
            } label: { CheckCircle(done: task.isDone) }.buttonStyle(.plain)
            if editing {
                TextField("", text: $editText)
                    .textFieldStyle(.plain).font(PType.body.font(scale)).foregroundStyle(Ink.primary)
                    .focused($editFocused)
                    .onSubmit(commitEdit)
                    .onExitCommand { editing = false }
                    .onAppear { editFocused = true }
            } else {
                Text(task.title).ptype(.body)
                    .foregroundStyle(task.isDone ? Ink.tertiary : Ink.primary)
                    .strikethrough(task.isDone, color: Ink.tertiary)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture(count: 2) { editText = task.title; editing = true }
            }
            if TaskQueries.isCarriedOver(task, today: today) {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Ink.tertiary).help("Carried over from an earlier day")
            }
            if !task.attachments.isEmpty || hovering { attachmentMenu }
            if let time = task.time {
                Text(String(format: "%02d:%02d", time.hour, time.minute)).ptype(.meta).monospacedDigit().foregroundStyle(Ink.secondary)
            }
        }
        .frame(height: 26)
        .padding(.horizontal, 6)
        .background(hovering ? Ink.highlight : .clear, in: .rect(cornerRadius: 7))
        .padding(.horizontal, -6)
        .onHover { hovering = $0 }
        .contextMenu { contextItems }
        .popover(isPresented: $showTime, arrowEdge: .bottom) { timePopover }
        .popover(isPresented: $showLink, arrowEdge: .bottom) { linkPopover }
        .draggable(task.id.uuidString)
        // While renaming, Esc cancels the rename instead of leaving the screen.
        .onChange(of: editing) { _, now in controller.escCapture += now ? 1 : -1 }
        .onDisappear { if editing { controller.escCapture -= 1 } }
        .dropDestination(for: String.self) { ids, _ in
            guard let s = ids.first, let id = UUID(uuidString: s), id != task.id else { return false }
            store.updateTask(id) { $0.day = task.day }   // dropping onto a row joins its day
            store.move(id, before: task.id)
            return true
        }
    }

    private func commitEdit() {
        if TaskQueries.normalizedTitle(editText) != nil { store.updateTask(task.id) { $0.title = editText } }
        editing = false
    }

    private var attachmentMenu: some View {
        Menu {
            ForEach(task.attachments) { a in
                Button { open(a) } label: { Label(a.title, systemImage: a.kind == .link ? "link" : "doc") }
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
                if !task.attachments.isEmpty { Text("\(task.attachments.count)").monospacedDigit() }
            }
            .font(.system(size: 11)).foregroundStyle(task.attachments.isEmpty ? Ink.tertiary : Ink.secondary)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help("Attachments")
    }

    private func open(_ a: Attachment) {
        var url = a.url
        if a.kind == .file, let data = a.bookmark {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: data, options: [], bookmarkDataIsStale: &stale) { url = resolved }
        }
        NSWorkspace.shared.open(url)
    }

    private func addFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = true; panel.allowsMultipleSelection = false
        NSApp.activate()
        let id = task.id
        panel.begin { response in
            defer { MainActor.assumeIsolated { FocusReturn.shared.handBack() } }
            guard response == .OK, let url = panel.url else { return }
            let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            MainActor.assumeIsolated {
                store.updateTask(id) { $0.attachments.append(Attachment(kind: .file, url: url, title: url.lastPathComponent, bookmark: bookmark)) }
            }
        }
    }

    private var linkPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add link").font(.headline)
            TextField("https://…", text: $linkText).textFieldStyle(.roundedBorder).frame(width: 260).onSubmit(saveLink)
            HStack { Spacer(); Button("Cancel") { showLink = false }; Button("Add", action: saveLink).keyboardShortcut(.defaultAction) }
        }
        .padding(14)
    }

    private func saveLink() {
        var s = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { showLink = false; return }
        if !s.contains("://") { s = "https://" + s }
        if let url = URL(string: s), url.host() != nil {
            store.updateTask(task.id) { $0.attachments.append(Attachment(kind: .link, url: url, title: url.host() ?? s)) }
        }
        showLink = false
    }

    private var timePopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            DatePicker("Time", selection: $timeValue, displayedComponents: .hourAndMinute).datePickerStyle(.field)
            HStack {
                if task.time != nil { Button("Clear") { store.updateTask(task.id) { $0.time = nil }; showTime = false } }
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

// MARK: Clip actions

/// Click to copy, drag out, right-click to attach / make a task / remove.
struct ClipItem: View {
    let clip: Clip
    let content: AnyView
    let flash: (String) -> Void
    @Environment(ClipWatcher.self) private var clips
    @Environment(PlannerStore.self) private var store

    var body: some View {
        content
            .contentShape(.rect)
            .onTapGesture { clips.copy(clip); flash("Copied") }
            .onDrag { provider() }
            .contextMenu { menu }
    }

    private func provider() -> NSItemProvider {
        switch clip.content {
        case .text(let s): return NSItemProvider(object: s as NSString)
        case .link(let u): return NSItemProvider(object: u as NSURL)
        case .image(let d):
            let p = NSItemProvider()
            // @Sendable: the drag system calls this off the main thread.
            p.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { @Sendable done in
                done(d, nil); return nil
            }
            return p
        case .file(let u): return NSItemProvider(contentsOf: u) ?? NSItemProvider(object: u as NSURL)
        }
    }

    @ViewBuilder private var menu: some View {
        Button("Copy") { clips.copy(clip); flash("Copied") }
        if attachment() != nil {
            Menu("Attach to task") {
                let open = store.todayTasks().filter { !$0.isDone } + store.inboxTasks()
                if open.isEmpty { Text("No open tasks") }
                ForEach(open) { t in
                    Button(t.title) {
                        if let a = attachment() { store.updateTask(t.id) { $0.attachments.append(a) }; flash("Attached") }
                    }
                }
            }
        }
        if let title = taskTitle() {
            Button("Make task") {
                if let t = store.addTask(title: title, day: store.today) {
                    if case .link = clip.content, let a = attachment() { store.updateTask(t.id) { $0.attachments.append(a) } }
                    flash("Added to Today")
                }
            }
        }
        Divider()
        Button("Remove", role: .destructive) { clips.remove(clip.id) }
    }

    private func taskTitle() -> String? {
        switch clip.content {
        case .text(let s): return TaskQueries.normalizedTitle(String(s.prefix(200)))
        case .link(let u): return u.host().map { "Read \($0)\(u.path.count > 1 ? u.path : "")" }
        default: return nil
        }
    }

    /// Links and files attach directly; images are saved into Perch's attachments folder first.
    private func attachment() -> Attachment? {
        switch clip.content {
        case .link(let u): return Attachment(kind: .link, url: u, title: u.host() ?? u.absoluteString)
        case .file(let u):
            let bm = try? u.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            return Attachment(kind: .file, url: u, title: u.lastPathComponent, bookmark: bm)
        case .image(let d):
            let dir = store.attachmentsDirectory
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("clip-\(clip.id.uuidString.prefix(8)).png")
            if !FileManager.default.fileExists(atPath: url.path) { try? d.write(to: url) }
            return Attachment(kind: .file, url: url, title: "Image \(clip.capturedAt.formatted(date: .omitted, time: .shortened))")
        case .text: return nil
        }
    }
}

/// NSMenuItem that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func run() { handler() }
}
