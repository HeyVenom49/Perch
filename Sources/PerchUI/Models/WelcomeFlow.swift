import Foundation

/// Where the person is in the first-run welcome. Held by the notch controller, not the panel's view, so it
/// survives the panel closing mid-way (e.g. while macOS shows a permission prompt).
public struct WelcomeFlow: Equatable, Sendable {
    public static let last = 3
    public private(set) var step = 0
    public init() {}
    public mutating func next() { step = min(Self.last, step + 1) }
    public mutating func back() { step = max(0, step - 1) }
    public mutating func restart() { step = 0 }
    /// Only a welcome at its start takes its switches from the current settings.
    public var seedsChoices: Bool { step == 0 }
}
