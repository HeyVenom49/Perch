import SwiftUI
import ServiceManagement
import PerchCore

struct SettingsView: View {
    let store: PlannerStore
    let onPreview: () -> Void
    @Bindable private var settings = AppSettings.shared
    @ViewState private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @ViewState private var loginError: String?
    @ViewState private var exportMessage: String?

    var body: some View {
        Form {
            Section("Panel") {
                LabeledSlider(title: "Width", value: $settings.panel.width, range: PanelSettings.widthRange, format: "%.0f pt")
                LabeledSlider(title: "Height", value: $settings.panel.height, range: PanelSettings.heightRange, format: "%.0f pt")
                LabeledSlider(title: "Text size", value: $settings.panel.textScale, range: PanelSettings.textScaleRange, format: "%.2f×")
                HStack {
                    Button("Reset") { settings.panel = PanelSettings() }
                    Spacer()
                    Button("Preview panel", action: onPreview)
                }
            }
            Section("General") {
                Toggle("Open Perch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLogin(on) }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
                LabeledContent("Shortcut", value: "⌥N")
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
