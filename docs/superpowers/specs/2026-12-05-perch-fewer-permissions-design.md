# Music permission asked up front — design (approved 2026-12-05)

**Intent:** a fresh install of the 1.1.2 download showed no Music covers and no working controls. The welcome's "Music and Spotify controls" switch starts on, so pressing Continue changes nothing and never asks macOS for the Automation permission; macOS only asks whenever Perch first talks to Music — at a random moment, or never. The owner: ask for the permission at the start so it's easy.

**Approaches:** A (chosen by owner): ask for the Music/Spotify permission in the welcome, plus a clear "not allowed" state afterwards. B (dropped): no-permission route — catalogue covers + private MediaRemote commands (spiked and working, but loses features, depends on a private framework, and sends song names to Apple).

**Design**
1. **Welcome, choose step:** when "Music and Spotify controls" is on and the person presses Continue, Perch asks macOS for permission to control Music — and Spotify if it's installed — using `AEDeterminePermissionToAutomateTarget(…, askUserIfNeeded: true)` on a background thread. This works only while the player is running; if it isn't, Perch asks the first time it sees that player start (its play-state broadcast), not at a random later moment. Calendar is asked in the same Continue as today.
2. **Not allowed (declined or missed):** Perch checks the status (`askUserIfNeeded: false`) at launch, when a player starts and when Settings opens.
   - Settings → Music, under "Control Music and Spotify": "Perch isn't allowed to control Music" (or Spotify) + **Open System Settings** (Privacy & Security → Automation).
   - Music page and Home music tile: where the cover would be, a quiet "Allow music controls in Settings" that opens Settings → Music.
   - No AppleScript is sent to a player that isn't allowed (no silent failures, no repeated prompts).
3. **Unchanged:** covers from the player, all controls, Brave via its extension, "Everything stays on this Mac".

**Verification:** PerchChecks for the status mapping (allowed / not allowed / not asked yet / player not running) from the `OSStatus` codes (`noErr`, `-1743`, `-1744`, `-600`). Snapshots for the Settings note and the Music/Home "Allow" state. Live: the owner runs the welcome with Music open and sees the macOS prompt on Continue.

**Left to the builder:** exact copy, where the status is cached, how often it's re-checked.
