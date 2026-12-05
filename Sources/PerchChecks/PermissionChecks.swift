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
}
