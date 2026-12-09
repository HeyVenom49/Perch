import Foundation
import AppKit
import PerchCore

/// Where you are in the panel.
public enum Place: String, CaseIterable, Sendable {
    case home, today, upNext, playing, focus, notes, clips, shelf, insights

    public var title: String {
        switch self {
        case .home: "Home"; case .today: "Today"; case .upNext: "Up next"; case .playing: "Music"; case .focus: "Focus"
        case .notes: "Notes"; case .clips: "Clips"; case .shelf: "Shelf"; case .insights: "Insights"
        }
    }
    /// ⌘1…⌘9
    public var shortcut: Int { Place.allCases.firstIndex(of: self)! + 1 }
    /// Full views use a fixed height; Home hugs its content (~205 pt, more with an alert).
    public var height: CGFloat { self == .home ? 205 : 380 }
    /// Quiet words at the top right.
    public static let topWords: [Place] = [.notes, .clips, .shelf, .insights]

    /// Maps perch://open?tab= names (old and new) to places.
    public static func from(tab: String?) -> Place? {
        guard let t = tab?.lowercased() else { return nil }
        switch t {
        case "tasks", "today": return .today
        case "calendar", "upnext", "up-next": return .upNext
        case "music", "playing": return .playing
        case "focus", "timer": return .focus
        default: return Place(rawValue: t)
        }
    }
}

public struct TaskRowModel: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var time: String?
    public var carried: Bool
    public var done: Bool
    public init(id: UUID = UUID(), title: String, time: String? = nil, carried: Bool = false, done: Bool = false) {
        self.id = id; self.title = title; self.time = time; self.carried = carried; self.done = done
    }
}

public struct EventModel: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var timeRange: String
    public var relative: String
    public var colorHex: String?
    public var joinURL: URL?
    public var isLive: Bool
    public var isAllDay: Bool
    public var location: String?
    public init(id: String, title: String, timeRange: String, relative: String, colorHex: String? = nil,
                joinURL: URL? = nil, isLive: Bool = false, isAllDay: Bool = false, location: String? = nil) {
        self.id = id; self.title = title; self.timeRange = timeRange; self.relative = relative; self.colorHex = colorHex
        self.joinURL = joinURL; self.isLive = isLive; self.isAllDay = isAllDay; self.location = location
    }
}

public struct NowPlayingModel: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var source: String          // "Music" / "Spotify"
    public var isPlaying: Bool
    public var progress: Double?       // 0…1
    public var elapsed: String?
    public var remaining: String?
    public init(title: String, artist: String, album: String = "", source: String = "Music", isPlaying: Bool,
                progress: Double? = nil, elapsed: String? = nil, remaining: String? = nil) {
        self.title = title; self.artist = artist; self.album = album; self.source = source; self.isPlaying = isPlaying
        self.progress = progress; self.elapsed = elapsed; self.remaining = remaining
    }
}

public struct FocusModel: Equatable, Sendable {
    public var display: String
    public var isActive: Bool
    public var isRunning: Bool
    public var isPaused: Bool
    public var isFinished: Bool
    public var isStopwatch: Bool
    public var lastMinute: Bool
    /// What a new session would be ("25 min", "Stopwatch"), shown on Home when no timer runs.
    public var idleLabel: String
    /// Seconds on the dial: left for a countdown, passed for a stopwatch.
    public var seconds: Double
    /// When a running countdown ends ("11:07").
    public var ends: String?
    public init(display: String, isActive: Bool = false, isRunning: Bool = false, isPaused: Bool = false,
                isFinished: Bool = false, isStopwatch: Bool = false, lastMinute: Bool = false, idleLabel: String = "25 min",
                seconds: Double = 0, ends: String? = nil) {
        self.display = display; self.isActive = isActive; self.isRunning = isRunning; self.isPaused = isPaused
        self.isFinished = isFinished; self.isStopwatch = isStopwatch; self.lastMinute = lastMinute; self.idleLabel = idleLabel
        self.seconds = seconds; self.ends = ends
    }
}

public struct AlertModel: Equatable, Sendable {
    public var title: String
    public var subtitle: String
    public var isMeeting: Bool
    public var hasJoin: Bool
    public init(title: String, subtitle: String, isMeeting: Bool, hasJoin: Bool) {
        self.title = title; self.subtitle = subtitle; self.isMeeting = isMeeting; self.hasJoin = hasJoin
    }
}

public enum CalendarAccessState: Sendable, Equatable { case granted, notDetermined, denied }

public enum UpNextState: Equatable, Sendable {
    case event(EventModel)
    case noneToday(tomorrow: String?)
    case access(CalendarAccessState)
}

public struct HomeModel {
    public var date: String
    public var nowPlaying: NowPlayingModel?
    public var artwork: NSImage?
    public var focus: FocusModel
    public var upNext: UpNextState
    public var today: [TaskRowModel]
    public var moreToday: Int
    public var alert: AlertModel?
    /// "Plan my day" / "Wrap up" when the daily prompt is waiting (opens Today).
    public var dayHint: String?
    /// The meeting after the next one today: "Then 16:00, Standup".
    public var upNextThen: String?
    /// Today's progress for the Home ring.
    public var todayDone = 0
    public var todayTotal = 0
    /// Peeks for the Home Shelf | Clips tile.
    public var shelf = HomePeek()
    public var clips = HomePeek()
    /// The shown player isn't allowed to be controlled (see PlayingModel.needsPermission).
    public var musicNeedsPermission = false
    public init(date: String, nowPlaying: NowPlayingModel?, artwork: NSImage?, focus: FocusModel, upNext: UpNextState,
                today: [TaskRowModel], moreToday: Int, alert: AlertModel?, dayHint: String? = nil, upNextThen: String? = nil) {
        self.date = date; self.nowPlaying = nowPlaying; self.artwork = artwork; self.focus = focus; self.upNext = upNext
        self.today = today; self.moreToday = moreToday; self.alert = alert; self.dayHint = dayHint; self.upNextThen = upNextThen
    }
}

/// A count and up to three small images (file icons, clip thumbnails) for a Home tile.
public struct HomePeek {
    public var count: Int
    public var images: [NSImage]
    public init(count: Int = 0, images: [NSImage] = []) { self.count = count; self.images = Array(images.prefix(3)) }
}

public struct WeekDayModel: Identifiable, Equatable, Sendable {
    public var id: String { day.string }
    public var day: DayKey
    public var heading: String
    public var tasks: [TaskRowModel]
    public init(day: DayKey, heading: String, tasks: [TaskRowModel]) { self.day = day; self.heading = heading; self.tasks = tasks }
}

public struct DayCardModel: Equatable, Sendable {
    public enum Kind: Sendable, Equatable { case plan, wrapUp }
    public var kind: Kind
    public var lines: [String]     // e.g. "09:45  Send invoice"
    public var message: String
    public init(kind: Kind, lines: [String], message: String) { self.kind = kind; self.lines = lines; self.message = message }
}

public struct TodayModel {
    public var isWeek: Bool
    public var today: [TaskRowModel]
    public var inbox: [TaskRowModel]
    public var week: [WeekDayModel]
    public var openCount: Int
    public var card: DayCardModel?
    public init(isWeek: Bool, today: [TaskRowModel], inbox: [TaskRowModel], week: [WeekDayModel], openCount: Int,
                card: DayCardModel?) {
        self.isWeek = isWeek; self.today = today; self.inbox = inbox; self.week = week; self.openCount = openCount; self.card = card
    }
}

public struct UpNextModel {
    public var days: [(heading: String, events: [EventModel])]
    public var access: CalendarAccessState
    public init(days: [(heading: String, events: [EventModel])], access: CalendarAccessState) { self.days = days; self.access = access }
}

/// Shuffle / repeat / like / volume as the player reports them; nil hides that control.
public struct MusicControlsModel: Equatable {
    public var shuffle: Bool?
    public var repeatMode: String?     // "off" | "all" | "one"
    public var favorite: Bool?
    public var volume: Double?
    public init(shuffle: Bool? = nil, repeatMode: String? = nil, favorite: Bool? = nil, volume: Double? = nil) {
        self.shuffle = shuffle; self.repeatMode = repeatMode; self.favorite = favorite; self.volume = volume
    }
}

/// A sound output (speakers, AirPods, a display…).
public struct OutputModel: Identifiable, Equatable {
    public var id: UInt32
    public var name: String
    public var symbol: String
    public var isCurrent: Bool
    public init(id: UInt32, name: String, symbol: String, isCurrent: Bool) {
        self.id = id; self.name = name; self.symbol = symbol; self.isCurrent = isCurrent
    }
}

/// One app making sound, with its own level (per-app volume on the Music page).
public struct AppVolumeModel: Identifiable, Equatable {
    public var id: String
    public var name: String
    public var icon: NSImage?
    public var level: Double
    public var muted: Bool
    /// Perch couldn't take over this app's sound (no audio-capture permission): the row explains instead.
    public var unavailable: Bool
    public init(id: String, name: String, icon: NSImage?, level: Double, muted: Bool, unavailable: Bool) {
        self.id = id; self.name = name; self.icon = icon; self.level = level; self.muted = muted; self.unavailable = unavailable
    }
}

public struct PlayingModel {
    public var controls = MusicControlsModel()
    /// Apps making sound right now (empty hides the list button).
    public var apps: [AppVolumeModel] = []
    /// The Mac's volume, for the "nothing playing" page (the song page reads it from `controls.volume`).
    public var systemVolume: Double?
    /// macOS doesn't let Perch control the player: show "Allow music controls in Settings" instead of the cover.
    public var needsPermission = false
    public var outputs: [OutputModel] = []
    public var nowPlaying: NowPlayingModel?
    public var artwork: NSImage?
    public var focus: FocusModel
    public var presets: [Int]
    public var selectedMinutes: Int
    public var stopwatch: Bool
    public var sound: String?
    public var sounds: [String]
    public init(nowPlaying: NowPlayingModel?, artwork: NSImage?, focus: FocusModel, presets: [Int] = [15, 25, 45, 60],
                selectedMinutes: Int, stopwatch: Bool, sound: String?, sounds: [String] = ["Brown", "Pink", "Rain", "Ocean"]) {
        self.nowPlaying = nowPlaying; self.artwork = artwork; self.focus = focus; self.presets = presets
        self.selectedMinutes = selectedMinutes; self.stopwatch = stopwatch; self.sound = sound; self.sounds = sounds
    }
}

public struct NotesModel {
    /// Each day with its note's first line (empty for a blank day).
    public var days: [(id: String, label: String, preview: String)]
    public var selected: String
    /// Words in the selected day's note.
    public var words: Int
    public init(days: [(id: String, label: String, preview: String)], selected: String, words: Int = 0) {
        self.days = days; self.selected = selected; self.words = words
    }
}

public struct ClipModel: Identifiable {
    public enum Kind: Sendable { case text(String), link(host: String, path: String), image, file(name: String), screenshot }
    public var id: UUID
    public var kind: Kind
    public var preview: NSImage?
    public var age: String
    public init(id: UUID = UUID(), kind: Kind, preview: NSImage? = nil, age: String) {
        self.id = id; self.kind = kind; self.preview = preview; self.age = age
    }
}

public struct ShelfItemModel: Identifiable {
    public var id: UUID
    public var name: String
    public var icon: NSImage?
    public var offline: Bool
    /// "2.1 MB", "Folder"; nil when unknown.
    public var detail: String?
    public init(id: UUID = UUID(), name: String, icon: NSImage?, offline: Bool = false, detail: String? = nil) {
        self.id = id; self.name = name; self.icon = icon; self.offline = offline; self.detail = detail
    }
}

public struct InsightsModel: Equatable, Sendable {
    public var doneToday: Int
    public var doneWeek: Int
    public var focusWeek: String
    public var streak: Int
    public var bars: [(label: String, count: Int, isToday: Bool)]
    public var bestHours: String?
    /// Focus minutes per day, same days as `bars`.
    public var focusBars: [(label: String, count: Int, isToday: Bool)]
    public init(doneToday: Int, doneWeek: Int, focusWeek: String, streak: Int,
                bars: [(label: String, count: Int, isToday: Bool)], bestHours: String?,
                focusBars: [(label: String, count: Int, isToday: Bool)] = []) {
        self.doneToday = doneToday; self.doneWeek = doneWeek; self.focusWeek = focusWeek; self.streak = streak
        self.bars = bars; self.bestHours = bestHours; self.focusBars = focusBars
    }
    public static func == (a: Self, b: Self) -> Bool {
        a.doneToday == b.doneToday && a.doneWeek == b.doneWeek && a.focusWeek == b.focusWeek && a.streak == b.streak
            && a.bestHours == b.bestHours && a.bars.map(\.count) == b.bars.map(\.count)
            && a.focusBars.map(\.count) == b.focusBars.map(\.count)
    }
}
