import Foundation

/// The notch's expressive-look switches. Each is stored as its own Bool in UserDefaults.
public struct LookSettings: Equatable, Sendable {
    public var coverColour = true
    public var visualiser = false
    public var countdown = true
    public var charging = true

    public init() {}

    static let coverColourKey = "look.coverColour"
    static let visualiserKey = "music.visualiser"
    static let countdownKey = "calendar.countdown"
    static let chargingKey = "notch.charging"

    public static func load(from defaults: UserDefaults) -> LookSettings {
        var s = LookSettings()
        s.coverColour = defaults.object(forKey: coverColourKey) as? Bool ?? s.coverColour
        s.visualiser = defaults.object(forKey: visualiserKey) as? Bool ?? s.visualiser
        s.countdown = defaults.object(forKey: countdownKey) as? Bool ?? s.countdown
        s.charging = defaults.object(forKey: chargingKey) as? Bool ?? s.charging
        return s
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(coverColour, forKey: Self.coverColourKey)
        defaults.set(visualiser, forKey: Self.visualiserKey)
        defaults.set(countdown, forKey: Self.countdownKey)
        defaults.set(charging, forKey: Self.chargingKey)
    }
}
