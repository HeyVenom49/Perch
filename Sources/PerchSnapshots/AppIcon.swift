import SwiftUI
import AppKit
import PerchUI

/// Writes Perch.iconset (all sizes macOS needs) for iconutil.
@MainActor func writeIconset(to dir: URL) {
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for base in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let px = CGFloat(base * scale)
            let r = ImageRenderer(content: PerchAppIcon().frame(width: 1024, height: 1024)
                .scaleEffect(px / 1024).frame(width: px, height: px))
            r.scale = 1
            guard let cg = r.cgImage, let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { continue }
            let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
            try? png.write(to: dir.appendingPathComponent(name))
        }
    }
    print("iconset written")
}
