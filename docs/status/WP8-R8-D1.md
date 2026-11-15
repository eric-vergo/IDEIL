# R8-D0 and R8-D1: fork inventory, sync and pull requests (round 8)

Seat O2, after R8-E1. The inventory is `docs/research/round8/FORK-INVENTORY.md`. Every pull request is inside
the owner's forks (`gh pr create --repo eric-vergo/<fork>`, the target printed with `gh repo view` first); nothing
was pushed to an `upstream` remote and nothing was opened, commented on or touched on the upstream projects. No
pull request was merged. IDEiL's pins and the forks' `sbs` branches did not move.

## Pull requests

| Fork | Pull request | Base ← head | State | Tested |
|---|---|---|---|---|
| subverso | https://github.com/eric-vergo/subverso/pull/1 | `main` ← `sbs-main` (`db99b46`) | open, mergeable, not merged | Lean `v4.36.0-rc2`: `lake build`, `lake build subverso-internal-tests subverso-tests`, `lake exe subverso-internal-tests` (exit 0). The full test driver was not run: it needs every toolchain of `demo-toolchains` (one is not installed; no download) |
| verso-blueprint | https://github.com/eric-vergo/verso-blueprint/pull/1 | `v4.35.0` ← `sbs` (`0d3ba8fd`) | open, mergeable, not merged | Lean `v4.35.0`, fresh worktree of `sbs`: `lake build`, then `lake test` and `lake build vbp` pass; three of the four integration checks pass (`check_source_schema.py` needs the `jsonschema` Python package, not installed); browser tests not run |
| verso | none | (`main` ← `sbs-main`, prepared locally) | **held**: see the hand-back to the overseer | Lean `v4.36.0-rc2`: `lake build` of `sbs-main` (`f37e8787`, 1,239 jobs) and `lake test` (860 passed, 0 failed, 0 errors, among them the 24 hover tests) pass; browser tests not run |

## What was done per fork

- **subverso.** The fork's `main` was fast-forwarded to upstream `main` (`c3bb7ec` → `f9c40d4`, 14 commits) and
  pushed to `origin`. `sbs-main` = that `main` with `sbs` merged in; the three places where both sides added
  lines (imports of `src/SubVerso.lean` and `InternalTests.lean`, test cases at the ends of `InternalTests.lean`
  and `Tests.lean`) keep both sides. Pushed to `origin` as `sbs-main`; `sbs` unchanged.
- **verso-blueprint.** Trunk `v4.35.0`, chosen on this evidence: it is upstream's default branch and the fork's,
  upstream keeps one branch per Lean release and has none newer, and the fork's `v4.35.0` equals upstream's (0
  apart), so no sync was needed and nothing was pushed. `sbs` contains it, is 139 commits ahead and merges into
  it without a conflict, so the pull request's head is `sbs` itself.
- **verso.** The fork's `main` is 1 commit behind upstream `main` (both on Lean `v4.36.0-rc2`); it was **not**
  synced, because the pull request is held. `sbs-main` exists only locally (a worktree of the fork's clone at
  `/tmp/r8-e1-verso`): upstream `main` with `sbs` merged. Two files conflicted, both because upstream rewrote
  the HTML templates (the `html%{…}` syntax) and added a heading type that gives a page's title its id: the
  page-title hunks take upstream's version (its heading already carries the id that `sbs`'s page-tag change
  added), and the dark theme's additions (the preload script, the toggle script, the theme control) are ported
  to the new syntax; the CDN script tag for the Markdown renderer stays removed, as on `sbs`. Committed locally
  as `f37e8787` on the clone's branch `sbs-main` (the `/tmp` worktree removed afterwards); not pushed, no pull
  request.

## Not done, or not verified

- The verso pull request (held), its sync of `main`, and pushing `sbs-main`.
- subverso's full test driver; verso-blueprint's schema check and browser tests; verso's browser tests.
- On this machine `lake test` in a fresh verso-blueprint checkout, without a `lake build` first, failed with
  missing `.olean` files of the library (about 90 of 158) while the test modules were built; after `lake build`,
  `lake test` passed with every file present. The cause was not traced (stated in the pull request).

## Defaults taken

- subverso's pull request uses the copy `sbs-main` rather than `sbs` as its head, because `sbs` conflicts with the
  synced `main`; `sbs` stays the branch IDEiL pins.
- Pull-request texts describe the change and how it was tested, mention a downstream project only as "a
  downstream project", and say "not to be merged before review".

## Open questions for the owner

1. The verso pull request: see the overseer's report (held on the rule about matters the owner holds back).
