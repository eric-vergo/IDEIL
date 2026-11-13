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
| 0 | `0fc761d4` | worktree, status file |
| 1 | `f741d86d` | `Ideil/Project/Ilean.lean` (reader), `Ideil/Project/IleanRefs.lean` (rows), `NavAnswer.references` carries `UIProjectRefs`, `RunNav` message, `Poll` waits while checking |
| 2 | `c72d0f5a` | `LeanTests/FindReferences.lean` (in `ideil-gui-test`), `refs` / `refcount` probes, stale mark in the pixel list |
| 3 | `a96dce56` | guide, architecture chapter, decision file, BUGS QA10-EN801/802, FEATURES, PURITY, API pages, `scripts/ilean-refs.py`, `docs/qa/round8/references/` |
| 4 | (next) | style fixes; GUI runs on `/tmp/pnt7-en8` |

## Evidence so far

- `ideil-gui-test`: every `FindReferences` check passes; with the wait gate disabled (`checking := … && false`)
  the four "references while checking" checks fail ("No references found"), so the stub test fails on the
  parent's behaviour.
- Timing of the `.ilean` part on `/tmp/pnt7-en8` (load average 60–80, other agents' builds): 74–127 ms for
  project declarations (`RectangleBorder` 38 rows, `HolomorphicOn` 59, `Complex.weierstrassFactor` 167);
  listing the 9,259 package modules took 20–25 s at that load (cached after the first listing).

## Not done yet

- GUI runs of `docs/qa/round8/references/run.sh` (in progress), `qa.sh --quick`, merge of main.
