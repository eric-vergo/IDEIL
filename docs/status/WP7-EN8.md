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
| 4 | `0ce95337` | style fixes |
| 5 | `58336481` | the bridge keeps a waiting references request (`Local.refsWaiting`): the GUI run showed the outline's and code actions' automatic requests taking `navReq?` meanwhile; `State.refsReqId` |
| 6 | `3cf1fdea` | Go to Definition answers nothing on a declaration's own name: the declaration is found among the in-file references |
| 7 | (this commit) | GUI evidence `docs/qa/round8/references/` |

## Evidence

- `ideil-gui-test`: every `FindReferences` check passes; with the wait gate disabled the four "references while
  checking" checks fail ("No references found"): the stub test fails on the parent's behaviour.
- `docs/qa/round8/references/run.sh` on `/tmp/pnt7-en8`: RectangleBorder 38/38 rows in 4 files,
  Complex.weierstrassFactor 167/167 in 13, HolomorphicOn 59/59 in 5, each requested while the file was being
  checked (the wait message shown, then the full list); 0 missing, 0 extra against `scripts/ilean-refs.py`.
- `.ilean` part: 74–127 ms for these declarations (load 60–80).

## Gate

- `61c58e6b`: runtime IO through `Ideil.Rt.IO.readBytes` and `ConfigDir.canonical` (the purity gate).
- Landing round 1: main `6718e57a` merged (`5ebcbaa3`; conflicts in `BUGS.md`, `lakefile.lean` and the import
  block of `manual/Manual/Architecture/Project.lean`, both sides kept in each), then main `4d93b368` (no
  conflicts); generated files regenerated. `--wfail` build and test executables pass; `ideil-gui-test` 3451
  passed, 0 failed (every `FindReferences` check); `ideil-engine-test` alone 363 passed. `qa.sh --quick` (load
  about 40): every stage ok except `engine-unit` (cut by its time limit under load; passes alone) and `fuzz`
  (`web-location`: shown "/Ð%2F" for the site path "/%c3%90%2F", deterministic with seed 7; this branch changes
  no web code, so the failure comes from main).
- `4d502eba`: main `9bc7c18c` merged (conflicts only in the ledgers: both sides kept; `NonLean.lean` and the API
  pages regenerated).
- `qa.sh --quick` on the merged tree (load 50–140): every stage ok except `engine-unit` and `pty`, both cut by
  their stage time limits (124) under load; `engine-unit` alone: 354 passed, 0 failed; `pty` alone: see the
  hand-back.

## Not run

`bash scripts/accept.sh` (the round's batch runs it), the pty stress test (`--quick` skips it), timing on a quiet
machine (the `.ilean` numbers are at load 60–80).
