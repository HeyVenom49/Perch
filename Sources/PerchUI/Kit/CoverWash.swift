import SwiftUI

/// A faint wash of the cover's colour from the panel's top-left corner. Nothing when there is no colour.
public struct CoverWash: View {
    let color: Color?
    public init(color: Color?) { self.color = color }

    public var body: some View {
        GeometryReader { g in
            RadialGradient(colors: [(color ?? .clear).opacity(color == nil ? 0 : 0.42), .clear],
                           center: UnitPoint(x: 0.15, y: 0), startRadius: 0, endRadius: g.size.width * 0.6)
        }
        .animation(.easeInOut(duration: 0.6), value: color)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
