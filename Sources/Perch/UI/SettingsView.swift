import SwiftUI
import ServiceManagement
import PerchCore
import PerchUI

/// The pane Settings shows; shared so the menu bar can open a specific one.
@MainActor @Observable final class SettingsSelection {
    var pane: SettingsPane = .general
}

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
    let lookStore: LookStore
    let audioLevels: AudioLevels
    let onPreview: () -> Void
    @ViewState private var newICS = ""
    @ViewState private var icsError: String?
    @Bindable private var settings = AppSettings.shared
    @ViewState private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @ViewState private var loginError: String?
    @ViewState private var exportMessage: String?

    /// Which pane is showing; the window controller can point it at a pane (e.g. About from the menu bar).
    let selection: SettingsSelection

    var body: some View {
        var st = SettingsState()
        st.openAtLogin = $launchAtLogin
        st.loginError = loginError
        st.hoverOpen = Binding(get: { notch.hoverEnabled }, set: { notch.hoverEnabled = $0 })
        st.textScale = Binding(get: { Self.textSizes.min { abs($0.1 - settings.panel.textScale) < abs($1.1 - settings.panel.textScale) }!.1 },
                               set: { settings.panel.textScale = $0 })
        st.otherDisplays = Binding(get: { externalNotches.enabled }, set: { externalNotches.enabled = $0 })
        st.dayPrompts = Binding(get: { prompts.enabled }, set: { prompts.enabled = $0 })
        st.taskReminders = Binding(get: { alerts.taskReminders }, set: { alerts.taskReminders = $0 })
        st.remindersSync = Binding(get: { reminders.enabled }, set: { reminders.enabled = $0 })
        st.remindersError = reminders.status
        if reminders.enabled, let last = reminders.lastSynced {
            st.remindersNote = "Last synced at \(last.formatted(date: .omitted, time: .shortened))."
        }
        st.spotlight = Binding(get: { spotlight.enabled }, set: { spotlight.enabled = $0 })
        st.calendarAccess = switch calendar.access {
        case .granted: .granted
        case .notDetermined: .notDetermined
        case .denied: .denied
        }
        st.calendarLinks = calendar.icsURLs.map {
            CalendarLinkRow(id: $0.absoluteString, name: $0.host() ?? $0.absoluteString, error: calendar.lastICSError[$0])
        }
        st.newLink = $newICS
        st.linkError = icsError
        st.leadMinutes = Binding(get: { Self.leadOptions.min { abs($0 - alerts.leadMinutes) < abs($1 - alerts.leadMinutes) }! },
                                 set: { alerts.leadMinutes = $0 })
        st.musicControls = Binding(get: { music.controlsEnabled }, set: { music.controlsEnabled = $0 })
        st.braveConnected = music.browserConnected
        let refused = [PlayerApp.music, .spotify].filter { music.permission[$0] == .denied }.map(\.displayName)
        st.musicPermissionNote = music.controlsEnabled && !refused.isEmpty
            ? "Perch isn't allowed to control \(refused.joined(separator: " and "))." : nil
        st.braveExtensionFolder = BrowserBridge.preparedExtensionFolder
        st.coverColour = Binding(get: { lookStore.settings.coverColour }, set: { lookStore.settings.coverColour = $0 })
        st.visualiser = Binding(get: { lookStore.settings.visualiser }, set: { on in
            lookStore.settings.visualiser = on
            if on { audioLevels.probe() } else { audioLevels.visualiserTurnedOff() }   // probe: ask for audio permission right after the click
        })
        st.visualiserNote = audioLevels.failed ? Self.audioDeclinedNote : nil
        st.countdown = Binding(get: { lookStore.settings.countdown }, set: { lookStore.settings.countdown = $0 })
        st.charging = Binding(get: { lookStore.settings.charging }, set: { lookStore.settings.charging = $0 })
        st.clips = Binding(get: { clips.enabled }, set: { clips.enabled = $0 })
        st.version = PerchCore.version
        st.exportMessage = exportMessage

        var a = SettingsActions()
        a.showPanel = onPreview
        a.showWelcome = { notch.showWelcome() }
        a.connectCalendar = { Task { await calendar.requestAccess() } }
        a.openCalendarPrivacy = {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
        }
        a.addLink = addICS
        a.removeLink = { id in calendar.icsURLs.removeAll { $0.absoluteString == id } }
        a.refreshCalendars = { Task { await calendar.refresh() } }
        a.openAudioPrivacy = {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!)
        }
        a.openAutomationPrivacy = {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
        }
        a.openBraveExtensions = { done in BrowserBridge.openExtensionsPage(completion: done) }
        a.copyBraveFolderPath = {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(BrowserBridge.extensionFolder.path, forType: .string)
        }
        a.copy = { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        a.clearClips = { clips.clear() }
        a.export = export
        a.showDataFolder = { NSWorkspace.shared.activateFileViewerSelecting([PlannerFile.defaultURL]) }

        return SettingsScreen(pane: Binding(get: { selection.pane }, set: { selection.pane = $0 }), state: st, actions: a)
            .onChange(of: launchAtLogin) { _, on in setLogin(on) }
            // Allowed in System Settings meanwhile? Re-read (never prompts) so the note and covers recover.
            .onAppear { for app in [PlayerApp.music, .spotify] where MusicController.isInstalled(app) { music.checkPermission(app, ask: false) } }
    }

    static let audioDeclinedNote =
        "Perch can't hear your Mac's audio. Allow it in System Settings → Privacy & Security → Screen & System Audio Recording."
    static let leadOptions = [0, 1, 2, 5, 10, 15]
    static let textSizes: [(String, Double)] = [("Small", 0.92), ("Default", 1.0), ("Large", 1.1)]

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
