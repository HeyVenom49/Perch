import SwiftUI
import PerchUI

@MainActor enum S {
    static let date = "Friday 4 December"
    static let tasks = [TaskRowModel(title: "Send invoice to Riya", time: "11:00"),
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
    let busy = HomeModel(date: S.date, nowPlaying: S.song, artwork: Samples.art, focus: S.idleFocus, upNext: .event(S.meeting),
                         today: S.tasks, moreToday: 2, alert: nil)
    s.render("Home", "Home busy", note: "music, next meeting with Join, today's tasks", S.home(busy))

    var empty = busy; empty.nowPlaying = nil; empty.artwork = nil
    empty.upNext = .noneToday(tomorrow: "Tomorrow 09:30, Standup"); empty.today = []; empty.moreToday = 0
    s.render("Home", "Home quiet", note: "nothing playing, no more meetings, nothing left", S.home(empty))

    var noAccess = busy; noAccess.upNext = .access(.notDetermined)
    s.render("Home", "Home no calendar yet", S.home(noAccess))

    var live = busy; live.upNext = .event(EventModel(id: "2", title: "Standup", timeRange: "10:30 – 11:00", relative: "Now",
                                                     colorHex: "#34C759", joinURL: S.meeting.joinURL, isLive: true))
    s.render("Home", "Home meeting now", S.home(live))

    var focusing = busy; focusing.focus = FocusModel(display: "18:42", isActive: true, isRunning: true)
    s.render("Home", "Home focusing", note: "timer replaces the player; song shrinks to a row", S.home(focusing))

    var long = busy
    long.nowPlaying = NowPlayingModel(title: "Symphony No. 9 in D minor, Op. 125 \"Choral\": IV. Presto", artist: "Berliner Philharmoniker, Herbert von Karajan", isPlaying: true, progress: 0.7)
    long.upNext = .event(EventModel(id: "3", title: "Quarterly business review with the whole regional leadership team", timeRange: "14:30 – 16:00", relative: "In 3 h 48 min", colorHex: "#FF9F0A"))
    long.today = [TaskRowModel(title: "Prepare the detailed migration checklist for the new billing system before Monday", time: "11:00")] + S.tasks
    s.render("Home", "Home long text", note: "truncates, nothing overlaps", S.home(long))

    var alerting = busy
    alerting.alert = AlertModel(title: "Design sync", subtitle: "In 2 min, 14:30", isMeeting: true, hasJoin: true)
    s.render("Home", "Home with alert", S.home(alerting))

    s.render("Home", "Home large text", note: "Text size: Large", S.home(busy).environment(\.perchTextScale, 1.1))
}
