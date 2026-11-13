# WP7-EN8 status: Find All References, never "none" while checking, project-wide from `.ilean`

Branch `wt-en8` (worktree `/Users/eric/Github/IDEIL-wt-en8`), cut from `e5c2be6d`. Model: Opus.
Spec: `docs/PLAN-7.md` §3.3 EN8 (SCALE-PNT-4).

## Plan

1. `Ideil/Project/Ilean.lean` (new): the `.ilean` reader (Lean's own `Lean.Server.Ilean` format), the
   module list of a workspace and its packages, a byte prefilter, uses of an identifier, unbuilt modules.
2. Project-wide rows: the bridge's references request resolves the identifier through the definition's
   module `.ilean` and merges the uses in every other built module (rows grouped by file, stale marked).
3. Waiting: the bridge starts a references request only once the file is checked, with the message
   "Finding references when the file is checked…".
4. Tests: a stub test with a slow fake engine (fails on the parent), reader tests on generated `.ilean`
   files, a counting script and a GUI script on a copy of `/tmp/pnt7`.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree, status file |
