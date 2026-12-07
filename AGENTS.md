# AI Weekly Usage Widgets, by Solarity AI™

Built and maintained by Solarity AI LLC (https://solarityai.com). © 2026 Solarity AI LLC. Free to use under the [Solarity AI Use License](LICENSE).

## Rules for AI agents

Verify: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify.ps1` (what CI runs: `tests/run-tests.ps1`,
then the PSScriptAnalyzer gate `tools/lint.ps1`, then `sh tools/privacy-check.sh` (no tokens or user folders in tracked files; set `AIW_PRIVATE_WORDS="a|b"` to also scan for private names); prints 1 final PASS or FAIL line). It takes 4 to 6 minutes: give
the shell call a 10-minute timeout or run it in the background.

AI usage taskbar widgets: Windows taskbar pills that show Claude, Codex and Antigravity plan usage (PowerShell 5.1 + WPF), plus a
macOS menu-bar app in `macos/` (Swift) and a GNOME top-bar extension in `linux/` (GJS).

## Commands

Run them from the repo root exactly as written: forward slashes work in Git Bash and in PowerShell (in Git Bash,
`tools\verify.ps1` loses its backslash and fails).

- `powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify.ps1`: the verify command above. Lint needs
  `Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope CurrentUser` once; without it lint is skipped with a
  warning locally (never in CI).
- `powershell -NoProfile -ExecutionPolicy Bypass -File tests/run-tests.ps1 -Suite Claude` (or `-Suite Codex`, `-Suite Antigravity`;
  no `-Suite` runs all 3): `tools/sync.ps1 -Check`, link checks, the version and packaging check, the release updater
  test, then the simulated test
  suites (fake sign-ins and CLIs, a fake local Antigravity server, no network). An installed, running widget can stay
  open: the tests use their own app name, mutex and `LOCALAPPDATA`, so never stop or uninstall the user's widget.
- `powershell -NoProfile -ExecutionPolicy Bypass -File tools/sync.ps1`: regenerates the Codex and Antigravity copies
  from the Claude files and checks every script parses and has a BOM; add `-Check` to change nothing and only report.
- `powershell -NoProfile -ExecutionPolicy Bypass -File tools/lint.ps1`: the PSScriptAnalyzer gate alone.
- `powershell -NoProfile -ExecutionPolicy Bypass -File tools/package.ps1`: builds the release zips and checksums in
  `dist/` and checks the version against `CHANGELOG.md`.
- `sh tools/privacy-check.sh`: the privacy check alone (no tokens or user folders in tracked files).
- `powershell -NoProfile -ExecutionPolicy Bypass -File tests/widget-release-update-test.ps1 -Script shared/widget-release-update.ps1`:
  the release updater test alone (a fake release on disk, no network, no Task Scheduler change).
- See it: `powershell -NoProfile -STA -ExecutionPolicy Bypass -File claude-usage-widget/claude-usage-widget.ps1 --render <folder>`
  writes PNGs of the pill and the card for fixture readings in both themes, plus `render.txt` and `card-sizes.txt`
  (any clipped card says `CLIPPED`); nothing is drawn on screen or written to the installed widget's folder. Add
  `--monitor 2560x1440 --work-area 2560x1352 --scales 100,150` for a large screen. Open the PNGs to check a visual change.
- macOS (on a Mac): `./macos/build.sh`, `./macos/test.sh` (CI: the **macOS app** workflow).
- GNOME (needs Docker, about 3 min): `sh linux/tests/run-docker.sh` runs `linux/tests/run.js`, `legacy-test.js` and
  `install-test.sh` on Debian trixie (libsoup 3) and Ubuntu 22.04 (libsoup 2.4); renders land in `linux/tests/out/`.

## Which check

There is no single-test command; the smallest check per change (times measured on a Windows laptop; run each script
with the `powershell -NoProfile -ExecutionPolicy Bypass -File` prefix above):

- Any `.ps1` edit: `tools/sync.ps1 -Check` (3 s): parse errors, BOM, Codex and Antigravity copies up to date.
- `shared/widget-release-update.ps1`: `tools/sync.ps1`, then `tests/widget-release-update-test.ps1 -Script shared/widget-release-update.ps1`.
- `claude-usage-widget/` or `shared/WidgetStrip.cs`: `tools/sync.ps1`, then `tests/run-tests.ps1 -Suite Claude` (4 min).
- `codex-usage-widget/codex-usage.ps1`: `tests/run-tests.ps1 -Suite Codex` (1.5 min).
- `antigravity-usage-widget/antigravity-usage.ps1`: `tests/run-tests.ps1 -Suite Antigravity` (40 s).
- Before the pull request: `tools/verify.ps1` (4 to 6 min; lint alone is 0.5 to 1 min).

## Layout and rules

- Where things live in `claude-usage-widget/claude-usage-widget.ps1` (about 4,300 lines): it is split by banner lines
  `# ---------------------------------------------------------------- <section>`; list them with
  `git grep -n "^# ------" claude-usage-widget/claude-usage-widget.ps1`. Sections, in order: test modes, single
  instance / STA, constants (thresholds, colors), pure helpers (tested in isolation), logging / settings / history /
  alerts, Win32 / WPF setup, UI construction, placement, pills, data refresh, rendering, hover card, menu actions,
  test modes `--render` and `--probe`, main. Search and edit only the Claude copy: the Codex and Antigravity widget
  files are generated from it by `tools/sync.ps1`.
- Folders: `claude-usage-widget/`, `codex-usage-widget/`, `antigravity-usage-widget/` (Windows widgets and installers),
  `shared/` (files shared with the other Solarity widget repos), `tests/`, `tools/` (sync, lint, package, verify,
  privacy), `macos/`, `linux/`, `site/` (the website), `docs/` (screenshots and the docs index), `DESIGN.md` (colors
  and card rules).
- `claude-usage-widget/` is the source; its tests are `tests/test-claude.ps1`. In `codex-usage-widget/` and
  `antigravity-usage-widget/` everything except the collector (`codex-usage.ps1`, `antigravity-usage.ps1`) is
  generated by `tools/sync.ps1` (tests: `tests/test-codex.ps1`, `tests/test-antigravity.ps1`): never hand-edit it; edit
  the Claude file and run `tools/sync.ps1`. Each generated widget's product block (name, accent, URLs) is its `Block` text in the
  `$products` list of `tools/sync.ps1`.
- `shared/WidgetStrip.cs` is embedded in `claude-usage-widget.ps1` between `# >>> WidgetStrip.cs` and
  `# <<< WidgetStrip.cs` by `tools/sync.ps1`: edit the `.cs` file, never that block. It is the same file as in
  the other Solarity taskbar widgets; change all copies together.
- `shared/widget-release-update.ps1` is the daily release updater, the same file in every Solarity widget repo:
  `tools/sync.ps1` copies it byte for byte into each widget folder, `install.ps1` runs its `-Register` after a good
  install and `uninstall.ps1` its `-Unregister`. Its test is `tests/widget-release-update-test.ps1` (run by
  `tests/run-tests.ps1`). Both stay pure ASCII without a BOM; change them in every repo together.
- Tests: each is `Check '<name>' (<condition>) '<detail>'`. Collector tests run `claude-usage.ps1` as a process
  against a fake sign-in folder. Widget functions are loaded by name from the widget's syntax tree: add a new
  function's name to the `$want` list in `tests/test-claude.ps1` before calling it there. A `-TestNowUnix` that
  must land after a reading an earlier run saved takes a fresh clock (`[DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + N`),
  never a `$nowU` set many runs before: on a loaded machine it can sit inside the 60 s cache and the check flakes.
- Scripts stay compatible with Windows PowerShell 5.1 and are saved as UTF-8 with BOM (`.editorconfig`,
  `.gitattributes`); `sync.ps1 -Check` fails otherwise.
- A version bump changes `$script:Version` in `claude-usage-widget/claude-usage-widget.ps1`, `appVersion` in
  `macos/Sources/Core.swift`, `version-name` in `linux/gnome-extension/aiusage@solarity-ai/metadata.json` (its test
  checks it against `CHANGELOG.md`) and a new top section in `CHANGELOG.md` together, then `tools/sync.ps1` carries it
  into the Codex and Antigravity copies. The `release-version` project skill (`.claude/skills/release-version/`) lists
  every step.
- Each user-visible change adds 1 line under `## Unreleased` in `CHANGELOG.md`, in the form
  `**Fixed (Windows):** …` (or `Added`, `Changed`; `macOS`, `Linux`).
- Never paste tokens, `.credentials.json` or `auth.json`.

## Shipping

- 1 issue per piece of work, then a branch `feat/<issue>-<slug>` or `fix/<issue>-<slug>`.
- Commit subjects `feat: … (#<issue>)` or `fix: … (#<issue>)`; the pull request body says `Fixes #<issue>`.
- Squash merge once CI is green. Releases: push a `v<version>` tag on the merge commit; the **Release** workflow publishes.
