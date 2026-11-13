# WP7-BP4b status: the generated blueprint site, the parts of BP4's block still missing

Worktree `../IDEIL-wt-bp4b`, branch `wt-bp4b` (from `374c30a0`). Preconditions: BP4, BP3, BP13,
FX4 in `/tmp/ideil-merged/`.

## Steps

1. Read the brief, AGENT-RULES, BP4's status and decision, PLAN-7's BP4 block,
   AUTO-BLUEPRINT, BP2/BP10/BP13/FX4's records. Worktree set up (the two links; `.lake`,
   `manual/.lake`, `proofs/.lake` cloned; `leantex` at the pin).
2. Fork worktree `/Users/eric/Github/verso-blueprint/.worktrees/code-site-complete`, branch
   `feat/code-site-complete` off `sbs` `3fdb6b90` (the fork's `blueprint_harness create-worktree`,
   reference sync skipped; root browser venv copied in). Copies `/tmp/rok5-bp4b`,
   `/tmp/noper5-bp4b`, `/tmp/pnt7-bp4b`. Baseline sites from BP4's data
   (`/tmp/bp4b-scratch/base/`); time to a drawn graph before, headless Chromium, timing lock,
   load 47–52: Rokicki 0.64 s (full view, 87 nodes), Noperthedron 0.74 s (group view), PNT
   0.81 s (group view); switching to the full view: Noperthedron 3.71 s (805 nodes), PNT 2.25 s
   (2,866 nodes). `dot -Tdot` at generation (exploratory, load 40): Rokicki full 1.8 s,
   Noperthedron full 6.5 s, PNT full 5.5 s; group views under 1 s.
3. Fork `229a0186` graph views laid out at build time (`GraphRenderVariant.layout`, drawn with
   Graphviz's `nop2` engine; `vbp code-site --graphviz` / `--no-graph-layout`); `bb5a0298` the
   ego view (`#ego=<label>&k=<k>`, hops 1–3 in the page, the node view's "Neighbourhood" link).
4. IDEiL extractor (`AutoBlueprintCore`, format `ideil-autobp-2`): each declaration's constant
   occurrences from the module's `.ilean` (`Node.occurrences`), the hover of every mentioned
   constant per module (`ModuleOut.hovers`: signature and docstring, each printed with its own
   heartbeat budget); `CodeSite.dataJson` passes them on (`hovers` once per project). Script
   route on the copies: Rokicki 87 declarations, 1,519 occurrences, 433 hovers; Noperthedron
   805 / 15,466 / 1,630; PNT 2,866 / 77,219 / 7,330 (data 23 MB).
5. Fork: `018b99ff` `renderCodeDecl`, `f9e86b07` lexer/highlighter from recorded positions,
   `0f46d4bd` search entries (`Block.declSearch`), `f35d766e` generated sites' API entries
   (highlighted signature and source with hovers, Markdown docstrings, module docstrings,
   GitHub source link, neighbourhood link), `97b09407` layouts as raw text beside the graph
   data and the first view prerendered as SVG, `f6c9fd63` sidebar names wrap after dots.
   Search on the generated Rokicki site: `chi4_ne` → the declaration, `Chi4` → module and
   declarations, `nontrivial character` → docstring text (before: 0 results).
