# Music Permission Up Front Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ask macOS for permission to control Music/Spotify at a clear moment (welcome Continue, or when a player first starts), and show a clear "not allowed" state instead of silently missing covers and controls.

**Architecture:** A pure status type in PerchCore maps `AEDeterminePermissionToAutomateTarget` results; `MusicController` (app) checks/asks per player off the main thread, publishes `permission[app]`, and skips AppleScript for players that aren't allowed. Settings, the Music page and the Home music tile read that status.

**Tech Stack:** Swift 6, SwiftUI/AppKit, CoreServices Apple Events API, Command Line Tools only. Checks: `swift run PerchChecks`. Snapshots: `swift run PerchSnapshots`.

**Spec:** `docs/superpowers/specs/2026-12-05-perch-fewer-permissions-design.md`

## Global Constraints
- Ask only with "Music and Spotify controls" on; ask Spotify only if installed (`com.spotify.client`); Music is `com.apple.Music`.
- Asking/checking runs off the main thread (it can block while the prompt is up).
- A player that isn't allowed receives no AppleScript.
- Copy: Settings "Perch isn't allowed to control Music." (or Spotify) + button "Open System Settings" → `x-apple.systempreferences:com.apple.preference.security?Privacy_Automation`; Music page / Home tile "Allow music controls in Settings".
- `@ViewState` not `@State`; commits without Claude attribution.

## Review Focus
1. Player not running at welcome Continue: no prompt then; the prompt appears the first time that player's broadcast is seen (Task 2 live check).
2. Person clicks Don't Allow: no further prompts, no AppleScript, Settings and the Music tile show the not-allowed state (Task 2/3 snapshot + live).
3. Permission granted later in System Settings: Perch notices on next player start or when Settings opens, and covers/controls return without a relaunch (Task 2 re-check points).
4. "Music and Spotify controls" off: never asks, never shows the not-allowed note (Task 1 check `PlayerPermission.shouldAsk`).
5. Spotify not installed: never asked, never listed (Task 2).

---

### Task 1: Permission status (PerchCore)

**Files:**
- Create: `Sources/PerchCore/Music/PlayerPermission.swift`
- Create: `Sources/PerchChecks/PermissionChecks.swift`; Modify: `Sources/PerchChecks/main.swift` (call `runPermissionChecks()`)

**Interfaces:**
- Produces: `public enum PlayerPermission: Sendable, Equatable { case allowed, denied, notAsked, notRunning, unknown }`, `public static func from(osStatus: Int32) -> PlayerPermission` (`0`→allowed, `-1743`→denied, `-1744`→notAsked, `-600`→notRunning, else unknown), `public static func shouldAsk(_ p: PlayerPermission, controlsOn: Bool) -> Bool` (true only for `.notAsked` with controls on), `public var blocksScripts: Bool` (true for `.denied` and `.notAsked`).

- [ ] **Step 1: Failing checks** `suite("player permission")`: the five `from(osStatus:)` mappings above; `shouldAsk(.notAsked, controlsOn: true) == true`, `shouldAsk(.notAsked, controlsOn: false) == false`, `shouldAsk(.denied, controlsOn: true) == false`, `shouldAsk(.allowed, controlsOn: true) == false`; `PlayerPermission.denied.blocksScripts`, `!PlayerPermission.allowed.blocksScripts`.
- [ ] **Step 2:** `swift run PerchChecks` → fails to compile (`PlayerPermission` undefined).
- [ ] **Step 3:** implement. **Step 4:** checks → `ALL CHECKS PASSED`.
- [ ] **Step 5: Commit** `feat(core): player permission status`.

### Task 2: Ask and respect the permission (app)

**Files:**
- Modify: `Sources/Perch/Services/MusicController.swift`
- Modify: `Sources/Perch/UI/PanelRoot.swift` (`applyWelcomeChoices`)

**Interfaces:**
- Consumes: Task 1.
- Produces on `MusicController`: `private(set) var permission: [PlayerApp: PlayerPermission]`; `func checkPermission(_ app: PlayerApp, ask: Bool)` (background queue; calls `AEDeterminePermissionToAutomateTarget` with an `AEAddressDesc` built from the bundle id via `typeApplicationBundleID`, `typeWildCard`, `typeWildCard`, `askUserIfNeeded: ask`; publishes the result on the main actor; when it becomes `.allowed`, re-runs `queryState(app)`); `func askForPermissions()` (for each of Music and installed Spotify: `checkPermission(app, ask: PlayerPermission.shouldAsk(current, controlsOn:))`, treating an unchecked player as `.notAsked`).

- [ ] **Step 1:** `run(_:_:completion:)` guard also returns `nil` when `permission[app]?.blocksScripts == true`.
- [ ] **Step 2:** call `checkPermission(app, ask: false)` at init for running players, and in `handle(app:parsed:)` the first time a player's broadcast arrives in this session, with `ask: controlsEnabled` when the status is `.notAsked`/unknown (Review Focus 1).
- [ ] **Step 3:** `applyWelcomeChoices()`: when the music choice is on, call `music.askForPermissions()` (even if `controlsEnabled` didn't change) alongside the calendar request.
- [ ] **Step 4:** `swift run PerchChecks` → pass; `./scripts/build-app.sh` builds.
- [ ] **Step 5: Commit** `feat(app): ask for the music permission at the welcome and when a player starts; no scripts without it`.

### Task 3: Not-allowed state in Settings, Music page and Home

**Files:**
- Modify: `Sources/PerchUI/Settings/SettingsScreen.swift` (state `musicPermissionNote: String?`, action `openAutomationPrivacy`; note + button under "Control Music and Spotify" when set)
- Modify: `Sources/PerchUI/Models/Models.swift` (`PlayingModel.needsPermission: Bool = false`, `HomeModel.musicNeedsPermission: Bool = false`)
- Modify: `Sources/PerchUI/Screens/PlayingView.swift`, `Sources/PerchUI/Screens/HomeView.swift` (in the cover's place: lock SF Symbol `lock.fill` + "Allow music controls in Settings", tappable → a new `actions.openMusicSettings`)
- Modify: `Sources/Perch/UI/SettingsView.swift`, `Sources/Perch/UI/PanelRoot.swift` (fill them: note when controls are on and the shown player's permission is `.denied`; Settings re-checks on appear with `ask: false` — Review Focus 3)
- Modify: `Sources/PerchSnapshots/Screens.swift` (renders: `settings-music-not-allowed`, `playing-not-allowed`, `home-music-not-allowed`)

- [ ] **Step 1:** implement views and wiring; `swift run PerchSnapshots` → review the three new renders (copy exactly as in Global Constraints; nothing else on the page shifts).
- [ ] **Step 2:** `swift run PerchChecks` → pass; `./scripts/build-app.sh` builds.
- [ ] **Step 3:** live (owner-assisted, say so first): in System Settings → Automation, Perch → Music off → Settings shows the note, Music tile shows "Allow…"; turn it on → covers/controls return after Music next starts or Settings reopens.
- [ ] **Step 4: Commit** `feat(ui): clear 'not allowed' state for music controls`.
