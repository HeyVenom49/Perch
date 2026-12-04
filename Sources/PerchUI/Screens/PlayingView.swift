import SwiftUI

public struct PlayingActions {
    public var playPause: () -> Void = {}
    public var next: () -> Void = {}
    public var previous: () -> Void = {}
    public var openMusic: () -> Void = {}
    public var startFocus: () -> Void = {}
    public var pauseFocus: () -> Void = {}
    public var resumeFocus: () -> Void = {}
    public var addMinutes: (Int) -> Void = { _ in }
    public var stopFocus: () -> Void = {}
    public var pickMinutes: (Int) -> Void = { _ in }
    public var pickStopwatch: () -> Void = {}
    public var pickSound: (String?) -> Void = { _ in }
    public init() {}
}

/// Music on the left, Focus on the right. The scrubber and volume slider are injected by the app.
public struct PlayingView: View {
    let model: PlayingModel
    let actions: PlayingActions
    let scrubber: AnyView
    let volume: AnyView
    public init(model: PlayingModel, actions: PlayingActions = PlayingActions(),
                scrubber: AnyView = AnyView(EmptyView()), volume: AnyView = AnyView(EmptyView())) {
        self.model = model; self.actions = actions; self.scrubber = scrubber; self.volume = volume
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            music.frame(width: 206, alignment: .topLeading)
            ColumnDivider().padding(.horizontal, 22)
            focus.frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    // MARK: Music (compact, so Focus has room for its dial)

    @ViewBuilder private var music: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Music").ptype(.heading).foregroundStyle(Ink.primary).padding(.bottom, 12)
            if let np = model.nowPlaying {
                ArtworkView(image: model.artwork, size: 112)
                VStack(alignment: .leading, spacing: 2) {
                    Text(np.title).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(1)
                    Text(np.artist).ptype(.meta).foregroundStyle(Ink.secondary).lineLimit(1)
                }
                .padding(.top, 12)
                scrubber.padding(.top, 8)
                if let e = np.elapsed, let r = np.remaining {
                    HStack { Text(e); Spacer(); Text(r) }.ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary)
                }
                HStack(spacing: 26) {
                    MediaButton(symbol: "backward.fill", size: 15, action: actions.previous)
                    MediaButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 22, action: actions.playPause)
                    MediaButton(symbol: "forward.fill", size: 15, action: actions.next)
                }
                .padding(.top, 6)
            } else {
                Message(text: "Nothing playing in Music or Spotify.") { TextButton("Open Music", action: actions.openMusic) }
            }
        }
    }

    // MARK: Focus

    private var focus: some View {
        let f = model.focus
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Focus").ptype(.heading).foregroundStyle(Ink.primary)
                Spacer()
                Text(status).ptype(.meta).foregroundStyle(Ink.tertiary)
            }
            HStack(alignment: .center, spacing: 24) {
                BezelDial(focus: f, idleMinutes: model.selectedMinutes, idleStopwatch: model.stopwatch, size: 186,
                          setMinutes: { actions.pickMinutes($0) })
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        if !f.isActive {
                            RoundButton("Start", prominent: true, size: 64, action: actions.startFocus)
                        } else if f.isFinished {
                            RoundButton("Done", prominent: true, action: actions.stopFocus)
                        } else {
                            RoundButton("Stop", action: actions.stopFocus)
                            RoundButton(f.isPaused ? "Resume" : "Pause", prominent: true,
                                        action: f.isPaused ? actions.resumeFocus : actions.pauseFocus)
                        }
                    }
                    if !f.isActive {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                ForEach(model.presets, id: \.self) { m in
                                    Chip("\(m)", on: !model.stopwatch && model.selectedMinutes == m) { actions.pickMinutes(m) }
                                }
                            }
                            Chip("Stopwatch", on: model.stopwatch, action: actions.pickStopwatch)
                        }
                    } else if !f.isStopwatch {
                        HStack(spacing: 6) {
                            Chip("+5 min") { actions.addMinutes(5) }
                            if !f.isFinished { Chip("+15 min") { actions.addMinutes(15) } }
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        SoundMenu(sounds: model.sounds, sound: model.sound, pick: actions.pickSound)
                        if model.sound != nil { volume.frame(width: 150) }
                    }
                }
            }
            .padding(.top, 12)
        }
    }

    private var status: String {
        if model.focus.isFinished { return "Session complete" }
        if model.focus.isPaused { return "Paused" }
        if model.focus.isRunning { return model.focus.isStopwatch ? "Counting up" : "Focusing" }
        return "Ready"
    }
}

/// "Rain ⌃⌄": the background sound, as a compact menu.
struct SoundMenu: View {
    let sounds: [String]
    let sound: String?
    let pick: (String?) -> Void
    @Environment(\.perchSnapshotMode) private var snapshot

    static func symbol(_ s: String?) -> String {
        switch s {
        case "Brown": "waveform"
        case "Pink": "waveform.path"
        case "Rain": "cloud.rain.fill"
        case "Ocean": "water.waves"
        default: "speaker.slash.fill"
        }
    }

    private var label: some View {
        HStack(spacing: 7) {
            Image(systemName: Self.symbol(sound)).font(.system(size: 12)).foregroundStyle(Ink.secondary).frame(width: 16)
            Text(sound ?? "No sound").ptype(.meta).foregroundStyle(Ink.secondary)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Ink.tertiary)
        }
        .contentShape(.rect)
    }

    var body: some View {
        if snapshot {
            label
        } else {
            Menu {
                Button { pick(nil) } label: { Label("No sound", systemImage: Self.symbol(nil)) }
                Divider()
                ForEach(sounds, id: \.self) { s in
                    Button { pick(s) } label: { Label(s, systemImage: Self.symbol(s)) }
                }
            } label: { label }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Background sound: \(sound ?? "none")")
        }
    }
}
