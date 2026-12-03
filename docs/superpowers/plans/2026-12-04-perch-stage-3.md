# Perch Stage 3 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Smarter planning: plain-English task entry, on-device voice input, two-way Apple Reminders sync, a week view, Plan my day / Wrap up, and Insights.

**Architecture:** Same split. Pure logic in `PerchCore` (date phrase parser, week grouping, day planner, wrap-up, insights, reminders reconciliation). App side: Speech + AVAudioEngine dictation, EventKit reminders sync service, new views.

**Tech Stack:** Swift 6.4 CLT, SwiftUI/AppKit, Speech (on-device, verified available 2026-12-04), EventKit reminders.

**Spec:** `docs/superpowers/specs/2026-12-03-notch-planner-design.md` (Stage 3). Stage 1/2 global constraints still apply.

## Global Constraints

- Voice: `SFSpeechRecognizer` with `requiresOnDeviceRecognition = true`; audio never leaves the Mac. If on-device isn't supported for the locale, the mic button explains that and does nothing. Info.plist `NSSpeechRecognitionUsageDescription`, `NSMicrophoneUsageDescription`; entitlement `com.apple.security.device.audio-input`.
- Reminders sync: **off by default**; when on, two-way with a list named **"Perch"** (created if missing). Info.plist `NSRemindersFullAccessUsageDescription`. Sync state (links + last-synced fingerprints) in `~/Library/Application Support/Perch/reminders-sync.json`. Only open tasks are pushed; done tasks stay linked so completion syncs.
- Conflicts: when both sides changed since the last sync, the newer modification wins (`TaskItem.updatedAt` vs reminder `lastModifiedDate`).
- "Most important first" = order in the Today list (top = most important) — builder's call, Perch has no priority field.
- Plan my day: workday ends **18:00**, earliest start **09:00** or now rounded up to the next 15 min; each task gets **30 min**; 5-min buffer after meetings; only gaps ≥ 30 min; tasks that don't fit stay untimed. Each planned task gets a time, so the Stage 2 task reminder fires.
- Prompts: Plan offered on the first panel open after 06:00 each day; Wrap up on the first open after 17:00; each once per day; setting "Daily plan & wrap-up prompts" (default on).
- Tabs: Tasks gains a Day | Week toggle; new **Insights** tab ⌘7.

## Review Focus

1. **Date phrases inside titles** ("Monday.com invoice", "May review", "call Sunday") → don't strip words that aren't date phrases; "may" alone is not a date. Checks in Task 2.
2. **Sync loops / duplicates** — applying a sync must not create echo changes, re-create deleted items forever, or duplicate tasks on first enable. Checks in Task 5.
3. **Sync deletes** — deleting on one side deletes on the other only if the other side is unchanged; otherwise the changed side survives. Checks in Task 5.
4. **Plan my day with no free time / past workday** → nothing scheduled, clear message. Check in Task 3.
5. **Dictation stops cleanly** (second click, 2 s silence, panel closes) and releases the microphone. Manual in Task 6.

---

### Task 1: `TaskItem.updatedAt`

**Files:** modify `Sources/PerchCore/Models.swift`, `PlannerStore.swift`, `NoteLines.swift` (none needed); test `Sources/PerchChecks/TaskChecks.swift`.
**Interfaces:** `TaskItem.updatedAt: Date?` (optional for old files). `addTask` sets it; `updateTask`, `setDone`, `move` set it to `now()`. New `PlannerStore.applySynced(_ id: UUID, _ change: (inout TaskItem) -> Void, at: Date)` sets `updatedAt = at` (sync uses the reminder's modification date, so it doesn't look like a local edit) and `PlannerStore.insertSynced(_ t: TaskItem)`.
- [ ] Checks: old JSON without `updatedAt` decodes; add/update/setDone stamp `updatedAt == clock`; `applySynced` stamps the given date. FAIL → implement → PASS → commit `feat(core): task modification time`.

### Task 2: Natural-language task entry (core)

**Files:** create `Sources/PerchCore/Parsing/TaskPhraseParser.swift`; test `Sources/PerchChecks/PhraseChecks.swift`.
**Interfaces:** `struct ParsedTask: Equatable, Sendable { title: String; day: DayKey?; time: TimeOfDay? }`; `enum TaskPhraseParser { static func parse(_ text: String, now: Date, calendar: Calendar = .current) -> ParsedTask }`.
- Recognised (case-insensitive, whole words, removed from title along with a leading "on/at/by"): `today`, `tonight` (day today, 20:00 unless a time is given), `tomorrow`/`tmrw`, weekday names and 3-letter forms (next occurrence; today's weekday → +7), `next <weekday>` (+7 from the coming one if that's within 6 days? → simply the occurrence after this week's), `in N day(s)/week(s)`, `<d> <month>` / `<month> <d>(st|nd|rd|th)` with full or 3-letter month names (this year, or next year if already past), times `5pm`, `5:30pm`, `5 pm`, `17:00`, `at 5` (→ 17:00 if 1–7, else as-is), `noon` (12:00), `morning` (09:00), `afternoon` (14:00), `evening` (18:00). A time with no day means today, or tomorrow if that time has already passed.
- Not stripped: words that are part of other words ("Monday.com"), a bare month name without a day ("May review"), weekday names preceded by a possessive/article ("the Monday meeting" stays a title when another date phrase is present — builder's call: only the **last** date phrase is used; earlier ones stay in the title).
- [ ] Checks (now = Thu 2026-12-03 10:00): "call mom tomorrow at 5pm" → ("call mom", 12-04, 17:00); "pay rent on 5 dec" → 12-05; "dentist dec 15th 3:30pm" → 12-15 15:30; "standup monday 9am" → 12-07 09:00; "gym thursday" → 12-10; "review next monday" → 12-07; "read in 2 weeks" → 12-17; "drinks tonight" → 12-03 20:00; "email at 9" → 12-04 09:00 (passed); "call at 5" → 12-03 17:00; "lunch noon" → 12-03 12:00; "Monday.com invoice" → title unchanged, no date; "May review" → unchanged; "plan Jan 3" → 2027-01-03; "buy milk" → unchanged; "   " → title "" (caller rejects). FAIL → implement → PASS → commit `feat(core): plain-English task dates`.

### Task 3: Week view, plan my day, wrap up (core)

**Files:** create `Sources/PerchCore/Planning/DayPlanner.swift`; modify `TaskQueries.swift`; test `Sources/PerchChecks/PlanningChecks.swift`.
**Interfaces:**
- `TaskQueries.week(_ tasks: [TaskItem], from today: DayKey, days: Int = 7, calendar:) -> [(day: DayKey, tasks: [TaskItem])]` — day 0 = `today(…)` result; other days: open tasks with that `day` (by time then order) followed by tasks completed that day.
- `enum DayPlanner { static func plan(tasks: [TaskItem], events: [CalendarEvent], now: Date, calendar:) -> [(id: UUID, time: TimeOfDay)] }` — candidates: open, untimed tasks in `TaskQueries.today` order; busy = non-all-day events today (+5 min after each); free slots between max(09:00, now↑15 min) and 18:00; greedy fill, 30 min each.
- `struct WrapUp: Equatable { completed: [TaskItem]; leftover: [TaskItem] }`, `static func wrapUp(tasks:, today:, calendar:) -> WrapUp` (completed today; open tasks with `day <= today`).
- [ ] Checks: week grouping of 3 days incl. completed-that-day and carried-over only on day 0; plan with meetings 10:00–11:00 and 14:00–14:20 at now 09:40 → slots 09:45, 11:05, 11:35, … skipping 14:00–14:25; plan at 17:50 → empty; plan with no untimed tasks → empty; timed tasks untouched; wrap-up lists. FAIL → implement → PASS → commit `feat(core): week view, day planner, wrap-up`.

### Task 4: Insights (core)

**Files:** create `Sources/PerchCore/Planning/Insights.swift`; test `Sources/PerchChecks/InsightChecks.swift`.
**Interfaces:** `struct InsightSummary: Equatable, Sendable { completedToday: Int; completedThisWeek: Int; focusToday: TimeInterval; focusThisWeek: Int (minutes); streakDays: Int; bestHours: ClosedRange<Int>?; dailyCompleted: [(day: DayKey, count: Int)] (last 7 days, oldest first) }` (Equatable written by hand for the tuple array); `enum Insights { static func summary(tasks:, sessions:, now:, calendar:) -> InsightSummary }` — week = last 7 days incl. today; streak = consecutive days ending today (or yesterday if today has nothing yet) with ≥1 completed task or ≥1 focus session; bestHours = the 2-hour window with the most focus seconds over the last 30 days (sessions spread across the hours they covered), nil if < 30 min total.
- [ ] Checks with fixtures for each field, incl. streak broken by a gap, streak counting from yesterday, sessions crossing an hour boundary. FAIL → implement → PASS → commit `feat(core): insights`.

### Task 5: Reminders reconciliation (core)

**Files:** create `Sources/PerchCore/Sync/ReminderSync.swift`; test `Sources/PerchChecks/SyncChecks.swift`.
**Interfaces:**
- `struct ReminderSnapshot: Equatable, Sendable { id: String; title: String; isCompleted: Bool; completedAt: Date?; day: DayKey?; time: TimeOfDay?; modifiedAt: Date }`
- `struct SyncFingerprint: Codable, Equatable, Sendable { title, isDone, day, time }` from task or reminder.
- `struct SyncState: Codable, Equatable, Sendable { links: [UUID: String]; last: [UUID: SyncFingerprint] }`
- `enum SyncAction: Equatable { case createReminder(taskID: UUID), updateReminder(taskID: UUID, reminderID: String), deleteReminder(reminderID: String), createTask(from: ReminderSnapshot), updateTask(taskID: UUID, from: ReminderSnapshot), deleteTask(taskID: UUID) }`
- `enum ReminderSync { static func reconcile(tasks: [TaskItem], reminders: [ReminderSnapshot], state: SyncState) -> (actions: [SyncAction], state: SyncState) }` — per link as described: equal → in sync; only one side differs from `last` → copy it over; both differ → newer wins; task gone → delete reminder if reminder == last, else recreate task; reminder gone → delete task if task == last, else recreate reminder. Unlinked open tasks → create reminder; unlinked incomplete reminders → create task (first enable: if an unlinked task and unlinked reminder have the same fingerprint, link them instead of duplicating). Returned state reflects the post-action world (caller fills reminder ids for `createReminder` via `SyncState.link`).
- [ ] Checks: first sync pushes open tasks, pulls reminders, links identical pairs; second run with no changes → no actions (no echo); title edited in Perch → updateReminder; completed on phone → updateTask; both edited → newer wins; task deleted with reminder unchanged → deleteReminder; task deleted but reminder edited → createTask; reminder deleted, task unchanged → deleteTask; reminder deleted, task edited → createReminder; done tasks not pushed when unlinked. FAIL → implement → PASS → commit `feat(core): reminders reconciliation`.

### Task 6: Plain-English entry + voice input (app)

**Files:** create `Sources/Perch/Services/Dictation.swift`, `Sources/Perch/UI/AddTaskField.swift`; modify `TasksView.swift`, `Resources/Info.plist`, `Resources/Perch.entitlements`.
- `AddTaskField(day: DayKey?, …)` replaces the inline field: as you type, a chip under it previews the parsed date/time ("Fri 4 Dec · 17:00"); Return adds with parsed `day`/`time` (Today column default day = today; Inbox column: a parsed date moves it to that day). Mic button: `Dictation` (`@MainActor @Observable`, `start(onText:)`, `stop()`, `isListening`, `error`) with `requiresOnDeviceRecognition`, live partial results into the field, stops on second click, 2 s silence, or panel close; mic released (engine stopped, tap removed).
- [ ] Build; **verify**: typed phrases via keystrokes → saved task has parsed day/time in perch.json; mic permission prompts (owner). Commit `feat(app): plain-English entry and voice input`.

### Task 7: Week view (app)

**Files:** create `Sources/Perch/UI/WeekView.swift`; modify `TasksView.swift` (Day | Week segmented control persisted `tasks.mode`).
- 7 compact day columns (Today, Tomorrow, weekday names) + Inbox column; drag tasks between columns sets `day`; double-click edits; checkbox completes.
- [ ] Build; verify no crash switching modes; commit `feat(app): week view`.

### Task 8: Plan my day / Wrap up (app)

**Files:** create `Sources/Perch/UI/DayPromptCard.swift`, `Sources/Perch/Services/DayPrompts.swift`; modify `TasksView.swift`, `SettingsView.swift`.
- `DayPrompts` decides which card to show on panel open (rules above; last-shown dates in UserDefaults). Plan card: list of proposed times (from `DayPlanner`) with "Schedule" / "Not now"; Wrap-up card: "Done today: N", leftovers with "Move all to tomorrow" / "Move to Inbox" / "Keep". Manual buttons in Tasks tab header: "Plan my day", "Wrap up".
- [ ] Build; verify; commit `feat(app): plan my day and wrap up`.

### Task 9: Insights tab (app)

**Files:** create `Sources/Perch/UI/InsightsView.swift`; modify `TabBar.swift`, `PanelContent.swift`.
- Stat tiles: Done today, Done this week, Focus this week (h m), Streak (days); 7-day bar strip of completed tasks (amber bars, today highlighted); "You focus best 10–12" line.
- [ ] Build; verify ⌘7; commit `feat(app): insights`.

### Task 10: Reminders sync service + settings (app)

**Files:** create `Sources/Perch/Services/RemindersSync.swift`; modify `SettingsView.swift`, `AppDelegate.swift`, Info.plist.
- Enable toggle (requests full reminders access, finds/creates "Perch" list in the default reminders source), sync on: enable, store changes (debounced 2 s), `EKEventStoreChanged` (debounced), every 5 min. Applies `SyncAction`s; saves state after each run; errors shown under the toggle.
- [ ] Build; **verify**: owner enables → tasks appear in Reminders list "Perch"; completing on either side syncs. Commit `feat(app): Apple Reminders sync`.
