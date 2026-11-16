# WP7-BP2 status: the node view for real blueprints (LaTeX beside Lean, Lean always)

Worktree `../IDEIL-wt-bp2`, branch `wt-bp2` (from `8072ccf9`). Decision file:
`docs/decisions/WP7-BP2-node-page.md`. Evidence: `docs/qa/round8/bp2/`.

Fork work: verso-blueprint `feat/graph-node-view` off `sbs` (`01221494`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/graph-node-view` (the fork's `blueprint_harness
create-worktree`, reference sync skipped). Fork tooling on this Mac: `PATH=/opt/homebrew/bin:…` and
`LAKE_CACHE_DIR` set (WP5-S3's recipe); the browser suite run with the root checkout's venv copied in
and `pytest` called directly (`uv run` wanted to download playwright 1.65.1; stopped).

## Steps

1. Read the plan, the BP1 records, the fork decisions; probed the current graph click in Chromium:
   a click pinned a 34 rem panel with the informal statement only. Neither test site has a graph node
   without prose (Rokicki 58 nodes, Noperthedron 69).
2. Fork baseline (`sbs` `01221494`): `lake build`, `lake test` exit 0; browser suite 6 failed, 93
   passed, 95 skipped (the same six as WP6-F3).
3. IDEiL: `pageDecls` on a graph page adds the graph's node views (`node=<label>`), `leanTargets`
   counts them only when the fragment names one; stub checks in `LeanTests/WebTabs.lean` (`4f8ab1d6`).
4. Fork: `Informal.NodeView`, the generated `blueprint-node-views.json`, the graph panel (wide, URL
   fragment, hovers, relation links), folded informal proof; Lean test `BlueprintNodeView`, browser
   class `TestGraphNodeView` (5 checks), MANUAL section.
5. Test projects: APFS copies `/tmp/rok5-bp2`, `/tmp/noper5-bp2`, pin moved by editing the manifest's
   `rev` (the commit fetched into `.lake/packages/VersoBlueprint` from the local clone; no
   `lake update`), one prose-less probe node added to each copy's blueprint (`bp2_lean_only`, since the
   real blueprints have none), `lake build`, `lake exe vbp build`.
6. IDEiL scripted flow `t1b_web_nodeview` (`t1b.sh nodeview`, a hidden background instance, WebKit):
   PASS on both copies, 24 expects each (`fb0699d3`); captures in `docs/qa/round8/bp2/`.

7. Fork suites on the branch: `lake build`, `lake test` exit 0; `validate-test-blueprints.sh`
   (generation, panel regression) exit 0; browser suite 6 failed, 98 passed, 100 skipped (the
   baseline's six; +5 node-view checks; one graph test adjusted: Back to the graph reopens the view
   its URL names). Merged into `sbs` (`fad89488`); pushed `feat/graph-node-view` and `sbs` to
   `origin` only.
8. Pins: `/tmp/rok5` and `/tmp/noper5` VersoBlueprint `01221494` → `fad89488` (manifest `rev`
   edited, commit fetched from the local clone), `lake build` and `vbp build` in place, the new site
   swapped in as WP6-F3 did; verso `ea2e2ab3`, subverso `7202fb62` unchanged; the manual pins nothing
   of verso-blueprint and is unchanged. `t1b.sh nodeview noper` PASS on the originals (no Lean-only
   node there, so those steps drop) and `nodeview` PASS on the copies with the probe node, 24
   expects each, on `fad89488`.
9. Main `c60c641b` merged; `bash scripts/qa.sh --quick` → QA PASS. Full `accept.sh` was started
   once and stopped on the overseer's new rule (acceptance batched at the end of the round).

## Not run here (for the end batch)

- `bash scripts/accept.sh` (gui-smoke with the new `t1b_nodeview` flow, gui-regress, bundle test,
  menu check, idle CPU, home guard).
- The node view in Safari / a published GitHub Pages site; the owner's own window sizes.

## Left

- The owner's choice in the decision file (where the view lives; what Reveal opens).
- `/tmp/rok5-bp2`, `/tmp/noper5-bp2` (APFS copies with the probe node) kept for the overseer.
