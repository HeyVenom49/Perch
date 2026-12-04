import Foundation

/// Two accent colours of a cover, both usable on black.
public struct CoverPalette: Equatable, Sendable {
    public var primary: ArtworkTint.RGB
    public var secondary: ArtworkTint.RGB

    private static let bins = 12
    private static let minValue = 0.18
    private static let minChroma = 0.08

    /// `pixels` is a downsampled cover (e.g. 16×16). nil when the cover has no real colour.
    public static func make(pixels: [ArtworkTint.RGB]) -> CoverPalette? {
        var weight = [Double](repeating: 0, count: bins)
        var sum = [(r: Double, g: Double, b: Double)](repeating: (0, 0, 0), count: bins)
        for p in pixels {
            let mx = max(p.red, p.green, p.blue), mn = min(p.red, p.green, p.blue)
            // Near-black pixels with a slight cast look "saturated" by (mx-mn)/mx and, once lifted to a
            // legible value, turn dark covers green. Ignore anything too dark or too close to grey, and
            // weight by chroma so real colour outvotes tinted shadows.
            guard mx >= minValue else { continue }
            let chroma = mx - mn
            guard chroma >= minChroma, chroma / mx >= 0.15 else { continue }
            let bin = min(bins - 1, Int(ArtworkTint.hue(p.red, p.green, p.blue) * Double(bins)))
            let w = chroma
            weight[bin] += w
            sum[bin] = (sum[bin].r + p.red * w, sum[bin].g + p.green * w, sum[bin].b + p.blue * w)
        }
        guard let top = weight.indices.max(by: { weight[$0] < weight[$1] }), weight[top] > 0 else { return nil }

        func colour(_ bin: Int) -> ArtworkTint.RGB {
            let w = weight[bin]
            let r = sum[bin].r / w, g = sum[bin].g / w, b = sum[bin].b / w
            let mx = max(r, g, b), mn = min(r, g, b)
            let (s, v) = ArtworkTint.legible(saturation: mx > 0 ? (mx - mn) / mx : 0, value: mx)
            return ArtworkTint.hsv(ArtworkTint.hue(r, g, b), s, v)
        }
        func distance(_ a: Int, _ b: Int) -> Int { let d = abs(a - b); return min(d, bins - d) }

        let primary = colour(top)
        let other = weight.indices.filter { weight[$0] > 0 && distance($0, top) >= 2 }
            .max(by: { weight[$0] < weight[$1] })
        if let other { return CoverPalette(primary: primary, secondary: colour(other)) }

        // Single-colour cover: a lighter or darker shade of the primary. The shift is 0.12 (not 0.15)
        // so both shades stay inside the legible 0.7...0.95 value range.
        let v = max(primary.red, primary.green, primary.blue)
        let mn = min(primary.red, primary.green, primary.blue)
        let nv = v + 0.12 <= 0.95 ? v + 0.12 : v - 0.12
        let s = v > 0 ? (v - mn) / v : 0
        return CoverPalette(primary: primary,
                            secondary: ArtworkTint.hsv(ArtworkTint.hue(primary.red, primary.green, primary.blue), s, nv))
    }
}
