# Changelog

All notable changes to Vittix Indic Keyboard are documented here. The full
verbose pre-release log (everything below as it accumulated under
"Unreleased") is archived at [docs/history/changelog-unreleased-full.md](docs/history/changelog-unreleased-full.md).

## [Unreleased]

## [1.1.0] – 2027-01-02

### Added

- A first-run setup window to choose a layout, tick the apps to type in and try typing. It opens on a fresh install and is also in the tray menu as "Setup...".

### Fixed

- Unicode typewriter layouts now produce valid Unicode order: an i-matra typed before its consonant is placed after the consonant cluster (कि, स्थि, क्रि), and a reph typed after its syllable is moved to the syllable start (कर्म, र्मा). Previously they came out as िक and मर्. Legacy-font layouts are unchanged.
- The ten Unicode Remington / KrutiDev / Terafont layouts declare their reph as a `move_to_cluster_start` modifier rule instead of a plain postbase string.
- Layout Editor: saving no longer replaces a font or script that is not installed or listed with blank or placeholder text.
- Layout Editor: Undo no longer restores the previously opened layout into the current file.
- Layout Editor: `k` and `K` are treated as different keys by Apply, Clear and grid sync.
- Layout Editor: Apply on an unmapped key keeps the entered value instead of adding an empty row.
- Layout Editor: opening or importing an invalid file keeps the current layout instead of leaving the keyboard view on freed memory.
- On-screen keyboard: applying Settings no longer leaves it pointing at freed layouts, and it repaints after a layout switch.
- On-screen keyboard: unmapped keys are now typed, and clicking it no longer resets a pending pre-base matra or the typing context.

## [1.0.0] – 2026-11-28

First versioned release: fail-open keyboard hook engine, 21 shipped layouts,
layout editor, installer, and a 422-test verification gate.

### Added

- Hook-liveness watchdog: Raw Input keyboard events as the heartbeat signal, a pure staleness rule, throttled forced restarts, and unconditional recovery on session unlock and resume.
- Elevated-app detection: per-foreground-change token query drives "run as administrator" balloons, a blocked hint state, and an optional "Start elevated at Windows startup" scheduled task (docs/ELEVATED_APPS.md).
- Phonetic IME typing for opt-in layouts: auto-halant half-forms, inherent-vowel suppression, and metadata-driven reph resolution.
- Clickable on-screen keyboard that types through the full engine path without stealing focus.
- Per-foreground-window injection-failure latch with a one-time tray balloon and a blocked icon state.
- Shipped-layout update delivery: per-user seeded copies carry a `.seed.json` manifest and a startup reconcile pass that updates unmodified files and backs up before overwriting.
- Tray menu listing withheld layout updates with a per-layout "reset to shipped" action.
- `direct_classes` cluster context (consonant/vowel/other) for legacy layouts, surfaced as a Class column in the editor.
- Editor backups (`_backup/<name>_<timestamp>.json`, rotated) before every overwrite, with hardening so repeated runs never clobber recent backups.
- Layout schema versioning (1.0/1.1 accepted; anything else rejected) and editor validation for overlong sequence keys.
- Optional "Cycle layout hotkey" (unbound by default) and "Ignore injected keystrokes (recommended)" settings.
- Editable layouts folder in Settings with apply-time resolution and fallback.
- Interactive hooks integration test (Tests/manual/HookOrderTest) for the real-hardware paths automation cannot cover.
- Optional env-var-gated signtool step in verify.ps1; documented signing/release flow (docs/RELEASE.md).
- SendInput injection-status tracking that fails open to native passthrough on injection failure.

### Changed

- Hook-path hardening: physical modifier state via GetAsyncKeyState, exception guard around the callback, and Ctrl/Alt/Win combos plus unmapped keys always pass through natively.
- Injection-latch notifications and the pending-state mouse-click reset run via posted messages / Raw Input instead of inside the low-level hook callback; WH_MOUSE_LL was removed.
- First-run defaults are neutral and fail-closed: an empty allowed-process list intercepts nothing until the user adds apps, with warnings before saving an empty list.
- Tab/Enter are re-injected as native virtual keys, with a pending matra flushed in order before the physical key.
- `layout_id`s are normalized to the underscore style; hyphenated IDs saved by older builds keep working through canonicalization.
- The installer reads `AppVersion` from the built exe's version resource, declares `PrivilegesRequired=admin`, and refuses to run while the app holds its AppMutex.
- The validator warns about hyphenated IDs, layouts without mappings (the tray hides those), and phonetic metadata the engine would not execute.
- docs/hook-thread-design.md documents the dedicated hook-thread design and its re-evaluation; deliberately not implemented while the watchdog covers the failure mode.
- Typing output routes through a shared SendInput helper with logging around hook and layout initialization.

### Fixed

- Raw Input packet reads use the SDK `RID_INPUT` value, restoring keyboard liveness tracking and mouse-click resets.
- Startup changes complete the elevated-task operation before changing the Run entry; cancelled or failed task operations preserve existing settings.
- Layout-update notices require changed shipped content; user edits alone no longer advertise an update.
- Logger tests write into a per-run temp directory instead of dropping log files into the working directory.
- Duplicate-`layout_id` files are named in the load-errors balloon; stale `_backup` copies can no longer win the sorted-order load race.
- Extended keys (arrows, numpad `/`, numpad Enter) convert to text again (ToUnicodeEx scan-parameter fix).
- Positional layouts map keys by scan code through the fixed US layout, preloaded before hook install, so the OS keyboard language no longer changes output.
- Key-up symmetry: the key-up of any consumed key-down is swallowed, so applications never see ghost key-ups.
- Backspace deletes a whole multi-unit legacy glyph across word boundaries (emitted-length stack survives printable passthrough).
- Fast-typing races: Shift and modifier lag eliminated by reading physical state instead of the stale GetKeyboardState table.
- A pending matra/reph can no longer leak into the field the user just moved to (Tab/Enter ordering, fallback-path flush, mouse-click cancel).
- UWP apps resolve to the real application instead of ApplicationFrameHost.exe.
- The single-instance mutex is per-session, restoring independent instances across Fast User Switching and RDP.
- cp437 mojibake repaired across 54 glyphs in four legacy layouts, with a data-integrity gate test keeping remnants out.
- `remington.json` relabelled `unicode` with Nirmala UI so its Unicode Gujarati glyphs render in the correct font.
- Stale engine key-buffer residue, shared sequence-length limit with the editor, duplicate-key JSON parse leaks, and hardened layout JSON parsing.
- Failed settings-apply and layout reloads re-attach the engine so typing keeps working and the error is reported once.
- Editor: filtered saves preserve hidden mappings; Keyboard-tab glyph fonts, repaint after inspector edits, and the inspector Clear button.
- Malformed hotkey configuration surfaces an error instead of silently defaulting; batched SendInput keeps grapheme clusters atomic.

### Removed

- The never-implemented action hotkey (registration, Settings field, `ActionHotkeyText`; a stored `[Hotkey] Action` INI key is ignored but kept on disk).
- The dead multi-key `sequences` runtime path, its editor dialog, and the dead KeyTranslator unit — conjunct input flows exclusively through DirectMap/reph/halant.
