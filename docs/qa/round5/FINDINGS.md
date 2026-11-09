# Final QA round Q (QA7-4): the whole product, both shells (round 4)

Build: `claude/ideil-research-scope-az6yia` at `4ab3900` (F-3 landed). `lake build --wfail` → `Build completed
successfully (368 jobs)`; `lake build ideil-gui ideil-engine` → `(396 jobs)`; `bash scripts/bundle-app.sh --test` →
`document: PASS`, `argv: PASS`, `worker: PASS (ideil-engine --engine supervised from …/dist/IDEIL.app/Contents/MacOS)`,
`bundle-app: OK /Users/eric/Github/IDEIL/dist/IDEIL.app` (not installed). Apple M2 Ultra, macOS 26.6.2, Retina;
IDEIL on Lean 4.35.0. Solo, main checkout, no product code changed. Wall clock 10:19–11:05 plus this write-up.

**Mode: scripted GUI** (`docs/decisions/WP4-Q-mode.md`): the Automation probe timed out (exit 124) again, so the GUI
was the real `ideil-gui` driven by `scripts/gui-drive.sh` scripts (`/tmp/q/scripts/*.txt`; `menu` steps = the macOS
menu bar's events) with the real WKWebView (`IDEIL_WEB_TRACE=1`), and the TUI got real input through
`tests/harness/cli.mjs` (SGR 1006 mouse). Environment: `IDEIL_CONFIG=/tmp/q/config/*`, `IDEIL_RECENT/THEME/SESSION/
SCRATCH_HISTORY/RECOVERY=off` (or `/tmp/q/…` paths for the session/recent checks), `IDEIL_OPEN_URL=/tmp/q/open.sh`;
gui-drive's own defaults for the GUI. Projects: `/tmp/q/proj` (git repo: 3 Lean files, `.md .toml .json .yml .sh .py`,
images), `/tmp/q/sA`, `/tmp/q/sB` (session), `/tmp/rok4` (Rokicki copy, Lean **4.34.1** → external engine; `git status`
clean before and after), `/tmp/ideil-preflight-mathlib` (4.35.0, Mathlib, supervised: soak, docs, infoview; scratch
files `QaSoak.lean`, `QaSoak.md`, `QaDocs.lean` added and removed). Evidence: `docs/qa/round5/shots/q4_*.png` (157,
git-ignored; `q4_smoke_*` are the 21 mouse scripts' shots), soak log `/tmp/q/soak/log.txt` + `samples.json`.

**Home directory:** one harness session (T9–T21) lost its `--env …=off` flags to zsh's non-splitting `$E` and wrote
`~/.config/ideil/scratch` (4 lines, 10:26). Deleting it was refused by the permission classifier; **the user should
`rm ~/.config/ideil/scratch`** (it did not exist before). `~/.config/ideil/config` is untouched (mtime 00:23).

**Result: 58 scenarios** (35 TUI, 23 GUI) → 49 pass, 1 partial, 7 fail, 1 not concluded; Rokicki end to end 12/12 steps pass
(one P2 glyph bug seen there); 20-minute supervised soak with RSS: pass (parent 60 → 69 MB, worker 819–847 MB, the
runaway `#eval` stopped by the F-3 cap, nothing left after quit); **21/21 mouse scripts re-run** (gui-smoke PASS,
108 shots read): 19 pictures match their intent, 2 show a defect (QA7-406, QA7-407); infoview checklist pass in both
shells. **7 new bugs QA7-401..407: 0 × P1, 2 × P2, 5 × P3.** Every reachable fixed QA7 row re-verified: 24 hold, none
regressed (consolidated table at the top of BUGS.md's round-4 section).

## 1. Scenarios

### 1a. TUI (harness, 120×40 unless noted; `click` = SGR press + release)

| # | steps → observed | verdict | evidence |
|---|---|---|---|
| T1 | TUI no-arg launch cwd /tmp/q/proj → Welcome tab (Start/Recent projects/Recent files, hint row), tree rooted at proj, status `Welcome [read-only] … engine: off`. pass | pass | TUI dump |
| T2 | Welcome click Open Folder… → path prompt `> /private/tmp/q/proj/` rows [Open this folder] .. docs/ Proj/; click [Open this folder] → `Workspace: proj`, recent projects row `proj /private/tmp/q/proj ×`. pass (cwd shown as realpath /private/tmp: node's cwd) | pass | TUI dump |
| T3 | tree click README.md → Markdown highlighting (bold #c586c0, emph #9cdcfe, code #ce9178, link #dcdcaa + url green italic); tree dims lakefile.toml.bak (text) only; status `Markdown`. pass | pass | TUI dump |
| T4 | ≡ ▸ View (31 items at 40 rows, all visible) ▸ Open Preview to the Side → split, G2 preview with ▾ headings, quote │, bullets, fenced lean/sh code, rule. pass | pass | TUI dump |
| T5 | typing in source G1 → preview heading updated within 0.6 s (live refresh). pass | pass | TUI dump |
| T6 | click ▾ heading in preview → ▸ folded (H1 hides everything below), click again unfolds. pass | pass | TUI dump |
| T7 | click link span in preview → `Opening https://example.com` (went to /usr/bin/open: real browser; later runs set IDEIL_OPEN_URL). pass | pass | TUI dump |
| T8 | Ctrl-Q dirty → dialog `Quit` `Unsaved changes in README.md.` [Save All] [Discard] [Cancel] + message line keys; click [Cancel] closes; again, click [Discard] → exit, file untouched (git). pass | pass | TUI dump |
| T9 | TUI file arg sample.toml (default engine) → `engine: -`, `TOML`, no child process (proc children []), TOML highlighting (keys #4ec9b0, strings #ce9178, comment italic green). pass | pass | TUI dump |
| T10 | Ctrl-P sample.json/.yml/.sh/.py → status JSON/YAML/Shell/Python, per-language colours, still no child. pass | pass | TUI dump |
| T11 | status `Python` click → Select Language Mode pick (current marked); click Plain Text → plain; ≡ View ▸ Change Language Mode… → Lean 4 → `supervised ✓ (pid …)` worker 380 MB; back to Python → `engine: -`, no child (QA7-116 holds). pass | pass | TUI dump |
| T12 | `\alpha ` typed in TOML stays literal. pass | pass | TUI dump |
| T13 | docs/a.png → `[Fit] [1:1] [+] [−] fit` + centred `[image 2×3 PNG]` box + `a.png 2×3 PNG 80 B`, read-only; [+] → 100 %, wheel up → 150 %; a.svg opens as Plain Text with `SVG preview is not supported`. pass | pass | TUI dump |
| T14 | tab strip: middle-click closes a.svg; drag tab 1 → `Moved sample.toml to position 4`; wheel on the strip without overflow: no-op. pass | pass | TUI dump |
| T15 | 80×24: no bar; status right press → panel menu with first row `Menu ▸` (QA7-303); Menu ▸ View → 31-item submenu scrolls (`▲` dim at top, `▼ 8 more`, wheel → `▲ 1 more`/`▼ 7 more`) (QA7-302). pass | pass | TUI dump |
| T16 | split (Split Editor Right from the menu) → G2 untitled-1.lean placeholder `Open a file in this group (Ctrl-P) or drag a tab here`; drag tab sample.toml into G2 → `Moved sample.toml to the other group`; border drag 60→75, double-click resets to 60; middle-click G2's only tab → joined. pass | pass | TUI dump |
| T17 | palette (F1) MRU: `View: Toggle Sidebar … recently used ×` first, `File: Save … other commands`. pass. BUT commands picked from the ≡ menu tree (Split Editor Right, Change Language Mode…, Open Preview to the Side) are not recorded → QA7-401 (code: RunMenu.runMenuAction `.command c => run c s` bypasses recordThen; only Update.menuCommand records) | pass (palette) / fail (≡ picks, QA7-401) | TUI dump |
| T18 | status `F1 help` click → Key Reference with `[×]`; wheel scrolls; `[×]` closes; reopen + click outside closes. pass | pass | TUI dump |
| T19 | tree right press on folder → Open / Close Folder, Open as Workspace, New File…, New Folder…, Rename…, Delete…, Reveal, Copy Path, Refresh; New File… → prompt with `[Create]` row, click → `Created qa_new.md` (opened); Rename… → `[Rename]` click → `Renamed to qa_ren.md`; Delete… → dialog `Delete qa_ren.md?` [Delete] [Cancel] → `Deleted qa_ren.md`, tab closed. pass | pass | TUI dump |
| T20 | Sorry Tracker (≡ Blueprint ▸ Sorry Tracker) → `Sorries (2)` = grep -rnw (Nav.lean:10, Sorry.lean:1); row click jumps (Ln 1, Col 24); a second unsaved sorry: status stays `? 2 sorries` while typing, reopening the tracker merges the buffer → (3) `Sorry.lean:2:22 b2`; deleting it + Ctrl-S → (2) and `? 2 sorries`. pass (count is refreshed on open/save/[Refresh], not per keystroke: by design) | pass | TUI dump |
| T21 | scratchpad (≡ Lean ▸ Scratchpad) supervised: `#eval 2+2` ✓ 4, `#check Nat.add_comm` ✓ signature, `#eval (1 : Nat) / 0` ✓ 0, `#eval foo` ✗ Unknown identifier; click on an output row re-runs it; [History] → pick list (4 rows), row click fills `λ>`; [Clear] → `Scratchpad cleared`. pass | pass | TUI dump |
| T22 | TUI `ideil /tmp/rok4` (IDEIL_GIT=on) → Welcome + tree rooted at rok4, status `⑂ main \| blueprint`; status `blueprint` click → reader TOC in 581 ms: title, `Built 2026-11-09T15:18:24Z · 9 chapters · 58 nodes · ✓ 58 ? 0 ○ 0`, `[Rebuild]  [Open in Browser]` (no web-view button in the TUI: QA7-204 holds), 7 chapter rows + Dependency Graph + Blueprint Summary. pass | pass | TUI dump |
| T23 | reader chapters 1–7 by click: prose with Unicode math (qₖ = pₖ₊₂, ∑_(k ≥ 0) (dₖ)/(2ᵏ⁺¹), ≡ (mod 4)), boxes `│▾ Lemma 2.2 (odd_prime_basic) ✓ Lean: … +1 [uses: Definition 2.1]`, `▾ Proof` folds to `▸ Proof` on click, wheel scrolls 3 rows/notch, `uses:` link scrolls to Definition 2.1, Backspace / ◀ Contents back; no raw TeX left on any chapter. pass | pass | TUI dump |
| T24 | `Lean: RokickiConstant.oddPrime` click → Defs.lean opened at Ln 128 (`noncomputable def oddPrime` is line 128), path `/tmp/rok4/RokickiConstant/Defs.lean` (Copy Path), Ctrl-P `Defs.lean` shows `open` and focuses the same tab (no duplicate: QA7-201 holds); engine `external ⟳ L1 [v4.34.1]`. pass | pass | TUI dump |
| T25 | Dependency Graph page `View Full Graph` (QA7-208 holds); Blueprint Summary page: `Total entries58completed: 58; …`, `Ready now0Entries with…`, `Fully closed58Local code…` → QA7-402. fail | fail | TUI dump |
| T26 | Work Queue (≡ Blueprint ▸ Work Queue) → `Work Queue (0)` `Nothing to do: every blueprint node is formalized` in 98 ms; manifest: 58 nodes all `formalized`/`formalizedWithAncestors`. pass | pass | TUI dump |
| T27 | Sorry Tracker on rok4 → `Sorries (1)` `? Comparator/Challenge.lean:26:3 rho_irrational` = `grep -rnw sorry --include='*.lean'` minus .lake/_out (1 hit); status `? 1 sorry`. (one dump 100 ms after opening read `(0)`/`No sorry…` before the scan answered; two relaunches gave (1) within 3 s.) pass | pass | TUI dump |
| T28 | TUI reader `[Open in Browser]` → `Building and serving the blueprint (lake exe vbp build --serve)`, URL `http://127.0.0.1:8000/` handed to IDEIL_OPEN_URL after 12 s, curl 200 (154 KB index), manifest 200; ≡ Blueprint ▸ Stop Server → `Build: vbp serve: exit 130 in 21.6 s, 0 errors`, no vbp/python left, port closed. pass (the plain status bar drops `blueprint :8000` at 120 cols, known B1 item) | pass | TUI dump |
| T29 | Basic.lean dirty, `≡ ▸ File ▸ Close Tab` → dialog `Close Tab` `[Save] [Discard] [Cancel]`; click `[Save]` → `Saved /tmp/q/proj/Proj/Basic.lean (8 lines)`, tab closed → `untitled.lean` placeholder (QA7-305) | pass | TUI dump |
| T30 | with that placeholder: `≡ ▸ File ▸ Open Folder…` → prompt starts at the root `/tmp/q/proj/Proj/` (QA7-310); `[Open this folder]` → `Workspace: Proj`; typing `y` into the placeholder works (`untitled.lean*`, QA7-301) | pass | TUI dump |
| T31 | Open Folder…, type `../docs/`, Enter → `Workspace: Proj` (the typed relative path ignored) → QA7-404 | fail | TUI dump |
| T32 | `IDEIL_ENGINE=off`, `≡ ▸ Lean ▸ Quick Fix…` → `No code actions (engine off)` at once (QA7-309) | pass | TUI dump |
| T33 | preflight, `QaDocs.lean` + `lakefile.toml`, supervised ✓; on the TOML tab `≡ ▸ Lean ▸ Scratchpad`, `#eval 1+1` Enter → `The scratchpad evaluates in the active Lean file: open a writable .lean tab first` (QA7-308) | pass | TUI dump |
| T34 | IDEIL_COMMAND_BAR default: the bar with `≡` at 120 cols (T1–T33), gone at 80 cols with `Menu ▸` on the status menu (T15) | pass | T1, T15 |
| T35 | preflight `QaDocs.lean QaSoak.md`: worker pid 55592; Ctrl-PgDn to the `.md` tab: kept; Ctrl-PgUp back: new worker 55649 → QA7-405 | fail | pgrep output |

### 1b. GUI (gui-drive, 140×40, `IDEIL_CHROME=on`)

| # | steps → observed | verdict | shot |
|---|---|---|---|
| G1 | session restore across relaunch: run 1 on `/tmp/q/sA` opens `a1.lean`, `a2.lean`, C-End, quit; run 2 on `/tmp/q/sB` opens `b1.lean`; run 3 on `sA` → tabs `a1.lean  a2.lean`, a2 active at Ln 60, scrolled to line 26, column 1 (QA7-107); two session files `sessions/<hash>` with the tab lines | pass | `q4_s1_A`, `q4_s3_A_restored` |
| G2 | workspace switch with two projects: in `sA`, File ▸ Open Folder… → `/tmp/q/sB/` Enter → tree `sB`, b1.lean restored and active, `Workspace: sB (2 tabs outside it are read-only; 0 modified ones stay editable until saved)`; back to `/tmp/q/sA/` → a2 active, `(1 tab outside it is read-only…)` | pass | `q4_s4_B`, `q4_s4_A_again` |
| G3 | Open Recent across relaunch: `No recent projects or files yet` — every project path here is under `/tmp`, which the recent file drops by design (QA6-117); in-session recent rows work (T2, welcome_mouse) | not concluded | `q4_s3_recent` |
| G4 | preflight `QaDocs.lean`, cursor in `Function.Injective`, Go ▸ Open Documentation → web `open/nav/done https://leanprover-community.github.io/mathlib4_docs/Init/Data/Function.html#Function.Injective` (now in core; anchor present: curl finds `id="Function.Injective"`), `Documentation: Function.Injective` | pass | `q4_d1_mathlib` |
| G5 | `Nat.add_comm` (cursor on `Nat` and inside `add_comm`) → `…/Init/Data/Nat/Basic.html#Nat.add_comm` (anchor present); `Function.injective_iff_hasLeftInverse` → `…/Mathlib/Logic/Function/Basic.html#Function.injective_iff_hasLeftInverse` (anchor present). Observation: with the cursor exactly between `Nat` and `.add_comm` the answer is `Nothing to look up at the cursor` | pass | `q4_d3_mathlib`, `q4_d4_*`, `q4_d3_init` |
| G6 | `myLocal` (project-local) → `No hosted docs for myLocal (project-local)`, no web window | pass | `q4_d1_local` |
| G7 | infoview: `constructor` line → `Tactic state 2 goals`, `case left` / `case right` with hypotheses, breadcrumbs `QaDocs.lean › example`, OUTLINE highlights `example` | pass | `q4_d1_goals` |
| G8 | pin: View ▸ Pin / Unpin at 12:10 (`Goals accomplished ✓`), move to line 8 → header stays `QaDocs.lean:12:10` with the `⌖` in accent; unpin → `8:14`, 2 goals | pass | `q4_iv2_inst`, `_pinned`, `_unpinned` |
| G9 | stale marker: a keystroke → `(updating…)` in the header within 150 ms, gone after the answer (`14:9 No goals`) | pass | `q4_iv_stale`, `q4_iv_after` |
| G10 | split: long file moved to G2 (View ▸ Move Tab to Other Group) → G2 has its own scrollbar thumb (QA7-311 follow-up) | pass | `q4_m1_split_long` |
| G11 | `≡` (6,0) → View at 140×40 lists all 36 items incl. `Open URL in Web View…`, `Close Web View`, key labels | pass | `q4_m1_eq_view` |
| G12 | `≡ ▸ View` at 140×30 → `▲` dim, `▼ 7 more` (QA7-302) | pass | `q4_m1_view30` |
| G13 | `≡ ▸ View ▸ Toggle Sidebar` (sidebar hides), then the palette: menu-bar commands are `recently used`, the `≡` pick is not → QA7-401 | fail | `q4_m1_mru` |
| G14 | 40×12, View ▸ Problems → `The panel needs at least 13 rows (now 12)` (QA7-307) | pass | `q4_m1_40x12` |
| G15 | editor glyphs: `-- αᵒᵈ xᵢ Aᵀ 2ᵏ⁺¹ dₖ fᵐᵒᵖ` drawn `α?? x? A? 2?⁺¹ dₖ f???` → QA7-403 | fail | `q4_glyph` |
| G16 | Welcome (no file, cwd = folder): `Open Folder…` prompt pre-fills the cwd selected, `[Open this folder]`, `..`; Close Folder → `[Open Folder…]` in the sidebar; recent `×` → `Removed proj from the recent projects` | pass | `q4_smoke_welcome_mouse_*` |
| G17 | theme page by mouse: wheel scrolls the slot list, picker with `◂R 35 ▸`, `[OK] [Cancel] [Default]`, `[✓][✗]`, flags, sample click → `token.sorry — from the sample`, double click → picker | pass | `q4_smoke_tm_*` |
| G18 | languages / images / Markdown in the GUI: `{} Markdown` pick (`current` marked), TOML applied; `a.png` `[Fit] [1:1] [+] [−]` + `300%`, the gradient drawn fit; Markdown preview `[Edit source] [Open to the side]`, heading fold, tab menu `Open Preview / Open Preview to the Side` | pass | `q4_smoke_lang_*`, `_image_*`, `_markdown_*` |
| G19 | split by mouse: tab menu `Open to the Side`, border drag, tab drag `Move a.lean to the other group (release)` → `Moved`, `×` on the last G2 tab joins; but the placeholder triggers `lake setup-file … /Users/eric/Github/IDEIL/untitled-1.lean` → QA7-406 | fail | `q4_smoke_split_mouse_*` |
| G20 | dialogs / popups / find bar: quit `[Save All] [Discard] [Cancel]`, Close Tab `[Save] [Discard] [Cancel]`, Delete `[Delete] [Cancel]` (recursive warning), Key Reference `[×]`, hover `Go to Definition` → jumped, find bar `1/6 [↑] [↓] [Aa] [×]` + `Match case: on` | pass | `q4_smoke_dialogs_*`, `_targets_tree_delete` |
| G21 | targets: scrollbar thumb + track paging (92 → 127), gutter `E` click → message, status file menu `Reveal / Copy Path / Revert`, breadcrumbs sibling menu, tab wheel / reorder `Moved type_error.lean to position 1`, Problems row click → jump, `[+]` new shell, `[⟳]` re-run, tree New Folder `[Create]` / Delete | pass | `q4_smoke_targets_*` |
| G22 | `.input` picks: Find in Files `[Search]` row (empty query → `Nothing to search for`), Rename `[Rename]` row — on the keyword `theorem` → QA7-407 | fail | `q4_smoke_input_picks_*` |
| G23 | quick pick by mouse: bar box → Go to file `ok.lean recent`, palette rows, Light+/Dark+ by row click (`Color theme: Light+`), right press `Preferences: Dark+ Theme (Reset) recently used ×` | pass | `q4_smoke_quickpick_*` |

## 2. Rokicki end to end (`/tmp/rok4`, external engine at 4.34.1)

The blueprint site was rebuilt first in the background: `~/.elan/bin/lake exe vbp build` → exit 0 in **40.9 s**
(Lean modules cached; `_out/site/html-multi/index.html` + 9 chapter dirs + `-verso-data/blueprint-manifest.json`,
186 previews, 58 nodes, all `formalized` / `formalizedWithAncestors`).

| step | observed | verdict | shot |
|---|---|---|---|
| 1 open the folder | GUI `ideil-gui /tmp/rok4`: Welcome + tree rooted at `rok4` (`.github _out blueprint Comparator RokickiConstant scripts …`), status `⑂ main ⊗ 0 △ 0 ▤ blueprint`; the repo is clean, so no git marks (correct) | pass | `q4_r1_open` |
| 2 open a file | Go to File `Defs.lean` → breadcrumbs `RokickiConstant › Defs.lean`, engine `external ⟳ L10 [v4.34.1]` → `external ✓ [v4.34.1] \| kernel: cpp (external) \| check: n/a` | pass | `q4_r1_file` |
| 3 Blueprint ▸ Build | `[Build: vbp build: exit 0 in 10.4 s, 0 errors]`, progress lines dimmed, `Problems (0)` (QA7-203) | pass | `q4_r1_build_done` |
| 4 Build and Serve | `vbp serve: serving :8000`, `[Cancel]`, `Preview URL: http://127.0.0.1:8000/`, status `▤ blueprint :8000`; TUI: URL after 12 s, `curl` 200 (154 KB index) and 200 for the manifest | pass | `q4_r1_serving` |
| 5 web window | Blueprint ▸ Open in Web View → trace `open → nav → done http://127.0.0.1:8000/` in **421 ms**; the server log shows `GET … 200` for every `-verso-data/Commands/preview-runtime-*.mjs` and `/-verso-docs.json` (the page's JS ran); View ▸ Close Web View → `closed 1708 352 840 832`. Math / graph pixels: deferred (the in-app shot is the main window only) | pass (content deferred) | `q4_r1_web` |
| 6 reader TOC | Blueprint ▸ Open (GUI) / status `blueprint` (TUI, 581 ms): title, `Built … · 9 chapters · 58 nodes · ✓ 58 ? 0 ○ 0`, GUI `[Rebuild] [Open in Web View] [Open in Browser]`, TUI without the web button (QA7-204) | pass | `q4_r1_reader`, `q4_r2_toc` |
| 7 every chapter | TUI: chapters 1–7, Dependency Graph, Summary opened by click: Unicode math, boxes with `✓ Lean: … [uses: …]`, no raw TeX; `View Full Graph` (QA7-208); Summary `Total entries58completed…` → QA7-402. GUI chapter 2: boxes drawn with `Deco.box`, but `2ᵏ⁺¹` → `2?⁺¹` → QA7-403 | pass / 2 bugs | `q4_r3_ch2`, T23, T25 |
| 8 folds, `uses:`, wheel | GUI by mouse: `▾ Proof` → `▸ Proof`; `uses: Definition 2.1` → scrolled to it; wheel 5 → Definition 2.4 at the top; TUI the same (3 rows a notch) | pass | `q4_r4_fold`, `q4_r5_uses`, `q4_r5_wheel` |
| 9 `Lean:` jump | GUI `Lean: RokickiConstant.oddPrime_mod_four` → `Defs.lean` at Ln 147 (the theorem), breadcrumbs `RokickiConstant › Defs.lean` (not `private › tmp › …`), Go to File lists it `open`: no duplicate tab (QA7-201); TUI `oddPrime` → Ln 128, Copy Path `/tmp/rok4/RokickiConstant/Defs.lean` | pass | `q4_r4_leanjump`, `q4_r4_quickopen` |
| 10 Work Queue vs manifest | `Work Queue (0)`, `Nothing to do: every blueprint node is formalized`; manifest: 58/58 nodes `formalized` → 0 expected | pass | `q4_r6_wq`, T26 |
| 11 Sorry Tracker vs grep | `Sorries (1)` `? Comparator/Challenge.lean:26:3 rho_irrational`, status `? 1 sorry`; `grep -rnw sorry --include='*.lean'` outside `.lake`/`_out` → exactly that line | pass | `q4_r6_sorries`, T27 |
| 12 Stop Server, quit, orphans | Blueprint ▸ Stop Server → `vbp serve: exit 130 in 50.7 s`, `cancelled`; quit; `ps` shows no `vbp`, `http.server`, `lake`, `ideil*`, `lean --server/--worker` | pass | `q4_r1_stopped` |

## 3. Soak: 20 minutes, supervised, `/tmp/ideil-preflight-mathlib/QaSoak.lean` (TUI 120×40)

Loop once a minute for 20 minutes (`/tmp/q/soak.py`, harness daemon on its own port): append a `theorem soakN : N + 1 =
N + 1 := rfl` line, a goal query (cursor into the `constructor` proof: `⊢` and `p ∧ q` on screen every minute),
scratchpad `#eval N * N` and `#check Function.Injective` (all 38 answered `✓`), F10 Problems twice, Ctrl-S every 5th
minute, a Markdown preview of `QaSoak.md` every 4th minute (`Soak notes` rendered each time), and at minute 10 the
runaway `#eval (List.range 100000000000).length`, then 1 minute idle, Ctrl-S, Ctrl-Q. `ps -o rss=` of the app and its
children every 30 s (43 samples).

| t (s) | `ideil` RSS (MB) | worker pid | worker RSS (MB) | event |
|---|---|---|---|---|
| 0 | 60.5 | (lake setup-file) | — | start |
| 30 | 66.2 | 47714 | 820 | ready after 4 s |
| 120 | 66.5 | 47714 | 842 | |
| 240 | 66.9 | 47714 | 835 | |
| 270 | 67.2 | 50375 | 821 | worker replaced after the Markdown visit (QA7-405) |
| 390 | 67.5 | 50375 | 838 | |
| 511 | 67.7 | 52362 | 821 | Markdown visit → replaced |
| 601 | 67.8 | 52362 | 846 | |
| 631 | 67.8 | 53193 | 819 | **runaway `#eval`**: `✗ scratch evaluation stopped: the worker exceeded 8192 MB of growth (RSS 11534 MB) and was restarted`, note `worker restarted (a scratch evaluation exceeded 8192 MB of growth)`; `#eval 1+1` → `✓ 2` |
| 751 | 68.0 | 54129 | 821 | Markdown visit → replaced |
| 871 | 68.2 | 54129 | 841 | |
| 991 | 68.4 | 56257 | 822 | Markdown visit → replaced |
| 1111 | 68.5 | 56257 | 837 | |
| 1232 | 68.6 | 56257 | 837 | loop done, idle |
| 1262 | 68.6 | 56257 | 837 | final sample; Ctrl-S `Saved … (31 lines)`, Ctrl-Q → exit 0 |

Parent: **min 60.5, max 68.6, end 68.6 MB** (+8 MB over 21 min, ≈ 0.4 MB/min, flattening after the first minute:
+2.4 MB over the last 15 min; the buffer grew by 20 lines and the undo history with it). Worker: **min 819, max 847,
end 837 MB** for every one of the six workers; no growth trend inside a worker's life. Far under PLAN-4's 400 MB
parent bound. After quit: no `ideil`, `ideil-engine`, `lake` or `lean` process left (`ps -axo pid,ppid,comm`).

## 4. Every `tests/gui/*_mouse.txt` re-run (gui-smoke, environments as in `scripts/gui-smoke.sh`)

`bash scripts/gui-smoke.sh /tmp/q/smoke` → `gui-smoke: PASS` (26 min wall: each `$(gui-drive …)` capture waits for
the orphaned watchdog `sleep`, the QA-3 note), 108 shots, all read (2×2 contact sheets, 1000 px per shot):

| script | shots | picture vs intent | verdict |
|---|---|---|---|
| quickpick_mouse | 5 | bar box → Go to file; palette rows; Light+/Dark+ by click; right-press menu with `recently used ×` | match |
| image_mouse | 2 | `a.png` fit (gradient), toolbar `[+]` → `300%` | match |
| lang_mouse | 2 | language pick (`Markdown current`), TOML applied (`Language: TOML`, `{} TOML`) | match |
| welcome_mouse | 7 | Welcome, New File, path prompt, folder opened, tree menu, Close Folder, recent `×` | match |
| palette_mru_mouse | 4 | `File: Save recently used ×`, forgotten, right-press `Clear recently used / Forget "Redraw Screen" / Close`, cleared | match |
| markdown_mouse | 5 | preview (entities `& <tag> ©`, link, quote bar, `[image: logo]`), heading folded, Edit source, tab menu | match |
| session_mouse_1 / _2 | 1 + 3 | two tabs + infoview; restored; B closed; `Reopened 1 session tab` | match |
| theme_mouse | 7 | wheel, picker, OK, slot action row (`BI`), sample click `token.sorry — from the sample`, sample double click picker, closed `Color theme: Dark+` | match |
| split_mouse | 9 | split, tab menu, side, focus, border, tab drag `Move a.lean to the other group (release)`, moved, × joins | **defect in the picture**: `project: lake setup-file failed (1) … setup-file /Users/eric/Github/IDEIL/untitled-1.lean; Failed to build module dependencies` on 3 shots → QA7-406 |
| web_view_mouse | 3 | `Open URL in Web View` prompt, `Opening file:///…/hello.html`, closed (trace: loaded + closed) | match |
| blueprint_build_mouse | 6 | running 1.4 s + `[Cancel]`, `cancelled` exit 130, serving `:8123`, web view (fake server: `could not load`, as designed), Open (`No blueprint manifest`, fake site), stopped | match |
| open_docs_mouse | 3 | right press on `Nat` → `Open Documentation Cmd-Shift-D`, `Documentation: Nat`, closed | match |
| scratchpad_mouse | 5 | `[Run] [Clear] [History]`, history pick, filled, `› #eval 2 + 2` `✓ 4`, cleared | match |
| dialogs_mouse | 6 | quit / close dialogs, find bar buttons `1/6 [↑][↓][Aa][×]`, Key Reference `[×]`, hover `Go to Definition`, jumped | match |
| targets_mouse | 15 | scrollbar + paging, gutter, status file menu, breadcrumbs, tab wheel / reorder, Problems jump, `[+]` shell, `[⟳]`, tree New Folder / Delete dialog / deleted | match |
| menus_mouse | 7 | `≡` names, `Lean ▸` submenu, `Restarting engine`, `Git is off`, Terminal, status menu, Build tab | match |
| input_picks_mouse | 4 | `[Rename]` row, `[Search]` row | **mismatch**: the rename prompt is for the keyword `theorem` and ends in `Cannot rename: defined in another file` → QA7-407 (the `[Search]` run has an empty query: `Nothing to search for`, so no hits shown; acceptable for a button test) |
| blueprint_reader_mouse | 5 | TOC, chapter (box, `∑ₖ₌₀ⁿ k = (n(n+1))/2`, table), folded, `uses:` → Theorem 1.1, `[Rebuild]` re-read | match |
| work_queue_mouse | 3 | `? proof lemma lem_b — Lemma 1.2`, jumped to `lem_b`, refreshed | match |
| sorry_tracker_mouse | 3 | `Sorries (3)` (comment and block comment skipped), jumped `B.lean:2:23`, status `? 3 sorries` | match |

## 5. Infoview checklist (PLAN-3), preflight project, supervised

| item | TUI | GUI |
|---|---|---|
| goals update on cursor move | `QaDocs.lean:11:69` `α : Type / inst✝ : Inhabited α / a b : α / h : a = b / ⊢ a = b`; soak: `⊢` every minute | `7:14` 2 goals `case left/right` (`q4_d1_goals`) |
| `inst✝` shown | yes | (hypotheses as TUI; same answer) |
| pin / unpin | (QA-3 TUI pass; not re-run) | header stays `12:10` while the cursor is on line 8, `⌖` accent; unpin follows (`q4_iv2_*`) |
| stale marker | (soak: `(updating…)` seen in dumps) | `(updating…)` within 150 ms of a keystroke, gone after (`q4_iv_stale`) |
| message rows jump | `▸ All messages (5)` click expands; `L5:C1 info: myLocal …` click → `Ln 5, Col 1` | — |
| hover on a goal term | deferred (QA-3 §7) | deferred (real pointer) |
| auto-show | shown after F9 at 120 cols (default off in the TUI) | shown at 140 cols on a goal line |

## 6. Regression of the fixed QA7 rows (and the open QA6 rows)

All in the consolidated table at the top of `docs/qa/BUGS.md`'s round-4 section. Re-verified on `4ab3900` and holding:
QA7-107, 111, 114, 116, 201, 202, 203, 204, 205, 207, 208, 301, 302 (both shells), 303, 304, 305, 306 (TUI), 307, 308,
309, 310, 311 (+ the G2 scrollbar follow-up), and the not-reproduced 115 (split focus picture) — 24 fixed rows hold, 0
regressed. Not re-run (status from the fix pass): 103, 105, 106, 108, 109, 110, 112, 113. Deferred (real app): 101, 102,
104. QA6-102 open (not retested by rule), QA6-120 open (deferred), QA6-209 / 512 not reproduced, QA6-514 deferred (QA7-405
is its non-Lean-tab case).

## 7. New bugs (priority order; full rows in BUGS.md "Round 4: final QA round (Q)")

| ID | Pri | title | evidence |
|---|---|---|---|
| QA7-403 | P2 | GUI draws the U+1D00–1DBF modifier letters as `?` (`ᵏ ᵢ ᵀ ᵒᵈ ᵐᵒᵖ`), in the editor and the blueprint reader | `q4_glyph`, `q4_r3_ch2` |
| QA7-406 | P2 | the split's untitled placeholder is checked as `<cwd>/untitled-1.lean`: `lake setup-file` runs in the app's cwd (`Failed to build module dependencies`) | `q4_smoke_split_mouse_side` |
| QA7-401 | P3 | `≡` menu picks are not recorded in the palette MRU (the menu bar's are) | `q4_m1_mru`, T17 |
| QA7-402 | P3 | Blueprint Summary page glues spans: `Total entries58completed: 58` | T25 |
| QA7-404 | P3 | Open Folder… prompt ignores a typed relative path; Enter opens the listed folder | T31, G2 first runs |
| QA7-405 | P3 | Lean → Markdown → Lean tab switch replaces the supervised worker (re-elaborates the imports) | soak table, T35 |
| QA7-407 | P3 | Rename Symbol on a keyword offers to rename `theorem` (`Cannot rename: defined in another file`) | `q4_smoke_input_picks_rename` |

## 8. Measurements (for R)

| what | value |
|---|---|
| blueprint build (`lake exe vbp build`, background, Lean modules cached) | 40.9 s wall |
| Blueprint ▸ Build from the menu (rebuild on `_out`) | 10.4 s (`vbp build: exit 0 in 10.4 s`) |
| Build and Serve → Preview URL | 12 s (TUI, URL handed to `IDEIL_OPEN_URL`) |
| web window open → done | served site 421 ms; docs pages (network) 794 ms (`Init/Data/Function`), 845 / 628 ms (`Init/Data/Nat/Basic`), 996 ms (`Mathlib/Logic/Function/Basic`) |
| reader open (TUI, status click → `Chapter` rows, ≤ 100 ms poll) | 581 ms |
| work queue (manifest read) | 98 ms (incl. the expect poll) |
| sorry scan (rok4, 221 files outside `.lake`) | < 3 s to `(1)` after opening (first dump at 98 ms still showed the empty list) |
| scratchpad answer (`#eval N * N`, supervised, soak) | every answer present at the 2 s read; QA-2's ≈ 110 ms stands |
| runaway `#eval` | stopped by the F-3 growth cap at RSS 11534 MB; new worker 819 MB; `#eval 1+1` ✓ |
| soak parent RSS | 60.5 → 68.6 MB over 21 min; worker 819–847 MB |
| supervised worker idle RSS (preflight) | 820–845 MB |
| menu latency (TUI `≡` click → names) | within the 300 ms sleep of every click (not timed separately; QA-3: 104–111 ms) |
| gui-smoke wall time | 26 min for the 21 scripts (watchdog-`sleep` artefact, see WP4-QA3-mode) |

## 9. Consolidated QA7 table

See `docs/qa/BUGS.md`, section "Round 4: consolidated QA7 status (Q, build `4ab3900`)": 42 QA7 rows + 5 QA6 rows; QA7
totals: 31 fixed, 4 not reproduced, 7 open (all new in Q), 0 regressed.

## 10. Deferred to the real-input verification pass (consolidated: PASS-2, PASS-3 and Q)

1. `scripts/mac-menu-check.sh` with the M3 bar (`Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window`), real clicks on menu items and their key equivalents.
2. PLAN-4 verification item 2 in `/Applications/IDEIL.app` from Finder: native Open Folder panel, Dock drop / `open -a` into a running instance (QA7-101), keyboard focus after the panel (QA7-102), Cmd-\ (QA7-104).
3. Web window content: KaTeX math, the d3 graph (network), `◀ ▶ ⟳`, the `Lean` button / `ideil://` → `jumpFromUrl`, Cmd-W / Cmd-Q with the web window key, the red close button, editor refocus, WebKit XPC processes exiting with the window.
4. Hand pointer over links, buttons, thumbs, marks, `‹ ›`, `[+] [⟳]`, `≡`, status items; submenu switching by hover.
5. Real drags: tab into the other group, split border, scrollbar thumbs, tab reorder; trackpad horizontal scroll sign, Shift-wheel, real middle button.
6. GUI infoview `⌖` / `‖` buttons and goal-term hover by mouse; completion popup click / wheel while typing.
7. Git bar → hunk menu / `Revert hunk` on a real repo, the `⑂ branch` menu, `N fixes` item.
8. QA6-120 (Ctrl-Cmd-F), QA6-102 (Documents privacy prompt; by rule never retested).
9. Open Recent across relaunches with a non-temp project path (G3: `/tmp` paths are dropped by design).
10. `IDEIL_ENGINE=embedded` scratch runaway (B6 open item); a `Std` anchor for Open Documentation.

## 11. Summary counts

| | total | pass | fail | not concluded |
|---|---|---|---|---|
| TUI scenarios | 35 | 31 (+ T17 partial) | 3 (T25, T31, T35) | 0 |
| GUI scenarios | 23 | 18 | 4 (G13, G15, G19, G22) | 1 (G3) |
| Rokicki end to end | 12 steps | 12 | (QA7-402/403 seen in step 7) | 0 |
| soak | 1 | 1 | 0 | 0 |
| mouse scripts | 21 | 19 match | 2 defects in the picture | 0 |
| infoview checklist | 7 items × 2 shells | all run items pass | 0 | hover deferred |
| fixed QA7 rows re-verified | 24 | 24 hold | 0 regressed | — |
| new bugs | 7 | P1 0 · P2 2 · P3 5 | | |

T17 passes for the palette MRU and fails for `≡` picks: the same bug as G13 (QA7-401).

## Cleanup

Leftover processes: none (`ps` shows no `ideil`, `ideil-gui`, `ideil-engine`, `lake`, `vbp`, `python … http.server`,
`lean`; both harness daemons stopped). `/tmp/rok4`: `git status --short` empty, `_out` rebuilt and kept.
`/tmp/ideil-preflight-mathlib`: `QaSoak.lean`, `QaSoak.md`, `QaDocs.lean` removed (only `.lake`, `PreflightMathlib.lean`,
`lake-manifest.json`, `lakefile.toml`, `lean-toolchain` remain). `~/.config/ideil/config` untouched;
`~/.config/ideil/scratch` was created by my T9–T21 session (see the header) and is left for the user to delete.
