# WP5-S4 status: blueprint acceptance sites and visual polish

Done 2026-11-10, Opus agent (no subagent used), in `/Users/eric/Github/verso-blueprint` (fork
`eric-vergo/verso-blueprint`), starting from `sbs` = `38d19b5d` (S3).

## Working setup

- Fast loop: copies of the S3 sites (`/tmp/s4/{noper,rok}0` pristine, `/tmp/s4/{noper,rok}` served on
  `127.0.0.1:8741/8742`); `/tmp/s4/tools/inject.py` swaps each changed CSS/JS asset into every page;
  `/tmp/s4/tools/shots.mjs` takes 12 pages × light/dark × 1440/1100/820 with headless Chromium
  (Playwright from `tests/harness/node_modules`), never the system UI.
- Worktrees (harness `create-worktree`): `.worktrees/side-by-side` (new), `sidebar`, `dark-theme`,
  `work-queue` (S3's).
- Baseline shots (S3 state): `/tmp/s4/shots/r0/`.

## Sidebar links of the test copies (Eric, via overseer: replicate production, no guesses)

- Noperthedron (`/tmp/noper5/Main.lean`, local only): **GitHub** → `https://github.com/ejgallego/verso-noperthedron`,
  **Upstream** → `https://github.com/jcreedcmu/Noperthedron`. Sources: the production site
  `https://ejgallego.github.io/verso-noperthedron/` (the README's "Blueprint" link; fetched 2026-11-10:
  its only project links are the repo, the upstream formalization, Mathlib and VersoBlueprint, **no paper
  link**) and the repo README. The reference-blueprint index
  `https://leanprover.github.io/verso-blueprint/reference-blueprints/v4.35.0/` (latest version dir) lists
  only spherepackingblueprint and verso-flt, no noperthedron. S3's "Paper [web]/[pdf]" (arXiv
  2508.18475) were removed: the ID is real (cited in `Bibliography.lean` and in
  `Noperthedron/README.md`) but production does not link it, so per Eric no Paper entries.
- Rokicki (`/tmp/rok5/BlueprintMain.lean`, local only): **GitHub** → `https://github.com/eric-vergo/Rokicki-s-Constant`
  (the repo's `origin`; README names no paper or other site). Unchanged.
- Eric confirmed: Lean proof bodies stay folded behind the `Lean proof [show]` toggle.

## Rounds


### Round 1 (fixes for the overseer's 10 items; shots `/tmp/s4/shots/r1/`, before = `r0/`)

Critique of the S3 state (`r0`): body/headings Times by accident (Verso sets fonts only on `p`,
`h1-6`, so every blueprint `div` fell back to the browser serif), italic sans statements, chips as
loud as the title, a 48 px header bar over everything with the title duplicated, sections listed
twice, a floating Style box over the content, Courier-like `monospace` code with italic variables,
matrix display clipped at 1440 px (columns 1 : 1.2), first code line 1.5 lines below the title.

Fixes (commits on the feature branches, merged into `sbs` = `6ee570aa`, pushed):
1. Typography (`feat/side-by-side-nodes` `301aeb25`): sbs style = KaTeX_Main for reading text
   (chapter prose, h1-h4, node headings, statements, proofs; 17 px; KaTeX at 1.04 em so formulas match
   the text), Verso's sans for navigation/controls (main's default, so no Times fallback anywhere),
   `ui-monospace`/SF Mono/Menlo for code; statements upright, italics only for emphasis and "Proof";
   Lean variables upright. CSS variables `--bp-sbs-text-font-family`, `--bp-sbs-code-font-family`.
2. Sidebar (`feat/sidebar` `a03c61b6`): sections nested under the current chapter (generic: every
   per-level split TOC is moved under its entry), Verso's extra lists hidden, current entry bold, no
   dotted underline.
3. Header: title + search at the top of the sidebar (≥ 701 px), content starts at y = 0; narrow
   screens keep Verso's slim bar (title 1.15 rem, ellipsis). Tippy hovers are z-index 9999, header 99:
   with the header gone from the content area nothing covers them.
4. Chips: 0.72 rem sans, faint, weight 400, zero counts hidden; glyph tooltip = meaning + detail
   ("Proved in Lean (Statement: completed; Proof: completed)"); folded "Status legend" (head
   `<template>` from the one Lean table `StatusGlyphKind.all`) in the sidebar foot / page end.
5. Lean column: code first (first line on the title baseline via `align-items: first baseline`),
   path ` ↗` + "Lean proof [show]" as a caption row; per-line `--bp-indent` from the source
   (`DeclarationSource.lineIndent`) so wrapped lines hang 4 columns beyond their own indent; no
   horizontal scroll; columns 1 : 1.
6. Style switcher adopted into the sidebar foot (left of the ☀/☾ switch); floats only on sites
   without the sidebar.
7. Work queue (`feat/work-queue-page` `54bdbac0`): statement rendered under each title, cut to ~3
   lines with a fade that only touches a cut-off 4th line.
8. Dark: new `tests/browser/test_dark_theme_runtime.py` (`feat/dark-theme` `54e26cc5`): body, card,
   `main p`, `#toc a`, every Lean token class ≥ 4.5:1 (alpha-blended) in dark; explicit
   `data-theme` beats the OS preference. Sidebar contrast test light+dark in
   `test_sidebar_runtime.py`; sbs token contrast test in `test_side_by_side_runtime.py` (skips
   without a dark theme). Measured on the real Cayley page: all ≥ 4.76 (faint meta light 4.76,
   dark 5.78; tokens 5.2-17.7 light, 7.9-11.1 dark). No token colour needed changing. Legend glyphs
   on the slate sidebar were 1.4-2.3:1 → drawn on a surface chip.
9. `fix/source-link-owner` `656bdf13` (off `4943d33`): the panel check derives `<owner>/<repo>` from
   `origin` with the generator's normalization (any GitHub repo when origin is elsewhere).
   `check_blueprint_code_panels.py` now passes on the fork without the `GIT_CONFIG_*` override.
10. Print: sidebar/header/nav hidden, `main` margin 0, nodes one column, legend hidden (checked in
    round 2).

Real builds from pushed `sbs` `6ee570aa` (`/tmp/s4/tools/build-sites.sh r1`, chapters re-elaborate
after the VersoBlueprint change): Noperthedron 101 s, Rokicki 103 s, both exit 0; manifests
`VersoBlueprint 6ee570aa`, `verso 304b8561`, `subverso 7202fb62`, all `inputRev sbs`.

### Round 2 (shots `/tmp/s4/shots/r2/`, on the real r1 builds + injected CSS)

Critique: graph page's prev/next sat at the 47 rem content edge while the graph is full-bleed (nav
jumps between pages); chapter prose ran ~150 characters per line at 1440 px; work-queue link in
browser-default blue/visited purple (dark) and its meta in the serif; code a touch small next to
17 px text; Lean column too narrow at 1440 (`[CommRing R]` broken).
Fixes: every page of an sbs site uses the wide area (92 rem) and direct-child prose keeps a 48 rem
measure (`--bp-sbs-measure`); Lean column 1.08 : 0.92; code 0.82 rem; work-queue list capped at
52 rem, link in `--bp-color-link` weight 600, stage/needs in the structure face
(`feat/side-by-side-nodes` `a6d1e87f`, `feat/work-queue-page` `fe37a2b8`, `sbs` `efd1827d`).
Checked: hover near the viewport top flips below (tippy z 9999, nothing above it); print media
(Rokicki 4.2): one column, no sidebar/header/nav.

### Round 3 (shots `/tmp/s4/shots/r3/`)

Critique: with the Lean column wider, display formulas were cut at the left column's edge at 1100 px
(Rokicki Lemma 4.2.1 `(w_k − w_{k+1})`, Noperthedron Definition 4.1's matrix at 820 px) with no visible
scrollbar on macOS; inline code in prose rendered at the 17 px text size (looked oversized);
prose links in browser-default blue/purple, not the theme's link colour; first attempt at themed links
also turned the home page's Contents list blue (reverted to reading text only).
Fixes (`feat/side-by-side-nodes` `7d56e32c`, `sbs` `e208064e`): the page script fits wide display
formulas to the left column (font size scaled down to ≥ 70 %, re-fitted on column resize via
`ResizeObserver`), wider ones still scroll; inline code 0.86 em; links in `p`/`li` of reading text in
`--bp-color-link`. Checked with all proofs and Lean proofs unfolded (light 1440, dark 1100): proof
text upright serif, Lean proof indented under the statement, path caption after the proof.

### Round 4 (final pass on the real builds; shots `/tmp/s4/shots/fin/`, curated set committed)

Critique: the status legend's entries were in the serif (Verso sets `dt`/`dd` in the text face) and,
opened in the sidebar foot, pushed the foot below the window; a transient overflow made the new
"no horizontal scroll" browser test flaky (scroll widths read while the page loads; trailing spaces of
wrapped `pre-wrap` lines hang past the edge, unseen).
Fixes: legend in the structure face (`feat/side-by-side-nodes` `97c4c7ea`); folded controls in the
sidebar foot open upwards as a panel over the list (`feat/sidebar` `570ad028`, generic for any
`details` there); the test now waits for `networkidle` + fonts and checks what visibly sticks out
(`a6d8fbab`). `sbs` = `2e8337b9`, pushed.

## Branches (all pushed to `origin` = `eric-vergo/verso-blueprint`; nothing to `upstream`; no PR; verso and subverso untouched)

| Branch | Head | S4 commits |
|---|---|---|
| `feat/side-by-side-nodes` | `97c4c7ea` | `301aeb25` typography/title row/Lean column/legend/indent, `a6d1e87f` widths, `7d56e32c` formula fitting + inline code + links, `a6d8fbab` test, `97c4c7ea` legend face |
| `feat/sidebar` | `570ad028` | `a03c61b6` nesting, header in sidebar, controls in foot, print; `570ad028` upward foot panels |
| `feat/work-queue-page` | `fe37a2b8` | `54bdbac0` statement text, `fe37a2b8` link/meta style |
| `feat/dark-theme` | `54e26cc5` | `54e26cc5` dark browser test (no colour needed changing) |
| `fix/source-link-owner` (new, off `4943d33`) | `656bdf13` | panel check derives the GitHub owner from `origin` |
| **`sbs`** | **`2e8337b9`** | merges only |

`doc/MANUAL.md` updated on the sidebar, side-by-side and work-queue branches. Worktrees:
`.worktrees/side-by-side` and `.worktrees/source-link-owner` added (harness `create-worktree`); all
clean; root checkout on `sbs`, clean. `wip/sbs-proj`/`wip/sbs-rok` (local, S3's) fast-forwarded to
`6ee570aa`, unused.

## Acceptance (final, on pushed `sbs` `2e8337b9`)

| Check | Result |
|---|---|
| `scripts/lean-low-priority lake test` (root, `sbs`) | exit 0, 158 s |
| `generate-test-blueprints.sh && validate-test-blueprints.sh` | panel regression **OK** (baseline FAIL fixed by `fix/source-link-owner`); browser `6 failed, 86 passed, 88 skipped` — the 6 are exactly S3's baseline (slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped uses alignment); +14 new tests pass |
| Branch-level browser runs | `test_sidebar_runtime.py` 8 passed; `test_side_by_side_runtime.py` 8 passed (dark-token test skips on the branch alone, runs on `sbs`); `test_dark_theme_runtime.py` 4 passed |
| Noperthedron site from pushed `sbs` (`lake update VersoBlueprint verso subverso`, `lake exe vbp build --output _out/sbs`) | exit 0, **92 s** (first build after the VersoBlueprint change; chapters re-elaborate) |
| Rokicki site, same | exit 0, **94 s** |
| `--reproducible` twice, `diff -r` | Noperthedron 22 s + 12 s, Rokicki 34 s + 16 s, **both byte-identical** |
| Manifests | `VersoBlueprint 2e8337b9`, `verso 304b8561`, `subverso 7202fb62`, all `eric-vergo` @ `sbs` |

Earlier intermediate builds: r1 (`6ee570aa`) 101 s / 103 s. Logs: `/tmp/s4/logs/fin-*`.

## Committed screenshots (`docs/qa/round6/blueprint/`, 256-colour PNG, 34-98 KB each)

`.gitignore` gains `!docs/qa/round6/blueprint/*.png` (round-5 shots stay ignored). From the final
builds, headless Chromium, DPR 1:
`noper-cayley-{light,dark}-1440`, `noper-reduction-light-1100`, `noper-reduction-dark-820`,
`rok-sbp-light-1440-proofs-open`, `rok-sbp-dark-1100`, `rok-euler-light-820`, `rok-euler-dark-1440`,
`noper-home-light-1440`, `rok-home-dark-1100`, `noper-graph-dark-1440`, `rok-summary-light-1100`,
`noper-ready-light-1440`, `noper-ready-dark-820`, `noper-legend-dark-1440` (legend open),
`noper-hover-dark-1440` (type + docstring hover), `rok-sbp-print` (print media).
Before shots (S3 state): `/tmp/s4/shots/r0/` (not committed); per-round sweeps `/tmp/s4/shots/r{1,2,3}/`,
`fin/` (96 shots each: 12 pages × light/dark × 1440/1100/820, + mid-page shots).

## Remaining gaps vs `SBS.png`

- Typography is Computer Modern via KaTeX_Main, not SBS.png's Times-like browser serif; deliberate
  (matches the formulas). Sidebar/navigation stay sans as in SBS.png.
- Title row still carries the muted relation/Lean chips (`uses N`, `used by N`, `✓ L∃∀N`) where
  SBS.png shows only the glyph; they open dependency/Lean previews, so they were quieted, not removed.
- Lean column shows a path caption and a `Lean proof [show]` toggle per card (SBS.png: code only);
  proof bodies stay folded (confirmed by Eric).
- The page title + search live at the top of the sidebar (SBS.png has no search at all).
- Dependency graph: Verso Blueprint's fit-to-view graph shows tiny nodes on large projects (upstream
  behaviour, unchanged); dark mode keeps Graphviz's pastel/green fills.
- Verso's prev/next buttons wrap awkwardly at 820 px ("6. Boxes and leaf / certificates →"): Verso's
  markup, left alone.
- Home page: on the now wide content area the centred title sits over a left-aligned Contents list.
- Print: `[show]` toggles still print; Lean proofs print folded.
- Formula fitting needs JS; without it wide formulas scroll inside the column.

## Questions for Eric

1. KaTeX_Main (Computer Modern) as the text face, or a system serif closer to SBS.png (Georgia /
   Times)? One CSS variable (`--bp-sbs-text-font-family`) either way.
2. Keep the muted `uses / used by / L∃∀N` chips in the title row, or hide them entirely in the `sbs`
   style (glyph only, as SBS.png)?
3. Header placement: title + search at the sidebar top (now) or a slim full-width bar?
4. Should "Blueprint Home" stay in the list now that the sidebar title also links home?
