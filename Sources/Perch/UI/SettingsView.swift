import SwiftUI
import ServiceManagement
import PerchCore

struct SettingsView: View {
    let store: PlannerStore
    let calendar: CalendarService
    let alerts: AlertCenter
    let clips: ClipWatcher
    let prompts: DayPrompts
    let reminders: RemindersSync
    let spotlight: SpotlightIndexer
    let externalNotches: ExternalNotches
    let notch: NotchController
    let music: MusicController
    let onPreview: () -> Void
    @ViewState private var newICS = ""
    @ViewState private var icsError: String?
    @Bindable private var settings = AppSettings.shared
    @ViewState private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @ViewState private var loginError: String?
    @ViewState private var exportMessage: String?

    var body: some View {
        Form {
            Section("Panel") {
                Picker("Text size", selection: Binding(
                    get: { Self.textSizes.min { abs($0.1 - settings.panel.textScale) < abs($1.1 - settings.panel.textScale) }!.1 },
                    set: { settings.panel.textScale = $0 })) {
                    ForEach(Self.textSizes, id: \.1) { Text($0.0).tag($0.1) }
                }
                .pickerStyle(.segmented)
                Button("Show the panel", action: onPreview)
            }
            Section("General") {
                Toggle("Open Perch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLogin(on) }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
                LabeledContent("Shortcut", value: "⌥N")
                Toggle("Music and Spotify controls (play, pause, skip, artwork)",
                       isOn: Binding(get: { music.controlsEnabled }, set: { music.controlsEnabled = $0 }))
                Button("Show welcome again") { notch.showWelcome() }
                Toggle("Open when the pointer rests on the notch",
                       isOn: Binding(get: { notch.hoverEnabled }, set: { notch.hoverEnabled = $0 }))
            }
            Section("Alerts") {
                Stepper(value: Binding(get: { alerts.leadMinutes }, set: { alerts.leadMinutes = $0 }), in: 0...15) {
                    Text(alerts.leadMinutes == 0 ? "Meeting alerts: when they start"
                                                 : "Meeting alerts: \(alerts.leadMinutes) min before")
                }
                Toggle("Remind me when timed tasks are due",
                       isOn: Binding(get: { alerts.taskReminders }, set: { alerts.taskReminders = $0 }))
            }
            Section("Your day") {
                Toggle("Offer Plan my day each morning and Wrap up each evening",
                       isOn: Binding(get: { prompts.enabled }, set: { prompts.enabled = $0 }))
                Toggle("Sync tasks with Apple Reminders (\"Perch\" list)",
                       isOn: Binding(get: { reminders.enabled }, set: { reminders.enabled = $0 }))
                if let status = reminders.status {
                    Text(status).font(.caption).foregroundStyle(.red)
                } else if reminders.enabled, let last = reminders.lastSynced {
                    Text("Last synced \(last.formatted(date: .omitted, time: .shortened)). Reaches iPhone and Apple Watch through iCloud.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Calendar") {
                LabeledContent("Apple Calendar") {
                    switch calendar.access {
                    case .granted: Text("Connected").foregroundStyle(.secondary)
                    case .notDetermined: Button("Connect") { Task { await calendar.requestAccess() } }
                    case .denied:
                        Button("Open Privacy Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                        }
                    }
                }
                ForEach(calendar.icsURLs, id: \.self) { url in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(url.host() ?? url.absoluteString).lineLimit(1)
                            if let err = calendar.lastICSError[url] {
                                Text(err).font(.caption).foregroundStyle(.red).lineLimit(1)
                            }
                        }
                        Spacer()
                        Button("Remove") { calendar.icsURLs.removeAll { $0 == url } }
                    }
                }
                HStack {
                    TextField("Calendar link (https:// or webcal://)", text: $newICS).onSubmit(addICS)
                    Button("Add", action: addICS)
                }
                if let icsError { Text(icsError).font(.caption).foregroundStyle(.red) }
                Button("Refresh now") { Task { await calendar.refresh() } }
            }
            Section("Clips") {
                Toggle("Keep recent copies and screenshots",
                       isOn: Binding(get: { clips.enabled }, set: { clips.enabled = $0 }))
                Button("Clear history") { clips.clear() }
                Text("Clip history is kept in memory only and is gone when Perch quits. Images you attach to a task are saved in Perch's data folder. Copies that password managers mark as private are skipped.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Brave") {
                LabeledContent("Perch for Brave") {
                    Text(music.browserConnected ? "Connected" : "Not set up yet").foregroundStyle(.secondary)
                }
                Text("To show what's playing in Brave on the notch: open brave://extensions, switch on Developer mode, click Load unpacked, and choose the extension folder.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Show extension folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([BrowserBridge.extensionFolder])
                    }
                    Button("Copy “brave://extensions”") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("brave://extensions", forType: .string)
                    }
                }
            }
            Section("Shortcuts & Siri") {
                Text("In the Shortcuts app, add an \"Open URL\" action with one of these links. Name the shortcut (e.g. \"Start focus\") and say \"Hey Siri, start focus\".")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(Self.links, id: \.0) { link in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(link.0).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            Text(link.1).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(link.0, forType: .string)
                        }
                        .controlSize(.small)
                    }
                }
            }
            Section("Around the Mac") {
                Toggle("Show open tasks in Spotlight",
                       isOn: Binding(get: { spotlight.enabled }, set: { spotlight.enabled = $0 }))
                Toggle("Show a notch on other displays",
                       isOn: Binding(get: { externalNotches.enabled }, set: { externalNotches.enabled = $0 }))
            }
            Section("Data") {
                HStack {
                    Button("Export data…", action: export)
                    Button("Show data folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([PlannerFile.defaultURL])
                    }
                }
                if let exportMessage { Text(exportMessage).font(.caption).foregroundStyle(.secondary) }
            }
            Section {
                LabeledContent("Version", value: PerchCore.version)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize()
    }

    static let textSizes: [(String, Double)] = [("Small", 0.92), ("Default", 1.0), ("Large", 1.1)]

    static let links: [(String, String)] = [
        ("perch://add?text=call%20mom%20tomorrow%20at%205pm", "Add a task (plain-English dates; use %20 for spaces)"),
        ("perch://focus/start?minutes=25", "Start a focus timer (minutes=0 for stopwatch)"),
        ("perch://focus/stop", "Stop the focus timer"),
        ("perch://today", "Copy today's tasks and events"),
        ("perch://open?tab=calendar", "Open Perch on a tab"),
    ]

    private func addICS() {
        let raw = newICS.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw), ["http", "https", "webcal"].contains(url.scheme?.lowercased() ?? ""),
              url.host() != nil else {
            icsError = "That doesn't look like a calendar link."
            return
        }
        var final = url
        if url.scheme?.lowercased() == "http", var c = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            c.scheme = "https"   // macOS blocks plain http downloads
            final = c.url ?? url
        }
        if !calendar.icsURLs.contains(final) { calendar.icsURLs.append(final) }
        newICS = ""
        icsError = nil
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change login item: \(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "perch-export-\(Date().formatted(.iso8601.year().month().day())).json"
        panel.allowedContentTypes = [.json]
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated {
                do { try store.exportJSON(to: url); exportMessage = "Exported to \(url.lastPathComponent)." }
                catch { exportMessage = "Export failed: \(error.localizedDescription)" }
            }
        }
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: String
    var body: some View {
        HStack {
            Text(title).frame(width: 70, alignment: .leading)
            Slider(value: $value, in: range)
            Text(String(format: format, value)).monospacedDigit().frame(width: 60, alignment: .trailing)
                .foregroundStyle(.secondary)
        }
    }
}
