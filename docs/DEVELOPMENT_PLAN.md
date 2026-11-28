# Vittix Indic Keyboard — Development Plan (Cycle 2)

**Plan date:** 2026-11-28
**Planning baseline:** `main` at `13914e8`, plus the uncommitted character-helper work inventoried in Phase 0
**Predecessor:** [history/DEVELOPMENT_PLAN_2026-08-31.md](history/DEVELOPMENT_PLAN_2026-08-31.md) — its M0–M6 milestones are executed; surviving M7 material is absorbed here
**Primary inputs:** the November 2026 full-project review (source document for this plan; archive it in Phase 1), [docs/RELEASE.md](RELEASE.md), [docs/SANDBOX_INSTALL_TEST_2026-11-22.md](SANDBOX_INSTALL_TEST_2026-11-22.md), [UI_UX_REVIEW_2026-09-16.md](history/UI_UX_REVIEW_2026-09-16.md), [docs/hook-thread-design.md](hook-thread-design.md)

## 1. Objective

Take the keyboard from "verified prerelease quality" to a named, versioned first release, then close the known gaps in input fidelity (AltGr, app matching), maintainability (the two god-forms), and data organization (layout folders), and decide the product's next direction (depth vs. breadth) — without regressing the fail-open, deeply tested core.

**Non-goals this cycle:** the dedicated hook thread (C1, trigger-contingent only) and multi-script expansion (Phase 6 records the decision only).

## 2. Working rules (carried over, still binding)

1. One behavior change per focused commit; a regression test with every testable fix.
2. No phase is complete until `verify.bat` is green end to end.
3. Fail-open: any new hook-path behavior must degrade to native passthrough.
4. Layout behavior belongs in layout data, not code; the engine ships generic, data-driven mechanisms.
5. `layout_id` is the compatibility contract: IDs are never renamed; ID canonicalization is the alias map (established pattern).
6. The source-controlled `layouts/` tree is authoritative; per-user seeded copies are reconciled, never blindly deleted.

## 3. Where we are (verified 2026-11-28)

- Deep automated coverage: 31 registered DUnitX units; sandbox install/upgrade/uninstall passed 22/22 checks; physical-PC typing confirmed.
- The UI/UX review's editor P0s are closed per that document (E-01 filter-deletes-mappings via ownership-scoped `LayoutEditor/Utils/LayoutMappingSync.pas`; E-04 discard guard via `ConfirmDiscardChanges` covering New/Open/Import). They are **not yet pinned by named regression tests** — Phase 3 does that.
- The exe version resource still reads `1.0.0.0` in **both** dproj configurations — never bumped; the installer derives `AppVersion` from it (`installer/InnoSetup.iss`).
- `docs/RELEASE.md` documents signing, installer and verify but **has no source-zip step**; the `vittix-indic-keyboard.zip` produced so far was hand-built and shipped agent/tool files (`SOUL.md`, `IDENTITY.md`, `HEARTBEAT.md`, `USER.md`, `AGENTS.md`, `.openclaw/`, `.zcode/`, `.commandcode/`, `.agents/`, `__history/`, `*.identcache`, `*.local`) — even though `.gitignore` covers them.
- `CHANGELOG.md` is a single ~30-entry `Unreleased` block, newest-first.
- `layouts/` (21 files) is split `hindi/` (2) vs. `devnagari/` (7) with overlapping content; `gujarati/` (11) has four Remington variants; `custom/` (1) is the blank template. The `devnagari` folder name is referenced **only in tests** (TestCase paths, resolver tests) — production code and the installer copy the tree wholesale.
- `frmTray.pas` is 1,706 lines; `frmEditorMain.pas` is 2,741 lines with 218 routines.
- **In-flight, uncommitted:** the editor character-helper feature — `LayoutEditor/UI/fraCharacterHelper.pas/.dfm` (Gujarati character palette grid with search/category filters and an unassigned-only view, a composer with halant/append/remove, assignment events), new units `LayoutEditor/Utils/UnicodeCharacterCatalog.pas` (Gujarati-only catalog), `CharacterComposer.pas` (Gujarati halant composition), `CharacterAssignment.pas`, a 572-line test unit `Tests/Tests.LayoutEditor.CharacterHelper.pas`, plus integration edits in `frmEditorMain.pas`, `EditorTheme.pas`, both dpr/dproj files, `Shared/VittixKeyboardView.pas`, and both docs touched.

## 4. Milestone overview

| Phase | Theme | Priority | Effort | Depends on |
|---|---|---:|---:|---|
| P0 | Land the in-flight character helper | P0 | 0.5–1 d | — |
| P1 | Cut the first versioned release (changelog, root tidy, packaging, D0) | P0 | 1–2 d | P0 |
| P2 | AltGr layer (D1) + full-path app matching (D2) | P1 | 3–5 d | P1 |
| P3 | Pin editor P0 fixes + decompose the two god-forms | P1 | 5–8 d | P1 (parallel to P2) |
| P4 | Phonetic engine polish (D3, D4; schema 1.2 items) | P1 | 2–3 d | P2 |
| P5 | Layout data consolidation + InScript verification (D5) | P1 | 2–4 d | P4 |
| P6 | Depth-vs-breadth decision (D6) → next-cycle scope | P2 | 0.5 d | P5 |
| C1–C3 | Contingent: hook thread, CI runner, standard-user/UAC test | P2/P3 | — | triggers |

Sequencing notes: P2 and P3 touch disjoint areas (hook/engine vs. editor) and can interleave across sessions. P2 and P4 both change the layout JSON contract — land **one** coordinated schema `1.2` bump, not two.

## 5. Phase 0 — Land the in-flight character helper

**Why:** the working tree carries a complete editor feature; nothing in this plan should build on a dirty tree, and the review's findings describe the state *including* this work.

Tasks:

- Review the uncommitted diff as a whole (9 modified files, 6 new files per section 3); confirm the composer/catalog/assignment units are editor-only (no runtime-engine coupling).
- Run the verify gate with the new test unit registered in `Tests/VittixIndicTests.dpr`/`.dproj` (32nd unit).
- Confirm the touched docs (`docs/UserGuide_EN.md`, `docs/MANUAL_VERIFICATION.md`) describe the helper accurately, including the current Gujarati-only scope of the catalog (Phase 6 revisits per-script catalogs).
- Commit in focused slices: (1) units + tests, (2) frame + editor integration, (3) docs.

Acceptance:

- Verify gate green; clean tree; feature usable end to end in the editor (manual smoke per `docs/MANUAL_VERIFICATION.md`).

## 6. Phase 1 — Cut the first versioned release

**Why:** the product is verified but has never been versioned; the changelog, the root and the packaging all still carry working-session residue.

### 1.1 Resolve D0 — the version number

The exe version resource has said `1.0.0.0` since the first build, and every distributed prerelease carries that number. The review's suggestion of `0.1.0` is therefore a **numeric downgrade** for anyone upgrading. **Recommendation: cut `1.0.0`.** Alternative: accept `0.1.0` with an explicit note in the release record that the prerelease `1.0.0.0` is superseded (acceptable only while no prerelease has gone beyond your own machines).

### 1.2 Version the changelog

- Convert the `Unreleased` block into a dated `[1.0.0] – 2026-11-xx` section, restructured as Added / Changed / Fixed with **one line per entry**.
- Archive the verbose originals to `docs/history/changelog-unreleased-full.md` so no detail is lost (git history also preserves them).

### 1.3 Root tidy

- `git mv` to `docs/history/`: `PHASE1_…md` through `PHASE6_…md`, `AUDIT_REPORT_2026-08-31.md`, `UI_UX_REVIEW_2026-09-16.md`, `docs/CODEBASE_ANALYSIS.md` (2026-08-31), and the November 2026 project review (check it in as the source document of this plan, e.g. `docs/history/CODEBASE_ANALYSIS_2026-11.md`).
- Audit `tmp/`, `projects/`, `ui-ux-proposal/`, `build/` for tracked files that are not product files; untrack or ignore what is local only. Delete the stale hand-built `vittix-indic-keyboard.zip` from the working tree (it is a regenerable artifact).

### 1.4 Packaging

- Replace the hand-built zip with a **tracked-files-only** recipe in `docs/RELEASE.md`, e.g. `git archive --format=zip -o vittix-indic-keyboard-<version>-src.zip HEAD` — this excludes the agent/tool files **by construction** (they are already gitignored) instead of by remembering an exclude list.
- Verify the produced zip by listing it: no `*.md` beyond product docs, no `__history/`, no `*.identcache`, no `*.local`, no nested zip.

### 1.5 Version bump and release verification

- Set the chosen version in **both** `VerInfo_Keys` configurations of `Keyboard/VittixIndicKeyboard.dproj` (and the editor project); the installer already reads it from the built exe — single source stays intact.
- Tag `v1.0.0`; run the full gate: `verify.bat`, then the sandbox install/upgrade/uninstall procedure of `docs/SANDBOX_INSTALL_TEST_2026-11-22.md`, recording a dated release record in `docs/history/`.

Acceptance:

- CHANGELOG has a versioned section; root contains only product files; the source zip is reproducible from one documented command and contains zero agent files; sandbox upgrade from the last prerelease passes with the user's layouts intact; tag exists.

## 7. Phase 2 — Input fidelity: AltGr and app matching

**Why:** AltGr arrives as Ctrl+Alt and today always passes through, so layouts that put glyphs on the AltGr layer (common in legacy Indic font layouts) simply cannot express them. App matching by file name lets a renamed executable into the allow list.

### 2.1 D1 — AltGr: implement an opt-in per-layout layer (recommended)

Design constraints:

- **Opt-in:** a layout declaring an `altgr` mapping section (schema 1.2) activates layer resolution; layouts without it behave exactly as today.
- **Detection heuristic:** treat Ctrl+Alt as AltGr only when the physical Alt is the **right** Alt (`VK_RMENU`); LeftAlt+Ctrl stays a shortcut and passes through. Windows reports AltGr exactly as Ctrl+Alt — RAlt is the only reliable discriminator; document that genuine Ctrl+RAlt app shortcuts will be intercepted for keys the layout maps, which is why the feature is opt-in.
- **Fail-open:** Ctrl+Alt on a mapped key with no AltGr entry for it → native passthrough.
- Validator: warn on an `altgr` section under a pre-1.2 declared version; editor round-trips the section (same grid pattern as Direct), and the on-screen keyboard renders it on demand.
- Tests: hook-policy branch tests (RAlt vs LAlt vs no opt-in), engine tests for AltGr mappings, validation tests.

*Fallback decision:* if you prefer documenting over implementing, add an explicit Limitations section to README/UserGuide instead — but note this leaves legacy-layout glyphs permanently untypable, which is a layout-engine gap, not a nicety.

### 2.2 D2 — Optional full-path app matching

- Settings: `[General] MatchMode=filename|fullpath`, default `filename` (fully backward compatible); the tray Settings dialog exposes it next to the allowed-apps list.
- Hook: full-path mode compares the resolved foreground exe path case-insensitively.
- Document the security trade-off (filename match is defeated by a renamed executable).
- Tests: ProcessFilter in both modes, settings round-trip.

Acceptance:

- All new behavior opt-in or default-preserving; tests green; UserGuide documents the AltGr heuristic and the matching modes.

## 8. Phase 3 — Editor correctness pinning + form decomposition

**Why:** the review asks the old editor P0s be re-checked, and the two forms (1,706 + 2,741 lines) concentrate untestable logic even though the extraction pattern (LayoutReload, InjectionLatch, LayoutMappingSync) is proven.

Tasks:

1. **Pin the closed P0s with named regression tests** (grep-able, in the spirit of the review's marker discipline): `E-01` a save with an active search filter must preserve every non-matching mapping (already ownership-scoped sync — test it directly against `LayoutMappingSync`); `E-04` New/Open/Import must prompt on a dirty model (`ConfirmDiscardChanges`); sweep the remaining editor P0s (E-02 coalescing, E-03 DPI buttons, E-05 high contrast) and give each a test or a one-line note why it is not unit-testable (visual-only).
2. **Extract undo/redo** (the coalescing history inline in `frmEditorMain.pas`) into `LayoutEditor/Utils/EditorHistory.pas` + tests. Characterization tests first; no behavior change.
3. **Extract context-menu/command handling** into a dispatcher unit + tests.
4. **Continue tray extraction** along the established pattern: whatever remains in `frmTray.pas` that is policy, not UI.

Targets: `frmEditorMain.pas` under ~1,200 lines, `frmTray.pas` under ~1,000, one extraction per commit.

Acceptance:

- The two P0 regression tests exist and stay green; extracted units have dedicated test files; verify gate green; line targets met.

## 9. Phase 4 — Phonetic engine polish

**Why:** three review findings: no Baraha-style repeat-for-long-vowel, an undocumented Backspace-after-absorption behavior, and behavior metadata that is partly executable and partly silently ignored.

Tasks:

1. **D4 — repeat-key long vowel (recommended: implement, data-driven):** in a phonetic layout that declares `inherent_vowel_key`, a second press of that key immediately after the absorbed one emits the long-vowel matra (`ka` → क, `kaa` → का). Strict opt-in via a layout property; tests must cover the cluster interactions (after halant, after a matra where the cluster is already closed, capital variants stay standalone).
2. **D3 — Backspace after inherent-vowel absorption (recommended: keep and document):** after `ka` → क, Backspace deletes the क. This matches what the user sees (the displayed unit *is* the consonant). Pin with a test and document in UserGuide; revisit only on user feedback.
3. **Behavior metadata audit:** enumerate every layout metadata field; classify executable vs. advisory; publish the classification as a UserGuide table. The validator warns when a layout relies on a field the engine ignores (the reph `move_to_cluster_start` tag already got this treatment — extend the same discipline everywhere).

Acceptance:

- Schema 1.2 (AltGr + repeat-key properties, one coordinated bump) accepted by validator/editor/runtime; phonetic tests cover the new paths; UserGuide carries the metadata table.

## 10. Phase 5 — Layout data consolidation

**Why:** `hindi/` vs. `devnagari/` overlap, a misspelled folder name, filename↔ID drift (`shreelipi_0708.json` carries `shree_dev_0708`), unverified InScript claims, and no marking of which file is canonical.

Tasks:

1. **Merge `layouts/hindi/` into `layouts/devnagari/`** (one folder per script; Hindi and future Marathi are both Devanagari-script). Verified during planning: production code has **no** folder-path references — only TestCase attributes and resolver tests, which are updated mechanically; confirm the installer copies the tree by wildcard.
2. **Handle the per-user reconcile consequence** (the real risk): for an existing user, the old `hindi/…json` copy becomes an orphan (kept, logged) while the same layout seeds fresh under `devnagari/` — both load → duplicate-`layout_id` balloon at every startup. Extend the reconcile with a **superseded-orphan rule**: an orphan whose content hash equals a shipped file's hash (i.e., provably still an unmodified seed copy) is archived into `_backup` and then removed; user-modified orphans are never deleted. Tests in `Tests.Shared.LayoutsPathResolver.pas` cover: orphan-rename adoption, superseded-orphan archival, user-modified orphan kept.
3. **D5 — filename↔ID drift: lint, don't rename, this cycle.** Add a validator warning when the file stem does not match its `layout_id`. Renaming shipped files later needs the same superseded-orphan machinery as 5.1 and is deferred with it (no churn mid-cycle).
4. **Mark canonical vs. variant:** add `layouts/INDEX.md` naming each file's role (canonical, variant with a one-line differentiator for the four Gujarati Remingtons, unverified, template); regenerate the README inventory (it is generated from `layouts/**/*.json`).
5. **Verify the InScript-labelled layouts** — `hindi/hindi_inscript.json`, `devnagari/Hindi_InScript_Traditional.json`, and `gujarati/gujarati_inscript.json` — against the official InScript chart (IS 13194). Correct them and mark them verified in INDEX.md, or relabel them as positional-unverified until then. Never call an unverified layout InScript in shipping docs.
6. Document the `custom/` folder's role (the `press_custom_1` blank template) in the UserGuide.

Acceptance:

- One folder per script; tests updated and green; sandbox upgrade shows **no** duplicate-ID balloon for a seeded user (checked in the Phase 1 upgrade procedure, re-run here); README inventory matches disk; INDEX.md exists; InScript files verified or relabelled.

## 11. Phase 6 — Depth vs. breadth (D6)

**Why:** only Devanagari and Gujarati ship under a product named "Indic Keyboard"; Marathi rides Devanagari with no dedicated layouts.

**Recommendation: depth first.**

- **Marathi:** a Marathi layout set on the existing Devanagari engine — Marathi InScript differences, a Marathi Remington, and a Marathi phonetic. Largest Devanagari population after Hindi, and it reuses everything already built.
- **Gujarati phonetic completeness:** close the remaining conjunct/vowel gaps surfaced while testing the character helper.

Breadth (Bengali, Tamil, Telugu, …) becomes the next cycle's content, one script at a time, each shipping at least one phonetic and one typewriter layout. Prerequisite for breadth: the in-flight `UnicodeCharacterCatalog` is Gujarati-only — a per-script catalog design is needed first (fold this into the next plan).

Task: record D6 in this plan's decision log with the chosen scope list for the next cycle; spin the next plan from it.

## 12. Contingent workstreams (start on trigger, not before)

| ID | Item | Trigger | Notes |
|---|---|---|---|
| C1 | Dedicated hook thread (stage b) | A user reports typing stalls, **or** watchdog instrumentation shows restarts exceeding threshold in real use | First step is cheap **instrumentation**, not the refactor: count watchdog restarts per session and log callback duration. The design and rollout (incl. step #0, post the click-reset as a command) already exist in `docs/hook-thread-design.md`. Effort L when triggered. |
| C2 | CI | You designate a Windows machine with the licensed Delphi toolchain | Self-hosted runner calling `verify.bat` on push, plus a scheduled full sandbox install test. Effort S–M to set up. |
| C3 | Standard-user / UAC scenario | Any release cycle | The one sandbox run under a standard account failed to launch; the elevated-start scheduled task (`docs/ELEVATED_APPS.md`) may already fix it — retest, and add the scenario to `docs/MANUAL_VERIFICATION.md`. Effort S. |

## 13. Decision log

| ID | Decision | Recommendation | Needed by |
|---|---|---|---|
| D0 | First release version | `1.0.0` (prereleases already report `1.0.0.0`; `0.1.0` is a numeric downgrade) | Phase 1 changelog cut |
| D1 | AltGr | Implement opt-in per-layout layer (schema 1.2, RAlt heuristic); document as limitation only as a fallback | Phase 2 start |
| D2 | Allowed-app matching | Add optional full-path mode, default stays filename | Phase 2 |
| D3 | Backspace after inherent-vowel absorption | Keep current behavior (deletes the consonant glyph); document and pin with a test | Phase 4 |
| D4 | Repeat-key long vowel | Implement, layout-data-driven, strict opt-in | Phase 4 |
| D5 | Filename↔`layout_id` drift | Validator lint only this cycle; renames deferred with the superseded-orphan machinery | Phase 5 |
| D6 | Depth vs. breadth | Depth first (Marathi + Gujarati phonetic completeness); breadth next cycle with per-script catalogs | End of Phase 5 |

## 14. Risks

- **AltGr heuristic:** genuine Ctrl+RAlt app shortcuts get intercepted for keys an opted-in layout maps. Mitigation: per-layout opt-in and native passthrough on unmapped keys.
- **Folder merge duplicates:** without the superseded-orphan rule every upgrading user sees duplicate-ID warnings. Mitigation: rule 5.2 with tests, verified in the sandbox upgrade run.
- **Decomposition regressions:** characterization tests before each extraction; one extraction per commit; verify gate after each.
- **Changelog trimming loses detail:** verbose originals archived to `docs/history/` (and in git history).
- **Schema churn:** two schema changes (AltGr, repeat-key) land as one `1.2` bump to avoid a mid-cycle double migration.

## 15. When this plan is done

Every phase's acceptance criteria are met, `verify.bat` is green, a versioned release is tagged and packaged cleanly, the layout tree is consolidated and honestly labelled, and the next cycle's scope (per D6) is written down. Archive this plan to `docs/history/` dated, and write Cycle 3 from D6's outcome.
