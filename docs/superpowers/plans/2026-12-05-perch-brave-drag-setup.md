# Brave Setup by Drag Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace "find the folder and Load unpacked" with: open Brave's extensions page from Perch, flip Developer mode, drag Perch's extension tile onto the page.

**Architecture:** The Settings → Music → Brave section (`PerchUI/Settings/SettingsScreen.swift`) gets new steps, a draggable tile and two actions; the app (`Perch/UI/SettingsView.swift`, `Perch/Services/BrowserBridge.swift`) supplies the extension folder URL, opens the page and copies the path. Connection detection is unchanged.

**Tech Stack:** SwiftUI/AppKit, Command Line Tools only. Checks: `swift run PerchChecks`. Visuals: `swift run PerchSnapshots`. App: `./scripts/build-app.sh`.

**Spec:** `docs/superpowers/specs/2026-12-05-perch-brave-drag-setup-design.md`

## Global Constraints

- Developer mode stays a manual step (Brave requires it).
- Opening the page: try `NSWorkspace` open of `brave://extensions` with Brave's app (`com.brave.Browser`); if that fails, copy `brave://extensions` and tell the person to paste it into the address bar.
- Fallback hint copy: "or click Load unpacked, press ⌘⇧G, paste, Return".
- No `@State` (use `@ViewState`); SF Symbols only; commits without Claude attribution.

## Review Focus

1. Brave isn't installed: the button doesn't silently do nothing — it says Brave isn't installed (Task 2 manual check with a non-existent bundle id path in code review).
2. Brave refuses the outside request for its internal page: the address is copied and the note says to paste it (Task 2 live check on this Mac).
3. Extension folder missing (install failed): the tile is not offered for dragging; "Copy location" is hidden (Task 1 snapshot `settings-music-brave-no-folder`).
4. Already connected: steps, tile and buttons are hidden (existing `settings-music` connected state stays as today).
5. Dropping while Developer mode is off: Brave ignores the drop — the step order and copy make Developer mode come first (copy reviewed in Task 1 snapshot).

---

### Task 1: Settings section — steps, drag tile, copy location

**Files:**
- Modify: `Sources/PerchUI/Settings/SettingsScreen.swift` (state + actions + Brave section)
- Modify: `Sources/PerchSnapshots/` settings renders (add a not-connected Music render with a folder, and one with no folder)

**Interfaces:**
- Produces: `SettingsState.braveExtensionFolder: URL?`; `SettingsActions.openBraveExtensions: () -> BraveOpenResult` where `public enum BraveOpenResult { case opened, copiedAddress, notInstalled }`; `SettingsActions.copyBraveFolderPath: () -> Void`. Remove `showBraveFolder` if nothing else uses it.

- [ ] **Step 1:** Rewrite the not-connected Brave block: Step 1 with a button "Open Brave's extensions page" (after a result other than `.opened`, show a caption: `.copiedAddress` → "Copied brave://extensions — paste it into Brave's address bar."; `.notInstalled` → "Brave isn't installed."). Step 2 "Turn on Developer mode (top right)." Step 3 "Drag this onto the page:" + a tile (puzzle-piece SF Symbol `puzzlepiece.extension.fill`, "Perch for Brave") that is draggable via `.onDrag { NSItemProvider(object: folder as NSURL) }` when `braveExtensionFolder != nil`; under it a `Copy location` button and the caption "or click Load unpacked, press ⌘⇧G, paste, Return". Step 4 "Reload any tab that's already playing."
- [ ] **Step 2:** `swift run PerchSnapshots` → review the new renders (`settings-music-brave` with a folder; `settings-music-brave-no-folder` without: no tile drag affordance, no Copy location).
- [ ] **Step 3:** `swift run PerchChecks` → `ALL CHECKS PASSED`.
- [ ] **Step 4: Commit** `feat(settings): Brave setup — open the page, drag the extension`.

### Task 2: App wiring and README

**Files:**
- Modify: `Sources/Perch/Services/BrowserBridge.swift` (`static func openExtensionsPage() -> BraveOpenResult`)
- Modify: `Sources/Perch/UI/SettingsView.swift` (fill `braveExtensionFolder` only when the folder exists; wire both actions; path copy uses `NSPasteboard`)
- Modify: `README.md` Brave paragraph → "In Perch's Settings → Music → Brave, click **Open Brave's extensions page**, switch on **Developer mode**, and drag the Perch tile onto the page."

**Interfaces:**
- Consumes: Task 1 names.

- [ ] **Step 1:** Implement `openExtensionsPage()`: resolve Brave with `NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.brave.Browser")` → nil ⇒ `.notInstalled`; else open `brave://extensions` with that app via `NSWorkspace.open(_:withApplicationAt:configuration:)`; if it errors ⇒ copy the address, `.copiedAddress`.
- [ ] **Step 2:** `./scripts/build-app.sh`; live check (one tab opens in the owner's Brave; say so first): Settings → Music → Brave → the button opens `brave://extensions` (or shows the copied-address caption); Copy location puts the folder path on the clipboard (`pbpaste`). Dragging the tile onto the page needs Developer mode on the owner's Brave — leave to the owner and report it.
- [ ] **Step 3:** `swift run PerchChecks` → pass. **Step 4: Commit** `feat(app): open Brave's extensions page and hand over the extension; README`.
