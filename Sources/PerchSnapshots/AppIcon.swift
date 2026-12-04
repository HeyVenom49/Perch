import SwiftUI
import AppKit
import PerchUI

// macOS icon grid: 1024 canvas, 824 squircle centred, continuous corners.
struct Squircle<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(width: 824, height: 824)
            .clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 185, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 2))
            .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
            .frame(width: 1024, height: 1024)
    }
}

/// The notch silhouette (flat top, inverse shoulders, rounded bottom).
struct IconNotchShape: Shape {
    var top: CGFloat = 22, bottom: CGFloat = 54
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: r.origin)
        p.addQuadCurve(to: CGPoint(x: r.minX + top, y: r.minY + top), control: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + top, y: r.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: r.minX + top + bottom, y: r.maxY), control: CGPoint(x: r.minX + top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top - bottom, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - top, y: r.maxY - bottom), control: CGPoint(x: r.maxX - top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - top, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// B: Perched — a small bird sitting on a perch under a dawn sky; the notch at the top.
struct PerchAppIcon: View {
    var body: some View {
        Squircle {
            ZStack {
                LinearGradient(colors: [Color(red: 0.99, green: 0.76, blue: 0.52), Color(red: 0.86, green: 0.52, blue: 0.50),
                                        Color(red: 0.36, green: 0.30, blue: 0.56), Color(red: 0.12, green: 0.13, blue: 0.28)],
                               startPoint: .bottom, endPoint: .top)
                IconNotchShape(top: 16, bottom: 40).fill(.black).frame(width: 330, height: 96).frame(maxHeight: .infinity, alignment: .top)
                Capsule().fill(Color(red: 0.10, green: 0.08, blue: 0.14)).frame(width: 560, height: 22).offset(y: 150)
                BirdShape().fill(Color(red: 0.10, green: 0.08, blue: 0.14)).frame(width: 330, height: 264).offset(x: 6, y: 20)
            }
        }
    }
}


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
