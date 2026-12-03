import PerchCore

@MainActor func runSmokeChecks() {
    suite("smoke") {
        expectEqual(PerchCore.version, "0.1.0")
    }
}
