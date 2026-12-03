import Foundation
import PerchUI

@MainActor func runInkChecks() {
    suite("text colours are readable on black") {
        expect(Ink.contrastOnBlack(Ink.Level.secondary) >= 4.5, "secondary \(Ink.contrastOnBlack(Ink.Level.secondary))")
        expect(Ink.contrastOnBlack(Ink.Level.tertiary) >= 4.5, "tertiary \(Ink.contrastOnBlack(Ink.Level.tertiary))")
        expect(Ink.contrastOnBlack(Ink.Level.decorative) < 3, "decorative is non-text only")
        expect(abs(Ink.contrastOnBlack(1.0) - 21) < 0.01, "white on black is 21:1")
    }
}
