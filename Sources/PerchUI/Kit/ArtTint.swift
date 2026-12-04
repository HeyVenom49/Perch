import SwiftUI
import AppKit
import CoreImage
import PerchCore

/// The accent colour of a cover: its average colour, made usable on black (PerchCore.ArtworkTint).
/// Read once per image and cached; nil for colourless covers (the UI stays white).
@MainActor public enum ArtTint {
    private static var cache: [ObjectIdentifier: Color?] = [:]
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    public static func color(for image: NSImage?) -> Color? {
        guard let image else { return nil }
        let key = ObjectIdentifier(image)
        if let hit = cache[key] { return hit }
        let c = compute(image)
        if cache.count > 64 { cache.removeAll() }
        cache[key] = c
        return c
    }

    private static func compute(_ image: NSImage) -> Color? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let ci = CIImage(cgImage: cg)
        guard let f = CIFilter(name: "CIAreaAverage",
                               parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)]),
              let out = f.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        context.render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        guard let t = ArtworkTint.tint(averageRed: Double(px[0]) / 255, green: Double(px[1]) / 255, blue: Double(px[2]) / 255)
        else { return nil }
        return Color(red: t.red, green: t.green, blue: t.blue)
    }
}
