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

    /// After a check: is this player settled for the session (no more automatic asking)?
    /// A look-only read of "not asked yet" settles nothing (the person still has to be asked).
    public static func settles(_ result: PlayerPermission, asked: Bool) -> Bool {
        guard result != .notRunning else { return false }
        return asked || result == .allowed || result == .denied
    }

    public enum SongAction: Sendable, Equatable { case nothing, read, ask }
    /// What a player's song broadcast should do about the permission.
    /// Allowed: nothing to do. Never asked (and not asked this session): ask now. Otherwise read again without
    /// asking — cheap, and it notices an allow made in System Settings.
    public static func onSong(current: PlayerPermission?, settled: Bool, controlsOn: Bool) -> SongAction {
        if current == .allowed { return .nothing }
        if !settled, shouldAsk(current ?? .notAsked, controlsOn: controlsOn) { return .ask }
        return .read
    }

    /// Scripts would fail (denied) or pop a prompt at a random moment (not asked yet).
    public var blocksScripts: Bool { self == .denied || self == .notAsked }
}
