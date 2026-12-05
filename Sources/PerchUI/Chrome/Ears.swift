import SwiftUI
import AppKit

/// What shows beside the closed notch.
public enum EarsModel {
    case focus(text: String, paused: Bool, lastMinute: Bool, progress: Double)
    case music(artwork: NSImage?, playing: Bool, levels: [Float]?)
    case charging(percent: Int)
    case meeting(title: String, minutes: Int, color: Color)
}

public struct EarsView: View {
    let model: EarsModel
    let earWidth: CGFloat
    let animate: Bool
    let coverColour: Bool
    /// `coverColour`: the "Colour from album art" setting; off keeps the bars plain white.
    public init(model: EarsModel, earWidth: CGFloat = 80, animate: Bool = true, coverColour: Bool = true) {
        self.model = model; self.earWidth = earWidth; self.animate = animate; self.coverColour = coverColour
    }

    /// The music bars' colour: the cover's palette primary, or plain when the setting is off or there's no colour.
    public static func barTint(for art: NSImage?, coverColour: Bool) -> Color {
        coverColour ? ArtPalette.palette(for: art)?.primary ?? Ink.primary : Ink.primary
    }
    public var body: some View {
        HStack(spacing: 0) {
            Group {
                switch model {
                case .focus(_, let paused, let last, let progress):
                    MiniDial(progress: progress, paused: paused, lastMinute: last)
                case .music(let art, _, _):
                    // A new cover cross-fades over the old one (MusicController keeps the old until it arrives).
                    ZStack {
                        ArtworkView(image: art, size: 20, radius: 5)
                            .id(art.map(ObjectIdentifier.init))
                            .transition(.opacity)
                    }
                    .animation(animate ? .easeInOut(duration: 0.4) : nil, value: art)
                case .charging:
                    Image(systemName: "bolt.fill").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Ink.charging)
                case .meeting(_, _, let color):
                    Circle().fill(color).frame(width: 8, height: 8)
                }
            }
            .frame(width: earWidth - 12)
            Spacer(minLength: 0)
            Group {
                switch model {
                case .focus(let text, let paused, let last, _):
                    Text(text).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(last ? Ink.live : (paused ? Ink.secondary : Ink.primary))
                case .music(let art, let playing, let levels):
                    LevelBars(active: playing && animate, tint: Self.barTint(for: art, coverColour: coverColour), levels: levels,
                              tintFade: animate)
                case .charging(let percent):
                    Text("\(percent)%").font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(Ink.primary)
                case .meeting(_, let minutes, _):
                    Text("\(minutes) min").font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(Ink.secondary)
                }
            }
            .frame(width: earWidth - 12)
        }
        .padding(.horizontal, 6)
        .frame(maxHeight: .infinity)
    }
}

/// Three white bars that move while music plays.
public struct LevelBars: View {
    let active: Bool
    let tint: Color
    let levels: [Float]?
    let tintFade: Bool
    /// `tintFade`: a new tint (track change) fades in over 0.6 s, like the glow and the wash.
    public init(active: Bool, tint: Color = Ink.primary, levels: [Float]? = nil, tintFade: Bool = false) {
        self.active = active; self.tint = tint; self.levels = levels; self.tintFade = tintFade
    }

    /// Bar `i` reads the low, mid or high third of the spectrum.
    private func level(_ i: Int, _ levels: [Float]) -> Double {
        guard !levels.isEmpty else { return 0 }
        let idx = min(levels.count - 1, Int((Double(2 * i + 1) / 6 * Double(levels.count)).rounded(.down)))
        return Double(min(max(levels[idx], 0), 1))
    }
    public var body: some View {
        // The 12 Hz clock only drives the procedural motion; live levels redraw the bars on their own.
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !active || levels != nil)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .frame(width: 3, height: !active ? [6, 10, 7][i]
                               : (levels.map { 5 + 9 * level(i, $0) } ?? 5 + 9 * abs(sin(t * (2.6 + Double(i) * 0.9) + Double(i) * 1.7))))
                }
            }
            .frame(height: 16)
            // Scoped, so only the colour animates; bar heights keep following the levels directly.
            .animation(tintFade ? .easeInOut(duration: 0.6) : nil) { $0.foregroundStyle(tint) }
        }
    }
}

/// Small banner over a full-screen app when a meeting is about to start.
public struct BannerView: View {
    let title: String
    let time: String
    let hasJoin: Bool
    let join: () -> Void
    let dismiss: () -> Void
    public init(title: String, time: String, hasJoin: Bool, join: @escaping () -> Void = {}, dismiss: @escaping () -> Void = {}) {
        self.title = title; self.time = time; self.hasJoin = hasJoin; self.join = join; self.dismiss = dismiss
    }
    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "video.fill").font(.system(size: 13)).foregroundStyle(Ink.live)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(1)
                Text(time).ptype(.meta).monospacedDigit().foregroundStyle(Ink.secondary)
            }
            Spacer(minLength: 8)
            if hasJoin { PillButton("Join", style: .prominent, action: join) }
            PillButton("Dismiss", action: dismiss)
        }
        .padding(.horizontal, 16)
        .frame(width: 380, height: 64)
        .background(Ink.panel, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Ink.hairline))
    }
}
