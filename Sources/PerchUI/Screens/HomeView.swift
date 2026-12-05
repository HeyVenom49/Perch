import SwiftUI
import AppKit

public struct HomeActions {
    public var open: (Place) -> Void = { _ in }
    public var playPause: () -> Void = {}
    public var next: () -> Void = {}
    public var previous: () -> Void = {}
    public var openMusic: () -> Void = {}
    public var join: (URL) -> Void = { _ in }
    public var toggleTask: (UUID) -> Void = { _ in }
    public var addTask: () -> Void = {}
    public var pauseFocus: () -> Void = {}
    public var resumeFocus: () -> Void = {}
    public var stopFocus: () -> Void = {}
    public var startFocus: () -> Void = {}
    public var alertPrimary: () -> Void = {}
    public var alertSnooze: () -> Void = {}
    public var alertDismiss: () -> Void = {}
    public var requestCalendar: () -> Void = {}
    public var openPrivacy: () -> Void = {}
    public init() {}
}

/// Home: Playing | Up next | Today, with an alert strip on top when something needs you.
public struct HomeView: View {
    let model: HomeModel
    let actions: HomeActions
    public init(model: HomeModel, actions: HomeActions = HomeActions()) { self.model = model; self.actions = actions }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let alert = model.alert { AlertStrip(alert: alert, actions: actions) }   // snapshots; the app shows it above every place
            HStack(alignment: .top, spacing: 0) {
                PlayingColumn(model: model, actions: actions).frame(width: 214, alignment: .topLeading)
                ColumnDivider(height: 120)
                UpNextColumn(state: model.upNext, then: model.upNextThen, actions: actions).frame(width: 150, alignment: .topLeading)
                ColumnDivider(height: 120)
                TodayColumn(rows: model.today, more: model.moreToday, dayHint: model.dayHint, actions: actions)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }
}

struct PlayingColumn: View {
    let model: HomeModel
    let actions: HomeActions
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // One column, two pages, each with its own title; the one showing leads.
            HStack(spacing: 14) {
                if model.focus.isActive {
                    SectionTitle("Focus") { actions.open(.focus) }
                    SectionTitle("Music") { actions.open(.playing) }
                } else {
                    SectionTitle("Music") { actions.open(.playing) }
                    SectionTitle("Focus") { actions.open(.focus) }
                }
            }
            if model.focus.isActive {
                FocusBlock(focus: model.focus, actions: actions)
                if let np = model.nowPlaying {
                    HStack(spacing: 8) {
                        ArtworkView(image: model.artwork, size: 28, radius: 6)
                        Text(np.title).ptype(.meta).foregroundStyle(Ink.secondary).lineLimit(1)
                        Spacer(minLength: 4)
                        Button(action: actions.playPause) {
                            Image(systemName: np.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 11))
                                .foregroundStyle(Ink.primary).frame(width: 20, height: 20).contentShape(.rect)
                        }.buttonStyle(.plain)
                    }
                }
            } else if let np = model.nowPlaying {
                let tint = ArtPalette.palette(for: model.artwork)?.primary
                HStack(alignment: .top, spacing: 14) {
                    ArtworkView(image: model.artwork, size: 76)
                        .shadow(color: (tint ?? .clear).opacity(0.45), radius: 14, y: 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(np.title).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(2)
                        Text(np.artist).ptype(.meta).foregroundStyle(Ink.secondary).lineLimit(1)
                        Spacer(minLength: 6)
                        if let p = np.progress {
                            Capsule().fill(Ink.hairline).frame(height: 3)
                                .overlay(alignment: .leading) {
                                    GeometryReader { g in Capsule().fill(tint ?? Ink.secondary).frame(width: g.size.width * p, height: 3) }
                                }
                                .frame(height: 3)
                        }
                        HStack(spacing: 20) {
                            MediaButton(symbol: "backward.fill", action: actions.previous)
                            MediaButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 17, action: actions.playPause)
                            MediaButton(symbol: "forward.fill", action: actions.next)
                        }
                        .padding(.top, 6)
                    }
                    .frame(height: 76)
                }
            } else {
                Text("Nothing playing").ptype(.body).foregroundStyle(Ink.secondary)
                TextButton("Open Music", action: actions.openMusic)
            }
            if !model.focus.isActive {
                // Always one click from a focus session.
                HStack(spacing: 8) {
                    // The label opens the Focus page (the dial sets any length); Start begins right away.
                    Button { actions.open(.focus) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "timer").font(.system(size: 12)).foregroundStyle(Ink.secondary)
                            Text("Focus \(model.focus.idleLabel)").ptype(.meta).foregroundStyle(Ink.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open Focus")
                    Spacer(minLength: 4)
                    PillButton("Start", symbol: "play.fill", action: actions.startFocus)
                }
                .padding(.top, 2)
            }
        }
    }
}

struct MediaButton: View {
    let symbol: String
    var size: CGFloat = 13
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).foregroundStyle(Ink.primary)
                .frame(width: 22, height: 22).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct FocusBlock: View {
    let focus: FocusModel
    let actions: HomeActions
    var body: some View {
        HStack(spacing: 16) {
            BezelDial(focus: focus, idleMinutes: 25, idleStopwatch: false, size: 96)
            HStack(spacing: 8) {
                if focus.isFinished {
                    RoundButton("Done", prominent: true, size: 44, action: actions.stopFocus)
                } else {
                    RoundButton("Stop", size: 44, action: actions.stopFocus)
                    RoundButton(focus.isPaused ? "Resume" : "Pause", prominent: true, size: 44,
                                action: focus.isPaused ? actions.resumeFocus : actions.pauseFocus)
                }
            }
        }
    }
}

struct UpNextColumn: View {
    let state: UpNextState
    var then: String? = nil
    let actions: HomeActions
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Up next") { actions.open(.upNext) }
            switch state {
            case .event(let e):
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Circle().fill(Color(hex: e.colorHex) ?? Ink.secondary).frame(width: 7, height: 7)
                        Text(e.title).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(2)
                    }
                    Text(e.timeRange).ptype(.meta).monospacedDigit().foregroundStyle(Ink.secondary)
                    if e.isLive {
                        HStack(spacing: 5) {
                            Circle().fill(Ink.live).frame(width: 6, height: 6)
                            Text("Now").ptype(.meta).foregroundStyle(Ink.live)
                        }
                    } else {
                        Text(e.relative).ptype(.meta).foregroundStyle(Ink.tertiary)
                    }
                    if let url = e.joinURL {
                        PillButton("Join", symbol: "video.fill", style: .prominent) { actions.join(url) }.padding(.top, 8)
                    }
                    if let then {
                        Text(then).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    }
                }
            case .noneToday(let tomorrow):
                Text("No more meetings today").ptype(.body).foregroundStyle(Ink.secondary)
                if let tomorrow { Text(tomorrow).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(2) }
            case .access(.notDetermined):
                Text("See your next meeting here, with a Join button.").ptype(.meta).foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                PillButton("Show my calendar", action: actions.requestCalendar)
            case .access:
                Text("Calendar access is off.").ptype(.meta).foregroundStyle(Ink.secondary)
                TextButton("Turn it on", action: actions.openPrivacy)
            }
        }
    }
}

struct TodayColumn: View {
    let rows: [TaskRowModel]
    let more: Int
    let dayHint: String?
    let actions: HomeActions
    private var hintSymbol: String { dayHint?.hasPrefix("Wrap") == true ? "moon" : "sun.horizon" }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Today") { actions.open(.today) }.padding(.bottom, 4)
            if rows.isEmpty {
                Text("Nothing left today").ptype(.body).foregroundStyle(Ink.secondary).frame(height: 26)
            }
            ForEach(rows) { r in TaskLine(r) { actions.toggleTask(r.id) } }
            if let hint = dayHint { TextButton(hint, symbol: hintSymbol) { actions.open(.today) } }
            Button(action: actions.addTask) { PlaceholderRow(symbol: "plus", text: "Add task").contentShape(.rect) }
                .buttonStyle(.plain)
            if more > 0 { TextButton("\(more) more") { actions.open(.today) } }
        }
    }
}

/// Meeting / task alert shown at the top of whatever place is open.
public struct AlertStrip: View {
    let alert: AlertModel
    let actions: HomeActions
    public init(alert: AlertModel, actions: HomeActions) { self.alert = alert; self.actions = actions }
    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: alert.isMeeting ? "video.fill" : "bell.fill")
                .font(.system(size: 13)).foregroundStyle(Ink.live)
            VStack(alignment: .leading, spacing: 1) {
                Text(alert.title).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(1)
                Text(alert.subtitle).ptype(.meta).foregroundStyle(Ink.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if alert.isMeeting {
                if alert.hasJoin { PillButton("Join", style: .prominent, action: actions.alertPrimary) }
                PillButton("Snooze 5 min", action: actions.alertSnooze)
            } else {
                PillButton("Done", style: .prominent, action: actions.alertPrimary)
                PillButton("Snooze 10 min", action: actions.alertSnooze)
            }
            Button(action: actions.alertDismiss) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.tertiary)
                    .frame(width: 22, height: 22).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Ink.fill, in: .rect(cornerRadius: 12, style: .continuous))
    }
}

public extension Color {
    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), s.hasPrefix("#"), s.count == 7 else { return nil }
        s.removeFirst()
        guard let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

/// A problem the person must know about (data can't be saved…), with Dismiss.
public struct NoticeStrip: View {
    let text: String
    let dismiss: () -> Void
    public init(text: String, dismiss: @escaping () -> Void) { self.text = text; self.dismiss = dismiss }
    public var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(Ink.live)
            Text(text).ptype(.meta).foregroundStyle(Ink.primary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            TextButton("Dismiss", action: dismiss)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Ink.fill, in: .rect(cornerRadius: 12, style: .continuous))
    }
}
