import SwiftUI

/// Perch's colours: black panel, three readable whites, colour only from content.
public enum Ink {
    /// White opacities. Tertiary is the faintest allowed for text (4.5:1 on black).
    public enum Level {
        public static let primary = 1.0
        public static let secondary = 0.56
        public static let tertiary = 0.46
        public static let decorative = 0.32   // non-text only (2.7:1)
        public static let hairline = 0.10
        public static let fill = 0.08
        public static let highlight = 0.06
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

    /// WCAG contrast of white at `alpha` composited on black.
    public static func contrastOnBlack(_ alpha: Double) -> Double {
        let c = alpha
        let lin = c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        return (lin + 0.05) / 0.05
    }
}
