# WP7-FX-TR2b status: trust and the file-system walks (review RV-TR2's findings outside recovery)

Branch `wt-fx-tr2b` in `../IDEIL-wt-fx-tr2b`, from `5557c9f1`. Model: Opus. Preconditions TR6, TR9, FX8,
BP4: merged (`/tmp/ideil-merged/`). Record: `/tmp/ideil-review/RV-TR2-*`.

## Plan

1. A5: `BlueprintCache.statsInputs` through the workspace scan's rules (one shared walker), the
   blueprint build's fingerprint off the UI loop; one place for every tree walk of the product and a
   static check (`scripts/walk-check.py`) with an allow-list and reasons; every walk listed.
2. A6: never list or write a file whose real path is under the root's `.git`.
3. A1: `c/ideil_gui_cocoa.m` never asks elan in the document's folder (lines removed only); a
   launch test with a stub `lean` under a scratch `ELAN_HOME`; the site added to TR6's list.
4. A7/B6: `IDEIL_WORKER_EXE`, `IDEIL_GUI_BIN`, `IDEIL_BLUEPRINT_GENERATOR`, `IDEIL_TRUST` read
   through `Ideil.Rt.TestHooks` (test build only); product check names; SECURITY S-12 text.
5. Minor: A8 trust line format, A9 git subject by physical parents, A10 descriptor-based removal,
   A11/B8 terminal title, B9 shared path helpers, B10 trust docstrings and the fail-open default.
6. A4 note: one sentence in the trust prompt that the trust covers the folders below.
7. Light gate; main merged; status and Docs to write.

## Steps

- [x] 1. A5 and the walker: reproduced (statsInputs listed `out/Secret.lean` and `self/...` to the
      link limit; `a -> .`, `b -> .` never ended). `Tree.walkWith` is the one walk; statsInputs,
      pageHashes, BlueprintAnchors.pages, Ilean.walk/walkLean, DefaultTarget.modulesBelow and
      walkCapped go through it; the blueprint build's start runs on its own thread
      (`bpStarting`, reported as building). `scripts/walk-check.py` (qa stage `walk`) names every
      listing site. Tests: `LeanTests/TreeWalks.lean` (`IDEIL_WALKS_ONLY=1`).
- [x] 2. A6: reproduced (`x/HEAD` listed, `.git/HEAD` became `ref: refs/heads/otherother`).
      `walkEntry` skips a link into `.git`; `replaceOnDisk` refuses such real paths; proofs updated.
- [x] 3. A1: reproduced with `t1b.sh launch-elan` on the unfixed binary (stub `lean` ran in the
      folder with `--print-prefix`); fixed by removing lines; SECURITY S-16.
- [x] 4. A7/B6: four hooks; product-check 23 names; engine suite's missing-worker check without
      the variable; SECURITY S-12 corrected; S-17 for A6.
- [ ] 5. Minor findings
- [ ] 6. A4 sentence
- [ ] 7. Gate, merge

## Docs to write

(filled in as the steps land)
