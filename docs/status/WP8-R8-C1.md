# R8-C1 and R8-C2: side-by-side blocks without boxes, one divider per run, one proof toggle (round 8)

Seat O2. The work is in the verso-blueprint fork (`eric-vergo/verso-blueprint`), branch
`feat/side-by-side-runs` merged into `sbs` and both pushed to `origin` only; the pull request
https://github.com/eric-vergo/verso-blueprint/pull/1 (`v4.35.0` ← `sbs`) follows `sbs` and was not
merged. Nothing was pushed to an `upstream` remote; verso and subverso were not touched.

## What a reader sees

- Nodes of a chapter page have no card. Consecutive Blueprint blocks form a *run*
  (`div.bp_sbs_run`, emitted by the generator); prose, a code block or a heading between two blocks
  ends it. One hairline divider in the middle of the column gap runs through the whole run; a
  statement without Lean takes the full width and interrupts it. Narrow widths, other styles and
  print stack the columns, without the divider.
- The node a link lands on (its statement, its proof, one of its declarations; the graph's links
  included) is tinted, the tint bleeding past the text so nothing moves.
- "Proof [show]" on the prose side opens and closes the prose proof and the node's Lean proofs
  together; the Lean proofs' own toggles give way. A node with Lean proofs and no prose proof keeps
  "Lean proof [show]". The height animates for 200 ms (every proof, long or short), a second press
  reverses it, `prefers-reduced-motion` makes it immediate; the summary keeps focus and carries
  `aria-expanded` and `aria-controls`. A link into a proof opens it and its partners.
- Without scripts: the proof is already in its node's column (the generator places it), and each
  proof keeps its native toggle.
- The graph's node view keeps its card.

## Fork commits (`feat/side-by-side-runs`, merged into `sbs`; head `5aee6b0d`)

| Commit | What |
|---|---|
| `fc3c077f` | runs: `Informal.SideBySideRuns.groupRuns` wraps runs before traversal (`blueprintMainCore`, side-by-side only); a run's renderer places each proof that follows its node in the node's informal column |
| `3329a83f` | styles: no card, the divider (a pseudo-element per node, the run spaced by padding so the segments meet), the target tint, `--bp-sbs-*` custom properties; the node view's card moved to `node-view.css` |
| `0bcbf587` | page script: linked toggles, the animation, reduced motion, deep links; the script's proof move stays for pages built without runs |
| `28da8fbf` | `doc/MANUAL.md` "Side-by-side layout"; a docstring in `Render.lean` |
| `0ebf02c2` | tests: Lean run tests in `BlueprintSideBySide.lean`; showcase chapter "Side-by-Side Runs"; browser class `TestSideBySideRuns` (8 tests) |
| `4054ee50` | the narrow-graph browser test picks a node inside the visible canvas (the larger fixture graph put its first pick below the window) |
| `fe026013` | proofs open and close at once on a page that is not visible, and a running animation settles when the page is hidden (found by the node-view flow: WebKit froze the animation of a hidden view at its start); browser test |

## Pins

- `generator/lake-manifest.json`: VersoBlueprint `0d3ba8fd` → `5aee6b0d`; `scripts/generator-build.sh`
  PASS at it (the package cloned from the local fork clone).
- `/tmp/rok5`, `/tmp/noper5`: VersoBlueprint fetched from the local clone, manifest `rev` set (no
  `lake update`); `lake build VersoBlueprint vbp` and `lake exe vbp build --output _out/site
  --reproducible`, both exit 0.
- `docs/PLAN-6.md` (pin table and recipe), `docs/HANDOFF.md` (pins line).

## Run

- Fork (GNU bash and coreutils first on `PATH`, Lake through `scripts/lean-low-priority`): `lake build`
  exit 0 (1,179 jobs) and `lake test` exit 0, at the branch head `fe026013`. Browser suite
  (`tests/browser`, Chromium, the root checkout's venv copied; `uv` could not resolve offline, so the
  same pytest command ran with the venv directly) at `0ebf02c2`: 7 failed, 123 passed, 126 skipped.
  One was new, `test_narrow_graph_starts_readable_and_nodes_take_clicks` (the new fixture chapter
  made the graph taller; fixed in `4054ee50`, then passes). The other six are the known baseline:
  slides static shell (`test_generated_slides_render_static_shell_and_rewrite_links`), two graph
  layout (`test_single_page_custom_graph_clients_use_generated_api_urls`,
  `test_graph_remains_interactive_after_variant_switch`, both also failing on a site built without
  the new chapter), docstring Markdown (`test_external_declaration_docstrings_render_markdown`),
  proof-uses panel (`test_proof_uses_multiple_dependencies_loads_panel_previews`), grouped uses
  alignment (`test_grouped_statement_and_proof_uses_columns_align`). At `fe026013` the side-by-side
  file alone: 26 passed (Chromium).
- IDEiL flows, hidden (`tests/gui/t1b.sh nodeview stats codesite policy`), all PASS. The node-view
  flow now also opens a chapter page in the web view (WebKit) on Rokicki: runs present, no card, the
  divider drawn and its segments meeting, the page script active under the viewer's content policy,
  one toggle opening and closing the prose and Lean proofs. Noperthedron has no node with both proofs,
  so those steps drop there.
- Batch gate: `bash scripts/batch-gate.sh --id R8-C1 --targets "ideil ideil-gui" --test "bash
  tests/gui/t1b.sh /tmp/R8-C1-t1b nodeview stats codesite policy" --manual`: **BATCH GATE PASS**
  (build, the four flows, style, brand, purity, layers, headers, walk, gui-flows, registry,
  docs-coverage, the full manual build).

## Not run, not verified

- The fork's browser suite in WebKit or Firefox (no Playwright WebKit or Firefox here; no download).
  WebKit is covered by IDEiL's node-view flow on the real sites (chapter-page section), not by the
  fork's own browser tests. The animation itself was not seen running in WebKit: a hidden instance's
  page is not visible, so the script opens proofs at once there (by design).
- The manual's blueprint picture shows the home page and was not retaken (no node on it); its
  VersoBlueprint pin text is the old one.
- The feel of the animation on real hardware; screen-reader output (only the attributes are checked).
- verso-blueprint's reference blueprints (`validate-reference-blueprints.sh`): they clone external
  projects.

## Defaults taken, pending the owner's review

The owner asked for the cleanest choice rather than variants:

- Divider: 1px in the soft border colour (`#e2e8f0` light, `#2a3140` dark), in the middle of the
  2.25rem column gap. Alternatives: a stronger colour, a 2px rule, an inset from the run's ends.
- Spacing: 2rem between the nodes of a run, 1.5rem around a run. Alternative: tighter (1.25rem).
- Animation: 200 ms, `cubic-bezier(0.2, 0, 0, 1)` (fast start, gentle stop), the same for every
  proof. Alternatives: 150 ms or 300 ms; a duration growing with the height up to a cap.
- A statement without Lean inside a run interrupts the divider (it takes the full width).
  Alternative: keep its prose in the left column so the divider continues past it.
- Linked-target tint: the focus surface colour (`#eff6ff` / `#1a2540`), static while the node is the
  target. Alternative: a tint that fades after a moment.

Each is one custom property on `:root` (`--bp-sbs-divider-width`, `--bp-sbs-divider-color`,
`--bp-sbs-node-gap`, `--bp-sbs-run-margin`, `--bp-sbs-proof-duration`, `--bp-sbs-proof-easing`,
`--bp-sbs-target-surface`, `--bp-sbs-target-bleed`, `--bp-sbs-column-gap`).

## Open questions for the owner

1. The defaults above.
