# WP5-F3 status: fixes of the QA-3 real-input pass (round 5)

Branch `wt-f3` (worktree `/Users/eric/Github/IDEIL-wt-f3`), cut from main `46b955f`. Input:
`docs/qa/round6/FINDINGS-3.md`, the `QA8-3xx` rows of `docs/qa/BUGS.md` (each fixed row says
`fixed (F-3 <commit>, <test>)`). Stub checks: `LeanTests/F3Round5.lean` (library `F3R5Tests`, run by
`ideil-gui-test`). Order: QA8-301 → 309 → 302 → 311 → P3s → P4s → visual list; each fix committed with
this file updated, so an interrupted run resumes from the table below.

## Findings

| ID | P | Fix | Commit | Test |
|---|---|---|---|---|
| QA8-301 | P1 | `Setup.lakePackageDirName`: a manifest name is parsed as a `Name` and printed unescaped (`«verso-slides»` → `verso-slides`, Lake's `packagesDir / name.toString (escape := false)`); `manifestEntryDirs`: an entry's own `dir` first (path packages and any entry carrying one), `packagesDir` override, `subDir`. `missingDeps` is now safe: a package is missing only when none of its candidates exists (Lake's directory or the name as written); an unreadable manifest or an entry without name / `dir` never blocks the engine | (this commit) | `F3Round5` "QA8-301 …" (9 checks, the manifests of `/tmp/rok5` / `/tmp/noper5` as `tests/fixtures/manifests/*.json`); `tests/engine/run.sh` "rok" (guarded: an APFS clone of `/tmp/rok5`, supervised `--diags` on `RokickiConstant/Defs.lean` = zero diagnostics, a scratch file with `norm_num` gets its line-4 error and no import error); nestedpkg checks unchanged |

## Real-project journey (QA8-301)

Pending (GUI on `/tmp/f3-rok`, `/tmp/f3-noper`).
