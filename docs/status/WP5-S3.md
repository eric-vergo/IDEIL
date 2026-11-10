# WP5-S3 status: verso-blueprint side-by-side blueprint

Done 2026-11-09/10, Opus agent (one Sonnet subagent for the dark-theme CSS sweep, reviewed and
amended), in `/Users/eric/Github/verso-blueprint` (fork `eric-vergo/verso-blueprint`). Decision
files: `docs/decisions/WP5-S3-anchors.md` (anchor contract as implemented),
`WP5-S3-reproducible.md`, `WP5-S3-side-by-side.md` (design, deviations, upstream split).

Local tooling notes: the repo's `scripts/lean-low-priority` wrapper needs bash ≥ 4 and GNU `chmod --`;
on this Mac run it with `PATH=/opt/homebrew/bin:$HOME/.elan/bin:$PATH` and
`LAKE_CACHE_DIR=<clone>/.worktrees/_lake-artifact-cache/leanprover--lean4---v4.35.0` exported (that
skips the failing `chmod --`). Helper: `/tmp/s3-logs/env.sh`. Linked worktrees under
`.worktrees/` (harness `create-worktree`): `sbs-proj` / `sbs-rok` (path-override checkouts used while
iterating on `/tmp/noper5` / `/tmp/rok5`: one per project, two projects building one path package at
once corrupt its `.lake`), `dark-theme`, `sidebar`, `work-queue` (they hold those branches).

## Branches (all pushed to `origin`; nothing pushed to `upstream`; no PR)

| Branch | Base | Head | What |
|---|---|---|---|
| `feat/lean-source-anchors` | `4943d33` | `3e68db05` | `data-lean-decls` on node roots, `data-lean-decl` + `data-lean-source` on declaration rows, `lean:decl/<Name>` links in the Lean panel heading (shown only with `<html data-lean-links>`); `LeanSourceAnchor` module; MANUAL |
| `feat/reproducible-output` | `4943d33` | `5d38ff01` | `--omit-build-time`, `--omit-git-metadata`, `--relative-source-paths`, `--reproducible` (generator and `vbp build`); Lean-level `ReproducibilityOptions`; MANUAL |
| `feat/side-by-side-nodes` | `feat/lean-source-anchors` | `352a8ecb` (`499644a2` chore subverso pin, `cd8e9e7f` feat, `352a8ecb` browser test + artifact-restore fix) | two-column nodes with highlighted declaration source + hovers, folded proofs, status glyph, `sbs` style default, container-query collapse; `(sideBySide := true)` / `--side-by-side`; MANUAL |
| `feat/dark-theme` | `4943d33` | `0142c31e` (Sonnet `3ead54a9` + my fix) | dark values for every colour `--bp-*` variable, Verso base variables, code tokens, graph SVG; `data-theme="dark"` and OS preference; MANUAL |
| `feat/sidebar` | `4943d33` | `b6967a68` | Verso TOC restyled as slate-blue sidebar: Blueprint Home, numbered chapters (current bold), rule, unnumbered pages, configured links, rule, ☀/☾ switch (`data-theme` + `localStorage["verso-theme"]`, no-flash head script); `(sidebar? := some {links})` / `--sidebar`; MANUAL |
| `feat/work-queue-page` | `4943d33` | `ce29fd68` | `{blueprint_work_queue}` → "Ready to Prove" page from the finalized graph statuses, ready first, `needs:` links; MANUAL |
| **`sbs`** | | **`38d19b5d`** | merges of all six (only merges) |

## Tests

Baseline on this Mac at `4943d33` (`generate-test-blueprints.sh && validate-test-blueprints.sh`, with
`GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=remote.origin.url GIT_CONFIG_VALUE_0=https://github.com/leanprover/verso-blueprint.git`):
`[blueprint-panel-regression] FAIL: missing GitHub source links …` (the check hard-codes
`github.com/leanprover/...`; the fork's links say `eric-vergo`) and browser `6 failed, 65 passed, 65
skipped` (slides static shell, 2 graph-layout, docstring markdown, proof-uses panel, grouped uses
alignment). Every branch and `sbs` are held to "no new failures".

| Tree | `lake test` | test blueprints + browser (`tests/browser`) |
|---|---|---|
| anchors `3e68db05` | exit 0 (1083 jobs) | = baseline (`6 failed, 65 passed`) |
| reproducible `5d38ff01` | exit 0 (1079 jobs; incl. byte-identical double build) | = baseline |
| side-by-side `cd8e9e7f` | exit 0 | = baseline; `352a8ecb`: `test_side_by_side_runtime.py` 4 passed, 1 skipped (fixture has no proof directly after a Lean node) |
| dark-theme `3ead54a9` | exit 0 (Sonnet's run, 1083 jobs); `0142c31e`: dark + assets tests rebuilt green | not run on the branch alone (run on `sbs`) |
| sidebar `42188906` | exit 0 | `b6967a68`: `test_sidebar_runtime.py` 3 passed |
| work-queue `ee7399e7` | exit 0 | `ce29fd68`: work-queue tests rebuilt green |
| **`sbs` `38d19b5d`** | **exit 0** | **`6 failed, 72 passed, 74 skipped`** = baseline failures, + the 7 new browser tests passing; panel FAIL as baseline |

Logs: `/tmp/s3-logs/{base,anchors,repro,sbs,sbs2}-tb.log`, `*-test.log`.

## Real projects

Both build from **pushed `sbs`** (`.lake/package-overrides.json` removed, `lake update VersoBlueprint
verso subverso`): manifests show `VersoBlueprint 38d19b5d`, `verso 304b8561`, `subverso 7202fb62`,
all `eric-vergo`; `lake exe vbp build --output _out/sbs` exit 0 in 100.5 s (Noperthedron) and 103.7 s
(Rokicki), both rebuilding chapters after the VersoBlueprint change. Local-only test edits (never pushed): `/tmp/noper5`
`Main.lean` (`sideBySide := true`, sidebar links Paper [web]/[pdf] arXiv 2508.18475 + GitHub) and
`Contents.lean` (`{blueprint_work_queue}`); `/tmp/rok5` branch `sbs-test` (commit `ca73268`: the
three fork requires) plus uncommitted `BlueprintMain.lean` (`sideBySide`, sidebar GitHub link) and
`blueprint/RokickiBlueprint.lean` (`{blueprint_work_queue}`). Originals saved in `/tmp/s3-logs/*.orig`.

- Reproducible: `/tmp/noper5` and `/tmp/rok5` built twice with `--reproducible` → `diff -r` empty;
  manifest paths relative (`Chapters/Cayley.lean`); no "Compiled".
- Anchors: Noperthedron Cayley page 9 `data-lean-decls` roots; each source card carries
  `data-lean-source` (e.g. `Cayley/Soundness/CayleyMatrix.lean:26:0-27:60`).

## Timings (`lake exe vbp build --output _out/sbs`, M2 Ultra; other agents' GUI tests and my test suites ran concurrently, so ±30 %)

| Project | before: `sbs` without the layout, no-op | after: first build after a VersoBlueprint change (chapters re-elaborate) | after: highlight cache cleared (`rm -rf .lake/build/highlighted`) | after: no-op |
|---|---|---|---|---|
| Noperthedron | 15.4 s | 202.7 s | 74.2 s (30 modules highlighted) | 12.8 s / 13.2 s |
| Rokicki | 11.9 s | 103.6 s | 24.0 s | 16.4 s / 15.6 s |

The declaration-source step is cached per module by Lake's `highlighted` facet: a no-op site build
costs about the same as before (one no-op `lake build +M:highlighted …` plus parallel JSON loading).
Only changed modules are re-highlighted. The large "first build" numbers come from the chapters
re-elaborating because VersoBlueprint itself changed, as in any VersoBlueprint upgrade.

## Screenshots (`docs/qa/round6/s3/`, 1440 px wide, 2× DPR, headless Chromium)

`noper-Cayley-coordinates-{light,dark}.png`, `noper-The-reduction-{light,dark}.png`,
`rok-Summation-by-parts-{light,dark}.png`, `rok-Partial-sums-…`/`rok-Abel-series-{light,dark}.png`,
`noper-hover-dark.png` (type + docstring hover over `cayleyMatrix`, proofs unfolded),
`rok-hover-light.png`, `rok-narrow-light.png` (820 px: one column), `noper-ready-to-prove-light.png`.

## Comparison with `SBS.png`

Matched: two-column nodes (statement left, Lean right), `Proof [show]` folded under the statement,
status glyph beside the title, type + docstring hovers on the Lean side, slate-blue sidebar with
Blueprint Home / numbered chapters (current bold) / rule / Dependency Graph / Paper [web] / Paper
[pdf] / GitHub / rule / ☀ switch ☾ at the foot, dark mode, collapse on narrow screens.

Remaining gaps:
- Verso's page header (book title + search box) stays above the content; SBS.png has none. Not hidden:
  search is useful and the header is Verso's, not the blueprint's.
- The current chapter's section list is shown below the sidebar's chapter list (Verso's second TOC
  block); SBS.png shows chapters only.
- Each node still shows the blueprint's relation chips (`uses N`, `used by N`, `✓ L∃∀N`) at the right
  of the title row; SBS.png shows only the glyph. Kept: they carry the dependency previews.
- Lean column shows a small module path per card (link to GitHub) and "Lean proof [show]" toggles for
  theorem proofs; SBS.png shows only the code up to `:= by`. Doc comments are omitted (they are in the
  hover).
- Typography: Verso's fonts (Helvetica text, serif blueprint captions, Verso monospace) rather than the
  plasTeX Computer-Modern look; token palette is VS-Code-light-like, close to SBS.png's.
- Glyph legend: in the MANUAL and in each glyph's tooltip, not on the pages.
- Work queue entries show numbered titles but not the informal statement text.
