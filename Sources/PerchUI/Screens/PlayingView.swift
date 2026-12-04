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

/// The Music page: big artwork, colour taken from the cover, and the controls. The scrubber is injected by the app.
public struct PlayingView: View {
    let model: PlayingModel
    let actions: PlayingActions
    let scrubber: AnyView
    public init(model: PlayingModel, actions: PlayingActions = PlayingActions(), scrubber: AnyView = AnyView(EmptyView())) {
        self.model = model; self.actions = actions; self.scrubber = scrubber
    }

    public var body: some View {
        if let np = model.nowPlaying {
            let tint = ArtTint.color(for: model.artwork)
            ZStack(alignment: .topLeading) {
                HStack(alignment: .center, spacing: 32) {
                    ArtworkView(image: model.artwork, size: 214, radius: 16)
                        // The cover's colour, as light falling from behind the artwork.
                        .shadow(color: (tint ?? .white).opacity(tint == nil ? 0.08 : 0.5), radius: 34, y: 14)
                        .id(np.title + np.artist)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    VStack(alignment: .leading, spacing: 0) {
                        Label("Playing in \(np.source)", systemImage: Self.sourceSymbol(np.source))
                            .ptype(.meta).foregroundStyle(Ink.tertiary).padding(.bottom, 10)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(np.title).font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.primary).lineLimit(2)
                            Text(np.artist).font(.system(size: 15)).foregroundStyle(Ink.secondary).lineLimit(1)
                            if !np.album.isEmpty { Text(np.album).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1) }
                        }
                        .id(np.title + np.artist)
                        .transition(.opacity)
                        Spacer(minLength: 16)
                        scrubber.tint(tint ?? .white)
                        if let e = np.elapsed, let r = np.remaining {
                            HStack { Text(e); Spacer(); Text(r) }.ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary)
                                .padding(.top, 2)
                        }
                        HStack(spacing: 42) {
                            MediaButton(symbol: "backward.fill", size: 20, action: actions.previous)
                            PlayButton(playing: np.isPlaying, tint: tint ?? .white, action: actions.playPause)
                            MediaButton(symbol: "forward.fill", size: 20, action: actions.next)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                    }
                    .frame(height: 214)
                }
                .padding(.top, 14)
            }
            .animation(.easeInOut(duration: 0.35), value: np.title + np.artist)
        } else {
            EmptyState(symbol: "music.note", title: "Nothing playing",
                       text: "Play something in Music, Spotify or Brave and it shows up here.",
                       action: ("Open Music", actions.openMusic))
        }
    }

    static func sourceSymbol(_ source: String) -> String {
        switch source {
        case "Spotify": "dot.radiowaves.right"
        case "Brave": "globe"
        default: "music.note"
        }
    }
}

/// The big play/pause: a filled circle in the cover's colour (white when the cover has none).
struct PlayButton: View {
    let playing: Bool
    let tint: Color
    let action: () -> Void
    @ViewState private var pressed = false
    var body: some View {
        Button(action: action) {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.black)
                .contentTransition(.symbolEffect(.replace))
                .offset(x: playing ? 0 : 2)   // optical centre of the triangle
                .frame(width: 56, height: 56)
                .background(tint, in: .circle)
                .shadow(color: tint.opacity(0.35), radius: 12, y: 4)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "Pause" : "Play")
    }
}

/// The Focus page: the dial with its controls. The volume slider is injected by the app.
public struct FocusView: View {
    let model: PlayingModel
    let actions: PlayingActions
    let volume: AnyView
    public init(model: PlayingModel, actions: PlayingActions = PlayingActions(), volume: AnyView = AnyView(EmptyView())) {
        self.model = model; self.actions = actions; self.volume = volume
    }

    public var body: some View { focus.frame(maxWidth: .infinity) }

    // MARK: Focus

    private var focus: some View {
        let f = model.focus
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Focus").ptype(.heading).foregroundStyle(Ink.primary)
                Spacer()
                Text(status).ptype(.meta).foregroundStyle(Ink.tertiary)
            }
            HStack(alignment: .center, spacing: 40) {
                BezelDial(focus: f, idleMinutes: model.selectedMinutes, idleStopwatch: model.stopwatch, size: 230,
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
            .frame(maxWidth: .infinity)   // the dial and its controls sit centred on the page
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
