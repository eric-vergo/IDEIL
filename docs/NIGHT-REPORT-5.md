# IDEIL night report, round 5 (2026-11-09/10)

**Drafted by the R-draft agent (Opus) from the record at `862ad7c` (2026-11-10 ≈ 17:45 EST); the values of the
final tree were filled in by the final-regression agent R (Opus, branch `wt-r` off `382e964`, 2026-11-10
18:56–20:15; `docs/status/WP5-R.md`); everything else is quoted from a file or commit named next to it. When two sources disagree this
report says so and follows the later one.** The contract is [`docs/PLAN-5.md`](PLAN-5.md); the timeline is
[`docs/NIGHT-LOG-5.md`](NIGHT-LOG-5.md); package status files are `docs/status/WP5-*.md` (23: + `WP5-F3.md`,
`WP5-R.md`); deviations are `docs/decisions/WP5-*.md` (41 with F-3's `WP5-F3-mac-keys.md`,
`WP5-F3-shutdown-incident.md`, `WP5-F3-trash.md`); QA is [`docs/qa/round6/`](qa/round6/) (`PASS-1..3`, `FINDINGS-12`,
`FINDINGS-3`, `VISUAL`) and the bug rows `USR5-*`, `T5-*`, `QA8-*` in [`docs/qa/BUGS.md`](qa/BUGS.md); the
coverage matrix is [`docs/FEATURES.md`](FEATURES.md). Round 4's report is [`NIGHT-REPORT-4.md`](NIGHT-REPORT-4.md).

---

## Executive summary (two minutes)

**What you asked for, and where it stands**

| # | Your item | Delivered | Look first |
|---|---|---|---|
| 1 | Lean OUTLINE empty | **Done.** Instant syntactic outline on every Lean tab, replaced/merged by the engine's answer; the external engine (other toolchains, i.e. Rokicki at 4.34.1) now answers `documentSymbol` | `docs/status/WP5-O1.md`, `WP5-O1b.md` |
| 2 | Side-by-side Verso blueprint, in `eric-vergo` forks, upstreamable | **Done in the forks** (subverso decl lookup, verso-blueprint: two-column nodes with highlighted Lean source + hovers, folded proofs, sidebar, dark theme, Ready-to-Prove page, reproducible output, source anchors). Verso itself untouched (S2 skipped). Not upstreamed: no PRs, and the plan's rebased `*-upstream` branches / PR drafts were **not** made | `docs/qa/round6/blueprint/*.png` (33 shots), `docs/status/WP5-S3.md`, `WP5-S4.md` |
| 3 | Remove non-HTML blueprint | **Done** (net −2209 lines of product code): reader tab and native work queue gone; the site in an in-app web tab is the blueprint UI | `docs/decisions/WP5-B7-removal.md` |
| 4 | Fast blueprint viewing, IDEIL tracks state | **Done.** Fingerprint of all inputs in 1 ms; an up-to-date Open runs no `lake`/`vbp` and paints in ≈ 0.2–0.35 s; stale sites show at once and rebuild in the background, only changed pages reload, at their scroll. A one-chapter edit still costs **20–46 s** of `vbp` (Lake re-elaboration) | `docs/decisions/WP5-B9-freshness.md` |
| 5 | Visual polish, tabs first | **Done to the record's standard**: 82 VISUAL rows, none open (7 S1, 29 S2, 43 S3 + 3 notes; 2 S3 rows "partly fixed" with reasons) | `docs/qa/round6/VISUAL.md`, `v4/` … `v7/`, `v7/contact-dark.png` |
| 6 | More test coverage | **Done**: a 636-row feature matrix that gates `qa.sh`; GUI stub checks 1762 → 2247; 9 GUI flows with 209 `expect` assertions; 7 golden images; 17/17 mutants killed | `docs/FEATURES.md`, `docs/status/WP5-T1b.md` |
| 7 | VS Code 2026 default dark UI | **Done**: Dark 2026 generated from your installed VS Code 1.145.2 (188 slots, `theme-sync` check), all GUI chrome drawn in points with SF/CoreText text, Codicons, VS Code's floating-card layout | `docs/decisions/WP5-V2-dark-2026.md`, `WP5-V3-chrome.md` |
| + | Rokicki → module system | **Done** on PR #1 (`f160ed7`): 12 → 0 warnings, blueprint statuses identical (58 nodes); CI "Build blueprint site" green; `lake comparator` not run | https://github.com/eric-vergo/Rokicki-s-Constant/pull/1 |
| + | Proofs folded; Noperthedron links as production | Done (S4): `Lean proof [show]` folded; sidebar links GitHub + Upstream only (no paper link, as production) | `docs/status/WP5-S4.md` |

**Verdict: round 5 is done.** F-3 is on main (fast-forward to `382e964`) and R's final regression on its tree
plus R's one fix is green everywhere: `qa.sh` PASS (unit 1076, stub 2310, engine-unit 303, pty 222), engine
301/0, home-leak ×3 clean, mac-smoke PASS (gui-smoke, bundle `--test`, lights, mathlib-check), mac-menu-check PASS,
gui-regress PASS (7 goldens 0 px, idle 0 %); fork suites at their known baselines; the real-project journey on
Rokicki and Noperthedron passes with the bundled app; `/Applications/IDEIL.app` is the final build. Open: the P3
QA8-308 (live-resize stretch) and QA8-303 (unverified), QA8-318 partly, QA8-319's remaining parity rows (l).

**What QA-3 found, and where it stands:** 20 rows. The worst — **QA8-301 (P1): Rokicki and Noperthedron no
longer elaborated** (`unknown module prefix 'Mathlib'`), a regression from F-12 that sat on main from 08:36 until
F-3 reached main (`382e964`, ≈ 18:55) — plus QA8-309 (traffic lights dead with the unified title bar), QA8-302
(short clicks/tap-to-click lost) and QA8-311 (tree cut beside a tall panel) are fixed (`acfb300`, `96a8979`,
`bb66083`, `43440b5`); R re-checked QA8-301 on both real projects with the bundled app (elaboration clean).

**Incidents:** at **16:28 the Mac shut down** — the shutdown dialog was requested from inside a test IDEIL instance
by AppKit while an agent posted a synthetic Cmd-Q through the global HID tap; you restarted it at 16:59. `/tmp`
(test projects, logs, some evidence) was lost; global-tap input is now banned in the tools and agents run under a
no-shutdown rule. Earlier, a keystroke leak between agents led to the GUI-input lock. Details (i).

**Decisions that need you** (j): the **unified title bar** (V4 overrode V3's "native title bar stays"; it caused
QA8-309); Dark 2026 as the default (vs "Dark Modern"); following the installed VS Code's floating-panel look over
the plan's numbers; the four blueprint style questions (text face, chips, header placement, Blueprint Home); the
Lean FRO copyright header on the subverso file; whether to open upstream PRs and in which order.

**Next round (n):** incremental blueprint generation inside verso-blueprint (one-chapter edit 20–46 s → seconds),
upstream PR preparation (subverso → verso-blueprint), the infoview's row model, more than two editor groups,
whole-word/regex find, the open QA-3 P3/P4 rows.

---

## Machine, models and permissions

- **Machine**: Apple M2 Ultra, macOS 26.6.x, 5K display at 200 % (`PASS-3.md` header), CLT 27 with the 26.5 SDK
  fallback (round 4). All three macOS grants for VS Code in place (agents drove real input from the start).
- **Models**: Fable was the overseer only (dispatch, merge, push, acceptance). Every package ran on **Opus** with
  an explicit `model: "opus"` (night log); Eric's amendment let each Opus agent use **one Sonnet subagent at a
  time** for mechanical parts (PLAN-5 "Slots"). Sonnet helpers recorded: R0's mechanical bump (under S1), S3's
  dark-theme CSS sweep, T1's first matrix pass, B7's FEATURES rows / LeanTests pruning, B8's and B9's night-log
  lines, T1b's citation-audit first pass, and the overseer's keep-both resolution of the B9 ↔ V2 conflict in
  `Commands.lean`. Commit trailers `6255726..862ad7c`: 164 commits, 152 `Claude Opus 5.5`, 1 `Claude Sonnet 5.5`,
  11 merges without a trailer.
- **Two worktree slots**, fork packages in the clones `/Users/eric/Github/{verso,subverso,verso-blueprint}`.

## (a) Verdict

**Round 5 is done.** Eric's seven items are delivered (b), F-3's fixes are on main (`382e964`, a fast-forward of
`wt-f3`, which had main merged in at `83083f7`; F-3's acceptance on that tree in `WP5-F3.md`), and R's final
regression on `wt-r` (main + R's hover fix `7012369` + docs) is green in every suite below with no flake. The
real-project journey (Rokicki and Noperthedron in the bundled app under the F-3 guards) passes: clean
elaboration with the outline, an up-to-date blueprint paints 162–166 ms after its 0–1 ms check with no `lake` /
`vbp`, Reveal, node → source, split / detach / dock, and a one-chapter edit rebuilt in the background in 18–27 s
(50 s for the first Rokicki rebuild) with only the changed pages reloaded. `/Applications/IDEIL.app` was replaced
by the final build. What is not done: QA8-308 (live resize), QA8-303 (not verifiable without global input), the
< 10 % CPU target of QA8-318, QA8-319's remaining parity rows, and the upstream preparation S4 did not deliver (j).

**PLAN-5 "Verification (end of round)", item by item** (R confirmed on the final tree):

| Item | Verdict | Evidence |
|---|---|---|
| Every merge: qa.sh, engine, home-leak, gui-smoke, gui-regress, bundle `--test`, mac-menu-check, mac-smoke, mathlib-check | PASS (final tree; table below) | `docs/status/WP5-R.md` |
| Forks: each repo's suite + `lake build`; both sites build from `sbs`; light/dark shots vs `SBS.png` | PASS with pre-existing failures: verso-blueprint browser `6 failed, 92 passed, 94 skipped` (the 6 = the baseline at `4943d33`); subverso full `subverso-tests` cannot run on macOS 26 (dyld); both sites from `sbs` `9971dcf8` (Rokicki 100.6 s, Noperthedron 97.6 s) | `WP5-F12.md` Fork, `WP5-S1.md`, `WP5-S4.md` |
| Outline: 4.34-pinned project fills under the external engine; syntactic outline first | PASS | `WP5-O1.md` (gui-smoke `outline_external_*`), PASS-1 §1 |
| Viewer: Rokicki in a tab, split, detach, dock; node → source; Reveal; TUI viewer jumps back | PASS (real input) | `WP5-B7.md` real-input table, `WP5-B8.md`, PASS-1 §3–6 |
| Freshness: second open runs no `vbp`, paints ≤ 1 s; touching one chapter marks only it stale and reloads in place | PASS (0 `lake`/`vbp` children in 60–80 samples; `done` 185–343 ms) | `WP5-B9.md`, FINDINGS-12 Timings |
| Look: V4 no open rows; coverage check passes; final real-input QA on `/Applications/IDEIL.app` | VISUAL 82 rows none open; coverage PASS (636 rows); QA-3 ran on a `--out` bundle, not `/Applications`; R's journey ran the final bundle (`dist/IDEIL.app`, the same build then installed) | `VISUAL.md`, `feature-coverage.sh`, `FINDINGS-3.md` |

**Final regression (R, on `wt-r` `7012369` = main `382e964` + the hover fix; the later commits are docs and shots;
fast gates rerun on the final head, `WP5-R.md`):**

| # | Command | Tail |
|---|---|---|
| 1 | `lake build --wfail && lake build --wfail ideil-test ideil-gui-test ideil-engine-test` | OK, no warnings (439 + 601 jobs; also `ideil-gui`, `ideil-engine`) |
| 2 | `bash scripts/qa.sh` | `QA PASS (full, 499 s)`: unit 1076, gui stub 2310, engine-unit 303; purity, abbrev-sync, theme-sync ok; feature-coverage PASS; pty Ran 222, OK (skipped=4) (on `862ad7c`: `QA PASS (full, 485 s)`: unit 1074, gui stub 2247, engine-unit 303; purity, abbrev-sync, theme-sync ok; feature-coverage PASS; pty Ran 222, OK (skipped=4)) |
| 3 | `bash tests/engine/run.sh` (+ `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | 301 passed, 0 failed (on `862ad7c`: 298) |
| 4 | `bash scripts/purity-check.sh` | PASS: 38 files under `c/` (`862ad7c`: 35, round 4: 19); 28 of 28 C objects with `-Werror`; F-3 added `c/ideil_gui_mbtn.c`, `c/ideil_gui_inject.m`, `c/ideil_aeguard.c` (test tool), and a `-Werror` check) |
| 5 | `bash scripts/home-leak-check.sh` × 3 | nothing written under HOME ×3 |
| 6 | `bash scripts/gui-smoke.sh` | PASS (661.9 s, 154 shots, t1b flows incl. `t1b_web_noper`; inside mac-smoke) (on `862ad7c`: PASS, 755 s; `t1b_web_noper` skipped: no `/tmp/noper5` at the time) |
| 7 | `bash scripts/gui-regress.sh` | PASS (148 s): 7 goldens 0 px; idle CPU 20 ms in 10 s (0 %) |
| 8 | `bash scripts/mac-smoke.sh` | MAC SMOKE PASS (792 s; native-test 20/20, rt-test IDENTICAL, lights-check PASS) |
| 9 | `bash scripts/mathlib-check.sh --reuse-preflight` | MATHLIB CHECK PASS (embedded + external; inside mac-smoke) |
| 10 | `bash scripts/mac-menu-check.sh` (dist, `/Applications`) | PASS on `dist/IDEIL.app` (frontmost, sidebar, save, quit) (F-3's traffic-light check runs in `mac-smoke.sh`) |
| 11 | `bash scripts/bundle-app.sh --dmg --install` | OK: `dist/IDEIL-0.0.1-arm64.dmg` (113 MB), `/Applications/IDEIL.app` replaced at 19:47 (round-4 build of 11-09 → this tree; launched isolated, quit by the in-process red-light press) |
| 12 | `bash scripts/feature-coverage.sh` | PASS: 645 rows, 612 covered, 0 none, 33 n.a.; registry 140 commands, 128 menu entries, 95 keys, 14 config keys, 75 env vars (on `862ad7c`: 636 rows) |
| 13 | language bar (Lean %, C %, ObjC %) | Lean 95.9 %, C 2.4 %, Objective-C 1.7 % (bytes of tracked `.lean .c .h .m` outside the `.gitattributes` vendored paths; round 4: Lean 97.4 %) |
| 14 | fork suites (verso-blueprint `lake test` + test blueprints; subverso harness) on the final `sbs` (heads unchanged: verso `304b8561`, subverso `7202fb6`, verso-blueprint `9971dcf8`) | verso-blueprint `lake build` + `lake test` exit 0, test blueprints: panel regression OK, browser 6 failed / 92 passed / 94 skipped (the baseline 6); subverso `lake build` OK, harness without the dyld-blocked demo sections OK (full suite: the known dyld failure); verso `lake build` OK (after removing Finder `.DS_Store` files in the clone, and one rerun: a first-build race in its subproject test) and `lake test` 766 passed / 0 failed; both sites rebuilt from `sbs` (exit 0 ×2 each) |

## (b) What Eric asked for → what was delivered

### 1. Lean outline (O1, O1b, F-12, F-3)

- **Cause** (PLAN-5 Findings): the external engine (`Ideil/Engine/External.lean`) had no `symbols`, and the
  bridge, `RunChrome.kick`, `View.drawOutline` and `EngineMain` all refused external symbols.
- **Delivered**: `External.symbols` (`textDocument/documentSymbol`, both LSP result shapes); a comment/string-aware
  syntactic scanner `Ideil/UI/OutlineLean.lean` (39–42 ms on 50k lines) shown at once on every Lean tab (read-only,
  `engine: off`, external) without blocking the engine's request; O1b merges scanner-only rows (Mathlib `lemma`,
  declarations inside `mutual`, which Lean 4.35's server omits) into the engine answer (`Outline.mergeLean`);
  F-12 re-anchors engine rows to the current text after an edit (QA8-101); `ideil-engine --engine external
  --symbols` prints the outline. Paths with a space and an apostrophe work (checked, covered).
- **Where to look**: `docs/decisions/WP5-O1-outline.md` (decision 9 = O1b); gui-smoke shots
  `outline_external_{syntactic,engine}.png` (in `/tmp`, not committed); `docs/qa/round6/qa12/qa12_o1_undo_strip.png`.
- **Gaps**: Lean's server reports `section` as a namespace (Ctrl-T labels `Lemmas` as `namespace`; FINDINGS-12
  rough edges); known scanner/engine differences (`end B` after `namespace A.B`, `open X in`, `s!"{"a"}"`,
  multi-line `@[…]`). Other external-engine features (hover, definition, references, semantic tokens, completion,
  rename, code actions, structured goals) are still not implemented (costed table in the O1 decision). Terminal
  Ctrl-T on a file whose header fails showed `No symbols` (QA8-307, fixed by F-3 `f354b02`).

### 2. Side-by-side Verso blueprint (S1, S3, S4, B9/F-12 fork fixes; S2 skipped)

- **Delivered in the forks** (details in (c)): subverso `Module.findDecl?` (declaration source by name, with
  hovers and range); verso-blueprint two-column nodes (statement + folded `Proof [show]` left, highlighted Lean
  source with type/docstring hovers right, `Lean proof [show]` folded), status glyph in the title row, slate-blue
  sidebar (Blueprint Home, numbered chapters, current bold, nested sections, configured links, ☀/☾ switch and the
  style switcher at the foot, folded status legend), dark theme with contrast tests (all ≥ 4.5:1; measured ≥ 4.76),
  "Ready to Prove" page, `--reproducible` (two builds byte-identical), `data-lean-decls` / `data-lean-source`
  anchors and `lean:decl/<Name>` links, a readable dependency-graph start scale, narrow-pane fixes.
- **Where to look**: `docs/qa/round6/blueprint/` (33 PNGs: `noper-cayley-{light,dark}-1440`,
  `rok-sbp-light-1440-proofs-open`, `noper-hover-dark-1440`, `noper-ready-*`, `noper-legend-dark-1440`,
  `rok-sbp-print`, B9's `b9-noper-*-{before,after}-light`, F-12's `f12-wk-*` WebKit shots); in the app:
  `docs/qa/round6/viewer/` (11 shots), `qa3/qa3_blueprint_side_by_side.png`.
- **Honest gaps** (S4 "Remaining gaps vs SBS.png"): text face is KaTeX_Main (Computer Modern), not SBS.png's
  Times-like serif; muted relation chips (`uses N`, `used by N`, `✓ L∃∀N`) stay in the title row; per-card path
  caption and `Lean proof [show]`; title + search in the sidebar top (SBS.png has no search); fit-to-view graph
  keeps Graphviz pastel fills in dark; Verso's prev/next wrap at 820 px; Verso's `find/` page is titled "No name
  provided" (needs a verso change); print still shows `[show]`; formula fitting needs JS. S3's screenshots listed
  in `WP5-S3.md` (`docs/qa/round6/s3/`) were **not committed** (the round-6 shots were git-ignored until S4 added
  the `blueprint/` exception) and their `/tmp` originals are gone. **Not done from PLAN-5 §S4**: the `*-upstream`
  branches rebased onto current upstream, `docs/qa/round6/SITES.md`, and the PR text drafts
  `docs/plan5/upstream-prs.md` (none exist; `WP5-S4.md` records four visual review rounds and none of these three deliverables).

### 3. Non-HTML blueprint removed (B7)

- Gone: the reader tab (`DocKind.blueprint`, `Project/{Blueprint,Html}.lean`, `UI/{Blueprint,BlueprintSite,
  RunBlueprintDoc}.lean`), the native work queue (`UI/WorkQueue.lean`, the panel tab, `workQueueRefresh`),
  `Blueprint ▸ Open Reader`, their tests, scenarios 88 and 90, GUI scripts `blueprint_reader_mouse` /
  `work_queue_mouse`. `Ideil/`+`IdeilGui/`+`c/`: +285 −2494 (net −2209); all files +731 −3364.
- **Replacements**: `Blueprint: Work Queue` → **`Blueprint: Ready to Prove`** (same constructor
  `blueprintWorkQueue`; opens the fork's page in the web tab; message on sites without it); Reveal's manifest
  fallback moved to `Ideil/Project/BlueprintManifest.lean` (~65 lines). Kept: Sorry Tracker, Build / Build and
  Serve / Stop / Cancel, the status item.
- B7 also fixed what real sites showed: Cmd-F in a page (new in-page find bar `c/ideil_gui_webfind.m`), a stable
  server port per site (so a page's light/dark choice survives restarts), Reveal inside a `section`, no infoview on
  web tabs; and T5-01 (UTF-8 BOM ate line 1 of theme.conf / session / UI config).

### 4. Fast blueprint viewing (B8 viewer + B9 freshness)

- **Viewer (B8)**: web pages are tabs of the main window (`WKWebView` child views, `DocKind.web`), one per visible
  group (two side by side in a split), detach to a window and dock back (same view, history kept), served in
  process (`Ideil/Project/Serve.lean`, `c/ideil_net.c`; no python grandchild), `lean:decl/…` jumps (into the other
  group when split), **Reveal in Blueprint**, menu keys routed while a page is focused, the terminal `ideil` opens
  `ideil-gui --viewer <url>` and receives jumps over its stdout. The round-4 web window `c/ideil_gui_web.m` is gone.
- **Freshness (B9)**: see (e). Up-to-date Open: `check fresh in 1 ms: 66 files, 200 stat, 0 read`
  (Noperthedron), page `done` +343 ms, no `lake`/`vbp` child in 80 samples (`WP5-B9.md`); QA-2: 228 ms (Rokicki),
  185 ms (Noperthedron); QA-3: 199 ms.
- **Gap**: a stale rebuild is still a full `lake exe vbp build`: 20–46 s per edit (B9 table), 60.5 s / 69.3 s
  measured by QA-2 / QA-3 on Rokicki. Only incremental generation inside verso-blueprint can fix that (n).

### 5. Visual polish, tabs first (V1, V3, V4–V7)

- Tabs: connected tabs with caps and shoulders (VIS-001/002), hover pills, natural widths, tab strip scrolled by
  points with a 3 pt overlay scrollbar that drags and fades (VIS-024/045/075), always shown, per group, file icons
  in Seti colours, dirty dot ↔ ×. Then every other surface: the review log `docs/qa/round6/VISUAL.md` has 82 rows
  (VIS-001…054, 060…087), all fixed or noted, none open.
- **Look first**: `docs/qa/round6/v4/00_tabs_before_after.png` (V3 / V4 / VS Code), `v4/01_tabs.png`,
  `v7/contact-dark.png` / `contact-light.png` (29 surfaces × sizes × themes), `v6/01_infoview.png`,
  `v7/01_tree_input.png`.
- **Gaps**: see (m).

### 6. Test coverage (T1, T1b; every package)

See (f). Headline: `docs/FEATURES.md` (636 rows, gate in `qa.sh`), stub 1762 → 2247, pty tests 208 → 222,
scenarios 104 → 113, GUI step scripts 30 → 62 files, 9 assertion flows (209 expects), 7 goldens, 17 mutants killed.

### 7. VS Code 2026 default dark UI (V1–V3)

- **Theme**: Dark 2026 (P0 found that VS Code's 2026 default is "Dark 2026" = `2026-dark.json`, which includes
  Dark Modern) generated by `scripts/gen-theme-vscode.py` from the installed VS Code 1.145.2 into
  `Ideil/UI/ThemeVsCode.lean`; 188 slots (114 new); presets Dark 2026 (default), Dark Modern, Light 2026, Dark+,
  Dark (16 colours), Light+; no colour constants left in `c/` or `IdeilGui/Raylib.lean`; `theme-sync` qa stage.
- **Chrome**: pixel primitives (V1), the whole window composed of VS Code 1.145.2's floating cards (V3), CoreText
  text and icons, SDF anti-aliased shapes and soft shadows, one unified title row (V4), editor popups / pane sizes
  in points / pixel pages (V5), the remaining surfaces (V6, V7). Editor font Menlo 12/18 (VS Code macOS defaults).
- **Gaps**: no minimap (your decision); the editor text, terminal, infoview code rows and Build output stay
  monospace cell grids (as VS Code's contents); remaining differences (m).

### Later asks

- **Rokicki on the module system** (R0b): done, PR #1 (see (c)).
- **Proofs folded behind the toggle**: confirmed and kept (S4).
- **Noperthedron links as in production**: S4 fetched the production site; GitHub → `ejgallego/verso-noperthedron`,
  Upstream → `jcreedcmu/Noperthedron`, no Paper entries (production links none). Local-only edit in `/tmp/noper5`.
- **One Sonnet subagent per Opus agent**: in PLAN-5 and followed (list above).
- **Never shut down the machine**: added after 16:28 (i); in every agent brief since ≈ 17:05.

## (c) The forks

Clones `/Users/eric/Github/{verso,subverso,verso-blueprint}`, `origin` = `eric-vergo/<repo>`, `upstream` =
`leanprover/<repo>` (`docs/decisions/WP5-forks.md`). Integration branch `sbs` (only merges), feature branches
`feat/<slug>` / `fix/<slug>` off the base (the plan's `sbs/<feature>` is impossible next to a branch `sbs`). Nothing
pushed to `upstream`, no PR anywhere upstream. Test projects use the forks by **three root requires** (they win
over verso-blueprint's own):

```lean
require subverso from git "https://github.com/eric-vergo/subverso" @ "sbs"
require verso from git "https://github.com/eric-vergo/verso" @ "sbs"
require VersoBlueprint from git "https://github.com/eric-vergo/verso-blueprint.git" @ "sbs"
```

then `~/.elan/bin/lake update VersoBlueprint verso subverso` (selective: Mathlib keeps its revision).

| Repo | Base (`sbs` created at) | `sbs` head now | Branches |
|---|---|---|---|
| verso | `304b8561` = tag `v4.35.0` | `304b8561` (untouched: S2 skipped) | — |
| subverso | `892d6dc5` = tag `verso-v4.35.0` | `7202fb62` (merge of `feat/declaration-source`) | `feat/declaration-source` `d94447bb` |
| verso-blueprint | `4943d333` = `upstream/v4.35.0` (default dev branch) | **`9971dcf8`** (F-12) | below |

`sbs` history of verso-blueprint (the heads the night log names): `38d19b5d` (S3) → `6ee570aa` (S4 r1) →
`efd1827d` (r2) → `e208064e` (r3) → `2e8337b9` (S4 final) → `bd847a90` (B9 fixes) → `9971dcf8` (F-12 fixes).

| verso-blueprint branch | Head | Commits / what (one line) |
|---|---|---|
| `feat/lean-source-anchors` | `a9e965e9` | `3e68db05` `data-lean-decls` on node roots, `data-lean-decl` + `data-lean-source` on declaration rows, `lean:decl/<Name>` links (shown only under `<html data-lean-links>`); `a9e965e9` docs: pages emit only `lean:decl` links |
| `feat/reproducible-output` | `5d38ff01` | `--omit-build-time`, `--omit-git-metadata`, `--relative-source-paths`, `--reproducible` |
| `feat/side-by-side-nodes` (stacked on anchors) | `426e3485` | `499644a2` chore: require subverso `eric-vergo` @ `feat/declaration-source` (`d94447b`); `cd8e9e7f` two-column nodes; `352a8ecb` browser test; S4 `301aeb25` typography/title row/Lean column, `a6d1e87f` widths, `7d56e32c` formula fitting, `a6d8fbab` test, `97c4c7ea` legend face; B9 `0d90f351` one-column card for nodes without Lean; F-12 `426e3485` hover width and folded-proof gap in narrow panes |
| `feat/dark-theme` | `54e26cc5` | `3ead54a9` (Sonnet) + fix `0142c31e`; `54e26cc5` dark contrast browser test |
| `feat/sidebar` | `d8e32969` | `b6967a68` sidebar; `a03c61b6` nesting, header in sidebar, controls in foot; `570ad028` upward foot panels; B9 `d8e32969` foot contrast |
| `feat/work-queue-page` | `fe37a2b8` | `ce29fd68` Ready to Prove page; `54bdbac0` statement text; `fe37a2b8` link/meta style |
| `fix/source-link-owner` | `656bdf13` | the panel check derives `<owner>/<repo>` from `origin` (fixes the baseline panel FAIL on any fork) |
| `fix/graph-viewport` | `ff0fb016` | large graphs start at a readable 0.5 px/pt, `clickDistance(6)`, canvas ≥ 60 % vh |
| `wip/sbs-proj`, `wip/sbs-rok` (local only) | `6ee570aa` | S3's path-override checkouts, unused |

**Test status** (`WP5-F12.md` on `9971dcf8`): `scripts/lean-low-priority lake test` exit 0; test blueprints: panel
regression OK, browser **6 failed, 92 passed, 94 skipped** — the 6 are the pre-existing failures at the base on
this Mac (slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped uses alignment); every
fork package was held to "no new failures"; the new browser tests (sidebar, side-by-side, dark, work queue, graph,
narrow hover) pass. On macOS the fork's scripts need GNU coreutils and bash ≥ 4 first in `PATH`
(`/opt/homebrew/opt/coreutils/libexec/gnubin:/opt/homebrew/bin`). subverso: `lake build` (repo toolchain
`v4.29.0-rc7`) OK with the new compile-time `DeclSources` checks; the full `lake exe subverso-tests` fails at its
first step on macOS 26.6 (dyld refuses the Lean 4.3/4.8/4.10 demo binaries — pre-existing; upstream CI pins macOS
15); the harness without those demo sections passes on 4.29-rc7 and 4.35.0; demodulized builds on 4.8.0 and 4.3.0
OK; other CI toolchains not run locally. R re-ran the suites on the final heads (unchanged since F-12): same
results, and verso's own `lake build` / `lake test` (766 passed) on its untouched `sbs` (`WP5-R.md` step 3).

**Licence finding** (P0, not resolved): verso and subverso are Apache-2.0; **verso-blueprint has no LICENSE file in
any commit** and GitHub detects none, while all 110 `src/` files say "Released under Apache 2.0 license as described
in the file LICENSE". An upstream issue would need your approval.

**Before any upstream PR** (WP5-forks.md, WP5-S3-side-by-side.md, WP5-S1.md):
1. Order: **subverso** `feat: look up a declaration's highlighted source by name` → (its release tag) →
   **verso-blueprint** PRs; anchors before side-by-side (stacked); reproducible, dark-theme, sidebar,
   work-queue-page, `fix/graph-viewport`, `fix/source-link-owner` are independent.
2. Replace `499644a2` (the subverso pin to `eric-vergo` @ `feat/declaration-source`, also in the
   `preview_runtime_showcase` fixture manifest) by a plain subverso version bump once released.
3. No `eric-vergo` URL may remain in a lakefile or manifest; test-project edits never leave `/tmp`.
4. Copyright header of subverso's new `src/SubVerso/Module/Decl.lean`: `Copyright (c) 2026 Lean FRO LLC`, author
   Eric Vergo (repo convention) — **needs your confirmation**.
5. Rebase onto current upstream (verso `main` was `6c2396a` on 2026-11-09; subverso `main` `c3bb7ecf` in the clone)
   and write `This PR …` bodies (`python3 -m scripts.blueprint_harness prepare-pr`) — not done this round.
6. verso asks contributors to talk to David Thrane Christiansen first (relevant only if a verso change is ever
   needed, e.g. the `find/` page title).

**Rokicki PR #1** (`eric-vergo/Rokicki-s-Constant`, `lean-4.35` → `main`, open, not draft; checked with `gh pr
view` at 17:50): head `f160ed7` "Port the library and the comparator files to the Lean module system" over `ce1c6c1`
(bump: toolchain 4.35.0, VersoBlueprint `4943d333…` SHA, Mathlib `v4.35.0`, Mathlib still last) and `7295f60`
(README). No Lean source change was needed for the bump. The port (R0b): `module` + `public import` /
`@[expose] public section` in the library and both comparator files, one new import
(`Mathlib.Analysis.SpecialFunctions.Pow.Deriv`), blueprint chapters stay non-module (VersoBlueprint is not a module
at this version); `lake build` 0 warnings (was 12), `#print axioms rho_irrational` = `[propext, Classical.choice,
Quot.sound]`, blueprint statuses identical (58 nodes, 82 linked declarations). CI: "Build blueprint site" SUCCESS,
"Deploy to GitHub Pages" skipped. **`lake comparator` was not run** (no `comparator.json`, no `bwrap` on macOS; the
`--inadvisably-no-sandbox` flag was refused by the session's permission policy). Your call: merge.

## (d) Packages

Model: all Opus (explicit). Tests at merge are the package's acceptance on the merged state (status file; the night
log where the status file has the branch state only). "stub" = `ideil-gui-test`, "pty" = pty suite tests.

| Pkg | Merge into main | One line | Tests at merge |
|---|---|---|---|
| P0 | `97e8eb8` (11-09 18:57) | forks' `sbs`, WP5-forks.md, Noperthedron recipe, PLAN-5 | — |
| R0 | docs `efd2964` (19:29) | Rokicki → 4.35.0, PR #1 (Sonnet under S1) | Rokicki `lake build` 0, `vbp build` 0 (179 s) |
| S1 | docs `efd2964` | subverso `Module.findDecl?`; `sbs` `7202fb6` | subverso build + harness OK (above) |
| O1 | `7069e5f` (19:43) | external `documentSymbol`, syntactic Lean outline | unit 1073, stub 1791, engine-unit 303, pty 209, engine 292, gui-smoke 110 shots |
| R0b | `5efef23` (20:58) | Rokicki module-system port, PR #1 `f160ed7` | Rokicki 0 warnings |
| O1b | `5efef23` | scanner-only declarations merged into the engine outline | stub 1802, pty 209 (1 load timeout, 3/3 alone), engine 292 |
| S3 | `d25ce61` (21:01) | six verso-blueprint branches, `sbs` `38d19b5d` (one Sonnet for the dark CSS) | fork `lake test` 0; browser 6 failed / 72 passed (baseline) |
| S4 | `34129a3` (22:06) | four visual rounds on both sites; `sbs` `2e8337b9`; 17 committed shots | fork browser 6 failed / 86 passed (baseline) |
| B8 | `4a879bb` (22:58) | in-app web tabs, detach/dock, in-process server, jumps, Reveal, terminal viewer | unit 1073, stub 1874, pty 211, engine 292, gui-smoke 116 shots |
| T1 | `82733e3` (23:10) | `FEATURES.md` (566 rows), `feature-coverage` qa stage, gap tests, T5-01 filed | stub 1836, pty 214 |
| V1 | `1bc6af5` (00:41) | pixel primitives, SF Pro, Codicons, Menlo 12/18, status bar 22 pt band | stub 1906, pty 211, engine 292, gui-smoke 117 shots |
| B7 | `e4a55b5` (02:10) | reader + native work queue removed; Ready to Prove; real-site viewer fixes; T5-01 | stub 1824, pty 215, engine 292, FEATURES 575 |
| V2 | `51a798f` (03:22) | Dark 2026 default from VS Code 1.145.2, 188 slots, six presets, theme-sync | unit 1074, stub 1875, pty 215, engine 292, FEATURES 581 |
| B9 | `716f7d7` (04:40) | freshness: fingerprint, background rebuild, in-place reload, rebuild on save; fork `bd847a90` | stub 1961 / pty 216 / FEATURES 588 (night log, merged state); status file (branch): stub 1909–1910, FEATURES 582, 120 shots |
| QA-1/2 | `4d85c02` (05:40) | real-input pass: 103 items, 13 findings, 4 fork defects | — |
| V3 | `ac60c74` (07:15) | all GUI chrome in pixels after the floating-card look; named targets | unit 1074, stub 2035, pty 216, engine 292, FEATURES 606 |
| F-12 | `c366083` (08:36) | QA8-1xx/2xx fixes (QA8-206 documented); fork `9971dcf8` | stub 2078, pty 217, engine 299, FEATURES 606 |
| V4 | `b29b139` (10:03) | review vs VS Code: CoreText, SDF shapes, unified title row, connected tabs; VISUAL 47 rows | stub 2093, pty 217, engine 298, FEATURES 613 |
| V5 | `f8e67fd` (12:34) | hover/suggest in pixels, pane sizes in points, tab-strip pixel scroll, icon gaps; VISUAL 54 | stub 2124, pty 217, engine 298, FEATURES 622 (full gui-smoke left to T1b) |
| T1b | `c72a60b` (13:28) | `expect`/`probe`/`web` steps, 9 flows / 209 expects, 7 goldens, mutation 17/17, gui-drive watchdog fix | unit 1074, stub 2158, pty 222, engine 298, FEATURES 622 (591 covered, 31 n.a.) |
| V6 | `39a9e0a` (14:31) | remaining cell surfaces in pixels, hover above-first, point-exact infoview, toasts, tooltips, `IDEIL_GUI_SCALE=1`; VISUAL 74 | stub 2207, pty 222, engine 298 |
| QA-3 | `46b955f` (15:51) | real-input pass over the rebuilt GUI: 125 items, 20 findings | — |
| V7 | `862ad7c` (ff, 17:41; main merged into `wt-v7` at `7d4526d`) | inline tree input, point-exact split, image checkerboard, search twisties, theme sample, web find bar; VISUAL 82 | unit 1074, stub 2247, pty 222, engine 298 (acceptance rerun after the restart) |
| F-3 | `382e964` (fast-forward ≈ 18:55; main merged into `wt-f3` at `83083f7`) | QA8-3xx fixes (17 fixed, 1 likely, 1 partial, 1 open), the shutdown guard, Trash | unit 1076, stub 2307, engine-unit 303, pty 222, engine 301, mac-smoke PASS (`WP5-F3.md`) |
| R | `wt-r` (this report) | final regression, QA8-321 (stale hover pill) fixed, real-project journey, install | unit 1076, stub 2310, engine 301, all suites PASS (`WP5-R.md`) |

**S2 skipped** (overseer decision, night log 22:05): S2 was "verso: dark theme + toggle for VersoManual". Everything
it would have given was achieved inside verso-blueprint (its own `prefers-color-scheme` rule, `data-theme`,
switch, `localStorage["verso-theme"]`, no-flash head script), and verso asks for discussion before contributions;
so the verso fork is untouched (`sbs` = base) and no verso PR is needed for the blueprint work.

## (e) Features and behaviour reference

### Outline

- Lean tabs: scanner rows at once (`symbolsSyntactic`), engine answer replaces / is merged; files above 10 000
  lines re-scanned at most every 250 ms; empty engine answer keeps the scan; non-text tabs show nothing (QA8-102).
- External engine answers `documentSymbol`; other external refusals unchanged.

### Web tabs and the viewer

- Commands: `Blueprint: Open` (web tab, served; builds first if no site), `Open in Web View`, `Open in Browser`,
  **`Blueprint: Reveal in Blueprint`** (Blueprint menu, editor context menu on Lean files, palette),
  **`Blueprint: Ready to Prove`**, **`View: Move Web Page to New Window`** (`⧉ Detach`), **`View: Dock Web Page`**,
  `View: Close Web View` (closes the active web tab), `View: Open URL in Web View…`, Go ▸ Open Documentation (a web
  tab). Toolbar `◀ ▶ ⟳ │ url │ Lean │ Open in Browser │ ⧉ Detach` (pixels since V4); detached window `◀ ▶ ⟳ Lean
  Dock`. Web-tab context menu (F-12): Close, Close Others, Open to the Side, Move to Other Group, Move to New Window.
- Keys with a page focused: Cmd-C/V/X/A/Z/Shift-Z to the page; **Cmd-F** = in-page find bar (n of m, Enter /
  Shift-Enter, Esc; folded proofs not searched; styled as the editor's find widget since V7); Cmd-W, Cmd-P,
  Cmd-Shift-P, Cmd-B and other IDEIL keys as in the editor; Cmd-Q/H/M/, to the menu bar.
- Server: in process on `127.0.0.1`, preferred port 41000–48999 from the root's hash (stable origin).
- Failed loads (QA8-107): URL kept, `Cannot load <url>: <reason> (⟳ tries again)`, error page.
- Web data: WebKit's persistent store for the app; a **non-persistent store whenever `IDEIL_CONFIG` is set**
  (QA8-109). Web tabs are not saved in sessions.
- Terminal: `ideil-gui --viewer <url>` when `launchctl managername` is `Aqua`; else the browser with a message.
- Env: `IDEIL_VIEWER=off|force`, `IDEIL_GUI_BIN`, `IDEIL_WEB_TRACE=1`.

### Freshness (B9, `docs/decisions/WP5-B9-freshness.md`)

- **Fingerprint**: 64-bit `ByteArray.hash` (the hash Lake's traces use; not SHA-256) of (1) global inputs —
  `lean-toolchain`, `lake-manifest.json`, `.lake/package-overrides.json`, the root lakefile and every path
  package's lakefile, IDEIL's generator flags, a format tag `ideil-b9-fingerprint-1`; (2) sources — the generator
  file and the transitive closure of its imports **inside the workspace** (root, `srcDir`s, path packages);
  external imports are covered by the manifest. Outputs `total`, `global`, `top` (generator + document module) and
  per-chapter hashes (each workspace import of the document module). Prefilter: size + mtime (s, ns) per file; an
  unchanged project costs one `stat` per input and reads nothing. Source bytes, not Lake traces (deviation: traces
  describe the last build, not an unbuilt edit).
- **States** (verdict): `missing`, `fresh`, `fresh (adopted)` (site built outside IDEIL, newer than every input),
  `stale (all)` (global/top changed, no record, an input outside every chapter), `stale [chapters]`, plus
  `building` in the UI. Status item `▤ blueprint :<port> · rebuilding: Cayley, Main` / `stale: …` / `rebuild failed
  (exit N)`; in-page banner `#ideil-bp-banner` (click to hide); status menu with the stale chapters, Rebuild Now /
  Cancel Build, Rebuild (force), Open, the rebuild-on-save switch.
- **Behaviour**: Open shows the site at once and checks; Build skips `vbp` when fresh (the panel says so);
  background rebuild leaves the Build panel alone; reload only of tabs whose page bytes changed (the bridge hashes
  every `.html` before and after), scroll restored; **rebuild on save** of a `.lean` / Lake file **while the site is
  served**, 2 s debounce, one queued check, builds never overlap; Cancel / quit end it; `Blueprint: Rebuild (force)`
  ignores the fingerprint; `--reproducible` passed when the project's VersoBlueprint has it (otherwise every rebuild
  changes the home page); `--delay-html-*` / `--resume-html-*` investigated, not adopted.
- **Settings**: config key `blueprintAutoRebuild` (default on; `Blueprint: Toggle Rebuild on Save`);
  `IDEIL_BLUEPRINT_CACHE=<dir>|off`; `IDEIL_BLUEPRINT_REPRODUCIBLE=off`; `IDEIL_BLUEPRINT_TRACE=<file>`;
  `ideil --blueprint-status <folder>`.
- **Cache location**: `hex(hash(realpath)).json` in `IDEIL_BLUEPRINT_CACHE`; unset: `IDEIL_CONFIG=off` → memory,
  `IDEIL_CONFIG=<file>` → `<its dir>/blueprint-cache/`, else `~/Library/Caches/ideil/blueprint/` (macOS),
  `$XDG_CACHE_HOME/ideil/blueprint/` or `~/.cache/ideil/blueprint/`. Never under `~/.config/ideil`.
- **Known limits**: edits inside `.lake/packages` git checkouts without a manifest change; options from another
  command line; non-Lean assets read at run time; a same-size edit with a restored mtime (QA8-206; remedy Rebuild
  (force); `ctime` would close it but `Ideil.Rt.IO.stat` has none); the chapter map is coarse where modules are
  shared (reloads use page hashes instead); the terminal's viewer is not reloaded.

Measured (B9 decision; M2 Ultra, ±30 % under other agents' load; fp = fingerprint):

| Case | Noperthedron verdict / fp / rebuild / pages changed | Rokicki verdict / fp / rebuild / pages |
|---|---|---|
| unchanged open | fresh, no vbp / 1 ms, 0 read / — | fresh / 1 ms / — |
| touch (same bytes) | fresh / 1 ms, 1 read | fresh / 2 ms |
| unrelated file (README) | fresh / 1 ms | fresh / 1 ms |
| one chapter's text | stale [Cayley] / 2 ms / 27.0 s / 3 | stale [PartialSums] / 2 ms / 41.5 s / 3 |
| one Lean proof body | stale [8 chapters] / 2 ms / 34.7 s / 2 | stale [4 chapters] / 1 ms / 45.9 s / 3 |
| one Lean statement | stale [8 chapters] / 1 ms / 21.0 s / 1 | stale [4 chapters] / 1 ms / 20.3 s / 2 |
| `lake-manifest.json` whitespace | stale (all) / 1 ms / 11.9 s / 0 | stale (all) / 1 ms / 15.1 s / 0 |
| no-op `vbp build` (reference) | 10.6 s | 14.7 s |

QA-2 (FINDINGS-12): first adoption of an outside-built site 8 ms (Rokicki, 19 files read) / 38 ms (Noperthedron, 66);
save → check 2.0 s; background rebuild after a chapter-prose edit 60.5 s (Rokicki, first record, apostrophe path) /
21.5 s (Noperthedron, 2 pages reloaded, scroll kept); failing rebuild 13.6–13.8 s. QA-3: save → check 3 ms →
rebuild 69.3 s (Rokicki, 4 chapters stale).

### Theme

- Presets (View menu): **Dark 2026 Theme** (default; `Preferences: Dark 2026 Theme (Reset)`), **Dark Modern**,
  Dark+ (`Preferences: Dark+ Theme`), Dark (16 Colours), Light+, **Light 2026**, Custom Theme (theme.conf; now
  re-read on the command, QA8-110). The terminal (truecolour) starts in its own Dark 2026.
- 188 slots (74 → 188; new group *Terminal*); keys ≤ 24 characters; `#RRGGBBAA` blended onto the role's base for
  cells, raw alpha kept for pixel ops; pre-V2 `theme.conf` (74 keys) loads unchanged.
- Generator `scripts/gen-theme-vscode.py` → `Ideil/UI/ThemeVsCode.lean`; `--check` = qa stage `theme-sync` (SKIP
  without VS Code). Table in `docs/THEMES.md` (unit-checked). Deviations from PLAN-5's table (numbers `#B5CEA8`,
  attributes `#569CD6`, info `#59A4F9`, the `trailingWsBg` typo) in `WP5-V2-dark-2026.md`.

### Chrome (V1, V3–V7)

Layout metrics (points; `docs/decisions/WP5-V3-chrome.md`, measured on one capture of VS Code 1.145.2 and its
workbench bundle; PLAN-5's 35/48 numbers were the classic workbench):

| Metric | Value | Source |
|---|---|---|
| Title bar | 32 | capture; JS `DEFAULT_HEIGHT=32` |
| Card gap / margin | 4 | CSS `--modern-ui-floating-card-margin` |
| Card border, radius | 1, 8 (`#2A2B2C`) | capture; `cornerRadius.large` |
| Activity bar card | x 4, w 44; items 44; icons 24 | capture; `FLOATING_ACTIVITYBAR_WIDTH=36` + lane 8 |
| Tab strip | 32 | `EDITOR_TAB_HEIGHT.modernUI` |
| Tabs | padding 8, icon 16 + 6, label 13, actions 28 (close 16 in 20) | capture |
| Breadcrumbs | 22; icon 16 + 3 (V5: 16 + 6), text 13 | `BreadcrumbsControl.HEIGHT` |
| Side bar title / panel header | 35 | `TITLE_HEIGHT`, `HEADER_HEIGHT` |
| List / tree row, section header | 22; indent 8; twistie 16 | `ITEM_HEIGHT` |
| Status area | 28 (items 22) | CSS `.part.statusbar` + floating padding |
| Panel tabs | pills 24 r4, 13 pt title case | capture (1.145.2 draws no uppercase 11 / accent edge) |
| Scrollbars | editor 14, lists 10; tab strip 3 | `verticalScrollbarSize`; V5 |
| Sash | 4 (= card gap) | `--vscode-sash-size` |
| Quick pick | 600 wide, r12, rows 22 r3, input 26 r6 | `MAX_WIDTH`, `cornerRadius.xLarge` |
| Context menus | rows 24, container r8, selection r6 | `.monaco-menu` |
| Find widget | 419 × 33 (66 with replace), 14 from the right | find widget CSS |
| Dialog / toast | 480 r8 / 450, 7 from the right | CSS |
| Editor font | Menlo 12 / 18, cursor 2 | VS Code macOS defaults |
| UI font | SF (CoreText) 13 / 12 status / 11 bold section headers; weights 400/600/700 | V4 text decision |

- **Named targets** (`Ideil/UI/PxTargets.lean`): every clickable chrome item by name (`tab:<name>`, `tab.close:…`,
  `tree:<label>`, `status:<what>`, `panel.tab:<label>`, `activity:<…>`, `title.<…>`, `pick.row:<k>`,
  `menu.item:<title>`, `find.<…>`, `dialog.button:<label>`, `hover`, `suggest.row:<k>`, `panel.twistie:<name>`,
  `split.sash`, …), written to `$TMPDIR/ideil-gui-targets-<pid>.txt`; script steps `mouse <kind> @<name>`,
  `move @<name>`, `@!target` (press without a hover first), `@text:` / `@chrome:`; `mac-drive.sh target /
  clicktarget / targets`.
- **Fallback / test env vars**: `IDEIL_PX_CHROME=off` (the cell GUI; named targets then do not exist),
  `IDEIL_UI_TEXT=stb` (V1's stb text path), `IDEIL_TITLEBAR=native` (native title bar + IDEIL's row, V3's
  layout), `IDEIL_CODICONS` (glyphs as text without Codicons), `IDEIL_GUI_SCALE=1` (1x backing store on a Retina
  display), `IDEIL_GUI_UNFOCUSED` (inactive-window look in shots), `IDEIL_VIEWER`, `IDEIL_GUI_BIN`,
  `IDEIL_BLUEPRINT_CACHE`, `IDEIL_BLUEPRINT_REPRODUCIBLE`, `IDEIL_BLUEPRINT_TRACE`, `IDEIL_FAKE_LAKE_LOG`
  (tests). All 12 are new this round (grep of `6255726` vs `862ad7c`). F-3 adds `IDEIL_GUI_INJECT`,
  `IDEIL_DRIVE_POST`, `IDEIL_DRIVE_PID`, `IDEIL_DRIVE_DRYRUN`, `IDEIL_QUICKOPEN_IGNORED=show`, `IDEIL_TRASH`,
  `IDEIL_AEGUARD_LOG` (the registry counts 75 env vars on the final tree).
- **New config keys** (9 → 14 in the registry): `blueprintAutoRebuild`, `sidebarWidthPt`, `infoWidthPt`,
  `panelHeightPt`, `splitWidthPt` (also session keys; old cell keys still read). F-3 adds session fields
  `tab = …` fifth field (group) and `window = W H` (both restored; confirmed in `F3Round5` "QA8-317 …").
- **Behaviour changes in the GUI**: tab strip always shown; side bar rows are 22 pt; find bar and message line are
  overlays (find widget top right, messages as toasts with close buttons, up to 2 stacked); hover above-first;
  tooltips after 1500 ms; scrollbar slider fades in 800 ms; zoom changes only the editor grid (pane sizes in
  points); the Explorer's New File / New Folder / Rename edit inline (VIS-080) with VS Code's validation messages;
  the image tab is VS Code's image preview (checkerboard, pixelated from 300 %, zoom/dimensions/size status items).

### Commands, menus and keys versus round 4

Registry: round 4 131 commands / 120 menu entries / 93 key bindings → **138 / 127 / 93** (`feature-coverage.sh`
registry line; round 4's 131 from T1 part 1, which counted before B8). F-3 adds `togglePanel` (View: Toggle
Panel, Cmd-J / Ctrl-J GUI), `manageMenu` (the gear's Manage…), tab-menu Close to the Right / Close Saved / Close All, F2 = Explorer: Rename in the side
bar, macOS text keys (`Update.macTextKey`, not key-map rows).

| Change | Command (title) | Where |
|---|---|---|
| new | `webDetach` View: Move Web Page to New Window | View menu, `⧉` |
| new | `webDock` View: Dock Web Page | View menu |
| new | `blueprintReveal` Blueprint: Reveal in Blueprint | Blueprint menu, editor context menu |
| new | `themeDarkModern` Preferences: Dark Modern Theme | View menu |
| new | `themeDarkPlus` Preferences: Dark+ Theme | View menu |
| new | `themeLight2026` Preferences: Light 2026 Theme | View menu |
| new | `blueprintRebuildForce` Blueprint: Rebuild (force) | Blueprint menu, status menu |
| new | `blueprintAutoRebuildToggle` Blueprint: Toggle Rebuild on Save | palette, status menu |
| renamed | `resetThemeDark` Preferences: Dark+ Theme (Reset) → **Dark 2026 Theme (Reset)** | View "Dark 2026 Theme" |
| renamed | `blueprintWorkQueue` Blueprint: Work Queue → **Ready to Prove** | Blueprint menu |
| removed | `workQueueRefresh` Blueprint: Refresh Work Queue; (B8-only) `blueprintOpenReader` | — |

Menus (`Ideil/UI/MenuTree.lean` diff): **View** themes row is now `Save Theme, Dark 2026 Theme, Dark Modern Theme,
Dark+ Theme, Dark Theme (16 Colours), Light+ Theme, Light 2026 Theme, Custom Theme (theme.conf)` and gains `Move Web
Page to New Window`, `Dock Web Page`; **Blueprint** is `Build, Rebuild (force), Build and Serve, Stop Server | Open,
Open in Web View, Open in Browser, Reveal in Blueprint | Ready to Prove, Sorry Tracker`. The panel menu lost its
Work Queue row. Key map: no `KeyMap.lean` change on `862ad7c` (93 bindings); zoom steps are now 1 pt (6–40, reset
12, V1).

Mouse parity: the matrix's mouse section has 157 rows (152 covered, 5 n.a.; T1 part 1 had 117); every pixel
control is a named target; QA-3 A pressed every named control by real mouse (47 pass of 62; failures are the QA8-3xx
rows). Press-without-motion is handled (VIS-079); short presses were lost until F-3 (QA8-302; 240 of 240 in-process presses of 1–30 ms act).

### Removed features and their replacements

| Removed | Replacement |
|---|---|
| Blueprint reader tab (round 4 B2), `Open Reader`, reader `Lean:` jumps | the site in a web tab; fork `lean:decl/` links; Reveal in Blueprint |
| Native Work Queue panel tab, `Refresh Work Queue` | Blueprint: Ready to Prove (the fork's page) |
| Round-4 native web window (`c/ideil_gui_web.m`) | web tabs + detached windows |
| `vbp build --serve` python server | in-process server |
| Toolbar `Lean` lookup on non-`lean:` page URLs (needed the reader) | per-node `Lean` links (message says so on upstream sites) |

## (f) Test coverage

| Layer | Round 4 end (`6255726`, NIGHT-REPORT-4) | `862ad7c` | Final (R) |
|---|---|---|---|
| unit (`ideil-test`) | 1073 | 1074 | 1076 |
| GUI stub (`ideil-gui-test`) | 1762 | 2247 | 2310 (F-3's `F3Round5`; R's 3 hover checks) |
| engine-unit | 303 | 303 | 303 |
| pty suite tests (`Ran N`) | 208 (skipped 4) | 222 (skipped 4) | 222 (skipped 4) |
| scenario files `tests/scenarios/*.txt` | 104 | 113 | 113 |
| pty Python files `tests/pty/test_*.py` | 18 | 21 | 21 |
| GUI step scripts `tests/gui/*.txt` (of them `*_mouse.txt`) | 30 (19) | 62 (34) | 63 (35) |
| GUI flows with `expect` | 0 | 9 flows, 209 expects (`tests/gui/t1b.sh`) + V6/V7 scripts with expects | the same 9 flows; 17 step scripts with `expect`, 285 `expect` lines in `tests/gui/*.txt` |
| golden images | 0 | 7 (`tests/gui/golden/v3_0…v3_6`) | 7 (F-3 regenerated v3_3…v3_6) |
| engine suite checks (`tests/engine/run.sh`) | 289 (290 Mathlib) | 298 | 301 |
| engine fixture files `tests/engine/fixtures` | 78 | 78 (new fixtures under `tests/fixtures/`: `oldtc`, `nestedpkg`, `web-site`, `v3review`, … 23 → 28 dirs) | 78 (`tests/fixtures/`: 29 entries; F-3 added `manifests/{rok5,noper5}.json`) |
| LeanTests files | 39 | 53 | 54 |
| feature matrix rows | — | 636 (605 covered, 0 none, 31 n.a.) | 645 (612 covered, 0 none, 33 n.a.) |

- **Checker and qa stages**: `scripts/feature-coverage.sh`/`.py` (missing / stale rows, menu ↔ command mismatch,
  nonexistent tests, a cited script must be run by a runner, a backticked `@target` must be addressed by its
  scripts; `--weak` lists shot-only refs: 160 refs on 140 rows today, counted not failed); `lake exe ideil-features`
  dumps the registry; qa stages `feature-coverage` and `theme-sync` are new.
- **Harness extensions** (T1b, `WP5-T1b-harness.md`): script steps `expect [ms] <key…> <op> <pattern>` (exit 3 on
  failure), `probe`, `web <id> <verb>`; targets `@text:<s>`, `@chrome:<s>`, V3's named targets, `@!target`;
  `IdeilGui/Probe.lean` (state of the last frame), `IdeilGui/WebTest.lean` + `c/ideil_gui_webtest.m` (page queries);
  the fake lake learns `.change2` and `FAIL`; `gui-drive.sh` watchdog no longer holds the caller's pipe; a scripted
  press at a named target is preceded by a hover (T5-02 was a harness limit); `tests/gui/golden.sh` +
  `golden_cmp.py` (per-channel ±8, per 64 × 64 pt tile ≤ 5 ‰, `--update-goldens`), run by `gui-regress.sh`.
- **Mutation** (T1b): 17 mutants, 17 killed (two only after the tests were tightened: M9 freshness reload marker,
  G2 tab label size → per-tile comparer).
- **Citation audit** (T1b): 211 refs on 73 rows, 15 wrong (7.1 %) dropped, 52 weak.
- **Suite wall times**: `qa.sh` 455–590 s (485 s on `862ad7c`); pty alone 510–518 s; engine suite 243–255 s;
  gui-smoke 1332 s (round 4) → 1456–1740 s inside mac-smoke before T1b's watchdog fix → 546–755 s after (755 s on
  `862ad7c`); gui-regress 131–132 s with goldens.
- **Known flakes**: `blueprint_build_mouse` failed once in four gui-smoke runs (empty app log, no cause found, not
  quarantined); pty `FA_QA6-A06_check_badge_tab_switch` timed out once under load (O1b); engine-unit QA6-102 /
  QA7-202 under load (made condition-waiting by F-12 `d96f36b`); the engine suite run concurrently with
  `preflight.sh` (shared fixtures) failed once (V7); the unit `50k first frame < 150 ms` check hit 169 ms once under
  load (V4). The gui-smoke failure caused by another agent's keystrokes (V1) was not a flake but a process bug (i).
- **Not automatable** (T1b Open): key routing into a focused web page; the terminal viewer window beyond the fake;
  real non-HiDPI displays (goldens skip; `IDEIL_GUI_SCALE=1` covers 1x rendering); point drags of sashes /
  scrollbars are not asserted; sessions with web tabs (not saved by design).

## (g) QA summary

### QA-1 + QA-2 (build `716f7d7`, 04:40–05:40; `PASS-1.md`, `PASS-2.md`, `FINDINGS-12.md`)

103 items: **88 pass, 12 fail, 2 partial**, 6 not tested. 13 findings (0 P1, 2 P2, 6 P3, 5 P4) + 4 fork defects.
Verdict then: "ready after QA8-103 and QA8-112".

| ID | P | Finding | Status |
|---|---|---|---|
| QA8-101 | P3 | undone declaration stays in the OUTLINE ≈ 3 s | fixed F-12 `08c4d36` |
| QA8-102 | P4 | `(symbols unavailable)` on web / Welcome / theme tabs | fixed F-12 `139bb3a` |
| QA8-103 | P2 | auto-shown infoview drops the page's split group | fixed F-12 `8c329e2` |
| QA8-104 | P3 | jump from a detached page leaves the main window behind | fixed F-12 `1c2f151` |
| QA8-105 | P4 | `IDEIL_VIEWER=off` message claims "No window server" | fixed F-12 `6824b5b`, `a3a9247` |
| QA8-106 | P3 | `IDEIL_ENGINE=off`: blueprint never detected | fixed F-12 `b795312` |
| QA8-107 | P3 | unreachable URL: white page, URL lost | fixed F-12 `1c2f151`, `c07a527` |
| QA8-108 | P4 | web tab menu offers Diff with HEAD / Compare With | fixed F-12 `139bb3a` |
| QA8-109 | P3 | isolated runs write WebKit's persistent store | fixed F-12 `1c2f151` |
| QA8-110 | P3 | Custom Theme does not re-read theme.conf | fixed F-12 `9e50099`, `c6000d2` |
| QA8-111 | P4 | Reveal on a non-Lean tab looks up a random word | fixed F-12 `139bb3a` |
| QA8-112 | P2 | path-package file starts Mathlib cloning into `Noperthedron/.lake/packages` | fixed F-12 `875a953` (**this fix caused QA8-301**) |
| QA8-206 | P4 | same-size edit with restored mtime not seen | documented F-12 `e45e491` (known limit) |

Fork defects: hover widens the page in a 784 pt pane, ≈ 60 px gap under a folded proof, graph fitted to 6 px nodes
(all fixed F-12, `sbs` `9971dcf8`); `find/` titled "No name provided" (not fixed: Verso's script).

### QA-3 (build `c72a60b`, 13:30–15:50; `PASS-3.md`, `FINDINGS-3.md`)

125 items: **95 pass, 21 fail, 4 partial, 2 blocked, 2 not tested**; 30-minute random storm (1 758 actions): no
crash, no hang, no orphan, RSS 281 → 332 MB. 20 findings (1 P1, 4 P2, 9 P3, 6 P4). Verdict: "Not ready as is"
because of QA8-301, QA8-309, QA8-302 (and QA8-311). On `862ad7c` every QA8-3xx row in BUGS.md says `open`; the F-3
column is from `docs/status/WP5-F3.md` on `wt-f3` (merged with main `667db7d`); BUGS.md rows updated on `wt-f3`, true on main once F-3 merges.

| ID | P | Finding | F-3 (wt-f3) |
|---|---|---|---|
| QA8-301 | P1 | real projects' imports broken (`«verso-slides»` escaped name) | fixed `acfb300` (journey on Rokicki + Noperthedron in the real GUI, `docs/qa/round6/f3/`) |
| QA8-302 | P2 | presses < ≈ 30 ms lost | fixed `bb66083`, `43440b5`, `0f91888` (in-process 1 / 8 / 16 / 30 ms: 240 of 240) |
| QA8-309 | P2 | traffic lights dead with the unified title bar | fixed `96a8979` (`tests/gui/mac_lights_check.sh` 9 of 9, in mac-smoke) |
| QA8-311 | P2 | tall panel cuts the Explorer tree | fixed `43440b5` |
| QA8-303 | P3 | first press on an inactive window only activates | likely fixed by `0f91888` (the press's own point), not verified (needs global input) |
| QA8-305 | P3 | press on a glyph's right half puts the caret before it | fixed `a8fcdf7` |
| QA8-307 | P3 | terminal Ctrl-T `No symbols` when the header fails | fixed `f354b02` |
| QA8-308 | P3 | live resize stretches the last frame | open (not attempted) |
| QA8-310 | P3 | overlaps at the minimum window | fixed `219f96a` (minimum 640 × 420 points) |
| QA8-313 | P3 | a press on an Explorer file moves focus to the editor | fixed `5773dfe` (+ F2 = V7's inline rename) |
| QA8-315 | P3 | intermittent: a web tab stopped following links | fixed by reading `35ee3a0` (press on the host view swallowed), not reproduced; trace hook |
| QA8-317 | P3 | session restore drops groups and window size | fixed `4ff5c33`, `0e80317` |
| QA8-318 | P3 | 35–66 % CPU while the worker elaborates a 50k file | partly `a788b78` (28–30 % → 15–17 %, progress 5 Hz; < 10 % not reached) |
| QA8-304 | P4 | gear menu opens at the top-left | fixed `3922a17` (Manage menu beside the gear) |
| QA8-306 | P4 | quick open lists git-ignored build output | fixed `af0f41b` |
| QA8-312 | P4 | Cmd-Up / Cmd-Down move one line | fixed `18111ab` (macOS text keys) |
| QA8-314 | P4 | targets file half written; scrolled tab rect under the side bar (tooling) | fixed `9c18edf` |
| QA8-316 | P4 | failed Git: Commit… leaves the file staged | fixed `b1c99f0` (`commit --only`; IDEIL's own add undone on failure) |
| QA8-319 | P4 | parity gaps (Cmd-J, tab menu, whole-word/regex, permanent Delete, untitled files, two groups) | mostly: `033c063`, `cdfc936`, `e0e2069` (Cmd-J, tab menu, split button, Trash); untitled-on-split / last close, whole word / regex, > 2 groups recorded (`docs/decisions/WP5-F3-trash.md`) |
| QA8-320 | P4 | clang deprecation warning passes `--wfail` | fixed `8496160` (+ `-Werror` on all C/ObjC) |

QA-3 visual list V-1…V-7 (live resize, minimum window, tree cut, forward arrow bright / stale hover pill, quick open
path-first rows, gear menu, side bar minimum 112 pt vs VS Code 170): V-1/V-2/V-3/V-6 are QA8-308/310/311/304; V-4,
V-5, V-7: fixed by F-3 `dd477fe`, `1dd1f0e` (forward arrow, quick open rows, 170 pt side bar); the stale hover pill after the window moved was fixed by R (`7012369`, QA8-321).

### Other round-5 rows

`USR5-O1` (P1, Eric's empty outline) fixed by O1 `c5a129a`; `T5-01` (P3, BOM) fixed by B7 `89d81d9`; `T5-02` not a
product bug (harness limit). Older open rows from round 4's report (QA6-102, QA6-503 project-wide part, QA6-514,
QA6-120, round-1/2 P3s) were not touched this round (no BUGS.md change to them since `6255726`).

### Visual log (`VISUAL.md`)

82 rows: S1 7 fixed, S2 29 fixed, S3 41 fixed + 2 partly fixed (VIS-025 animations: only the slider fade; VIS-047
cell pages: finished by V6/V7), 3 notes (VIS-054 no difference, VIS-078 1x, VIS-079 presses). V7's header counts
VIS-083 and VIS-085 as "fixed with a part not done" (infoview margins, Build output word wrap). No open row. Rounds:
V4 47 rows, V5 54, V6 74, V7 82.

### What could not be tested, and why

Mission Control (shows and routes keys across the whole desktop incl. VS Code); a second display, sleep / wake (one
display; sleep is now forbidden anyway); a physical trackpad tap (synthetic short presses only); three-way splits
(IDEIL has two groups); journey 1's broken-proof step (blocked by QA8-301); QA8-315's trigger; a real ssh session
for the terminal viewer (only `IDEIL_VIEWER=off`); an upstream (non-fork) verso-blueprint site end to end (QA-2:
no built site, time budget); `IDEIL_BLUEPRINT_CACHE=off` and the `IDEIL_CONFIG=<file>` cache default by hand;
banner click-to-hide; the infoview checklist beyond 2.1–2.5 (unchanged since round 4); dependency-graph node
selection at default zoom (fixed later by `fix/graph-viewport`); a real 1x display (`IDEIL_GUI_SCALE=1` instead).

## (h) Measurements

| Measure | Value | Source |
|---|---|---|
| unit `50k first frame` (TUI, 80×24) | 118–127 ms (threshold 150) | V1 |
| GUI 50k-line frame 1440 × 900 @2x, first | 306–311 (V1) → 305–311 (V3) → 305–323 (V4) → 307–315 (V5) → 305–320 (V6) → 312–324 ms (V7) | status files |
| GUI keystroke frame | 6–9 (V1) → 8 (V3) → 7–9 (V4) → 8–9 (V5) → 8 (V6) → 9 ms (V7; 12 ms before `31a648a`) | status files |
| chrome ops per frame | 62 µs (V1, 18 ops) → 2.5 ms (V3, 70 ops) → 2.8–2.9 ms (V7, 87 ops) | status files |
| infoview, 200 hypotheses | 4.2–4.5 ms (133 chrome ops) | V6 |
| CoreText first frame | ≈ 150 glyphs ≈ 3 ms once; none per keystroke | V4 text decision |
| idle CPU (10 s) | 20–40 ms, 0 % | gui-regress, every V package |
| idle CPU after QA-3's storm | 1.3 % | FINDINGS-3 |
| CPU while the worker elaborates 50k lines | 35–66 % of a core (QA8-318, open) | FINDINGS-3 |
| momentum scroll 40 000 px | ≈ 80 % of a core, keeps up | FINDINGS-3 |
| app first frame (real) | 0.93 s warm, 1.0 s fresh; 50k file 1.06 s, its outline 1.65 s | FINDINGS-3 |
| syntactic outline | 50k lines / 25 000 symbols in 39–42 ms | O1 |
| web tab first page | `show` → `done` 187–190 ms (fixture, cold WebKit); a page change 0–100 ms | B8, MAC-APP |
| up-to-date blueprint Open → `done` | 343 ms after the check (B9), 228 / 185 ms (QA-2), 199 ms (QA-3); final bundle (R): first Open (adoption 6 / 31 ms) 338 / 314 ms, second Open (check 0 / 1 ms, 0 files read) **162 / 166 ms** (Rokicki / Noperthedron), no `lake`/`vbp` child | `WP5-R.md` |
| terminal viewer window | 0.74 s (B8), 0.34 s (B7); jump back to the TUI 0.84 s (QA-3) | |
| fingerprint | 0–2 ms unchanged; 8 / 38 ms first adoption | B9, QA-2 |
| subverso highlight (per module) | Noperthedron `KGapSound` 15.4–15.8 s (no-op 2.5 s), JSON 5.6 MB, load 711 ms, lookup 22–64 µs; Rokicki `PartialSums` 6.9–8.0 s (no-op 2.4 s), 1.4 MB, 108 ms, 7–19 µs | S1 |

Site builds (`lake exe vbp build`, M2 Ultra, ±30 % under load):

| Step | Noperthedron | Rokicki | Source |
|---|---|---|---|
| as-is: cache get / `lake build` / site | 131 s / 189 s / 14 s (no-op 3 s / 9 s) | update 131 s, cache 11 s, build 22 s, site 179 s (no-op 11 s) | P0, R0 |
| on the forks (`sbs` at base) | update 19 s, build 72 s, site 14 s | — | P0 |
| `sbs` before the side-by-side layout, no-op | 15.4 s | 11.9 s | S3 |
| first build after a VersoBlueprint change | 202.7 s (S3), 101 s / 92 s (S4), 124 s (B9), 97.6 s (F-12) | 103.6 s (S3), 103 s / 94 s (S4), 135 s (B9), 100.6 s (F-12) | |
| highlight cache cleared | 74.2 s (30 modules) | 24.0 s | S3 |
| no-op with side-by-side | 12.8–13.2 s; 10.6 s (B9) | 15.6–16.4 s; 14.7 s (B9) | S3, B9 |
| `--reproducible` twice | 22 s + 12 s, byte-identical | 34 s + 16 s, byte-identical | S4 |
| one-chapter / one-proof edit rebuild | 21.0–34.7 s (B9); 24.7 s / 18.0 s (R: edit, revert; 3 / 2 pages changed) | 20.3–45.9 s (B9); 50.4 s / 26.8 s (R: edit, revert; the first after the clone; 2 / 1 pages) | B9, `WP5-R.md` |

## (i) Incidents and process notes

1. **Agent models.** Fable as overseer only, all file edits by Opus/Sonnet agents dispatched with an explicit
   model (round 4 lost a night to inherited models, `WP4-agent-model.md`); amended at Eric's request so each Opus
   agent may use one Sonnet subagent at a time (PLAN-5 "Slots"). No package ran on an inherited model in the record.
2. **GUI-input lock.** During V1's gui-smoke (≈ 23:40 on 11-09) B7's real-input find-bar test typed "rupert" into
   V1's test window (`Find: rupert` opened the find bar and failed `blueprint_build_mouse`; `WP5-V1.md`,
   `WP5-B7.md`). The overseer introduced the GUI-input lock `/tmp/ideil-gui.lock` (a `mkdir` lock held for every GUI
   suite or real-input stretch; night log 00:55). Cost: QA-1/2 waited ≈ 25 min of an hour, QA-3 ≈ 50 min; V2 and
   others waited too. QA input went through a guard that refuses input unless the pinned instance is frontmost.
   One slip: at 17:29 F-3 chained a run after a failed `mkdir` with `;` and its `rmdir` removed V7's lock (recreated
   17:30:10); since then runs wait with `until mkdir …; do sleep 20; done` (incident file).
3. **The P1 regression on main (QA8-301).** F-12's `875a953` (QA8-112, merged `c366083` at 08:36) made
   `missingDeps` look for each manifest package's directory by its *escaped* name; Lake's `packagesDir` uses the
   unescaped name, so for `«verso-slides»` the directory was never found, every real verso-blueprint project was
   declared "dependencies not downloaded", and no `setup-file` ran → `unknown module prefix 'Mathlib'`. It was on
   main from 08:36; QA-3 (13:30–15:50) found it — about 7 hours; F-3's fix `acfb300` (16:03) is on `wt-f3`, so it reached
   main with F-3's fast-forward to `382e964` (≈ 18:55), i.e. main had the bug ≈ 10 h. **Why the suites missed it**: no fixture had a quoted
   (guillemet) package name — F-12's `nestedpkg` fixture uses plain names, the Mathlib preflight project has none,
   and no suite elaborates a file of Rokicki / Noperthedron after 08:36 (`t1b_web_noper` checks the site, not the
   engine). **Added by F-3**: `Setup.lakePackageDirName` (parse as a `Name`, print unescaped), candidates incl. an
   entry's own `dir`, `missingDeps` never blocks when unsure; `F3Round5` "QA8-301" (9 checks on the real manifests
   of `/tmp/rok5` / `/tmp/noper5` copied to `tests/fixtures/manifests/*.json`); a guarded `tests/engine/run.sh`
   "rok" check (APFS clone of `/tmp/rok5`, zero diagnostics on `Defs.lean`, a scratch file gets its own error, no
   import error).
4. **Machine shutdown 2026-11-10 16:28** (`docs/decisions/WP5-F3-shutdown-incident.md`, on `wt-f3` `0f91888`, lands
   with F-3). Facts from the unified log: at 16:27:28.689 the F-3 test instance (`IDEIL[21702]`,
   `/tmp/ideil-f3/dist/IDEIL.app`) performed a menu item action; 26 ms later a second thread of the same process sent
   `kAEShowShutdownDialog` to loginwindow; the dialog's 60 s countdown expired unanswered and the Mac shut down at
   16:28:28. The agent was running `q.sh quit` = `mac-drive.sh key q cmd`, posted through the **global HID event
   tap** (`CGEventPost(kCGHIDEventTap)`), the helper every QA pass had used for Cmd-Q. No agent ran a power command.
   IDEIL's code sends no Apple Event. A reproduction with Cmd-Q posted to the pid produced no Apple Event. Finding:
   high confidence the request came from inside IDEIL via AppKit right after a menu item ran during synthetic Cmd-Q
   via the global tap; medium that the global-tap input selected the Apple menu's Shut Down…; the exact mechanism is
   **not established** (not replayed, by Eric's rule). Eric restarted the Mac at 16:59; agents resumed ≈ 17:05.
   - **Lost**: `/tmp` was wiped: `/tmp/rok5`, `/tmp/noper5`, `/tmp/ideil-preflight-mathlib`, every package's `/tmp`
     logs and shots cited in the status files (`/tmp/s3-logs`, `/tmp/s4/shots`, `/tmp/b9-logs`, `/tmp/qa/…`,
     `/tmp/qa3/shots`, …), the QA bundles and the lock. Committed shots under `docs/qa/round6/` are the surviving
     evidence. V7 reran its whole acceptance after the restart (`preflight.sh` recreated the Mathlib project;
     `t1b_web_noper` skipped by its guard). `/tmp/rok5` and `/tmp/noper5` exist again from 17:06–17:07 (by the agents resuming after the restart; F-3's status file records its own re-creation;
     on `862ad7c`'s check `/tmp/noper5` had fork manifest `9971dcf8` and no `_out` site; `/tmp/rok5` on `lean-4.35`
     `f160ed7` with a fork manifest but the upstream `lakefile.toml`).
   - **Constraints added**: Eric's rule — no command may restart, shut down, log out or sleep the machine (in every
     brief); F-3's guard: `mac-drive.js` / `mac-drive.sh` post every event to the pinned pid
     (`CGEventPostToPid`), refuse when the pid is not frontmost, a point is not on its windows, a key is off the
     allow-list, or a dangerous chord (Ctrl+Option+Cmd, Cmd-Q with modifiers, Cmd-Option-Esc, Cmd-Tab, Cmd-Space,
     Ctrl-Space, Ctrl-arrows); `menu` refuses the Apple menu and power/session items; `selftest` dry run; pointer
     input through in-process events (`IDEIL_GUI_INJECT` + `mac-drive.sh itap`, `c/ideil_gui_inject.m`); optional
     `AESendMessage` interposer refusing every Apple Event of a test instance; `docs/QA-GUI.md` "Safety" (on main with F-3; R used exactly this path: no Apple Event attempted by any R test instance).
5. **Worktree clean-up**: the record on `862ad7c` has no entry about failed `git worktree remove` / prune; at R's start
   (18:56) `git worktree list` showed only the main checkout and no `wt-*` branch (`IDEIL-wt-f3` was already
   removed); R created `IDEIL-wt-r` / `wt-r`. No clean-up failure recorded.
6. **Merges**: two keep-both merges were needed (B9 ↔ V2 `Commands.lean` by a Sonnet agent; V3 ↔ B9 `a9bf824`);
   QA and fix passes ran solo; acceptance always on the merged tree.
7. **Contradictions in the record (later source followed)**: V3's decision says the native title bar stays "(Eric's
   decision: the native menu bar stays)", V4 then made the unified title bar the default (the macOS menu bar is
   unaffected) — and that caused QA8-309; V3's "no fades / no toast close / tabs scroll by whole tabs" were all
   reversed by V5/V6; PLAN-5's metrics (tab 35, activity bar 48, uppercase panel titles) were replaced by the
   measured floating-card values; B9's stub/FEATURES counts differ between its status file (branch: 1909–1910 / 582)
   and the night log (merged with V2: 1961 / 588); `WP5-B8.md` says the real sites had no `data-lean-decls` at 21:40
   (they did after S4, `WP5-B7.md`); QA8-3xx rows say `open` in BUGS.md on main while `WP5-F3.md` has fixes.

## (j) Decisions made on Eric's behalf

### Needs your confirmation

(The full list for Eric, R's consolidation; details in the bullets after it.)

1. **Title bar**: unified (V4's default) or native (V3's decision said the native one stays)?
2. **Explorer Delete → Trash** by default (F-3), `IDEIL_TRASH=off` for the permanent delete?
3. **Lean FRO copyright header** on subverso's new `src/SubVerso/Module/Decl.lean`?
4. **Upstreaming**: PR order subverso → verso-blueprint (verso untouched); contact the Verso maintainers (David
   Thrane Christiansen) first, as verso asks; verso-blueprint has **no LICENSE file** (an upstream issue needs
   your approval).
5. **Rokicki PR #1** (https://github.com/eric-vergo/Rokicki-s-Constant/pull/1, `lean-4.35` `f160ed7`): merge? (`lake
   comparator` not run.)
6. **Blueprint style**: the four questions in (k) 1–4 (text face, chips, header placement, Blueprint Home).
7. **Dark 2026** as the default theme (vs Dark Modern)?
8. **QA8-319's remaining rows**: the same file open in both groups, empty groups, more than two groups (and
   whole-word / regex find) — which of these to build next round?
9. **The 16:28 shutdown**: whether and how to confirm its mechanism (it was not replayed under your rule; global-tap
   input stays banned until then).
10. **S4's undelivered upstream preparation**: the rebased `*-upstream` branches, `SITES.md` and the upstream-PR
    plan were not made — schedule them?
11. **S2 skipped** (verso dark mode): accept that dark mode lives in verso-blueprint only?
12. **One-chapter rebuild time** (18–27 s measured by R, 20–46 s by B9): getting to seconds needs incremental
    generation inside verso-blueprint (n 1) — go ahead?

- **Unified title bar** as the default (traffic lights in IDEIL's 32 pt row; `IDEIL_TITLEBAR=native` restores the
  native bar) — overrides V3's reading of your "native menu bar stays" decision; caused QA8-309. `WP5-V4-titlebar.md`
- **Dark 2026** (VS Code's actual 2026 default) instead of "Dark Modern" as the GUI default; Dark Modern a preset.
  `WP5-P0.md`, PLAN-5 Findings
- **Following the installed VS Code 1.145.2's floating-panel ("modern UI") look** over PLAN-5's classic numbers
  (32 pt tabs, 44 pt activity bar, title-case panel pills, status bar on the shell colour). `WP5-V3-chrome.md`
- **S2 skipped**: no verso change; dark mode and the toggle live in verso-blueprint. Night log 22:05
- **Blueprint style** (four questions, (k)): KaTeX_Main text face, muted chips kept, title + search in the sidebar,
  "Blueprint Home" kept. `WP5-S4.md`, `WP5-S4-blueprint-design.md`
- **Copyright header** `Lean FRO LLC` (author Eric) on subverso's new file. `WP5-S1.md`
- **Upstreaming**: no PRs opened; order subverso → verso-blueprint; whether/when to open them. `WP5-forks.md`
- **Rokicki PR #1**: merge or not; the comparator check was not run. `WP5-R0b.md`
- **Trash vs permanent delete** in the Explorer (QA8-319): F-3 chose the Trash, VS Code's wording (`docs/decisions/WP5-F3-trash.md`; `IDEIL_TRASH=off` keeps the permanent delete, the harnesses set it)

### Informational

- Branch scheme `feat/<slug>` + `sbs` (plan's `sbs/<feature>` impossible); side-by-side stacked on anchors.
  `WP5-forks.md`, `WP5-S3-side-by-side.md`
- `lean:decl` links hidden unless the page has `<html data-lean-links>` (IDEIL sets it); pages emit only
  `lean:decl/` (names survive edits, positions do not). `WP5-S3-anchors.md`, `WP5-B9.md` fork fix 3
- Side-by-side source from Lake's `highlighted` facet in one `lake build` from the generator; doc comments only in
  hovers; theorems shown up to `:=`, the rest under `Lean proof [show]`. `WP5-S3-side-by-side.md`
- Sidebar links of the test copies only from production pages (no Paper links for Noperthedron). `WP5-S4.md`
- Fingerprint from source bytes (64-bit hash) not Lake traces; reload by changed page hashes, not the chapter map.
  `WP5-B9-freshness.md`
- **Build skips `vbp` when fresh**; **rebuild on save only while the site is served**, 2 s debounce, default on.
  `WP5-B9-freshness.md`
- `--reproducible` adopted, `--delay/resume-html-*` not. `WP5-B9-freshness.md`
- Ready to Prove keeps the Work Queue constructor; row always enabled, message when the page is missing.
  `WP5-B7-removal.md`
- Viewer events on the viewer's stdout instead of a fifo; in-process server via a 60-line `c/ideil_net.c` (libuv TCP
  is barred by purity). `WP5-B8-viewer.md`
- Web tabs not saved in sessions; infoview hidden on web tabs. `WP5-B8-viewer.md`, `WP5-B7-viewer.md`
- **Isolated runs use a non-persistent web store** (no API for a per-config store; they forget a site's
  light/dark choice at quit). `WP5-F12.md`
- Infoview yields to a split that would not fit (a user's split beats the infoview). `WP5-F12.md` QA8-103
- Engine workspace = the enclosing workspace that includes a path package; no `setup-file` when packages are
  missing (QA8-112; refined by F-3 for escaped names). `WP5-F12.md`
- 188 slots (one per VS Code fg/bg pair), keys ≤ 24 characters, alpha pre-blended for cells. `WP5-V2-dark-2026.md`
- **CoreText** for UI, editor and icon text (stb kept as `IDEIL_UI_TEXT=stb`); SDF shader shapes and shadows.
  `WP5-V4-text.md`, `WP5-V4-rendering.md`
- Seti-coloured Codicons as file icons (no Seti font). `WP5-V3-chrome.md`
- **Suggest rows 18 pt** (editor line height) instead of the brief's 22. `WP5-V5-popups.md`
- Pane sizes in points; zoom changes only the editor grid; automatic panel height ⅓ of the window (≤ 10 rows).
  `WP5-V5-panes.md`
- Only the scrollbar slider (V5) and tab-strip scrollbar (V6) fades are animated (no menu/quick-pick fade-in, no
  smooth cursor).
  `WP5-V5-animations.md`
- Hover above-first (suggest below-first); toasts stack only lasting messages (≥ 2 s, at most 2, 10 s). 
  `WP5-V6-popups.md`
- Panel body buttons moved to the header as icons; Cancel a secondary button. `WP5-V6-panel.md`
- `IDEIL_GUI_SCALE=1` test hook for 1x. `WP5-V6-1x.md`
- **New-file prefill** `new-file.lean` / `new-folder` selected (VS Code empty); rename selects the whole name.
  `WP5-V7-tree.md`
- **Two editor groups maximum** (no three-way split; F-3: the second group's split button says so). `WP5-V7-split.md`
- No lock-scroll / clear invented for the Build panel; no word wrap there. `WP5-V7-output.md`
- macOS text-navigation keys outside the key map (Cmd from Ctrl indistinguishable there). `WP5-F3-mac-keys.md` (wt-f3)
- Quick open hides `.gitignore`d / `_out` / `.lake` (`IDEIL_QUICKOPEN_IGNORED=show`). `WP5-F3.md` QA8-306 (`af0f41b`)

## (k) Open questions for Eric

1. Blueprint text face: KaTeX_Main (Computer Modern, matches formulas) or a system serif closer to SBS.png
   (Georgia / Times)? One CSS variable `--bp-sbs-text-font-family`. (`WP5-S4.md` Q1)
2. The muted `uses / used by / L∃∀N` chips in the title row: keep, or glyph only as SBS.png? (Q2)
3. Header placement: title + search at the sidebar top (now), or a slim full-width bar? (Q3)
4. Keep "Blueprint Home" in the sidebar list now that the sidebar title links home? (Q4)
5. Lean FRO copyright header (author Eric) on `src/SubVerso/Module/Decl.lean` before an upstream PR? (`WP5-S1.md`)
6. Dark 2026 vs Dark Modern as the default — confirm Dark 2026? (`WP5-P0.md`)
7. Unified title bar or the native one by default? (QA8-309 context)
8. Open upstream PRs (subverso first)? Talk to David Thrane Christiansen if a verso change is ever needed (e.g.
   Verso's `find/` title)? Ask upstream about verso-blueprint's missing LICENSE file (an issue needs your approval)?
9. Nested projects: a nested Lake project the root does not include, with dependencies never downloaded, opens with
   a warning and unresolved imports (F7 fetches them) — acceptable, or should IDEIL offer to fetch? (`WP5-F12.md`)
10. Isolated runs' web data: a persistent store per config is impossible with the public API; is forgetting the
    light/dark choice in isolated runs acceptable? (`WP5-F12.md`)
11. Add `ctime` to `Ideil.Rt.IO.stat` (C shim) to close QA8-206? (`WP5-B9-freshness.md`)
12. Port Rokicki's blueprint chapters to the module system once VersoBlueprint is a module (they stay non-module:
    the status classifier needs visible proofs)? Merge PR #1 without `lake comparator`? (`WP5-R0b.md`)
13. Make verso-blueprint's integration-only commit (forks required by verso-blueprint itself) or keep three root
    requires in test projects? (`WP5-forks.md`, "not made")
14. Explorer Delete: F-3 decided the Trash (VS Code's behaviour; `docs/decisions/WP5-F3-trash.md`).

## (l) Open bugs and known limits

| Item | Kind | Source |
|---|---|---|
| QA8-308 live-resize stretch (P3) | open (R: time-boxed out; needs a raylib frame split) | BUGS.md, `WP5-R.md` |
| QA8-303 first click on an inactive window (P3) | likely fixed, not verified (needs global input) | BUGS.md |
| QA8-318 CPU while elaborating (P3) | partly: 28–30 % → 15–17 %, < 10 % not reached | `WP5-F3.md` |
| QA8-319 rest: same file in two groups, empty groups, > 2 groups, whole-word / regex find, untitled file on split / last close | recorded, open | `docs/decisions/WP5-F3-trash.md` |
| QA8-315 dead web tab | fixed by reading, not reproduced | `WP5-F3.md` |
| QA8-301, 302, 304, 305, 306, 307, 309, 310, 311, 312, 313, 314, 316, 317, 320 (F-3), QA8-321 (R) | fixed, on main | `WP5-F3.md`, `WP5-R.md` |
| QA8-206 same-size edit with restored mtime not detected | known limit | `WP5-B9-freshness.md` |
| `find/` page titled "No name provided" | fork/upstream (Verso) | `WP5-F12.md` |
| Freshness not detecting `.lake/packages` edits, run-time assets, foreign Lake options | known limit | B9 decision |
| Terminal viewer not reloaded after a background rebuild | known limit | `WP5-B9.md` |
| Refused blueprint build can leave an optimistic `building` (pre-existing B1) | known limit | `WP5-B9.md` |
| A first click on a page in a non-key window only activates (WKWebView, as Safari) | known limit | `WP5-B7-viewer.md` |
| Opening a file inside Noperthedron's submodule as its own folder makes it the workspace | known limit (open the root) | `WP5-B7.md` |
| Nested non-included project without downloaded deps: warning + unresolved imports | known limit | `WP5-F12.md` |
| External engine: no hover / definition / references / tokens / completion / rename / code actions / goals | not built | `WP5-O1-outline.md` |
| Scanner vs server outline differences (`end B`, `open X in`, `s!` holes, multi-line attributes) | known limit | O1 decision |
| Lean's server reports `section` as namespace (Ctrl-T label) | upstream | FINDINGS-12 |
| `blueprint_build_mouse` intermittent (1 in 4) | flake | `WP5-T1b.md` |
| 160 shot-only GUI refs (counted, not failed) | coverage limit | `feature-coverage.sh --weak` |
| subverso full test suite cannot run on macOS 26 (dyld) | environment | `WP5-S1.md` |
| verso-blueprint browser tests: 6 pre-existing failures on this Mac | environment / upstream | `WP5-S3.md` … `WP5-F12.md` |
| verso-blueprint has no LICENSE file | upstream | `WP5-forks.md` |
| `lake comparator` on Rokicki not run | not verified | `WP5-R0b.md` |
| Light 2026 infoview colours `#CC7A00`, `#367CB6` below 4.5:1 (the extension's own) | design limit | `WP5-V6-infoview.md` |
| Older rows: QA6-102, QA6-503 (project-wide), QA6-514, QA6-120, round-1/2 P3s | open since round 3/4 (untouched) | NIGHT-REPORT-4 (h) |
| verso's `lake build` fails on Finder `.DS_Store` files in `static-web/` (`~/Github/verso` has them, untracked) | environment | `WP5-R.md` |

## (m) Remaining visible differences from VS Code (most noticeable first)

Merged from `WP5-V7.md` "Remaining differences", the V4–V6 decision files and QA-3's visual list; rows fixed later
are dropped.

1. Live window resize shows a stretched old frame until the drag pauses (QA8-308, open).
   (Rows 3, 4, 7, 8, 9 and 11 below were fixed by F-3 / R after V7's list: minimum window QA8-310, Manage menu
   QA8-304, quick open rows V-5, 170 pt side bar V-7, forward arrow and stale hover pill V-4 / QA8-321, menu
   highlight; they stay listed as V7 recorded them.)
2. The infoview body rows are uniform 18 pt cell rows: no `<summary>` / goal margins (8 / 16 px); long hypotheses
   wrap with IDEIL's hanging indent (VS Code: `pre-wrap`).
3. Minimum-window overlaps (panel refresh icon over the `Terminal` pill, back arrow on the command centre; QA8-310).
4. The gear opens IDEIL's `≡` menu at the top-left instead of a Manage menu above the gear (QA8-304).
5. The first click on an inactive window only activates it (QA8-303).
6. Build output lines are cut at the panel's edge (VS Code's Output view wraps).
7. Quick open rows show the path first (`Review/Basic.lean`) where VS Code shows `Basic.lean` + a dim folder (QA-3 V-5).
8. The side bar's minimum width is 112 pt (VS Code 170) (QA-3 V-7).
9. The forward arrow is bright with nothing to go forward to; a stale hover pill after the window moves under a
   still pointer (QA-3 V-4).
10. Rename preselects the whole name (VS Code: the base name); New File starts with `new-file.lean` selected.
11. Menus opened by a press show the first item selected as well as the hovered one.
12. No fade/scale-in for menus, the quick pick and the hover; no smooth cursor blink.
13. Transparent image pixels blend with black at the edges under bilinear fit.
14. The theme sample's gutter keeps cell letters for diagnostics.
15. No minimap, no editor actions / account icon / remote indicator, no notification centre (by decision or absent
    features); find widget without whole-word / regex; two editor groups at most.

## (n) Next steps (proposed round 6)

1. **Incremental blueprint generation inside verso-blueprint**: a one-chapter edit costs 20–46 s today (B9 table)
   because `vbp build` re-runs Lake's check, re-elaborates the changed module and everything importing it, reloads
   every highlighted module JSON and re-emits the site. Candidate pieces (from B9's measurements): keep the
   generator resident (no per-build process and JSON reload: 2.5 s of a 10.6 s no-op is loading highlighted
   sources), re-emit only the chapters whose fingerprint changed (IDEIL already knows them), and separate prose-only
   chapter edits from Lean-module edits. Target: seconds for a prose edit.
2. **Upstream PR preparation**, in order: subverso `feat/declaration-source` (rebase on `main`, CI on Linux, header
   question answered) → after its release: verso-blueprint `feat/lean-source-anchors`, `feat/reproducible-output`,
   `fix/graph-viewport`, `fix/source-link-owner`, `feat/dark-theme`, `feat/sidebar`, `feat/work-queue-page`, then
   `feat/side-by-side-nodes` with `499644a2` replaced by a version bump; `This PR …` bodies via `prepare-pr`; the
   licence question; S4's undone `*-upstream` branches and PR drafts.
3. **Infoview row model**: variable-height rows (margins, `pre-wrap` hypotheses) shared by GUI and terminal (V7
   left it because the body rows are the reducer's uniform rows).
4. **More than two editor groups** and three-way splits (`State.other?` is a single second group).
5. **Find**: whole-word and regex toggles; quick open with VS Code's label/description layout.
6. **QA-3 leftovers**: live resize (QA8-308), first-click-through (QA8-303, `acceptsFirstMouse:`), CPU while
   elaborating (QA8-318: breadcrumbs symbols per cursor change, coalesced progress), minimum window (QA8-310), the
   gear's Manage menu (QA8-304), intermittent dead web tab (QA8-315: log WebKit's navigation decisions), failed
   commit staging (QA8-316), Trash on delete.
7. **External-engine features** (O1 decision table: hover / definition / references first, ≈ 1 h each).
8. **Freshness**: `ctime` in the stat shim (QA8-206); reload the terminal viewer after a rebuild.
9. **Tests**: a fixture project with real Lake manifests per suite (the QA8-301 lesson), an engine check that
   elaborates a Rokicki/Noperthedron file in every acceptance, Build-output word wrap, and turning the 160 shot-only
   GUI refs into assertions.
10. Left open by F-3 / R: live-resize drawing (QA8-308: split raylib's `EndDrawing` into draw and poll, then draw
    from the live-resize callback), QA8-303's real check, QA8-318 below 10 %, QA8-319's group rows; a named target
    for the web toolbar's back / forward (R's in-process taps did not reach it); a commit id in the bundle's
    version string (the installed app only says `0.0.1`).

## How to run and verify

`source scripts/env.sh && bash scripts/qa.sh` (~8 min), `bash tests/engine/run.sh`, `bash scripts/gui-smoke.sh`
(~9–13 min), `bash scripts/gui-regress.sh` (goldens; `tests/gui/golden.sh --update-goldens` only on purpose),
`bash scripts/feature-coverage.sh`, `bash scripts/mac-smoke.sh`, `bash scripts/mac-menu-check.sh`,
`bash scripts/bundle-app.sh --dmg --install`. GUI suites only under `/tmp/ideil-gui.lock`. Recreating the `/tmp`
test projects: `docs/HANDOFF.md` "Round 5".
