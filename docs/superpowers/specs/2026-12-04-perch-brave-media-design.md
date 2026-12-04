# Brave media on the notch — design (approved 2026-12-04)

**Intent:** what plays in Brave (YouTube, YouTube Music, Spotify Web, SoundCloud, any page with <video>/<audio>) shows on the notch like Music/Spotify, with controls. macOS 27 blocks system Now Playing for third-party apps (verified), so a browser extension supplies it.

**Approaches:** A Brave extension + native messaging (chosen by owner); B AppleScript polling of tabs (needs developer setting, per-site, fragile); C private MediaRemote workaround (may break on any update).

**Design**
- Extension (MV3, fixed ID via manifest `key`): content script in all frames watches media elements (play/pause/ended/loadedmetadata, position every 5 s while playing) and reads `navigator.mediaSession.metadata` (title, artist, album, artwork), falling back to page title and og:image/favicon. Service worker keeps per-tab state; the current item is the tab that most recently started playing; tab closed or paused updates it. Commands from Perch (toggle, play, pause, next, previous, seek) go to that tab's frame; next/previous use known controls on YouTube, YouTube Music, Spotify Web, SoundCloud (`canNext`/`canPrevious` false elsewhere).
- Bridge: Brave starts `Perch.app/Contents/MacOS/Perch chrome-extension://<id>/` (native messaging host `local.perch.browser`). In that mode Perch runs no UI: it relays length-prefixed JSON from stdin to the running app via distributed notification `local.perch.browser.update`, and relays `local.perch.browser.command` back to stdout.
- App: payloads become `NowPlaying` with source `.browser` (display name "Brave", site shown as album line). Most recent start wins between Brave and Music/Spotify. Controls route to the browser when it's the current source. Artwork fetched from the URL.
- Setup: on launch Perch copies the extension to `~/Library/Application Support/Perch/BraveExtension` and writes the host manifest into Brave's `NativeMessagingHosts` (only allowing the extension's fixed ID). Settings shows connection status, "Show extension folder", and the three steps (brave://extensions → Developer mode → Load unpacked).
- Not included: Safari; per-video thumbnails when a site gives none (site icon instead).
