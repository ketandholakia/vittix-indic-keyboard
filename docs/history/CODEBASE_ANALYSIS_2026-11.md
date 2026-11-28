# Vittix Indic Keyboard: Project Analysis

**Analysis date:** November 2026 (delivered ahead of the Cycle 2 plan; archived here verbatim as its source document)
**Scope:** docs, engine and hook code, layouts, test and release setup — read-only review, nothing compiled or run

I read the docs, the engine and hook code, the layouts, and the test and release setup. I did not compile or run anything, so the findings come from reading the code. The checks below are from my own review of the current state.

## Overview

This is a Windows tray app built in Delphi (VCL). It has three parts:

Keyboard app: a low-level keyboard hook feeds an engine that translates keys with JSON layouts and types the result with SendInput.
Layout Editor: a separate VCL app that shares the model, JSON and validation units (Shared/) with the keyboard.
Tests and release: 31 DUnitX test units, an Inno Setup installer, and a verify.bat/verify.ps1 gate.

The codebase is about 13.5k lines of Pascal plus about 22k lines of tests. It has been through several audit rounds.

## What is strong

Fail-open design. If the engine is off, no layout is loaded, the process isn't allowed, injection is failing, or a Ctrl/Alt/Win combo is held, the native key passes through. Your own injected keys are recognised by an dwExtraInfo tag, so there is no feedback loop.
Key-up symmetry. The hook swallows the key-up of any key-down it consumed, so apps never see a lone key-up.
Hook liveness. The watchdog uses Raw Input keyboard events and restarts the hook after session unlock and resume from sleep. Restarts are throttled.
Positional mapping. The hook maps keys by scan code through a fixed US layout, so the user's OS keyboard language doesn't change what gets typed.
Engine behaviour. Backspace deletes a whole multi-unit legacy glyph. Phonetic layouts now have half-forms and inherent-vowel handling, enabled through layout data rather than code.
Layout data. All 21 layouts parse. There are no duplicate IDs and no leftover garbled glyphs (the old cp437 corruption is gone).
Install testing. The Sandbox install, upgrade and uninstall run passed 22 of 22 checks, and you confirmed typing on a real PC.

## What I would still change

1. The hook callback does too much (medium risk).

Inside the low-level hook callback it still resolves the foreground process, calls ToUnicodeEx and GetAsyncKeyState, runs the engine and calls SendInput.
Windows silently removes hooks that exceed LowLevelHooksTimeout. Your watchdog recovers, but the dedicated hook thread (docs/hook-thread-design.md) is still design-only.
Any UI stall on the main thread, such as a modal dialog, a slow balloon or a large layout reload, can still freeze typing system-wide until the watchdog fires.

2. AltGr is unsupported (design gap).

IsModifierComboActive treats any Ctrl or Alt as a shortcut. AltGr arrives as Ctrl+Alt, so it always passes through.
Layouts that put glyphs on AltGr layers (common in some Indic keyboards) can't express them.
Either document this as a limitation or add an opt-in per-layout AltGr layer.

3. Allowed apps match on file name only (documented, low risk). A renamed executable gets intercepted. Full-path matching as an option would close this.

4. Two very large forms.

frmTray.pas is 1,706 lines and frmEditorMain.pas is 2,741 lines with 218 routines.
Much of the tray logic has already moved into testable units (LayoutReload, InjectionLatch and similar).
Next candidates to extract: the editor's undo history, filter/save sync and context-menu handling. The UI/UX review's old P0s (a search filter deleting mappings on save, no prompt when discarding unsaved work) live in that code. Re-check whether each one is closed.

5. Phonetic gaps.

Repeating a to get the long-vowel matra (Baraha style) isn't implemented.
After an inherent-vowel absorption (ka types only क), Backspace deletes the क. Decide whether that is what users expect.
The behavior metadata is partly executable and partly ignored data. Mark each field clearly in the guide.

6. Layout data organisation.

layouts/hindi/ and layouts/devnagari/ overlap. For example hindi_inscript.json vs Hindi_InScript_Traditional.json, and four Gujarati Remington variants.
Folder names are inconsistent (devnagari is misspelled), and the file shreelipi_0708.json has the ID shree_dev_0708.
Pick one folder per script and mark which file is canonical and which are variants.
The two InScript files are described as unverified positional examples. Check them against the official InScript chart before calling them InScript.

7. Scope vs. name. Only Devanagari and Gujarati ship, yet the product is called "Indic Keyboard". Marathi works through Devanagari but has no dedicated layouts. The README is honest about this. Decide whether the next step is more scripts or more depth (Marathi, Gujarati phonetic completeness).

8. Repository hygiene.

The zip contains tool and agent files: SOUL.md, IDENTITY.md, HEARTBEAT.md, USER.md, AGENTS.md, .openclaw/, .zcode/, .commandcode/, .agents/, __history/ and .identcache/.local files. Most are gitignored.
Six PHASE*.md files and the dated audit and review files clutter the root. Move them to docs/history/.
CHANGELOG.md is one giant "Unreleased" block of about 30 long entries. Cut a versioned release (for example 0.1.0) and shorten the entries.

9. Tests and CI.

The suite is deep on engine, hook policy, layouts and settings. It cannot test real hook ordering, so Tests/manual/HookOrderTest is a manual run.
There is no CI, which makes sense for a licensed Delphi toolchain. Even a self-hosted runner that calls verify.bat would catch regressions.
Standard-user and UAC-prompt scenarios are still unverified (the Sandbox run failed to launch under a standard account).

## Suggested order

Cut a clean release: version the changelog, tidy the root, and strip the agent files from the shipped source.
Decide on AltGr (document it or implement it) and on full-path app matching.
Re-check the editor's old P0s, then split the editor and tray forms.
Do the hook-thread work only if users report stalls. The watchdog covers the failure mode for now.
Consolidate the layout folders, verify InScript, and then widen scripts or deepen Marathi.
