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

## Not run here (for the end batch)

- `bash scripts/accept.sh` (never in this round's packages).
