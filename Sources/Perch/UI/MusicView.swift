import SwiftUI
import PerchCore

struct MusicView: View {
    @Environment(MusicController.self) private var music
    @ViewState private var scrubbing: Double?

    var body: some View {
        if let np = music.nowPlaying {
            HStack(spacing: 22) {
                ArtworkView(image: music.artwork, size: 150)
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(np.title).font(.system(size: Theme.s(18), weight: .semibold)).foregroundStyle(Theme.text).lineLimit(2)
                        Text([np.artist, np.album].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary).lineLimit(1)
                        Text(np.app.displayName.uppercased()).font(.system(size: Theme.s(9), weight: .semibold)).tracking(1.2)
                            .foregroundStyle(Theme.secondary.opacity(0.7)).padding(.top, 2)
                    }
                    if let duration = np.duration, duration > 0 {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            let pos = scrubbing ?? np.position(at: ctx.date) ?? 0
                            VStack(spacing: 2) {
                                Slider(value: Binding(get: { pos }, set: { scrubbing = $0 }), in: 0...duration) { editing in
                                    if !editing, let s = scrubbing { music.seek(to: s); scrubbing = nil }
                                }
                                .controlSize(.small).tint(Theme.amber)
                                HStack {
                                    Text(Self.time(pos)); Spacer(); Text("-" + Self.time(max(0, duration - pos)))
                                }
                                .font(Theme.numeral(size: 10)).foregroundStyle(Theme.secondary)
                            }
                        }
                    }
                    HStack(spacing: 18) {
                        ControlButton(symbol: "backward.fill", size: 16) { music.previous() }
                        ControlButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 22, prominent: true) { music.playPause() }
                        ControlButton(symbol: "forward.fill", size: 16) { music.next() }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
            .onAppear { music.refreshPosition() }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "music.note").font(.system(size: 28)).foregroundStyle(Theme.secondary.opacity(0.6))
                Text("Nothing playing in Music or Spotify.").font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    static func time(_ s: TimeInterval) -> String {
        let t = Int(s)
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }
}

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Theme.surface
                    Image(systemName: "music.note").font(.system(size: size * 0.3)).foregroundStyle(Theme.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size > 40 ? 10 : 4))
    }
}

struct ControlButton: View {
    let symbol: String
    let size: CGFloat
    var prominent = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold))
                .foregroundStyle(prominent ? .black : Theme.text)
                .frame(width: prominent ? 44 : 32, height: prominent ? 44 : 32)
                .background(prominent ? Theme.amber : .clear, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
    }
}
