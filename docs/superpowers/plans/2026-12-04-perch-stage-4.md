# Perch Stage 4 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans.

**Goal:** Shortcuts/Siri via a `perch://` URL scheme, Spotlight search for open tasks, and drawn notches on external displays.

**Spec:** `docs/superpowers/specs/2026-12-03-notch-planner-design.md` (Stage 4). Earlier global constraints apply (CLT only, `@ViewState`, checks via `swift run PerchChecks`).

## Global Constraints
- URL commands (case-insensitive host/path): `perch://add?text=<phrase>` (plain-English dates; optional `&inbox=1`), `perch://focus/start?minutes=N` (1–180, default 25; `minutes=0` or `mode=stopwatch` → stopwatch), `perch://focus/stop`, `perch://open[?tab=tasks|notes|focus|calendar|clips|music|insights]`, `perch://today` (copies a plain-text summary of today's tasks and events to the clipboard and shows a "Copied" toast). Unknown commands are ignored and logged. URL commands never take keyboard focus except `open`.
- Spotlight: Core Spotlight index of **open** tasks only (title, day/time as description, keywords "Perch", "task"); domain `local.perch.tasks`; re-indexed (debounced 3 s) on task changes; removed when done/deleted; selecting a result opens Perch on the Tasks tab. Toggle in Settings (default on); turning off deletes the index.
- External displays: a virtual notch (190 × menu-bar height, black, rounded bottom) at the top centre of each non-built-in screen; clicking it opens Perch there; hidden over full-screen apps (no `.fullScreenAuxiliary`); setting "Show a notch on other displays" (default on). On Macs without a built-in notch the main screen already has the virtual notch, so no extra panel there.

## Review Focus
1. Malformed URLs (missing params, huge minutes, garbage text, percent-encoding, `perch:add` without slashes) → safe defaults or ignored. Checks in Task 1.
2. `perch://add` with blank text → nothing created. Check in Task 1/3.
3. Displays plugged/unplugged while running → notch panels added/removed, no orphaned windows. Manual Task 4.
4. Spotlight index never contains done or deleted tasks. Check in Task 2 (pure diff) + manual.

### Task 1: URL command parsing (core) — `Sources/PerchCore/Commands/PerchCommand.swift`
`enum PerchCommand: Equatable { case add(text: String, inbox: Bool), focusStart(minutes: Int?) /* nil = stopwatch */, focusStop, open(tab: String?), today }`, `static func parse(_ url: URL) -> PerchCommand?`; plus `enum TodaySummary { static func text(tasks:, events:, now:, calendar:) -> String }`. Checks for every command, defaults, clamping, case, bad input; summary format ("Today — Fri 4 Dec", "Tasks:" bullets with times, "↩" for carried, "Events:" with times, "Nothing planned." when empty).

### Task 2: Spotlight diff (core) — `Sources/PerchCore/Commands/SpotlightPlan.swift`
`struct SpotlightItem: Equatable { id: String; title: String; detail: String }`; `enum SpotlightPlan { static func items(for tasks: [TaskItem], today: DayKey) -> [SpotlightItem]; static func diff(old: [SpotlightItem], new: [SpotlightItem]) -> (upsert: [SpotlightItem], delete: [String]) }`. Checks: done tasks excluded; unchanged items not re-upserted; removed ids deleted.

### Task 3: App — URL handling + Spotlight service
Info.plist `CFBundleURLTypes` (`perch`); `NSAppleEventManager` `kAEGetURL` handler → `CommandRunner`; `SpotlightIndexer` (CSSearchableIndex) with stored last-indexed items in UserDefaults; `application(_:continue:)` for `CSSearchableItemActionType` → open Tasks. Verify with `open "perch://…"` from the shell: add → task in perch.json; focus/start → ears appear; today → clipboard text; Spotlight via `mdfind`-independent check of index calls (owner verifies in Spotlight UI).

### Task 4: App — external display notches
`ExternalNotches` manages one `NotchPanel`-style borderless panel per non-home screen, rebuilt on `didChangeScreenParametersNotification`; click → `controller.open()` (pointer is on that screen). Verify window list shows a 190-wide panel at the top centre of the external screen.

### Task 5: Settings + final verification
Settings sections: "Shortcuts & Siri" (the URL list with copy buttons and a one-line how-to), Spotlight toggle, external notch toggle.
