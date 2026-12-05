# Perch Slate and Glass Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the open panel a calm slate background with glass tiles on every page, and turn Home into a tile grid where each tile opens its page.

**Architecture:** New kit pieces in `PerchUI` (slate tokens, `SlateWash`, `.glass()` tiles, `ProgressRing`) replace the black panel fill and the Home cover wash; each screen's layout is then rebuilt on them. Services, stores and closed-notch behaviour are untouched; a few view models gain fields filled in `PanelRoot`.

**Tech Stack:** Swift 6, SwiftUI/AppKit, Swift Package Manager with Command Line Tools only (no Xcode). Checks: `swift run PerchChecks`. Visuals: `swift run PerchSnapshots` → `build/snapshots/gallery.html`. App: `./scripts/build-app.sh`.

**Spec:** `docs/superpowers/specs/2026-12-05-perch-slate-glass-design.md` (mockups in `.superpowers/brainstorm/73274-1796456256/content/`: `home-widgets-colour.html` for layout, `pages-colour-glass.html`, `calm-colour.html` option 2 for colour).

## Global Constraints

- Slate wash: radial from the top-left corner, `#26313D` (corner) → `#171D25` (mid) → `#090B0E` (far edge). Open panel only; the closed notch stays pure black.
- Glass tile: fill white 6%, inner 1 pt stroke white 6%, corner radius 18 (large) / 14 (small), padding 13. No blur, no NSVisualEffectView. Shadow only on the album art tile and the newest clip.
- Accent `#A9BFD8` (progress: ring, today's chart bar, focus ring, streak); accent text `#B9CBE0` (countdown). Data only, never chrome or buttons.
- Text levels: secondary 0.70, tertiary 0.58 (raised from 0.56 / 0.46 so every text level is ≥ 4.5:1 on the wash corner and on a glass tile over it).
- Album colour stays only on: closed-notch glow, ear bars, Music page buttons and visualiser band ("Colour from album art" still controls them). The Home cover wash is removed.
- Notes: no tiles around the editor.
- No `@State` (use `@ViewState`); no emoji or text glyphs as icons (SF Symbols only).
- Home must stay close to today's busy Home height (grid rows 84 pt, gap 10).
- Motion verified by recording the real notch on the MacBook and the external display (owner's rule).
- Commits: conventional prefixes as in `git log`, no Claude attribution (owner's rule).

## Review Focus

1. Large text (Settings text scale) on Home: tiles grow, nothing clips or overlaps; Home still hugs → `home-large-text` snapshot reviewed in Task 5.
2. Long song, meeting and task titles in narrow tiles: one or two lines then ellipsis, layout doesn't shift → `home-long-text` snapshot in Task 5.
3. First run / quiet day (nothing playing, no calendar access, no tasks): every tile shows a calm empty state with its action → `home-quiet` and `home-no-calendar-yet` snapshots in Task 5.
4. No tasks today: ring shows empty, never NaN or a full ring → `ProgressRing.fraction(done:total:)` check in Task 2 and `TaskRowModel.todayProgress` check in Task 4.
5. Focus running or finished while music plays: Focus tile shows the live countdown / Done with its buttons, Music tile unchanged → `home-focusing` snapshot in Task 5.

---

### Task 1: Slate tokens and contrast

**Files:**
- Modify: `Sources/PerchUI/Kit/Ink.swift`
- Create: `Sources/PerchChecks/SlateChecks.swift`
- Modify: `Sources/PerchChecks/main.swift` (call `runSlateChecks()` after `runPageChecks()`)

**Interfaces:**
- Produces: `Ink.Slate.corner`, `Ink.Slate.mid`, `Ink.Slate.edge` (`Color`) and `Ink.Slate.cornerRGB: (Double, Double, Double)` in 0–255; `Ink.accent`, `Ink.accentText` (`Color`); `Ink.Level.glass = 0.06`; `Ink.glassFill`, `Ink.glassStroke` (`Color`); `Ink.contrast(whiteAlpha: Double, on bg: (Double, Double, Double)) -> Double`; `Ink.overGlass(_ bg: (Double, Double, Double)) -> (Double, Double, Double)` (bg with white 6% composited).

- [ ] **Step 1: Write the failing checks** in `runSlateChecks()`:

```swift
suite("text stays readable on slate and glass") {
    let corner = Ink.Slate.cornerRGB, tile = Ink.overGlass(corner)
    for (name, a) in [("secondary", Ink.Level.secondary), ("tertiary", Ink.Level.tertiary)] {
        expect(Ink.contrast(whiteAlpha: a, on: corner) >= 4.5, "\(name) on wash \(Ink.contrast(whiteAlpha: a, on: corner))")
        expect(Ink.contrast(whiteAlpha: a, on: tile) >= 4.5, "\(name) on glass \(Ink.contrast(whiteAlpha: a, on: tile))")
    }
    expect(abs(Ink.contrast(whiteAlpha: 1, on: (0, 0, 0)) - 21) < 0.01, "white on black is 21:1")
}
```

- [ ] **Step 2:** `swift run PerchChecks` → fails to compile (`Ink.Slate` undefined).
- [ ] **Step 3: Implement** the Interfaces above in `Ink.swift`; set `Level.secondary = 0.70`, `Level.tertiary = 0.58`. `contrast` composites white at `whiteAlpha` over `bg` per channel, then WCAG relative luminance (keep `contrastOnBlack` working; it may call `contrast`).
- [ ] **Step 4:** `swift run PerchChecks` → `ALL CHECKS PASSED` (expected worst case ≈ 4.9:1, tertiary on glass).
- [ ] **Step 5: Commit** `feat(ui): slate colour tokens; text levels raised to stay readable on slate`.

### Task 2: Kit pieces — wash, glass, ring

**Files:**
- Create: `Sources/PerchUI/Kit/Slate.swift`
- Modify: `Sources/PerchSnapshots/KitSheet.swift` (show wash, a large and small glass tile, rings at 0, 0.4, 1)
- Modify: `Sources/PerchChecks/SlateChecks.swift`

**Interfaces:**
- Consumes: Task 1 tokens.
- Produces: `public struct SlateWash: View` (fills its frame; `RadialGradient` centred `.topLeading`, stops corner 0 / mid 0.45 / edge 1, end radius = 1.1 × width); `public extension View { func glass(radius: CGFloat = 18, padding: CGFloat = 13) -> some View }`; `public struct ProgressRing: View { init(done: Int, total: Int, size: CGFloat = 48, lineWidth: CGFloat = 5) }` with `static func fraction(done: Int, total: Int) -> Double`.

- [ ] **Step 1: Failing check:**

```swift
suite("progress ring fraction") {
    expectEqual(ProgressRing.fraction(done: 0, total: 0), 0)
    expectEqual(ProgressRing.fraction(done: 2, total: 5), 0.4)
    expectEqual(ProgressRing.fraction(done: 7, total: 5), 1)
}
```

- [ ] **Step 2:** checks → fail (`ProgressRing` undefined).
- [ ] **Step 3: Implement** `Slate.swift`. Ring: track white 14%, arc `Ink.accent`, round caps, starts at 12 o'clock; centre label "done/total" in `.ptype(.itemTitle)` only when `total > 0`.
- [ ] **Step 4:** checks pass; `swift run PerchSnapshots`, open the kit sheet: wash corner visibly slate, tiles subtle, rings correct.
- [ ] **Step 5: Commit** `feat(ui): slate wash, glass tiles and progress ring`.

### Task 3: Slate behind the open panel

**Files:**
- Modify: `Sources/PerchUI/Chrome/PanelFrame.swift` (drop the `wash` parameter and `CoverWash`; when `drawsBackground`, fill `NotchPanelShape()` with `SlateWash()` instead of `Ink.panel`)
- Delete: `Sources/PerchUI/Kit/CoverWash.swift`
- Modify: `Sources/Perch/UI/PanelRoot.swift` (remove `homeWash` and the `wash:` argument)
- Modify: `Sources/Perch/UI/NotchRootView.swift` (over the black `NotchPanelShape` fill, add `SlateWash().clipShape(NotchPanelShape(top: open ? 12 : 6, bottom: open ? 32 : 10)).opacity(open ? 1 : 0)`, animated with `Feel.open` when opening and `Feel.closeContent` when closing, so it arrives with the shape and is gone before the closed notch settles)
- Modify: `Sources/PerchSnapshots/Screens.swift` (remove the "Home wash" render)

**Interfaces:**
- Consumes: `SlateWash` (Task 2).
- Produces: `PanelFrame.init` without `wash:`; every page drawn on slate in snapshots and the app.

- [ ] **Step 1:** `swift build --product Perch && swift run PerchSnapshots` → compiles; every page snapshot shows the slate wash; `home-wash.png` no longer produced.
- [ ] **Step 2:** `swift run PerchChecks` → pass.
- [ ] **Step 3:** `./scripts/build-app.sh`; record open and close on the MacBook (`screencapture -x -V 5 -R 335,0,800,400`) and read 60 fps frames: the wash fades in with the shape, no frame shows slate outside the shape, closed notch ends pure black.
- [ ] **Step 4: Commit** `feat(ui): slate background behind every page; Home cover wash removed`.

### Task 4: Home data for tiles

**Files:**
- Modify: `Sources/PerchUI/Models/Models.swift` (`HomeModel` gains `todayDone: Int = 0`, `todayTotal: Int = 0`, `shelf: HomePeek = .init()`, `clips: HomePeek = .init()`; new `public struct HomePeek { var count: Int = 0; var images: [NSImage] = [] }`, max 3 images)
- Modify: `Sources/PerchUI/Models/Builders.swift` (`TaskRowModel.todayProgress`)
- Modify: `Sources/Perch/UI/PanelRoot.swift` (`homeModel(now:)` fills them: shelf icons of the first 3 items via `shelf.icon(for:)`; clips: `clips.thumbnails` of the first 3 items that have one; counts from `shelf.items.count` / `clips.history.items.count`, clips count 0 when clips are off)
- Modify: `Sources/PerchChecks/SlateChecks.swift`

**Interfaces:**
- Produces: `public static func todayProgress(_ tasks: [TaskItem], today: DayKey) -> (done: Int, total: Int)` on `TaskRowModel` (same day rule as `todayPreview`: `TaskQueries.today`), and the `HomeModel` fields above.

- [ ] **Step 1: Failing check** `suite("today progress")`: three tasks today (one done) plus one done yesterday → `(1, 3)`; no tasks → `(0, 0)`. Build tasks the way `InsightChecks.swift` does.
- [ ] **Step 2:** checks → fail. **Step 3:** implement. **Step 4:** checks pass; `swift build --product Perch` compiles.
- [ ] **Step 5: Commit** `feat(ui): Home model carries today's progress and Shelf/Clips peeks`.

### Task 5: Home tile grid

**Files:**
- Modify: `Sources/PerchUI/Screens/HomeView.swift` (replace the three columns with the grid; keep `HomeActions`, `AlertStrip`, `NoticeStrip`; strips get `.glass(radius: 14, padding: 0)` look instead of `Ink.fill`)
- Modify: `Sources/PerchSnapshots/Screens.swift` (samples: `todayDone: 2, todayTotal: 5`, shelf/clips peeks from existing sample icons/art; add a "Home nothing playing" render)

**Interfaces:**
- Consumes: `HomeModel` fields (Task 4), `.glass`, `ProgressRing`, `Ink.accent/accentText` (Tasks 1–2), existing `HomeActions.open(_:)`, `toggleTask`, `startFocus`, `pauseFocus`, `resumeFocus`, `stopFocus`, `playPause`, `next`, `previous`, `openMusic`, `join`, `requestCalendar`, `openPrivacy`.
- Produces: `HomeView` with the same public init.

Layout (from `home-widgets-colour.html`): `Grid` of three columns ≈ 1.35 : 1 : 1, rows 84 pt, gap 10.
- Column 1, both rows — **Music tile**: cover full-bleed (`aspectRatio(.fill)`, clipped to radius 18, soft dark shadow), bottom gradient to black 72%, title (`.itemTitle`, 1 line) and artist (`.meta`), progress capsule (white), previous / play-pause / next, live `LevelBars` (album tint, Option 1). Nothing playing: glass tile with "Nothing playing" and `TextButton("Open Music")`. Tap outside the controls → `open(.playing)`.
- Column 2, row 1 — **Up next tile**: calendar dot + title (1 line), countdown in `Ink.accentText` (`.timer(20)`), Join pill trailing when there's a link; live meeting shows the red "Now" instead of the countdown; access states as today. Tap → `open(.upNext)`. The "Then …" line shows only when the tile has room (large text off).
- Column 3, row 1 — **Today tile**: `ProgressRing(done:total:)` + the next one task as a `TaskLine` (check circle toggles it); none left → "Nothing left today". Tap elsewhere → `open(.today)`.
- Column 2, row 2 — **Focus tile**: idle: timer symbol, `focus.idleLabel`, Start pill; active: `focus.display` in `.timer(22)` with Pause/Resume and Stop (finished: Done). Tap → `open(.focus)`.
- Column 3, row 2 — **Shelf | Clips tile**: two halves split by a hairline, each a button: label with count ("Shelf 4", "Clips 6") and up to 3 small images; empty half shows its label in tertiary. Halves → `open(.shelf)` / `open(.clips)`.

- [ ] **Step 1:** `swift run PerchSnapshots` → review `home-busy`, `home-quiet`, `home-focusing`, `home-meeting-now`, `home-no-calendar-yet`, `home-large-text`, `home-long-text`, `home-with-alert`, `home-nothing-playing` against the mockup and Review Focus 1–3 and 5: no clipping, long text truncates, empty states calm, busy Home panel height ≤ 250 pt.
- [ ] **Step 2:** `swift run PerchChecks` → pass; `./scripts/build-app.sh` → builds.
- [ ] **Step 3: Commit** `feat(ui): Home as glass tiles — Music, Up next, Today, Focus, Shelf and Clips`.

### Task 6: Notes and Clips on slate

**Files:**
- Modify: `Sources/PerchUI/Screens/OtherViews.swift` (`NoteDayRow` selected background → `.glass(radius: 10, padding: 0)` look; `NoteText` shows the first line in `.heading` size; `ClipTile` backgrounds → glass fill + stroke instead of `Ink.fill`, newest clip gets a soft dark shadow; filter `SegmentedText` on glass)
- Modify: `Sources/Perch/UI/NoteTextView.swift`: style the first paragraph at 17 pt semibold in the text storage after every edit, without changing the text)

- [ ] **Step 1:** snapshots `notes`, `notes-empty`, `clips`, `clips-one`, `clips-empty`, `clips-off` reviewed against `pages-colour-glass.html`; Notes has no tile around the editor.
- [ ] **Step 2:** build the app; open Notes with the keyboard, type a first line and a second line: the first line is larger, ⌘↩ on line two still makes a task, caret doesn't jump.
- [ ] **Step 3: Commit** `feat(ui): Notes and Clips on slate and glass`.

### Task 7: Shelf and Insights on slate

**Files:**
- Modify: `Sources/PerchUI/Screens/OtherViews.swift` (`ShelfTile` → glass tile, height 126; `DropMore` becomes a dashed tile appended to the grid while `items.count < ShelfView.columns`, replacing the area below; `Stat` → glass tile; each `WeekBars` → glass tile; today's bar and the streak number in `Ink.accent`)

- [ ] **Step 1:** snapshots `shelf`, `shelf-full`, `shelf-empty`, `insights` reviewed against the mockup.
- [ ] **Step 2:** checks pass. **Step 3: Commit** `feat(ui): Shelf and Insights on slate and glass`.

### Task 8: Today, Up next, Music and Focus on slate

**Files:**
- Modify: `Sources/PerchUI/Screens/TodayView.swift`, `UpNextView.swift`, `PlayingView.swift` (incl. `FocusView`)

Group what naturally groups onto glass: Today's day list, Up next's event cards, Music's player block (keeps its album tint and band, Option 1), Focus's dial block. Layout otherwise unchanged; no accent on buttons.

- [ ] **Step 1:** snapshots of all four pages (every state the gallery renders) reviewed; nothing overflows the 380 pt page.
- [ ] **Step 2:** checks pass. **Step 3: Commit** `feat(ui): Today, Up next, Music and Focus on slate and glass`.

### Task 9: Final verification

- [ ] **Step 1:** `swift run PerchChecks` → `ALL CHECKS PASSED`; `swift run PerchSnapshots` → review the whole gallery once more.
- [ ] **Step 2:** `./scripts/build-app.sh`; record on the MacBook and the external display (pointer via `CGWarpMouseCursorPosition`, pages via `open -g 'perch://open?tab=…'`): open, close, Home → each page and back. Read 60 fps frames: wash and tiles stay inside the shape, no frame of slate on the closed notch, page cross-fades clean, glow under the notch still album-coloured.
- [ ] **Step 3:** Settings → "Colour from album art" off: glow, ear bars and Music band go plain; slate and tiles unchanged.
- [ ] **Step 4: Commit** any fixes; report what was recorded and seen and what wasn't verified.
