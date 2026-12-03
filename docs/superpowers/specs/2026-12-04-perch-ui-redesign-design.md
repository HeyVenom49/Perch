# Perch UI Redesign — Design

Date: 2026-12-04 · Status: awaiting owner approval (builder check done; answers below marked *builder's call*)
Builds on: `2026-12-03-notch-planner-design.md` (features unchanged). Branch base: `shelf`.

## Intent

Replace every visible surface of Perch with a polished, native-feeling design. The owner's words: "I want a polished UI, not any AI-generated UI." References they chose: **NotchNook** and **Apple's own apps**. Behaviour underneath (data, sync, calendar, alerts, hover, shelf, URL commands) stays as it is.

## Goals
- Looks like the notch itself grew: pure black, no boxes inside, content sits on black.
- Reads like Apple's apps: system type and SF Symbols, three shades of white for hierarchy, standard control sizes, consistent spacing.
- Glance first: opening the notch answers "what's now?" without choosing anything.
- One coherent system: every screen built from the same small kit of tokens and components.

## Non-goals
- No feature changes (except navigation, below). No new data, no new permissions.
- No light mode (the panel is the notch; it is always black).
- No change to hover/⌥N/click behaviour, alerts logic, sync, shelf logic.

## Anti-goals (failure even if it works)
- Anything that reads as generated: emoji or text glyphs as icons, every element in a rounded card, gradients standing in for content, accent colour sprinkled on chrome, all-caps tracked labels, middle-dot meta strings, decorative motion.
- A row of unlabeled icons to learn (owner rejected it explicitly).
- Copying NotchNook's exact layout or look — inspiration only; Perch keeps its own identity.

## Approaches considered
| | Approach | Trade-off | Decision |
|---|---|---|---|
| A | Rebuild only the view layer on a shared design kit; keep services | Most work in UI, none below; consistent result | **Chosen** (only sensible way) |
| B | Restyle existing views in place | Keeps rejected layouts (icon row, cramped columns) | Rejected |
| C | Rewrite the whole app | Throws away tested behaviour for no visual gain | Rejected |

Visual direction chosen by owner after three HTML directions and two rounds of native renders: **C's glance-home structure, A's black look, then NotchNook/Apple polish; navigation option B (no tab bar).**

## Design system (tokens)

**Colour**
- Panel: `#000000` (true black — it is the notch).
- Text: primary `white`, secondary `white 56%` (6.5:1), tertiary `white 46%` (4.5:1 — the faintest allowed for any text), decorative/disabled `white 32%` (non-text only: dividers' neighbours, placeholder glyphs), hairline `white 10%`, control fill `white 8%`.
- Colour comes only from content: album art, calendar colours (from EventKit/ICS), and system red for "live/now" (a meeting in progress, recording/dictation). No brand accent on chrome. The old amber is retired.
- Prominent button: white fill, black text (e.g. Join). Secondary button: `white 8%` fill, white text.

**Type** (system font; never a custom face)
- Section title: 12 pt semibold, secondary, followed by `chevron.right` 9 pt bold tertiary when it opens a full view.
- Item title: 13 pt semibold primary. Body/list: 13 pt regular primary. Meta: 12 pt secondary/tertiary.
- Full-view heading: 15 pt semibold primary + 12 pt tertiary count.
- Numbers: `.monospacedDigit()` everywhere times/durations appear; the large focus timer uses SF Pro Rounded semibold.
- Sentence case everywhere; no all-caps labels; no "·" meta joins (use line breaks or spacing).

**Icons**: SF Symbols only, sized to the adjacent text (13 pt with 13 pt text), `.regular`/`.medium` weights. Used only where an icon is the universal convention (media controls, checkbox circles, plus, mic, video for Join, chevron for "opens"). Never as navigation.

**Spacing & shape**
- 4 pt base grid. Panel inner padding 26 pt horizontal, 22 pt bottom. Column gap 18 pt each side of a 1 pt `white 10%` divider.
- Row height 26 pt for task/list rows. Control height 24 pt (capsules). Text field height 32 pt, radius 9.
- Panel shape: notch shoulders radius 12, bottom radius 32. Album art radius 14 (large) / 4 (ears). No other rounded containers on Home.

**Motion**: one spring for open/close (existing). Content cross-fades when switching views (0.18 s). Live elements only: music level bars, the running timer. No hover animations on rows beyond a `white 6%` highlight.

## Navigation (option B)

- **Home** is what opens (hover, click, ⌥N). No tab bar.
- Top row (the band beside the notch, 32 pt): left of the notch **the date** ("Thursday 4 December", secondary); right of the notch quiet words **Notes · Clips · Shelf · Insights** (13 pt tertiary, primary on hover; no separators drawn — spacing only) and a `gearshape` that opens Settings.
- Home sections have titles that open full views: **Playing ›** (music + focus), **Up next ›** (calendar), **Today ›** (tasks).
- Full views show a **back** affordance in the top-left band ("‹ Home", secondary) replacing the date; the right-hand words stay so any place is one click away.
- Keyboard: ⌘1 Home, ⌘2 Today, ⌘3 Up next, ⌘4 Playing, ⌘5 Notes, ⌘6 Clips, ⌘7 Shelf, ⌘8 Insights; Esc in a full view returns Home (Esc on Home closes the panel, as now).
- Ears beside the closed notch and alert behaviour are unchanged; tapping music ears opens Playing, timer ears open Playing (focus part).
- `perch://open?tab=` keeps working, mapped to the new places (`tasks`→Today, `calendar`→Up next, `focus`/`music`→Playing).

## Panel size and settings (*builder's call*)
- Fixed sizes per place, 720 pt wide everywhere; height Home ~200 pt, full views 380 pt; the panel springs between them when you navigate (same spring as opening). Hover hit-region follows the current frame.
- The old Width/Height sliders go away (the design is laid out for these sizes). Text size stays as three steps (Small / Default / Large: 0.92 / 1.0 / 1.1) that scale fonts; layouts use flexible stacks so Large still fits.

## Which place opens (*builder's call*)
- Hover, click and ⌥N always open **Home** (glance first), not the last place.
- Deep links go straight to their place: dropping files → Shelf; Spotlight result → Today; `perch://open?tab=` → that place; music/timer ears → Playing; an alert → Home with the alert strip.
- ⌘1–⌘8 and Esc work when the panel has the keyboard (click or ⌥N), as today; a hover-open never takes the keyboard (unchanged).

## Top band without a physical notch
The band splits around the notch rectangle the app already computes (hardware ~180–204 pt or the 190 pt virtual notch); both sides fit in 720 pt (left: date or "‹ Home"; right: four words + gear ≈ 300 pt).

## Screens

Each screen has defined **empty** and **permission** states; copy is plain, sentence case, tells you what to do.

**Home** (720 × ~200 pt): three columns.
1. *Playing* (240 pt): art 84 pt, title, artist, thin progress, ⏮ ⏯ ⏭. Nothing playing → "Nothing playing" + "Open Music" text button. Focus running → the column shows the focus timer on top (large rounded numerals, Pause/+5/Stop) and, if music is playing, a compact row under it (art 28 pt, title, play/pause). *Builder's call.*
2. *Up next* (168 pt): calendar dot + title, time range, "In 3 h 48 min", Join (prominent) when a link exists; in-progress meeting shows a red dot + "Now". No more today → "No more meetings today" + tomorrow's first event in tertiary. No calendar access → "Show my calendar" button.
3. *Today* (flex): up to 4 tasks (open first by time, carried shows `arrow.uturn.backward` tertiary), "N more" link, inline "Add task" row that becomes a field on click (plain-English parsing + mic, preview line under it). Alert (meeting/task): a full-width strip above the three columns (title, time, Join/Snooze/Dismiss or Done/Snooze/Dismiss); the panel grows by its height (~56 pt) with the open spring. *Builder's call.*

**Today (tasks)**: as rendered in `native-tasks.png`: Today column (heading + count, Day/Week control, add field with mic and parse preview, rows, Plan my day / Wrap up as text buttons at the bottom) and Inbox column (200 pt). Week mode: vertical list of 7 day headings with rows; drag between days and Inbox. Plan/Wrap-up cards render inline at the top of the Today column, styled as plain text blocks with two buttons (no tinted boxes).

**Up next (calendar)**: day headings (Today, Tomorrow, weekday dates) with rows: colour dot, time (monospaced, secondary), title, location tertiary, Join on the right. Permission/empty states as above; ICS errors shown in Settings, not here.

**Playing (music + focus)**: left: art 160 pt, title/artist/album, scrubber with times, controls. Right: Focus — large timer, presets as text buttons (15 25 45 60, Stopwatch), sounds as text buttons (Off Brown Pink Rain Ocean), volume slider. Nothing playing → left shows "Nothing playing in Music or Spotify".

**Notes**: left 140 pt list of days (Today, Yesterday, dates; selected primary, others tertiary); right editor on black with 13 pt text, `white 8%` caret line highlight none; placeholder "Write anything. ⌘↩ turns a line into a task." Read-only text when hover-opened (existing behaviour).

**Clips**: horizontal strip of previews (text/link/image/file) at 120 × 88, radius 10 (previews are content, so they may be rounded), label + relative time under each; "Clear" text button. Off → "Clips are off" + "Turn on".

**Shelf**: grid of file icons (48 pt) with names, "Drag all", "AirDrop" (text buttons), "Clear". Empty → dashed drop outline (white 10%) with "Drop files here" and one line on moving/AirDrop.

**Insights**: four numbers as large rounded numerals with small labels (no boxes), a 7-day bar strip (white bars; today white, others white 35%), "You focus best 10–12" line.

**Settings window**: standard macOS grouped `Form` (already native); copy pass only, sections reordered to match the new places.

**Ears, banner, alert card**: ears keep sizes; timer ears use white numerals (red only when < 1 min); full-screen banner restyled to black capsule with the same type/buttons.

## Constraints
- Swift 6.4 Command Line Tools only (no Xcode): no macros except `@Observable`; `@ViewState` alias for `@State`; `ImageRenderer` cannot draw AppKit-backed controls (Slider, Picker, TextField) — the snapshot tool shows those as placeholders, so controls that must look exact in reviews are drawn with custom SwiftUI where reasonable (segmented Day/Week, text buttons); system Slider/TextField stay in the app.
- To render real app views for review, the view layer moves into a library target **`PerchUI`** (imported by the `Perch` app and a new `PerchSnapshots` tool that renders each screen with sample data to PNG). *Builder's call:* only views and the design kit move; views take plain data (small `Sendable` structs such as `HomeModel`, `TaskRowModel`, `NowPlayingModel`) plus action closures. Services (EventKit, AppleScript, sync, shelf, clipboard) stay in the app target, which builds those models from the services — so the snapshot tool never starts timers or asks for permissions.
- Performance: Home renders under 16 ms; no per-frame work except live bars/timer.
- Accessibility: all text meets 4.5:1 on black (tertiary is 46% white = 4.5:1; 32% white is 2.7:1 and is never used for text); VoiceOver labels on icon-only controls; respects Reduce Motion (cross-fades become instant, bars static).

## Process
1. Design kit (tokens + components) with snapshot renders of the kit.
2. Each screen: build in `PerchUI` with sample data → render PNG (all states) → owner reviews → wire into the app.
3. Final pass on the installed app: hover, alerts, ears, banner in context.

## Left to the builder
Exact component APIs, sample data, file layout inside `PerchUI`, snapshot tool CLI, how navigation state is stored, animation details within the motion rule above. Where a render and a number in this doc disagree, the reviewed render wins and the doc is updated.
