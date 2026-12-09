import SwiftUI

public struct PlayingActions {
    public var playPause: () -> Void = {}
    public var next: () -> Void = {}
    public var previous: () -> Void = {}
    public var openMusic: () -> Void = {}
    public var openMusicSettings: () -> Void = {}
    public var startFocus: () -> Void = {}
    public var pauseFocus: () -> Void = {}
    public var resumeFocus: () -> Void = {}
    public var addMinutes: (Int) -> Void = { _ in }
    public var stopFocus: () -> Void = {}
    public var pickMinutes: (Int) -> Void = { _ in }
    public var pickStopwatch: () -> Void = {}
    public var pickSound: (String?) -> Void = { _ in }
    public var toggleShuffle: () -> Void = {}
    public var cycleRepeat: () -> Void = {}
    public var toggleFavorite: () -> Void = {}
    public var setVolume: (Double) -> Void = { _ in }
    public var pickOutput: (UInt32) -> Void = { _ in }
    public var setAppVolume: (String, Double) -> Void = { _, _ in }
    public var toggleAppMute: (String) -> Void = { _ in }
    /// The Music page appeared: read shuffle/repeat/like/volume fresh from the player.
    public var refreshControls: () -> Void = {}
    public init() {}
}

/// The Music page: big artwork, colour taken from the cover, and the controls. The scrubber is injected by the app.
public struct PlayingView: View {
    let model: PlayingModel
    let actions: PlayingActions
    let scrubber: AnyView
    let levels: [Float]?
    let palette: (primary: Color, secondary: Color)?
    let reduceMotion: Bool
    /// The per-app volume list is open.
    @ViewState private var appsOpen: Bool
    /// `appsOpen` starts the list open (snapshots).
    public init(model: PlayingModel, actions: PlayingActions = PlayingActions(), appsOpen: Bool = false,
                scrubber: AnyView = AnyView(EmptyView()),
                levels: [Float]? = nil, palette: (primary: Color, secondary: Color)? = nil, reduceMotion: Bool = false) {
        self.model = model; self.actions = actions; self.scrubber = scrubber
        self.levels = levels; self.palette = palette; self.reduceMotion = reduceMotion
        _appsOpen = ViewState(initialValue: appsOpen)
    }

    private var showApps: Bool { appsOpen && !model.apps.isEmpty }

    private func appsButton(tint: Color) -> some View {
        AppVolumeButton(count: model.apps.count, open: showApps, tint: tint) {
            withAnimation(.easeOut(duration: 0.18)) { appsOpen.toggle() }
        }
    }

    private func appsCard(tint: Color) -> some View {
        AppVolumeCard(apps: model.apps, tint: tint, set: actions.setAppVolume, toggleMute: actions.toggleAppMute)
            .transition(.opacity.combined(with: .offset(y: -6)))
    }

    public var body: some View {
        if let np = model.nowPlaying {
            let tint = ArtPalette.palette(for: model.artwork)?.primary
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 32) {
                    Group {
                        if model.needsPermission {
                            MusicPermissionNote(action: actions.openMusicSettings)
                                .frame(width: 214, height: 214).glass(radius: 16, padding: 0)
                        } else {
                            ArtworkView(image: model.artwork, size: 214, radius: 16)
                                // The cover's colour, as light falling from behind the artwork.
                                .shadow(color: (tint ?? .white).opacity(tint == nil ? 0.08 : 0.5), radius: 34, y: 14)
                                .id(np.title + np.artist)
                                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Label("Playing in \(np.source)", systemImage: Self.sourceSymbol(np.source))
                                .ptype(.meta).foregroundStyle(Ink.tertiary)
                            Spacer()
                            if let fav = model.controls.favorite {
                                IconToggle(symbol: fav ? "heart.fill" : "heart", on: fav, tint: tint ?? .white,
                                           label: fav ? "Remove from favourites" : "Add to favourites", action: actions.toggleFavorite)
                            }
                        }
                        .padding(.bottom, 8)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(np.title).font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.primary).lineLimit(2)
                            Text(np.artist).font(.system(size: 15)).foregroundStyle(Ink.secondary).lineLimit(1)
                            if !np.album.isEmpty { Text(np.album).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1) }
                        }
                        .id(np.title + np.artist)
                        .transition(.opacity)
                        Spacer(minLength: 10)
                        scrubber.tint(tint ?? .white)
                        if let e = np.elapsed, let r = np.remaining {
                            HStack { Text(e); Spacer(); Text(r) }.ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary)
                                .padding(.top, 2)
                        }
                        HStack(spacing: 0) {
                            if let shuffle = model.controls.shuffle {
                                IconToggle(symbol: "shuffle", on: shuffle, tint: tint ?? .white,
                                           label: shuffle ? "Shuffle on" : "Shuffle off", action: actions.toggleShuffle)
                            } else { Color.clear.frame(width: 28, height: 28) }
                            Spacer()
                            HStack(spacing: 34) {
                                MediaButton(symbol: "backward.fill", size: 20, action: actions.previous)
                                PlayButton(playing: np.isPlaying, tint: tint ?? .white, action: actions.playPause)
                                MediaButton(symbol: "forward.fill", size: 20, action: actions.next)
                            }
                            Spacer()
                            if let mode = model.controls.repeatMode {
                                IconToggle(symbol: mode == "one" ? "repeat.1" : "repeat", on: mode != "off", tint: tint ?? .white,
                                           label: mode == "off" ? "Repeat off" : (mode == "one" ? "Repeat one" : "Repeat all"),
                                           action: actions.cycleRepeat)
                            } else { Color.clear.frame(width: 28, height: 28) }
                        }
                        .padding(.top, 8)
                        HStack(spacing: 10) {
                            if let volume = model.controls.volume {
                                Image(systemName: "speaker.fill").font(.system(size: 10)).foregroundStyle(Ink.tertiary)
                                VolumeBar(value: volume, tint: tint ?? .white, set: actions.setVolume)
                                Image(systemName: "speaker.wave.3.fill").font(.system(size: 10)).foregroundStyle(Ink.tertiary)
                            } else { Spacer() }
                            if !model.apps.isEmpty { appsButton(tint: tint ?? .white).padding(.leading, 4) }
                            if !model.outputs.isEmpty {
                                OutputMenu(outputs: model.outputs, pick: actions.pickOutput).padding(.leading, 6)
                            }
                        }
                        .frame(height: 20)
                        .padding(.top, 10)
                    }
                    .frame(height: 230)
                    // The list rises from its button over the transport, leaving the volume row in view, so nothing
                    // else on the page moves.
                    .overlay(alignment: .bottom) {
                        if showApps { appsCard(tint: tint ?? .white).padding(.bottom, 36) }
                    }
                }
                .padding(.top, 14)
                Spacer(minLength: 0)
                VisualiserBand(levels: levels, colors: palette.map { ($0.primary, $0.secondary) },
                               playing: np.isPlaying, reduceMotion: reduceMotion)
                    .padding(.bottom, 6)   // the panel already pads 22 below its content; this leaves 14 from the edge
            }
            .animation(.easeInOut(duration: 0.35), value: np.title + np.artist)
            .onAppear(perform: actions.refreshControls)
        } else if !model.apps.isEmpty {
            // No song, but apps are making sound (a call, a game): keep the volumes one click away.
            VStack(spacing: 14) {
                EmptyState(symbol: "music.note", title: "Nothing playing",
                           text: "Other apps are making sound. Set each one's volume here.")
                    .frame(maxHeight: 150)
                HStack(spacing: 10) {
                    if let volume = model.systemVolume {
                        Image(systemName: "speaker.fill").font(.system(size: 10)).foregroundStyle(Ink.tertiary)
                        VolumeBar(value: volume, tint: .white, set: actions.setVolume)
                        Image(systemName: "speaker.wave.3.fill").font(.system(size: 10)).foregroundStyle(Ink.tertiary)
                    } else { Spacer() }
                    appsButton(tint: .white).padding(.leading, 4)
                }
                .frame(width: 420, height: 20)
                if showApps { appsCard(tint: .white).frame(width: 420) }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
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

/// A small symbol button that's lit (cover colour) when on: shuffle, repeat, like.
struct IconToggle: View {
    let symbol: String
    let on: Bool
    let tint: Color
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(on ? tint : Ink.tertiary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28, height: 28).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A thin volume bar you drag or click, in the cover's colour (drawn in the kit, so it matches the scrubber).
struct VolumeBar: View {
    let value: Double
    let tint: Color
    let set: (Double) -> Void
    @ViewState private var hover = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.hairline).frame(height: 4)
                Capsule().fill(tint).frame(width: max(4, w * value), height: 4)
                Circle().fill(Color.white).frame(width: hover ? 12 : 0, height: hover ? 12 : 0)
                    .offset(x: max(0, min(w - 12, w * value - 6)))
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in set(min(1, max(0, v.location.x / max(1, w)))) })
            .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { d in set(min(1, max(0, value + (d == .increment ? 0.1 : -0.1)))) }
    }
}

/// Where sound plays: a menu of the Mac's outputs, current one ticked.
struct OutputMenu: View {
    let outputs: [OutputModel]
    let pick: (UInt32) -> Void
    @Environment(\.perchSnapshotMode) private var snapshot
    private var icon: some View {
        Image(systemName: outputs.first(where: \.isCurrent)?.symbol ?? "airplayaudio")
            .font(.system(size: 13)).foregroundStyle(Ink.secondary).frame(width: 26, height: 22).contentShape(.rect)
    }
    var body: some View {
        if snapshot { icon } else {
            Menu {
                ForEach(outputs) { o in
                    Button { pick(o.id) } label: {
                        if o.isCurrent { Label(o.name, systemImage: "checkmark") } else { Text(o.name) }
                    }
                }
            } label: { icon }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .help("Play sound on…")
            .accessibilityLabel("Sound output: \(outputs.first(where: \.isCurrent)?.name ?? "unknown")")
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
