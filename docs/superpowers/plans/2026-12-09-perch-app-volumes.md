# Per-app volume Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On the Music page, list the apps making sound right now, each with its own volume slider and mute, so one app can be turned down without the others.

**Architecture:** Pure rules (grouping helper processes under their app, which apps need a session, mute/level bookkeeping) live in PerchCore and are checked in PerchChecks. The app target gets `AppAudioList` (live list of apps outputting audio, from Core Audio process objects) and `AppVolumes` (persisted levels plus one `AppVolumeSession` per app below 100 %: a muted-when-tapped process tap in a private aggregate with the current output, re-played × gain). PerchUI gets a model, a list card and a toggle button; `PanelRoot` wires them.

**Tech Stack:** Swift 6, SwiftUI, Core Audio process taps (`CATapDescription`, `AudioHardwareCreateProcessTap`, aggregate devices), macOS 26; checks via `swift run PerchChecks`, snapshots via `scripts/snapshots.sh`.

**Spec:** `docs/superpowers/specs/2026-12-09-perch-app-volumes-design.md`

## Global Constraints

- No new permission prompt: reuse the existing audio-capture permission; nothing in Info.plist/entitlements changes.
- Apps at 100 % and not muted get no tap and no session.
- Levels 0…1, no boost above 100 %.
- Persist levels in `UserDefaults` key `appVolume.levels` (`[String: Double]`, bundle ID → level) and mutes in `appVolume.muted` (`[String]`).
- Exclude Perch's own process from the list.
- Grace before a quiet app leaves the list: 3 s. An app with a level < 1 or muted stays listed while running.
- List card caps at 4 visible rows, then scrolls.
- No Claude attribution in commits (owner's rule); commit only when the owner asks.

## Review Focus

1. **Output device changes while an app is turned down** (AirPods connect): the app must keep its level on the new device, not go silent or full. → Task 3 step "rebuild on output change" + Task 5 manual check.
2. **App quits while turned down, then relaunches:** session torn down without crashing (dead process objects); level re-applied when it plays again. → Task 1 check `needsSession` with `running: false`; Task 3 teardown on process-list change.
3. **Brave opens a new tab (new helper process) while turned down:** the new helper must be captured too, or that tab plays at full volume. → Task 1 grouping check with a second helper; Task 3 rebuild when an app's process set changes.
4. **Dragging a slider fast:** must not create/destroy sessions per drag step or block the main thread; only gain changes. → Task 3 `setLevel` only updates gain when a session exists.
5. **Perch quits/crashes with an app at 20 %:** app back to full volume. → Task 5 manual check (Core Audio destroys a dead process's taps and aggregates).

---

### Task 1: Per-app volume rules (PerchCore)

**Files:**
- Create: `Sources/PerchCore/Music/AppVolumeRules.swift`
- Create: `Sources/PerchChecks/AppVolumeChecks.swift`
- Modify: `Sources/PerchChecks/main.swift` (call `runAppVolumeChecks()`)

**Interfaces:**
- Produces:
  - `public struct AudioProcessInfo: Equatable, Sendable { public var pid: Int32; public var bundleID: String?; public var isRunningOutput: Bool }`
  - `public struct RegularApp: Equatable, Sendable { public var pid: Int32; public var bundleID: String; public var name: String }`
  - `public struct AudioApp: Equatable, Sendable, Identifiable { public var id: String /* app bundle ID, or "pid:<n>" */; public var name: String; public var pids: [Int32] /* sorted */; public var playing: Bool }`
  - `public enum AppVolumeRules { static func group(processes: [AudioProcessInfo], apps: [RegularApp], ownPID: Int32) -> [AudioApp]; static func needsSession(level: Double, muted: Bool, running: Bool) -> Bool; static func listed(app: AudioApp, quietSince: Date?, now: Date, level: Double, muted: Bool) -> Bool; static let grace: TimeInterval = 3 }`
  - `public struct AppVolumeLevels: Equatable, Sendable { public var levels: [String: Double]; public var muted: Set<String>; func level(_ id: String) -> Double /* default 1 */; func effectiveGain(_ id: String) -> Double /* 0 if muted */; mutating func set(_ level: Double, for id: String) /* clamps 0…1; removes key at 1; setting > 0 unmutes */; mutating func toggleMute(_ id: String) }`

- [ ] **Step 1: Write the failing checks** in `AppVolumeChecks.swift`, `@MainActor func runAppVolumeChecks()`:

```swift
suite("group helpers under their app") {
    let apps = [RegularApp(pid: 10, bundleID: "com.brave.Browser", name: "Brave"),
                RegularApp(pid: 20, bundleID: "com.apple.Music", name: "Music")]
    let procs = [AudioProcessInfo(pid: 11, bundleID: "com.brave.Browser.helper", isRunningOutput: true),
                 AudioProcessInfo(pid: 12, bundleID: "com.brave.Browser.helper.renderer", isRunningOutput: false),
                 AudioProcessInfo(pid: 20, bundleID: "com.apple.Music", isRunningOutput: true),
                 AudioProcessInfo(pid: 99, bundleID: "local.perch.app", isRunningOutput: true),
                 AudioProcessInfo(pid: 30, bundleID: "com.example.daemon", isRunningOutput: true)]
    let g = AppVolumeRules.group(processes: procs, apps: apps, ownPID: 99)
    expectEqual(g.map(\.id), ["com.apple.Music", "com.brave.Browser", "com.example.daemon"], "sorted by name, Perch excluded")
    expectEqual(g.first { $0.id == "com.brave.Browser" }?.pids, [11, 12], "every helper captured")
    expectEqual(g.first { $0.id == "com.brave.Browser" }?.playing, true, "any helper playing")
    expectEqual(g.first { $0.id == "com.brave.Browser" }?.name, "Brave")
    expectEqual(g.first { $0.id == "com.example.daemon" }?.name, "com.example.daemon", "no app: bundle ID as name")
    let noID = AppVolumeRules.group(processes: [AudioProcessInfo(pid: 7, bundleID: nil, isRunningOutput: true)], apps: [], ownPID: 1)
    expectEqual(noID.map(\.id), ["pid:7"])
}
suite("prefix match needs a dot boundary") {
    let g = AppVolumeRules.group(processes: [AudioProcessInfo(pid: 5, bundleID: "com.apple.MusicRecognition", isRunningOutput: true)],
                                 apps: [RegularApp(pid: 20, bundleID: "com.apple.Music", name: "Music")], ownPID: 1)
    expectEqual(g.map(\.id), ["com.apple.MusicRecognition"])
}
suite("session only when turned down and running") {
    expect(!AppVolumeRules.needsSession(level: 1, muted: false, running: true), "full volume: untouched")
    expect(AppVolumeRules.needsSession(level: 0.4, muted: false, running: true))
    expect(AppVolumeRules.needsSession(level: 1, muted: true, running: true))
    expect(!AppVolumeRules.needsSession(level: 0.4, muted: false, running: false), "quit: tear down")
}
suite("listed while playing, for the grace, or while turned down") {
    let t = Date(timeIntervalSince1970: 1000)
    let a = AudioApp(id: "x", name: "X", pids: [1], playing: false)
    expect(AppVolumeRules.listed(app: a, quietSince: t, now: t.addingTimeInterval(2.9), level: 1, muted: false))
    expect(!AppVolumeRules.listed(app: a, quietSince: t, now: t.addingTimeInterval(3.1), level: 1, muted: false))
    expect(AppVolumeRules.listed(app: a, quietSince: t, now: t.addingTimeInterval(60), level: 0.5, muted: false))
    expect(AppVolumeRules.listed(app: a, quietSince: t, now: t.addingTimeInterval(60), level: 1, muted: true))
}
suite("levels: defaults, clamp, mute restores") {
    var l = AppVolumeLevels(levels: [:], muted: [])
    expectEqual(l.level("a"), 1)
    l.set(0.4, for: "a"); expectEqual(l.level("a"), 0.4); expectEqual(l.effectiveGain("a"), 0.4)
    l.toggleMute("a"); expectEqual(l.effectiveGain("a"), 0); expectEqual(l.level("a"), 0.4, "level kept under mute")
    l.toggleMute("a"); expectEqual(l.effectiveGain("a"), 0.4, "unmute returns to 40 %")
    l.set(1.7, for: "a"); expectEqual(l.level("a"), 1); expect(l.levels["a"] == nil, "100 % not stored")
    l.toggleMute("b"); l.set(0.3, for: "b"); expect(!l.muted.contains("b"), "dragging up unmutes")
    l.set(-1, for: "c"); expectEqual(l.level("c"), 0)
}
```

- [ ] **Step 2: Run to see it fail** — `swift build --product PerchChecks` → errors "cannot find 'AppVolumeRules' / 'AudioProcessInfo' in scope".
- [ ] **Step 3: Implement** `AppVolumeRules.swift` with the interfaces above. Grouping: process with bundle ID equal to an app's bundle ID or starting with `appBundleID + "."` belongs to that app (longest matching app wins); otherwise group by its own bundle ID, else `"pid:<n>"`. Drop processes whose PID is `ownPID` or whose bundle ID equals Perch's. Sort by `name.localizedCaseInsensitiveCompare`.
- [ ] **Step 4: Run** `swift run PerchChecks 2>&1 | tail -3` → `ALL CHECKS PASSED`.

---

### Task 2: Live list of apps making sound (`AppAudioList`)

**Files:**
- Create: `Sources/Perch/Services/AppAudioList.swift`

**Interfaces:**
- Consumes: `AudioProcessInfo`, `RegularApp`, `AudioApp`, `AppVolumeRules.group/listed/grace` (Task 1).
- Produces: `@MainActor @Observable final class AppAudioList { private(set) var apps: [AudioApp]; func processObjects(for app: AudioApp) -> [AudioObjectID]; var onProcessesChanged: (() -> Void)?; init(levels: @escaping @MainActor (String) -> (level: Double, muted: Bool)) }`
  - `apps` is already filtered by `AppVolumeRules.listed` (it needs the level/mute lookup, hence the init closure).

- [ ] **Step 1: Implement.** Read `kAudioHardwarePropertyProcessObjectList` (global scope) → for each object read `kAudioProcessPropertyPID`, `kAudioProcessPropertyBundleID` (CFString), `kAudioProcessPropertyIsRunningOutput` (UInt32). Regular apps from `NSWorkspace.shared.runningApplications` with `.regular` policy. Listen (block listeners on `.main`) to the process list and to each object's `IsRunningOutput`; re-register per-object listeners when the list changes, remove them for objects that left. Track `quietSince[id]`; re-evaluate once more after `AppVolumeRules.grace` (a single `Task.sleep`, cancelled on the next change) so a quiet app drops out on time. Call `onProcessesChanged` when any app's `pids` set changes. Keep a `[Int32: AudioObjectID]` for `processObjects(for:)`.
- [ ] **Step 2: Build** `swift build 2>&1 | grep -E "error" ` → no output.
- [ ] **Step 3: Probe on the Mac.** Add a temporary `NSLog("Perch apps: \(apps.map(\.id))")` on change, build the app (`scripts/build-app.sh --no-install`), quit the installed Perch, run `build/Perch.app` (send any `perch://` link with `open -a build/Perch.app …`, never bare `open`, or the installed copy launches too), play Music and a Brave video → `log show --last 1m --predicate 'process == "Perch"' | grep "Perch apps"` shows both, Brave once. Remove the log line.

---

### Task 3: Turning an app down (`AppVolumeSession`, `AppVolumes`)

**Files:**
- Create: `Sources/Perch/Services/AppVolumeSession.swift`
- Create: `Sources/Perch/Services/AppVolumes.swift`
- Modify: `Sources/Perch/Services/AudioOutputs.swift` (add `var onOutputChanged: (() -> Void)?`, called from `current`'s `didSet`)

**Interfaces:**
- Consumes: `AppVolumeLevels`, `AppVolumeRules.needsSession` (Task 1); `AppAudioList.apps / processObjects(for:) / onProcessesChanged` (Task 2); `AudioOutputs.current`, `onOutputChanged`.
- Produces:
  - `final class AppVolumeSession { static func start(processes: [AudioObjectID], outputUID: String, gain: Float) throws(AudioTapError) -> AppVolumeSession; func setGain(_ g: Float); func tearDown() }` (reuse `AudioTapError` from `AudioLevels.swift`; move the small `check/read/readCF` helpers into a shared `CoreAudioHelpers.swift` if needed rather than copying them).
  - `@MainActor @Observable final class AppVolumes { private(set) var levels: AppVolumeLevels; private(set) var failed: Set<String>; func setLevel(_ level: Double, for id: String); func toggleMute(_ id: String); init(list: AppAudioList, outputs: AudioOutputs) }`

- [ ] **Step 1: `AppVolumeSession`.** Tap: `CATapDescription(stereoMixdownOfProcesses: processes)`, `isPrivate = true`, `muteBehavior = .mutedWhenTapped`, fresh `uuid`. Aggregate config as `TapSession` but `kAudioAggregateDeviceMainSubDeviceKey: outputUID`, `kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]]`, tap list with drift compensation, `TapAutoStart` true, private, unique UID `local.perch.appvol.<uuid>`. IO block: for each frame, `out = in × gain`, where gain ramps toward the target over 256 frames; target held in an `OSAllocatedUnfairLock<Float>` or an atomic read once per buffer. Copy channel-wise: tap gives stereo; output buffers may have more channels (fill first two, zero the rest).
- [ ] **Step 2: `AppVolumes`.** Load/save `AppVolumeLevels` from `appVolume.levels` / `appVolume.muted`. `sessions: [String: AppVolumeSession]`. `reconcile()` — for every listed or running app, `needsSession(level:muted:running:)` decides; start missing sessions, tear down unneeded ones; on start failure insert id into `failed` and log. `setLevel` updates levels and, if a session exists, only `setGain` (no reconcile unless crossing 1.0 or 0↔muted). Rebuild all sessions on `outputs.onOutputChanged` and on `list.onProcessesChanged`. Start/tear-down run off the main actor on a serial queue (Core Audio calls are synchronous), results hopped back to main. Tear everything down on `NSApplication.willTerminateNotification`.
- [ ] **Step 3: Build** → no errors; `swift run PerchChecks` still passes.

---

### Task 4: The list on the Music page (PerchUI + wiring)

**Files:**
- Modify: `Sources/PerchUI/Models/Models.swift` (add `AppVolumeModel`; `PlayingModel.apps: [AppVolumeModel] = []`, `PlayingModel.systemVolume: Double? = nil`)
- Modify: `Sources/PerchUI/Screens/PlayingView.swift` (actions, button, card, empty-state row)
- Create: `Sources/PerchUI/Screens/AppVolumeCard.swift`
- Modify: `Sources/Perch/UI/PanelRoot.swift` (`playingParts`), `Sources/Perch/AppDelegate.swift` (create `AppAudioList`, `AppVolumes`, inject into environment)
- Modify: `Sources/PerchSnapshots/Screens.swift` (two new renders)

**Interfaces:**
- Consumes: `AppVolumes.levels/failed/setLevel/toggleMute`, `AppAudioList.apps` (Tasks 2–3).
- Produces: `public struct AppVolumeModel: Identifiable, Equatable { public var id: String; public var name: String; public var icon: NSImage?; public var level: Double; public var muted: Bool; public var unavailable: Bool }`; `PlayingActions.setAppVolume: (String, Double) -> Void`, `PlayingActions.toggleAppMute: (String) -> Void`.

- [ ] **Step 1: Snapshots first.** In `Screens.swift` add `"Playing app volumes"` (colourful model with `apps` = Music 100 %, Brave 40 %, Zoom muted, list open via a `PlayingView(…, appsOpen: true)` init parameter used by snapshots only) and `"Playing nothing, apps sound"` (nowPlaying nil, `systemVolume` 0.6, two apps). Run `swift build --product PerchSnapshots` → fails (no `apps`, no `appsOpen`).
- [ ] **Step 2: Implement UI.** Button right of the volume bar: SF Symbol `slider.horizontal.3` with a count badge, hidden when `apps` is empty; toggles `@ViewState appsOpen`. `AppVolumeCard`: glass card (`.glass(radius: 14, padding: 10)`) overlaid on the bottom of the page (over the `VisualiserBand`), rows = 22 pt icon (click toggles mute; muted → 0.4 opacity + `speaker.slash.fill` overlay), name, `VolumeBar` with the page tint, `"\(Int(level*100))%"` in tertiary ink, monospaced digits; `unavailable` rows show the bar disabled and the note "Perch needs audio capture — Settings → Music". Max 4 rows then `ScrollView`. Card closes when `apps` becomes empty. Empty state: when `nowPlaying == nil` and `!apps.isEmpty`, show the Mac volume row (needs `systemVolume`) and the button under the empty-state text.
- [ ] **Step 3: Wire.** `playingParts`: `m.apps = list.apps.map { AppVolumeModel(id:, name:, icon: NSRunningApplication.runningApplications(withBundleIdentifier: $0.id).first?.icon, level: volumes.levels.level($0.id), muted: volumes.levels.muted.contains($0.id), unavailable: volumes.failed.contains($0.id)) }`, `m.systemVolume = outputs.volume`, `a.setAppVolume = volumes.setLevel`, `a.toggleAppMute = volumes.toggleMute`.
- [ ] **Step 4: Verify** `scripts/snapshots.sh` → open `build/snapshots/gallery.html`, check both new renders: card readable, no overlap with the transport controls, badge count right; `swift run PerchChecks` passes.

---

### Task 5: Real-Mac verification

**Files:** none (fix-ups go back to the owning task).

- [ ] **Step 1:** `scripts/build-app.sh --no-install`; quit installed Perch; run `build/Perch.app`; all `perch://` links via `open -a build/Perch.app`. Don't stop or start the owner's focus timer; restore the Mac volume afterwards.
- [ ] **Step 2: Two apps.** Music playing + a Brave video. Open the list → both rows, Brave once. Brave to 40 % → record 5 s of the notch bars and ask the owner to confirm by ear that Music is unchanged and Brave is quieter. Brave 0 → silent. Brave 100 → `system_profiler SPAudioDataType` / Audio MIDI Setup shows no `local.perch.appvol` device left.
- [ ] **Step 3: Review Focus 1–3, 5.** Change output (`AudioOutputs.select` via the output menu) with Brave at 40 % → still quieter. Open a new Brave tab with sound → also quieter. Quit Brave and relaunch → level re-applied. `kill -9` Perch with Brave at 20 % → Brave full volume.
- [ ] **Step 4: Visualiser.** With Brave at 40 % and only Brave playing, the notch bars still move. If they don't, include Perch in the levels tap (`CATapDescription(stereoGlobalTapButExcludeProcesses: [])`) while `AppVolumes` has any session, and re-check.
- [ ] **Step 5:** Restore the installed Perch (`pkill -x Perch; open /Applications/Perch.app`), report results with the recorded evidence.
