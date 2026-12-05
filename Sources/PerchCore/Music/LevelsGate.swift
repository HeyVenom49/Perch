import Foundation

/// Whether the live levels from a running tap reach the bars (otherwise the bars fall back to procedural motion).
public enum LevelsGate {
    /// A bare permission probe (bars not wanted) publishes nothing. Once bars stop being wanted (a close,
    /// a page change) the tap keeps running for its stop delay, and its live levels keep flowing, so the
    /// band doesn't jump to procedural motion while it animates away.
    public static func publishes(silent: Bool, wanted: Bool, probing: Bool, suspended: Bool) -> Bool {
        !silent && !suspended && (wanted || !probing)
    }
}
