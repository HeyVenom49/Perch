import SwiftUI

/// A small perched bird facing right, drawn as one silhouette in a 300×240 box (no system symbols).
public struct BirdShape: Shape {
    public init() {}
    public func path(in r: CGRect) -> Path {
        let sx = r.width / 300, sy = r.height / 240
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var p = Path()
        p.move(to: P(18, 150))                                              // tail tip
        p.addQuadCurve(to: P(108, 104), control: P(62, 112))                // back of tail to back
        p.addQuadCurve(to: P(196, 52), control: P(150, 62))                 // back up to nape
        p.addQuadCurve(to: P(250, 58), control: P(226, 30))                 // crown
        p.addLine(to: P(292, 76))                                           // beak tip
        p.addLine(to: P(252, 86))                                           // beak base
        p.addQuadCurve(to: P(236, 150), control: P(256, 120))               // throat / breast
        p.addQuadCurve(to: P(150, 196), control: P(214, 194))               // belly
        p.addQuadCurve(to: P(70, 170), control: P(104, 194))                // under-body
        p.addQuadCurve(to: P(18, 150), control: P(40, 162))                 // tail underside
        p.closeSubpath()
        // legs
        p.addRoundedRect(in: CGRect(origin: P(146, 190), size: CGSize(width: 9 * sx, height: 44 * sy)), cornerSize: CGSize(width: 4, height: 4))
        p.addRoundedRect(in: CGRect(origin: P(178, 186), size: CGSize(width: 9 * sx, height: 48 * sy)), cornerSize: CGSize(width: 4, height: 4))
        return p
    }
}

