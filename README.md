# Perch

Your day, in the MacBook notch. Hover over the notch, click it, or press **⌥N** and Perch opens: what's playing, your focus timer, what's next on your calendar and today's tasks. Everything stays on your Mac.

- **Today:** tasks with plain-English dates ("call mom tomorrow at 5pm"), voice dictation, Inbox and Week views, optional sync with Apple Reminders.
- **Up next:** Apple Calendar plus any calendar link, with meeting alerts and a one-click Join.
- **Music:** Apple Music, Spotify and Brave (with the Perch for Brave extension). The colours come from the album art. Shuffle, repeat, favourite, the Mac volume, a volume for each app making sound, and a picker for where the sound plays.
- **Focus:** a watch-style dial you turn to set the length, with background sounds.
- **Notes, Clips, Shelf, Insights:** daily notes, recent copies and screenshots, a shelf for files (drag out to move, or AirDrop), and your week at a glance.
- Works on external displays too.

## Install

1. Download **Perch-1.1.4.zip** from the [latest release](../../releases/latest) and open it.
2. Drag **Perch** into your **Applications** folder.
3. Open Perch. The first time, macOS says it can't check the app for malicious software, because Perch isn't distributed through Apple's paid developer programme. To allow it once:
   **System Settings → Privacy & Security**, scroll down to *"Perch" was blocked…*, click **Open Anyway**, then confirm.
4. Perch opens a short welcome inside the notch. Switch on what you want, and macOS asks for each permission only then.

**Requirements:** macOS 26 or later on Apple silicon. It's built for Macs with a notch; on other displays Perch draws its own.

### Brave (optional)
To see YouTube and other sites playing in Brave: in Perch's **Settings → Music → Brave**, click **Open Brave's extensions page**, switch on **Developer mode**, and drag the **Perch for Brave** tile onto the page.

## Build from source

You only need the Command Line Tools, not Xcode.

```sh
./scripts/make-signing-cert.sh   # once: a local signing certificate, so macOS keeps Perch's permissions across rebuilds
./scripts/build-app.sh           # builds, installs into /Applications and opens Perch
swift run PerchChecks            # the checks
./scripts/make-release.sh        # a zip for a GitHub release
```
