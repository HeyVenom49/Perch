import SwiftUI

/// The places in the Settings sidebar.
public enum SettingsPane: String, CaseIterable, Identifiable, Sendable {
    case general, tasks, calendar, music, clips, shortcuts, about
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .general: "General"
        case .tasks: "Tasks"
        case .calendar: "Calendar"
        case .music: "Music"
        case .clips: "Clips"
        case .shortcuts: "Shortcuts"
        case .about: "About Perch"
        }
    }
    var subtitle: String {
        switch self {
        case .general: "How Perch opens and how it looks."
        case .tasks: "Your day's tasks, Reminders and Spotlight."
        case .calendar: "Where Up next gets its events, and when it tells you."
        case .music: "What Perch can show and control while something plays."
        case .clips: "Recent copies and screenshots, kept until Perch quits."
        case .shortcuts: "Links that Shortcuts and Siri can use to drive Perch."
        case .about: ""
        }
    }
    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .tasks: "checklist"
        case .calendar: "calendar"
        case .music: "music.note"
        case .clips: "doc.on.clipboard.fill"
        case .shortcuts: "link"
        case .about: ""
        }
    }
    var tint: Color {
        switch self {
        case .general: Color(white: 0.55)
        case .tasks: Color(red: 0.20, green: 0.48, blue: 0.96)
        case .calendar: Color(red: 0.95, green: 0.27, blue: 0.25)
        case .music: Color(red: 0.98, green: 0.24, blue: 0.40)
        case .clips: Color(red: 0.62, green: 0.38, blue: 0.92)
        case .shortcuts: Color(red: 0.33, green: 0.36, blue: 0.86)
        case .about: .clear
        }
    }
}


public struct CalendarLinkRow: Identifiable, Sendable {
    public var id: String
    public var name: String
    public var error: String?
    public init(id: String, name: String, error: String? = nil) { self.id = id; self.name = name; self.error = error }
}

/// Everything Settings shows. Bindings write straight through to the app's services.
public struct SettingsState {
    public var openAtLogin: Binding<Bool> = .constant(false)
    public var loginError: String?
    public var hoverOpen: Binding<Bool> = .constant(true)
    public var textScale: Binding<Double> = .constant(1)
    public var otherDisplays: Binding<Bool> = .constant(true)
    public var dayPrompts: Binding<Bool> = .constant(true)
    public var taskReminders: Binding<Bool> = .constant(true)
    public var remindersSync: Binding<Bool> = .constant(false)
    public var remindersNote: String?
    public var remindersError: String?
    public var spotlight: Binding<Bool> = .constant(true)
    public var calendarAccess: CalendarAccessState = .notDetermined
    public var calendarLinks: [CalendarLinkRow] = []
    public var newLink: Binding<String> = .constant("")
    public var linkError: String?
    public var leadMinutes: Binding<Int> = .constant(1)
    public var musicControls: Binding<Bool> = .constant(true)
    public var braveConnected = false
    /// "Perch isn't allowed to control Music." when macOS refuses; nil otherwise.
    public var musicPermissionNote: String?
    /// Perch's Brave extension folder, when it's in place (drag source and "Copy location").
    public var braveExtensionFolder: URL?
    public var clips: Binding<Bool> = .constant(true)
    public var coverColour: Binding<Bool> = .constant(true)
    public var visualiser: Binding<Bool> = .constant(false)
    public var visualiserNote: String?
    public var countdown: Binding<Bool> = .constant(true)
    public var charging: Binding<Bool> = .constant(true)
    public var version = "1"
    public var exportMessage: String?
    public init() {}
}

public struct SettingsActions {
    public var showPanel: () -> Void = {}
    public var showWelcome: () -> Void = {}
    public var connectCalendar: () -> Void = {}
    public var openCalendarPrivacy: () -> Void = {}
    public var addLink: () -> Void = {}
    public var removeLink: (String) -> Void = { _ in }
    public var refreshCalendars: () -> Void = {}
    public var openAudioPrivacy: () -> Void = {}
    /// Opens Brave's extensions page; calls back on the main thread when done.
    public var openBraveExtensions: (@escaping @MainActor (BraveOpenResult) -> Void) -> Void = { _ in }
    public var copyBraveFolderPath: () -> Void = {}
    public var openAutomationPrivacy: () -> Void = {}
    public var copy: (String) -> Void = { _ in }
    public var clearClips: () -> Void = {}
    public var export: () -> Void = {}
    public var showDataFolder: () -> Void = {}
    public init() {}
}

/// Perch's Settings window: a System Settings-style sidebar and one pane at a time.
public struct SettingsScreen: View {
    @Binding var pane: SettingsPane
    let state: SettingsState
    let actions: SettingsActions
    public init(pane: Binding<SettingsPane>, state: SettingsState, actions: SettingsActions = SettingsActions()) {
        _pane = pane; self.state = state; self.actions = actions
    }

    public var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: 720, height: 540)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsPane.allCases) { p in
                if p == .shortcuts || p == .about { Spacer().frame(height: 10) }
                Button { pane = p } label: {
                    HStack(spacing: 9) {
                        PaneTile(pane: p, size: 22)
                        Text(p.title).font(.system(size: 13)).foregroundStyle(pane == p ? Color.white : Color.primary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8).frame(height: 30)
                    .background(pane == p ? Color.accentColor : .clear, in: .rect(cornerRadius: 7))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(pane == p ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 10).padding(.top, 14)
        .frame(width: 200)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder private var detail: some View {
        Form {
            if pane == .about {
                aboutHeader
            } else {
                Section {
                    HStack(spacing: 12) {
                        PaneTile(pane: pane, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pane.title).font(.system(size: 17, weight: .semibold))
                            Text(pane.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            switch pane {
            case .general: general
            case .tasks: tasks
            case .calendar: calendar
            case .music: music
            case .clips: clips
            case .shortcuts: shortcuts
            case .about: about
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Panes

    @ViewBuilder private var general: some View {
        Section {
            Toggle("Open Perch at login", isOn: state.openAtLogin)
            if let e = state.loginError { Caption(e, error: true) }
            Toggle("Open when the pointer rests on the notch", isOn: state.hoverOpen)
            LabeledContent("Keyboard shortcut") { KeyCap("⌥N") }
        }
        Section {
            Picker("Text size", selection: state.textScale) {
                Text("Small").tag(0.92); Text("Default").tag(1.0); Text("Large").tag(1.1)
            }
            .pickerStyle(.segmented)
            Toggle("Show a notch on other displays", isOn: state.otherDisplays)
            Toggle("Colour from album art", isOn: state.coverColour)
            Toggle("Show charging in the notch", isOn: state.charging)
        }
        Section {
            ButtonRow("Open the panel", "See your changes in the notch.", action: actions.showPanel)
            ButtonRow("Show welcome again", "Walk through the introduction once more.", action: actions.showWelcome)
        }
    }

    @ViewBuilder private var tasks: some View {
        Section {
            Toggle(isOn: state.dayPrompts) {
                Text("Plan my day and Wrap up")
                Text("Offered in the morning and in the evening.")
            }
            Toggle(isOn: state.taskReminders) {
                Text("Remind me when timed tasks are due")
                Text("A task with a time, like “call mom at 5pm”, shows an alert.")
            }
        }
        Section {
            Toggle(isOn: state.remindersSync) {
                Text("Sync with Apple Reminders")
                Text("Tasks go to a “Perch” list, and reach iPhone and Apple Watch through iCloud.")
            }
            if let e = state.remindersError { Caption(e, error: true) }
            else if let n = state.remindersNote { Caption(n) }
        }
        Section {
            Toggle(isOn: state.spotlight) {
                Text("Show open tasks in Spotlight")
                Text("Search a task's name and open it in Perch.")
            }
        }
    }

    @ViewBuilder private var calendar: some View {
        Section {
            LabeledContent {
                switch state.calendarAccess {
                case .granted: Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
                case .notDetermined: Button("Connect", action: actions.connectCalendar)
                case .denied: Button("Open Privacy Settings", action: actions.openCalendarPrivacy)
                }
            } label: {
                Text("Apple Calendar")
                Text(state.calendarAccess == .denied ? "Perch isn't allowed to read your calendars."
                                                     : "Includes iCloud, Google and Exchange accounts added to Calendar.")
            }
        }
        Section {
            ForEach(state.calendarLinks) { link in
                LabeledContent {
                    Button("Remove") { actions.removeLink(link.id) }
                } label: {
                    Text(link.name).lineLimit(1)
                    if let e = link.error { Text(e).foregroundStyle(.red).lineLimit(1) }
                }
            }
            HStack {
                TextField("Calendar link", text: state.newLink, prompt: Text("https:// or webcal://"))
                    .labelsHidden()
                    .onSubmit(actions.addLink)
                Button("Add", action: actions.addLink)
            }
            if let e = state.linkError { Caption(e, error: true) }
        } header: {
            Text("Calendar links")
        } footer: {
            HStack(alignment: .firstTextBaseline) {
                Text("Subscribe with a calendar's private link. Links are kept in your Keychain.")
                Spacer()
                Button("Refresh now", action: actions.refreshCalendars).controlSize(.small)
            }
            .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        Section {
            Toggle("Count down to meetings in the notch", isOn: state.countdown)
            Picker("Meeting alerts", selection: state.leadMinutes) {
                Text("When they start").tag(0)
                ForEach([1, 2, 5, 10, 15], id: \.self) { Text("\($0) min before").tag($0) }
            }
        }
    }

    @ViewBuilder private var music: some View {
        Section {
            Toggle(isOn: state.musicControls) {
                Text("Control Music and Spotify")
                Text("Play, pause, skip, scrub and artwork. Off: Perch only shows the song name.")
            }
            if let note = state.musicPermissionNote {
                Caption(note, error: true)
                Button("Open System Settings", action: actions.openAutomationPrivacy)
            }
        }
        Section {
            Toggle(isOn: state.visualiser) {
                Text("Visualiser follows the music")
                Text("Perch listens to what your Mac plays to move the bars. Nothing is recorded or saved.")
            }
            if let note = state.visualiserNote {
                Caption(note, error: true)
                TextButton("Open System Settings", action: actions.openAudioPrivacy)
            }
        }
        Section {
            LabeledContent {
                Label(state.braveConnected ? "Connected" : "Not set up",
                      systemImage: state.braveConnected ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(.secondary)
            } label: {
                Text("Perch for Brave")
                Text("Shows YouTube and other sites playing in Brave.")
            }
            if !state.braveConnected {
                BraveSetup(folder: state.braveExtensionFolder, actions: actions)
            }
        } header: { Text("Brave") }
    }

    @ViewBuilder private var clips: some View {
        Section {
            Toggle(isOn: state.clips) {
                Text("Keep recent copies and screenshots")
                Text("Kept in memory only, and gone when Perch quits. Passwords copied from password managers are skipped.")
            }
            LabeledContent("History") { Button("Clear", action: actions.clearClips) }
        }
    }

    @ViewBuilder private var shortcuts: some View {
        Section {
            ForEach(Self.links, id: \.0) { link in
                LabeledContent {
                    Button("Copy") { actions.copy(link.0) }.controlSize(.small)
                } label: {
                    Text(link.1)
                    Text(link.0).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                }
            }
        } footer: {
            Text("In Shortcuts, add an Open URL action with one of these links and give the shortcut a name. Then say “Hey Siri, start focus”.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }

    private var aboutHeader: some View {
        Section {
            VStack(spacing: 6) {
                PerchIconImage(size: 112)
                Text("Perch").font(.system(size: 22, weight: .semibold))
                Text("Version \(state.version)").font(.system(size: 12)).foregroundStyle(.secondary)
                Text("Your day, in the notch.").font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 2)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
        }
    }

    @ViewBuilder private var about: some View {
        Section {
            LabeledContent {
                HStack {
                    Button("Show in Finder", action: actions.showDataFolder)
                    Button("Export…", action: actions.export)
                }
            } label: {
                Text("Your data")
                Text(state.exportMessage ?? "Tasks, notes and settings stay on this Mac.")
            }
        }
    }

    public static let links: [(String, String)] = [
        ("perch://add?text=call%20mom%20tomorrow%20at%205pm", "Add a task"),
        ("perch://focus/start?minutes=25", "Start a focus timer"),
        ("perch://focus/stop", "Stop the focus timer"),
        ("perch://today", "Copy today's tasks and events"),
        ("perch://open?tab=calendar", "Open Perch on a place"),
    ]
}

// MARK: Pieces

struct PaneTile: View {
    let pane: SettingsPane
    let size: CGFloat
    var body: some View {
        if pane == .about {
            PerchIconImage(size: size * 1.24).frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(LinearGradient(colors: [pane.tint.opacity(0.85), pane.tint], startPoint: .top, endPoint: .bottom))
                .overlay(Image(systemName: pane.symbol).font(.system(size: size * 0.52, weight: .medium)).foregroundStyle(.white))
                .frame(width: size, height: size)
        }
    }
}

private struct Caption: View {
    let text: String, error: Bool
    init(_ text: String, error: Bool = false) { self.text = text; self.error = error }
    var body: some View { Text(text).font(.system(size: 11)).foregroundStyle(error ? Color.red : Color.secondary) }
}

private struct KeyCap: View {
    let keys: String
    init(_ keys: String) { self.keys = keys }
    var body: some View {
        Text(keys).font(.system(size: 12, weight: .medium)).padding(.horizontal, 8).frame(height: 22)
            .background(.quaternary, in: .rect(cornerRadius: 5))
    }
}

private struct ButtonRow: View {
    let title: String, detail: String, action: () -> Void
    init(_ title: String, _ detail: String, action: @escaping () -> Void) { self.title = title; self.detail = detail; self.action = action }
    var body: some View {
        LabeledContent {
            Button(title, action: action)
        } label: {
            Text(detail)
        }
    }
}

/// What happened when Perch tried to open Brave's extensions page.
public enum BraveOpenResult: Sendable { case opened, copiedAddress, notInstalled }

/// Setting up Perch for Brave: open the page, switch on Developer mode, drag the extension onto it.
private struct BraveSetup: View {
    let folder: URL?
    let actions: SettingsActions
    @ViewState private var result: BraveOpenResult?
    @ViewState private var opening = false
    @ViewState private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Step(1, "Open the page:")
                Button(opening ? "Opening…" : "Open Brave's extensions page") {
                    opening = true; result = nil
                    actions.openBraveExtensions { r in result = r; opening = false }
                }
                .disabled(opening)
                .padding(.leading, 26)
                switch result {
                case .copiedAddress?: Caption("Copied brave://extensions — paste it into Brave's address bar.").padding(.leading, 26)
                case .notInstalled?: Caption("Brave isn't installed.", error: true).padding(.leading, 26)
                default: EmptyView()
                }
            }
            Step(2, "Turn on Developer mode (top right of that page).")
            VStack(alignment: .leading, spacing: 6) {
                Step(3, "With Developer mode on, drag this onto the page:")
                if let folder {
                    HStack(spacing: 12) {
                        ExtensionTile().onDrag { NSItemProvider(object: folder as NSURL) }
                        VStack(alignment: .leading, spacing: 4) {
                            Button(copied ? "Copied" : "Copy location") { actions.copyBraveFolderPath(); copied = true }
                            Caption("or click Load unpacked, press ⌘⇧G, paste, Return")
                        }
                    }
                    .padding(.leading, 26)
                } else {
                    Caption("Perch couldn't prepare the extension. Quit and reopen Perch, then try again.", error: true)
                        .padding(.leading, 26)
                }
            }
            Step(4, "Reload any tab that's already playing.")
        }
        .padding(.vertical, 4)
    }
}

/// The draggable "Perch for Brave" tile.
private struct ExtensionTile: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "puzzlepiece.extension.fill").font(.system(size: 18)).foregroundStyle(.tint)
            Text("Perch for Brave").font(.system(size: 12, weight: .semibold))
            Image(systemName: "hand.draw").font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).frame(height: 40)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .help("Drag onto brave://extensions")
        .accessibilityLabel("Perch for Brave extension. Drag onto Brave's extensions page.")
    }
}

private struct Step: View {
    let n: Int, text: String
    init(_ n: Int, _ text: String) { self.n = n; self.text = text }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n)").font(.system(size: 11, weight: .semibold)).monospacedDigit()
                .frame(width: 18, height: 18).background(.quaternary, in: .circle)
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }
}
