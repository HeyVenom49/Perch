# Same live displays on every screen — short design (approved 2026-12-04)

**Intent:** when working on the external monitor, see the same timer and music display as on the MacBook notch.

**Approaches:** (A) external notch reuses the MacBook's `EarsView` and the controller's single `ears` state — chosen, can't drift; (B) separate per-screen state — rejected, two sources of truth; (C) open the full panel on every screen — rejected, owner asked only for the live displays.

**Design:** each external virtual notch (190 × menu-bar height) widens by the ear width (80 pt each side) whenever `NotchController.ears` is not `.none`, showing `EarsView` with the same model (timer text/paused/last-minute red; music artwork + bars). Changes in `ears` relayout every external notch at once. Click/hover on an external notch opens the panel on that screen, at Music & Focus when ears show, else Home. Hidden over full-screen apps (unchanged). Panel still opens on one screen at a time.

**Non-goals:** mirroring the open panel; alert banners (already per pointer screen).
