import Foundation

/// Whether macOS lets Perch control a player (Automation permission), from
/// `AEDeterminePermissionToAutomateTarget`'s result.
public enum PlayerPermission: Sendable, Equatable {
    case allowed, denied, notAsked, notRunning, unknown

    public static func from(osStatus: Int32) -> PlayerPermission {
        switch osStatus {
        case 0: .allowed
        case -1743: .denied        // errAEEventNotPermitted
        case -1744: .notAsked      // errAEEventWouldRequireUserConsent
        case -600: .notRunning     // procNotFound
        default: .unknown
        }
    }

    /// Ask (show the macOS prompt) only when it has never been answered and music controls are on.
    public static func shouldAsk(_ p: PlayerPermission, controlsOn: Bool) -> Bool {
        controlsOn && p == .notAsked
    }

    /// Scripts would fail (denied) or pop a prompt at a random moment (not asked yet).
    public var blocksScripts: Bool { self == .denied || self == .notAsked }
}
