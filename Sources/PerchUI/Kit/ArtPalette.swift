import SwiftUI
import AppKit
import PerchCore

/// The two accent colours of a cover (PerchCore.CoverPalette), read once per image and cached.
/// nil for colourless covers.
@MainActor public enum ArtPalette {
    private static var cache: [ObjectIdentifier: (primary: Color, secondary: Color)?] = [:]
    private static let side = 16

    public static func palette(for image: NSImage?) -> (primary: Color, secondary: Color)? {
        guard let image else { return nil }
        let key = ObjectIdentifier(image)
        if let hit = cache[key] { return hit }
        let result = compute(image)
        if cache.count > 64 { cache.removeAll() }
        cache[key] = result
        return result
    }

    private static func compute(_ image: NSImage) -> (primary: Color, secondary: Color)? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var px = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        let pixels = (0..<side * side).map { i in
            ArtworkTint.RGB(red: Double(px[i * 4]) / 255, green: Double(px[i * 4 + 1]) / 255, blue: Double(px[i * 4 + 2]) / 255)
        }
        guard let p = CoverPalette.make(pixels: pixels) else { return nil }
        return (Color(red: p.primary.red, green: p.primary.green, blue: p.primary.blue),
                Color(red: p.secondary.red, green: p.secondary.green, blue: p.secondary.blue))
    }
}
