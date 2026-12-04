import SwiftUI
import PerchCore

/// A row of soft bars along the bottom of the Music page, moving with the sound.
public struct VisualiserBand: View {
    let levels: [Float]?
    let colors: (Color, Color)?
    let playing: Bool
    let reduceMotion: Bool

    static let bars = 24
    static let height: CGFloat = 70

    public init(levels: [Float]?, colors: (Color, Color)?, playing: Bool, reduceMotion: Bool) {
        self.levels = levels; self.colors = colors; self.playing = playing; self.reduceMotion = reduceMotion
    }

    public var body: some View {
        Group {
            if !playing {
                band(Array(repeating: 0.12, count: Self.bars), fill: AnyShapeStyle(Ink.decorative))
            } else if let levels {
                band(Self.resample(levels), fill: AnyShapeStyle(gradient))
            } else {
                TimelineView(.animation(minimumInterval: 1 / (reduceMotion ? 8 : 30))) { ctx in
                    band(SpectrumShaper.procedural(bands: Self.bars, time: ctx.date.timeIntervalSinceReferenceDate),
                         fill: AnyShapeStyle(gradient))
                }
            }
        }
        .frame(height: Self.height)
        .accessibilityHidden(true)
    }

    private var gradient: LinearGradient {
        let top = colors?.1 ?? .white, bottom = colors?.0 ?? .white.opacity(0.6)
        return LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }

    private func band(_ values: [Float], fill: AnyShapeStyle) -> some View {
        Rectangle().fill(fill)
            .mask(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<values.count, id: \.self) { i in
                        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                            .frame(height: max(2, Self.height * CGFloat(min(max(values[i], 0), 1))))
                    }
                }
            }
    }

    /// Any number of bands in, exactly `bars` out.
    static func resample(_ v: [Float]) -> [Float] {
        guard !v.isEmpty else { return Array(repeating: 0.12, count: bars) }
        return (0..<bars).map { v[min(v.count - 1, $0 * v.count / bars)] }
    }
}
