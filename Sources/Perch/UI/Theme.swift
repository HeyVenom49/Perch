import SwiftUI

/// Perch's look: true black out of the notch, one warm "dawn" amber, greys for everything else.
enum Theme {
    static let amber = Color(red: 1.0, green: 0.71, blue: 0.28)        // #FFB547
    static let text = Color(white: 0.95)                                 // #F2F2F2
    static let secondary = Color(white: 0.60)                            // #9A9A9A
    static let hairline = Color(white: 0.165)                            // #2A2A2A
    static let surface = Color(white: 0.067)                             // #111111
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.82)

    /// Scales a point size by the user's text-size setting.
    @MainActor static func s(_ size: CGFloat) -> CGFloat { size * AppSettings.shared.panel.textScale }

    @MainActor static func numeral(size: CGFloat) -> Font {
        .system(size: s(size), weight: .medium, design: .rounded).monospacedDigit()
    }
}
