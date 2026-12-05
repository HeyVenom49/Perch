import SwiftUI

/// Perch's colours: black panel, three readable whites, colour only from content.
public enum Ink {
    /// White opacities. Tertiary is the faintest allowed for text (≥ 4.5:1 on black, on the slate wash and on glass).
    public enum Level {
        public static let primary = 1.0
        public static let secondary = 0.70
        public static let tertiary = 0.58
        public static let decorative = 0.32   // non-text only (2.7:1)
        public static let hairline = 0.10
        public static let fill = 0.08
        public static let highlight = 0.06
        public static let glass = 0.06
    }
    public static let panel = Color.black
    public static let primary = Color.white
    public static let secondary = Color.white.opacity(Level.secondary)
    public static let tertiary = Color.white.opacity(Level.tertiary)
    public static let decorative = Color.white.opacity(Level.decorative)
    public static let hairline = Color.white.opacity(Level.hairline)
    public static let fill = Color.white.opacity(Level.fill)
    public static let highlight = Color.white.opacity(Level.highlight)
    /// System red: only for "happening now" (live meeting, last minute of a timer, listening).
    public static let live = Color(red: 1.0, green: 0.27, blue: 0.23)
    /// Green: only for the charging moment (its bolt and its glow).
    public static let charging = Color(red: 0.30, green: 0.85, blue: 0.39)

    /// The open panel's calm background: a radial wash from the top-left corner.
    public enum Slate {
        public static let cornerRGB: (Double, Double, Double) = (0x26, 0x31, 0x3D)
        public static let corner = Color(red: 0x26 / 255.0, green: 0x31 / 255.0, blue: 0x3D / 255.0)
        public static let mid = Color(red: 0x17 / 255.0, green: 0x1D / 255.0, blue: 0x25 / 255.0)
        public static let edge = Color(red: 0x09 / 255.0, green: 0x0B / 255.0, blue: 0x0E / 255.0)
    }
    /// Slate accent, for data only (rings, today's bar, streak); never chrome or buttons.
    public static let accent = Color(red: 0xA9 / 255.0, green: 0xBF / 255.0, blue: 0xD8 / 255.0)
    /// Slate accent for text (countdowns).
    public static let accentText = Color(red: 0xB9 / 255.0, green: 0xCB / 255.0, blue: 0xE0 / 255.0)
    /// Glass tiles: a faint white fill and a matching inner hairline.
    public static let glassFill = Color.white.opacity(Level.glass)
    public static let glassStroke = Color.white.opacity(Level.glass)

    /// WCAG contrast of white at `alpha` composited on black.
    public static func contrastOnBlack(_ alpha: Double) -> Double {
        contrast(whiteAlpha: alpha, on: (0, 0, 0))
    }

    /// WCAG contrast of white at `whiteAlpha` composited over `bg` (sRGB, 0–255), against `bg`.
    public static func contrast(whiteAlpha: Double, on bg: (Double, Double, Double)) -> Double {
        let fg = (bg.0 + whiteAlpha * (255 - bg.0), bg.1 + whiteAlpha * (255 - bg.1), bg.2 + whiteAlpha * (255 - bg.2))
        let a = luminance(fg), b = luminance(bg)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// `bg` with a glass tile's white fill composited over it.
    public static func overGlass(_ bg: (Double, Double, Double)) -> (Double, Double, Double) {
        let a = Level.glass
        return (bg.0 + a * (255 - bg.0), bg.1 + a * (255 - bg.1), bg.2 + a * (255 - bg.2))
    }

    private static func luminance(_ c: (Double, Double, Double)) -> Double {
        func lin(_ v: Double) -> Double { let s = v / 255; return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.0) + 0.7152 * lin(c.1) + 0.0722 * lin(c.2)
    }
}
