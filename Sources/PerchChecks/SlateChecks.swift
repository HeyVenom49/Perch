import Foundation
import SwiftUI
import PerchUI

/// Slate and glass look: tokens, contrast, kit pieces.
@MainActor func runSlateChecks() {
    suite("text stays readable on slate and glass") {
        let corner = Ink.Slate.cornerRGB, tile = Ink.overGlass(corner)
        for (name, a) in [("secondary", Ink.Level.secondary), ("tertiary", Ink.Level.tertiary)] {
            expect(Ink.contrast(whiteAlpha: a, on: corner) >= 4.5, "\(name) on wash \(Ink.contrast(whiteAlpha: a, on: corner))")
            expect(Ink.contrast(whiteAlpha: a, on: tile) >= 4.5, "\(name) on glass \(Ink.contrast(whiteAlpha: a, on: tile))")
        }
        expect(abs(Ink.contrast(whiteAlpha: 1, on: (0, 0, 0)) - 21) < 0.01, "white on black is 21:1")
    }

    suite("progress ring fraction") {
        expectEqual(ProgressRing.fraction(done: 0, total: 0), 0)
        expectEqual(ProgressRing.fraction(done: 2, total: 5), 0.4)
        expectEqual(ProgressRing.fraction(done: 7, total: 5), 1)
    }
}
