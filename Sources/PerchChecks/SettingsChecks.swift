import Foundation
import PerchCore

@MainActor func runSettingsChecks() {
    suite("PanelSettings clamp") {
        expectEqual(PanelSettings(width: 2000, height: 10, textScale: 5).clamped(),
                    PanelSettings(width: 900, height: 280, textScale: 1.3))
        expectEqual(PanelSettings(width: 100, height: 9000, textScale: 0.1).clamped(),
                    PanelSettings(width: 480, height: 600, textScale: 0.85))
        expectEqual(PanelSettings().clamped(), PanelSettings())
        expectEqual(PanelSettings(), PanelSettings(width: 640, height: 380, textScale: 1.0))
    }
    suite("PanelSettings JSON") {
        let s = PanelSettings(width: 700, height: 400, textScale: 1.1)
        let data = try JSONEncoder().encode(s)
        expectEqual(try JSONDecoder().decode(PanelSettings.self, from: data), s)
    }
    suite("PanelSettings defaults round trip") { withScratchDefaults { d, _ in
        expectEqual(PanelSettings.load(from: d), PanelSettings(), "missing → defaults")
        PanelSettings(width: 720, height: 300, textScale: 1.2).save(to: d)
        expectEqual(PanelSettings.load(from: d), PanelSettings(width: 720, height: 300, textScale: 1.2))
        d.set(Data("junk".utf8), forKey: PanelSettings.defaultsKey)
        expectEqual(PanelSettings.load(from: d), PanelSettings(), "junk → defaults")
    } }
    suite("LookSettings defaults round trip") { withScratchDefaults { d, _ in
        let defaults = LookSettings()
        expect(defaults.coverColour && !defaults.visualiser && defaults.countdown && defaults.charging, "defaults")
        expectEqual(LookSettings.load(from: d), defaults, "missing → defaults")
        var changed = LookSettings()
        changed.coverColour = false; changed.visualiser = true; changed.countdown = false; changed.charging = false
        changed.save(to: d)
        expectEqual(LookSettings.load(from: d), changed)
        expectEqual(d.object(forKey: "music.visualiser") as? Bool, true, "key")
    } }
}

@MainActor func runScratchDefaultsChecks() {
    suite("scratch settings leave nothing behind") {
        var name = ""
        withScratchDefaults { d, n in name = n; d.set(true, forKey: "probe") }
        let file = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/\(name).plist")
        expect(!name.isEmpty, "helper ran")
        expect(!FileManager.default.fileExists(atPath: file.path), "left \(file.lastPathComponent) in ~/Library/Preferences")
    }
}
