---
name: release-version
description: Bump the widgets to a new version and prepare the release pull request (Windows, macOS and GNOME versions, CHANGELOG section, packaging check). Use when asked to release, cut or bump a version of the AI usage widgets.
---

# Release a new version

The version lives in 4 places that must match; `tools/package.ps1` and the **Release** workflow fail when they don't.

1. Pick the version `<x.y.z>`: the next minor for an `**Added**` or `**Changed**` entry under `## Unreleased` in
   `CHANGELOG.md`, the next patch for fixes only.
2. Change it in each place:
   - `$script:Version` in `claude-usage-widget/claude-usage-widget.ps1`
   - `let appVersion` in `macos/Sources/Core.swift`
   - `"version-name"` in `linux/gnome-extension/aiusage@solarity-ai/metadata.json`
   - `CHANGELOG.md`: turn the lines under `## Unreleased` into a new section `## <x.y.z> (<yyyy-mm-dd>)` and leave an
     empty `## Unreleased` above it.
3. Regenerate the Codex and Antigravity copies (they carry the version too):
   `powershell -NoProfile -ExecutionPolicy Bypass -File tools/sync.ps1`
4. Check the version and packaging: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/package.ps1`
   (exit 0; it builds `dist/`, which is ignored by git).
5. Run `powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify.ps1` (4 to 6 min, background it).
6. Ship as `AGENTS.md` says: an issue, a branch `feat/<issue>-release-<x.y.z>`, the commit
   `feat: release <x.y.z> (#<issue>)`, a pull request with `Fixes #<issue>`, squash merge once CI is green. The release
   commit touches exactly 6 files: the 3 above, `CHANGELOG.md` and the 2 regenerated widget files.
7. Publish: push the tag `v<x.y.z>` on the merge commit. `.claude/settings.json` denies `git push origin v*` to
   agents, so the tag push is the owner's step unless they run it; the **Release** workflow then tests, packages and
   publishes the GitHub release.
