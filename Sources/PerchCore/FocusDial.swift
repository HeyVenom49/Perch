import Foundation
import CoreGraphics

/// The maths behind the focus dial: a 60-minute face, 0 at 12 o'clock, clockwise.
public enum FocusDial {
    /// The minute a drag points at, 1…60. Crossing 12 o'clock never wraps 60 ↔ 1: it pins to the end you came from.
    public static func minutes(atAngle degrees: Double, previous: Int) -> Int {
        let raw = Int((degrees.truncatingRemainder(dividingBy: 360) / 6).rounded())
        if raw == 0 || raw == 60 { return previous > 30 ? 60 : 1 }
        if previous >= 50 && raw <= 10 { return 60 }
        if previous <= 10 && raw >= 50 { return 1 }
        return min(60, max(1, raw))
    }

    /// Clockwise angle from 12 o'clock, 0..<360, for a point in view coordinates (y grows downward).
    public static func angle(of point: CGPoint, center: CGPoint) -> Double {
        let a = atan2(Double(point.x - center.x), Double(center.y - point.y)) * 180 / .pi
        return a < 0 ? a + 360 : a
    }

    /// How many minute ticks are lit: minutes left (a started minute counts) for a countdown,
    /// minutes passed within the current hour for a stopwatch.
    public static func litTicks(seconds: TimeInterval, stopwatch: Bool) -> Int {
        if stopwatch { return Int(seconds / 60) % 60 }
        return min(60, Int((seconds / 60).rounded(.up)))
    }
}
