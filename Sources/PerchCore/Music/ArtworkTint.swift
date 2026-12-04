import Foundation

/// Picks a usable accent colour from album art's average colour, for a black panel.
public enum ArtworkTint {
    public struct RGB: Equatable, Sendable {
        public var red: Double, green: Double, blue: Double
        public init(red: Double, green: Double, blue: Double) { self.red = red; self.green = green; self.blue = blue }
    }

    /// nil when the cover has no real colour (grey, black, white): the UI stays white.
    public static func tint(averageRed r: Double, green g: Double, blue b: Double) -> RGB? {
        let mx = max(r, g, b), mn = min(r, g, b)
        guard mx > 0.04 else { return nil }                  // essentially black
        let saturation = (mx - mn) / mx
        guard saturation >= 0.15 else { return nil }          // grey / washed out
        let hue = hue(r, g, b)
        let (s, v) = legible(saturation: saturation, value: mx)
        return hsv(hue, s, v)
    }

    /// Hue 0…1 of an RGB colour (0 for greys).
    static func hue(_ r: Double, _ g: Double, _ b: Double) -> Double {
        let mx = max(r, g, b), mn = min(r, g, b)
        guard mx > mn else { return 0 }
        var hue: Double
        if mx == r { hue = (g - b) / (mx - mn) } else if mx == g { hue = 2 + (b - r) / (mx - mn) } else { hue = 4 + (r - g) / (mx - mn) }
        hue = (hue / 6).truncatingRemainder(dividingBy: 1); if hue < 0 { hue += 1 }
        return hue
    }

    /// Vivid enough to read as a colour, bright enough to show on black, never glaring.
    static func legible(saturation: Double, value: Double) -> (s: Double, v: Double) {
        (min(0.85, max(0.45, saturation * 1.25)), min(0.9, max(0.7, value)))
    }

    static func hsv(_ h: Double, _ s: Double, _ v: Double) -> RGB {
        let i = Int(h * 6) % 6, f = h * 6 - Double(Int(h * 6))
        let p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s)
        switch i {
        case 0: return RGB(red: v, green: t, blue: p)
        case 1: return RGB(red: q, green: v, blue: p)
        case 2: return RGB(red: p, green: v, blue: t)
        case 3: return RGB(red: p, green: q, blue: v)
        case 4: return RGB(red: t, green: p, blue: v)
        default: return RGB(red: v, green: p, blue: q)
        }
    }
}
