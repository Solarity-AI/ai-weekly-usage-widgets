---
name: release-version
description: Bump the Pantheon widget to a new version and prepare the release pull request (widget version, CHANGELOG section, packaging check). Use when asked to release, cut or bump a version of the Pantheon usage widget.
---

# Release a new version

The version lives in 2 places that must match; `tools/package.ps1` and the **Release** workflow fail when they don't.

1. Pick the version `<x.y.z>`: the next minor for an `**Added**` or `**Changed**` entry under `## Unreleased` in
   `CHANGELOG.md`, the next patch for fixes only.
2. Change it in each place:
   - `$script:Version` in `pantheon-widget/pantheon-widget.ps1`
   - `CHANGELOG.md`: turn the lines under `## Unreleased` into a new section `## <x.y.z> (<yyyy-mm-dd>)` and leave an
     empty `## Unreleased` above it.
3. Check the version and packaging: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/package.ps1`
   (exit 0; it builds `dist/`, which is ignored by git).
4. Run `powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify.ps1` (4 to 6 min, background it).
5. Ship as `AGENTS.md` says: an issue, a branch `feat/<issue>-release-<x.y.z>`, the commit
   `feat: release <x.y.z> (#<issue>)`, a pull request with `Fixes #<issue>`, squash merge once CI is green. The release
   commit touches exactly 2 files: `pantheon-widget/pantheon-widget.ps1` and `CHANGELOG.md`.
6. Publish: the merge does it. A push to `main` whose newest numbered `CHANGELOG.md` heading has no release yet starts
   the **Release** workflow, which tests, packages and publishes the GitHub release; no tag push is needed (a
   `v<x.y.z>` tag push still works, but `.claude/settings.json` denies `git push origin v*` to agents).
