# WP5-S3: side-by-side nodes, sidebar, dark theme, work queue — design and upstream split

2026-11-09, S3. Fork `eric-vergo/verso-blueprint`. Companion files: `WP5-S3-anchors.md` (anchor
contract), `WP5-S3-reproducible.md`.

## Branches and how they split for upstream

| Branch | Base | Commits | Upstream PR order / dependency |
|---|---|---|---|
| `feat/lean-source-anchors` | `4943d33` | 1 | independent |
| `feat/reproducible-output` | `4943d33` | 1 | independent |
| `feat/side-by-side-nodes` | **`feat/lean-source-anchors`** | `chore: require subverso with declaration-source lookup` + `feat: render nodes side by side …` | after anchors; after subverso `feat/declaration-source` is released upstream |
| `feat/dark-theme` | `4943d33` | 1 | independent (no S2 dependency) |
| `feat/sidebar` | `4943d33` | 1 | independent |
| `feat/work-queue-page` | `4943d33` | 1 | independent |

**Deviation (stacking):** PLAN-5 says every branch is cut from the base. The side-by-side branch is
stacked on the anchors branch because the declaration cards carry the anchor attributes
(`data-lean-decl`, `data-lean-source`, `lean:decl/` jump link) and reuse `LeanSourceAnchor`; a copy
would duplicate the contract (the repo's "one source of truth" rule). Upstream: open anchors first,
then side-by-side as a follow-up PR.

**Requiring the forked subverso (how to split):** the side-by-side branch's first commit
`chore: require subverso with declaration-source lookup` changes `lakefile.lean`'s `require subverso`
to `eric-vergo/subverso @ feat/declaration-source` (rev `d94447b`) and regenerates the root
`lake-manifest.json` and the `tests/test_blueprints/preview_runtime_showcase/lake-manifest.json`
fixture manifest (inherited entry; without it the browser fixture build fails with `bad import
'SubVerso.Module.Decl'`). For the upstream PR this commit is replaced by a plain version bump of
subverso once `feat: look up a declaration's highlighted source by name` is released (PR order
subverso → verso-blueprint, WP5-forks.md). Nothing else in the branch names the fork. Test projects
still pin subverso themselves (root require of `eric-vergo/subverso @ sbs`), which wins.

`sbs` = merges only: anchors, reproducible, side-by-side, dark-theme, sidebar, work-queue (the
sidebar merge resolves the `blueprintMain*` parameter lists: `reproducibility`, `sideBySide`,
`sidebar?` all kept).

## Side-by-side design choices

- **Where the source comes from.** SubVerso's `highlighted` module facet
  (`.lake/build/highlighted/<Mod>.json`), looked up with `Module.findDecl? name (pos? := range.pos)`
  (S1). The generator (not the chapter elaboration) does it: after traversal and before HTML emission,
  `declarationSourceModules` collects the modules of all `(lean := …)` declarations from the
  traversal's Lean-code preview store, keeps workspace modules (provenance `inWorkspace`, path not under
  `.lake/packages`), and runs **one** `lake build +M1:highlighted +M2:highlighted …` (Lake builds them
  in parallel and caches each per module: a module is re-highlighted only when its source/olean
  changes), then loads the JSON files in parallel (`IO.asTask`), each once per process, into a
  process-local store (`Informal.DeclarationSource`, same pattern as the existing `RuntimeCache`).
  Rendering looks declarations up in microseconds. Running Lake from inside the generator is safe:
  `vbp build` runs the generator after its own build finished (no lock held); the generator uses
  `$LAKE` when set.
  Rejected: elaboration-time highlighting (needs the declaring module's info trees: re-elaborating
  every referenced module inside each chapter build), or a nested `lake build` during chapter
  elaboration (Lake lock while `lake build` of the chapters runs).
- **What is shown.** The defining command, without its doc comment (the declaration's hover shows the
  docstring) and with proof states and message spans dropped (per-tactic goal states would multiply
  page size; they are reading material here). Definitions/structures/instances whole; theorem-like
  declarations (`ExternalRef.kind ≠ definition`) up to the first top-level `:=` (bracket depth 0, plus a
  following `by`), the rest folded under "Lean proof [show]". One card per defining command
  (several node declarations in one `mutual`/structure command → one card). Each source line is its own
  block with a 4ch hanging indent, so long lines wrap readably. Fallback when no source: the existing
  signature + docstring row.
- **Hovers.** The highlighted code is rendered with Verso's `Highlighted.toHtml` into a compact
  template and its hover payloads are registered in the page's Verso hover table through the existing
  external-declaration machinery (`renderHighlightedTemplate` + `renderedHtmlWithPageHovers`), so
  hovers are deduplicated per page and use Verso's tooltip (type + docstring).
- **Layout.** `renderInformalBlockModel` gets `formalColumn?`; with it the block becomes
  `div.bp_sbs > div.bp_sbs_grid > (div.bp_sbs_informal, div.bp_sbs_formal)`. Statement/proof are
  separate Verso blocks, so the proof is attached to its node by a 30-line page script (moves the proof
  block that directly follows its statement node, plus its Lean-references panel, into the left column
  and shortens its caption to "Proof"); without JS the proof stays right below the node. Proofs are
  folded (`details`, "Proof [show]") in this layout. The grid collapses to one column with a **container
  query** (760 px), so it also works inside narrow containers, not only narrow viewports; the page's
  content width is widened only on pages with side-by-side nodes (`html:has(.bp_sbs)`).
- **Style switcher.** `sbs` ("side by side") is a style; the generator option adds `<meta
  name="verso-blueprint-default-style" content="sbs">`, which makes it the default and adds it to the
  switcher. The grid is the default whenever `.bp_sbs` exists, and an explicit other style stacks the
  columns, so there is no layout flash on load.
- **Status glyph** beside the title (statement facets only, layout on): ✓ proved, ◐ statement
  formalized but proof incomplete, ⚠ statement gap / axiom / unverified, ✗ missing, ○ no Lean.
  Derived from the existing `BlockStatusMark` (no new status computation). Legend in `doc/MANUAL.md`
  and in each glyph's tooltip.
- **Option name:** `blueprintMainWithPreviewData … (sideBySide := true)` (a `Bool`, not a new
  `BlueprintStyle` inductive: the repo asks for no new inductives without need) and generator flag
  `--side-by-side`.

## Sidebar

Verso-native: Verso's own `nav#toc` restyled (gated by `html:has(meta[name="verso-blueprint-sidebar"])`
so no flash and no effect on other sites) plus a small script that inserts "Blueprint Home", rules,
configured links and the theme switch into Verso's TOC table/`.last` slot. Option
`(sidebar? := some { links := #[{label, href}, …], homeLabel := … })`. Theme switch: `data-theme` on
`<html>` + `localStorage["verso-theme"]` (the key PLAN-5 fixes for S2), inline `<head>` script applies
a stored choice before paint; it is not added when the TOC already has a theme control (S2's), so the
two cannot double up. Without JS, the restyled TOC remains.

## Dark theme

One Lean list `darkTokens` renders both triggers (`html[data-theme="dark"]` and
`prefers-color-scheme: dark` unless `data-theme="light"`), covering every colour/shadow `--bp-*`
variable, the side-by-side code tokens (`--bp-code-*`), Verso's base variables (`--verso-text-color`,
tooltips, …) and the few hard-coded `book.css` rules, so it works without S2 and the whole page turns
dark. Hard-coded literals in blueprint CSS were moved to new `--bp-*` variables (light values
unchanged). Graphviz node fills are left as generated (pastel with dark text); background, edges,
clusters and labels follow variables. (Mechanical sweep done by a Sonnet subagent, reviewed.)

## Work queue

`{blueprint_work_queue}` → unnumbered page "Ready to Prove", computed at render time from the
finalized project graph model (`RenderOverviews` `graph`, the same data as `vbp query work-queue` and
the dependency graph): ready (statement or proof) first, then incomplete Lean code, document order,
each with links and "needs:" (open direct dependencies). Not from the manifest JSON: the page is part
of the Verso document, so it uses the traversal state the manifest is made from.
