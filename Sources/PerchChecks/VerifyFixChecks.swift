import AppKit
import SwiftUI
import PerchCore
import PerchUI

/// Findings from the recorded verification pass of the expressive look.
@MainActor func runVerifyFixChecks() {
    suite("art palette: a new image never gets a released image's palette") {
        // Track changes free the old cover and make a new one, often at the same address.
        func solid(_ c: NSColor) -> NSImage {
            let img = NSImage(size: NSSize(width: 16, height: 16))
            img.lockFocus(); c.setFill(); NSRect(x: 0, y: 0, width: 16, height: 16).fill(); img.unlockFocus()
            return img
        }
        func redness(_ c: Color?) -> Double? {
            guard let c, let n = NSColor(c).usingColorSpace(.sRGB) else { return nil }
            return Double(n.redComponent - n.blueComponent)
        }
        var wrong = 0
        for i in 0..<300 {
            autoreleasepool {
                switch i % 3 {
                case 0: if (redness(ArtPalette.palette(for: solid(.systemRed))?.primary) ?? -1) <= 0.3 { wrong += 1 }
                case 1: if (redness(ArtPalette.palette(for: solid(.systemBlue))?.primary) ?? 1) >= -0.3 { wrong += 1 }
                default: if ArtPalette.palette(for: solid(.gray)) != nil { wrong += 1 }
                }
            }
        }
        expectEqual(wrong, 0, "covers given another cover's palette")
    }

    suite("ear bars: plain with Colour from album art off") {
        let img = NSImage(size: NSSize(width: 16, height: 16))
        img.lockFocus(); NSColor.systemRed.setFill(); NSRect(x: 0, y: 0, width: 16, height: 16).fill(); img.unlockFocus()
        expect(EarsView.barTint(for: img, coverColour: true) != Ink.primary, "colourful cover tints the bars")
        expect(EarsView.barTint(for: img, coverColour: false) == Ink.primary, "setting off: plain bars")
        expect(EarsView.barTint(for: nil, coverColour: true) == Ink.primary, "no cover: plain bars")
    }

    suite("live levels: published while a stop is pending, not during a bare probe") {
        func gate(silent: Bool = false, wanted: Bool = true, probing: Bool = false, suspended: Bool = false) -> Bool {
            LevelsGate.publishes(silent: silent, wanted: wanted, probing: probing, suspended: suspended)
        }
        expect(gate(), "wanted and audible")
        expect(gate(wanted: false), "closing: the tap still runs for its stop delay, keep the live bars")
        expect(!gate(wanted: false, probing: true), "a bare permission probe publishes nothing")
        expect(gate(wanted: true, probing: true), "a probe while bars are wanted publishes")
        expect(!gate(silent: true), "silence")
        expect(!gate(suspended: true), "unconfirmed retry")
    }
}
