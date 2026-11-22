# Sandbox installation verification — 2026-11-22

Result: **22/22 guest-administrator smoke checks passed**. This is partial
release verification, not a completed hardware or standard-user sign-off.

## Tested artifact and environment

- Candidate commit: `c1cc570f7e84905da8b1ed065733da8ab45418ed`.
- Installer SHA-256: `02554C9F498D80236CA5B9FB23C5A1F6C2F07326828D6EF41B7D5EC55A6360D4`.
- Windows Sandbox guest: Windows x64 build 26100; PowerShell 5.1.
- Installer: Inno Setup 7.1.1, unattended installation into
  `C:\Program Files\Vittix Indic Keyboard`.
- Guest networking disabled. Only dedicated test input/output folders mapped.
- Applications exercised as guest `ContainerAdministrator`, not a standard user.

## Passed checks

- Fresh installation returned zero and installed keyboard, editor, all 21
  layout files, the English guide, and license.
- Keyboard and editor processes remained running after launch.
- Configuring the per-profile layouts location seeded all 21 layouts; the
  separate `.seed.json` manifest was excluded from the file count.
- Installing the same version over the existing installation returned zero.
  A modified layout's SHA-256 and a settings marker survived installation and
  subsequent application launches.
- Uninstall returned zero and removed both executable files. The uninstall
  log reported complete removal with no restart required.
- Uninstall removed the matching Run entry from the loaded guest profile and
  the elevated logon task named `Vittix Indic Keyboard`.
- An unrelated Run entry remained intact.
- User layout edits and settings survived uninstall.
- Reinstall returned zero; both applications launched again, and the edited
  layout and settings marker remained intact.

Startup entries were deliberately created as fixtures. The elevated fixture
used the real interactive `WDAGUtilityAccount` principal and highest run level;
this validates uninstall cleanup, not the application's startup-settings UI or
actual startup at logon. Settings/layout changes were file-based fixtures.
Application liveness checks do not establish visual correctness or typing.

## Outstanding checks

Subsequent physical-PC follow-up: the user reported installation and typing
working on another PC and confirmed settings/layout persistence after restart,
Windows startup, elevated-app typing, and uninstall cleanup. See
`MANUAL_VERIFICATION.md` for the scope and remaining unconfirmed scenarios.
The list below describes the limits of the Sandbox run itself.

- Standard-user permissions: a disposable local account was created, but its
  direct process launch failed with `0xC0000142` before executing the test
  script. A limited scheduled task did not execute the test. Neither attempt
  provides evidence about application behavior under a standard account.
- Interactive UAC approval/cancellation and normal/elevated startup at logon.
- Older-version upgrade: not applicable for this first prerelease; the user
  confirmed there is no previous production version to support. Same-version
  overinstall passed.
- Cleanup of other loaded users and unloaded user profiles. The installer only
  examines loaded user hives; unloaded-profile cleanup remains a limitation.
- Graceful settings editing/saving through the UI and physical typing checks
  in `MANUAL_VERIFICATION.md`, including sleep/resume and USB reconnect.

## Local evidence

Untracked evidence is retained under `tmp/sandbox-install/output/`:
`smoke-results.json`, `smoke-status.txt` (`COMPLETE`), `smoke-install.log`,
`smoke-overinstall.log`, `smoke-uninstall.log`, and `smoke-reinstall.log`.
The completed runner is `tmp/sandbox-install/input/smoke-tests.ps1`.

Earlier `error.txt`, `smoke-error.txt`, and `status.txt` files describe aborted
harness attempts; they are not the final smoke result. The final result is
the 22 passing entries in `smoke-results.json` and `smoke-status.txt`.
