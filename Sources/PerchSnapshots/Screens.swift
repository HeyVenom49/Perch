import SwiftUI
import PerchUI
import PerchCore
import AppKit
import UniformTypeIdentifiers

@MainActor enum S {
    static let date = "Friday 4 December"
    static let tasks = [TaskRowModel(title: "Send the invoice", time: "11:00"),
                        TaskRowModel(title: "Review Q4 plan", carried: true),
                        TaskRowModel(title: "Call mom", time: "17:00")]
    static let song = NowPlayingModel(title: "Blinding Lights", artist: "The Weeknd", album: "After Hours", isPlaying: true,
                                      progress: 0.32, elapsed: "1:05", remaining: "-2:15")
    static let meeting = EventModel(id: "1", title: "Design sync", timeRange: "14:30 – 15:00", relative: "In 3 h 48 min",
                                    colorHex: "#5A9EFF", joinURL: URL(string: "https://meet.google.com/abc-defg-hij"))
    static let idleFocus = FocusModel(display: "25:00")
    static func home(_ m: HomeModel, _ place: Place = .home) -> some View {
        Stage(height: m.alert == nil ? 300 : 360) {
            PanelFrame(place: place, date: date) { HomeView(model: m) }
        }
    }
}

@MainActor func renderAllScreens(into s: Snapshots) {
    var busy = HomeModel(date: S.date, nowPlaying: S.song, artwork: Samples.art, focus: S.idleFocus, upNext: .event(S.meeting),
                         today: S.tasks, moreToday: 2, alert: nil, upNextThen: "Then 16:00, Standup")
    busy.todayDone = 2; busy.todayTotal = 5
    busy.shelf = HomePeek(count: 4, images: [NSWorkspace.shared.icon(for: .pdf), NSWorkspace.shared.icon(for: .png),
                                             NSWorkspace.shared.icon(for: .folder)])
    busy.clips = HomePeek(count: 6, images: [Samples.art].compactMap { $0 })
    s.render("Home", "Home busy", note: "music, next meeting with Join and the one after, today's tasks", S.home(busy))


    var empty = busy; empty.nowPlaying = nil; empty.artwork = nil
    empty.upNext = .noneToday(tomorrow: "Tomorrow 09:30, Standup"); empty.today = []; empty.moreToday = 0
    empty.todayDone = 0; empty.todayTotal = 0; empty.shelf = HomePeek(); empty.clips = HomePeek()
    s.render("Home", "Home quiet", note: "nothing playing, no more meetings, nothing left", S.home(empty))

    var silent = busy; silent.nowPlaying = nil; silent.artwork = nil
    s.render("Home", "Home nothing playing", note: "music tile offers Open Music; the rest unchanged", S.home(silent))

    var homeRefused = busy; homeRefused.artwork = nil; homeRefused.musicNeedsPermission = true
    s.render("Home", "Home music not allowed", S.home(homeRefused))

    var noAccess = busy; noAccess.upNext = .access(.notDetermined)
    s.render("Home", "Home no calendar yet", S.home(noAccess))

    var live = busy; live.upNext = .event(EventModel(id: "2", title: "Standup", timeRange: "10:30 – 11:00", relative: "Now",
                                                     colorHex: "#34C759", joinURL: S.meeting.joinURL, isLive: true))
    s.render("Home", "Home meeting now", S.home(live))

    var focusing = busy; focusing.focus = FocusModel(display: "18:42", isActive: true, isRunning: true, seconds: 1122, ends: "11:07")
    s.render("Home", "Home focusing", note: "Focus tile shows the live timer with pause and stop", S.home(focusing))

    var long = busy
    long.nowPlaying = NowPlayingModel(title: "Symphony No. 9 in D minor, Op. 125 \"Choral\": IV. Presto", artist: "Berliner Philharmoniker, Herbert von Karajan", isPlaying: true, progress: 0.7)
    long.upNext = .event(EventModel(id: "3", title: "Quarterly business review with the whole regional leadership team", timeRange: "14:30 – 16:00", relative: "In 3 h 48 min", colorHex: "#FF9F0A"))
    long.today = [TaskRowModel(title: "Prepare the detailed migration checklist for the new billing system before Monday", time: "11:00")] + S.tasks
    s.render("Home", "Home long text", note: "truncates, nothing overlaps", S.home(long))

    var alerting = busy
    alerting.alert = AlertModel(title: "Design sync", subtitle: "In 2 min, 14:30", isMeeting: true, hasJoin: true)
    s.render("Home", "Home with alert", S.home(alerting))

    s.render("Home", "Home large text", note: "Text size: Large", S.home(busy).environment(\.perchTextScale, 1.1))
    renderFullScreens(into: s)
    renderChrome(into: s)
    renderWelcome(into: s)
    renderSettings(into: s)
}

@MainActor func full<V: View>(_ place: Place, _ v: V) -> some View {
    Stage(height: 480) { PanelFrame(place: place, date: S.date, height: Place.today.height) { v } }
}

@MainActor func renderFullScreens(into s: Snapshots) {
    let day = { (h: String, ts: [TaskRowModel]) in (h, ts) }
    _ = day
    let todayModel = TodayModel(isWeek: false,
        today: S.tasks + [TaskRowModel(title: "Book dentist"), TaskRowModel(title: "Water plants", done: true)],
        inbox: [TaskRowModel(title: "Read Atomic Habits"), TaskRowModel(title: "Renew passport"), TaskRowModel(title: "Buy a birthday gift")],
        week: [], openCount: 4, card: nil)
    s.render("Today", "Today", full(.today, TodayView(model: todayModel)))
    var plan = todayModel
    plan.card = DayCardModel(kind: .plan, lines: ["11:05   Book dentist", "12:05   Review Q4 plan"], message: "Each gets 30 minutes and a reminder.")
    s.render("Today", "Today with Plan my day", full(.today, TodayView(model: plan)))
    var wrap = todayModel
    wrap.card = DayCardModel(kind: .wrapUp, lines: [], message: "You finished 3 tasks today. Still open: Book dentist, Call mom.")
    s.render("Today", "Today with Wrap up", full(.today, TodayView(model: wrap)))
    let weekModel = TodayModel(isWeek: true, today: [], inbox: todayModel.inbox,
        week: [WeekDayModel(day: DayKey(string: "2026-12-04")!, heading: "Today", tasks: S.tasks),
               WeekDayModel(day: DayKey(string: "2026-12-05")!, heading: "Tomorrow", tasks: [TaskRowModel(title: "Farmers market", time: "09:00")]),
               WeekDayModel(day: DayKey(string: "2026-12-06")!, heading: "Sunday 6 December", tasks: []),
               WeekDayModel(day: DayKey(string: "2026-12-07")!, heading: "Monday 7 December", tasks: [TaskRowModel(title: "Standup prep")])],
        openCount: 5, card: nil)
    s.render("Today", "Week", full(.today, TodayView(model: weekModel)))
    s.render("Today", "Today empty", full(.today, TodayView(model: TodayModel(isWeek: false, today: [], inbox: [], week: [], openCount: 0, card: nil))))

    let ev = { (t: String, r: String, c: String, join: Bool, live: Bool, loc: String?) in
        EventModel(id: t, title: t, timeRange: r, relative: "", colorHex: c, joinURL: join ? S.meeting.joinURL : nil, isLive: live, location: loc) }
    let upNext = UpNextModel(days: [
        ("Today", [ev("Standup", "10:30 – 11:00", "#34C759", true, true, nil), ev("Design sync", "14:30 – 15:00", "#5A9EFF", true, false, nil),
                   ev("Dentist", "17:30 – 18:00", "#FF9F0A", false, false, "Dental clinic, 2nd floor")]),
        ("Tomorrow", [ev("Farmers market", "09:00 – 10:00", "#FF9F0A", false, false, nil)]),
        ("Monday 7 December", [ev("Quarterly business review", "11:00 – 12:30", "#5A9EFF", true, false, nil)])], access: .granted)
    s.render("Up next", "Up next", full(.upNext, UpNextView(model: upNext)))
    s.render("Up next", "Up next no access yet", full(.upNext, UpNextView(model: UpNextModel(days: [], access: .notDetermined))))
    s.render("Up next", "Up next empty", full(.upNext, UpNextView(model: UpNextModel(days: [], access: .granted))))

    let playing = PlayingModel(nowPlaying: S.song, artwork: Samples.art, focus: FocusModel(display: "25:00"), selectedMinutes: 25,
                               stopwatch: false, sound: "Rain")
    var playingControls = playing
    playingControls.controls = MusicControlsModel(shuffle: false, repeatMode: "one", favorite: true, volume: 0.4)
    playingControls.outputs = [OutputModel(id: 1, name: "MacBook Pro Speakers", symbol: "laptopcomputer", isCurrent: true)]
    s.render("Playing", "Playing", full(.playing, PlayingView(model: playingControls,
        scrubber: AnyView(ProgressLine(progress: 0.32, tint: ArtPalette.palette(for: Samples.art)?.primary ?? .white)))))
    var colourful = playing; colourful.artwork = Samples.colourfulArt
    colourful.controls = MusicControlsModel(shuffle: true, repeatMode: "all", favorite: nil, volume: 0.62)
    colourful.outputs = [OutputModel(id: 1, name: "MacBook Pro Speakers", symbol: "laptopcomputer", isCurrent: false),
                         OutputModel(id: 2, name: "AirPods Pro", symbol: "airpods", isCurrent: true)]
    colourful.nowPlaying = NowPlayingModel(title: "Midnight City", artist: "M83", album: "Hurry Up, We're Dreaming", source: "Spotify",
                                           isPlaying: true, progress: 0.55, elapsed: "2:22", remaining: "-1:41")
    s.render("Playing", "Playing colourful cover", full(.playing, PlayingView(model: colourful,
        scrubber: AnyView(ProgressLine(progress: 0.55, tint: ArtPalette.palette(for: Samples.colourfulArt)?.primary ?? .white)))))
    func appIcon(_ path: String) -> NSImage? { NSWorkspace.shared.icon(forFile: path) }
    var withApps = colourful
    withApps.apps = [AppVolumeModel(id: "com.brave.Browser", name: "Brave", icon: appIcon("/Applications/Safari.app"), level: 0.4, muted: false, unavailable: false),
                     AppVolumeModel(id: "com.apple.Music", name: "Music", icon: appIcon("/System/Applications/Music.app"), level: 1, muted: false, unavailable: false),
                     AppVolumeModel(id: "us.zoom.xos", name: "Zoom", icon: appIcon("/System/Applications/FaceTime.app"), level: 0.7, muted: true, unavailable: false)]
    s.render("Playing", "Playing app volumes", note: "list open: Brave 40 %, Music 100 %, Zoom muted",
             full(.playing, PlayingView(model: withApps, appsOpen: true,
                  scrubber: AnyView(ProgressLine(progress: 0.55, tint: ArtPalette.palette(for: Samples.colourfulArt)?.primary ?? .white)))))
    var quietApps = withApps
    quietApps.nowPlaying = nil
    quietApps.systemVolume = 0.6
    quietApps.apps = Array(withApps.apps.suffix(1)) + [AppVolumeModel(id: "com.example.game", name: "Game", icon: appIcon("/System/Applications/Chess.app"),
                                                                       level: 1, muted: false, unavailable: true)]
    s.render("Playing", "Playing nothing, apps sound", note: "no song, a call and a game making sound; game's capture failed",
             full(.playing, PlayingView(model: quietApps, appsOpen: true)))
    let pal = ArtPalette.palette(for: Samples.colourfulArt)
    let levelsFixed: [Float] = (0..<24).map { 0.2 + 0.8 * Float(abs(sin(Double($0) * 0.55 + 0.4))) }
    s.render("Playing", "Playing visualiser", note: "band from fixed levels, cover colours",
             Stage(height: 480) {
                 PanelFrame(place: .playing, date: S.date, height: Place.playing.height) {
                     PlayingView(model: colourful, scrubber: AnyView(ProgressLine(progress: 0.55, tint: ArtPalette.palette(for: Samples.colourfulArt)?.primary ?? .white)),
                                 levels: levelsFixed, palette: pal)
                 }
             })
    var refused = playing; refused.artwork = nil; refused.needsPermission = true
    s.render("Playing", "Playing not allowed", note: "macOS refused: a note in the cover's place, opening Settings",
             full(.playing, PlayingView(model: refused)))
    var pausedColourful = colourful
    pausedColourful.nowPlaying?.isPlaying = false
    s.render("Playing", "Playing visualiser idle", note: "paused: flat, quiet bars",
             Stage(height: 480) {
                 PanelFrame(place: .playing, date: S.date, height: Place.playing.height) {
                     PlayingView(model: pausedColourful, scrubber: AnyView(ProgressLine(progress: 0.55, tint: ArtPalette.palette(for: Samples.colourfulArt)?.primary ?? .white)),
                                 levels: levelsFixed, palette: pal)
                 }
             })
    s.render("Playing", "Focus ready", full(.focus, FocusView(model: playing)))
    var running = playing; running.focus = FocusModel(display: "18:42", isActive: true, isRunning: true, seconds: 1122, ends: "11:07")
    s.render("Playing", "Focus running", full(.focus, FocusView(model: running)))
    var paused = playing; paused.focus = FocusModel(display: "18:42", isActive: true, isPaused: true, seconds: 1122)
    s.render("Playing", "Focus paused", full(.focus, FocusView(model: paused)))
    var last = playing; last.focus = FocusModel(display: "0:42", isActive: true, isRunning: true, lastMinute: true, seconds: 42, ends: "10:43")
    s.render("Playing", "Focus last minute", full(.focus, FocusView(model: last)))
    var done = playing; done.focus = FocusModel(display: "Done", isActive: true, isFinished: true)
    s.render("Playing", "Focus done", full(.focus, FocusView(model: done)))
    var watch = playing; watch.stopwatch = true
    watch.focus = FocusModel(display: "12:05", isActive: true, isRunning: true, isStopwatch: true, seconds: 725)
    s.render("Playing", "Focus stopwatch", full(.focus, FocusView(model: watch)))
    var nothing = playing; nothing.nowPlaying = nil; nothing.artwork = nil
    s.render("Playing", "Playing nothing", full(.playing, PlayingView(model: nothing)))

    var notes = NotesModel(days: [("2026-12-04", "Today", "Ideas for the Q4 review"),
                                  ("2026-12-03", "Yesterday", "Call notes with the vendor"),
                                  ("2026-12-01", "Tuesday 1 December", "Trip packing list")],
                           selected: "2026-12-04", words: 21)
    s.render("Notes", "Notes", full(.notes, NotesView(model: notes, editor: AnyView(NoteText("Ideas for the Q4 review\n\n- move pricing slide earlier\n- ask for the churn numbers\n- book room for Thursday")))))
    notes.days[0].preview = ""; notes.words = 0
    s.render("Notes", "Notes empty", full(.notes, NotesView(model: notes, editor: AnyView(NoteText("")))))

    let clips = [ClipModel(kind: .screenshot, preview: Samples.art, age: "2m"),
                 ClipModel(kind: .text("Can we move the design sync to 3? I have a clash with the vendor call."), age: "5m"),
                 ClipModel(kind: .link(host: "developer.apple.com", path: "/documentation/swiftui"), age: "12m"),
                 ClipModel(kind: .file(name: "Q4 plan.pdf"), preview: NSWorkspace.shared.icon(for: .pdf), age: "1h"),
                 ClipModel(kind: .text("The number is in the shared doc."), age: "2h"),
                 ClipModel(kind: .link(host: "github.com", path: "/apple/swift/pulls"), age: "3h")]
    s.render("Clips", "Clips", full(.clips, ClipsView(clips: clips, enabled: true)))
    s.render("Clips", "Clips one", note: "a single clip: large, with the hint beside it",
             full(.clips, ClipsView(clips: [clips[1]], enabled: true)))
    s.render("Clips", "Clips empty", full(.clips, ClipsView(clips: [], enabled: true)))
    s.render("Clips", "Clips off", full(.clips, ClipsView(clips: [], enabled: false)))

    let shelf = [ShelfItemModel(name: "Q4 plan.pdf", icon: NSWorkspace.shared.icon(for: .pdf), detail: "2.1 MB"),
                 ShelfItemModel(name: "Screenshot 2026-12-04 at 10.12.44.png", icon: NSWorkspace.shared.icon(for: .png), detail: "846 KB"),
                 ShelfItemModel(name: "Invoices", icon: NSWorkspace.shared.icon(for: .folder), detail: "Folder"),
                 ShelfItemModel(name: "Holiday photos.zip", icon: NSWorkspace.shared.icon(for: .zip), offline: true)]
    s.render("Shelf", "Shelf", full(.shelf, ShelfView(items: shelf, dragAll: AnyView(PillButton("Drag all", symbol: "square.stack.3d.up")))))
    let many = shelf + (1...6).map { ShelfItemModel(name: "Photo \($0).heic", icon: NSWorkspace.shared.icon(for: .heic), detail: "3.\($0) MB") }
    s.render("Shelf", "Shelf full", note: "more than a row: the grid scrolls, no drop area",
             full(.shelf, ShelfView(items: many, dragAll: AnyView(PillButton("Drag all", symbol: "square.stack.3d.up")))))
    s.render("Shelf", "Shelf empty", full(.shelf, ShelfView(items: [])))

    let insights = InsightsModel(doneToday: 3, doneWeek: 17, focusWeek: "4 h 20 min", streak: 6,
        bars: [("S", 2, false), ("M", 4, false), ("T", 3, false), ("W", 0, false), ("T", 5, false), ("F", 3, true), ("S", 0, false)].map { ($0.0, $0.1, $0.2) },
        bestHours: "between 10:00 and 12:00",
        focusBars: [("S", 30, false), ("M", 95, false), ("T", 50, false), ("W", 0, false), ("T", 120, false), ("F", 45, true), ("S", 0, false)].map { ($0.0, $0.1, $0.2) })
    s.render("Insights", "Insights", full(.insights, InsightsView(model: insights)))
}

@MainActor func closedNotch(_ ears: EarsModel, glow: Color? = nil, breathing: Bool = true, coverColour: Bool = true) -> some View {
    Stage(height: 110) {
        // Light from the cover, behind the notch and spilling out below it.
        NotchGlow(color: glow, width: 204 + 160, breathing: breathing).offset(y: 20).frame(maxHeight: .infinity, alignment: .top)
        EarsView(model: ears, animate: false, coverColour: coverColour)
            .frame(width: 204 + 160, height: 32)
            .background(Ink.panel, in: NotchPanelShape(top: 6, bottom: 10))
    }
}

@MainActor func renderChrome(into s: Snapshots) {
    s.render("Beside the notch", "Ears timer", closedNotch(.focus(text: "18:42", paused: false, lastMinute: false, progress: 0.75)))
    s.render("Beside the notch", "Ears timer last minute", closedNotch(.focus(text: "0:42", paused: false, lastMinute: true, progress: 0.03)))
    s.render("Beside the notch", "Ears music", closedNotch(.music(artwork: Samples.art, playing: true, levels: nil)))
    let glow = ArtPalette.palette(for: Samples.colourfulArt)
    s.render("Beside the notch", "Ears music glow", note: "soft light from the cover, below the notch",
             closedNotch(.music(artwork: Samples.colourfulArt, playing: true, levels: [0.3, 0.9, 0.5]), glow: glow?.primary))
    s.render("Beside the notch", "Ears music colour off", note: "Colour from album art off: white bars, no glow",
             closedNotch(.music(artwork: Samples.colourfulArt, playing: true, levels: [0.3, 0.9, 0.5]), coverColour: false))
    s.render("Beside the notch", "Ears music no art", note: "no cover: white bars, no glow",
             closedNotch(.music(artwork: nil, playing: true, levels: nil)))
    s.render("Beside the notch", "Ears charging", closedNotch(.charging(percent: 82)))
    s.render("Beside the notch", "Ears charging glow", note: "plugged in: a short, steady green glow",
             closedNotch(.charging(percent: 82), glow: Ink.charging, breathing: false))
    s.render("Beside the notch", "Ears meeting", closedNotch(.meeting(title: "Design sync", minutes: 5, color: Color(red: 0.35, green: 0.62, blue: 1))))
    s.render("Beside the notch", "Full-screen banner", Stage(height: 140) {
        BannerView(title: "Design sync", time: "In 2 min, 14:30", hasJoin: true).padding(.top, 44)
    })
}

@MainActor func renderWelcome(into s: Snapshots) {
    let feats = [
        WelcomeFeature(id: "calendar", title: "Calendar and meeting alerts", reason: "See what's next and join calls from the notch", symbol: "calendar", isOn: true),
        WelcomeFeature(id: "music", title: "Music and Spotify controls", reason: "Play, pause and skip, with album artwork", symbol: "music.note", isOn: true),
        WelcomeFeature(id: "clips", title: "Clips", reason: "Keep your recent copies and screenshots", symbol: "doc.on.clipboard", isOn: false),
        WelcomeFeature(id: "reminders", title: "Sync with Reminders", reason: "Your tasks on iPhone and Apple Watch", symbol: "checklist", isOn: false),
    ]
    for step in 0..<4 {
        s.render("Welcome", "Welcome step \(step + 1)", Stage(height: 480) {
            PanelFrame(place: .home, date: S.date, height: Place.today.height, showsNavigation: false) {
                WelcomeView(step: step, features: feats)
            }
        })
    }
}

@MainActor func renderSettings(into s: Snapshots) {
    var st = SettingsState()
    st.calendarAccess = .granted
    st.calendarLinks = [CalendarLinkRow(id: "a", name: "calendar.google.com"),
                        CalendarLinkRow(id: "b", name: "outlook.office365.com", error: "Couldn't reach this calendar. Check the link.")]
    st.remindersSync = .constant(true)
    st.remindersNote = "Last synced at 10:41."
    st.version = "1.0"
    for pane in SettingsPane.allCases {
        s.renderWindow("Settings", "Settings \(pane.rawValue)", dark: true, SettingsScreen(pane: .constant(pane), state: st))
    }
    var noted = st
    noted.visualiser = .constant(true)
    noted.visualiserNote = "Perch can't hear your Mac's audio. Allow it in System Settings → Privacy & Security → Screen & System Audio Recording."
    s.renderWindow("Settings", "Settings music with note", dark: true, SettingsScreen(pane: .constant(.music), state: noted))
    var brave = st; brave.braveExtensionFolder = URL(fileURLWithPath: "/tmp/BraveExtension")
    s.renderWindow("Settings", "Settings music brave", dark: true, SettingsScreen(pane: .constant(.music), state: brave))
    s.renderWindow("Settings", "Settings music brave no folder", dark: true, SettingsScreen(pane: .constant(.music), state: st))
    var notAllowed = st; notAllowed.musicPermissionNote = "Perch isn't allowed to control Music."
    s.renderWindow("Settings", "Settings music not allowed", dark: true, SettingsScreen(pane: .constant(.music), state: notAllowed))
    s.renderWindow("Settings", "Settings general light", dark: false, SettingsScreen(pane: .constant(.general), state: st))
}
