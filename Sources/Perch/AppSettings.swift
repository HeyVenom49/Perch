import Foundation
import PerchCore

/// Observable app-wide settings; views read text scale through `Theme.s(_:)`.
@MainActor @Observable final class AppSettings {
    static let shared = AppSettings()
    var panel = PanelSettings.load() {
        didSet { panel.save() }
    }
}
