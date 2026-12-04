import SwiftUI
import AppKit

/// What shows beside the closed notch.
public enum EarsModel {
    case focus(text: String, paused: Bool, lastMinute: Bool, progress: Double)
    case music(artwork: NSImage?, playing: Bool)
}

public struct EarsView: View {
    let model: EarsModel
    let earWidth: CGFloat
    let animate: Bool
    public init(model: EarsModel, earWidth: CGFloat = 80, animate: Bool = true) {
        self.model = model; self.earWidth = earWidth; self.animate = animate
    }
    public var body: some View {
        HStack(spacing: 0) {
            Group {
                switch model {
                case .focus(_, let paused, let last, let progress):
                    MiniDial(progress: progress, paused: paused, lastMinute: last)
                case .music(let art, _):
                    ArtworkView(image: art, size: 20, radius: 5)
                }
            }
            .frame(width: earWidth - 12)
            Spacer(minLength: 0)
            Group {
                switch model {
                case .focus(let text, let paused, let last, _):
                    Text(text).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(last ? Ink.live : (paused ? Ink.secondary : Ink.primary))
                case .music(let art, let playing):
                    LevelBars(active: playing && animate, tint: ArtTint.color(for: art) ?? Ink.primary)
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
    public init(active: Bool, tint: Color = Ink.primary) { self.active = active; self.tint = tint }
    public var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !active)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(tint)
                        .frame(width: 3, height: active ? 5 + 9 * abs(sin(t * (2.6 + Double(i) * 0.9) + Double(i) * 1.7)) : [6, 10, 7][i])
                }
            }
            .frame(height: 16)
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
