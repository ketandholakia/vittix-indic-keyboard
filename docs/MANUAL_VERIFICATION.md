# Manual verification checklist (real hardware)

Automated tests cannot reproduce real-hardware keyboard timing or how target
applications consume injected input. Run this checklist on physical hardware
before releases; each section maps to the change it guards.

## Gujarati character helper

1. Open a Gujarati Unicode layout and select **Keyboard**. Verify the keyboard,
   palette, and composer remain readable at 100%, 150%, and 200% display scale.
   Resize the window and the splitter between the keyboard and helper.
2. Search for `U+0A95`, use `ક`, and add halant. Expect `ક્` and code points
   `U+0A95 U+0ACD`. Append `ષ`; expect `ક્ષ` and three code points.
3. Assign the output to an unmapped key; verify the keyboard and Direct grid
   update immediately. Undo and redo; verify output and assignment coverage.
   Make two assignments rapidly and undo each one separately.
   Double-click a palette character and confirm it assigns that character
   directly, even if a different composed output was previously previewed.
   Without a selected key or matching character, double-click must not assign.
   Select a helper character and double-click a keyboard key; expect the same
   assignment and undo behavior. Double-clicking special keys must not assign.
4. Replace a Direct mapping. Cancel the replacement notice and verify nothing
   changes; accept it and verify the change survives save/reopen. Apply a Direct
   search filter first and confirm mappings hidden by the filter survive.
5. Toggle Shift and explicitly select the shifted key. Verify lowercase and
   uppercase mapping names remain distinct. Test punctuation keys as well.
6. Select an existing Prebase, Postbase, or modifier key. Expect an explanatory
   message and disabled assignment, with the existing rule preserved.
7. Select an isolated matra from the palette. Its dotted circle must not appear
   in the stored output. Test a search with no results, every category, and
   **Unassigned only**. Toggle high contrast and check palette readability.
8. Open a legacy layout and a non-Gujarati layout. Expect the helper to be
   disabled, with the existing mapping grids still usable. Create a new layout;
   expect Gujarati Unicode defaults and an active helper.
9. Save a test layout and load it in the keyboard app. Type its ordinary,
   half-consonant, and conjunct mappings into a Unicode text field. Confirm
   emitted text matches the composer and auto-halant does not duplicate `્`.

Automated coverage includes catalog completeness, VCL frame construction and
filtering, composed output storage, class updates, contextual-key protection,
serialization, and engine output/backspace behavior. Display-scale and real
target-application checks above still require a desktop pass.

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
6. Start with normal "Start with Windows" enabled, then enable "Start
   elevated" and cancel UAC. Expected: the existing Run entry remains,
   reopening Settings still shows "Start elevated" off, and the tray
   reports that the previous startup settings were kept.
7. Start with the elevated task enabled, then uncheck "Start elevated" and
   cancel its deletion prompt. Expected: the task remains, no Run entry is
   added, and reopening Settings still shows "Start elevated" on. Retry
   and approve UAC: the task is removed and the selected normal startup
   behavior takes effect.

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

## Release candidate verification — 2026-11-22

Automated evidence: Debug and Release Win32 builds of tests, keyboard, and
editor succeeded; both test runs passed 402/402 tests, with zero failures or
errors. Layout inventory validation passed for 21 files. Inno Setup 7 compiled
the installer, including the uninstall cleanup changes. Whitespace check passed.
The test runs used a workspace-local TEMP/TMP because the agent sandbox denied
the default temporary directory. Signing was not configured.

Sandbox follow-up: the guest-administrator installation smoke pass completed
22/22 checks; see [the dated results](SANDBOX_INSTALL_TEST_2026-11-22.md) for
the tested artifact, passed scenarios, and remaining limits.

Manual status: PARTIALLY CONFIRMED. The user reported successful installation
and typing on another physical PC, then confirmed settings/layout edits survive
restart, Windows startup works, elevated-app typing works, and uninstall cleanup
passes. These are user-reported results, not agent-observed test runs. The PC's
Windows version, account type, target applications, and exact installer hash
were not supplied.

The confirmation does not separately establish UAC cancellation, lock/unlock,
sleep/resume, USB reconnect, or other-user profile cleanup.
Those checks remain unconfirmed; the full checklist is not yet signed off.

Release scope: this is the first prerelease, with no previous production release.
Older-version upgrade testing is not applicable and is not a prerelease gate.
Same-version overinstall and preservation of user edits passed in Sandbox.

Additional installation checks to record before publishing:

- Fresh install and first launch as a standard user; layouts load and settings persist.
- Older-version upgrade: not applicable for this first prerelease.
- Exercise normal and elevated startup, including UAC cancellation and logon.
- Uninstall after enabling each startup mode; verify the Run entry and scheduled
  task are removed, while unrelated startup entries remain unchanged.
- Reinstall and launch successfully.
- For another logged-in user, verify Run cleanup; unloaded user profiles are not
  cleaned by the installer and require disabling startup before uninstall.

First-run setup (start without `%APPDATA%\Vittix\settings.ini`):

- The setup window opens once, in front, and lists installed and open apps.
- Typing in its test box produces the chosen layout's text; changing the layout
  in the list changes the output.
- After Finish, a ticked app is translated and an unticked one is not.
- After Skip, nothing is translated, the window does not reopen on the next
  start, and the tray's "Setup..." item opens it.
- An existing installation with configured apps does not see the window.

Record Windows version, account type, candidate commit, target applications,
actual results, and failures when completing these checks.
