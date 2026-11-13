# WP7-FX4 status: the dependency graph's node view, Lean from the toolbar, on the shared sites

Worktree `../IDEIL-wt-fx4`, branch `wt-fx4` (from `bc9cb051`). Test copies `/tmp/rok5-fx4`,
`/tmp/noper5-fx4` (APFS clones of the shared projects, made at the start).

## Steps

1. Read the brief, AGENT-RULES, HANDOFF, BP13's status. Precondition: BP13 is in
   `/tmp/ideil-merged/`. Worktree set up (the two links, the cloned `.lake` and `manual/.lake`).
2. Reproduced. `t1b.sh nodeview` on the copies: the first run of each passed, the next four runs
   of both failed (`expect failed (step 33, 30000 ms): file ~ Chi4.lean; got: web:1`, Noperthedron:
   `file ~ InteriorNonempty.lean`). Step 33 is not the node view's `lean:` link (that step passes
   in every run, the file opens at the declaration) but the toolbar's **Lean** pressed afterwards
   on the `#node=` URL; IDEiL answers "No Lean declaration on this page".
3. Cause (traced with `IDEIL_BLUEPRINT_TRACE`, `IDEIL_FAKE_LAKE_LOG` and the declarations read from
   the flow's copy): the flow copies the project with `rsync -a` (times kept) and runs it with
   the fake toolchain. In both shared projects `lake-manifest.json` is newer than the built site
   (Rokicki 07:08:20 against the site's 07:05:36, Noperthedron 07:09:01 against 07:07:12: BP13's
   pin move wrote the manifest after the site was built). IDEiL's freshness check then has no
   record and an input newer than the site → `stale [all] (no record of the last build)`, and
   Blueprint: Open rebuilds in the background as it should; the fake `lake exe vbp build` writes
   `{"built": …}` over `-verso-data/blueprint-manifest.json`, and the toolbar's Lean on a graph
   node reads the node's declarations from that manifest (`BlueprintAnchors.pageDecls` →
   `BlueprintManifest.graphNodeDecls`), so it finds none. Not a product regression: no code of
   main changed; a copy whose stamp is restored keeps working. The one pass per copy is a race
   (the page's declarations read before the fake build ended); not traced further.
4. Fix in the flows' preparation (`docs/decisions/WP7-FX4-site-copy.md`): `tests/gui/site-copy.sh`
   copies the project (`rsync -a`, no `.lake`, no `.git`), touches the site's stamp so the check
   adopts the site ("fresh (adopted)", no build), and writes `<dir>/trust` naming the copy by its
   real path; the `nodeview` and `stats` flows use it and pass `IDEIL_TRUST` explicitly; the
   nodeview template asserts `expect 20000 freshness ~ fresh` after Blueprint: Open. Blueprint
   trace on a copy: `check fresh (adopted)`, no `lake` run.
5. Quick-gate test `LeanTests/WebJumpTrust.lean` (in `ideil-gui-test`, stage `gui-test`; 68 ms):
   through the stub shell with workspace trust on, a trusted folder (Blueprint: Open serves and
   shows the site; `lean:decl/`, `lean:source/` and the toolbar's Lean on `#node=` open the file at
   the declaration's line) and a restricted one (Open serves nothing and opens the prompt; after
   Stay restricted the same links from another page open the file at its line, `lean:scratch/`
   fills the Scratchpad); the flows' copy of a project whose `lake-manifest.json` is newer than its
   site: the original is stale, the copy fresh (adopted) with its node declarations and its trust
   file. On the parent (no `site-copy.sh`) the four copy checks fail; on the branch all 14 pass
   (`gui stub: 4017 passed, 0 failed`).
6. Sibling flows on the branch, on the `-fx4` copies (`/tmp/fx4-sib-after.log`): `t1b.sh nodeview
   stats web lean gate gesture ownsrc books noper` → PASS (noper reads `/tmp/noper5`, its path fixed in the flow; nodeview 23 / 23 expects, stats 28 /
   27, web 36 with lean:decl and Reveal in Blueprint, lean 10, gate 10 with 3 opens, gesture 15,
   ownsrc (`d4_source`, the stub-level counterpart of `d4_bundle_source.txt`) 13, books on the
   fixture page 18 (the TPIL book is not built here: skipped), noper 22 with lean:decl, Reveal and
   Ready to Prove). The same set before the change (`/tmp/fx4-sib-before.log`, without nodeview):
   all PASS. `nodeview` after the change: PASS in two runs of both copies before this set.
   Ledger row, Non-Lean chapter, BUGS row QA10-FX401, FEATURES row of the node view.
7. Gate: `lake build --wfail` and the test and product executables; `qa.sh --quick` on the branch
   before the merge failed only in `doc-check` ("IdeilGui/ProductMain.lean: not built": the product
   executable had not been built in this worktree yet; the stage passed alone after
   `lake build ideil-gui-product ideil-product`). Main merged (`5361b01c`; conflicts in the
   lakefile's test table, `LeanTests/Gui.lean` and `docs/qa/BUGS.md` against TH5: both sides
   kept); `purity-doc.py chapter`, `api-coverage.sh --update` (no change); rebuilt with `--wfail`
   including the test and product executables; `qa.sh --quick` → `QA PASS (quick, 671s)` (unit,
   gui-test, gui-test-home and engine-unit passed on the retry: the first runs timed out under load
   or missed the 50k-first-frame timing). `t1b.sh nodeview stats` on the copies PASS on the merged
   head (23 / 23, 28 / 27 expects).
8. Cleaned up: `/tmp/rok5-fx4`, `/tmp/noper5-fx4`, the failed flows' directories
   `/tmp/ideil-t1b-nodeview.*` of this package, `/tmp/fx4-dbg*`, `/tmp/fx4-scratch`. Left:
   `/tmp/fx4-*.log`, the captures `/tmp/fx4-t1b*/`.

## Not run here (for the end batch)

- `bash scripts/accept.sh` (never in this round's packages).
