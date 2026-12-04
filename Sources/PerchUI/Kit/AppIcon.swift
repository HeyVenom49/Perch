import SwiftUI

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
public struct PerchAppIcon: View {
    public init() {}
    public var body: some View {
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


/// The app icon at any size (drawn on the 1024 grid, scaled).
public struct PerchIconImage: View {
    let size: CGFloat
    public init(size: CGFloat) { self.size = size }
    public var body: some View {
        PerchAppIcon().frame(width: 1024, height: 1024).scaleEffect(size / 1024).frame(width: size, height: size)
    }
}
