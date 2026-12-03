# Perch Stage 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A working Perch.app: click the notch or press ⌥N to open a black panel out of the notch with Tasks, Notes and a Focus timer (with ambient sound); data saved locally; menu bar item; settings.

**Architecture:** Swift package with three targets. `PerchCore` (library, Foundation/CoreGraphics only) holds models, JSON persistence, task/note/timer logic, noise synthesis and notch geometry — all pure and checkable. `Perch` (executable) is the AppKit/SwiftUI app: a borderless non-activating `NSPanel` over the notch hosting SwiftUI views, a Carbon global hotkey, a status item. `PerchChecks` (executable) is a tiny self-written check runner, because XCTest and Swift Testing are unavailable without Xcode (verified 2026-12-03). A shell script assembles, signs and installs `Perch.app`.

**Tech Stack:** Swift 6.4 (Command Line Tools only), SwiftPM tools-version 6.2, SwiftUI + AppKit, Observation (`@Observable`), AVAudioEngine, Carbon `RegisterEventHotKey`, ServiceManagement `SMAppService`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-03-notch-planner-design.md` (Stage 1 section + Constraints + Visual identity).

## Global Constraints

- Deployment target **macOS 26** (`platforms: [.macOS(.v26)]`, tools-version 6.2). Owner's Mac: macOS 27.
- **No Xcode.** Must build with `/Library/Developer/CommandLineTools`. Do not use SwiftData, XCTest, Swift Testing (`import Testing`), `#Preview`, or any other macro except `@Observable` — their plugins are missing in CLT (verified).
- App name **Perch**; bundle ID **`local.perch.app`**; never use "NotchOwl" in code, UI or bundle.
- `LSUIElement = true` (no Dock icon). Not sandboxed.
- Signing: every build signed with the keychain identity **"Perch Local Signing"** (self-signed, created once by `scripts/make-signing-cert.sh`). Bundle ID and identity never change between builds.
- Data: `~/Library/Application Support/Perch/perch.json` (+ `perch.json.bak`). Saved on every change. Local only.
- Visual: panel true black (`#000`), continuous corners flowing out of the notch; one accent **amber `#FFB547`**; greys on black; SF Pro Rounded + tabular figures for numerals; spring expand from notch; dark only in Stage 1 (spec leaves light mode to builder — deferred).
- Panel must not take keyboard focus unless open; must not appear on full-screen Spaces.

## Review Focus

1. **Corrupt or unreadable `perch.json`** (crash mid-write, hand edit) → app still launches, recovers from `.bak` if valid, never overwrites the bad file with empty data (the bad file is kept as `perch.corrupt-<timestamp>.json`). Check in Task 2.
2. **Midnight passes while the app runs** → Today list and today's note switch to the new day; yesterday's unfinished tasks appear as carried over. Checks in Task 3/4 with injected dates; app listens to `.NSCalendarDayChanged` in Task 9.
3. **Mac sleeps during a countdown** → timer is paused at sleep time; on wake it shows the same remaining time and does not instantly "finish". Check in Task 5.
4. **No notch (external display, older Mac) or missing auxiliary areas** → panel opens from a virtual notch top-centre under the menu bar, clamped on-screen. Check in Task 6.
5. **Blank input** — empty/whitespace task title, ⌘↩ on an empty or bullet-only note line → nothing created, nothing removed. Checks in Task 3/4.

---

### Task 1: Package, check runner, build/sign/install scripts

**Files:**
- Create: `Package.swift`, `.gitignore` (`.build/`, `build/`)
- Create: `Sources/PerchCore/PerchCore.swift` (`public enum PerchCore { public static let version = "0.1.0" }`)
- Create: `Sources/Perch/main.swift`, `Sources/Perch/AppDelegate.swift`
- Create: `Sources/PerchChecks/Harness.swift`, `Sources/PerchChecks/main.swift`
- Create: `Resources/Info.plist`, `scripts/make-signing-cert.sh`, `scripts/build-app.sh`

**Interfaces:**
- Produces (Harness): `func suite(_ name: String, _ body: () throws -> Void)`, `func expect(_ cond: @autoclosure () -> Bool, _ msg: String = "", file: StaticString = #filePath, line: UInt = #line)`, `func expectEqual<T: Equatable>(_ a: T, _ b: T, file:line:)`. Failures are recorded (not fatal); `main.swift` calls every `run*Checks()` then prints `ALL CHECKS PASSED (<n> expectations)` and exits 0, or prints each `FAIL <suite> <file>:<line> <msg>` and exits 1. All checks are `@MainActor`.
- Produces: `./scripts/build-app.sh` → builds release, writes `build/Perch.app`, signs, copies to `~/Applications/Perch.app`, relaunches it.
- Produces: `AppDelegate: NSObject, NSApplicationDelegate` (`@MainActor`), owning an `NSStatusItem` (SF Symbol `moon.stars`) with a Quit item. Later tasks add to it.

- [ ] **Step 1:** Write `Package.swift`: targets `PerchCore` (library), `Perch` (executable, depends on PerchCore, links `Carbon`, `ServiceManagement`, `AVFoundation`), `PerchChecks` (executable, depends on PerchCore). Swift language mode 6.
- [ ] **Step 2:** Write the harness with one smoke suite `runSmokeChecks()` asserting `PerchCore.version == "0.1.0"`. Run `swift run PerchChecks` → `ALL CHECKS PASSED (1 expectations)`. Temporarily change the expectation to fail and confirm exit code 1 (`echo $?`), then revert.
- [ ] **Step 3:** `Resources/Info.plist`: `CFBundleIdentifier local.perch.app`, `CFBundleName Perch`, `CFBundleExecutable Perch`, `CFBundlePackageType APPL`, `CFBundleShortVersionString 0.1.0`, `CFBundleVersion 1`, `LSMinimumSystemVersion 26.0`, `LSUIElement true`, `NSHighResolutionCapable true`.
- [ ] **Step 4:** `scripts/make-signing-cert.sh`: idempotent (exits 0 if `security find-certificate -c "Perch Local Signing"` finds it). Otherwise, in a `mktemp -d` dir: `openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=Perch Local Signing" -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning"`, export to p12, `security import … -k login.keychain-db -T /usr/bin/codesign`, delete temp files. **Ask the owner before running it** (it modifies their login keychain; macOS may prompt).
- [ ] **Step 5:** `scripts/build-app.sh` (`set -euo pipefail`): `swift build -c release --product Perch`; assemble `build/Perch.app/Contents/{MacOS/Perch,Info.plist,Resources/}`; `codesign --force --options runtime --sign "Perch Local Signing" build/Perch.app`; if the identity is missing, print a loud warning and sign ad-hoc (`--sign -`); `pkill -x Perch || true`; `ditto` to `~/Applications/Perch.app`; `open` it.
- [ ] **Step 6:** `main.swift` creates `NSApplication.shared`, sets `AppDelegate`, `setActivationPolicy(.accessory)`, `run()`.
- [ ] **Step 7: Verify.** Run `./scripts/build-app.sh` → app launches, moon icon in menu bar, no Dock icon, Quit works. `codesign -dv ~/Applications/Perch.app 2>&1 | grep Authority` → `Authority=Perch Local Signing`. If codesign rejects the untrusted cert, run `security add-trusted-cert -p codeSign -k ~/Library/Keychains/login.keychain-db <cert>` (owner approves the prompt) and retry.
- [ ] **Step 8:** Commit `chore: scaffold Perch package, check runner and build scripts`.

### Task 2: Models and safe JSON persistence

**Files:**
- Create: `Sources/PerchCore/Models.swift`, `Sources/PerchCore/DayKey.swift`, `Sources/PerchCore/PlannerFile.swift`
- Test: `Sources/PerchChecks/PersistenceChecks.swift`

**Interfaces:**
- Produces:
  - `struct DayKey: Codable, Hashable, Comparable, Sendable` — `year, month, day: Int`; `init(_ date: Date, calendar: Calendar = .current)`; `init?(string: String)` (`"yyyy-MM-dd"`); `var string: String`; `func adding(days: Int, calendar: Calendar = .current) -> DayKey`; `func startDate(calendar: Calendar = .current) -> Date`. Encodes as its `string`.
  - `struct TimeOfDay: Codable, Hashable, Comparable, Sendable { hour: Int; minute: Int }`
  - `struct Attachment: Codable, Hashable, Identifiable, Sendable { id: UUID; kind: Kind (.link, .file); url: URL; title: String; bookmark: Data? }`
  - `struct TaskItem: Codable, Hashable, Identifiable, Sendable { id: UUID; title: String; day: DayKey?; time: TimeOfDay?; isDone: Bool; completedAt: Date?; createdAt: Date; order: Double; attachments: [Attachment] }` (`day == nil` ⇒ Inbox)
  - `struct DayNote: Codable, Hashable, Sendable { day: DayKey; text: String; updatedAt: Date }`
  - `enum FocusMode: Codable, Hashable, Sendable { case countdown(seconds: TimeInterval), stopwatch }`
  - `struct FocusSession: Codable, Hashable, Identifiable, Sendable { id: UUID; startedAt: Date; activeSeconds: TimeInterval; mode: FocusMode; completed: Bool }`
  - `struct PlannerData: Codable, Equatable, Sendable { static let currentVersion = 1; var version: Int; var tasks: [TaskItem]; var notes: [DayNote]; var focusSessions: [FocusSession]; static let empty }`
  - `struct PlannerFile { init(url: URL); func load() -> LoadResult; func save(_ data: PlannerData) throws; static var defaultURL: URL }` with `enum LoadResult: Equatable { case loaded(PlannerData), missing, recoveredFromBackup(PlannerData, corruptCopy: URL), unrecoverable(corruptCopy: URL) }`.
  - Save algorithm: create parent dir; if main file exists and decodes, copy it over `<name>.bak`; encode (`.prettyPrinted, .sortedKeys`, ISO-8601 dates); `write(options: .atomic)`. Load: missing → `.missing`; decodes → `.loaded`; fails → move file to `perch.corrupt-<yyyyMMdd-HHmmss>.json`, then try `.bak` → `.recoveredFromBackup` or `.unrecoverable`.

- [ ] **Step 1: Write the failing checks** in `runPersistenceChecks()` (each uses a fresh `FileManager.default.temporaryDirectory/perch-checks-<UUID>/perch.json`):
  - `DayKey(string: "2026-12-03")!.string == "2026-12-03"`; `DayKey(string: "2026-12-31")!.adding(days: 1).string == "2027-01-01"`; `DayKey(string: "2026-13-01") == nil`; `DayKey(string:"2026-12-03")! < DayKey(string:"2026-12-04")!`.
  - Round trip: save data with one task (day `2026-12-03`, time 17:05, one link attachment), one note, one session → `load() == .loaded(sameData)`.
  - Missing file → `.missing`.
  - Backup: save A, save B → `.bak` decodes to A, main to B.
  - Corruption (Review Focus 1): save A, save B, overwrite main with `"{not json"` → `load()` returns `.recoveredFromBackup(A, corruptCopy:)`; the corrupt copy exists and contains `{not json`.
  - Unrecoverable: only a corrupt main, no `.bak` → `.unrecoverable`, corrupt copy exists.
- [ ] **Step 2:** `swift run PerchChecks` → FAIL (types missing / build error).
- [ ] **Step 3:** Implement the three files per the Interfaces block.
- [ ] **Step 4:** `swift run PerchChecks` → `ALL CHECKS PASSED`.
- [ ] **Step 5:** Commit `feat(core): models and crash-safe JSON persistence`.

### Task 3: Planner store and task logic

**Files:**
- Create: `Sources/PerchCore/PlannerStore.swift`, `Sources/PerchCore/TaskQueries.swift`
- Test: `Sources/PerchChecks/TaskChecks.swift`

**Interfaces:**
- Consumes: Task 2 types, `PlannerFile`.
- Produces:
  - `enum TaskQueries` (pure): `static func today(_ tasks: [TaskItem], today: DayKey) -> [TaskItem]` — open tasks with `day <= today`, sorted by (has time first, time asc, then `order` asc), followed by tasks with `isDone && completedAt` on `today`, sorted by `completedAt`. `static func inbox(_:) -> [TaskItem]` — open, `day == nil`, by `order`. `static func isCarriedOver(_ t: TaskItem, today: DayKey) -> Bool` — open and `day < today`. `static func normalizedTitle(_ s: String) -> String?` — trimmed, internal newlines → spaces, nil if empty.
  - `@MainActor @Observable final class PlannerStore`: `init(file: PlannerFile, now: @escaping () -> Date = Date.init, calendar: Calendar = .current)`; `private(set) var data: PlannerData`; `private(set) var lastError: String?` (set when load was recovered/unrecoverable or a save throws); `var today: DayKey { DayKey(now(), calendar:) }`; `@discardableResult func addTask(title: String, day: DayKey?, time: TimeOfDay? = nil) -> TaskItem?`; `func setDone(_ id: UUID, _ done: Bool)` (sets/clears `completedAt`); `func updateTask(_ id: UUID, _ change: (inout TaskItem) -> Void)`; `func deleteTask(_ id: UUID)`; `func move(_ id: UUID, before other: UUID?)` (`nil` = to end; recompute `order` as midpoint of neighbours); `func todayTasks() -> [TaskItem]`; `func inboxTasks() -> [TaskItem]`; `func exportJSON(to url: URL) throws`. Every mutation calls `file.save(data)` synchronously.
  - New tasks get `order = (max order in data) + 1`.

- [ ] **Step 1: Write the failing checks** in `runTaskChecks()` with a controllable `var clock = Date(2026-12-03 10:00 local)` passed as `now: { clock }`:
  - `addTask(title: "   ", day: today) == nil`, `data.tasks.isEmpty` (Review Focus 5). `addTask(title: " Call\nmom ", …)!.title == "Call mom"`.
  - Today ordering: tasks "b" (no time), "a" (09:00), "c" (14:30) today → titles `["a","c","b"]`. Inbox task excluded from today, present in `inboxTasks()`.
  - Carry forward (Review Focus 2): task added for 2026-12-03, advance `clock` to 2026-12-04 00:01 → `todayTasks()` contains it and `isCarriedOver == true`; a task completed on 12-03 is not in 12-04's today.
  - `setDone(true)` sets `completedAt == clock`; `setDone(false)` clears it.
  - `move(c, before: a)` → order `["c","a","b"]` when no times (use untimed tasks for this check).
  - Persistence: after `addTask`, a new `PlannerStore` on the same file has the task. `deleteTask` removes it from disk too.
  - Recovered load: store opened on a corrupt file with valid `.bak` → `data` equals backup and `lastError != nil`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat(core): planner store with today/inbox/carry-forward`.

### Task 4: Daily notes and note-line → task

**Files:**
- Create: `Sources/PerchCore/NoteLines.swift`
- Modify: `Sources/PerchCore/PlannerStore.swift` (add note API)
- Test: `Sources/PerchChecks/NoteChecks.swift`

**Interfaces:**
- Produces:
  - `enum NoteLines`: `static func lineRange(in text: String, utf16Offset: Int) -> Range<String.Index>` (the line containing the caret, excluding its newline); `static func taskTitle(fromLine: String) -> String?` — strips one leading `- `, `* `, `• `, `[ ] `, `- [ ] `, then `TaskQueries.normalizedTitle`.
  - `PlannerStore`: `func note(for day: DayKey) -> String` (`""` if none); `func setNote(_ text: String, for day: DayKey)` (removes the `DayNote` when text becomes empty); `func noteDays() -> [DayKey]` (days with notes, newest first); `func convertNoteLine(atUTF16Offset: Int, day: DayKey) -> (task: TaskItem, newText: String, newCaret: Int)?` — creates a task for `day` from the caret's line, removes that line (and one adjoining newline) from the note, saves both, returns the caret position at the start of the following line. Returns nil and changes nothing when the line yields no title. **Builder's call:** the line is removed from the note (it now lives in Tasks).

- [ ] **Step 1: Write the failing checks** in `runNoteChecks()`:
  - `setNote("hello", for: d)`; new store on same file → `note(for: d) == "hello"`. `setNote("", for: d)` → `noteDays().isEmpty`.
  - `taskTitle(fromLine: "- [ ] buy milk") == "buy milk"`; `taskTitle(fromLine: "- ") == nil`; `taskTitle(fromLine: "   ") == nil` (Review Focus 5).
  - Note `"one\ntwo\nthree"`, caret inside "two" (offset 5) → task "two" for `d`, `newText == "one\nthree"`, `newCaret == 4`. Caret on last line "three" → `newText == "one\ntwo"`.
  - Caret on an empty line in `"a\n\nb"` (offset 2) → nil, note unchanged, no task.
  - Day rollover (Review Focus 2): note for 12-03, clock moved to 12-04 → `note(for: store.today) == ""`.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat(core): daily notes with line-to-task`.

### Task 5: Focus timer state machine

**Files:**
- Create: `Sources/PerchCore/FocusTimer.swift`
- Test: `Sources/PerchChecks/FocusChecks.swift`

**Interfaces:**
- Produces: `struct FocusTimer: Equatable, Sendable` with `enum Phase: Equatable { case idle, running(since: Date), paused, finished }`; `static func countdown(minutes: Int) -> FocusTimer`; `static func stopwatch() -> FocusTimer`; `private(set) var mode: FocusMode`, `phase: Phase`, `startedAt: Date?`; `mutating func start(at: Date)`, `pause(at: Date)` (no-op unless running), `resume(at: Date)` (no-op unless paused), `addFiveMinutes()` (countdown only; adds 300 s to target, and if `.finished` returns to `.paused`), `mutating func stop(at: Date) -> FocusSession?` (nil if never started; `completed = phase == .finished`); `func elapsed(at: Date) -> TimeInterval` (active time only); `func remaining(at: Date) -> TimeInterval?` (countdown: `max(0, target - elapsed)`; stopwatch: nil); `mutating func checkFinished(at: Date) -> Bool` — true exactly once, when a running countdown reaches 0 (then phase `.finished`, elapsed frozen at target).
- App presets (used in Task 9): 15, 25, 45, 60 minutes, plus custom 1–180.

- [ ] **Step 1: Write the failing checks** in `runFocusChecks()` with `t0 = Date(timeIntervalSince1970: 1_000_000)`:
  - 25-min countdown started at t0: `remaining(at: t0+60) == 1440`.
  - Pause at t0+60, resume at t0+600: `remaining(at: t0+660) == 1380` (Review Focus 3: sleep = pause; time asleep not counted).
  - Paused for 10 h: `checkFinished(at: t0 + 36000) == false`, phase `.paused`.
  - Running to t0+1500: `checkFinished == true`; called again → false; `remaining == 0`.
  - `addFiveMinutes()` after finish → phase `.paused`, `remaining == 300`.
  - Stopwatch: `elapsed(at: t0+90) == 90`, `remaining == nil`, `checkFinished` always false.
  - `stop` on never-started timer → nil; on finished countdown → session with `activeSeconds == 1500`, `completed == true`.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat(core): focus timer state machine`.

### Task 6: Ambient noise synthesis and notch geometry

**Files:**
- Create: `Sources/PerchCore/NoiseGenerator.swift`, `Sources/PerchCore/NotchGeometry.swift`
- Test: `Sources/PerchChecks/NoiseChecks.swift`, `Sources/PerchChecks/GeometryChecks.swift`

**Interfaces:**
- Produces:
  - `struct NoiseGenerator: Sendable` with `enum Sound: String, CaseIterable, Codable, Sendable { case brown, pink, rain, ocean }`; `init(sound: Sound, sampleRate: Double, seed: UInt64 = .random(in: 1...UInt64.max))`; `mutating func fill(_ out: UnsafeMutableBufferPointer<Float>)`. Seeded xorshift64* PRNG (deterministic). **Builder's call (spec said bundled loops for rain/ocean):** all four are synthesised, so no audio files or licensing are needed. Algorithms: pink = Paul Kellet 7-pole filter on white; brown = leaky integrator `b = (b + 0.02·w) / 1.02`, ×3.5 gain; rain = pink through a one-pole high-pass (~400 Hz) plus sparse decaying droplet clicks (Poisson, ~25/s, 5–15 ms decay); ocean = brown × slow swell `0.55 + 0.45·sin(2π·t/9s)` with ±20% random period drift. Every output sample hard-clamped to [-1, 1], overall level ~-18 dBFS RMS.
  - `enum NotchGeometry`: `static func notchRect(screenFrame: CGRect, safeAreaTop: CGFloat, auxLeft: CGRect?, auxRight: CGRect?, menuBarHeight: CGFloat) -> (rect: CGRect, isHardware: Bool)` — hardware notch when `safeAreaTop > 0` and both aux areas present: `x = auxLeft.maxX`, `width = auxRight.minX - auxLeft.maxX`, `height = safeAreaTop`, top-aligned to `screenFrame.maxY`. Otherwise a virtual notch `width 190`, `height = menuBarHeight > 0 ? menuBarHeight : 24`, centred. `static func openFrame(notch: CGRect, size: CGSize, screenFrame: CGRect) -> CGRect` — centred on `notch.midX`, top at `screenFrame.maxY`, clamped horizontally inside `screenFrame`.

- [ ] **Step 1: Write the failing checks.**
  - Noise, for each `Sound`, 48 kHz, seed 42, 5 s rendered in 512-frame chunks: all samples in [-1, 1], no NaN; RMS between 0.03 and 0.35; two generators with seed 42 produce identical first 1024 samples; seeds 42 vs 43 differ.
  - Geometry (Review Focus 4): 14" MBP — frame `(0,0,1512,982)`, safeTop 32, auxLeft `(0,950,654,32)`, auxRight `(858,950,654,32)` → rect `(654,950,204,32)`, `isHardware`. External — frame `(1512,0,2560,1440)`, safeTop 0, nil, nil, menuBar 25 → rect `(2697,1415,190,25)`, not hardware. Safe top 32 but `auxRight == nil` → virtual. `openFrame(notch: (654,950,204,32), size: (640,380), screen 1512×982)` → `(436,602,640,380)`; notch `(10,468,40,32)` on screen `(0,0,700,500)` with size `(640,380)` → `(0,120,640,380)` (clamped to the left edge); same notch at x=650 → `minX == 60` (clamped to the right edge).
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat(core): ambient noise synthesis and notch geometry`.

### Task 7: Notch panel shell (open/close, hotkey, ears)

**Files:**
- Create: `Sources/Perch/Notch/NotchPanel.swift`, `Sources/Perch/Notch/NotchController.swift`, `Sources/Perch/Notch/HotKey.swift`, `Sources/Perch/Notch/NotchShape.swift`
- Create: `Sources/Perch/UI/Theme.swift`, `Sources/Perch/UI/NotchRootView.swift` (placeholder tab content)
- Modify: `Sources/Perch/AppDelegate.swift`

**Interfaces:**
- Consumes: `NotchGeometry`.
- Produces:
  - `final class NotchPanel: NSPanel` — `styleMask [.borderless, .nonactivatingPanel]`, `level = .statusBar`, `backgroundColor = .clear`, `isOpaque = false`, `hasShadow = false`, `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]` (deliberately **no** `.fullScreenAuxiliary`, so it never shows over full-screen apps), `canBecomeKey` returns `controller.isOpen`.
  - `@MainActor @Observable final class NotchController` — `private(set) var isOpen: Bool`; `var ears: EarsContent` (`enum EarsContent: Equatable { case none, focus(text: String, paused: Bool) }`); `func toggle()`, `open()`, `close()`; `func screenForPanel() -> NSScreen` (the screen under the mouse pointer when opening, else built-in, else main). Closed: window frame = notch rect widened by ears (each ear 80 pt when `ears != .none`), click area = notch rect. Open: frame from `NotchGeometry.openFrame` with settings size; makes panel key, `NSApp.activate()` is **not** called.
  - `NotchShape: Shape` — notch silhouette: flat top, bottom corners radius 10 closed / 22 open, top "shoulder" inverse curves radius 6; animatable between closed and open sizes. Fill `#000`.
  - `final class HotKey` — `init(keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void)` via Carbon `RegisterEventHotKey`; ⌥N = `kVK_ANSI_N` + `optionKey`.
  - `Theme`: `amber = Color(red: 1, green: 0.71, blue: 0.28)`, greys `text #F2F2F2`, `secondary #9A9A9A`, `hairline #2A2A2A`, `surface #111111`; `numeral(size:)` = `.system(size:, weight: .medium, design: .rounded).monospacedDigit()`.
- Behaviour: click on notch → toggle; ⌥N → toggle; Esc (local monitor while open) → close; click outside (global monitor `.leftMouseDown`) → close; `NSApplication.didChangeScreenParametersNotification` → recompute frames. Open/close animation: SwiftUI `.spring(response: 0.38, dampingFraction: 0.82)` on the shape; window frame set to the larger size before opening animation and shrunk after closing animation completes.

- [ ] **Step 1:** Implement the files above; `AppDelegate` creates `NotchController`, registers ⌥N, adds menu item "Open Perch  ⌥N".
- [ ] **Step 2:** `swift run PerchChecks` still PASS; `./scripts/build-app.sh` builds without warnings in our code.
- [ ] **Step 3: Manual verify** (record results in the commit message body): (a) closed: nothing visible, menu bar items unaffected, clicks next to the notch reach other apps; (b) click notch → panel springs out of notch shape; (c) ⌥N toggles from any app without Perch appearing in ⌘-Tab; (d) Esc and click-outside close; (e) the app you were typing in keeps focus after close; (f) a full-screen app (e.g. Safari ⌃⌘F) — panel/hotkey does not show over it; (g) with an external display, pointer on it → ⌥N opens a virtual notch there.
- [ ] **Step 4:** Commit `feat(app): notch panel shell with hotkey and click-to-open`.

### Task 8: Tasks UI

**Files:**
- Create: `Sources/Perch/UI/TabBar.swift`, `Sources/Perch/UI/TasksView.swift`, `Sources/Perch/UI/TaskRow.swift`
- Modify: `Sources/Perch/UI/NotchRootView.swift`, `Sources/Perch/AppDelegate.swift` (create `PlannerStore(file: PlannerFile(url: PlannerFile.defaultURL))`, inject via `.environment`)

**Interfaces:**
- Consumes: `PlannerStore`, `TaskQueries`, `Theme`.
- Produces: `enum PanelTab: String, CaseIterable { case today, notes, focus }` (Calendar/Clips/Music added in Stage 2), last tab persisted in `UserDefaults` key `panel.lastTab`.

- Layout (open panel, 640×380 default): top row = tab icons (`checklist`, `note.text`, `timer`) left, date ("Thu 3 Dec") right in secondary grey. Today tab: two columns — **Today** (left, ~60%) and **Inbox** (right). Each column: list + inline "Add task…" field at top (Return adds; field keeps focus for rapid entry). Row: circle checkbox (amber fill when done, strike-through title, row fades to secondary), title (double-click to edit inline, Return saves, Esc cancels), time label if set, small "↩ carried" amber tag when `isCarriedOver`, paperclip button → menu: "Add link…" (paste URL), "Add file…" (`NSOpenPanel`, store security-scoped bookmark), existing attachments listed and openable. Context menu: Move to Today / Inbox / Tomorrow, Set time…, Delete. Drag to reorder within a column (`move(_:before:)`); drag between columns sets `day` (Today ⇄ nil).
- `lastError` from the store shows as a one-line amber banner at panel top with "Dismiss".

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** Build/install; **manual verify:** add 3 tasks by typing + Return without touching the mouse; complete/uncomplete; edit; drag reorder; drag Today→Inbox; attach a link and a file and open both; quit (menu) and relaunch → everything persisted; hand-corrupt `perch.json` → relaunch shows the recovery banner and the backup's tasks.
- [ ] **Step 3:** Commit `feat(app): tasks and inbox UI`.

### Task 9: Notes UI, Focus UI, ears, chime, sleep and day change

**Files:**
- Create: `Sources/Perch/UI/NotesView.swift`, `Sources/Perch/UI/NoteTextView.swift` (`NSViewRepresentable` over `NSTextView`), `Sources/Perch/UI/FocusView.swift`, `Sources/Perch/UI/EarsView.swift`
- Create: `Sources/Perch/Focus/FocusEngine.swift`, `Sources/Perch/Focus/NoisePlayer.swift`
- Modify: `NotchRootView.swift`, `AppDelegate.swift`

**Interfaces:**
- Consumes: `PlannerStore` notes API, `FocusTimer`, `NoiseGenerator`, `NotchController.ears`.
- Produces:
  - `@MainActor @Observable final class FocusEngine` — `var timer: FocusTimer?`; `var sound: NoiseGenerator.Sound?` (nil = silent, persisted in `UserDefaults` `focus.sound`); `var volume: Float` (0–1, default 0.5); `func start(_ t: FocusTimer)`, `pause()`, `resume()`, `addFive()`, `stop()` (logs session via `store.logFocus` — add `func logFocus(_ s: FocusSession)` to `PlannerStore`); 1 Hz `Timer` while running updates `controller.ears = .focus(text: "24:13", paused:)` and calls `checkFinished`. On finish: play `NSSound(named: "Glass")`, open the panel on the Focus tab, stop noise. Subscribes to `NSWorkspace.willSleepNotification` → `pause()`; does **not** auto-resume on wake (owner resumes; matches Review Focus 3).
  - `final class NoisePlayer` — `AVAudioEngine` + `AVAudioSourceNode` rendering a `NoiseGenerator`; `play(_ sound:, volume:)`, `setVolume`, `stop()`; 300 ms fade in/out to avoid clicks.
- Notes tab: left 160 pt list of days ("Today", "Yesterday", then "Mon 30 Nov") from `noteDays()` plus today; right: `NoteTextView` (SF Pro 13 × textScale, white on black, amber caret, no rich text), autosaves on every change via `setNote`. ⌘↩ → `convertNoteLine` → update text and caret, flash a small "→ added to Today" amber toast for 1.5 s.
- Focus tab: big rounded tabular numerals (`Theme.numeral(size: 56)`), preset chips 15/25/45/60 + custom stepper, Stopwatch toggle, Start / Pause / Resume / +5 / Stop buttons, sound chips (Off, Brown, Pink, Rain, Ocean) + volume slider. Running state shown in amber.
- Ears (closed panel): left ear amber `timer` glyph (pulsing slowly when paused), right ear time text in `Theme.numeral(size: 12)`. Clicking an ear opens the Focus tab.
- Day change: `NotificationCenter` `.NSCalendarDayChanged` → bump an `@Observable` `dayToken` on the store so Today/Notes views recompute (Review Focus 2).

- [ ] **Step 1:** Add `logFocus` check to `runTaskChecks()` (session persisted across reload) → run FAIL → implement → PASS.
- [ ] **Step 2:** Implement the UI and engines.
- [ ] **Step 3: Manual verify:** type a note, close/reopen panel and relaunch → kept; ⌘↩ on a line → task appears in Today, line gone; on empty line → nothing. Start 1-min custom countdown with Rain → ears show countdown when closed; at 0 the chime plays and the panel opens on Focus; +5 works after finish. Start 25 min, run `pmset sleepnow`, wake → paused at same remaining time. Each of the 4 sounds is audible, no clicks on start/stop. Check `top -pid $(pgrep -x Perch)` — CPU < 3% while timer + noise run, ~0% idle closed.
- [ ] **Step 4:** Commit `feat(app): notes, focus timer, ambient sound and notch ears`.

### Task 10: Menu bar menu, settings, launch at login, export

**Files:**
- Create: `Sources/PerchCore/PanelSettings.swift`, `Sources/Perch/UI/SettingsView.swift`, `Sources/Perch/SettingsWindowController.swift`
- Modify: `AppDelegate.swift`, `NotchController.swift`
- Test: `Sources/PerchChecks/SettingsChecks.swift`

**Interfaces:**
- Produces: `struct PanelSettings: Codable, Equatable { var width: Double = 640; var height: Double = 380; var textScale: Double = 1.0; func clamped() -> PanelSettings }` — width 480…900, height 280…600, textScale 0.85…1.3; stored as JSON in `UserDefaults` key `panel.settings`.
- Menu: Open Perch ⌥N · Start Focus 25 min / Stop Focus (title reflects state) · Settings… ⌘, · Quit Perch ⌘Q.
- Settings window (normal titled `NSWindow`, activates app while open): Width, Height, Text size sliders (live preview by opening the panel); Launch at login toggle (`SMAppService.mainApp.register()/unregister()`, show the error text if it fails); "Export data…" (`NSSavePanel`, `perch-export-yyyy-MM-dd.json`, `store.exportJSON`); "Show data folder in Finder"; version label.

- [ ] **Step 1: Write failing checks** `runSettingsChecks()`: `PanelSettings(width: 2000, height: 10, textScale: 5).clamped() == PanelSettings(width: 900, height: 280, textScale: 1.3)`; defaults unchanged by `clamped()`; JSON round trip equal.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → PASS.
- [ ] **Step 5: Manual verify:** resize via settings → panel opens at new size, text scales; Launch at login on → log out/in (or check System Settings › General › Login Items lists Perch); export file opens and contains tasks/notes; Quit from menu works.
- [ ] **Step 6: Final verification:** `swift run PerchChecks` → `ALL CHECKS PASSED`; `./scripts/build-app.sh` clean; re-run Task 7–9 manual checklists once end-to-end on the installed app.
- [ ] **Step 7:** Commit `feat(app): settings, launch at login, export`.
