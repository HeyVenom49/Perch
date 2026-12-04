import SwiftUI
import AppKit
import PerchCore

/// The focus dial: a 60-minute watch bezel. Lit ticks are the minutes left (or passed, for a stopwatch);
/// the knob marks the end. With no session running, turning it sets the length (1–60 min).
public struct BezelDial: View {
    let focus: FocusModel
    let idleMinutes: Int
    let idleStopwatch: Bool
    let size: CGFloat
    let setMinutes: ((Int) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(focus: FocusModel, idleMinutes: Int, idleStopwatch: Bool, size: CGFloat, setMinutes: ((Int) -> Void)? = nil) {
        self.focus = focus; self.idleMinutes = idleMinutes; self.idleStopwatch = idleStopwatch
        self.size = size; self.setMinutes = setMinutes
    }

    private var stopwatch: Bool { focus.isActive ? focus.isStopwatch : idleStopwatch }
    /// Minutes the knob points at (fractional while running, so it creeps smoothly).
    private var knobMinutes: Double {
        if focus.isActive { return min(60, focus.seconds / 60) }
        return Double(min(60, idleMinutes))
    }
    private var lit: Int {
        if focus.isActive { return FocusDial.litTicks(seconds: focus.seconds, stopwatch: focus.isStopwatch) }
        return idleStopwatch ? 0 : min(60, idleMinutes)
    }
    private var tint: Color { focus.lastMinute ? Ink.live : (focus.isPaused ? Ink.secondary : Ink.primary) }
    private var canTurn: Bool { setMinutes != nil && !focus.isActive && !idleStopwatch }

    public var body: some View {
        ZStack {
            ForEach(0..<60, id: \.self) { i in
                let major = i % 5 == 0
                Capsule()
                    .fill(i < lit ? tint : Ink.hairline)
                    .frame(width: major ? max(1.6, size * 0.016) : max(1.1, size * 0.009),
                           height: major ? size * 0.075 : max(3.5, size * 0.045))   // never thinner than a pixel on 1x screens
                    .offset(y: -size / 2 + size * 0.05)
                    .rotationEffect(.degrees(Double(i) * 6))
            }
            if size >= 140 {
                ForEach([0, 15, 30, 45], id: \.self) { m in
                    Text("\(m)").font(.system(size: size * 0.06, weight: .medium)).monospacedDigit().foregroundStyle(Ink.tertiary)
                        .offset(Self.point(minute: Double(m), radius: size / 2 - size * 0.14))
                }
            }
            if !stopwatch && !focus.isFinished {
                Circle().fill(tint).frame(width: size * 0.07, height: size * 0.07)
                    .shadow(color: tint.opacity(0.5), radius: size * 0.03)
                    .offset(y: -size / 2 + size * 0.05)
                    .rotationEffect(.degrees(knobMinutes * 6))
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: knobMinutes)
            }
            VStack(spacing: size * 0.02) {
                Text(focus.display).font(.system(size: size * (size >= 140 ? 0.17 : 0.22), weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(focus.lastMinute ? Ink.live : (focus.isPaused ? Ink.secondary : Ink.primary))
                    .contentTransition(.numericText(countsDown: !stopwatch))
                if let sub = subtitle {
                    Text(sub).font(.system(size: max(10, size * 0.07), weight: .medium)).foregroundStyle(Ink.tertiary).lineLimit(1)
                }
            }
        }
        .frame(width: size, height: size)
        .contentShape(.circle)
        .gesture(turn, including: canTurn ? .all : .none)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Focus timer")
        .accessibilityValue(focus.isActive ? "\(focus.display), \(subtitle ?? "")" : "\(idleMinutes) minutes")
        .accessibilityAdjustableAction { dir in
            guard canTurn, let setMinutes else { return }
            setMinutes(min(60, max(1, idleMinutes + (dir == .increment ? 1 : -1))))
        }
    }

    private var subtitle: String? {
        if focus.isFinished { return "Session complete" }
        if focus.isPaused { return "Paused" }
        if focus.isRunning { return focus.isStopwatch ? "Counting up" : focus.ends.map { "Ends \($0)" } }
        if idleStopwatch { return "Stopwatch" }
        return size >= 140 && setMinutes != nil ? "Turn to set" : nil
    }

    private var turn: some Gesture {
        DragGesture(minimumDistance: 0).onChanged { v in
            guard let setMinutes else { return }
            let a = FocusDial.angle(of: v.location, center: CGPoint(x: size / 2, y: size / 2))
            let m = FocusDial.minutes(atAngle: a, previous: min(60, idleMinutes))
            guard m != idleMinutes else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)   // a detent per minute
            setMinutes(m)
        }
    }

    /// Upright label position for minute `m` (0 at 12 o'clock, clockwise).
    static func point(minute m: Double, radius r: CGFloat) -> CGSize {
        let a = m / 60 * 2 * .pi
        return CGSize(width: r * sin(a), height: -r * cos(a))
    }
}

/// The dial in miniature for the ears beside the closed notch: an arc of the session left.
public struct MiniDial: View {
    let progress: Double
    let paused: Bool
    let lastMinute: Bool
    public init(progress: Double, paused: Bool, lastMinute: Bool) {
        self.progress = progress; self.paused = paused; self.lastMinute = lastMinute
    }
    public var body: some View {
        let tint = lastMinute ? Ink.live : (paused ? Ink.secondary : Ink.primary)
        // A tiny dial face: the filled wedge is the session left (a ring alone reads as a loading spinner).
        ZStack {
            Circle().strokeBorder(tint.opacity(0.55), lineWidth: 1.3)
            DialWedge(fraction: max(0, min(1, progress))).fill(tint).padding(3)
        }
        .frame(width: 15, height: 15)
    }
}

/// A pie slice from 12 o'clock, clockwise (matches the dial's lit ticks).
struct DialWedge: Shape {
    var fraction: Double
    var animatableData: Double { get { fraction } set { fraction = newValue } }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY)
        p.move(to: c)
        p.addArc(center: c, radius: r.width / 2, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// Apple Clock-style round button.
public struct RoundButton: View {
    let title: String
    let prominent: Bool
    let size: CGFloat
    let action: () -> Void
    @ViewState private var hover = false
    public init(_ title: String, prominent: Bool = false, size: CGFloat = 58, action: @escaping () -> Void = {}) {
        self.title = title; self.prominent = prominent; self.size = size; self.action = action
    }
    public var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: size * 0.24, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(prominent ? Color.black : Ink.primary)
                .frame(width: size, height: size)
                .background(prominent ? Color.white : Color.white.opacity(hover ? 0.18 : 0.12), in: .circle)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 2).padding(2.5).opacity(prominent ? 1 : 0))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// A small capsule choice ("25", "+5 min"); white when selected.
public struct Chip: View {
    let title: String
    let on: Bool
    let action: () -> Void
    @ViewState private var hover = false
    public init(_ title: String, on: Bool = false, action: @escaping () -> Void = {}) {
        self.title = title; self.on = on; self.action = action
    }
    public var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: on ? .semibold : .medium)).monospacedDigit().fixedSize()
                .foregroundStyle(on ? Color.black : (hover ? Ink.primary : Ink.secondary))
                .padding(.horizontal, 10).frame(height: 24)
                .background(on ? Color.white : Ink.fill, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
