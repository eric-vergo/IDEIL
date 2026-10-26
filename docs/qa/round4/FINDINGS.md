# Final QA round Q (QA6-5): the whole product, both shells

Build: `claude/ideil-research-scope-az6yia` at `7a2700f`. `lake build --wfail` (274 jobs), `lake build ideil-gui
ideil-engine` (299 jobs) green; `bash scripts/bundle-app.sh --install` tail:

```
== codesign (-)
/Users/eric/documents/github/ideil/dist/IDEIL.app: replacing existing signature
   354M /Users/eric/documents/github/ideil/dist/IDEIL.app
== installed /Applications/IDEIL.app
bundle-app: OK /Users/eric/documents/github/ideil/dist/IDEIL.app
```

macOS 26 Retina, Lean 4.35.0. Solo; no product code changed. Wall clock 16:08–17:10. GUI: `/Applications/IDEIL.app`
with real input through `scripts/mac-drive.sh`, `IDEIL_PID` pinned to my own instances (no user instance was running),
every launch with `--env IDEIL_CONFIG=/tmp/qa11/config --env IDEIL_THEME=/tmp/qa11/theme.conf --env IDEIL_RECENT=off
--env IDEIL_RECOVERY=off`; every capture read after the step. TUI: `tests/harness` (`IDEIL_CHROME=on`, `IDEIL_COLORS=16`
and `24`, `IDEIL_ERROR_LENS=on` / `IDEIL_GIT=on` where noted). Files: `/tmp/qa11/rok` (Rokicki copy, `rsync -a --exclude
.lake`, `.lake` symlinked to the original), `/tmp/qa11/p` (fixture copies, a git repo), `/tmp/ideil-preflight-mathlib`
(Mathlib). Evidence: `docs/qa/round4/shots/q5_*.png` (git-ignored).

**Rokicki path taken (GUI):** the reinstall (new ad-hoc signature) made macOS show "IDEIL would like to access files in
your Documents folder" as soon as the app opened the Rokicki copy (its `.lake` points into `~/Documents`); `lake
setup-file` / `lake env` and their `git remote get-url origin` children hung in it, and after ~10 s the status said
`supervised ○ (worker not responding: a macOS permission prompt may be open)` (`q5_tcc_prompt`, `q5_r102_t*`). I did not
touch the dialog's buttons (it stayed on screen for the whole run; I moved my windows below it). So **the Rokicki
end-to-end run was done in the TUI** from the harness (Terminal has the permission), and the GUI Lean checks used
`/tmp/ideil-preflight-mathlib/Check/Basic.lean` (Mathlib) and the fixture copies.

**Result:** 35 scenarios (31 run in the GUI, 30 in the TUI). **16 new bugs QA6-501..516: 2 × P1, 6 × P2, 8 × P3.** No
fixed P0–P2 row regressed; one fixed P3 row did: **QA6-211 → regressed (Q)** (marks are now missing on every declaration
with a docstring, filed as P1 QA6-501, because on a real project like Rokicki it removes nearly every `✓`). Soak: parent
flat at 72–75 MB for 22 min, 8 workers, pass. Infoview checklist: no failures, 3 items not run / not captured.

## 1. Scenarios

Shell: G = GUI (`/Applications/IDEIL.app`, real input), T = TUI (harness). A scenario with a filed bug counts as a fail.

| # | Area | Shell | Steps | Expected | Result | Evidence |
|---|---|---|---|---|---|---|
| 1 | Rokicki open-to-idle (supervised, defaults) | T, G | `cd $R; H start --cols 120 --rows 40 -- ideil RokickiConstant/Chi4.lean`; time to `supervised ✓` | idle in seconds | T pass: **12.2 s** to `supervised ✓`, `check: con-leche ✓` ~40 s later. G blocked (QA6-102 prompt, see above) | `q5_rok_open4s`, `q5_tcc_prompt` |
| 2 | Decl marks vs `lake build` | T, G | `lake build` in `$R` (9056 jobs, only "module system" warnings, no sorry); gutter of Chi4, Defs; then `$P/doc.lean` | `✓`/`✓✓` on every theorem | **fail both**: no mark on any documented declaration (QA6-501); `ideil-engine --decl-status` lists all 15 Chi4 decls `accomplished`/`ok`. Undocumented decls are marked (`✓✓` on Mathlib `check_comp_inj`, `?` on its `example`) | `q5_doc_marks`, `q5_mathlib_open` |
| 3 | Progress + error lens | T, G | type into Chi4 / theme_sample | `⟳ L…` while elaborating, dimmed first line after errors | pass: `supervised ⟳ L149` during the runaway, lens `Unknown identifier \`chi4_odd\`` (T) and `Unknown identifier 'oops'` (G) | `q5_restart_theme` |
| 4 | Coloured goals, `n goals`, Goals accomplished | T, G | Chi4 64:12 (T); Mathlib Basic 11:3, goalhover 3:10 (G) | spans coloured, `1 goal`, green `Goals accomplished ✓` | pass both (T attrs: literals `#b5cea8`, `ℂ` keyword colour; G `inst✝ : PartialOrder α` dimmed) | `q5_autoshow_home`, `q5_accomplished` |
| 5 | Hover on a goal term | T (F4), G (rest) | T: F6, Down ×4, Right ×2, F4 on Chi4; G: rest on `m` of `⊢ n + 0 = m` | type box | pass both (`ℂ (literal)`; `m : Nat (local)`) | `q5_gh_rest` |
| 6 | Definition into Mathlib and back | T | Chi4 `C-g 54:20; F12; A-Left` | Mathlib file read-only, back | pass (`Basic.lean:454:3 [read-only]`, infoview `(read-only file; no engine)`); back re-elaborates Chi4 from L1 (QA6-514); breadcrumbs show the resolved real path `Users › eric › Documents › GitHub › Rokicki-s-Constant › .lake › …` | — |
| 7 | References | T | Chi4 `53:12 S-F12`; `54:20 S-F12` | 5 refs incl. CharacterSums | **fail**: 3 refs (file-local); `No references found` on a Mathlib constant (QA6-503) | — |
| 8 | Rename then undo | T | `53:12 F2`, `Q`, Enter; Ctrl-Z | all uses renamed; undo restores | **fail**: `Renamed 3 occurrences`, CharacterSums untouched (QA6-503); undo pass | — |
| 9 | Completion | T, G | T: `#check chi4_odd` Ctrl-Space, Enter; G: `#check Nat.su` Cmd-Space | popup, accept | pass both (QA6-A07 held) | `q5_rA07` |
| 10 | Code actions | T, G | T: `theorem qa_t (a b : ℕ) : a + b = b + a := by exact?` in Chi4, Alt-Enter, Enter, Ctrl-Z; G: Cmd-. on Basic line 7 | `Try this: exact Nat.add_comm a b` applied as one undo | pass both (G offers `Make implicit: {hf …}` ×2; status `2 fixes (Cmd-.)`) | `q5_fixes_l7b` |
| 11 | Replace in Files + `git diff` | T, G | T: `rokickiDigit_le_one` → `…Q` in `$R`; G: `double` → `twice` in `$P` | exact edits, open tabs = one undo | edits exact (T: 6 matches / 4 files; open tabs in memory, on disk only `Comparator/Solution.lean` and the blueprint, `git diff` exact; G: 8 / 2, undone); **fail: prompts untitled** (QA6-504); stale hits stay in the panel (QA6-515) | `q5_rif1..4` |
| 12 | Git marks, commit, Diff with HEAD | T, G | edit + save Chi4; `Git: Diff with HEAD`; F8; `Git: Commit…`; G: Go > Git: Diff with HEAD | `▎` bar, side-by-side, `Change 1/1`, commit of that file | marks, diff, F8 pass (QA6-308 held); **fail**: the commit took all tracked changes (QA6-508); the diff tab keeps the infoview (QA6-511) | `q5_menu_montage` |
| 13 | Comparator audit, real + broken | T | fresh TUI on `Comparator/Challenge.lean`, audit; Solution with (a) statement `True`, (b) `sorry`, (c) `axiom` | ✓, then three ✗ | fresh sessions pass: `✓ … 2 declarations, 0 sorry` (20 s); `✗ type mismatch: rho_irrational` / `✗ 1 sorry (rho_irrational)` / `✗ extra axioms: qa_ax …` (QA6-516); **fail with the Solution tab already open: stale ✓** (QA6-502); Challenge deleted → `Comparator: no Challenge.lean next to Solution.lean` (QA6-303 held) | — |
| 14 | Terminal `lake build`, Build panel F7 | T, G | F7; Alt-` `lake build` | builds | pass: `Build: exit 0 in 2.8 s, 0 errors`; terminal `Build completed successfully (9056 jobs)`; G F7 on `$P` → `exit 1`, "not in a Lake project" (correct) | `q5_menu_montage` |
| 15 | 20-minute soak | T | §2 | parent < 400 MB | pass (75 MB max) | §2 |
| 16 | 10+ tabs, rounded active tab | G | Cmd-P ×10 | lifted rounded tab, `‹ ›` overflow | pass | `q5_tabs10` |
| 17 | macOS menu bar, every item | G | `D menu` on 38 items of IDEIL/File/Edit/View/Go (Quit, Hide and the Window-manager items skipped) | each does its job | 37 pass; **fail: File > New File `not available yet`** (QA6-507); Key Reference still an ASCII box (QA6-111) | `q5_menu_montage` |
| 18 | Right-click regions | G, T | editor text, comment, symbol, local, tree file, tree root, tab, infoview (Shift-F10) | the region's menu | pass for editor / symbol (`Go to Definition F12 … Rename Symbol F2`) / tree / tab / infoview; **fail**: a local variable gives no symbol items (QA6-512); right-click on breadcrumbs does nothing (not filed). Panel / terminal / diff / theme tabs not re-run (PASS-1 / PASS-3) | `q5_ctx_*` |
| 19 | Shift-F10 | T | infoview focus, `\e[21;2~` | menu | pass (`Pin / Unpin Ctrl-K Ctrl-P`, `Toggle Infoview F9`) | — |
| 20 | Terminal: vim, less, git log, Ctrl-C/Z, select/copy, Alt-` | G | `vim -u NONE ok.lean`, `less`, `sleep 30` ^C, `sleep 31` ^Z + `kill %1`, drag + Cmd-C; quit with an idle shell | all work | pass (pbpaste `copyme-107`; no stray backtick after Alt-`; vim edit discarded; quit with an idle shell asks nothing) | `q5_term_vim`, `q5_term_ctrl`, `q5_r206` |
| 21 | Panel `⤢` ×20 (PASS-3 exit) | G | 20 alternating clicks on `⤢` (10 tabs open) | no exit | pass: 20/20, process alive | `q5_max20` |
| 22 | Breadcrumbs, outline, status items | G, T | look + click | items correct | **fail (P3)**: `ƒ` boxes in OUTLINE (QA6-510), corner-clipped `IDEIL` (QA6-513); the rest pass | `q5_mathlib_open` |
| 23 | Infoview `⌖ ‖ [ Restart File ]` | G, T | `‖` from the editor (QA6-209); pin | pause / pin | pass (QA6-209 not reproduced); `⌖`/`‖` are tiny grey glyphs | `q5_r209` |
| 24 | Theme editor + picker round | G | View > Color Theme Editor; token.keyword → `ff0000` (Tab ×4, hex); [Save]; [Light+]; quit; relaunch | live, saved, persists | pass (`name = Dark+ (edited)`, `token.keyword = #FF0000 bold`, red keywords after restart); Light+ legible, title bar still dark (QA6-112) | `q5_te`, `q5_picker`, `q5_te_red`, `q5_light`, `q5_restart_theme` |
| 25 | External engine with `#eval` | G | `IDEIL_ENGINE=external` on `ev.lean` | values inline | pass (`42`, `[0, 3, 6, 9, 12]`, `external ✓`) | `q5_external` |
| 26 | Embedded engine | G | `IDEIL_ENGINE=embedded` on `ok.lean` | ✓ | pass (`embedded ✓`, eval-guard note) | `q5_embedded` |
| 27 | Boundaries | G, T | G: 41×12, 3 × 8-size storm, zoom +4 / −8 / reset; T: 40×12, 80×24, 300×80, 30-resize storm | sane layout, alive | pass both | `q5_tiny`, `q5_storm`, `q5_zoom4` |
| 28 | 50k-line file, 1 MB paste | G | open `big50k.lean`, C-End; paste 1 025 890 bytes; undo | responsive | pass (external fallback; paste in place within 15 s; 600 MB RSS) | `q5_big50k`, `q5_paste1mb` |
| 29 | `IDEIL_INFOVIEW_AUTO=off`, `IDEIL_COMMAND_BAR=off`, `IDEIL_CHROME=on` at 120 cols | T, G | | as configured | pass | `q5_noauto_nobar` |
| 30 | 16 / 24 colours | T | `IDEIL_COLORS=16` (fixtures), `24` (Rokicki) | legible | pass | — |
| 31 | Rapid typing while busy | T, G | soak typing during elaboration; GUI 50-character bursts | every character | pass (QA6-A04 held) | — |
| 32 | Worker `kill -9`, runaway `#eval` + Ctrl-R, deleted runaway | T | soak; `loop.lean` with the `#eval` deleted | recovery, CPU idle | pass: new worker in < 4 s, `supervised ✓`; Ctrl-R ×3; deleted runaway → new worker at 0.14 s CPU (QA6-208 held) | §2 |
| 33 | External change to an open tab | T, G | change an open clean file on disk, switch tabs, F5 | reload / notice | **fail both** (QA6-502) | `q5_stale_gui` |
| 34 | Sorry mark with `check: declined` | T, G | `nav.lean` | `?` | **fail both**: `✗` (QA6-505) | `q5_ctx_editor2` |
| 35 | Test targets writing `~/.config/ideil` | — | §8 | none | **fail**: `ideil-gui-test` (QA6-506) | §8 |

Totals: **GUI 31 run: 23 pass, 8 fail** (2, 11, 12, 17, 18, 22, 33, 34); **TUI 30 run: 22 pass, 8 fail** (2, 7, 8, 11,
12, 13, 33, 34); plus #35 (shell-independent) fail. GUI not run: 6, 7, 8, 13, 15, 19, 30, 32 (Rokicki blocked or
TUI-only).

## 2. Soak (TUI, supervised, `$R/RokickiConstant/Chi4.lean`, 20 min + 2 min tail)

Script `/tmp/qa11/soak.sh` (harness): 47 cycles of 4 typed lines + `example : 2 + 2 = 4 := by norm_num` + 12 × Ctrl-Z +
Ctrl-S; 10 header edits (add / remove `import Mathlib.Logic.Basic` after line 9, 2 per cycle in cycles 1–5); 3 runaway
`#eval soakLoop 0` (partial def) stopped with Ctrl-R after 12 s (cycles 1, 3, 5); one `kill -9` of the worker (cycle 2,
pid 76672). RSS from `H proc` (parent `ideil` and its `ideil-engine --serve` child, = `ps -o rss=`) every 2 min plus at
events.

| t (s) | parent MB | worker pid | worker MB | note |
|---|---|---|---|---|
| 0 | 72 | 75578 | 2711 | start |
| 23 | 73 | 75942 | 2703 | runaway (cycle 1) |
| 60 | 74 | 76846 | 2700 | 4 s after `kill -9` of 76672 |
| 103 | 74 | 77475 | 2704 | runaway (cycle 3) |
| 120 | 74 | 78058 | 330 | tick (worker importing) |
| 178 | 74 | 78911 | 2704 | runaway (cycle 5) |
| 240 | 74 | 79568 | 3097 | tick |
| 361 | 74 | 79568 | 3106 | tick |
| 481 | 74 | 79568 | 3118 | tick |
| 601 | 75 | 79568 | 3185 | tick |
| 721 | 75 | 79568 | 3187 | tick |
| 841 | 75 | 79568 | 3187 | tick |
| 962 | 75 | 79568 | 3194 | tick |
| 1082 | 75 | 79568 | 3194 | tick |
| 1202 | 75 | 79568 | 3194 | tick |
| 1322 | 75 | 79568 | 3194 | end |

Verdict: **pass**. Parent max **75 MB** (limit 400). Workers seen: 75578, 75942, 76672, 76846, 77475, 78058, 78911,
79568 (8; respawns from header edits, the 3 Ctrl-R restarts and the kill; no watchdog respawn). After the kill the status
was `supervised ✓` within 4 s with no lost edits; each Ctrl-R showed `Restarting engine` and idled in ~1 s. The last
worker grew 3097 → 3194 MB over 16 min of edits. At the end the copy's `git status` was the original three files.
Caveat: the script's "wait for idle" matched the previous `supervised ✓` immediately, so header edits were sometimes
undone before the new worker finished importing (more churn than a user makes, not less).

## 3. Infoview checklist (PLAN-3 "Infoview coverage")

Files: `ok.lean`, `unsolved.lean`, `goalhover.lean`, `many.lean` (40 hypotheses), Mathlib `Check/Basic.lean`
(`inst✝ : PartialOrder α`), Rokicki `Chi4.lean` (TUI).

| item | GUI | TUI | evidence |
|---|---|---|---|
| F9 toggle / Ctrl-Shift-Enter | pass (F9 and View menu ×2) | pass (F9) | `q5_menu_montage` |
| auto-show on the first goals | pass (fresh config; not when the cursor is after `sorry`, where there are no goals) | pass (`IDEIL_INFOVIEW_AUTO=on`) | `q5_autoshow_home` |
| click `▾ Tactic state` collapse / expand | pass | pass (SGR press) | `q5_iv1`, `q5_iv2` |
| click `▾ goal 1` / `case …` rows | pass | pass (`case left/right`) | `q5_iv2` |
| click `Messages` / `All messages` | pass | pass | `q5_iv3` |
| state kept while typing / reset when the goal count changes | pass (collapse kept across clicks elsewhere) | not run | — |
| F6 into the pane, Up/Down/PgUp/PgDn/Home/End, Enter, Left/Right | — | pass | — |
| click / Enter on an `All messages` row jumps | pass (`Ln 13, Col 1`) | pass (`Ln 1, Col 53`) | `q5_iv4` |
| wheel in a short pane with 40 rows, then keys (`sel` visible) | not run | pass (14-row TUI, `many.lean`: wheel ×3 → h7…h16; F6 + Down scrolls `sel` back into view) | — |
| Ctrl-K Ctrl-P pin, edit elsewhere, unpin | pass (`Infoview pinned … (Cmd-K Cmd-P unpins)`) | pass (`unsolved.lean:1:53` kept with the cursor on line 3) | `q5_r105` |
| width Ctrl-Alt-Left/Right | — | pass (`Infoview width 44`) | — |
| width by dragging the border | not run (QA-4 covered it) | not run | — |
| `⌖` `‖` | pass (`‖` from the editor; QA6-209 not reproduced) | pass (pin) | `q5_r209` |
| `[ Restart File ]` | not clicked | not clicked | — |
| `Goals accomplished ✓` | pass | pass (Chi4) | `q5_accomplished` |
| `n goals` | pass | pass | — |
| coloured goal spans | pass | pass | `q5_iv2` |
| hover on a goal term (F4 / mouse rest) | pass (rest) | pass (F4) | `q5_gh_rest` |
| read-only tab `(read-only file; no engine)` | pass (diff / theme tabs) | pass (Mathlib `Basic.lean`) | — |
| 40×12 | pass (pane hidden for size) | pass | `q5_tiny` |
| 300×80 (GUI: largest window) | pass (1560×710 pt) | pass | — |
| stale marker while the engine is busy | not captured | not captured | — |
| `IDEIL_INFOVIEW_AUTO=off` | — (my config had `infoview = on` after the View-menu toggles) | pass (harness default) | — |
| `inst✝`, long hypotheses (Mathlib) | pass | — | `q5_iv2` |
| Rokicki file | — | pass (Chi4 `k : ℕ`, `⊢ 1 - 2 * ↑(rokickiDigit k) =` wrapped under `⊢`) | — |
| theme tab drops the infoview | pass (QA6-401 held) | — | `q5_te` |
| `Expected type` section | pass | — | `q5_fixes_l7` |
| pause messages | pass (`Infoview paused (‖ resumes)`, `Infoview resumed`) | — | — |

Verdict: **no infoview failures**; not run / not captured: drag width, stale marker, Restart File click. Anything that
looked clickable reacted.

## 4. Regression of the F-1…F-4 fixes

Every fixed P0–P2 row, plus a P3 sample. "held" = the repro (or the same action in this run) behaves as fixed.

| row | pri | result | how |
|---|---|---|---|
| QA6-A04 | P1 | held | 50+ character `D type` bursts arrive whole |
| QA6-A05 | P1 | held | find bar hint `Cmd-Alt-F replace`; Cmd-H not used |
| QA6-A08 | P1 | held | F12 / Shift-F12: no PNG in `$P` |
| QA6-A11 | P1 | held | `tests/fixtures/lakeproj` copy on v4.34.1: `Project toolchain v4.34.1 differs …: using the external engine`, `external ✓ [v4.34.1]` |
| QA6-A06 | P2 | held | badge follows tab switches |
| QA6-A07 | P2 | held | Cmd-Space → completion |
| QA6-A10 | P2 | held (GUI) | 1 MB paste in seconds |
| QA6-A01 | P2 | held | `wide.lean` CJK drawn (`q5_rA01_wide`) |
| QA6-A09 | P2 | held | F5 shows `qanew.lean` |
| QA6-A12 | P2 | held | Cmd-B: no line across the text |
| QA6-101 | P1 | held | Cmd-Q twice with a dirty tab quits (3 times) |
| QA6-103 / 206 | P2 | held | Alt-`, then `clear; echo hi-206`: no backtick, no composed vowel |
| QA6-104 | P2 | held (indirect) | panel height changed 20 times with output on screen; bottom lines kept |
| QA6-105 | P2 | held | Cmd-K Cmd-P pins |
| QA6-106 | P2 | held | About + Cmd-W closes About, the tab stays |
| QA6-107 / 205 | P2 | held | drag + Cmd-C → `copyme-107` |
| QA6-108 | P2 | not re-measured | |
| QA6-201 | P1 | held | Rokicki / Mathlib workers (2.7–6.3 GB) never killed in 22 min |
| QA6-202 | P2 | held | Chi4 `check: con-leche ✓` under supervised |
| QA6-203 | P2 | held | `⤢` with 10 tabs, 20 rounds |
| QA6-204 | P2 | not run | |
| QA6-207 | P2 | held | idle GUI 0.5 % CPU |
| QA6-208 | P2 | held | deleted runaway: new worker, 0.14 s CPU |
| QA6-301 | P1 | held | verdicts only from real data (but see QA6-502) |
| QA6-302 | P1 | held | Challenge opened first, Solution audited (3 fresh sessions) |
| QA6-303 | P2 | held | `Comparator: no Challenge.lean next to Solution.lean` |
| QA6-304 | P2 | held | Cmd-V of `日本` into Find in Files → 1 hit |
| QA6-401 | P2 | held | theme tab: list + sample side by side, infoview dropped |
| QA6-402 | P2 | held | picker fits with the panel open |
| QA6-109, 110, 113, 114, 217, 305, 306, 308, 403, 412 | P3 | held | Key Reference lists Cmd keys; `Infoview width 44`; read-only infoview text; `check: - (unsaved)`; `(Cmd-K Cmd-P unpins)`; `2 fixes (Cmd-.)`; `Committed: a4563d1 qa11 commit`; `Change 1/1`; `⤢` drawn; `Dark+ (edited)` |
| QA6-211 | P3 | **regressed (Q)** | documented declarations have no mark at all (QA6-501) |

## 5. Open rows

| row | this run |
|---|---|
| QA6-102 | still open (the prompt is macOS's). **The F-4 hint works**: on the Rokicki copy the status is `supervised ⟳` at 6 s and 9 s and `supervised ○ (worker not responding: a macOS permission prompt may be open)` plus the message `Engine: worker not responding: …` from 11 s on (`q5_r102_t6..16`). The long label pushes `kernel` / `check` off the status bar. On quit the blocked children are orphaned (QA6-509). While the prompt is up, `mac-drive.sh activate` does not make the IDEIL window key (a first click lands on the prompt); a click on the window's title bar does |
| QA6-111 | still holds for View > Key Reference (`+---+` / `\|` frame, pane lines gone, `q5_menu_montage` tile 24); palette, quick open and quick fix are rounded boxes |
| QA6-112 | still holds: Light+ legible with faint borders, the macOS title bar stays dark (`q5_light`) |
| QA6-120 | still holds: Ctrl-Cmd-F opens the find bar (`q5_r120`); View now has an `Enter Full Screen` item |
| QA6-209 | not reproduced (third time): `‖` clicked from the editor turns blue, goals stay at `Basic.lean:11:1` with the cursor on line 7 (`q5_r209`) |

## 6. Consolidated QA6 table (every QA6 row, status as of this run)

| ID | Pri | Title | Status as of Q |
|---|---|---|---|
| QA6-A04 | P1 | GUI drops typed characters beyond 16 per frame | fixed (F-A), held (Q) |
| QA6-A05 | P1 | Cmd-H (Replace) hides the app | fixed (F-A), held (Q) |
| QA6-A08 | P1 | F12 / Shift-F12 write raylib screenshots into the project | fixed (F-A), held (Q) |
| QA6-A11 | P1 | Project on another toolchain is not routed to the external engine; status shows ✓ | fixed (F-A), held (Q) |
| QA6-A06 | P2 | con-leche check badge is stale after a tab switch | fixed (F-A), held (Q) |
| QA6-A07 | P2 | Cmd-Space (Trigger Completion) opens Spotlight | fixed (F-A), held (Q) |
| QA6-A10 | P2 | 2 MB paste freezes the TUI for 30 s | fixed (F-A), held (Q) |
| QA6-A01 | P2 | GUI draws CJK, emoji and subscript letters as `?` | fixed (F-A), held (Q) |
| QA6-A09 | P2 | F5 does not refresh the tree or quick open in the GUI | fixed (F-A), held (Q) |
| QA6-A12 | P2 | Ctrl-B leaves the sidebar's line across the text (one tab, no infoview) | fixed (F-A), held (Q) |
| QA6-A02 | P3 | GUI messages name Ctrl keys | fixed (F-A), held (Q) |
| QA6-A03 | P3 | Glyph residue after text shrinks (tree `●`, infoview) | fixed (F-A), not re-run |
| QA6-A13 | P3 | TUI keeps "Sidebar needs at least 100 columns" after growing; 40x12 shows its tail | fixed (F-A), not re-run |
| QA6-A14 | P3 | Quit / close confirmation does not name the dirty files; a second press discards all | fixed (F-A), not re-run |
| QA6-101 | P1 | Cmd-Q / IDEIL > Quit with a dirty tab can never quit | fixed (F-1), held (Q) |
| QA6-102 | P2 | Terminal hangs on `~/Documents` behind an invisible macOS privacy prompt | open (hint works; still blocks) |
| QA6-103 | P2 | Alt-` (toggle terminal) types a stray backtick into the shell | fixed (F-1), held (Q) |
| QA6-104 | P2 | Terminal drops its bottom lines when the panel gets shorter; later output overwrites old text | fixed (F-1), held (Q) |
| QA6-105 | P2 | Cmd-K Cmd-P (the label in the context menu and palette) opens Go to File instead of pinning | fixed (F-1), held (Q) |
| QA6-106 | P2 | Cmd-W with the About panel in front closes the editor's active tab | fixed (F-1), held (Q) |
| QA6-107 | P2 | Terminal output cannot be selected or copied | fixed (F-1), held (Q) |
| QA6-108 | P2 | Terminal throughput about 50 KB/s | fixed (F-1), not re-run |
| QA6-109 | P3 | Key Reference lists Ctrl keys in the GUI | fixed (F-1), held (Q) |
| QA6-110 | P3 | No keyboard command for the infoview width | fixed (F-1), held (Q) |
| QA6-111 | P3 | Overlays are ASCII boxes and switch off the U1 decorations | open (holds: Key Reference) |
| QA6-112 | P3 | Light+ has no visible pane borders and keeps a dark title bar | open (holds: title bar) |
| QA6-113 | P3 | Read-only tab: engine items offered then refused; Save offered; infoview header stale | fixed (F-1), held (Q) |
| QA6-114 | P3 | `check: - (unsaved)` while dirty, `partial` instead of `✓` with an error. con-leche badge shows a green check on a buffer with an error | fixed (F-1), held (Q) |
| QA6-115 | P3 | Context menu offers symbol actions on keywords and tactics | fixed (F-1), not re-run |
| QA6-116 | P3 | Wrapped goal lines in the infoview start left of `⊢` | fixed (F-1), not re-run |
| QA6-117 | P3 | Quick open "recent" lists files of other projects and test temp dirs | fixed (F-1), not re-run |
| QA6-118 | P3 | The terminal's shell inherits IDEIL's file descriptors | fixed (F-1), not re-run |
| QA6-119 | P3 | At large zoom the active tab's outline encloses the `›` overflow marker | fixed (F-1), not re-run |
| QA6-120 | P3 | Ctrl-Cmd-F opens Find instead of full screen | open (holds) |
| QA6-121 | P3 | Cmd-Q quits without asking while a terminal command runs | fixed (F-1), not re-run |
| QA6-122 | P3 | Tiny window: the wrapped message line covers more rows than the editor | fixed (F-1), not re-run |
| QA6-201 | P1 | RSS watchdog respawns the worker forever when the steady RSS after import is above `IDEIL_WORKER_MAX_RSS_MB` (every `import Mathlib` file at the default 4096) | fixed (F-2), held (Q) |
| QA6-202 | P2 | The watchdog kills the worker during the on-open kernel check, so CharacterSums/EulerProduct show `check: n/a (supervised)` and never get `✓✓` | fixed (F-2), held (Q) |
| QA6-203 | P2 | Panel `⤢` with 2+ tabs hides the panel and Problems/terminal cannot be reopened ("needs at least 12 rows (now 40)") | fixed (F-2), held (Q) |
| QA6-204 | P2 | Breadcrumb folder segment opens quick open with `dir/`, which matches nothing | fixed (F-2), not re-run |
| QA6-205 | P2 | Terminal output cannot be selected or copied | fixed (F-2), held (Q) |
| QA6-206 | P2 | Alt-` (toggle terminal) leaves the Option-` dead key pending: the next vowel typed into the shell is composed (`ècho`) | fixed (F-2), held (Q) |
| QA6-207 | P2 | The GUI uses 22–32 % CPU while idle | fixed (F-2), held (Q) |
| QA6-208 | P2 | After deleting a runaway `#eval`, the worker keeps a core busy while the status says `supervised ✓` | fixed (F-2), held (Q) |
| QA6-209 | P3 | Infoview `‖` (pause) does nothing when clicked while the editor has focus | not reproduced (3rd time) |
| QA6-210 | P3 | Clicking `×` on a dirty tab twice never closes it | fixed (F-2), not re-run |
| QA6-211 | P3 | Declaration marks sit on the first line of the docstring, not on the declaration | **regressed (Q)** → QA6-501 |
| QA6-212 | P3 | `?` (sorry) mark on declarations that only depend on a declaration with an error | fixed (F-2), not re-run |
| QA6-213 | P3 | Status bar clipped mid-item at 80 columns (both shells) and with the pid tail at 140 columns | fixed (F-2), not re-run |
| QA6-214 | P3 | GUI font fallback: `𝓝` (Mathlib's nhds notation, U+1D4DD) and sometimes `⤢` draw as filled boxes | fixed (F-3), not re-run |
| QA6-215 | P3 | Stack overflow in `#eval`: the error names a stack frame, and the infoview stays `(updating…)` | fixed (F-2), not re-run |
| QA6-216 | P3 | Eval-guard hint names the embedded engine under the supervised default | fixed (F-2), not re-run |
| QA6-217 | P3 | GUI pin message says Ctrl-K Ctrl-P | fixed (F-2), held (Q) |
| QA6-218 | P3 | OUTLINE says `(no symbols yet)` forever on external and read-only tabs; `[ Restart File ]` on read-only tabs | fixed (F-2), not re-run |
| QA6-219 | P3 | No error lens for an error whose start row is cut by `»` | fixed (F-2), not re-run |
| QA6-220 | P3 | The selected infoview row with coloured spans is a patchwork of backgrounds | fixed (F-2), not re-run |
| QA6-221 | P3 | In a narrow window the infoview keeps its width and the editor gets 8 columns | fixed (F-2), not re-run |
| QA6-222 | P3 | Breadcrumb symbol pick preselects the first symbol, not the current one | fixed (F-2), not re-run |
| QA6-301 | P1 | Comparator audit reports a green `✓ Solution matches: 0 declarations, 0 sorry, axioms of -: none` when it compared nothing | fixed (F-3), held (Q) |
| QA6-302 | P1 | The supervised worker started for `Challenge.lean` (imports only `Mathlib`) has no `$R/.lake/build/lib/lean` on its search path, so `Solution.lean` opened next | fixed (F-3), held (Q) |
| QA6-303 | P2 | Audit with `Challenge.lean` deleted does not say "no pair": it diffs an empty "Challenge.lean" against the Solution and passes | fixed (F-3), held (Q) |
| QA6-304 | P2 | GUI quick-pick inputs ignore paste and Lean abbreviations, so Find in Files cannot search for `ℝ`, `∑`, `𝓝` (only via a pre-selected text) | fixed (F-3), held (Q) |
| QA6-305 | P3 | No visible hint that a `Try this` fix exists in the GUI: the `N fixes (Alt-Enter)` status part is dropped at the default 140-column window and the lightbulb is | fixed (F-3), held (Q) |
| QA6-306 | P3 | `Git: Commit…` reports `Committed:` with nothing after it | fixed (F-3), held (Q) |
| QA6-307 | P3 | Branch and marks go stale after git commands run in IDEIL's own terminal | fixed (F-3), not re-run |
| QA6-308 | P3 | Diff tab has no next/previous change | fixed (F-3), held (Q) |
| QA6-309 | P3 | Diff-tab breadcrumbs are wrong: `Compare` shows `B.lean ⇄ › private › tmp › qa9 › gr › B2.lean`; the audit diff tab `Challenge.lean ⇄ Solution.lean` has breadcr | fixed (F-3), not re-run |
| QA6-310 | P3 | Find in Files at the cap gives no "truncated" row and the hits stop mid-tree | fixed (F-3), not re-run |
| QA6-401 | P2 | The theme editor's live sample (and mini infoview, status strip) is not shown at the default window size whenever the infoview is open, which it is after any go | fixed (F-4), held (Q) |
| QA6-402 | P2 | The colour picker box is cut, or its frame does not match its content, whenever the slot list is shorter than the 14-row box (default window with the panel open | fixed (F-4), held (Q) |
| QA6-403 | P3 | Fallback glyphs depend on the zoom: the panel's `⤢` button is a filled grey square at the default zoom; after Cmd-= twice `⤢` draws but the status bar's `⚠` bec | fixed (F-4), held (Q) |
| QA6-404 | P3 | Dragging the infoview border to the left hides the file tree (both shells): the infoview may grow to `cols − 30`, and the sidebar then no longer "fits" and disa | fixed (F-4), not re-run |
| QA6-405 | P3 | A bar layout glyph on a pane collapsed for size toggles the hidden preference off | fixed (F-4), not re-run |
| QA6-406 | P3 | UI config values are not clamped on load: `infoWidth = 99999` is kept, re-saved and makes F9 say `Goals pane needs a window at least 100016 columns wide (now 14 | fixed (F-4), not re-run |
| QA6-407 | P3 | Save messages name the default file, not the one in use | fixed (F-4), not re-run |
| QA6-408 | P3 | An infoview that opened by itself (auto-show on the first goals) is saved as `infoview = on`, so later launches start with it even on files without goals | fixed (F-4), not re-run |
| QA6-409 | P3 | The picker's saturation/lightness grid cannot give a pure, fully saturated colour (`#FF0000`, `#00FF00`, `#0000FF`) with the mouse | fixed (F-4), not re-run |
| QA6-410 | P3 | Enter (and a double-click) on a background-only slot opens the picker on the foreground, which that slot does not use | fixed (F-4), not re-run |
| QA6-411 | P3 | The picker's hex field gives no feedback: invalid characters vanish, and a seventh digit starts a new pending value | fixed (F-4), not re-run |
| QA6-412 | P3 | An edited theme keeps its preset's name: the editor header still says `Theme: Light+`, Save writes `name = Light+` with the edits, and the Color Theme pick then | fixed (F-4), held (Q) |
| QA6-413 | P3 | A theme file's bad lines are accepted silently, and `idx:999` makes text almost invisible | fixed (F-4), not re-run |
| QA6-414 | P3 | Light+ in a 16-colour TUI: border colours quantise to the pane background (invisible) | fixed (F-4), not re-run |
| QA6-415 | P3 | TUI breadcrumbs of the Color Theme tab show the working directory: `Users › eric › Documents › GitHub › IDEIL › <Color Theme>` (the GUI shows `<Color Theme>`) | fixed (F-4), not re-run |
| QA6-416 | P3 | `docs/THEMES.md` says goal spans use `token.function` / `token.variable`; those slots do not exist (the file and the editor have `semantic.function` / `semantic | fixed (F-4), not re-run |
| QA6-417 | P3 | The hover box is cut at the infoview border instead of wrapping | fixed (F-4), not re-run |
| QA6-418 | P3 | The bar's ◀ history does not record file switches (tree click, quick open, tab click): after opening three files ◀ says `No earlier location` | fixed (F-4), not re-run |
| QA6-501 | P1 | Declarations with a docstring get no gutter mark (QA6-211 regression) | open (new in Q) |
| QA6-502 | P1 | Open clean tabs never reload from disk; audit and diff certify stale text | open (new in Q) |
| QA6-503 | P2 | Rename and Find References are file-local; rename silently breaks other files | open (new in Q) |
| QA6-504 | P2 | Quick-pick input prompts show no title (Replace / Find in Files, Commit) | open (new in Q) |
| QA6-505 | P2 | `sorry` theorem marked `✗` while the check is `declined` | open (new in Q) |
| QA6-506 | P2 | `ideil-gui-test` writes `~/.config/ideil/recent` | open (new in Q) |
| QA6-507 | P2 | File > New File: `not available yet` | open (new in Q) |
| QA6-508 | P2 | Git: Commit… is `commit -am` without listing the files | open (new in Q) |
| QA6-509 | P3 | Quit orphans the blocked `lake` / `git` children | open (new in Q) |
| QA6-510 | P3 | OUTLINE `ƒ` drawn as a grey box (GUI) | open (new in Q) |
| QA6-511 | P3 | Diff tab keeps the infoview at full width | open (new in Q) |
| QA6-512 | P3 | No symbol items in the context menu on a local variable | open (new in Q) |
| QA6-513 | P3 | Status bar `IDEIL` clipped by the window corner (GUI) | open (new in Q) |
| QA6-514 | P3 | Back to an unedited tab re-elaborates from line 1 | open (new in Q) |
| QA6-515 | P3 | Search panel keeps hits after the replace is undone | open (new in Q) |
| QA6-516 | P3 | Audit lists an extra axiom twice and calls the axiom a helper | open (new in Q) |

## 7. What felt wrong as a Lean user (top 10)

1. **No check marks on Rokicki.** Every theorem there has a docstring, so the gutter is empty (QA6-501): the feature
   that should make IDEIL feel like the Lean extension is invisible on the user's own project.
2. **Rename breaks the build silently.** F2 says `Renamed 3 occurrences` and leaves the other files on the old name;
   references list only the current file (QA6-503). VS Code's Lean rename is project-wide.
3. **Files changed on disk do not reload**, and the audit then prints a green `✓` for text that is not on disk
   (QA6-502). After `git checkout` / `git pull` the editor shows old code with git change bars beside it.
4. **Prompts without words.** Replace in Files, Commit and Find in Files all look like the same empty `>` box; the
   confirmation does not say how many matches (QA6-504); Commit is `-am` with no file list (QA6-508).
5. **The macOS privacy prompt** stops the engine on a project under `~/Documents` after each reinstall; the new hint is
   good, but the user still has to find a dialog IDEIL did not open (QA6-102).
6. **A `sorry` shows as a red ✗** until the first edit (QA6-505): it reads as "the kernel rejected this".
7. **Going back from a Mathlib definition re-elaborates the file** (`⟳ L1`, ~10 s on Rokicki) (QA6-514).
8. **The diff view is cramped** by an infoview that has nothing to say for a diff (QA6-511).
9. **Small glyph issues add up**: `ƒ` boxes in OUTLINE (QA6-510), tiny grey `⌖ ‖`, a red `−` before `⊢` in goals,
   the corner-clipped status bar (QA6-513), Key Reference's ASCII frame (QA6-111).
10. **File > New File does nothing** (QA6-507), and the tree's file menu offers "Reveal in Sidebar" on an item that is
    already in the sidebar.

## 8. Test targets writing into `~/.config/ideil` (the 15:48 leak)

Each target was run once with `HOME=/tmp/qa11/home_<name>` (`ELAN_HOME=~/.elan`), then `find $HOME -path '*/.config/ideil*'`:

| target | exit | files under `$HOME/.config/ideil` |
|---|---|---|
| `lake exe ideil-gui-test` | 0 (`gui stub: 345 passed`) | **`recent`** = `/var/folders/…/T/tmp.ji9YOJ6w/m.lean` (QA6-506) |
| `lake exe ideil-test` | 0 (`unit: 1069 passed`) | none |
| `lake exe ideil-engine-test` | 0 (`engine-unit: 257 passed`) | none |
| `bash tests/engine/run.sh` | 0 (`engine tests: 244 passed`, 157 s) | none |
| `bash scripts/gui-smoke.sh` | 0 (PASS) | none |
| `bash scripts/gui-regress.sh` | 0 (PASS, 271 s) | none |
| `bash scripts/mac-menu-check.sh` | 0 (PASS) | none (launches via `open -n` with `IDEIL_CONFIG=off IDEIL_RECENT=off`; the app gets the real `HOME`, and the real `~/.config/ideil` stayed absent) |
| `bash scripts/mac-smoke.sh` | 1 | none. The two failures are mine: `environment` (the fake `HOME` hides the user-site `pexpect`/`pyte`) and `mathlib-check` embedded `Basic 179.8 (timeout)` (a `H stop` of my own hit its harness daemon mid-run); all other stages PASS. It also left `docs/qa/deps/shots/embedded_basic_open_timeout.txt` (untracked; removed) |
| `bash scripts/bundle-app.sh --test` | 0 (OK) | none (same `open -n` note as mac-menu-check) |

## 9. Prioritised bug list (new in this round)

| ID | Pri | Title |
|---|---|---|
| QA6-501 | P1 | Declarations with a docstring get no gutter mark (QA6-211 regression) |
| QA6-502 | P1 | Open clean tabs never reload from disk; audit and diff certify stale text |
| QA6-503 | P2 | Rename and Find References are file-local; rename silently breaks other files |
| QA6-504 | P2 | Quick-pick input prompts show no title (Replace / Find in Files, Commit) |
| QA6-505 | P2 | `sorry` theorem marked `✗` while the check is `declined` |
| QA6-506 | P2 | `ideil-gui-test` writes `~/.config/ideil/recent` |
| QA6-507 | P2 | File > New File: `not available yet` |
| QA6-508 | P2 | Git: Commit… is `commit -am` without listing the files |
| QA6-509 | P3 | Quit orphans the blocked `lake` / `git` children |
| QA6-510 | P3 | OUTLINE `ƒ` drawn as a grey box (GUI) |
| QA6-511 | P3 | Diff tab keeps the infoview at full width |
| QA6-512 | P3 | No symbol items in the context menu on a local variable |
| QA6-513 | P3 | Status bar `IDEIL` clipped by the window corner (GUI) |
| QA6-514 | P3 | Back to an unedited tab re-elaborates from line 1 |
| QA6-515 | P3 | Search panel keeps hits after the replace is undone |
| QA6-516 | P3 | Audit lists an extra axiom twice and calls the axiom a helper |

## Cleanup

Every process I started is gone (`ps` shows no `IDEIL`, `ideil`, `ideil-engine`, harness daemon, shell, `lake` or
`git remote` process; the orphaned `lake` / `git` children of the blocked GUI instances were killed by pid); the
macOS Documents prompt is still on screen, unanswered. `/tmp/qa11` removed (shots copied to
`docs/qa/round4/shots/q5_*`). `~/.config/ideil/` does not exist. The real Rokicki repo shows exactly its three modified
files (`lake-manifest.json`, `lakefile.toml`, `lean-toolchain`); all edits (including one test commit, reset) were made
in the copy.
