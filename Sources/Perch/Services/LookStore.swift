import Foundation
import Observation
import PerchCore

/// The notch's look switches, saved to UserDefaults as they change.
@MainActor @Observable final class LookStore {
    var settings: LookSettings {
        didSet { settings.save(to: .standard) }
    }

    init() { settings = LookSettings.load(from: .standard) }
}
