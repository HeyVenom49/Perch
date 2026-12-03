# Notch Planner — Design

Date: 2026-12-03 · Status: approved by owner 2026-12-03
Working name: **Perch** (builder's call; the folder is `notchowl` but the app must not use that name — it belongs to a real commercial product).

## Intent

A personal macOS app that turns the MacBook notch into a daily workspace: tasks, notes, focus timer, calendar, clips and music, one click away. Inspired by notchowl.com in scope and interaction, but built for one user (the owner) on their own Mac. Not distributed, not sold.

**Why:** the owner wants the notch to be useful, and a productivity hub living there is the experience they want — always reachable, never a window to manage.

## Goals

- Click the notch (or press ⌥N) → a panel drops out of the notch with the workspace; click away / Esc closes it.
- Everything works offline; data stays on this Mac.
- Feels native, fast, and quiet: opens instantly, animates out of the notch shape, doesn't steal focus from the user's work longer than needed.
- Built in usable stages; each stage is a working app.

## Non-goals

- No license system, onboarding flow, auto-updater, localization, App Store or notarized distribution.
- No iPhone app, no cloud sync of our own (Reminders sync covers phone access).
- No MCP / AI agent integration (not requested).
- No calendar writes — calendar is read-only.

## Anti-goals (failure even if it "works")

- The panel gets in the way: covers content when closed, grabs keyboard focus unexpectedly, or flickers over full-screen apps.
- Data loss: a crash or quit loses tasks or notes.
- Noticeable battery/CPU drain from polling (music, clipboard, calendar).
- Looks like a generic template or a clone of NotchOwl's visuals.

## Constraints

- **Deployment target macOS 26** (builder's call: only the owner's Mac runs it — macOS 27, assumed Apple silicon MacBook with a notch — and this lets us use mature SwiftData incl. history tracking).
- **No Xcode** (owner's decision: disk space). Build with the installed Command Line Tools (Swift 6.4) via Swift Package Manager plus a build script that assembles, signs and installs the `.app` bundle (Info.plist with privacy usage strings, entitlements, resources). Swift 6 / SwiftUI with AppKit where needed (borderless `NSPanel` at status-bar level for the notch overlay).
- **Signing:** a one-time **self-signed code-signing certificate** created in the login keychain, used for every build. A stable identity + stable bundle ID keeps macOS privacy permissions (Calendar, Reminders, Apple Events, Speech, Microphone) from resetting on each rebuild. (Free Apple ID signing needs Xcode, so it's out.) Not sandboxed.
- Storage: builder's choice that works with Command Line Tools alone — verify SwiftData macros build without Xcode in the first task; fall back to SQLite (e.g. GRDB via SwiftPM) if not.
- Apple's system-wide Now Playing (MediaRemote) is restricted since macOS 15.4. Music support targets **Apple Music and Spotify** via their scripting interfaces (Apple Events permission). Browser audio is best-effort: builder spikes the MediaRemote route on macOS 27 early in Stage 2 and keeps it only if it works without hacks that break on updates.

## Approaches considered

| | Approach | Trade-off | Decision |
|---|---|---|---|
| A | Native Swift/SwiftUI in an Xcode project | Needs a ~15 GB Xcode install; enables widgets, App Intents (Siri/Shortcuts) | Chosen first, then **rejected** by owner (disk space) |
| B | Native Swift via SwiftPM + build script, no Xcode | No install; no desktop widgets, no native Siri/App Intents | **Chosen** by owner |
| C | Electron / web tech | Poor notch overlay control, weak EventKit/Speech access | Dropped |

## Features and stages

### Stage 1 — Shell, Tasks, Notes, Focus
- **Notch shell:** borderless non-activating panel anchored to the notch of the built-in display, drawn black to blend with the notch. Closed state: invisible except for live items (running timer, now-playing) shown as slim "ears" left/right of the notch. Open: expands downward with a spring animation. Opens on click on notch area or ⌥N (global hotkey). Closes on click outside, Esc, or ⌥N. On Macs/screens without a notch, opens from top-center below the menu bar. Hides when a full-screen app is frontmost on that screen.
- **Tabs inside the panel:** Today (tasks), Notes, Focus, Calendar, Clips, Music — as a compact icon row; last tab remembered.
- **Tasks:** add, complete, edit, delete, reorder; optional due date/time; Today list + Inbox (no date); unfinished past tasks carry forward to Today; attach links/files (stored as bookmarks/URLs).
- **Notes:** one autosaving note per day, browse previous days; ⌘↩ on a line converts it into a task.
- **Focus:** countdown (presets + custom) or stopwatch; pause/resume/+5 min; pauses on sleep; running time shown in the notch ear when closed; chime + notch pops open at the end; ambient sounds (brown noise, pink noise, rain, ocean — noise generated, rain/ocean from bundled royalty-free loops).
- **Persistence:** SwiftData (or SQLite) in Application Support; saves on every change.
- **Menu bar item:** open panel, start/stop focus, settings, quit. Launch at login toggle.

### Stage 2 — Music, Calendar, Clips
- **Music:** now-playing (art, title, artist, progress) for Apple Music and Spotify; play/pause, next, previous, scrub. Shows as a notch ear while playing (artwork left, animated level bars right). Event-driven via distributed notifications, not tight polling.
- **Calendar:** EventKit read access; next 14 days; meetings show a Join button when a Zoom/Meet/Teams/Webex link is found in URL/notes/location; notch opens with a chime N minutes before (default 2) with Join/Dismiss. **All calendar sources** (owner's decision): everything in Apple Calendar (iCloud, and Google/Outlook/Exchange added via Internet Accounts) plus subscribed **ICS URLs** added in the app's settings. Calendly/Cal.com API integration is out of scope.
- **Live alerts:** due task reminders and meeting alerts open the notch with a chime; snooze/done actions; overlapping alerts queue.
- **Full-screen behaviour** (owner's decision): when a full-screen app is frontmost, meeting alerts play the chime **and** show a small banner at the top of that screen (title, time, Join, Dismiss) without opening the panel; task and timer alerts only chime. The panel itself stays hidden over full-screen apps.
- **Clips:** watch the pasteboard (change-count polling at ~0.5 s, cheap) and the screenshot folder; keep the last ~30 items; click to copy, drag out to other apps, attach to a task; toggle off in settings; skip items marked concealed/transient (password managers).

### Stage 3 — Smarter planning
- **Natural-language entry:** parse dates/times from task text ("call mom tomorrow at 5pm") using NSDataDetector plus small custom rules; show the parsed date before saving.
- **Voice input:** on-device Speech recognition into the add-task field.
- **Reminders sync:** optional two-way sync with a dedicated Reminders list via EventKit; off by default.
- **Week view:** next 7 days + Inbox; drag tasks between days.
- **Plan my day / Wrap up:** fit today's untimed tasks into free calendar slots (priority order) with reminders; end-of-day summary that moves leftovers to tomorrow or Inbox. Offered once a day, can be disabled.
- **Insights:** tasks completed, focus time, streak, best focus hours.

### Stage 4 — Around the Mac
- **Shortcuts (substitute for App Intents):** a `perch://` URL scheme — `add?text=…`, `focus/start?minutes=…`, `focus/stop`, `open`, `today` (copies today's summary to clipboard) — usable from Shortcuts' "Open URL" action and so from Siri by running the shortcut.
- **Spotlight:** index open tasks with Core Spotlight (works without Xcode).
- **External monitors:** draw a virtual notch at top-center of each external screen; panel follows the screen with the pointer; setting to disable.
- **Dropped (needs Xcode):** desktop widgets, native Siri/App Intents actions. Revisit only if the owner installs Xcode later.

## Settings (all stages, added as features land)
Panel width/height/text size, light/dark/system, which screen, hotkey, launch at login, alert lead time, clips on/off, Reminders sync, plan/wrap-up prompts, export data as JSON.

## Visual identity (builder's proposal, owner to react on first build)
- The open panel is a continuation of the notch: true black, continuous-curve corners that flow out of the notch's own radius, no window chrome.
- One warm accent (amber, "dawn light") for active states, the running timer, and alerts; everything else in greys on black — calm, nocturnal.
- SF Pro Rounded for numerals (timer, times), SF Pro for text; tabular figures for the timer.
- Motion: spring expand from the notch shape; ears slide out sideways; no bouncing icons.
- In light mode the panel stays dark (it is the notch); "light" affects only inner surfaces subtly — builder's call whether light mode is worth it.

## Left to the builder
Data model and storage tech, architecture, hotkey implementation, noise synthesis approach, link-detection rules, file layout, test strategy (unit tests for parsing, carry-forward, scheduling, sync mapping; manual checks for UI/permissions).

## Open with the owner
- App name (working name "Perch"); can change any time before Stage 4.
