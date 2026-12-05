# Brave setup by drag — design (approved 2026-12-05)

**Intent:** the owner: loading an unpacked extension is "too hectic … for a normal person". Setting up Perch for Brave should need no folder hunting: Perch opens the page, the person flips one switch and drags one tile.

**Approaches:** A Chrome Web Store listing + one-click add (needs a paid developer account; owner declined). B AppleScript reading of tabs (developer setting, fragile; declined). C private MediaRemote workaround (breaks on updates; declined). **D (owner's idea, chosen): Perch hands the extension over directly — drag it from Perch onto `brave://extensions`**, with a copy-the-location fallback for "Load unpacked".

**Constraint:** Brave only accepts extensions from outside its store with Developer mode on, so that one switch stays.

**Design** — Settings → Music → Brave, shown while not connected:
1. **Open Brave's extensions page** button: opens `brave://extensions` in Brave (if Brave refuses an outside request to open its internal page, the button copies the address and says to paste it into the address bar).
2. "Turn on **Developer mode** (top right)."
3. A **Perch extension tile** to drag onto the page (drags the extension folder as a file). Beside it, **Copy location** copies the folder's path, with the hint "or click Load unpacked, press ⌘⇧G, paste, Return".
4. "Reload any tab that's already playing."
The status turns to "Connected" by itself (existing hello notification). The README's Brave paragraph points to these steps instead of describing them.

**Not included:** removing Developer mode (impossible without the store); the welcome screen (Brave is optional, Settings only as today).

**Left to the builder:** exact copy and layout within the existing Settings style; how the page is opened (try `open` with Brave's bundle, then AppleScript only if needed); whether "Show extension folder" stays.
