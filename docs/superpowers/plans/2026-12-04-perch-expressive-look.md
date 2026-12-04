# Perch Expressive Look Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cover-coloured glow under the closed notch, springier opening with blur-in, colour wash on Home, a visualiser band on the Music page driven by real system audio (opt-in), plus charging and meeting-countdown moments in the closed notch.

**Architecture:** Pure logic (palette maths, spectrum shaping, ears precedence, countdown window, power transitions) lives in `PerchCore` and is covered by `PerchChecks`. Drawing pieces (glow, wash, visualiser band, new ears) live in `PerchUI` and are covered by snapshots. The app target adds an `AudioLevels` service (Core Audio process tap + vDSP), a `PowerWatcher`, a click-through `GlowPanel` behind each closed notch, and wires settings.

**Tech Stack:** Swift 6.2 package, SwiftUI + AppKit, Core Audio process taps (`CATapDescription`, `AudioHardwareCreateProcessTap`, aggregate device), Accelerate/vDSP, IOKit power sources. macOS 26.

**Spec:** `docs/superpowers/specs/2026-12-04-perch-expressive-look-design.md`

## Global Constraints
- macOS 26, Apple silicon; build with `./scripts/build-app.sh`; checks with `swift run PerchChecks` (must print `ALL CHECKS PASSED`); snapshots with `swift run PerchSnapshots` (writes `build/snapshots/`).
- Colour comes only from the playing cover. Nothing playing, or a colourless cover → plain black/white exactly as today.
- No colour on chrome or buttons; no glow for focus-only or meeting countdown; no tinted whole panel, no halo around the open panel, no blurred cover backdrop.
- All motion goes through `Feel` and respects Reduce Motion.
- Audio capture runs only while: visualiser setting on ∧ capture started without error ∧ something playing ∧ bars on screen.
- Defaults: `look.coverColour` = true, `music.visualiser` = false, `calendar.countdown` = true, `notch.charging` = true.
- Countdown window: from 10 min before start until start; all-day events excluded.
- Ears precedence: charging (3 s) › focus › meeting countdown › music › none.
- Commits: no Claude attribution / Co-Authored-By lines (owner's rule).

## Review Focus
1. **Track change mid-glow / cover arrives late** — artwork is nil for a moment after a track change; glow and wash must fade (not snap) between colours and to none. → Task 4 snapshot `ears-music-no-art` + Task 8 recording.
2. **Glow must never eat clicks** — menu bar items and window title bars under the glow stay clickable on MacBook and external displays. → Task 7 check that `GlowPanel.ignoresMouseEvents` is always true + Task 10 manual step.
3. **Capture silently failing or permission declined** — bars and band fall back to procedural motion, never freeze flat while music plays. → Task 2 `SpectrumShaper` "silence while playing" check + Task 6 fallback rule.
4. **Overlapping events** — two meetings within 10 min: the countdown shows the soonest one that hasn't started. → Task 3 check.
5. **Unplug/replug flapping and launch while plugged in** — charging moment only on a real battery→AC transition, never at launch. → Task 3 check.

---

### Task 1: Cover palette (two colours)

**Files:**
- Create: `Sources/PerchCore/Music/CoverPalette.swift`
- Create: `Sources/PerchUI/Kit/ArtPalette.swift`
- Modify: `Sources/PerchChecks/MusicChecks.swift` (add `runCoverPaletteChecks`), `Sources/PerchChecks/main.swift`

**Interfaces:**
- Produces (PerchCore): `public struct CoverPalette: Equatable, Sendable { public var primary: ArtworkTint.RGB; public var secondary: ArtworkTint.RGB }` and `public static func make(pixels: [ArtworkTint.RGB]) -> CoverPalette?` (input: a downsampled cover, e.g. 16×16 = 256 pixels).
- Produces (PerchUI): `@MainActor public enum ArtPalette { public static func palette(for image: NSImage?) -> (primary: Color, secondary: Color)? }`, cached per `ObjectIdentifier` like `ArtTint` (cap 64).

- [ ] **Step 1: Write failing checks** `runCoverPaletteChecks()`:
  - two-tone cover (128 pink `(0.88,0.34,0.50)` + 128 purple `(0.55,0.25,0.69)` pixels) → non-nil; primary and secondary hues differ by > 0.08 (hue in 0…1).
  - all-grey cover (`(0.5,0.5,0.5)` ×256) → nil.
  - single-colour cover (blue ×256) → non-nil and `secondary` hue within 0.03 of `primary` (falls back to a lighter/darker shade of primary, value differs by ≥ 0.1).
  - mostly black with a small orange patch (240 black, 16 orange) → non-nil, primary hue is orange's (±0.03).
  - every returned colour passes `ArtworkTint.tint` legibility: max channel ≥ 0.7.
- [ ] **Step 2:** `swift run PerchChecks` → FAIL (`CoverPalette` undefined).
- [ ] **Step 3: Implement `CoverPalette.make`.** Bucket pixels by hue into 12 bins, ignoring pixels with saturation < 0.15 or max < 0.04; weight = count × saturation. Primary = strongest bin's mean, secondary = strongest bin whose centre is ≥ 2 bins away; if none, secondary = primary with value shifted by −0.15 (or +0.15 if that stays ≤ 0.9). Run each through the same s/v clamp as `ArtworkTint.tint` (reuse; make `hsv` and the clamp `internal`→shared helper in `ArtworkTint`). Return nil if no bin survives.
- [ ] **Step 4: Implement `ArtPalette`** by drawing the `CGImage` into a 16×16 RGBA8 bitmap and calling `CoverPalette.make`.
- [ ] **Step 5:** `swift run PerchChecks` → `ALL CHECKS PASSED`.
- [ ] **Step 6: Commit** `feat(core): two-colour cover palette`.

### Task 2: Spectrum shaper

**Files:**
- Create: `Sources/PerchCore/Music/SpectrumShaper.swift`
- Create: `Sources/PerchChecks/AudioChecks.swift`; Modify `main.swift`

**Interfaces:**
- Produces: `public struct SpectrumShaper: Sendable` with `public init(bands: Int, sampleRate: Double, fftSize: Int, minHz: Double = 60, maxHz: Double = 12_000)`, `public mutating func push(magnitudes: [Float], dt: Double) -> [Float]` (input: `fftSize/2` linear magnitudes; output: `bands` values in 0…1), `public var isSilent: Bool` (true after ≥ 0.5 s with every band < 0.02), and `public static func procedural(bands: Int, time: Double) -> [Float]` (the fallback motion, values 0.15…1).
- Constants: attack time 0.03 s, release 0.15 s, peak normaliser decays toward current max over 3 s, floor 0.02.

- [ ] **Step 1: Write failing checks** in `runAudioChecks()`:
  - band edges are log-spaced: with 24 bands 60 Hz–12 kHz, a pure 100 Hz bin lights band index < 6 and a 5 kHz bin lights index ≥ 18.
  - attack: a step from silence to full in one push with `dt = 1/30` raises that band to ≥ 0.6; release: after 0.15 s of silence it has fallen to ≤ 0.4, after 0.6 s to ≤ 0.05.
  - normalisation: a constant quiet signal (magnitude 0.01) settles to ≥ 0.5 after 3 s of pushes (quiet music still moves the bars).
  - `isSilent` becomes true after 0.5 s of zeros and false on the next non-zero push.
  - `procedural(bands: 24, time:)` returns 24 values all in 0.15…1 and differs between `time: 0` and `time: 0.2`.
- [ ] **Step 2:** run checks → FAIL.
- [ ] **Step 3: Implement** with exponential smoothing `k = 1 - exp(-dt / τ)` (τ = attack when rising, release when falling); band value = max magnitude of its bins; normaliser = slow-following peak, divide and clamp. `procedural`: sum of two sines per band with per-band phase, mapped to 0.15…1.
- [ ] **Step 4:** checks → `ALL CHECKS PASSED`.
- [ ] **Step 5: Commit** `feat(core): spectrum shaper for live bars`.

### Task 3: Notch moments logic (countdown, charging, precedence)

**Files:**
- Create: `Sources/PerchCore/Alerts/NotchMoments.swift`
- Create: `Sources/PerchChecks/MomentChecks.swift`; Modify `main.swift`

**Interfaces:**
- Produces:
  - `public struct MeetingCountdown: Equatable, Sendable { public var eventID: String; public var title: String; public var minutes: Int; public var colorHex: String? }`
  - `public enum NotchMoments { public static let countdownLead: TimeInterval = 600; public static func countdown(events: [CalendarEvent], now: Date, suppressedEventIDs: Set<String>) -> MeetingCountdown?; public static func chargingStarted(previous: PowerState?, current: PowerState) -> Bool }`
  - `public enum PowerState: Equatable, Sendable { case battery(percent: Int), ac(percent: Int, charging: Bool) }`
  - `public enum EarsKind: Comparable, Sendable { case none, music, meeting, focus, charging }` with `public static func winner(_ candidates: [EarsKind]) -> EarsKind` (highest wins).
- `minutes` = `ceil((start − now) / 60)`, minimum 1. `suppressedEventIDs` = events whose alert is currently on screen.

- [ ] **Step 1: Write failing checks** `runMomentChecks()`:
  - event starting in 9 min → countdown, `minutes == 9`; in 11 min → nil; started 1 s ago → nil; in 30 s → `minutes == 1`.
  - all-day event in 5 min → nil.
  - two events in 4 and 8 min → the 4-min one; if the 4-min one is suppressed → the 8-min one.
  - `chargingStarted(previous: nil, current: .ac(...))` → false (launch while plugged in); `.battery` → `.ac` → true; `.ac` → `.ac` → false; `.ac` → `.battery` → false.
  - `EarsKind.winner([.music, .meeting])` = `.meeting`; `[.focus, .meeting, .music]` = `.focus`; `[.charging, .focus]` = `.charging`; `[]` = `.none`.
- [ ] **Step 2:** checks → FAIL.
- [ ] **Step 3: Implement** `NotchMoments` and types.
- [ ] **Step 4:** checks → `ALL CHECKS PASSED`.
- [ ] **Step 5: Commit** `feat(core): meeting countdown, charging transition, ears precedence`.

### Task 4: New visual pieces in PerchUI + snapshots

**Files:**
- Modify: `Sources/PerchUI/Chrome/Ears.swift` (new `EarsModel` cases, `LevelBars` live input)
- Create: `Sources/PerchUI/Chrome/NotchGlow.swift`, `Sources/PerchUI/Kit/CoverWash.swift`, `Sources/PerchUI/Kit/VisualiserBand.swift`
- Modify: `Sources/PerchUI/Screens/PlayingView.swift` (band at bottom), `Sources/PerchUI/Chrome/PanelFrame.swift` (optional wash under content)
- Modify: `Sources/PerchSnapshots/Screens.swift`

**Interfaces:**
- Consumes: `ArtPalette.palette(for:)` (Task 1), `SpectrumShaper.procedural` (Task 2).
- Produces:
  - `EarsModel` adds `.charging(percent: Int)` and `.meeting(title: String, minutes: Int, color: Color)`; `.music(artwork:playing:levels:)` gains `levels: [Float]?` (nil → procedural).
  - `public struct LevelBars: View { public init(active: Bool, tint: Color, levels: [Float]? = nil) }` — with levels, bar i uses `levels` sampled at 3 points (low/mid/high third); height `5 + 9 * level`.
  - `public struct NotchGlow: View { public init(color: Color?, width: CGFloat, breathing: Bool) }` — ellipse `width + 40` × 70, blur 28, opacity breathes 0.55↔1 over 1.6 s (`breathing == false` → constant 0.8); `color == nil` → clear. Colour changes animate `.easeInOut(0.6)`.
  - `public struct CoverWash: View { public init(color: Color?) }` — radial gradient centred at (0.15, 0), radius ≈ 60 % of width, colour at 0.42 opacity → clear; nil → clear; animates colour changes 0.6 s.
  - `public struct VisualiserBand: View { public init(levels: [Float]?, colors: (Color, Color)?, playing: Bool, reduceMotion: Bool) }` — 24 bars, 70 pt tall, spacing 3, rounded tops 3, vertical gradient secondary→primary (white→white 0.6 when nil colours); `levels == nil && playing` → `TimelineView` driving `SpectrumShaper.procedural` at 30 Hz (8 Hz under reduce motion); not playing → flat bars at 0.12 height, `Ink.decorative`.
  - `PlayingView` adds `levels: [Float]?` and `palette` to its init (default nil) and places `VisualiserBand` full-width below the 230-pt row, padded 0 horizontal, 14 bottom.
  - `PanelFrame` gains `wash: Color? = nil`, drawn as `CoverWash` clipped to `NotchPanelShape` behind content.
  - Charging ears: left `bolt.fill` in green `Color(red: 0.30, green: 0.85, blue: 0.39)`, right `"\(percent)%"` same font as the timer. Meeting ears: left 8-pt dot in the event colour, right `"\(minutes) min"` (secondary ink).
- [ ] **Step 1: Add snapshots** in `renderChrome` / `renderFullScreens`: `ears-music-glow` (closed notch on wallpaper with `NotchGlow` behind), `ears-music-no-art`, `ears-charging`, `ears-meeting`, `home-wash` (busy Home with the Midnight-City-like pink cover), `playing-visualiser` (fixed levels array), `playing-visualiser-idle` (paused), and keep `home-quiet` unchanged (no wash when nothing plays).
- [ ] **Step 2:** `swift run PerchSnapshots` → fails to compile (new API missing).
- [ ] **Step 3: Implement the views and init changes above.** Keep all existing call sites compiling via defaults.
- [ ] **Step 4:** `swift run PerchSnapshots` succeeds; open `build/snapshots/gallery.html` and check each new image against the spec (glow soft, below the notch; wash only top-left; band fills the bottom; no colour on buttons). `home-quiet` must be pixel-identical in look to before.
- [ ] **Step 5:** `swift run PerchChecks` → `ALL CHECKS PASSED` (UIKit checks still hold).
- [ ] **Step 6: Commit** `feat(ui): notch glow, cover wash, visualiser band, charging and meeting ears`.

### Task 5: Settings

**Files:**
- Create: `Sources/PerchCore/LookSettings.swift`
- Modify: `Sources/PerchUI/Settings/SettingsScreen.swift`, `Sources/Perch/UI/SettingsView.swift`, `Sources/PerchChecks/SettingsChecks.swift`

**Interfaces:**
- Produces: `public struct LookSettings: Equatable, Sendable { public var coverColour = true; public var visualiser = false; public var countdown = true; public var charging = true; public static func load(from: UserDefaults) -> LookSettings; public func save(to: UserDefaults) }` with keys `look.coverColour`, `music.visualiser`, `calendar.countdown`, `notch.charging`.
- `SettingsState` adds `coverColour`, `visualiser`, `countdown`, `charging: Binding<Bool>` and `visualiserNote: String?`.
- Copy (exact): General → "Colour from album art", "Show charging in the notch"; Music → "Visualiser follows the music" with footnote "Perch listens to what your Mac plays to move the bars. Nothing is recorded or saved."; Calendar → "Count down to meetings in the notch". Declined note: "Perch can't hear your Mac's audio. Allow it in System Settings → Privacy & Security → Screen & System Audio Recording." with an "Open System Settings" text button.
- [ ] **Step 1: Failing check** `LookSettings` round-trip: missing keys → defaults above; save/load preserves a changed value.
- [ ] **Step 2:** checks → FAIL. **Step 3:** implement + toggles + bindings (app side stores in an `@Observable` `LookStore` owned by `AppDelegate`, created here as `Sources/Perch/Services/LookStore.swift` with `var settings: LookSettings` saving on `didSet`).
- [ ] **Step 4:** checks pass; `swift run PerchSnapshots` and check `settings-general`, `settings-music`, `settings-calendar` show the new toggles.
- [ ] **Step 5: Commit** `feat(settings): look, visualiser, countdown and charging toggles`.

### Task 6: AudioLevels service (real audio)

**Files:**
- Create: `Sources/Perch/Services/AudioLevels.swift`
- Modify: `Resources/Info.plist` (add `NSAudioCaptureUsageDescription` = "Perch listens to what your Mac is playing to move the music bars. Nothing is recorded or saved."), `Package.swift` (link `CoreAudio`, `Accelerate`)

**Interfaces:**
- Consumes: `SpectrumShaper` (Task 2), `LookStore` (Task 5).
- Produces: `@MainActor @Observable final class AudioLevels { private(set) var levels: [Float]?  /* nil = use procedural */; private(set) var failed: Bool; var wanted: Bool  /* set by wiring: setting on ∧ playing ∧ bars visible */ }`.
- Behaviour: `wanted` true → start: translate own PID to process object (`kAudioHardwarePropertyTranslatePIDToProcessObject`), `CATapDescription(stereoGlobalTapButExcludeProcesses: [own])`, `AudioHardwareCreateProcessTap`, private aggregate device with the tap in `kAudioAggregateDeviceTapListKey`, IO proc block → mono mix → 1024-sample Hann window → `vDSP` FFT → magnitudes; hop to main at ≤ 30 Hz (≤ 8 Hz when Reduce Motion) and `levels = shaper.push(...)`. `levels` = nil whenever `shaper.isSilent`. Any OSStatus error → tear down, `failed = true`, `levels = nil` (drives `visualiserNote`). `wanted` false → stop IO, destroy aggregate and tap within one call; `levels = nil`.
- [ ] **Step 1:** Build: `./scripts/build-app.sh` compiles.
- [ ] **Step 2: Manual proof** — with the setting on and Spotify playing, macOS shows the audio permission prompt once; allow; log (`os_log`, subsystem `Perch`, category `audio`) shows levels changing; pause → levels go nil within 0.5 s; setting off → Activity Monitor/`log` shows the tap destroyed. Decline the prompt (after resetting Perch's audio-capture permission, only with the owner's OK) → `failed == true` and the settings note shows.
- [ ] **Step 3: Commit** `feat(app): system audio levels via Core Audio process tap`.

### Task 7: Closed-notch glow windows (MacBook + external)

**Files:**
- Create: `Sources/Perch/Notch/GlowPanel.swift`
- Modify: `Sources/Perch/Notch/NotchController.swift`, `Sources/Perch/Notch/ExternalNotches.swift`

**Interfaces:**
- Consumes: `NotchGlow` (Task 4), `ArtPalette`, `LookStore`.
- Produces: `final class GlowPanel: NSPanel` — borderless, non-activating, `.statusBar` level, same `collectionBehavior` as `NotchPanel`, `ignoresMouseEvents = true` set in `init` and never changed, `backgroundColor = .clear`. Fixed frame: notch rect widened by `earWidth + 60` each side, extended 90 pt downward. Ordered `.below` its notch panel.
- Change from the spec's "grow the notch window": because the owner chose no bloom on open, the glow only exists while closed, so a separate always-click-through window gives the same visual result without new click-through/hover handling in the closed `NotchPanel` and every external panel. Glow width follows `controller.closedSize.width` through `Feel.lean`, so hover swell stays in lockstep (same observable, same animation).
- Visibility: glow shown iff `!isOpen && ears == .music && playing && coverColour && palette != nil`. On `open()` the glow fades out over 0.15 s; after close settles (`layoutClosed`) it fades back in over 0.3 s. `breathing = !reduceMotion`.
- [ ] **Step 1: Check** in `GeometryChecks`: `GlowGeometry.frame(notch: CGRect(x: 600, y: 1000, width: 200, height: 32), earWidth: 80)` = `CGRect(x: 380, y: 910, width: 640, height: 122)` (put the pure function in `PerchCore/NotchGeometry.swift`). Run → FAIL, implement, → PASS.
- [ ] **Step 2: Implement** `GlowPanel` and wire into `NotchController` (one) and `ExternalNotches` (one per panel, rebuilt with them).
- [ ] **Step 3: Manual:** with music playing, click a menu-bar item directly under the glow and a window title bar under it on both displays → both respond.
- [ ] **Step 4: Commit** `feat(app): cover glow under the closed notch on every display`.

### Task 8: Wiring — ears precedence, charging, countdown, levels, wash, band

**Files:**
- Create: `Sources/Perch/Services/PowerWatcher.swift`
- Modify: `Sources/Perch/Notch/NotchController.swift` (`EarsContent`, `updateEars`, `earsPlace`), `Sources/Perch/UI/NotchRootView.swift`, `Sources/Perch/Notch/ExternalNotches.swift` (ears mapping), `Sources/Perch/Services/AlertCenter.swift` (expose current meeting event id), `Sources/Perch/UI/PanelRoot.swift` (wash + band inputs), `Sources/Perch/AppDelegate.swift`

**Interfaces:**
- Consumes: Tasks 3–7.
- `EarsContent` adds `.charging(percent: Int)` and `.meeting(MeetingCountdown)`; `updateEars()` uses `EarsKind.winner`. Inputs on the controller: `chargingEars: Int?` (set for 3 s), `meetingEars: MeetingCountdown?`. `earsPlace`: `.meeting → .upNext`, `.charging → .home`.
- `PowerWatcher`: `IOPSNotificationCreateRunLoopSource` → `PowerState` → on `NotchMoments.chargingStarted` and `look.charging` → `controller.chargingEars = percent`, cleared after 3 s.
- Countdown: recompute on `AlertCenter.tick()` (every 10 s) via `NotchMoments.countdown(events:now:suppressedEventIDs:)`, gated by `look.countdown`; suppressed = the event id of `alertCenter.current` if it's a meeting.
- One shared ears→model mapping function (`EarsContent.model(music:audio:)`) used by both `NotchRootView` and `ExternalNotchView` (removes the duplicated switch).
- `AudioLevels.wanted` = `look.visualiser && music playing && ((closed && ears == .music) || (open && place == .playing))`.
- Home wash: `PanelRoot` passes `wash: coverColour ? palette?.primary : nil` to `PanelFrame` only when `place == .home` and music is playing. Music band: `PlayingView(levels: audio.levels, palette: coverColour ? palette : nil)`.
- [ ] **Step 1:** `./scripts/build-app.sh`; `swift run PerchChecks` → pass.
- [ ] **Step 2: Manual:** unplug/replug → charging ears 3 s then back to previous; create a calendar event 9 min ahead → countdown ears; click → Up next opens; at alert time the card shows; dismiss → countdown returns; focus timer running → timer wins over countdown.
- [ ] **Step 3: Commit** `feat(app): charging and meeting moments, live bars, Home wash, Music band`.

### Task 9: Opening motion

**Files:**
- Modify: `Sources/Perch/UI/Feel.swift`

- [ ] **Step 1:** `Feel.open` → `.spring(response: 0.4, dampingFraction: 0.72)` (visible small overshoot; tune 0.68–0.76 against recordings). `Feel.panelContent` insertion adds `.blur` from 4 → 0 via a custom `ViewModifier` transition, plus `scale 0.97` (from 0.94), delay 0.06. Reduce Motion unchanged.
- [ ] **Step 2:** Build, then **record** the notch opening and closing on the MacBook and an external display (screen recording → extract frames with `ffmpeg -i rec.mov -vf fps=60 frames/%03d.png`) and read the frames: overshoot visible but ≤ ~6 pt; content arrives after the shape; no frame where content draws from the wrong origin; close unchanged; glow fades out on open and back in after close without clipping.
- [ ] **Step 3: Commit** `feat(motion): springier opening with blur-in`.

### Task 10: Final verification

- [ ] **Step 1:** `swift run PerchChecks` → `ALL CHECKS PASSED`; `swift run PerchSnapshots` → regenerate and review gallery.
- [ ] **Step 2:** Recorded demo run on both displays: closed notch with music (glow breathing, bars live), hover swell (glow widens with it), open (spring + blur-in), Home wash, Music page band reacting to a track with a clear beat, track change (colours cross-fade), pause (glow and wash fade, band rests), charging moment, meeting countdown.
- [ ] **Step 3:** Toggle "Colour from album art" off → everything back to today's plain look. Reduce Motion on → glow static, band calm.
- [ ] **Step 4:** Idle cost: with the visualiser on but the panel closed and music paused, `log stream --predicate 'subsystem == "Perch" && category == "audio"'` shows the tap stopped.
- [ ] **Step 5: Commit** any fixes; report results honestly (what was recorded and seen, what wasn't verified).
