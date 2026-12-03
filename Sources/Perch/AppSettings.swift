import Foundation
import PerchCore

/// Observable app-wide settings (text size is applied through the `perchTextScale` environment).
@MainActor @Observable final class AppSettings {
    static let shared = AppSettings()
    var panel = PanelSettings.load() {
        didSet { panel.save() }
    }
}
