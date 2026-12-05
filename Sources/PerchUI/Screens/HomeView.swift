import SwiftUI
import AppKit

public struct HomeActions {
    public var open: (Place) -> Void = { _ in }
    public var playPause: () -> Void = {}
    public var next: () -> Void = {}
    public var previous: () -> Void = {}
    public var openMusic: () -> Void = {}
    public var openMusicSettings: () -> Void = {}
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

/// Home: a grid of glass tiles — Music | Up next, Today | Focus, Shelf and Clips — each a door to its page.
/// Alert strips sit above the grid (snapshots; the app shows them above every place).
public struct HomeView: View {
    let model: HomeModel
    let actions: HomeActions
    public init(model: HomeModel, actions: HomeActions = HomeActions()) { self.model = model; self.actions = actions }

    static let gap: CGFloat = 10
    static let row: CGFloat = 84

    /// Black scrim over the cover at `t` (0 top … 1 bottom of the music tile).
    /// Clear down to 20%, 0.7 by the middle, 0.88 at the bottom, so the title stays readable on a white cover.
    public static func scrimAlpha(at t: Double) -> Double {
        if t <= 0.2 { return 0 }
        if t <= 0.5 { return 0.7 * (t - 0.2) / 0.3 }
        return 0.7 + 0.18 * (min(t, 1) - 0.5) / 0.5
    }
    static let scrimStops: [Gradient.Stop] = [0.2, 0.5, 1].map { .init(color: .black.opacity(scrimAlpha(at: $0)), location: $0) }
    /// Colour of the live bars on the Home music tile: plain, since Home tiles are slate (album colour stays on the notch and Music page).
    public static func musicBarTint(for art: NSImage?) -> Color { Ink.primary }
    /// The Today tile's line under "Today": the daily Plan / Wrap up nudge while it's waiting, else progress.
    public static func todaySubtitle(done: Int, total: Int, hint: String?) -> String {
        if let hint { return hint }
        return total == 0 ? "No tasks" : "\(done) of \(total) done"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let alert = model.alert { AlertStrip(alert: alert, actions: actions) }
            GeometryReader { g in
                let unit = (g.size.width - 2 * Self.gap) / 3.35
                HStack(alignment: .top, spacing: Self.gap) {
                    MusicTile(model: model, actions: actions).frame(width: unit * 1.35).frame(maxHeight: .infinity)
                    VStack(spacing: Self.gap) {
                        UpNextTile(state: model.upNext, then: model.upNextThen, actions: actions)
                        FocusTile(focus: model.focus, actions: actions)
                    }
                    .frame(width: unit)
                    VStack(spacing: Self.gap) {
                        TodayTile(model: model, actions: actions)
                        PeekTile(shelf: model.shelf, clips: model.clips, actions: actions)
                    }
                    .frame(width: unit)
                }
            }
            .frame(height: 2 * Self.row + Self.gap)
        }
    }
}

/// A tile that opens a page when tapped anywhere its buttons don't cover.
struct HomeTile<Content: View>: View {
    let title: String
    let open: () -> Void
    @ViewBuilder let content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glass(radius: 18, padding: 12)
            .contentShape(.rect(cornerRadius: 18))
            .onTapGesture(perform: open)
            .openable(title, open)
    }
}

extension View {
    /// VoiceOver and keyboard users can open the tile's page too (a tap gesture alone isn't exposed).
    func openable(_ title: String, _ open: @escaping () -> Void) -> some View {
        accessibilityElement(children: .contain)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: "Open \(title)", open)
    }
}

struct MusicTile: View {
    let model: HomeModel
    let actions: HomeActions
    var body: some View {
        if let np = model.nowPlaying {
            ZStack(alignment: .bottomLeading) {
                // The cover fills the tile without setting its size.
                Color.clear
                    .overlay {
                        if let art = model.artwork { Image(nsImage: art).resizable().aspectRatio(contentMode: .fill) }
                        else { Ink.glassFill }
                    }
                    .overlay(alignment: .top) {
                        if model.musicNeedsPermission {
                            MusicPermissionNote(action: actions.openMusicSettings).frame(height: 90)
                        }
                    }
                    .clipped()
                LinearGradient(stops: HomeView.scrimStops, startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .lastTextBaseline) {
                        Text(np.title).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(1)
                        Spacer(minLength: 6)
                        LevelBars(active: np.isPlaying, tint: HomeView.musicBarTint(for: model.artwork))
                    }
                    Text(np.artist).ptype(.meta).foregroundStyle(Ink.secondary).lineLimit(1)
                    if let p = np.progress { ProgressLine(progress: p, tint: Ink.primary).padding(.top, 6) }
                    HStack(spacing: 22) {
                        MediaButton(symbol: "backward.fill", action: actions.previous)
                        MediaButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 17, action: actions.playPause)
                        MediaButton(symbol: "forward.fill", action: actions.next)
                    }
                    .padding(.top, 4)
                }
                .padding(12)
            }
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
            .contentShape(.rect(cornerRadius: 18))
            .onTapGesture { actions.open(.playing) }
            .openable("Music", { actions.open(.playing) })
        } else {
            HomeTile(title: "Music", open: { actions.open(.playing) }) {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle("Music") { actions.open(.playing) }
                    Spacer(minLength: 0)
                    Image(systemName: "music.note").font(.system(size: 22)).foregroundStyle(Ink.decorative)
                    Text("Nothing playing").ptype(.body).foregroundStyle(Ink.secondary)
                    TextButton("Open Music", action: actions.openMusic)
                }
            }
        }
    }
}

struct UpNextTile: View {
    let state: UpNextState
    let then: String?
    let actions: HomeActions
    var body: some View {
        HomeTile(title: "Up next", open: { actions.open(.upNext) }) {
            VStack(alignment: .leading, spacing: 3) {
                switch state {
                case .event(let e):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Circle().fill(Color(hex: e.colorHex) ?? Ink.secondary).frame(width: 7, height: 7)
                        Text(e.title).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(1)
                    }
                    HStack(alignment: .center, spacing: 6) {
                        if e.isLive {
                            Circle().fill(Ink.live).frame(width: 6, height: 6)
                            Text("Now").ptype(.timer(20)).foregroundStyle(Ink.live)
                        } else {
                            Text(Format.countdown(e.relative)).ptype(.timer(20)).foregroundStyle(Ink.accentText).lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 4)
                        if let url = e.joinURL { PillButton("Join", style: .prominent) { actions.join(url) } }
                    }
                    if let then { Text(then).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1) }
                case .noneToday(let tomorrow):
                    Text("Up next").ptype(.sectionTitle).foregroundStyle(Ink.secondary)
                    Text("No more meetings").ptype(.body).foregroundStyle(Ink.secondary)
                    if let tomorrow { Text(tomorrow).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1) }
                case .access(.notDetermined):
                    Text("Up next").ptype(.sectionTitle).foregroundStyle(Ink.secondary)
                    Spacer(minLength: 0)
                    PillButton("Show my calendar", action: actions.requestCalendar)
                case .access:
                    Text("Calendar access is off.").ptype(.meta).foregroundStyle(Ink.secondary)
                    TextButton("Turn it on", action: actions.openPrivacy)
                }
            }
        }
    }
}

struct TodayTile: View {
    let model: HomeModel
    let actions: HomeActions
    var body: some View {
        HomeTile(title: "Today", open: { actions.open(.today) }) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 10) {
                    ProgressRing(done: model.todayDone, total: model.todayTotal, size: 30, lineWidth: 4, showsLabel: false)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Today").ptype(.sectionTitle).foregroundStyle(Ink.secondary)
                        let line = HomeView.todaySubtitle(done: model.todayDone, total: model.todayTotal, hint: model.dayHint)
                        if let hint = model.dayHint {
                            TextButton(line, symbol: hint.hasPrefix("Wrap") ? "moon" : "sun.horizon") { actions.open(.today) }
                        } else {
                            Text(line).ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary)
                        }
                    }
                }
                Spacer(minLength: 0)
                if let next = model.today.first {
                    TaskLine(next) { actions.toggleTask(next.id) }
                } else {
                    Button(action: actions.addTask) { PlaceholderRow(symbol: "plus", text: "Add task").contentShape(.rect) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

struct FocusTile: View {
    let focus: FocusModel
    let actions: HomeActions
    var body: some View {
        HomeTile(title: "Focus", open: { actions.open(.focus) }) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "timer").font(.system(size: 11)).foregroundStyle(Ink.secondary)
                    Text("Focus").ptype(.sectionTitle).foregroundStyle(Ink.secondary)
                }
                Spacer(minLength: 0)
                HStack(alignment: .center, spacing: 8) {
                    if focus.isActive {
                        Text(focus.display).ptype(.timer(22)).foregroundStyle(focus.lastMinute ? Ink.live : Ink.primary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 4)
                        if focus.isFinished {
                            PillButton("Done", style: .prominent, action: actions.stopFocus)
                        } else {
                            IconButton(symbol: focus.isPaused ? "play.fill" : "pause.fill",
                                       label: focus.isPaused ? "Resume" : "Pause",
                                       action: focus.isPaused ? actions.resumeFocus : actions.pauseFocus)
                            IconButton(symbol: "stop.fill", label: "Stop", action: actions.stopFocus)
                        }
                    } else {
                        Text(focus.idleLabel).ptype(.timer(18)).foregroundStyle(Ink.primary).lineLimit(1)
                        Spacer(minLength: 4)
                        PillButton("Start", symbol: "play.fill", style: .prominent, action: actions.startFocus)
                    }
                }
            }
        }
    }
}

/// Small round glass button with a symbol (Focus tile controls).
struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.primary)
                .frame(width: 28, height: 28).background(Color.white.opacity(0.14), in: .circle).contentShape(.circle)
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// Shelf | Clips: two halves, each opening its page, with a count and a peek.
struct PeekTile: View {
    let shelf: HomePeek
    let clips: HomePeek
    let actions: HomeActions
    var body: some View {
        HStack(spacing: 0) {
            half("Shelf", peek: shelf, empty: "tray") { actions.open(.shelf) }
            Rectangle().fill(Ink.hairline).frame(width: 1).padding(.vertical, 10)
            half("Clips", peek: clips, empty: "doc.on.clipboard") { actions.open(.clips) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.glassFill, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Ink.glassStroke, lineWidth: 1))
    }

    private func half(_ title: String, peek: HomePeek, empty symbol: String, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Text(title).ptype(.sectionTitle).foregroundStyle(Ink.secondary)
                    if peek.count > 0 { Text("\(peek.count)").ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary) }
                }
                Spacer(minLength: 0)
                if peek.images.isEmpty {
                    Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(Ink.decorative)
                } else {
                    HStack(spacing: -8) {
                        ForEach(Array(peek.images.enumerated()), id: \.offset) { _, img in
                            Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                                .frame(width: 26, height: 26).clipShape(.rect(cornerRadius: 6, style: .continuous))
                                .shadow(color: .black.opacity(0.4), radius: 3)
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(title)")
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
        .background(Ink.glassFill, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Ink.glassStroke, lineWidth: 1))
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
        .background(Ink.glassFill, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Ink.glassStroke, lineWidth: 1))
    }
}
