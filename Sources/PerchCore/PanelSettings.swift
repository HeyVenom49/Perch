import Foundation

/// Size and text scale of the open panel.
public struct PanelSettings: Codable, Equatable, Sendable {
    public var width: Double
    public var height: Double
    public var textScale: Double

    public static let widthRange = 480.0...900.0
    public static let heightRange = 280.0...600.0
    public static let textScaleRange = 0.85...1.3
    public static let defaultsKey = "panel.settings"

    public init(width: Double = 640, height: Double = 380, textScale: Double = 1.0) {
        self.width = width; self.height = height; self.textScale = textScale
    }

    public func clamped() -> PanelSettings {
        func clamp(_ v: Double, _ r: ClosedRange<Double>) -> Double { min(max(v, r.lowerBound), r.upperBound) }
        return PanelSettings(width: clamp(width, Self.widthRange), height: clamp(height, Self.heightRange),
                             textScale: clamp(textScale, Self.textScaleRange))
    }

    public static func load(from defaults: UserDefaults = .standard) -> PanelSettings {
        guard let data = defaults.data(forKey: defaultsKey),
              let s = try? JSONDecoder().decode(PanelSettings.self, from: data) else { return PanelSettings() }
        return s.clamped()
    }

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(clamped()) { defaults.set(data, forKey: Self.defaultsKey) }
    }
}
