import SwiftUI

public struct PlayingActions {
    public var playPause: () -> Void = {}
    public var next: () -> Void = {}
    public var previous: () -> Void = {}
    public var openMusic: () -> Void = {}
    public var startFocus: () -> Void = {}
    public var pauseFocus: () -> Void = {}
    public var resumeFocus: () -> Void = {}
    public var addFive: () -> Void = {}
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
            VStack(alignment: .leading, spacing: 0) {
                Text("Music").ptype(.heading).foregroundStyle(Ink.primary).padding(.bottom, 12)
                if let np = model.nowPlaying {
                    HStack(alignment: .top, spacing: 18) {
                        ArtworkView(image: model.artwork, size: 150)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(np.title).ptype(.heading).foregroundStyle(Ink.primary).lineLimit(2)
                            Text(np.artist).ptype(.body).foregroundStyle(Ink.secondary).lineLimit(1)
                            if !np.album.isEmpty { Text(np.album).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1) }
                            Spacer(minLength: 10)
                            scrubber
                            if let e = np.elapsed, let r = np.remaining {
                                HStack { Text(e); Spacer(); Text(r) }.ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary)
                            }
                            HStack(spacing: 26) {
                                MediaButton(symbol: "backward.fill", size: 15, action: actions.previous)
                                MediaButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 22, action: actions.playPause)
                                MediaButton(symbol: "forward.fill", size: 15, action: actions.next)
                            }
                            .padding(.top, 8)
                        }
                        .frame(height: 150)
                    }
                } else {
                    Message(text: "Nothing playing in Music or Spotify.") { TextButton("Open Music", action: actions.openMusic) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            ColumnDivider()

            VStack(alignment: .leading, spacing: 0) {
                Text("Focus").ptype(.heading).foregroundStyle(Ink.primary).padding(.bottom, 8)
                Text(model.focus.display).ptype(.timer(48))
                    .foregroundStyle(model.focus.lastMinute ? Ink.live : (model.focus.isPaused ? Ink.secondary : Ink.primary))
                Text(status).ptype(.meta).foregroundStyle(Ink.tertiary).padding(.bottom, 10)
                HStack(spacing: 8) {
                    if !model.focus.isActive {
                        PillButton("Start", symbol: "play.fill", style: .prominent, action: actions.startFocus)
                    } else if model.focus.isFinished {
                        PillButton("+5 min", action: actions.addFive)
                        PillButton("Done", style: .prominent, action: actions.stopFocus)
                    } else {
                        PillButton(model.focus.isPaused ? "Resume" : "Pause", symbol: model.focus.isPaused ? "play.fill" : "pause.fill",
                                   style: .prominent, action: model.focus.isPaused ? actions.resumeFocus : actions.pauseFocus)
                        if !model.focus.isStopwatch { PillButton("+5 min", action: actions.addFive) }
                        PillButton("Stop", action: actions.stopFocus)
                    }
                }
                .padding(.bottom, 16)
                if !model.focus.isActive {
                    // A custom length shows as its own choice; − / + step it by 5 minutes (1–180).
                    let custom = model.presets.contains(model.selectedMinutes) ? [] : ["\(model.selectedMinutes)"]
                    ChoiceRow(label: "Length", options: model.presets.map { "\($0)" } + custom + ["Stopwatch"],
                              selected: model.stopwatch ? "Stopwatch" : "\(model.selectedMinutes)") { o in
                        if o == "Stopwatch" { actions.pickStopwatch() } else if let m = Int(o) { actions.pickMinutes(m) }
                    }
                    HStack(spacing: 12) {
                        Text("").frame(width: 46)
                        TextButton("−5 min") { actions.pickMinutes(max(1, model.selectedMinutes - 5)) }
                        TextButton("+5 min") { actions.pickMinutes(min(180, model.selectedMinutes + 5)) }
                    }
                    .frame(height: 20)
                }
                ChoiceRow(label: "Sound", options: ["Off"] + model.sounds, selected: model.sound ?? "Off") { o in
                    actions.pickSound(o == "Off" ? nil : o)
                }
                volume.padding(.top, 6)
            }
            .frame(width: 262, alignment: .topLeading)
        }
    }

    private var status: String {
        if model.focus.isFinished { return "Session complete" }
        if model.focus.isPaused { return "Paused" }
        if model.focus.isRunning { return model.focus.isStopwatch ? "Counting up" : "Focusing" }
        return model.stopwatch ? "Stopwatch" : "\(model.selectedMinutes) minute session"
    }
}

/// "Length  15 25 45 60 Stopwatch" — words as choices, selected in white.
struct ChoiceRow: View {
    let label: String
    let options: [String]
    let selected: String
    let pick: (String) -> Void
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).ptype(.meta).foregroundStyle(Ink.tertiary).frame(width: 46, alignment: .leading)
            ForEach(options, id: \.self) { o in
                Button { pick(o) } label: {
                    Text(o).ptype(.meta).monospacedDigit()
                        .fontWeight(o == selected ? .semibold : .regular)
                        .foregroundStyle(o == selected ? Ink.primary : Ink.secondary)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 24)
    }
}
