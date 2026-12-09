# Perch — per-app volume

## Why

The owner often has two apps playing at once (say Music and a video in Brave). Turning one down today means
lowering the Mac volume, which turns both down. They want Perch to show which apps are making sound right
now and give each its own level, so one can be lowered without touching the other.

## Goals

- A list of the apps **currently sending audio out**, live (an app appears when it starts playing, leaves
  when it stops).
- Each row: app icon, name, its own slider 0–100 %, percentage. Clicking the icon mutes / unmutes the app.
- Levels are remembered per app (by bundle ID) and re-applied when that app plays again, also after relaunch.
- The Mac volume bar on the Music page stays as the overall level; app levels sit under it (Mac volume
  still scales everything).
- Works for any app: Music, Spotify, Brave, Zoom, games…

## Non-goals

- Boosting above 100 %.
- Per-app output routing (sending one app to AirPods, another to speakers).
- Per-app EQ, or a level meter per app.
- Showing apps that are open but silent.

## Anti-goals (a failure even if it "works")

- An app left silent or quiet after Perch quits or crashes. Perch's process going away must hand the app its
  full sound back (Core Audio destroys a process's taps when it exits — verify this).
- Audible glitches, crackle or noticeable lag on an app the owner hasn't touched. Apps at 100 % must be left
  completely alone: no capture, no re-play.
- A new permission prompt. Perch already holds audio capture (`NSAudioCaptureUsageDescription`, used by the
  visualiser); nothing else may be asked for.
- The volume list crowding the Music page when you don't need it.

## Approaches considered

1. **Capture only the apps turned down (chosen).** For an app below 100 %, create a Core Audio process tap on
   that app's processes with `muteBehavior = .mutedWhenTapped`, put it in a private aggregate device together
   with the current output device, and in the IO proc copy the tap's input to the output multiplied by the
   app's gain. At 100 % the tap is torn down. Builds on `AudioLevels.TapSession`. Costs a little CPU and a few
   ms of latency per adjusted app, and must follow output-device changes.
2. **Ask the app to lower itself** (AppleScript `sound volume`). Only Music and Spotify support it; Brave and
   most apps don't, which defeats the point. Rejected.
3. **Virtual audio driver** (Background Music style). Every app, very reliable, but needs an admin install and a
   system extension and reroutes the Mac's audio. Too heavy for Perch. Rejected.

The owner picked 1.

## Design

### Which apps are playing — `AppAudioList` (new, `Sources/Perch/Services/`)

- Read `kAudioHardwarePropertyProcessObjectList`; for each process object read `kAudioProcessPropertyPID`,
  `kAudioProcessPropertyBundleID` and `kAudioProcessPropertyIsRunningOutput`. Listen to the list and to each
  object's `IsRunningOutput` so the list is live.
- **Group helpers under their app.** Brave/Chrome/Electron play from helper processes
  (`com.brave.Browser.helper…`). Map each process to a regular running app (`NSRunningApplication`,
  activation policy `.regular`) whose bundle ID is a prefix of the helper's bundle ID; fall back to the
  process's own bundle ID / PID. One row per app; its tap covers all its processes.
- Exclude Perch itself.
- An app counts as playing while any of its processes has `IsRunningOutput`. Keep a row ~3 s after it goes
  quiet (builder's call on the exact grace), so pausing between tracks doesn't make rows jump; an app the
  owner set below 100 % stays listed while it is running at all, so it can be put back.

### Changing an app's level — `AppVolumes` (new)

- `level(for bundleID) -> Double` (default 1.0), `setLevel(_:for:)`, `toggleMute(for:)`; persisted in
  `UserDefaults` (`appVolume.levels` as `[bundleID: Double]`, mute kept as a separate set so unmute returns
  to the previous level).
- **Session per adjusted app** (`AppVolumeSession`, modelled on `TapSession`):
  - `CATapDescription(stereoMixdownOfProcesses: [process objects of the app])`, `isPrivate = true`,
    `muteBehavior = .mutedWhenTapped`.
  - Private aggregate device: main sub-device = the current default output's UID, the tap in
    `kAudioAggregateDeviceTapListKey` with drift compensation, `TapAutoStart` on.
  - IO proc: output = tap input × gain. Gain is read from an atomic/lock-free value so the slider changes it
    without restarting anything; ramp to new values over a few ms to avoid zipper noise.
  - Created when an app's level goes below 1.0 (or is muted) **and** the app is running; destroyed at 1.0 and
    when the app quits.
- **Rebuild** every session when the default output device changes (listener already exists in
  `AudioOutputs`) or when an app gains/loses a process (new Brave tab helper).
- Start/stop off the main thread or deferred like `AudioLevels.wanted`, so dragging a slider or opening the
  panel never stalls on synchronous Core Audio calls; while dragging only the gain changes.
- If a session fails to start (e.g. capture permission declined), leave the app untouched, log it, and show
  the row's slider disabled with a short note ("Perch needs audio capture — Settings → Music").

### UI (Music page, option A)

```
🔈 ━━━━━━━━━━━━━━━━━━ 🔊  [≡ 2]   💻
┌──────────────────────────────────┐
│ 🎵 Music   ━━━━━━━━━━━━━━━  100% │
│ 🦁 Brave   ━━━━━━━──────     40% │
└──────────────────────────────────┘
```

- (Claude's call) When no song is showing but apps are making sound (a call, a game), the "Nothing playing"
  state still shows the Mac volume row with the list button, so the list is always one click away.
- A small button right of the Mac volume bar, badge = number of apps playing; hidden when nothing is
  playing. Clicking toggles the list open under the volume row (the button is a toggle, not a popover, so it
  works inside the non-activating panel).
- Rows reuse `VolumeBar` (cover-colour tint) and the kit's type; icon from `NSRunningApplication.icon`.
  Muted rows show the icon dimmed with a slash.
- The Music page has a fixed height (380); the list opens as a glass card floating over the visualiser band,
  anchored under the volume row, capped at four rows, then scrolls. (Planning change: growing the page
  would mean un-fixing the Music page height; the overlay keeps everything else still.)
- PerchUI gets plain models (`AppVolumeModel { id, name, icon, level, muted }`) and actions; the app target
  wires them, like the existing controls. Add a snapshot of the expanded list to `PerchSnapshots`.

## Checks (PerchCore, `PerchChecks`)

Pure logic goes in PerchCore so it can be checked:
- helper → app grouping from (bundle ID, PID) lists;
- which apps need a session (level < 1 or muted, app running);
- mute/unmute returns to the previous level; defaults 1.0; level clamping.

## Verify on the real Mac

Play two apps at once (Music + a Brave tab): lower Brave → Music unchanged (record a clip of the bars and
ask the owner to listen); Brave at 0 → silent; back to 100 → session gone (no Perch aggregate device left in
Audio MIDI Setup); switch output to another device while Brave is at 40 % → still 40 %; quit Perch while Brave
is at 20 % → Brave back to full. Check the visualiser still moves when an app is turned down (the global
levels tap excludes Perch's process, so re-played audio may vanish from the bars — confirm which signal the
global tap sees for a muted-when-tapped process; if it vanishes, include Perch in the levels tap while any
app session is active).

## Left to the builder

Exact grace time, ramp length, row cap, button symbol, and how sessions are threaded, within the rules above.
