import SwiftUI

/// The open panel's calm slate background: a radial wash from the top-left corner.
public struct SlateWash: View {
    public init() {}
    public var body: some View {
        GeometryReader { g in
            RadialGradient(stops: [.init(color: Ink.Slate.corner, location: 0),
                                   .init(color: Ink.Slate.mid, location: 0.45),
                                   .init(color: Ink.Slate.edge, location: 1)],
                           center: .topLeading, startRadius: 0, endRadius: g.size.width * 1.1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

public extension View {
    /// A quiet glass tile: faint white fill and inner hairline, no blur.
    func glass(radius: CGFloat = 18, padding: CGFloat = 13) -> some View {
        self.padding(padding)
            .background(Ink.glassFill, in: .rect(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Ink.glassStroke, lineWidth: 1))
    }
}

/// Done out of total as a ring in the slate accent, with "done/total" in the middle.
public struct ProgressRing: View {
    let done: Int
    let total: Int
    let size: CGFloat
    let lineWidth: CGFloat
    let showsLabel: Bool
    public init(done: Int, total: Int, size: CGFloat = 48, lineWidth: CGFloat = 5, showsLabel: Bool = true) {
        self.done = done; self.total = total; self.size = size; self.lineWidth = lineWidth; self.showsLabel = showsLabel
    }

    /// 0…1; an empty day is an empty ring.
    public static func fraction(done: Int, total: Int) -> Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(done) / Double(total)))
    }

    public var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.14), lineWidth: lineWidth)
            Circle().trim(from: 0, to: Self.fraction(done: done, total: total))
                .stroke(Ink.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if showsLabel && total > 0 {
                Text("\(done)/\(total)").ptype(.itemTitle).monospacedDigit().foregroundStyle(Ink.primary)
                    .minimumScaleFactor(0.6).lineLimit(1).padding(lineWidth + 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(total > 0 ? "\(done) of \(total) done" : "No tasks")
    }
}

/// In the cover's place when macOS doesn't let Perch control the player.
public struct MusicPermissionNote: View {
    let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }
    public var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: "lock.fill").font(.system(size: 18)).foregroundStyle(Ink.secondary)
                Text("Allow music controls in Settings").ptype(.meta).foregroundStyle(Ink.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Perch isn't allowed to control this player. Open Settings.")
    }
}
