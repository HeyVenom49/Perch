# Perch slate and glass — design

Date: 2026-12-05 · Status: awaiting owner approval
Builds on: `2026-12-04-perch-ui-redesign-design.md` (tokens, type, kit) and the uncommitted "fuller pages" work in the working tree (Music/Focus split, Notes previews and word count, Clips latest + filter, Shelf sizes and drop area, Insights focus chart). Mockups: `.superpowers/brainstorm/73274-1796456256/content/` (`home-widgets-colour.html`, `pages-colour-glass.html`, `calm-colour.html` option 2).

## Intent

The owner's words: "the features are brilliant but … I don't think someone wants to use it again and again just because we provide some cool features." The UI must become something people enjoy opening, not only something that works. After seeing three Home directions the owner chose **widget tiles** (B) with colour behind them, then rejected loud album colours for a **calm fixed colour: Slate**. Same colour and glass on every page; **Notes stays open** for writing.

## Goals
- Home reads at a glance as a set of rich tiles; every tile is a door to its page (this also fixes Music and Focus sharing one entry).
- One calm look across the whole panel: a slate wash behind everything, content grouped on quiet glass tiles, one soft accent.
- The album cover is the one place with full colour (inside its own tile), so music still feels alive.
- Feels finished and consistent on every page, including Today, Up next, Music and Focus.

## Non-goals
- No new features or data beyond what the fuller-pages work already added. No new permissions.
- No user-selectable themes yet (the colour is one token so a Settings choice can come later).
- No change to open/close/hover motion timings, window sizing rules, or the closed-notch ears' layout.

## Anti-goals (failure even if it works)
- Loud or saturated colour washing the panel (the owner rejected it).
- Real blur / NSVisualEffectView materials (costly, invisible over a dark panel, slows the open animation).
- Notes boxed into tiles; the writing area must stay open.
- Text that drops below 4.5:1 contrast anywhere on the wash or on a tile.
- Emoji or text glyphs as icons; accent colour sprinkled on chrome (top words, Settings gear, Home/back).
- A tile grid that makes Home taller than today's busy Home by more than a little (it must still feel like a notch, not a window).

## Constraints
- SwiftUI on Command Line Tools only: no `@State` macro (use `@ViewState`), no Xcode previews. Checks via `swift run PerchChecks`, visuals via `swift run PerchSnapshots`.
- The panel width is 720 pt. Full pages are 380 pt tall; Home hugs its content.
- Motion must be verified by recording the real notch on the MacBook and an external display and reading frames (owner's standing rule).
- Commits carry no Claude attribution (owner's rule).

## Approaches considered
| | Approach | Trade-off | Decision |
|---|---|---|---|
| A | Add a few kit pieces (slate wash, glass tile, accent token), then rebuild each screen's layout with them; services and models unchanged | Most UI work, nothing below; consistent; colour lives in one token | **Chosen by owner** |
| B | Wrap existing columns and lists in tiles, no new layouts | Fast but Home needs a real tile grid, so it ends half-done | Rejected |
| C | Full theme system (switchable palettes in Settings) first, then screens | Flexible, but pays for switching before the look is proven | Rejected for now; A keeps the door open |

## Design

### Tokens (new, in `Ink`)
- **Slate wash** (panel background, every page and Home): radial gradient from the top-left corner — `#26313D` at the corner, `#171D25` mid, `#090B0E` at the far edge (mockup `calm-colour.html` option 2). Replaces the plain black fill of the open panel. The closed notch stays pure black (it is the notch).
- **Glass tile**: fill white 6%, inner 1 pt stroke white 6%, corner radius 18 (large tiles) / 14 (small), padding 13. No blur, no drop shadow (except the album art tile and the newest clip, which keep a soft dark shadow for depth).
- **Accent** (slate light): `#A9BFD8` for progress (ring, today's chart bar, streak number, focus ring); `#B9CBE0` for accent text (countdown). Used only on data, never on chrome or buttons. Buttons stay white/translucent pills as today.
- **Text levels must be re-checked on slate.** On the wash's lightest point, today's tertiary (white 46%) is about 3.9:1, below the 4.5:1 floor. The builder raises the tertiary (and if needed secondary) levels, or darkens the wash corner, until every text level is ≥ 4.5:1 on both the wash and a glass tile over it; extend the `Ink` contrast check to cover this.

### Home (tile grid)
Layout as in `home-widgets-colour.html`, three columns (about 1.35 : 1 : 1), 10 pt gaps:
- **Music tile** (left, two rows tall): cover full-bleed with a dark bottom gradient; title, artist, progress, previous/play-pause/next over it; live bars. Nothing playing: quiet "Nothing playing" and "Open Music". Tap (outside the controls) opens Music.
- **Up next tile**: calendar-colour dot, title, countdown in accent ("3h 48m"), Join when there's a link, the "Then …" line when it fits. Tap opens Up next. No calendar access: the existing access prompts, inside the tile.
- **Today tile**: progress ring (done / total today, accent) plus the next one or two open tasks with their check circles, so tasks can still be ticked from Home (*builder's call: keeps an existing feature*). Tap elsewhere opens Today.
- **Focus tile**: idle shows the length and Start; running shows the live countdown with Pause/Stop (the existing dial at a smaller size). Tap opens Focus.
- **Shelf and Clips tile**: counts and a small peek (first file icons, latest clip thumbnail). Tapping the Shelf half opens Shelf, the Clips half opens Clips.
- Alerts and notices stay as strips above the grid, now on glass.
- Home keeps hugging its content; target height close to today's busy Home.

### Notes (open)
Slate wash; no tiles around the editor. Sidebar as in the fuller-pages work, with the selected day on a small glass pill. The note's first line shows larger as a title (display only; the text itself is unchanged). Word count and ⌘↩ hint stay at the bottom.

### Clips, Shelf, Insights
As in `pages-colour-glass.html`:
- **Clips**: newest clip large with a soft shadow; the rest as glass tiles in a grid; kind filter as a glass segmented control.
- **Shelf**: each file on its own glass tile (icon, name, size); a dashed "Drop more" tile ends the first row while there's room; Drag all / AirDrop / Clear unchanged.
- **Insights**: four stat tiles; the two 7-day charts each in a tile; today's bar and the streak number in accent.

### Today, Up next, Music, Focus
Same wash; group content on glass tiles where it naturally groups (a day's task list, an event card, the player block, the dial). Layout otherwise unchanged. Exact grouping is the builder's call within the rules above.

### Album colour elsewhere (owner: Option 1)
Album colour stays only where the subject is the music: the glow under the closed notch, the coloured ear bars, and the Music page's tinted buttons and visualiser band keep using the album palette, and "Colour from album art" in Settings keeps controlling them. Everything else — the panel background on every page, Home's tiles, progress and accents — is slate. The old Home cover wash (`CoverWash`) is replaced by the slate wash. The album cover itself always shows in full colour in its tile.

## Verification
- PerchChecks: contrast of every text level on the slate wash and on a glass tile over it; Home tile models (ring fraction, next tasks, nothing-playing state).
- Snapshots: every page and Home state (busy, quiet, focusing, nothing playing, alert, large text) on slate; review against the mockups.
- Recording on both displays: open/close and page switches with the new backgrounds (no frame where the wash or tiles draw outside the shape or lag the shape).

## Left to the builder
Exact spacing, tile heights, type sizes inside tiles, the precise contrast fix, how Today/Up next/Music/Focus group onto tiles, file and type names.

## Decisions from the builder check
- Album colour outside the panel background: **Option 1** (owner) — see above.
- Base: the fuller-pages work is committed (`8456297`) and this design builds on it (owner).
- Calls made by the designer, for the owner to check:
  - Ticking tasks stays possible from Home (the Today tile keeps check circles on the next one or two tasks).
  - The slate wash shows whether or not music plays (it's a fixed colour, not tied to the album).
  - The Shelf and Clips share one Home tile, split in two halves.
  - Accent is used only on data (ring, countdown, today's bar, streak), never on buttons or navigation.
