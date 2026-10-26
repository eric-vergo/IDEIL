# QA pass 2 (QA6-2): engine, status, chrome, declaration marks

Build: `claude/ideil-research-scope-az6yia` at `e7d5e25`, `lake build --wfail` + `lake build ideil-gui` green,
`bash scripts/bundle-app.sh --install` (tail: `== installed /Applications/IDEIL.app`, `bundle-app: OK
/Users/eric/documents/github/ideil/dist/IDEIL.app`, 353 MB), macOS 26 Retina, Lean 4.35.0. GUI driven with real input
through `scripts/mac-drive.sh` (`IDEIL_PID` pinned to every instance, each launched with
`open -n --env IDEIL_RECOVERY=off --env IDEIL_CONFIG=off --env IDEIL_RECENT=off -a /Applications/IDEIL.app <file>`;
the user's instance 44708 was not running during the pass and nothing else was touched), real `screencapture -l`
captures; window sizes through System Events `set size of window 1`. TUI through `tests/harness` (`H` =
`node tests/harness/cli.mjs`, `IDEIL_HARNESS_PORT` 47811 for the soak and 47812 for everything else; the harness
defaults `IDEIL_CHROME/GIT/ERROR_LENS/INFOVIEW_AUTO=off` unless a row says otherwise). Solo, no product code changed.
Wall clock: 09:11–10:05 (about 55 of the 150 minute box, the 30-minute soak ran in the background).

Files: `/tmp/qa8/rok` = APFS clone (`cp -cR`) of `~/Documents/GitHub/Rokicki-s-Constant` incl. `.lake` (now v4.35.0 +
Mathlib v4.35.0; the original was only read: `lake build` for the reference output, `git status` unchanged:
`lakefile.toml`, `lake-manifest.json`, `lean-toolchain`), `/tmp/qa8/ml` = clone of `/tmp/ideil-preflight-mathlib`
plus `Check/Lens.lean` (long error, error + warning on one line, `sorry`, `linarith`), `/tmp/qa8/proj` = copies of
`tests/fixtures/*.lean` plus `loop.lean` (`partial def loop` + `#eval loop 0`), `deep.lean` (`foldr` over 10^5 / 10^6,
then `def f : Nat → Nat | 0 => 0 | n+1 => f n + 1` + `#eval f 100000000`), `eval.lean` (`#eval 1 + 1`),
`/tmp/qa8/lp434` = `tests/fixtures/lakeproj` with `lean-toolchain` = `v4.34.1`. Evidence:
`docs/qa/round4/shots/q2_*.png` (git-ignored; `*.crop.png` crops, `*.small.png` scaled); text dumps (TUI screens,
soak logs) in `/tmp/qa8/evidence/`.

Result: **22 bugs filed** in `docs/qa/BUGS.md` "Round 3: QA pass 2 (QA6-2)": 1 × P1, 7 × P2, 14 × P3. Regressions of
earlier fixes: QA6-107 (terminal copy) does not work with real input (QA6-205). The engine core (crash recovery, header
respawn, runaway `#eval`, stack overflow, external fallback) is solid; the RSS watchdog is not (QA6-201, QA6-202).

## 1. Supervised engine

`lake build` on the original Rokicki tree: `Build completed successfully (9056 jobs)`, the only warnings are Lake's
"imports … designed for use with the module system; consider adding `module`" per file (no Lean warnings, no
`sorry`; `Comparator/Challenge.lean` with its `sorry` is not a build target).

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| open each Rokicki file, open-to-idle | `supervised ✓`, seconds | Chi4 idle in < 10 s, parent 188 MB, worker 3061 MB, `check: con-leche ✓ 20014 (6533 ms)` | Defs 3.6 s (worker 2297 MB), Chi4 3.6 s (2919), CharacterSums 5.9 s (3589), EulerProduct 4.4 s (3289), PartialSums 5.2 s (3169), BinaryExpansion 3.3 s (2275); parent 69–73 MB. Measured while the soak's worker was also running | `q2_chi4_open`, `/tmp/qa8/evidence/q2_idle_*.txt` |
| `Comparator/Challenge.lean`, `Solution.lean` (`import Mathlib`) | idle, `?` on `rho_irrational` | **never idle: the worker reaches ~5.5 GB, above `IDEIL_WORKER_MAX_RSS_MB` 4096, and the watchdog respawns it every ~3 s forever (new pid each time, 100 % CPU, `worker restarted at 5554 MB`)** QA6-201 | same (status alternates `⟳ L1` / `✓`, pid changes every 3 s) | `q2_challenge_gui_loop`, status timeline in §1 notes |
| low cap `IDEIL_WORKER_MAX_RSS_MB=1500` on `Defs.lean` | one respawn, `restarted at N MB` | same endless loop (pid every ~3 s, `worker restarted at 2080 MB`, `⟳ L1`, no marks ever) QA6-201 | — | `q2_rsscap` |
| on-open kernel check on CharacterSums / EulerProduct | `check: con-leche ✓ N` | — | **`check: n/a (supervised)`: the check pushes the idle worker past 4096 MB (3300 → 3700 → …) and the watchdog kills it mid-check** QA6-202 | `/tmp/qa8/evidence/q2_marks_CharacterSums.txt` |
| 30 min soak, 10 header (import) edits | parent flat, worker reclaimed on each header edit | — | pass: parent 71–73 MB, worker 2.7–3.1 GB, 9 worker pids for the first 9 header edits, re-import ~2 s each (table below) | `/tmp/qa8/evidence/q2_soak*.log` |
| `kill -9` the worker mid-elaboration | crash shown, recovery | pass: `engine error: worker exited (exit code 137) (restarting in 1 s)`, `supervised ✗`, then `supervised ✓` after ~3 s by itself; a second kill within the window leaves `✗` and `(Ctrl-R restarts)`; Ctrl-R → new worker, `Restarting engine` (the message stays after the restart finished) | — | `q2_kill_0`, `q2_kill_3s`, `q2_kill2_5s`, `q2_kill2_ctrlr` |
| runaway `#eval loop 0` (default engine) | UI responsive, Ctrl-R stops it, no orphans | responsive (typing lands at once), `supervised ⟳ L3 (pid N) rss=388M`, orange bar from L3. Ctrl-R with the `#eval` still present restarts the loop (expected). **After deleting the `#eval` line the worker keeps 99 % CPU while the status says `supervised ✓`** QA6-208; Ctrl-R then: new worker 0 % CPU, no orphan (`ps`) | — | `q2_loop_typing`, `q2_loop_deleted.crop`, `q2_loop_deleted_ctrlr` |
| deep recursion | no editor abort | `foldr` over 10^5 and 10^6: values shown (`4999950000`, `499999500000`). `#eval f 100000000`: worker dies (exit 134), auto-restart dies again on replay, then `✗` with `engine error: worker exited (exit code 134): #1290364 f (Ctrl-R restarts)`; editor alive. The message is a stack frame, not "stack overflow", and the infoview keeps its old goals with `(updating…)` QA6-215 | — | `q2_deep`, `q2_overflow` |
| external fallback (v4.34.1 project) | `external ✓ [v4.34.1]` | pass: `Project toolchain v4.34.1 differs from IDEIL's v4.35.0: using the external engine`, `kernel: cpp (external)`, `check: n/a`; the external `lean` is the v4.34.1 toolchain's. OUTLINE says `(no symbols yet)` forever (QA6-218) | — | `q2_ext434` |
| `IDEIL_EVAL_GUARD` default / warn / external / off | as documented | external: pass (`File has #eval: using the external engine (IDEIL_EVAL_GUARD=off keeps embedded)`) — the hint names the embedded engine although the default is supervised QA6-216 | default, warn, off: `supervised ✓` + `info: interp: 2`; external: `external ✓`, same message | `q2_evalguard_gui` |
| `IDEIL_WORKER_EXE=/nonexistent`, `IDEIL_ENGINE=embedded` | fallback message, embedded label | — | pass: `Supervised engine unavailable (no such file or directory (error code: 2)): using the embedded engine`; embedded shows the runaway-`#eval` warning | — |
| GUI idle CPU (ok.lean, engine idle) | ~0 % | **22–26 % frontmost, 23–32 % hidden; worker 0 %** QA6-207 | — | `top -l 4 -pid` |

### Worker RSS table (TUI soak, `RokickiConstant/Soak.lean` = copy of `Chi4.lean`, 120x40, default supervised engine)

One example line typed every ~15 s (100 examples in all, saved every 5), a header edit (add / remove
`import Mathlib.Tactic.Ring` on line 10) every ~3 min. RSS by `ps -o rss=` of the `ideil` process and its `ideil-engine`
child, sampled every 60 s; the rows below are the samples nearest each 5-minute mark.

| time (mm:ss) | parent MB | worker MB | worker pid | header edits so far | respawns so far |
|---|---|---|---|---|---|
| 00:15 (open → idle) | 66 | 3073 | 65293 | 0 | 0 |
| 05:21 | 72 | 3024 | 67947 | 1 | 1 |
| 10:26 | 72 | 3075 | 74076 | 3 | 3 |
| 14:30 | 72 | 3090 | 77354 | 4 | 4 |
| 19:34 | 73 | 3119 | 84975 | 6 | 6 |
| 24:38 | 73 | 2993 | 92180 | 8 | 8 |
| 27:41 | 73 | 3069 | 96031 | 9 | 9 |
| 31:25 (end) | 73 | 3069 | 96031 | 10 | 9 |

Every header edit 1–9 produced exactly one new worker (re-import ≈ 2 s, back to ~3.0 GB); between edits the worker grew
by 50–400 MB. Header edit 10 (29:33, removing the import) left the worker pid unchanged by the end of the run; a rerun of
four add/remove edits on `Soak2.lean` respawned every time, so that one is not filed. The parent stayed at 66–73 MB the
whole time (no leak). No watchdog respawn during the soak (the worker never passed 4096 MB while idle).

## 2. Declaration marks (U8)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| every Rokicki file vs `lake build` (no Lean warnings) | `✓`/`✓✓` on proved, nothing else | pass: Defs 17/17 declarations marked, Chi4 15/15, CharacterSums 7/7, EulerProduct 12/14 (the two plain `def`s carry no mark because the check never verified, QA6-202), PartialSums 15/15, BinaryExpansion 16/16; no `?`/`!`/`✗`. `✓✓` where the con-leche check ran, `✓` on CharacterSums/EulerProduct | same counts (200x(lines+6) screens) | `q2_chi4_marks`, `q2_chi4_marks2`, `/tmp/qa8/evidence/q2_marks_*.txt` |
| mark position | on the declaration line | **on the first line of the docstring** (Chi4 `✓✓61` for `theorem` on 62; Challenge `?24` for 25; `E`/`W` and the lens sit on the keyword line) QA6-211 | same | `q2_chi4_marks`, harness text of Challenge |
| `?` on `sorry` | on the sorry declaration | pass (`Heavy.lean` example, `Lens.lean`), but also **on declarations that only use a declaration with an error** (Chi4 130/135 after an error in `chi4_oddPrime`) QA6-212 | — | `q2_marks_err` |
| `!` on a warning (unused variable) | `!` | pass (`!147` on `qa_unused (n : Nat)`) | — | `q2_marks_err` |
| `✗` on an introduced error | `✗` | pass (`✗61`, `✗3`, `✗6` in Lens) | — | `q2_marks_err2`, `q2_lens` |
| `⟳` while elaborating | `⟳` | not observed: marks clear while busy, then reappear; the orange progress bar is shown instead | — | `q2_marks_busy` |
| edit inside a declaration | its mark clears until the next status | pass (`77` clears while typing; after idle every `✓✓` becomes `✓` and `def`s lose their mark until the file is saved and checked: by design) | — | `q2_mark_editing.crop2`, `q2_mark_after_edit.crop2` |
| marks vs the check badge | consistent | `check: con-leche ✓` with a `?` example in `Heavy.lean` (an `example` is no constant; consistent with QA6-114's fix but reads as "all good") | — | `q2_heavy_idle` |
| `IDEIL_CHROME=off` | marks still shown | pass | pass (harness default) | `q2_chrome_off` |
| 80 columns | `✓✓` when two cells are free | — | pass (`✓✓52`, `✓ 48`) | `q2_tui_80` |

## 3. Progress bar + error lens (U4)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| `Heavy.lean` open | `⟳ L<n>`, orange `▎` from the line down, cleared at idle | pass: `supervised ⟳` (no line yet, no bar) for ~4 s, then `▎` on every row, cleared at `✓` | `⟳ L1` seen in the soak | `q2_heavy_1`, `q2_heavy_6`, `q2_heavy_idle` |
| slow Rokicki file / runaway | bar from the elaborating line | pass (`⟳ L3`, bar from line 3 in `loop.lean`; Chi4 edits) | — | `q2_loop_typing` |
| long message | ellipsis, severity colour | pass (`declaration…` when the infoview narrows the editor; red / yellow italic) | — | `q2_lens_f9b` |
| error whose first line is cut (`»`) | lens somewhere | **no lens at all for the `unsolved goals` error of a long theorem statement** (start row is cut, the lens only draws on the start row) QA6-219 | — | `q2_lens` |
| error + warning on one line | most severe wins | pass (`Unknown identifier` over the unused-variable warning) | — | `q2_lens` |
| View: Toggle Error Lens (palette) | toggles, message | pass (`Error lens off`) | — | `q2_lens_palette`, `q2_lens_off` |
| `IDEIL_ERROR_LENS=off` launch | no lens | pass (harness default, all TUI rows) | pass | — |

## 4. Chrome (U8)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| breadcrumbs, nested namespaces | path › namespace › symbol | pass (`RokickiConstant › Chi4.lean › RokickiConstant › norm_chi4_oddPrime`, `Real › rokickiDigit` in Defs) | pass at 120x40 `IDEIL_CHROME=on` | `q2_chi4_marks`, `q2_iv_jump_mathlib` |
| click a folder segment | quick open on that folder | **opens quick open with `Check/` and `No matching files`; any query with `/` matches nothing** (`Check` alone lists 4 files) QA6-204 | — | `q2_bc_folder_nomatch.crop`, `q2_qo_check_nslash.crop` |
| click the symbol segment | outline pick | pass, but the first symbol is selected, not the one under the cursor QA6-222 | — | `q2_bc_symbol_pick.crop` |
| OUTLINE: click, fold, many symbols (Chi4 17), current symbol highlighted | jumps | pass (current symbol blue; list cut at the window bottom, no scroll indicator); external / read-only tabs show `(no symbols yet)` forever QA6-218 | — | `q2_chi4_open`, `q2_ext434`, `q2_iv_jump_core` |
| tab `×` clean | closes | pass | — | `q2_tab_close` |
| tab `×` dirty | prompt, then close | prompt `Unsaved changes in theme_sample.lean. Cmd-W again closes, Esc cancels`; **a second click on `×` shows the prompt again instead of closing** (only Cmd-W closes); the `×` moves when `*` is added QA6-210 | — | `q2_tab_dirty_x2.crop`, `q2_tab_dirty_x2_msg.crop` |
| 13 tabs | `‹` overflow, active visible | pass | — | `q2_tabs12.crop` |
| status items `⑂ main ⊗ E ⚠ W … Spaces UTF-8 LF {} lean4` | shown, dropped by width | shown at 120/140/195 cols; **at 80 cols the bar is clipped mid-item (`| kernel: cpp | c`); at 140 cols with 2 tabs the `(pid N) rss=` tail is shown and `{} lean4` is clipped** QA6-213 | 80: `check: ` with nothing after it; 100/120: items dropped as designed; 200: everything | `q2_status_640`, `q2_status_960`, `q2_status_1600`, `q2_lens` |
| click `Ln`, `⊗ ⚠`, `⑂` | Go to Line, Problems, Git refresh | `Ln` → Go to line, `⊗` → Problems: pass; `⑂` not clicked (no change visible to check) | — | — |
| indent guides | `│` in nested blocks | pass (GUI and TUI `IDEIL_CHROME=on`) | pass | `q2_chi4_marks`, `q2_tui_chrome120` |
| infoview `⌖` pin | pin / unpin | pass (blue when pinned, goals stay while the cursor moves) | — | `q2_iv_pin_first`, `q2_iv_pin_second` |
| infoview `‖` pause | no goal requests while paused; resume | works when the infoview already has focus (blue `‖`, goals frozen); **a click with the editor focused does nothing** (twice reproduced; `⌖` works from the editor) QA6-209 | — | `q2_iv_pause_before.crop`, `q2_iv_pause_noop.crop`, `q2_iv_pause_noop_moved.crop`, `q2_iv_pause_click` |
| `n goals` | count in accent | pass (`Tactic state  2 goals`) | TUI (chrome off): `Tactic state (1 goal)` | `q2_iv_auto` |
| `[ Restart File ]` | restarts | present on every tab, also on read-only tabs with no engine (QA6-218); restart itself verified through Ctrl-R | — | `q2_iv_jump_core` |
| panel `⤢` / restore / `×` | maximise, restore, close | with one tab: pass (maximise, restore). **With 2 tabs the maximised panel does not fit: the panel disappears, `The panel needs at least 12 rows (now 40)`, and neither Problems nor the terminal can be opened until a tab is closed** QA6-203. `×` closes | TUI one tab: pass | `q2_panel`, `q2_panel_max`, `q2_panel_gone`, `q2_panel_gone_term`, `q2_tab_close`, `q2_panel_restore` |
| `⤢` glyph | arrow | filled box in the Problems-tab instance (U8 open issue), a real `⤢` in the ok.lean/terminal instance; same family as `𝓝` in the editor QA6-214 | `⤢` | `q2_panel_btn.crop`, `q2_term_drag_nosel` |
| `IDEIL_CHROME=off` | no breadcrumbs/outline/status items/buttons, marks kept | pass | — | `q2_chrome_off` |
| `IDEIL_CHROME=on` TUI 120x40 | chrome in the terminal | pass (command bar, breadcrumbs, guides, `⊗ 0 ⚠ 0`, `⤢ ×`) | pass | `q2_tui_chrome120` |

## 5. Infoview checklist (PLAN-3 "Infoview coverage")

Files: `unsolved.lean`, `ok.lean`, `Check/Heavy.lean`, `Check/Lens.lean`, Rokicki `Chi4.lean`.

| item | GUI | TUI | evidence |
|---|---|---|---|
| F9 toggle | pass (one F9 sent before `activate` was lost) | pass | `q2_lens_f9b` |
| auto-show on first goals | pass (`unsolved.lean` line 2) | — | `q2_iv_auto` |
| `▾ case left` click collapse / kept while typing | pass | — | `q2_iv_case_collapse.crop`, `q2_iv_case_kept.crop` |
| `All messages` expand, row list | pass | — | `q2_allmsgs` |
| F6 into the pane, Down, Right on a span, F4 hover | — | pass (`ℂ (literal)` box under the row) | `q2_tui_goalhover` |
| click on a const span → hover box | pass (`Real.rokickiDigit : ℕ → ℕ`, `(const) defined in Defs.lean:58`, doc) | — | `q2_iv_hover_const.crop` |
| hover on `ℕ` | pass (`Nat : Type`, Prelude.lean:1357) | — | `q2_iv_hover_nat.crop` |
| Enter on a const → definition | project const: opens `Defs.lean:58` (editable, workspace file); core const: `Prelude.lean` `[read-only]`, `(read-only file; no engine)` | — | `q2_iv_enter_jump`, `q2_iv_jump_core` |
| GUI mouse-rest hover | pass (box shown after resting on `ℕ`) | — | `q2_iv_mouse_rest` |
| `Goals accomplished ✓` | pass (Chi4 54:37, green) | — | `q2_iv_wider` |
| coloured spans (theme slots) | pass (const yellow, local blue, literal green, keyword) | pass | `q2_c4_goal`, `q2_tui_goalhover` |
| selected row with spans | readable | **patchwork of per-span backgrounds (teal / grey / blue blocks) in both shells** QA6-220 | `q2_iv_hover_const.crop`, `q2_tui_goalhover.crop` |
| Cmd-K Cmd-P pin (QA6-105) | pins; **message says `(Ctrl-K Ctrl-P unpins)`** QA6-217 | — | `q2_reg_cmdk_p_msg.crop` |
| `⌖ ‖` buttons | see §4 (QA6-209) | — | — |
| Ctrl-Alt-Left/Right width (QA6-110) | pass (`Infoview width 48`, then `32`) | — | `q2_iv_wider`, `q2_iv_narrower` |
| 400x300 window | infoview keeps 32 of 50 columns, the editor shows 8 characters per line QA6-221 | — | `q2_tiny` |
| huge window (1700x1050 → 195x44, the display's max) | pass | — | `q2_huge` |
| stale marker while busy | pass (`(updating…)` while re-elaborating); stays forever after a fatal crash (QA6-215) | — | `q2_overflow` |
| `-` before `⊢` on goal rows | intended goal-diff marker (below) | same | `q2_bc_symbol_pick.crop`, `q2_iv_paused` |
| wheel then keyboard, drag width, `IDEIL_INFOVIEW_AUTO=off`, read-only tab | not rerun (PASS-1 pass, no change since) | — | — |

The `-` (GUI `–`, red) before `⊢` / a hypothesis is intended: it is Lean's goal diff (`isRemoved`: this goal or
hypothesis is removed by the tactic at the cursor; `+` green for inserted), `Infoview.goalLines` `mark`, present since
P5. It shows on `⊢ a < d` before `linarith` and on `⊢ 0 < x ^ 2` before `sorry`. Not filed; it has no legend or hover,
so a short note in the docs would help.

## 6. Status bar states

| state | seen | where |
|---|---|---|
| `supervised ✓`, `supervised ⟳`, `supervised ⟳ L42`, `(pid N) rss=NM`, `supervised ✗` | all | §1 |
| `external ✓ [v4.34.1]`, `external ✓` (eval guard), `embedded ✓` | all | §1 |
| crash / `restarted at N MB` notes | `engine error: worker exited (exit code 137) (restarting in 1 s)`, `(Ctrl-R restarts)`, `worker restarted at 2080 MB` / `5554 MB` | §1 |
| check badge | `check: -`, `- (unsaved)`, `running`, `con-leche ✓ N (ms)`, `n/a`, `n/a (supervised)`, `n/a (external)`, `declined` (loop.lean); `partial` not reached | §1, §2 |
| fixes count | `1 fix (Cmd-.)`, `2 fixes (Cmd-.)` | `q2_chrome_off`, `q2_panel` |
| branch | `⑂ main` in the Rokicki clone, absent in non-git dirs | `q2_chi4_open` |
| 80/100/120/200 columns | QA6-213 at 80 (both shells); 100–200 fine | `q2_status_*` |

## 7. Regression spot checks (F-1)

| check | result | evidence |
|---|---|---|
| Cmd-Q twice quits a dirty session (QA6-101) | pass (every instance in this pass) | `ps` |
| Cmd-K Cmd-P pins (QA6-105) | pass (message wording QA6-217) | `q2_reg_cmdk_p_msg.crop` |
| Alt-` leaves no stray backtick (QA6-103) | no backtick, but **the next vowel is composed: `echo hi` → `ècho hi`, `zsh: command not found: ècho`** (the dead-key caveat of F-1, hit on the first command) QA6-206 | `q2_reg_altgrave_e.small` |
| terminal copy / paste (QA6-107) | Cmd-V paste: pass. **Drag over output selects nothing, Cmd-C leaves the clipboard unchanged, the context menu has no Copy** (chrome on and off; the same `mac-drive.sh drag` selects text in the editor) QA6-205 | `q2_term_drag_nosel`, `q2_term_drag_nosel_chromeoff`, `q2_term_cm_nocopy.crop` |
| 2 MB paste in the TUI (QA6-A10) | pass: `test_fa -k big_paste` 0.35 s | — |

## 8. What felt wrong as a Lean user

- Opening the Comparator's `Challenge.lean` (one `import Mathlib`) never settles: the status flickers between `⟳` and
  `✓` forever, the fan spins, the `sorry` mark comes and goes (QA6-201). `import Mathlib` is the most common header
  there is.
- The kernel check badge silently gives up on two of the six Rokicki files (`n/a (supervised)`), so those files never
  get `✓✓` (QA6-202).
- The `✓` marks sit on the docstring, two or three lines above the `theorem`, while errors sit on the theorem line; on a
  file with long docstrings it looks like the marks belong to the previous declaration (QA6-211).
- After an error in one lemma, every later lemma that uses it gets a yellow `?` with no message anywhere (QA6-212).
- Maximise on the panel made my terminal disappear with a message that contradicts itself ("needs at least 12 rows
  (now 40)") (QA6-203).
- Clicking the folder in the breadcrumbs gives "No matching files" (QA6-204); I still cannot copy a `lake build` error
  out of the terminal (QA6-205); the first command after Alt-` starts with `è` (QA6-206).
- The IDE uses a quarter of a core while doing nothing (QA6-207).
- A runaway `#eval` I deleted kept burning a core under a green `✓` (QA6-208).
- `𝓝` (neighbourhood filter, everywhere in Mathlib analysis) is a filled box in the editor (QA6-214).
- Good: kill -9 of the worker recovers by itself in ~3 s; header edits re-import in ~2 s; the parent process stays at
  ~70 MB (TUI) / ~200 MB (GUI) for 30 minutes; hover and Enter on goal terms are genuinely useful; the error lens and the
  orange progress bar read well.

## 9. Prioritised bug list

1. QA6-201 P1 — RSS watchdog respawn loop when the post-import RSS is above `IDEIL_WORKER_MAX_RSS_MB` (every `import Mathlib` file at the default 4096).
2. QA6-202 P2 — The watchdog kills the worker during the on-open kernel check: `check: n/a (supervised)` on CharacterSums/EulerProduct.
3. QA6-203 P2 — Panel `⤢` with 2+ tabs hides the panel; Problems/terminal cannot be reopened ("needs at least 12 rows (now 40)").
4. QA6-204 P2 — Breadcrumb folder click → quick open `Check/` → "No matching files"; `/` in quick open never matches.
5. QA6-205 P2 — Terminal drag-select / Cmd-C still does not work with real input (QA6-107 regression).
6. QA6-206 P2 — Alt-` dead key composes the next typed vowel (`ècho`).
7. QA6-207 P2 — GUI idles at 22–32 % CPU.
8. QA6-208 P2 — Deleted runaway `#eval` keeps the worker at 100 % CPU under `supervised ✓`.
9. QA6-209 P3 — Infoview `‖` (pause) ignores a click while the editor has focus.
10. QA6-210 P3 — Dirty tab `×` clicked twice never closes (prompt repeats).
11. QA6-211 P3 — Declaration marks on the docstring line instead of the declaration line.
12. QA6-212 P3 — `?` on declarations that only depend on an errored declaration.
13. QA6-213 P3 — Status bar clipped at 80 columns (both shells) and with the pid tail at 140 columns.
14. QA6-214 P3 — `𝓝` and (sometimes) `⤢` render as filled boxes in the GUI.
15. QA6-215 P3 — Stack overflow message is a stack frame; infoview stuck at `(updating…)` after the crash.
16. QA6-216 P3 — Eval guard hint says "keeps embedded" under the supervised default.
17. QA6-217 P3 — GUI pin message says Ctrl-K Ctrl-P.
18. QA6-218 P3 — OUTLINE `(no symbols yet)` forever on external/read-only tabs; `[ Restart File ]` on read-only tabs.
19. QA6-219 P3 — No error lens for an error whose start line is cut by `»`.
20. QA6-220 P3 — Selected infoview row with spans is a patchwork of backgrounds.
21. QA6-221 P3 — Infoview keeps its width in a narrow window; the editor gets 8 columns.
22. QA6-222 P3 — Breadcrumb symbol pick preselects the first symbol, not the current one.
