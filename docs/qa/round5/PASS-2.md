# QA pass 2 of round 4 (QA7-2): blueprint, web, tools, split

Build: `claude/ideil-research-scope-az6yia` at `75802fc` (every feature package P1 W1 W2 W3 W5 C1 C2 C3 C4
B1–B6 M1–M3 merged); `lake build --wfail` → `Build completed successfully (368 jobs)`, `lake build ideil-gui
ideil-engine` → `(396 jobs)`, `bash scripts/bundle-app.sh --test` → `document: PASS`, `argv: PASS`, `worker:
PASS`, `bundle-app: OK …/dist/IDEIL.app` (360M, not installed). macOS 26, Retina, IDEIL on Lean 4.35.0.

**Mode: scripted GUI** (`docs/decisions/WP4-QA2-mode.md`): the Automation probe timed out (exit 124), so the
GUI was the real `ideil-gui` binary driven by `scripts/gui-drive.sh` scripts (`/tmp/qa2/scripts/a1…a6,
g1…g3`, 140 × 40, `IDEIL_CHROME=on IDEIL_GIT=on IDEIL_CONFIG=/tmp/qa2/ui_*.conf IDEIL_BUILD_TRACE=1
IDEIL_WEB_TRACE=1 IDEIL_OPEN_URL=/tmp/qa2/open.sh`, recent/theme/session/scratch-history off by gui-drive),
shots read after every step; the TUI got real input through `tests/harness` (120 × 40 and 80 × 24, SGR mouse,
`IDEIL_CHROME=on IDEIL_GIT=on IDEIL_INFOVIEW_AUTO=on`). Projects: `/tmp/rok4` (full Rokicki copy, Lean
**4.34.1**, `git status` before: clean apart from the ignored `.lake/` and `_out/`; B2's built site in
`_out/site/html-multi`, 186 previews / 58 nodes / 9 chapters, all `formalized`) and
`/tmp/ideil-preflight-mathlib` (Lean 4.35.0, Mathlib; two scratch files `Qa2Docs.lean`, `Qa2Goals.lean`
added and removed again). Because `/tmp/rok4` is at 4.34.1, IDEIL uses the **external** engine there
(`Project toolchain v4.34.1 differs from IDEIL's v4.35.0: using the external engine`); the supervised-engine
items (scratchpad, infoview, docs lookup) therefore ran on the preflight project. `~/.config/ideil/` untouched
(mtime 00:23, before the pass). Solo, no product code changed. Wall clock 06:11–07:00. Evidence:
`docs/qa/round5/shots/q2_*.png` (git-ignored; `q2_t_*` are TUI shots), logs under `/tmp/qa2/`.
My own slip to know when reading the A-series shots: the first three reader sessions pressed cells computed
from the scaled image (×1.12 missing) and one row off when the tab bar was present; A4–A6 corrected them, and
every verdict below names the shot it rests on.

Result: **8 new bugs** (QA7-201..208): 0 × P1, 2 × P2, 6 × P3. Checks: GUI 61 (52 pass, 5 fail, 4 not
concluded), TUI 44 (40 pass, 4 fail); 14 rows deferred to the real-input verification pass.

## 1. Blueprint build, cancel, serve, stop (B1) — `/tmp/rok4`

| step | expected | observed | verdict | shot |
|---|---|---|---|---|
| `Blueprint ▸ Build` (menu step) | Build panel `vbp build: running N s`, `[Cancel]` row, progress dimmed | `[Build: vbp build: running 6.0 s]`, `[Cancel]` on body row 0, `$ lake exe vbp build --verbose`, `[603/929] Replayed VersoBlueprint.Data`, lint warnings plain, `Blueprint: …` progress lines dimmed; status `▤ blueprint ⟳` | pass | `q2_a01_building6s`, `q2_a07_rebuild3m` |
| `Lean ▸ Cancel Build` at 26 s | `cancelled`, exit 130, no orphan `lake`/`vbp` | trace `build cancel: child 71351 descendants #[71390, 71445]`; procs log: lake 71351 + vbp 71390 gone within 5 s, nothing left; panel `cancelled` | pass | `q2_a03_cancelled`, `/tmp/qa2/procs.log` |
| rebuild on the cached `_out` | faster than B2's 16-min first build | `exit 0 in 22.3 s, 0 errors` (Verso compiled already; vbp regenerates the site); F5 from the reader later: `exit 0 in 10.3 s` | pass | `q2_a07_rebuild3m` |
| `Blueprint ▸ Build and Serve` | status `▤ blueprint :<port>`, `[Cancel]` stays | `[Build: vbp serve: serving :8000]`, `Preview URL: http://127.0.0.1:8000/`, status `▤ blueprint :8000`, python `http.server` grandchild of `lake exe vbp` | pass | `q2_a21_serving` |
| `Blueprint ▸ Open in Browser` | URL to `IDEIL_OPEN_URL` | `/tmp/qa2/opened.txt`: `06:20:05 http://127.0.0.1:8000/`; message `Opening http://127.0.0.1:8000/ in the browser` | pass | `q2_a40_browser_served` |
| `Blueprint ▸ Stop Server` | status item back to `▤ blueprint`, no python | `[Build: vbp serve: exit 130 in 60.7 s]`, last line `cancelled`, status `▤ blueprint`; `pgrep http.server` empty after the session | pass | `q2_a24_toc`, procs log |
| quit with a server running (TUI) | server cancelled at quit | Ctrl-Q exit 0; no `vbp`/python/`lean --worker` left | pass | harness `status` |
| build progress lines | not in Problems | `Problems (2)` after the first build, `(4)`, `(5)`, `(7)` after each further build: the `Blueprint: starting/finished writing …` lines are listed as problems and accumulate | **fail QA7-203** | `q2_a47_saved`, TUI dump |
| panel header hint at 140 cols | readable | `(F7 rebuild, Esc hi [⟳] ⤢ ×`: clipped by the `[⟳]` button; TUI 80 cols `(Ente ⤢ ×` | **fail QA7-205** | `q2_a07_rebuild3m`, `q2_t_80x24_scratch` |

## 2. Reader tab (B2)

| step | expected | GUI | TUI | shot |
|---|---|---|---|---|
| `Blueprint ▸ Open` | TOC: title, build line, `[Rebuild] [Open in Web View] [Open in Browser]`, 9 chapter rows with counts | pass: `Rokicki's constant is irrational · Built … · 9 chapters · 58 nodes · ✓ 58 ? 0 ○ 0`, Chapter 1–7 with `(n nodes, ✓ n ? 0 ○ 0)` (Chapter 1 has none), `Dependency Graph`, `Blueprint Summary`, key hint row | pass (same rows, `│` pane line); opened in 591 ms incl. poll | `q2_a24_toc`, `q2_t_toc` |
| every chapter | opens, cards | Chapter 2, 3, 4 opened (`q2_a26`, `q2_a35`, `q2_a67`); the TUI paged chapter 3; B2's terminal check covered all 9 | 9 chapters listed; 3 opened here | `q2_a26_chapter`, `q2_t_chapter2` |
| `▸`/`▾` fold by click, Left/Right | folds | click on the card heading folds (`▸ Definition 3.1`), second click unfolds; the `▾ Proof` row folds | Left/Right fold/unfold; click on the heading folds | `q2_a61_folded`, `q2_a62_proof_folded`, TUI dump |
| `Lean:` link | opens the file at the declaration | click → `BinaryExpansion.lean` Ln 50 = `def EventuallyPeriodic` (grep agrees); path shown as `private › tmp › rok4 › …` | click → same file/line; Ctrl-P on the same file opens a **second tab** | pass for the jump, **fail QA7-201** for the path | `q2_a70_lean_click`, TUI dump |
| `uses:` link | cursor on the used card | `Definition 3.1` link → view scrolls, cursor Ln 9 on the Definition 3.1 heading, message `Definition 3.1 (eventually_periodic)` | — (my click hit a blank row) | pass | `q2_a63_uses` |
| `◀ Contents`, Backspace, Esc | back / close | Backspace → TOC; Esc closes the tab | pass both | `q2_a27_esc`, TUI dump |
| F5 | rebuild and re-read | — | `vbp build: running 1.9 s` → `exit 0 in 10.3 s`, `Built 2026-11-09T11:24:31Z` on the TOC | pass | TUI dump |
| Ctrl-F in page | find bar, match | `Abel` not concluded (click landed on the Welcome tab first) | `binaryTail_zero` → `1/1`, cursor `Ln 25, Col 65` | pass (TUI) | TUI dump |
| status glyphs vs reality | `✓` nodes have no sorry | 58 × ✓; `grep -rnw sorry` on the copy finds one `sorry` (`Comparator/Challenge.lean:26`), outside the blueprint library | pass | `q2_a24_toc` |
| resize re-layout | rows re-wrap | 100 × 30: chapter rows and the build line wrap | 80 × 24: wraps | pass | `q2_a39_resized_toc`, `q2_t_reader_80x24` |
| `Deco.box` vs `│` | boxes | GUI boxes around each card; TUI `│` left rail | pass | `q2_a26_chapter`, `q2_t_chapter2` |
| Summary / Dependency Graph pages | static text (B2 note) | Dependency Graph page: `ViewFull Graph` only (two inline elements joined without a space); Summary page not captured (my Enter landed on the build line) | — | **QA7-208** (P3) | `q2_a80_graph_page` |
| scrollbar on the reader tab (M2) | thumb | thumb at the right edge of the reader | — | pass | `q2_a63_uses` |
| TOC `[Open in Web View]` in the TUI | hidden or a message | the row is drawn in the terminal (the ≡ menu rightly omits the GUI-only command) and a click does nothing | **fail QA7-204** | TUI dump |
| TOC button hit area | whole `[…]` | a click on the `[` of `[Open in Browser]` does nothing; inside the word it starts the server | **fail QA7-206** (TUI) | TUI dump |

## 3. Web window (B3)

| step | expected | observed | verdict | evidence |
|---|---|---|---|---|
| `Blueprint ▸ Open in Web View` on the served site | window opens, page loads | trace `open → nav → done http://127.0.0.1:8000/` in 443 ms (cold), 108 ms (second open); the serve log shows `GET /-verso-data/Commands/preview-runtime-*.mjs 200`, `/-verso-docs.json 200` (the page's JS ran); message `Opening http://127.0.0.1:8000/ in the web view` | pass (load) | `q2_a22_webview_main`, `/tmp/qa2/work_a2/gui.log` |
| math typeset (KaTeX), graph (d3), `◀ ▶ ⟳`, `Lean` button → `jumpFromUrl` | — | not capturable in this mode (window content, native buttons) | deferred | — |
| `View ▸ Close Web View` | `closed x y w h`, window gone | `closed 1708 352 840 832` | pass | trace |
| frame persistence | the saved frame is reused | `webFrame = 1300 300 700 600` written into `/tmp/qa2/ui_a3.conf` beforehand → the next open closed with `closed 1300 300 700 600`; a fresh config got `webFrame = 1708 352 840 832` saved at quit | pass | `/tmp/qa2/ui_a3.conf`, `ui_g1.conf` |
| WebKit XPC processes after quit | gone | `pgrep -f WebKit` = 18 before the pass (other apps) and 18 after every session | pass | shell |
| Cmd-W / Cmd-Q from the web window | — | deferred (needs the key window) | deferred | — |
| docs page load (network) | — | `Init/Data/Function.html#Function.Injective` 1074 ms cold, `Init/Data/Nat/Basic.html#Nat.add_comm` 530 ms | measured | `/tmp/qa2/work_g1/gui.log` |

## 4. Open Documentation (B4) — preflight project, supervised engine

| symbol | shell / path | URL | curl | verdict | shot |
|---|---|---|---|---|---|
| `Function.Injective` (defined in core on 4.35) | TUI palette `Go: Open Documentation`; GUI Cmd-Shift-D | `…/mathlib4_docs/Init/Data/Function.html#Function.Injective` | 200, `id="Function.Injective"` present | pass | `q2_g01_docs_mathlib`, `opened.txt` |
| `Nat.add_comm` | both | `…/Init/Data/Nat/Basic.html#Nat.add_comm` | 200, anchor present | pass | `q2_g02_docs_init` |
| `qa2_local` (project-local) | both | message `No hosted docs for qa2_local (project-local)` | — | pass | `q2_g03_docs_local` |
| text context menu over `Nat.add_comm` | `Open Documentation` row | present (`Paste / Go to Definition / Show Hover / Find All References / Rename Symbol / Open Documentation Cmd-Shift-D / Toggle Line Comment / Select All`); over whitespace only `Paste / Toggle Line Comment / Select All` | pass | `q2_g60_ctx_docs`, `q2_g04_ctxmenu` |
| a `Std` declaration | — | not done (time) | not done | — |

## 5. Work queue (B5)

| step | expected | observed | verdict | shot |
|---|---|---|---|---|
| `Blueprint ▸ Work Queue` vs the manifest | counts agree | manifest: 58 nodes, all `formalized` / `formalizedWithAncestors` → `[Work Queue (0)]`, hint `Nothing to do: every blueprint node is formalized`, message `Work queue: 0 items (58 nodes)`; TUI the same in 65 ms | pass (no rows to jump on this project) | `q2_a42_wq`, TUI dump |
| `[Refresh]` | re-read | TUI: re-read, same result | pass | TUI dump |

## 6. Sorry tracker (B5)

| step | expected | observed | verdict | shot |
|---|---|---|---|---|
| `Blueprint ▸ Sorry Tracker` vs grep | same set | `? Comparator/Challenge.lean:26:3  rho_irrational`, `[Sorries (1)]`, status `? 1 sorry`, message `1 sorry in the project` = `grep -rnw sorry --include='*.lean' /tmp/rok4 \| grep -v /.lake/` (one line); scan 65 ms (TUI, incl. poll) | pass | `q2_a43_sorries`, TUI dump |
| row click / Enter | jump | GUI click → `Challenge.lean` Ln 26 Col 3; TUI Enter → `Ln 26, Col 3` | pass | `q2_a46_tracker_dirty`, TUI dump |
| add a `sorry` in the buffer (unsaved) | count updates | typed `theorem qa2_extra : 1 = 1 := by sorry` → `[Sorries (2)]`, `? Comparator/Challenge.lean:27:35  qa2_extra`, status `? 2 sorries` without saving | pass | `q2_a46_tracker_dirty` |
| save → re-scan | still 2 | `Saved … (27 lines)`, `[Sorries (2)]`, both rows | pass (file restored with `git checkout` afterwards) | `q2_a47_saved` |
| fix it → count drops | 1 | not done (time); the pty scenario `89_sorry_tracker` covers it | not done | — |
| status item click | tracker tab | TUI click on `? 1 sorry` → `[Sorries (1)]` focused | pass | TUI dump |
| preflight tree timing | — | 63 ms, but the walk skips `.lake`, so the tree is 2 files (9944 with `.lake`); a Mathlib-sized *project* tree was not available | measured | TUI dump |

## 7. Scratchpad (B6) — preflight project

| command | TUI (supervised) | GUI | verdict | shot |
|---|---|---|---|---|
| `#eval 2+2` | `✓ 4` in ≈ 110 ms (poll resolution) | `✓ 4` | pass | `q2_t_scratch`, `q2_g07_scratch_history` |
| `#check Nat.add_comm` | `✓ Nat.add_comm (n m : ℕ) : n + m = m + n` | — | pass | `q2_t_scratch` |
| `#eval (Finset.range 5).sum id` | `✓ 10` ≈ 110 ms | `✓ 10` | pass | `q2_g05_scratch_finset` |
| `#eval (1 : Nat) / 0` | `✓ 0` (what Lean says) | — | pass | `q2_t_scratch` |
| `#eval qa2_nope` | `✗ Unknown identifier \`qa2_nope\`` | — | pass | `q2_t_scratch` |
| `#eval (List.range 100000000000).length` | `evaluating…` then at 10 s `✗ scratch evaluation did not finish in 10000 ms (a runaway #eval? Ctrl-R restarts the engine)`; the worker kept running: RSS **23.3 GB at 4 s**, 4.1 GB / 19.7 cpu-s at 21 s, 1.4 GB / 26.7 cpu-s at 30 s, status stayed `supervised ✓` | — | **fail QA7-202** (P2: the timeout reports but does not stop the evaluation; the allocation spike) | `q2_t_runaway` |
| Ctrl-R | new worker (pid 72129 → 73276), `Restarting engine`, `supervised ✓` in ~2 s, `#eval 1+1` → `✓ 2` | — | pass | TUI dump |
| Up/Down history | Up → `#eval 1+1`, Up → the runaway line, Down → back, Down Down → empty | Up → `#eval 2+2` | pass | `q2_g06_scratch_up` |
| `[History]` pick | — | newest first (`#eval 2+2`, `#eval (Finset.range 5).sum id`), click fills the input | pass | `q2_g07_scratch_history` |
| `[Clear]` / Ctrl-L | Ctrl-L → `Scratchpad cleared`, hint row back | `[Clear]` empties | pass | `q2_g08_scratch_cleared` |
| Esc | leaves the panel (`λ>` stays) | — | pass | TUI dump |
| history file | `/tmp/qa2/scratch_hist`: the 7 commands in order; GUI file: 2 | pass | shell |
| 80 × 24 | `#eval 6*7` → `✓ 42` | — | pass | `q2_t_80x24_scratch` |
| `IDEIL_ENGINE=embedded` runaway | not run (time; B6 documented the orphaned task) | | not done | — |

## 8. Split editor (C4)

| step | GUI | verdict | shot |
|---|---|---|---|
| `View ▸ Split Editor Right` | right group `untitled-1.lean`, hint `Open a file in this group (Cmd-P) or drag a tab here`, the Blueprint tab in G1 re-laid out to the narrower width | pass | `q2_a49_split_lean_jump` |
| untitled file path | breadcrumbs `Users › eric › Github › IDEIL › untitled-1.lean` (the app's cwd, not the workspace) | **QA7-207** (P3) | `q2_a49_split_lean_jump` |
| `View ▸ Join Editors` | one group again | pass | `q2_a51_joined` |
| Ctrl-\ in the TUI | not re-run (F-1 traced QA7-104 to 1Password; pty `85_split_editor` covers it) | not done | — |
| reader + Lean file side by side, `Lean:` jump into the other group | not concluded: both attempts pressed the Welcome tab instead of the Blueprint tab (`New File` created `untitled-2.lean`) | not concluded | `q2_a68_split_jump`, `q2_a73_split_jump` |
| drag a tab across, border drag, infoview follows, Markdown preview to the side | C4's `split_mouse.txt` (gui-smoke) covers the scripted path; the real-pointer feel is deferred | deferred | — |

## 9. M1–M3 smoke on these features

| step | observed | verdict | shot |
|---|---|---|---|
| Cmd-Q with a dirty tab | dialog `Quit — Unsaved changes in Challenge.lean. [Save All] [Discard] [Cancel]`, message `Cmd-Q again discards, Cmd-S saves all, Esc cancels`; Esc kept the tab | pass | `q2_a50_quit_dialog` |
| TUI `≡` → Blueprint | `File Edit View Go Lean Git Blueprint Terminal`; Blueprint: `Build, Build and Serve, Stop Server, Open, Open in Browser, Work Queue, Sorry Tracker` (no GUI-only item); `Open` → reader | pass | `q2_t_menu_bar` |
| status-bar right press (GUI) | `Problems Cmd-Shift-M / Build / Terminal Ctrl-\` / Search Cmd-Shift-F / Audit / Work Queue / Sorries / Scratchpad / Key Reference` | pass | `q2_g61_status_menu` |
| `≡` press in the GUI bar | menu opened (shot taken, not read in detail) | pass | `q2_g62_hamburger` |
| `Lean ▸ Scratchpad`, `Lean ▸ Cancel Build`, `Git` untouched | Lean menu items fire | pass | sections 1, 7 |

## 10. TUI equivalents (sections 1–7 above carry the TUI columns)

Also: `Blueprint ▸ Stop Server` with none running → `No blueprint server is running (Blueprint: Build and
Serve starts one)`; reader at 80 × 24 wraps; `Lean: Scratchpad` and `Lean: Sorry Tracker` at 80 × 24 work;
the browser hand-off from the TOC row reached `IDEIL_OPEN_URL` (`06:27:22 http://127.0.0.1:8000/`).

## 11. Infoview checklist (PLAN-3) — preflight project, supervised engine (`/tmp/rok4` is external, see header)

| item | GUI | TUI | shot |
|---|---|---|---|
| goals update on cursor move | `Expected type ⊢ Prop` at `Function.Injective`, `a b : ℕ ⊢ a + b = b + a` at `Nat.add_comm` (auto-shown) | `Qa2Goals.lean:4:20 ▾ Tactic state 2 goals ▾ case a … inst✝ : LinearOrder α … ⊢ a ≤ b`; line 5 end → `Goals accomplished ✓`; line 11 → `No goals` | `q2_g01_docs_mathlib`, `q2_g60_ctx_docs`, `q2_t_goals_apply` |
| `inst✝` | — | shown | `q2_t_goals_apply` |
| pin | — | click on `⌖` then move to line 4 → header stays `5:12` | TUI dump |
| stale marker | — | `(updating…)` on the header right after typing, gone after the answer | TUI dump |
| hover on a goal | not concluded (the hover cell was computed from a shot without the infoview) | — | — |
| auto-show widths | 140 cols: shown at width 40; 80 × 24: hidden (does not fit; F9 toggled) | same | `q2_g01_docs_mathlib` |
| note | my first two infoview sessions put the cursor after `exact h` / on `theorem`, where there are no goals, so nothing auto-showed: correct behaviour, not a bug | | `q2_g40_goals_line5` |

## 12. Regression spot checks

| row | result |
|---|---|
| QA7-104 (Ctrl-\) | not re-run with real keys (no real input); the menu split works (`q2_a48_split`) |
| QA7-114 (auto-show after widening) | a fresh config auto-shows at width 40 when goals exist (`q2_g60_ctx_docs`, `q2_g01_docs_mathlib`); whether a saved `infoview = off` (written after a session that never showed goals, `ui_g2.conf`) suppresses the next auto-show was not concluded (the G2b cursor positions had no goals) |
| QA7-116 (worker shutdown) | after the preflight TUI quit no `ideil-engine` was left; the GUI sessions left none either |
| QA6-102 (`~/Documents`) | no Documents path used; no prompt appeared |
| QA6-509 orphans | none after any session (`pgrep vbp|http.server|lean --worker` empty) |

## 13. Measurements

| what | value |
|---|---|
| blueprint first build | not repeated (B2: ≈ 16 min, Verso + blueprint library compile); this pass cancelled a cold-ish build at 26 s cleanly |
| rebuild on cached `_out` (menu) | 22.3 s; F5 rebuild 10.3 s |
| Build and Serve → `Preview URL` | ≈ 30–35 s (rebuild + python start; TUI click 06:26:50 → URL 06:27:22) |
| web window load (trace `open → done`) | served site 443 ms cold / 108 ms warm; Mathlib docs page 1074 ms cold / 530 ms (network) |
| reader open (`Blueprint: Open`, TUI, incl. ≤ 110 ms poll) | 591 ms |
| work-queue read (manifest) | 65 ms (incl. poll) |
| sorry scan | rok4 65 ms; preflight tree 63 ms (2 files outside `.lake`) |
| scratchpad latency (`#eval 2+2`, Finset term) | ≈ 110 ms (poll resolution; the engine answered within the first poll) |
| scratch runaway | worker 23.3 GB RSS at 4 s; timeout message at 10 s; Ctrl-R → new worker in ≈ 2 s |
| worker RSS idle | rok4 external: `lean --worker` 5537 MB + `lean --server` 311 MB (BinaryExpansion.lean, Mathlib); preflight supervised `ideil-engine --serve` 1388 MB idle (1430 MB before Ctrl-R after the runaway) |
| WebKit XPC processes | 18 before, 18 after every session (the window's processes exit with the app) |

## Deviations / open issues verified

| item | verdict |
|---|---|
| B1 open: real-input first build / cancel / serve / stop | done in scripted mode: pass (section 1) |
| B1 open: `Run.cancel` fork race | 1 cancel, clean (`descendants #[71390, 71445]`) |
| B1 open: plain bar drops ` \| blueprint` at 120 cols | the chrome bar shows `▤ blueprint`; plain bar not checked |
| B2 open: Summary / Dependency Graph are static text | confirmed; `ViewFull Graph` (QA7-208) |
| B2: decl locations from the manifest | work, but the manifest's `/private/tmp` realpath leaks into the tab (QA7-201) |
| B3 open: web content checks | deferred (mode) |
| B4 open: hover-signature first token, `Lean`/`Lake` anchors | not tested |
| B5 open: Mathlib-sized tree timing | not measurable (the walk skips `.lake`; the project tree is 2 files) |
| B5 open: `sorry'` identifiers | not tested |
| B6 open: embedded runaway keeps a core busy | not run; the supervised worker also keeps running after the 10 s message (QA7-202) |
| B6: history is global | confirmed (`/tmp/qa2/scratch_hist` across files) |
| C4 open: Cmd-\ | not testable here |
| M1: `[Save]` on close keeps the tab | not tested |
| M3: long View submenu clipped below 40 rows | not tested |
| W1 dev 1: Welcome replaced by the opened document | confirmed again (the `Lean:` jump closed the Welcome tab) |

## Deferred to the real-input verification pass

1. `scripts/mac-menu-check.sh` with the M3 bar (`Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window`).
2. Web window content: KaTeX math typeset (online/offline), d3 dependency graph, `◀ ▶ ⟳`, the `Lean` button and an `ideil://` link → `jumpFromUrl` moves the cursor.
3. Cmd-W and Cmd-Q with the web window key; the red close button; editor refocus after the web window closes.
4. Hand pointer over `Lean:`/`uses:` links, TOC buttons, panel buttons, the `≡` and status items.
5. Tab drag into the other group with a real pointer; split-border drag; scrollbar thumb drag on the reader tab.
6. Reader + Lean file side by side: does a `Lean:` jump land in the other group (not concluded here).
7. Status-bar `? N sorries` and `▤ blueprint` clicks in the GUI with a real pointer (TUI clicks pass).
8. Dock drop / `open -a` into a running `dist/IDEIL.app` after F-1 (QA7-101 regression).
9. Infoview hover on a goal term in the GUI (G2/G2b hover cell missed), pin by mouse in the GUI.
10. `IDEIL_ENGINE=embedded` scratch runaway (B6's open item).
11. A `Std` declaration anchor for Open Documentation.
12. Sorry tracker count dropping after fixing the `sorry` and saving (pty `89_sorry_tracker` covers it).
13. Blueprint Summary page in the reader (static text), Ctrl-F in the GUI reader.
14. `Blueprint: Open` on a project without a blueprint (message), `Blueprint ▸ Build` on it.

## What felt wrong as a Lean user

1. A `Lean:` link opens the file under `/private/tmp/…` while my workspace is `/tmp/rok4`: the breadcrumbs
   change shape and Ctrl-P opens the same file a second time (QA7-201).
2. One careless `#eval` in the scratchpad took the worker to 23 GB in four seconds; the 10-second message
   tells me to press Ctrl-R but nothing stops the evaluation for me (QA7-202).
3. After each blueprint build the Problems tab counts the build's own progress lines as problems and the
   number only grows (QA7-203).
4. The terminal reader offers `[Open in Web View]`, which cannot do anything in a terminal (QA7-204); the
   panel's help hint is cut by the `[⟳]` button (QA7-205); clicking the bracket of a button misses (QA7-206).

## Bugs (priority order)

| ID | Pri | title |
|---|---|---|
| QA7-201 | P2 | `Lean:` jump opens the declaration under the manifest's realpath (`/private/tmp/rok4/…`); breadcrumbs show `private › tmp › …` and the same file can be opened twice |
| QA7-202 | P2 | scratchpad runaway `#eval`: the 10 s timeout only reports; the worker keeps evaluating (23 GB RSS at 4 s) until Ctrl-R |
| QA7-203 | P3 | vbp build progress lines land in the Problems tab and accumulate across builds |
| QA7-204 | P3 | TUI reader shows the GUI-only `[Open in Web View]` button; a click does nothing |
| QA7-205 | P3 | panel header hint clipped by the `[⟳]` button (`Esc hi [⟳]`) |
| QA7-206 | P3 | reader buttons: the `[` / `]` of `[Open in Browser]` are not part of the hit area (TUI) |
| QA7-207 | P3 | untitled file of a new split group gets the app's cwd as its path (`Users › eric › Github › IDEIL › untitled-1.lean`) |
| QA7-208 | P3 | Dependency Graph reader page renders `ViewFull Graph` (inline elements joined without a space); graph/summary pages are static text only |

Leftover processes: none (every `ideil-gui`, `ideil-engine`, `lean --worker`, `vbp`, python server and the
harness daemon exited; the background process logger of this pass was stopped). `/tmp/rok4` restored
(`git checkout -- Comparator/Challenge.lean`), the two preflight scratch files removed.
