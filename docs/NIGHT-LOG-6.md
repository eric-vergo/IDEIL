# Night log, round 6 (resume point)

Plan: `docs/PLAN-6.md` (== `~/.claude/plans/federated-baking-widget.md`, made executable by P0).
Protocol (PLAN-6 "Operating rules"): Fable is the overseer only (no file edits); packages run by Opus agents
(explicit `model: "opus"`) in worktrees (`git worktree add -b wt-<pkg> ../IDEIL-wt-<pkg>`, symlinks
`vendor/lean4lean` and `tests/harness/node_modules`, never added), each may use one Sonnet subagent at a time;
agents commit in their worktree, never push or merge; acceptance on the merged tree, push after every merge;
decision files `docs/decisions/WP6-*.md`, status files `docs/status/WP6-*.md`; QA and fix passes solo; GUI-input
lock `/tmp/ideil-gui.lock`; guarded `scripts/mac-drive.sh` only; the machine is never restarted, shut down,
logged out or put to sleep. Forks: `/Users/eric/Github/{verso,subverso,verso-blueprint}` (`sbs`, push to `origin`
only).

- 2026-11-10 ~20:45  Round 6 plan approved by Eric (federated-baking-widget, round 6). Base `b902b6b`.
  P0 (setup: PLAN-6, HANDOFF pointer, this log) dispatched as Opus in `/Users/eric/Github/IDEIL-wt-p0` (`wt-p0`).
  A1 (logo variants, `scripts/mac-icon.py` only) dispatched as Opus in `/Users/eric/Github/IDEIL-wt-a1` (`wt-a1`).
- 2026-11-10 22:25  P0 done on `wt-p0`: `docs/PLAN-6.md` (per-package specs, B5 split B5a–B5j, C2 split C2a–C2f,
  order, risks), HANDOFF round-6 pointer, this log; `/tmp/rok5`, `/tmp/noper5`, `/tmp/ideil-preflight-mathlib`
  present. Next: A2 (slot A) once A1's slot allows; see PLAN-6 "Order".
- 2026-11-10 23:07  S6 done on `wt-s6` (verso fork): `feat/manual-dark-theme` `4c9108e7`, `fix/find-page-title`
  `6602a5c8`, `sbs` `bcdd9406` pushed to `origin`. verso `lake test` 766/0, browser 118 passed; verso-blueprint on
  the new verso: build/test exit 0, browser 6 failed / 92 passed = baseline; `/tmp/s6-noper` site exit 0. Shots
  `docs/qa/round7/s6/`; status `docs/status/WP6-S6.md`.
- 2026-11-10 23:35  A2 done on `wt-a2` (rebrand to IDEiL; bundle `IDEiL.app`, executable `Contents/MacOS/IDEiL`,
  dmg / volume `IDEiL`; gate `scripts/brand-check.sh` + `brand-allow.txt` as `qa.sh` stages): qa.sh PASS (full,
  535 s; unit 1076, stub 2310, engine-unit 303, pty 222, brand PASS), home-leak clean ×3, gui-smoke PASS, gui-regress
  PASS (goldens v3_0/v3_3/v3_4/v3_5/v3_6 regenerated after two identical runs), bundle-app --test --dmg OK,
  mac-menu-check PASS, mac-smoke PASS; shots `docs/qa/round7/a2/`; `/Applications` not touched. Status
  `docs/status/WP6-A2.md`.
- 2026-11-11 ~00:40  M1 done on `wt-m1` (main `7ce13d1` merged): spike `docs/decisions/WP6-M1-display-map.md`
  (true virtual rows for display math, 11 sites in 8 files), `MathScan` / `TexUnicode` / `DisplayMap`, editor
  sites through the map, setting `mathPreview` (off) + `Lean: Toggle Math Preview` + `IDEIL_MATH_PREVIEW`.
  unit 1076, gui stub 2436 (+126 `R6M1Math`), engine-unit 303, pty Ran 223 OK (+`101_math_tui`), purity,
  home-leak, feature-coverage PASS, gui-smoke PASS (+`m1_math_mouse`), gui-regress PASS (goldens 0 px);
  `brand-check` FAIL on A1/A2 docs only (same on main). Keystroke frame off 1149 µs / on 1249 µs. Status
  `docs/status/WP6-M1.md`.
- 2026-11-11 00:45  A1b done on `wt-a1b` (Eric's pick `c-flip-gold-tuned` shipped as `ideil`): `c2f7ea8` brand gate
  green on the merged tree (allow-list line entries, cherry-pickable), `b357011` icon (`mac/IDEiL.icns` renamed and
  regenerated, `mac/logo.png`, plist / bundle / gate / docs), `ec6c769` Welcome mark (`ChromeOp.image`, mipmapped,
  left of the title; `IDEIL_LOGO`; `R6A1bLogo` 10 checks): qa.sh PASS (full, 549 s; unit 1076, stub 2320,
  engine-unit 303, pty 222, brand PASS), home-leak clean ×3, gui-smoke PASS, gui-regress PASS (golden `v3_0_empty`
  regenerated after two identical runs), bundle-app --test --dmg OK, mac-menu-check PASS, mac-smoke PASS; shots
  `docs/qa/round7/a1b/` (About panel with the new icon, Welcome, Dock sizes); `/Applications` not touched. Status
  `docs/status/WP6-A1b.md`.
- 2026-11-11 M2 (math renderer, Opus, `wt-m2`, head see status): KaTeX 0.19.1 bitmaps in the GUI editor and the
  Markdown preview (offscreen `WKWebView` in no window, keyed RGBA texture store, `ImageSrc.mem`); errors squiggled
  with KaTeX's message in the hover; reveal-aware up / down, row-aware paging, `IDEIL_MATH_PREVIEW` run-only, no
  abbreviations while typing TeX; main `d1cef57` merged (A3 not yet on main): qa.sh PASS (full, 532 s; unit 1076,
  stub 2496, engine-unit 303, pty 223), home-leak clean ×3, gui-smoke PASS, gui-regress PASS (new goldens
  `m2_golden_doc`, `m2_golden_preview`), bundle-app --test OK, mac-menu-check PASS, mac-smoke PASS; real input on a
  Rokicki copy (typed, rendered on caret exit); shots `docs/qa/round7/m2/`. Status `docs/status/WP6-M2.md`.
- 2026-11-11 03:10 A3 (open items I, Opus, `wt-a3` head `580217d`, main `5b5f4ae` merged): QA8-303 fixed by reading
  (GLFW accepts the first mouse) + in-process test (`a3_firstclick_check.sh` 10/10), physical click left to Eric;
  QA8-318 GUI CPU on a 50k-line file 8.6–13.8 % (mean ≈ 11.4) → 5.0–7.6 % (mean 6.1) (2 Hz background frames,
  external `fileProgress` rate-limited and read without JSON, binary-searched enclosing scan); web `web:*` targets,
  ◀ ▶ dimmed without history, other-site links → system browser (`c/ideil_gui_webview5.m`); find whole word + regex
  (pure-Lean Pike VM `Ideil/Core/Regex.lean`) in the find bar and Find in Files, both UIs. Acceptance: qa.sh PASS
  (unit 1076, gui stub 2563, engine-unit 303, pty 224), home-leak ×3 clean, engine suite 301/0, gui-smoke PASS,
  gui-regress PASS (`v3_6_find` regenerated), bundle-app --test OK, mac-menu-check PASS, mac-smoke PASS. Status
  `docs/status/WP6-A3.md`.
- 2026-11-11 04:20 A4 (live resize QA8-308, Opus, `wt-a4` from main `0305ce8`, not moved): fixed with the primary
  approach (`docs/decisions/WP6-A4-resize.md`): GLFW's size / content-scale callbacks chained after raylib's have the
  Lean thread (waiting in `ideil_gui_on_main` for `EndDrawing`'s job) draw `Loop.liveResize` at the new size, raylib
  calls back on the main thread through a second job slot, swap without the event poll (`c/ideil_gui_live.m`,
  `Backend.drawOnly`). In-process corner drags enter AppKit's live resize: 0 of 204 captures stretched (off: 38 of 40),
  zoom 1 of 108, full screen 0 of 28; ~50 live frames/s, 4–6 ms Lean+compose. Acceptance: qa.sh PASS (unit 1076, gui
  stub 2577, engine-unit 303, pty 224), home-leak ×3 clean, gui-smoke PASS (+ `a4_resize_mouse`), gui-regress PASS
  (idle 0 %), bundle-app --test OK, mac-menu-check PASS, mac-smoke PASS. Physical drag / second display: Eric.
  Status `docs/status/WP6-A4.md`.
- 2026-11-11 04:55 S5 done on `wt-s5` (merged main `0305ce8`): fork `feat/incremental-build` `59b136bf`, `sbs`
  `9624b32a` (pushed to origin): shared sorry-analysis cache + `vbp build --resident` (chapters elaborated
  in-process, byte-identical output). One-chapter prose edit 27–34 s / 18.5 s → 2.2–2.4 s (Rokicki / Noperthedron;
  first edit of an unprepared chapter 8.3 s), no-op 15 / 10 s → 0.7 / 1.4 s, Lean edit = one-shot (33 / 20 s);
  IDEiL drives the session (feature-detected, one-shot fallback, prepare hint). Fork: build, test, test blueprints
  OK, browser 6/92/94 = baseline. IDEiL: qa.sh PASS (unit 1076, stub 2588, engine-unit 303, pty 225), home-leak ×3,
  purity, gui-smoke PASS, gui-regress PASS; in-app real-project flow not run (GUI lock held by QA-1). /tmp/rok5,
  /tmp/noper5 unchanged. Status `docs/status/WP6-S5.md`.

- 2026-11-11 05:20 QA-1 (Phase A QA, Opus, `wt-qa1` from main `65eac3b`, bundle `dist/IDEiL.app` of the worktree,
  not installed): 97 checks, 78 pass; 16 rows QA9-101…116 in `docs/qa/BUGS.md` (2 × P2, 3 × P3, 11 × P4); captures
  `docs/qa/round7/qa1/`, tools `docs/qa/round7/tools/`. `mathPreview` default: **on after QA9-101** (abbreviations
  rewrite TeX typed in `$$`, `\(`, `\[`, Verso roles); renderer quality and frame time fine (on/off median 17.06 /
  17.15 ms). Open items re-checked: live resize 0 stretched (`a4_live_check` 48 captures), first click 10/10
  in-process, 50k CPU 6.5 % / 5.1 % (external), 6.5 % (supervised), regex/whole word both UIs, web back/forward and
  GitHub links on the real Noperthedron and Rokicki sites → system browser. gui-smoke PASS, gui-regress PASS (9
  goldens 0 px), mac-menu-check PASS. PASS-1 / FINDINGS-1 text in the hand-back (the agent harness refused the
  report files).
- 2026-11-11 06:30 D1 (Opus, `wt-d1`): `manual/` Verso Manual package (forks pinned: verso `bcdd9406`, subverso
  `7202fb62`; links all of Ideil, IdeilGui.Raylib and IdeilSys via generated link stubs), landing + User Guide
  (overview, getting started) + Architecture + API Reference ({moduleDoc}/{docstring}, Ideil.Project.Serve) +
  Non-Lean Surface; keyed `Serve`; Help menu (Documentation, Key Reference, About); bundle `docs/html-multi`
  (+3.3 MB), `docs-build.sh` gate + qa stage. qa.sh PASS (588 s), gui-smoke PASS, gui-regress PASS, bundle --test
  OK, mac-menu-check PASS; mac-smoke 1 FAIL = `t1b_web_noper` after /tmp/noper5 was rebuilt on S6's sbs (not D1).
  `docs/status/WP6-D1.md`.

- 2026-11-11 07:05 F-1 (Opus, `wt-f1` from `2862e60`, main `689695e` merged `cadb8e8`; head see status): QA9-101…116
  all fixed with tests (`LeanTests/MathTypingRegressions.lean`; real input for 102/103/116); `mathPreview` **on by default**; the
  scrollbar counts math rows; the resident session gets a 20-min idle timeout (stdin double close fixed); quick open matches path
  queries from later segments; `t1b_web_noper` on verso's theme toggle. `/tmp/rok5`, `/tmp/noper5` on verso `bcdd9406` /
  VersoBlueprint `9624b32a`, sites rebuilt; in-app edit→reload ≈ 4.7 s Rokicki, ≈ 3.3–3.7 s Noperthedron (first edit of a
  session 55.7 s / 34.3 s). qa.sh merged: all ok but `docs` (**disk full**, 458 MiB free); GUI suites not completed.
  Status `docs/status/WP6-F1.md`.
- 2026-11-11 B1 (Opus, `wt-b1` from `2536560`, docs only): `docs/review/ROUND6-REVIEW.md`: 29 duplication clusters
  (≈ 1,300 verified sites), dead code 99 candidates → 31 delete / 14 keep / 54 test-only (`docs/review/tools/leandefs.py`),
  16 files > 600 lines (9 splits), B5 VM contract corrected (semantic targets, painters keep geometry), order B2 ∥ B4 →
  B3 ∥ B5a → B5b (Find + Help pilot) … B5i (∥ EngineBridge split) → B5j; ≈ −2,400 lines expected; 9 owner questions.
  Status `docs/status/WP6-B1.md`. Nothing built (docs only).
- 2026-11-11 12:40 T0+X1 (Opus, `wt-x1` from `44143e3`, main `2536560` merged `e6a2cd6`; head see status): after the
  restart `/tmp/rok5`, `/tmp/noper5`, `/tmp/ideil-preflight-mathlib` recreated on the pins (Mathlib `56a00585`, verso
  `bcdd9406`, VersoBlueprint `9624b32a`, subverso `7202fb62`) from local clones and `~/.cache/mathlib`: 25 MiB received
  (hotspot), sites built; offline recipe in PLAN-6. 1x display: goldens had been skipped (exit 0) and one probe passed by
  erroring; `IDEIL_GUI_SCALE=2` now renders a 2x offscreen frame (`c/ideil_gui_scale.c`), goldens 9/9 at 0 px.
  Acceptance: qa.sh all ok but `theme-sync` (VS Code updated to 1.146.0, generator cannot read it), `crashdump=ok`;
  engine 300/0; gui-smoke, gui-regress, bundle --test, mac-menu-check (after a wait-for-menu fix), mac-smoke PASS;
  0 new crash dumps in every run. Status `docs/status/WP6-T0.md`, `docs/status/WP6-X1.md`.
- 2026-11-11 B2 (Opus, `wt-b2` from `163c946`, merged main `64c73d3`): shared helpers — `Core/{Hex,Num,KeyValue,Text,
  Ident,Path,Url}`, `Lang/{Chars,LeanDecl}`, `Project/ConfigDir`, `UI/Debounce`, `Theme.bgOr/fgOr`, `State.say/
  withMessage/clearMessage` (272 sites), `Severity.word`, `PanelTab.ring`, `State.jumpTo`, PxIcons helpers, one
  `handle` signature (RunM2 split); 25 dead definitions deleted; Q2 one declaration table, Q5 atomic settings writes,
  Q6 percent-decoded Markdown links, Q8 per-language Toggle Comment; 11 test aliases for B4. Code lines 40,228 →
  40,078. Acceptance: qa.sh all ok but `theme-sync` (known), engine 300/0, b2 77/0, gui-smoke, gui-regress (0 px),
  bundle --test, mac-menu-check, mac-smoke PASS. Status `docs/status/WP6-B2.md`.
- 2026-11-11 B4 (Opus + one Sonnet sweep, `wt-b4` from `163c946`, main `64c73d3` merged at `9e64d79`, head see
  `docs/status/WP6-B4.md`): `LeanTests/Support` (Check, Events, Mouse, Fixtures, TempDir; temp dirs exception-safe,
  5 leaks fixed), 56 test modules swept; `lakefile.lean` 573 → 346 (`c_objects` / `test_libs` tables, C objects
  track their headers); research slices removed (`WP6-B4-remove-research-slices.md`). Check names identical to
  `163c946` (unit 1076, stub 2787, engine-unit 303). qa.sh all ok but theme-sync (VS Code 1.146, X2), engine 300/0,
  gui-regress, mac-smoke, mac-menu-check PASS.
- 2026-11-11 13:55 X2 (Opus, `wt-x2` from `64c73d3`; head see status): `theme-sync` now checks `ThemeVsCode.lean` against
  a vendored snapshot (`vendor/vscode-theme/vscode-<ver>.json`, MIT), no installed VS Code needed; the extractor
  (`--refresh` / `--diff-installed` / `--diff`) finds the minified names structurally, with a fixture self-test (renames,
  6 unknown shapes diagnosed). 1.145.2 (rebuilt from the Lean file, 940 rows byte-identical) → 1.146.0: **0 slot
  changes**; product on 1.146.0 (header + `vsCodeVersion` only), goldens untouched. Acceptance: qa.sh run 1 unit FAIL
  (50k first frame timing under B4's load; 1076/0 alone twice), run 2 **QA PASS** all 19 stages incl. theme-sync,
  crashdump (0 new dumps); gui-regress PASS, goldens 9/9 at 0 px. Status `docs/status/WP6-X2.md`.
- 2026-11-11 07:15 D2 (Opus, `wt-d2` from `689695e`): User Guide 19 new chapters (21 in all; Key and Command
  References generated by `scripts/docs-reference.sh`), `scripts/docs-coverage.sh` (682/682 FEATURES rows,
  86/86 `IDEIL_*`; run by docs-build), `:::shot` + 11 dark/light screenshot pairs (`tests/gui/docs_*.txt`,
  `scripts/docs-shots.sh`). docs-build PASS (31 pages, 11 MB). qa.sh / gui-smoke / blueprint shot not run
  (disk full, overseer's stop). Product bug: app shows editor-shadowed keys (`macTextKey`). `docs/status/WP6-D2.md`.
- 2026-11-11 14:30 D2 resumed: main `56ba5ef` merged (`c254365`), chapters re-checked against F-1, all 12 shot pairs
  regenerated (Light 2026, blueprint, `crashpad-off`), Credits line for VS Code's theme colours, THEMES.md / MAC-APP.md
  fixes. qa.sh **PASS (full, 575 s)**, docs-build PASS (683/683 rows, 87/87 `IDEIL_*`), docs-reference current.
  Head `wt-d2` after this line's commit. `docs/status/WP6-D2.md`.
- 2026-11-11 15:30 B2b (Opus, `wt-b2`): main `85e461d` (B4), `56ba5ef` (X2), `8f4e2fd` (User Guide) merged into `wt-b2`
  (`11d751f`, `2039735`, `8111672`). Lakefile conflict: R6B2Helpers is a `test_libs` row and runs in `ideil-gui-test`
  (`ideil-b2-test` gone). All 11 B2 aliases removed; the manual's Serve page documents `Core.Url.percentDecode`.
  Newly dead `Project.engineCwd` and `PxLayout.ofCells` deleted. Project search compiles its regex once per query.
  Check names: unit and engine identical, stub = main + 77. qa.sh **PASS** (full, 538 s, theme-sync ok), engine
  300/0, Mathlib pty 8 OK, gui-smoke, gui-regress (0 px), bundle --test, mac-menu-check PASS; mac-smoke PASS on
  the third run (two web-flow flakes in its gui-smoke step, see status). 0 new crash dumps. `docs/status/WP6-B2.md`.
- 2026-11-11 E (purity review, `wt-e`, main `1027aa5` merged): `LICENSE` (Apache 2.0); every non-Lean file in the
  `docs/PURITY.md` ledger (1423 files, 134 code rows); headers + a comment on every function (C/ObjC 291, shell
  91, Python 446, JS 67); gate extended (`scripts/purity-doc.py`: ledger, docs, self-test, chapter); manual
  "Non-Lean Surface" generated; `c/ideil_gui_mac.h`; 9 dead QA tools removed; third-party notices completed
  (Lean runtime + GMP, lean4lean, raylib + GLFW, Verso assets). qa.sh PASS (632 s), engine 300/0, gui-regress
  0 px, bundle --test, mac-menu-check, mac-smoke PASS; gui-smoke PASS on rerun (one `t1b_fresh_flow` flake).
  0 new crash dumps. Product 94.2 % Lean. `docs/status/WP6-E.md`.
- 2026-11-11 18:40 B3 (Opus, `wt-b3` from `1027aa5`, main `fb10f61` merged): `Ideil/Engine/Client.lean`, one engine
  client core (frames, ids, pending table, await/timeout, fail-pending, reader/stderr tasks, exit report, orderly stop
  then kill); External and Supervised are adapters on it (wire traffic, ids, timeouts, status strings unchanged).
  Also watchLimit, `Rt/Proc.psSample`, kind names, `Kernel/Types`. 46 new engine-test checks (`R6B3Client`: in-process
  fake peer + scripted fake children). qa.sh **PASS** (542 s), names: unit / stub identical, engine = base + 46;
  engine 300/0 (301 with Mathlib), Mathlib pty 8 OK, gui-smoke, gui-regress (0 px), bundle --test PASS;
  mac-menu-check and mac-smoke PASS on rerun (focus flakes). CPU 50k: ext 6.0 / sup 6.1 % (base 5.9 / 5.6). 0 new
  crash dumps. `docs/status/WP6-B3.md`.
- 2026-11-11 B5a (Opus, `wt-b5a`): view-model foundation. Decision `WP6-B5-view-models` (content + semantic
  targets, painters keep geometry, one hit map per front end, B5b–B5i checklist). `VM/Types`, `VM/Hit` (`Map.of`:
  layout once, layers in today's priority) replace `PxFrame.toCell`'s 19-step ladder, `actionAt?`, `cellFrac`;
  `Layout/{Rect,Px,Cells}`; the frame's layout passed to every painter; typed frame and title targets; status
  ranges once per frame. `R6B5aHit` (33 scenes, landed first on the old code): digests and 122 MB dumps identical.
  Stub keystroke frame 4.5 → 3.4 ms, targets file 1.05 → 0.14 ms. qa.sh PASS (584 s, main `fb10f61` merged),
  names = main + 34, gui-smoke, gui-regress 0 px, bundle --test, mac-menu-check, mac-smoke PASS; a4_live_check
  fails on main too (1× display). 0 new crash dumps. `docs/status/WP6-B5a.md`.
- 2026-11-11 19:27 D3a (Opus, `wt-d3a`): Architecture part — 12 chapters + 2 D3b placeholders (~20k words, 35 build-checked Lean examples), docs-coverage module mapping gated 93/93 outside UI/GUI (UI/GUI report-only 11/144); qa.sh PASS 566 s, docs-build PASS (57 pages); captures docs/qa/round7/d3a; `docs/status/WP6-D3a.md`.
- 2026-11-11 19:48 C1 (Opus, `wt-c1`): style gate — `scripts/style-check.sh` (10 text rules, --list/--enforce/--fix-safe/--explain/--selftest, --package C2a…C2f) + `lake exe ideil-doc-check` (missingDocs exemptions; --tsv for D4); qa.sh stages `style`, `doc-check` report-only, `scripts/style-enforced.txt` empty; counts 11,845 text violations (332 fixable), 3,298 / 7,851 public declarations undocumented; main `5589706` merged, qa.sh PASS 569 s; `docs/STYLE.md`, `docs/review/STYLE-WORKLIST.md`, `docs/status/WP6-C1.md`.
- 2026-11-11 20:30 H1 (Sonnet, `wt-h1`): per-file header is licence + authors, no copyright line — style-check and purity-doc gates, `--fix-safe` rewrites the old header, 182 files converted (45 Lean, rest C/ObjC/shell/Python/JS/HTML/plist), Credits and About string reworded; `docs/status/WP6-H1.md`, `docs/decisions/WP6-H1-headers.md`.
- 2026-11-11 20:40  F-2 done in `wt-f2` (not merged): QA9-201 … 208 (keys: VS Code's macOS bindings in the key map, menus /
  palette / references agree; web Lean button; theme sample marks; lean: links need a user gesture, lean:source bounded;
  five flakes; launch 9 s → 2.7 s (elan's channel lookup); leftovers; a4 live check at 1×, live resize verified at 1×).
  Main `0ba0aff` merged; R6B5aHit digests key-reference + theme-editor regenerated. qa.sh PASS (639 s), engine run.sh
  300/0, home-leak clean, gui-regress 0 px, bundle --test, mac-menu-check, mac-smoke PASS, gui-smoke 3 in a row green
  (one earlier v6_pages tooltip flake). 0 new crash dumps. `docs/status/WP6-F2.md`.
- 2026-11-11 C2f2 (Sonnet, `wt-c2f2`): style pass over LeanTests G–Z (42 files) + manual leftovers — header/module-doc/line-length/ticket/doc all 0, names and counts of the three test binaries identical to main (1076 / 2958 / 349); entries appended to style-enforced.txt; `docs/status/WP6-C2f2.md`.
- 2026-11-11 21:00 C2f-1 (Sonnet, `wt-c2f1`): style pass over LeanTests Unit, Engine, [A-F]* and Support (35 files): 2,088 long lines, 464 ticket lines, 235 undocumented, 35 module docs -> 0; 149 helpers private; names/counts of the three test binaries identical to main 03bd063 (1,076 / 2,958 / 349); entries appended to style-enforced.txt. `docs/status/WP6-C2f1.md`.
- 2026-11-11 22:05 X3 (Opus, `wt-x3`, not merged): the acceptance suites run in parallel — `scripts/accept.sh` (one
  build, every lock-free check at once, the short real-input tail under `/tmp/ideil-gui.lock`, crash dumps, one
  table); scripted GUI runs are background instances (`IDEIL_GUI_BACKGROUND=1`, `c/ideil_gui_bg.m`: never active,
  windows off-screen) and need no lock; `scripts/par.py` with machine-wide `IDEIL_TEST_SLOTS`; sharded pty
  (`tests/pty/run_par.py`), engine lanes, qa.sh stages at once; `scripts/gui-lock.sh` (owner, stale detection);
  tree-state stamps (mac-smoke reuses gui-smoke / bundle test). Old → new: gui-smoke 741 → 68 s, pty 520 → 129 s,
  engine 338 → ~150 s, gui-regress 206 → 70 s; accept.sh alone ~5.5 min of work (phase 2 ~3.2 min, lock held ~2 min).
  Equivalence: pty 225/225 outcomes, engine 301/0, goldens 0 px (the old foreground run failed 2 on a hover), four
  deliberate breakages reported. Three worktrees at once: all phase-2 checks pass; menu-check's newest-pid
  interference found and fixed. Fixed-path / port races in the unit tests (C4, Engine, B7) fixed; test_crash serial
  post-pass. `docs/status/WP6-X3.md`, `docs/decisions/WP6-X3-parallel-tests.md`.
- 2026-11-11 22:20 B6 (Opus, `wt-b6`): module layering made real and gated — 8 upward imports + 2 layer cycles at
  `5589706` fixed by moves, 0 exceptions (`docs/review/LAYERING.md`, decision `WP6-B6-layering`): Kernel.Types gets
  ElabResult, SrcPath → Engine, AbbrevTable → Lang, Edit.Run → UI.RunEdit, Core.Document IO half → Project.Document,
  decoder → Term.InputEvent / Event → UI.Event; UI core placed below Project, shell (App, EngineBridge, Launch) above.
  `scripts/layer-check.sh` = qa stage `layer` (self-test, no Lean.* in the UI core, lean --deps-json cross-check).
  Head `69fa7ef` + status (main `03bd063` merged): qa.sh PASS 604 s, names identical (1076/2958/349), R6B5aHit dumps
  identical, engine 300/0, home-leak clean, gui-smoke, gui-regress 0 px, bundle --test, mac-menu-check, mac-smoke PASS.
  0 new crash dumps. `docs/status/WP6-B6.md`.
- 2026-11-11 B5b (Opus, `wt-b5b`): the B5 pilot — find bar and key reference on view models (`VM/Find`,
  `VM/Help`), cell painters `CellFind`/`CellHelp` returning their hits, the cell hit map `VM/CellHit` asked by
  the reducer, `PxFind`/`PxHelp` as `hits` + `ops`, layers `ofHits`/`modal`; the twins deleted. +297 lines /
  +106 code lines: no reduction per surface, so B5c–B5i are cancelled (owner); the decision documents the
  pattern for a later conversion. Main `a93dbee` merged: R6B5aHit digests identical to main's, names = main +
  22, accept.sh ACCEPT PASS (13 checks, 348 s), 0 new crash dumps. `docs/status/WP6-B5b.md`.

- 2026-11-11 C2b (Opus, `wt-c2b`): style pass over `Ideil/Engine/`, `Ideil/Project/`, `EngineMain`, `Main`,
  `Ideil` (41 files): headers, module docstrings, 470 → 0 undocumented, 333 → 0 ticket refs, 147 → 8 long
  lines (string literals only); token reduction and test names unchanged; 37 files enforced; wrong docstrings
  corrected (three engines in `Engine.Types`, Serve's backslash, …). `docs/status/WP6-C2b.md`.

- 2026-11-11 C2e (Opus, `wt-c2e`): style pass over `IdeilGui/`, `IdeilGui.lean`, `lakefile.lean` (16 files):
  957 → 0 gate violations (122 → 0 undocumented, 555 → 0 ticket refs, 261 → 0 long lines); every binding
  documented from its C side, the lakefile explained for newcomers; tokens, test names and the build graph
  (traces, link files, binaries) unchanged; 16 files enforced. `docs/status/WP6-C2e.md`.
- 2026-11-11 B5j (Opus, `wt-b5j`): the four largest UI modules split by responsibility, pure moves —
  `State` → 13 parts under `UI/State/` (re-export), `EngineBridge` → 8 (+ hooks), `View` → 5 cell-painter
  parts (+ composition), `App` → 6 (+ terminal front end); minimal per-part imports (a DAG); `poll` moved
  whole, `runCmd`'s 49 `.io` arms extracted verbatim as `runJob`; 5 helpers lose `private`. Declaration
  dump identical to the base except `runCmd`/`runJob`; names 1076/2980/349 identical; R6B5aHit identical;
  layer PASS, 2 Shell rows. Build time unchanged within noise (importers still use the umbrellas). Main
  `569a842` merged: accept.sh ACCEPT PASS (13 checks, 407 s), 0 new crash dumps. `docs/status/WP6-B5j.md`.
- C2a (Sonnet, `wt-c2a`): style pass over `Ideil/Core`, `Edit`, `Lang`, `Term`, `Rt`, `Kernel` (54 files) and the abbreviation generator's header: header, module-doc, line-length, ticket and doc gates 0 (was 55, 1, 104, 109, 557); comparator identical for all files, name lists identical (1076, 2980, 349), docs-build PASS, accept.sh ACCEPT PASS (13 checks). `docs/status/WP6-C2a.md`.
- C2d-B (Opus + one Sonnet rewrap helper, `wt-c2db`): style pass over the 45 other `Ideil/UI/*.lean` modules (cell-side surfaces and UI services) and the codicon generator (header, module docstring, rows wrapped; `Codicon.lean` regenerated, same table): header, ticket, doc gates 0 (was 43, 530, 423), line-length 358 → 4 (string literals in `Diff`, `Git`, `Session`); tokens identical for all 45 files, name lists identical (1076, 2980, 349), docs-build PASS, 42 files enforced, accept.sh ACCEPT PASS (13 checks). `docs/status/WP6-C2db.md`.
- C2d-A (Opus + one Sonnet rewrap helper, `wt-c2da`): style pass over 48 UI files (State, EngineBridge, View, App, Reduce, Update, Layout, KeyMap, Commands, Infoview, Event, AppMsg, Launch): header, ticket, blank-lines and doc gates 0 (were 11, 1595, 6, 515), line-length 380 -> 10 (string literals in Build, Config, Reduce, State/Layout); 44 files enforced. Token reduction (a stricter, interpolation-aware tool, which caught and reverted two string-internal breaks) identical for all 48; C2a/C2b/C2e files re-checked with it: identical. Names 1076/2980/349 identical; layer, docs-build PASS; 12 wrong docstrings corrected. accept.sh ACCEPT PASS (13 checks, 542 s), 0 new crash dumps. `docs/status/WP6-C2da.md`.
- C2c (Opus + one Sonnet helper, `wt-c2c`): style pass over `Ideil/UI/Run*`, `Px*`, `Theme*`, `ColorPicker`, `VM/` (73 files) and `gen-theme-vscode.py` (header, module docstring, rows wrapped; values identical): header, ticket, blank-lines and doc gates 0 (were 69, 987, 9, 715), line-length 1,826 → 25 (string literals; 11 files not enforced, 62 entries enforced); token reduction identical for all 73, name lists identical (1076, 2980, 349), docs-build PASS, accept.sh ACCEPT PASS (13 checks). Findings: unreachable handler arms in RunCore / RunBlueprint. `docs/status/WP6-C2c.md`.
- D4 (Opus, `wt-d4`): API reference generated for all 277 production modules (6,963 public declarations, 3,734 blocks, 12 layer pages, 3 program pages; `scripts/api-coverage.sh` gate = qa stage `api`; allow-list `manual/api-allow.txt` empty after C2c/C2d merges), `{api}` module links and `{name}` links into it, source locations `ideil:source/…` opening the shipped source read-only (`Ideil/Project/OwnSource.lean`, `[read-only: IDEiL source]`), `Contents/Resources/src` (327 files, 3.8 MB, MANIFEST), one build identity (`scripts/identity.sh`: slot stamped into the bundled binaries; `--version`, About, Info.plist, manual footer + This Build, manifest; `bundle-app --test` checks). Site 16 → 76 MB, 57 → 347 pages, app 382 → 445 MB. `docs/status/WP6-D4.md`.
- F-3 (Opus, `wt-f3`, head after this line's commit): 15 rows `QA9-301…315` — fixed: tab-switch import race (the A06 badge), stuck-worker rule on CPU time (never fired under load → 7.0 s), big paste / B8 / lights-check / Ctrl-R runaway tests robust under load, hello pid used + `diagRev` removed, `Req.restart` removed, unknown-identifier action not offered (manual engine table), engine usage + 4 files enforced, `findNode` / status fingerprint, `fontPt`, nested headers, second module doc, `v6_pages` tooltip (scripted move vs older real pointer), stale doc-check inputs; decision: historical names (archive → `ideil_gui_extra_a`). Forks: verso `sbs` `af43fa3d`, verso-blueprint `sbs` `01221494` (vendored marked, D3, d3-graphviz; pages load with the network refused: 0 remote requests on 11 pages); `/tmp/rok5`, `/tmp/noper5` on the new pins; fork browser 6/93/95 (baseline 6/92/94 + the new test). accept.sh ACCEPT PASS (13 checks), main `e5563c0` merged. `docs/status/WP6-F3.md`.
- D3b (Opus, `wt-d3b`): the Architecture part's user-interface and GUI-shell chapters: the two placeholders rewritten and 12 new chapters (UI: map, State and Events, The Reducer and Commands, Editing and Navigation, Around the Editor, Layout and Cell Views, Pixel Chrome and Hit Testing, Themes, Math Preview, The Shell Loop and the Engine Bridge; GUI: The GUI Shell, GUI Rendering and Input, Web Tabs and Native Integration, Testing the GUI), ~22 000 words, 27 checked `#eval` examples, `{api}`/`{name}` throughout; the module gate of `docs-coverage.sh` now gates every module (277/277; mutation-checked); API pages regenerated; captures `docs/qa/round7/d3b/`; docs-build PASS (359 pages); status `docs/status/WP6-D3b.md`.
- QA-3 (Opus, `wt-qa3`, tested `cce5935`): manual, Help menu, bundle, docs↔code, ledger / licences, gates. Bundle `--test --dmg` OK (449 MB app, 136 MB dmg, identity one line everywhere, `src/` 326 files = the commit by hash), menu bar 2.6 s, offline proof: blueprint sites 0 remote, manual 359 remote (`marked` CDN tag). 16 rows `QA9-501…516` (2 P2: docs-build passes a broken `{ref}`; the manual's CDN `marked`; 6 P3, 8 P4). PASS-3 / FINDINGS-3 text in the hand-back (the harness refused the report files).
- 2026-11-12 04:00 F-4 (Opus, `wt-f4`, head after this line's commit; one Sonnet subagent for row B's string gaps): rows `QA9-401…412`. Dead code deleted: the unreachable blueprint serve/open path and pending opens (owner `RunWebJump`, nothing user-visible lost), unreachable arms and constant hooks, unproduced `AppJob`s (`runJob` exhaustive), `Overlay.popup`, `State.sidebar`, unread fields; `UIConfig.chrome` kept (live); 8 history names renamed (token proof). Style gate 0 violations, 705/705 files enforced; `linter.missingDocs` on (it exposed a doc-check cross-file exemption bug: fixed, 6 docstrings). 30 docstrings corrected. Verso `fix/docstring-raw-html` → `sbs` `3ed2a180` (raw inline HTML renders as text; 769/0), manual + `/tmp/rok5`, `/tmp/noper5` on it, docs build without the `marked` CDN exemption (0 remote refs). Load flakes fixed (first screen, spawned-child first line, S5 session, CPU-time performance checks): second three-copy run clean, no retry. Check names = main − 5 (tests of removed code). accept.sh ACCEPT PASS (13 checks, 355 s, no retry). `docs/status/WP6-F4.md`.
- 2026-11-12 06:15 QA-2 (Opus, `wt-qa2`, tested `5cb489e`, bundle identity `0.0.1 (commit 5cb489e9da24, source 483b645f85dd, …)`): regression after B, C and F. `accept.sh` ACCEPT PASS (13 checks; unit / gui-test retried once under load). A/B with the QA-1 build `65eac3b` (built in a temporary worktree) on the same files at 1×: 38 states, every difference a listed intended change (QA9-115, QA9-203, QA9-202, QA9-110, math preview default), probe sequences of the Rokicki journey identical. Journeys on Rokicki (goals, hover, definitions, references, completion, search / replace with captures, git commit on a scratch branch, terminal, Markdown, image, math), Noperthedron (blueprint open / second open fresh, node → source, Reveal, Lean button, detach, resident rebuild: save → reload 3.2 s), oldtc (external): pass. Watchdog replaced the worker in 10.8 s quiet / 14.2 s with 72 busy processes. Perf equal to QA-1 (frame 17.0 ms, idle 0.25 %, web tab 1.45 %, 40k-line 5.5–6.6 %, memory flat over 200 opens). Soaks: TUI 30 min (108k keys), GUI 30 min (6 seeds): one freeze found. Rows `QA9-601…615` (3 P2, all pre-existing: a malformed `lean-toolchain` + Blueprint Open freezes the app; the theme editor's Save writes `~/.config/ideil/theme.conf` despite `IDEIL_THEME=off` — **this pass wrote the owner's file at 05:49:57**; a loose file never elaborates while elan's lookup hangs), 7 P3, 5 P4. `PASS-2.md` written; `FINDINGS-2.md` refused by the harness (text in the hand-back). Captures `docs/qa/round7/qa2/`, tools `docs/qa/round7/tools/qa2_*`. 0 new crash dumps.
- 2026-11-12 06:51 F-5 (Opus, `wt-f5`, head after this line's commit; one Sonnet subagent for PASS-3 / FINDINGS-3): rows `QA9-501…516` all fixed (`docs/status/WP6-F5.md`). Docs build fails on the generator's errors and on an example's warning (`docs-selftest`); `dist/ideil` finds the app's manual; both web toolbars in a split (`web:2:*`); the macOS app's keys are VS Code for Mac's (`docs/decisions/WP6-F5-keys.md`, 39 of 84 commands changed, new Copy Line Up / Indent / Outdent, terminal unchanged, real input on the bundle); licence texts in the app and the manual (`vendor/licenses`, checked by `bundle-app --test`); verso fork `fix/page-tag-anchors` `35bc5b74` → `sbs` `ea2e2ab3` (origin only): 356 page anchors → 0 broken, rok5 / noper5 moved to it; idle web tab 140 → 20 ms / 10 s; interrupted reload no error page; the regex budget shown; status hint `F1 commands`. Goldens v3_3–v3_6 and R6B5aHit digests regenerated (legit: hint, key chips). Acceptance in the status file.
- 2026-11-12 08:25 F-6 (Opus, `wt-f6`, head after this line's commit; main `a5bbc3b` merged): rows `QA9-601…615` fixed and `QA9-616` (F-5's terminal F1) added and fixed (`docs/status/WP6-F6.md`, `FINDINGS-2.md` reconstructed with its Fixes section). QA9-602 closed: one settings directory (`IDEIL_HOME`, else `IDEIL_CONFIG`'s folder), the theme editor's Save honours `IDEIL_THEME=off`, every launching script runs with a scratch `HOME` + `CFFIXED_USER_HOME` (`scripts/home-isolate.sh`), `accept.sh`'s `home-guard` row (planted write in scratch branch `f6-planted` → ACCEPT FAIL naming the path); the owner's `theme.conf` untouched. Loop guard + explicit exits, `Rt.sysroot` (no elan lookup), orderly quit on TERM/HUP/INT with tracked children, goal width, key names from the key map. Digest `panel-terminal` regenerated; no golden. `accept.sh` ACCEPT PASS (14 checks, home-guard PASS: no change to 602 paths).
- 2026-11-12 08:28–11:10 R (Opus, `wt-r` from `7c1e432a`; one read-only Sonnet subagent for the status-file numbers): final regression, report, hand-off. Cut by a network drop (≈ 09:00) and the owner's restart (≈ 09:14); `/tmp` test projects recreated offline (≈ 42 MiB). `accept.sh --force`: pass 1 (`7c1e432a`) and pass 2 ACCEPT PASS (14 checks, home-guard PASS: no change to 602 paths, 0 new dumps); gates one by one PASS; forks at baseline (verso 770 / 0, verso-blueprint browser 6 / 93 / 95 same six, subverso declaration sources OK); sites offline 0 remote, 0 broken anchors; journey on the bundle on Rokicki, Noperthedron, oldtc pass. Fixed: QA9-701 (Cmd-0 typed `0`), QA9-702 (chord message `Ctrl-P` for `Cmd-P`), QA9-703 (tmpfiles flow vs another worktree's live instance); pass 5 on the final code (`052a9d00`) ACCEPT PASS. Redacted two passages on the embargoed upstream matter (WP6-S6 status and decision). `docs/NIGHT-REPORT-6.md`, HANDOFF "Round 6 complete", `docs/status/WP6-R.md`.
- 2026-11-12 11:55 W1 (Opus, `wt-w1`, head after this line's commit; based on main `7c1e432a`): watch mode — `scripts/watch.sh on|off|status [--suite gui-smoke|gui-regress|golden|docs-shots|t1b]`, state in `.git/ideil-watch` (off by default; the owner's toggle, agents honour it), one watched run machine-wide (`/tmp/ideil-watch.slot`, non-blocking), the GUI lock per flow taken without waiting and yielded to any waiter; test-only hook `IDEIL_GUI_BACKGROUND=watch` (`c/ideil_gui_watch.m`: shown, click-through, raised once, never active, private pasteboard, caption below the window). Watched gui-smoke PASS (180 shots, t1b expects identical to hidden), watched gui-regress goldens 9 × 0 px; toggle off: accept plan identical to main; home-guard fails on main and here alike from the installed `/Applications/IDEiL.app` (not a test run). `docs/status/WP6-W1.md`.
- 2026-11-12 12:10 F-8 (Sonnet, `wt-f8` from `d01289be`): brand gate (two round-5 bundle-name lines reworded) and doc-check's `IdeilGui.Main` .olean (module target added to qa prebuild, doc-check stage and accept build); docs/status/WP6-F8.md.
- 2026-11-12 13:05 F-7 (Opus, `wt-f7` from `7238ebda`, main `10dbfd03` merged; no subagent): window resizing from the owner's hand test. QA9-801: the title row's monitor took AppKit's resize margin (top edge, top corners, the top of the side edges) as window drags; now it defers where the frame view's own hit test claims the press. QA9-802 (the recording: 33.8 size changes a second, 16.7 / 33 ms alternating): raylib's single vertex buffer made the GPU wait at every rounded shape (compose 9.4 → 1.6 ms), `Screen.set` copied its row on every write (heavy layout 14.9 → 1.4 ms), ~440 thread hand-offs a frame (text runs queued, chrome ops direct: ~10); live frames 60 → 115–119 a second at 1000 × 700, 24 → 106 with two groups, a web tab and the panel, 95–99 % one 120 Hz refresh apart; keystroke frames 12.1 → 3.7–4.1 ms. `a4_live_check.sh` extended (eight zones, minimum size, title drag, pacing bounds; in mac-smoke's locked part; fails on `7238ebda`), `LeanTests/WindowResizeDrag.lean`. `accept.sh`: ACCEPT PASS (14 checks, home-guard PASS, 0 new dumps). docs/status/WP6-F7.md, docs/decisions/WP6-F7-resize.md.

- F-10 (flaky doc-check): `IdeilGui/Main.lean` was built with different options by the `ideil-gui` executable and the `IdeilGui` library, so the api stage rewrote its `.olean` while doc-check read it; the executable now has the library's options, `IdeilGui.Main` is out of the build lists, five full `qa.sh` runs pass with the `.olean` untouched (docs/status/WP6-F10.md).
