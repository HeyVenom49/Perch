# Perch UI Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Replace every visible surface of Perch with the approved black, Apple/NotchNook-style design (Home with titled sections, no icon bar), reviewed screen by screen as real SwiftUI renders.

**Architecture:** New library target `PerchUI` holds the design kit, plain view models, pure model builders and all screens; views take models + action closures and never touch services. New executable `PerchSnapshots` renders every screen/state to PNG with sample data. The `Perch` app keeps its services and builds models from them (`AppModels`), then hosts `PerchUI` screens inside the existing notch panel.

**Tech Stack:** Swift 6.4 CLT, SwiftUI/AppKit, `ImageRenderer` for snapshots. No dependencies.

**Spec:** `docs/superpowers/specs/2026-12-04-perch-ui-redesign-design.md`

## Global Constraints
- Colours: panel `#000`; text primary white, secondary white 56%, tertiary white 46% (faintest text), decorative white 32% (non-text only), hairline white 10%, fill white 8%; red `Color(red:1,green:0.27,blue:0.23)` only for live/now. No amber anywhere.
- Type: system font; section title 12 semibold secondary + `chevron.right` 9 bold; item title 13 semibold; body 13; meta 12; full-view heading 15 semibold; `.monospacedDigit()` on all times; focus timer SF Pro Rounded semibold. Sentence case, no all-caps, no "·" joins in UI copy.
- Icons: SF Symbols only, never as navigation.
- Layout: 720 pt wide; Home height ~200 pt, full views 380 pt; padding 26 h / 22 bottom; column dividers 1 pt white 10% with 18 pt each side; Playing column 240, Up next 168, Today flex; rows 26 pt; controls 24 pt capsules; fields 32 pt radius 9; panel shoulders 12 / bottom 32.
- Navigation: Home + full places Today, Up next, Playing, Notes, Clips, Shelf, Insights; top band left = date or "‹ Home", right = "Notes Clips Shelf Insights" + gear; ⌘1–⌘8 in that order (Home, Today, Up next, Playing, Notes, Clips, Shelf, Insights); Esc in a full view → Home.
- Opening: hover/click/⌥N → Home; drop → Shelf; Spotlight → Today; `perch://open?tab=` → mapped place; ears → Playing; alert → Home with strip.
- Settings: remove Width/Height; Text size = Small/Default/Large (0.92/1.0/1.1).
- CLT limits: no macros but `@Observable`; `@ViewState`; AppKit-backed controls render as placeholders in snapshots (acceptable; Day/Week control is custom SwiftUI).

## Review Focus
1. **Long content** (60-char task titles, long event titles, long song names, 0 vs 40 tasks) → truncation with ellipsis, no overlap, columns keep widths. Snapshot states in Tasks 3–7.
2. **Every empty/permission state** renders useful copy (nothing playing, no meetings, no calendar access, no tasks, empty shelf/clips/notes, Clips off). Snapshot states in Tasks 3–7.
3. **Text size Large** still fits Home without clipping. Snapshot in Task 3.
4. **Relative-time strings** at boundaries (59 s, 60 min, 23 h, in progress, ended) → "Now", "In 1 min", "In 1 h", "In 3 h 48 min". Checks in Task 2.
5. **Switching places resizes the panel** without the content jumping or the hover-close firing mid-animation. Manual check in Task 9.

---

### Task 1: PerchUI target, design kit, snapshot tool
**Files:** `Package.swift` (targets `PerchUI` lib → PerchCore; `PerchSnapshots` exe → PerchUI; `Perch` → PerchUI; `PerchChecks` → PerchUI); `Sources/PerchUI/Kit/{Ink.swift, Type.swift, NotchPanelShape.swift, Components.swift, ViewState.swift}`; `Sources/PerchSnapshots/{main.swift, Harness.swift, KitSheet.swift}`; `scripts/snapshots.sh`.
**Produces:** `public enum Ink { primary, secondary, tertiary, decorative, hairline, fill, live }`; `public enum PType { sectionTitle, itemTitle, body, meta, heading, timer(size:) }` as `Font` + `scale` support via `@Environment(\.perchTextScale)`; components `SectionTitle(_:opens:action:)`, `CheckCircle(done:)`, `PillButton(_:symbol:style: .prominent/.secondary, action:)`, `TextButton(_:action:)`, `ColumnDivider(height:)`, `ArtworkView(image:size:radius:)`, `PlaceholderRow(symbol:text:)`, `SegmentedText(options:selection:)`; `NotchPanelShape(top:bottom:)`. Snapshot harness `render(_ view:, name:, width:)` writes `@2x` PNGs into `build/snapshots/` and an `index.html` gallery; `scripts/snapshots.sh` builds + runs + copies into the brainstorm content dir when given `--show <dir>`.
- [ ] Check `runInkChecks`: contrast of tertiary (0.46) ≥ 4.5 and secondary ≥ 4.5, decorative (0.32) < 3 (documents why it's non-text) using `Ink.contrastOnBlack(_ white: Double) -> Double`. FAIL → implement → PASS.
- [ ] Kit sheet snapshot renders; view it (Read the PNG) for obvious defects.
- [ ] Commit `feat(ui): PerchUI target, design kit, snapshot tool`.

### Task 2: View models and pure builders
**Files:** `Sources/PerchUI/Models/{Models.swift, Builders.swift, Format.swift}`; checks `Sources/PerchChecks/UIModelChecks.swift`.
**Produces:** `public enum Place: String, CaseIterable { home, today, upNext, playing, notes, clips, shelf, insights }` (+ `title`, `shortcutIndex`, `height`: home 200, others 380, `static func from(tab: String?) -> Place?` mapping `tasks→today, calendar→upNext, focus/music→playing`, others by raw name);
`TaskRowModel { id, title, time: String?, carried, done }`, `EventModel { id, title, timeRange, relative, colorHex?, joinURL?, isLive, location? }`, `NowPlayingModel { title, artist, album, isPlaying, progress: Double?, elapsed: String?, remaining: String? }` (artwork passed separately as `NSImage?`), `FocusModel { display, isRunning, isPaused, isFinished, isStopwatch }`, `AlertModel { title, subtitle, isMeeting, hasJoin }`, `HomeModel { date: String, playing, artwork, focus?, upNext: UpNextState (.event(EventModel), .noneToday(tomorrow: String?), .noAccess), today: [TaskRowModel], moreToday: Int, alert: AlertModel? }`, plus `NotesModel`, `ClipModel`, `ShelfItemModel`, `InsightsModel`, `WeekDayModel`.
`enum Format { static func relative(to start: Date, end: Date, now: Date) -> String; static func timeRange(_ s: Date, _ e: Date) -> String; static func dayHeading(_ d: DayKey, today: DayKey) -> String; static func homeDate(_ now: Date) -> String }`.
Builders: `TaskRowModel(task: TaskItem, today: DayKey)`, `EventModel(event: CalendarEvent, now: Date)`, `HomeModel.today(from tasks: [TaskItem], today:, limit: 4) -> ([TaskRowModel], more: Int)`.
- [ ] Checks: relative "Now" when start ≤ now < end, "In 1 min" at 59 s, "In 59 min", "In 1 h" at 60 min, "In 3 h 48 min", "Ended" after end; dayHeading Today/Tomorrow/"Saturday 6 December"; homeDate "Thursday 4 December"; Place.from mappings; today list limit 4 + more count, carried flag, time "11:00"; EventModel isLive. FAIL → implement → PASS → commit `feat(ui): view models and formatters`.

### Task 3: Home screen
**Files:** `Sources/PerchUI/Screens/HomeView.swift`, `Sources/PerchUI/Screens/HomeColumns.swift`, `Sources/PerchSnapshots/HomeSnaps.swift`.
**Produces:** `public struct HomeView: View { init(model: HomeModel, actions: HomeActions) }`, `public struct HomeActions { open(Place), playPause, next, previous, join(URL), toggleTask(UUID), addTask(String), startFocus, pauseFocus, stopFocus, alertPrimary, alertSnooze, alertDismiss, requestCalendar }` (all closures, default no-op for snapshots). Add row shows a static "Add task" row; tapping calls `open(.today)` with focus on the field (keeps Home simple).
- [ ] Snapshots (each Read and inspected): busy; nothing playing + no meetings + no tasks; no calendar access; live meeting; focus running with music; long titles; alert strip; text size Large.
- [ ] Commit `feat(ui): Home screen`.

### Task 4: Today (tasks) screen — Day and Week, plan/wrap cards
**Files:** `Sources/PerchUI/Screens/TodayView.swift`, `WeekList.swift`, `DayCard.swift`, snaps.
**Produces:** `TodayView(model: TodayModel, actions: TodayActions)`; `TodayModel { mode: .day/.week, today: [TaskRowModel], inbox: [TaskRowModel], week: [WeekDayModel], parsePreview: String?, card: DayCardModel? }`; actions include `addTask(String, toInbox: Bool)`, `toggle`, `move(UUID, to: DayKey?)`, `plan`, `wrapUp`, card actions, `mic`. The add field is a real `TextField` (placeholder in snapshots).
- [ ] Snapshots: day busy, day empty, week, plan card, wrap card, long titles. Commit.

### Task 5: Up next (calendar) screen
**Files:** `Sources/PerchUI/Screens/UpNextView.swift`, snaps. `UpNextModel { days: [(heading: String, events: [EventModel])], access: .granted/.notDetermined/.denied }`.
- [ ] Snapshots: busy two weeks, live meeting, empty, no access, denied. Commit.

### Task 6: Playing (music + focus) screen
**Files:** `Sources/PerchUI/Screens/PlayingView.swift`, snaps. `PlayingModel { nowPlaying?, artwork, focus: FocusModel, presets: [Int], selectedMinutes, stopwatch, sound: String?, sounds: [String], volume }`.
- [ ] Snapshots: playing + idle focus, nothing playing, focus running, focus finished. Commit.

### Task 7: Notes, Clips, Shelf, Insights screens
**Files:** `Sources/PerchUI/Screens/{NotesView, ClipsView, ShelfView, InsightsView}.swift`, snaps. Notes editor area is an injected `AnyView` (the app passes its NSTextView editor; snapshots pass read-only text). Clips/Shelf drag sources are injected wrappers (`itemWrapper: (ID, AnyView) -> AnyView`) so AppKit drag code stays in the app.
- [ ] Snapshots: each with content and empty/off states. Commit.

### Task 8: Chrome — top band, ears, banner; review gallery
**Files:** `Sources/PerchUI/Chrome/{TopBand.swift, PanelFrame.swift, Ears.swift, Banner.swift}`, snaps. `PanelFrame(place:, notchGap: CGFloat, date: String, actions)` composes band + content. Ears: timer white numerals, red when < 60 s; music art + bars (white).
- [ ] Render full gallery (all places, all states) → push to the brainstorm companion → **owner review checkpoint** → apply feedback → commit `feat(ui): chrome and review gallery`.

### Task 9: Navigation and panel sizing in the app
**Files:** `Sources/Perch/Notch/NotchController.swift` (current `place`, per-place height, `navigate(to:)` spring, ⌘1–⌘8, Esc→Home), `PanelSettings` (drop width/height; text scale steps), `SettingsView` (remove sliders, Text size picker), deep-link call sites (drop, Spotlight, CommandRunner, ears, alerts).
- [ ] Checks: `PanelSettings` migration (old JSON with width/height decodes; textScale snaps to nearest step). Manual: switching places resizes smoothly; hover doesn't close mid-resize. Commit.

### Task 10: Wire screens to services; remove old UI
**Files:** `Sources/Perch/AppModels.swift` (builds every model from services, `@Observable` so views update), `Sources/Perch/UI/RootView.swift` (PanelFrame + current screen with real actions); delete old views (`PanelContent`, `TabBar`, `TasksView`, `TaskRow`, `NotesView` shell, `FocusView`, `CalendarView`, `MusicView`, `ClipsView`, `ShelfView`, `InsightsView`, `DayPromptCard`, `AlertCard`, `EarsView` as replaced). Keep `NoteTextView`, `DragOutView`, `AddTaskField` logic (restyled), dictation, drop handling.
- [ ] Build; run checks; install; verify every place opens via ⌘1–⌘8 with no crash; typing a task, ⌘↩ in notes, hover open/close, alerts e2e (ICS fixture), music fake notification, shelf open by link. Commit.

### Task 11: Final verification and review
- [ ] Install; native snapshots of the real app? (not possible without Screen Recording) → owner checklist; run full checks; fresh whole-branch review; fix Critical/Important; commit.
