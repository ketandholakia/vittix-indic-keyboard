# Manual verification checklist (real hardware)

Automated tests cannot reproduce real-hardware keyboard timing or how target
applications consume injected input. Run this checklist on physical hardware
before releases; each section maps to the change it guards.

## Tab/Enter with a pending matra — output ORDER

Guards: the hook consumes the physical Tab/Enter and re-injects it AFTER the
committed matra/reph (previously the matra could land in the field the
Tab/Enter moved to).

Setup: engine enabled, a layout with a prebase matra active (e.g. Kruti Dev
010 or a phonetic layout), the app on the allowed list.

1. **Notepad:** type a consonant, then a prebase key (pending matra), then
   **Enter**. Expected: the matra appears at the END of the current line,
   then the caret moves to the next line. The matra must NOT appear at the
   start of the next line. Repeat with **Tab**: the matra stays in the field,
   then focus/indent moves.
2. **Corel text box:** same sequence in a text-on-path box. Expected: matra
   lands on the current text line, then the caret/focus moves. Watch for the
   matra appearing in a different frame or duplicated.
3. **Browser textarea (Chrome/Edge):** same sequence; also try Tab to move
   between two textareas. Expected: matra in textarea A, caret in textarea B.
4. **Shift+Tab with a pending matra:** hold Shift, consonant + prebase key,
   then Shift+Tab. Expected: the matra is committed in the current field AND
   focus moves BACKWARDS (Tab must not act as a forward Tab).
   Keep Shift held and type another character or use Shift+Arrow. Expected:
   capitalization/selection still works until the physical Shift release.
5. **Nothing pending:** plain Tab / Enter with no uncommitted state must
   behave exactly like native typing (no duplicated Tab/Enter, no lag).

## Injection latch + notification

Guards: the per-foreground-window re-arm and the one-time balloon.

1. Run Notepad as administrator with notepad.exe on the allowed list and the
   tray app unelevated; type into the elevated Notepad. Expected: native
   Latin letters plus the elevated-app balloon ("This app runs as
   administrator. Run Vittix as administrator to type here."), the tray hint
   carrying the elevated suffix — and NO latch trip (an unelevated LL hook
   is never called for the elevated window, so nothing fails).
2. Switch to normal Notepad and type. Expected: translation works again; the
   hint suffix disappears.
3. Switch back and forth repeatedly. Expected: no balloon spam — one balloon
   per window episode, not per switch or keystroke.
4. With a normal (unelevated) app, force an injection failure (e.g. a
   foreground app that rejects synthetic input) and check the latch balloon:
   it must say "Typing could not be injected into this app. Keys pass
   through unchanged." with no claim about administrator rights.
5. With "Start elevated" enabled (docs/ELEVATED_APPS.md), log off/on (or run
   the scheduled task): Vittix starts elevated and typing in elevated
   Notepad is translated. Unchecking removes the task (one UAC prompt).

## Elevated-foreground detection

Guards: item 4 detection (real elevation tokens).

1. Unelevated Vittix + elevated allowed app focused: log shows the
   "Foreground app runs elevated" info line once per window; no watchdog
   restart lines while typing there.
2. Elevated Vittix (right-click → Run as administrator) + the same elevated
   app: typing is translated normally, no elevated balloon.
3. An elevated app NOT on the allowed list: no balloon (the hint only makes
   sense where translation is expected).

## Watchdog (hook re-install)

Guards: silent LL-hook removal recovery (raw-input liveness rule).

1. Type normally and check the log has no watchdog lines.
2. Leave the machine idle >2 minutes with occasional mouse movement (no
   typing), then type. Expected: typing works and the log has NO watchdog
   lines — mouse-only use no longer looks like a dead hook (the liveness
   signal is Raw Input keyboard events, not GetLastInputInfo).
3. Lock the workstation (Win+L), unlock, type immediately. Expected:
   translation works; log shows a "Keyboard hook restart requested" line.
4. Sleep/resume the machine, type immediately. Expected: typing works;
   log shows the restart line.
5. Unplug/replug a USB keyboard or switch it via a KVM, then type. Expected:
   Raw Input still reports the new device's keys (WM_INPUT per-device
   registration covers new devices); the watchdog does not fire.

## Mouse click reset (Raw Input)

Guards: pending matra cancellation on clicks (item: WH_MOUSE_LL replaced by
Raw Input mouse buttons — mouse moves no longer round-trip through the app).

1. With a pending prebase, click into another field. Expected: the pending
   matra is cancelled (no stale glyph at the clicked position), exactly as
   with the old mouse hook.
2. Move the mouse inside a field, use the wheel, middle-click-drag. Expected:
   pending state survives (only left/right/middle button-downs reset).
3. Open Task Manager (or any elevated app) and use the mouse heavily, then
   check the log. Expected: no performance artifacts; while the elevated app
   is focused no watchdog restarts happen (elevated-foreground guard).

## Layout loading

1. In the Layout Editor, save a layout twice (creates `_backup\`), then
   restart the keyboard app and check the tray menu: no duplicate layout
   entry named after a backup, layout count matches the folder's real files.
