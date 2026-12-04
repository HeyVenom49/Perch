# Perch expressive look, live notch, charging and meeting countdown — design

Status: draft for owner approval (2026-12-04)

## Intent
Perch should feel impressive when the owner shows it to people. Today it is clean but flat: a black panel of white text, a closed notch with a tiny cover and fixed-wave bars, and a Music page with an empty bottom half. Onlookers see the closed notch first, then the opening, then the screens, so effort goes there in that order.

The owner chose the **expressive** direction (B) over the restrained one, then in mockups picked the softer level at every moment: soft glow, spring stretch, colour wash, visualiser band. Colour always comes from the current album cover; with nothing playing, Perch is plain black as today.

## Relationship to the UI redesign spec
`2026-12-04-perch-ui-redesign-design.md` bans gradients and accent colour on chrome and decorative motion. This spec deliberately relaxes that **only for the four surfaces below**, and only with colour taken from the playing cover. Everything else in that spec still holds (no emoji/glyph icons, no card-everything, no all-caps labels, no accent sprinkled on buttons/chrome, no colour when nothing plays).

## Goals
1. **Closed notch, music playing — soft glow.** A cover-coloured light sits under the closed notch and gently breathes (opacity ~0.55↔1, ~1.6 s period). The ear bars stay cover-tinted and now follow the real audio.
2. **Opening — spring stretch.** The notch opens with a visible but small overshoot; panel content arrives a beat later, rising out of a light blur (≈4 pt blur → 0, scale 0.97 → 1, opacity 0 → 1). Closing stays as today (quick, no bounce).
3. **Home — colour wash.** While music plays, the cover's primary colour washes in from the Music & Focus corner (top-left radial, ≈40 % strength at its origin, fading to black by ~60 % of the panel). The Home progress line takes the cover colour (it already does).
4. **Music page — visualiser band.** A full-width spectrum band (~24 bars, ~70 pt tall) fills the empty bottom of the Music page, drawn as a vertical gradient between the cover's two colours, driven by real audio.
5. **Real audio.** Ear bars and the visualiser react to what the Mac is actually playing (any app, including Brave/YouTube).
6. **Charging moment.** Plugging in power briefly (~3 s) shows a charging moment in the closed notch: bolt on the left ear, battery percentage on the right, with a short green glow.
7. **Meeting countdown.** From 10 minutes before a calendar event with a start time, the closed notch shows it: event's calendar colour dot on the left ear, "4 min" on the right. Clicking opens Up next (where Join lives).

## Non-goals
- No change to the existing alert at the lead time (notch card / full-screen banner): it still fires as today; the countdown is the quiet lead-up to it.
- No volume/brightness HUD replacement, no AirPods moment, no lyrics, no weather — later features round.
- No blurred-cover backdrop on the Music page, no tinted whole panel or halo around the open panel (the bolder options the owner did not pick).
- No glow when nothing is playing, during focus-only, or for the meeting countdown.
- No light mode.

## Anti-goals (failure even if it works)
- Anything that looks like a generic notch-app skin: rainbow gradients, glow on everything, colour on chrome or buttons.
- A glow that blocks clicks on the menu bar or the windows below it.
- An audio-recording permission prompt the owner didn't ask for (must only appear when they switch the visualiser on).
- Visible battery/CPU cost while idle: audio capture running when no bars are on screen.
- Motion that stutters or slides from the wrong origin (previous motion passes fixed exactly this; don't regress it).

## Constraints
- macOS 26, Apple silicon, Swift Package (no Xcode project), built with `./scripts/build-app.sh`, checks in `swift run PerchChecks`, snapshots in `PerchSnapshots`.
- Panel window: `NotchPanel` at `.statusBar` level, fixed while open, clicks outside the shape pass through (`NotchController`).
- Motion constants live in `Feel` and respect Reduce Motion.
- External displays show the same ears as the MacBook (`ExternalNotches`, multi-display spec) — new ears content must appear there too.
- No Claude attribution in commits/PRs (owner's rule).

## Approaches
**Audio capture**
- **Core Audio process tap on system output — chosen.** Gives a copy of everything playing; permission is the narrow "record audio from other apps" (system audio recording) prompt; light; FFT via Accelerate (vDSP).
- ScreenCaptureKit audio — rejected: needs the much scarier Screen Recording permission and is heavier.

**Where the glow is drawn** (revised during planning: since the owner chose no bloom on open, the glow exists only while closed, so a separate always-click-through glow window behind each closed notch gives the same look without new click-through handling in the notch windows; its width follows the same `closedSize` animation, so hover stays in lockstep)
- **Grow the existing notch window — chosen.** The glow is drawn in the same SwiftUI tree under the notch shape, so it springs, resizes and recolours in lockstep; existing pass-through outside the shape keeps clicks working.
- Separate glow window behind the notch — rejected: two windows to keep in sync through every spring is where glitches come from.

**Colour source** (Claude's call): today `ArtTint` takes the cover's *average* colour, which goes muddy on busy covers. Add a two-colour extraction (the two most prominent, saturated colours, made legible on black via the existing `ArtworkTint` rules). Ear bars, glow and progress use the primary; the wash uses the primary; the visualiser gradient uses both. Colourless covers → white bars, no glow, no wash (as today's nil tint).

## Design

### New pieces
- **`AudioLevels` service (app target).** Owns a system-wide output process tap that **excludes Perch's own process** (so focus background sounds don't drive the bars) (Claude's call: system-wide rather than following the playing app's PID, because Brave plays from helper processes; mixed-in call or notification audio while music plays is acceptable). Publishes N band magnitudes (log-spaced, smoothed: fast attack, ~150 ms release, normalised with a slow-adapting peak) at ≤30 Hz on the main actor. Runs only while (a) the visualiser setting is on, (b) permission is granted, (c) something is playing, and (d) bars are on screen (closed notch with music ears on any display, or Music page open). Otherwise the tap is torn down.
- **`CoverPalette` (PerchCore + PerchUI).** Two-colour extraction, cached per image like `ArtTint`. Pure colour maths in PerchCore so it's covered by checks.
- **Ears content:** add `.charging(percent:)` and `.meeting(title:, minutes:, colour:)` to `EarsContent` / `EarsModel`.

### Ears precedence (Claude's call)
charging (3 s transient) › focus timer › meeting countdown › music › none. Charging returns to whatever was showing. The meeting countdown runs from 10 minutes before start until the existing alert fires (the alert takes over as today); if the alert is dismissed, the countdown resumes until start. If the user's alert lead time is 10 minutes or more, the countdown shows only after a dismissed alert. All-day events are excluded.

### Changed pieces
- **`LevelBars`** take live levels when available; fall back to today's sine wave when the visualiser is off, permission is declined, or audio is silent-but-playing (avoid dead bars on capture failure).
- **Visualiser band when real audio is unavailable (Claude's call):** the band is always present on the Music page while something plays, so the page is never half-empty. Without live levels it uses the same procedural motion as the ear bars (a smooth multi-sine pattern, gentler than live). This is allowed by the relaxation above. Nothing playing → band at rest (short flat bars, decorative opacity). Layout never depends on the setting or permission.
- **`NotchRootView`** draws a glow layer beneath the shape when music ears show (closed) — an ellipse wider than the notch, blurred ~28 pt, cover primary at ~55 %, breathing. The window's closed frame grows downward enough to hold it; the hit area remains the notch shape only.
- **Glow on open and hover (Claude's call):** on hover swell the glow widens with the shape. On open it fades out (~0.15 s) as the shape starts to grow, since the owner chose the stretch without the light bloom; on close it fades back in after the shape has settled. The open window size is unchanged.
- **Click-through while closed:** today the pass-through outside the shape exists only while open (`NotchController.updateClickThrough`); the closed MacBook window and every external-notch window take clicks across their whole frame. Making them taller for the glow requires extending pass-through/hover handling to the closed state on all of these windows — budget for it.
- **Open motion:** `Feel.open` gets a little less damping for a visible overshoot; `Feel.panelContent` insertion adds the blur-in. Close unchanged.
- **`HomeView`** background: radial wash from the music column when a tint exists.
- **`PlayingView`** gains the visualiser band at the bottom.
- **Charging:** observe power source changes (IOKit `IOPSNotificationCreateRunLoopSource`); on AC attach, show the charging ears with a brief green glow.
- **Meeting countdown:** fed from `CalendarService.events` on the existing 10 s alert tick (or its own timer); clicking the countdown ears opens Up next.

### Settings
- Music: **"Visualiser follows the music"** (off by default). Turning it on asks for the audio permission; if declined, the toggle explains and links to System Settings.
- General: **"Colour from album art"** (on by default) — off returns to today's plain look for glow, wash and visualiser tint.
- Calendar: **"Count down to meetings in the notch"** (on).
- General: **"Show charging in the notch"** (on).

### Reduce Motion (Claude's call)
Glow is static (no breathing); opening uses the existing reduced animation without blur; bars and visualiser update at a calm rate (≈8 Hz, heavier smoothing) rather than freezing, since they're content, not decoration.

### Multi-display
External notches show the same ears, glow included, from the same state.

## Verification
- PerchChecks: palette extraction (colourful, two-tone, greyscale covers), ears precedence, countdown window (10 min → start, all-day events excluded), audio level smoothing/normalisation maths.
- Snapshots: closed music with glow, charging ears, meeting ears, Home with wash, Music with visualiser, and the no-music plain states.
- **Motion must be verified by recording the real notch on both the MacBook and an external display and reading frames** (owner's standing rule) — opening overshoot, content blur-in, glow fading out on open and back in on close without clipping, glow widening with the hover swell.
- Manual: clicks on menu bar items next to/under the glow still work; Activity Monitor shows no audio capture when bars are off-screen.

## Left to the builder
Exact numbers (blur radii, overshoot damping, band count, wash strength) within the ranges above, tuned against recordings; file/type names; whether the countdown shares the alert timer.
