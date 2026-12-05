import Foundation
import PerchCore

@MainActor func runPermissionChecks() {
    suite("player permission") {
        expectEqual(PlayerPermission.from(osStatus: 0), .allowed)
        expectEqual(PlayerPermission.from(osStatus: -1743), .denied)
        expectEqual(PlayerPermission.from(osStatus: -1744), .notAsked)
        expectEqual(PlayerPermission.from(osStatus: -600), .notRunning)
        expectEqual(PlayerPermission.from(osStatus: -50), .unknown)
        expect(PlayerPermission.shouldAsk(.notAsked, controlsOn: true))
        expect(!PlayerPermission.shouldAsk(.notAsked, controlsOn: false), "controls off: never ask")
        expect(!PlayerPermission.shouldAsk(.denied, controlsOn: true), "declined: don't ask again")
        expect(!PlayerPermission.shouldAsk(.allowed, controlsOn: true))
        expect(PlayerPermission.denied.blocksScripts)
        expect(PlayerPermission.notAsked.blocksScripts)
        expect(!PlayerPermission.allowed.blocksScripts)
    }

    suite("review: a look-only read never settles a player that was never asked") {
        expect(!PlayerPermission.settles(.notAsked, asked: false), "launch/Settings read must not settle")
        expect(PlayerPermission.settles(.notAsked, asked: true), "prompt shown (or dismissed): settled")
        expect(PlayerPermission.settles(.allowed, asked: false))
        expect(PlayerPermission.settles(.denied, asked: false))
        expect(!PlayerPermission.settles(.notRunning, asked: true))
    }
    suite("review: what a player's song does to the permission") {
        expectEqual(PlayerPermission.onSong(current: .allowed, settled: true, controlsOn: true), .nothing)
        expectEqual(PlayerPermission.onSong(current: nil, settled: false, controlsOn: true), .ask)
        expectEqual(PlayerPermission.onSong(current: .notAsked, settled: false, controlsOn: true), .ask, "read at launch, never asked: ask now")
        expectEqual(PlayerPermission.onSong(current: .notAsked, settled: true, controlsOn: true), .read, "already asked once: don't nag")
        expectEqual(PlayerPermission.onSong(current: .denied, settled: true, controlsOn: true), .read, "notice an allow in System Settings")
        expectEqual(PlayerPermission.onSong(current: nil, settled: false, controlsOn: false), .read, "controls off: never ask")
    }
}
