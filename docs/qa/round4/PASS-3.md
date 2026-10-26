# QA pass 3 (QA6-3): search and replace, git marks, diff view, Comparator audit, code actions, goal hover

Build: `claude/ideil-research-scope-az6yia` at `e5e247e`, `lake build --wfail` (274 jobs) + `lake build ideil-gui`
green, `bash scripts/bundle-app.sh --install` (tail: `== installed /Applications/IDEIL.app`, `bundle-app: OK
…/dist/IDEIL.app`, 353 MB). macOS 26 Retina, Lean 4.35.0. GUI driven with real input through `scripts/mac-drive.sh`,
`IDEIL_PID` pinned to every instance (launched with `open -n --env IDEIL_CONFIG=off --env IDEIL_RECENT=off --env
IDEIL_RECOVERY=off -a /Applications/IDEIL.app <file>`; no other IDEIL instance was running). TUI through
`tests/harness` (`IDEIL_HARNESS_PORT=47913`). Solo, no product code changed. Wall clock 11:29–13:15.

Files: `/tmp/qa9/rok` = `rsync -a --exclude .lake` copy of `~/Documents/GitHub/Rokicki-s-Constant` with `.lake`
symlinked to the original (the original repo was only read; its `git status` is still the three files
`lake-manifest.json`, `lakefile.toml`, `lean-toolchain`). In the copy: one commit of those three files, then one with
`blueprint/RokickiBlueprint/RokickiConstant.lean` converted to CRLF (`-text` in `.git/info/attributes`),
`RokickiConstant/Defs.lean` without a final newline, and a binary `data.bin` containing `oddPrime_strictMono`.
`/tmp/qa9/gr` = a small repo with a rename, an unmerged file, a deletion, an added file and a modified file;
`/tmp/qa9/norepo` = a folder without git. Evidence: `docs/qa/round4/shots/q3_*.png` (git-ignored).

Result: **10 new bugs** (QA6-301..310): 2 × P1, 2 × P2, 6 × P3. QA6-214 reproduced (𝓝 box), QA6-209 not reproduced.
The core of each feature works (search, replace with exact disk edits, git marks and glyphs, diff view, audit
verdicts for every broken-solution case, every code action kind, goal hover); the failures are in the audit's
handling of an engine that is not ready or a pair that is not there, where it shows a green ✓.

## 1. Find in Files / Replace in Files (U5)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| Cmd-Shift-F, `rokickidigit` (lower case) | smart case: all case variants | pass: `Search (42)`, same count as `grep -o -i` (42) | — | `q3_search_*` |
| `RokickiDigit` | case-sensitive: 0 | pass: `No results for RokickiDigit` | — | `q3_search_RokickiDigit_` |
| `Nat` | 102 (`grep -o`) | pass: `Search (102)`, both matches on one line are separate rows, match highlighted | — | `q3_search_R` (holds the `Nat` run) |
| `[k]+ (` (regex-looking) | literal: 0 | pass: `No results` (literal search) | — | `q3_search__k_____` |
| `ℝ`, `∑` | 137 / 126 | **cannot be entered**: Cmd-V / Ctrl-V do nothing in the box, `\R ` is not expanded (QA6-304) | pass: bracketed paste, `Search (137)`, `Search (126)` (= grep) | — |
| `e` (17 376 matches) | cap 2000 | — | `Search (2000+)`; the list stops at `BinaryExpansion.lean:181:14` with no truncation row (QA6-310) | — |
| `.lake/` never searched, binary skipped | | pass: counts equal `grep --exclude-dir=.lake`; `data.bin` (NUL, contains `oddPrime_strictMono`) never listed | pass | — |
| rows: Up/Down + Enter, one click | jump, nav push | pass: Enter on row 4 opened `Chi4.lean:62`, click on a row jumps | pass (Enter jumps) | — |
| Ctrl-K Ctrl-F (TUI), Alt-Shift-F | box | pass (chord must be two separate key events in the harness) | pass | — |
| Replace `oddPrime_strictMono` → `…Q`, EulerProduct.lean open and dirty, Chi4 open | prompt, exact edits | pass: `Replace oddPrime_strictMono in files with`, then the confirmation; disk: `git diff --stat` = exactly 3 files (CharacterSums 3 lines, Defs 1, blueprint RokickiConstant 1), every changed line only the identifier; CRLF kept (`file`: `with CRLF line terminators`, `--ignore-cr-at-eol` same stat), Defs still has no final newline; the two open buffers changed (not saved), one Cmd-Z per buffer reverts it; search re-run `Search (8)` | — | `q3_replace_before`, `q3_replace_step1`, `q3_replace_confirm`, `q3_replace_done` |
| Replace with a previous search | | works, but Replace in Files never asks for the query when a search was made: it silently reuses it (`Replace chi4_oddPrime in files with`) — I replaced the wrong identifier on the first try (usability note) | — | `q3_replace_prompt` |
| replace while a search runs | refused | not exercised: every search on this project finished in < 1 s | — | — |

## 2. Git marks (U6)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| edit + save on `EulerProduct.lean` (modify 107, insert after 115, delete 121) | ` M`, gutter = `git diff -U0` (`@@ -107 +107`, `@@ -115,0 +116`, `@@ -121 +121,0`) | pass: tree ` M` (dim `•` on the folder), `▎` at 107 | `⑂ main` in the status | `q3_git_gutter` |
| new file `QaNew.lean` + F5 | ` ?` | pass | — | `q3_git_untracked` |
| Git: Commit… | commit, marks clear | pass: `git log` shows `qa9 commit from IDEIL`, marks gone, `QaNew.lean ?` stays; message is only `Committed:` (QA6-306) | — | `q3_git_commit` |
| Git: Stash and back | | pass: `Git stash: Saved working directory and index state WIP on main…`, the open buffer reloaded; `git stash pop` in the terminal restored it | — | `q3_git_stash` |
| `git checkout -b qa9-branch` in the terminal | `⑂ qa9-branch` | after F5 only (QA6-307) | — | `q3_git_branch`, `q3_git_branch2` |
| detached HEAD + external `sed` edits + F5 | `HEAD@<sha>`, marks | pass: `⑂ HEAD@c170035`; Defs `▔` (red) on line 20 for the `sed '20d'` deletion | — | `q3_git_detached` |
| rename, conflict, added, modified (`/tmp/qa9/gr`) | `R ! A M` | pass: `A2.lean R`, `B.lean M`, `C.lean !`, `E.lean A` in their colours | — | `q3_git_glyphs` |
| `IDEIL_GIT=off` | no marks, commands say so | pass: no marks, no branch, `Git is off (IDEIL_GIT=off, or git was not found)` | — | `q3_git_off` |
| non-repo folder | no marks, message | pass: `Not in a git repository` | — | `q3_git_norepo` |

## 3. Diff view (U7)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| Git: Diff with HEAD on a modified file | side by side, read-only, no engine | pass: left HEAD / right buffer, red/green backgrounds, `~` gutter + right-hand numbers, `EulerProduct.lean ⇄ HEAD: 1 row differ (Esc closes)`, status `[read-only] … engine: - (read-only)`, infoview `(read-only file; no engine)`, tab menu = `Close Cmd-W` only, Esc closes | — | `q3_diff_head`, `q3_diff_head_change` |
| next change | F8 / some key | none (QA6-308) | — | — |
| `CharacterSums.lean` + 2000 inserted lines | aligned | pass: `2000 rows differ`, the 2000 rows `+` from line 50, the rest aligned | — | `q3_diff_insert2000` |
| 2100 lines with 1890 changed (over the LCS cap) | truncated behaviour | pass: `too large to align, compared line by line (1890 rows differ)`, positional pairing `~` | — | `q3_diff_overcap` |
| Compare: Active File with… identical file | no differences | pass: `B.lean ⇄ B2.lean: no differences`; breadcrumb odd (QA6-309) | — | `q3_compare_pick`, `q3_compare_identical` |
| synced scrolling | one buffer | pass by construction (PgDn moves both halves) | — | — |

## 4. Comparator audit (U7) — supervised engine, real pair in the copy

| step | expected | GUI | evidence |
|---|---|---|---|
| Audit right after opening `Challenge.lean` | wait for both files | **`✓ Solution matches: 0 declarations, 0 sorry, axioms of -: none`** after ~15 s; the Solution tab had `unknown module prefix 'RokickiConstant'` (QA6-301, QA6-302); re-running the audit after 2 min gives the same | `q3_audit_early_false_pass` |
| Audit with `Solution.lean` opened first | verdict | pass: `✓ Solution matches: 2 declarations, 0 sorry, axioms of rho_irrational: Classical.choice, Quot.sound, propext`, rows `rho definition 28 ✓`, `rho_irrational theorem 32 ✓`, diff tab `Challenge.lean ⇄ Solution.lean`; about 20 s (each tab switch respawns the worker and re-imports Mathlib: 5.7–7.2 GB) | `q3_audit_solution_first` |
| Enter on a row | jump into the Solution | pass: `Solution.lean:32` (docstring line of `rho_irrational`) | — |
| (a)+(b) statement `Irrational rho ∨ False` + `axiom myAx : False` used | type mismatch + extra axiom | pass: `✗ Solution differs: type mismatch: rho_irrational; extra axioms: myAx (in myAx)`, row `✗ type differs: Irrational rho ∨ False`, `myAx axiom ✗ helper, extra axioms: myAx` | `q3_audit_type_axiom` |
| (b) axiom only | extra axiom | pass: `extra axioms: myAx (in rho_irrational); myAx (in myAx)` | `q3_audit_axiom_only` |
| (c) `sorry` in the proof | sorry count | pass: `✗ Solution differs: 1 sorry (rho_irrational)`, `✗ uses sorry` | `q3_audit_sorry` |
| (d) rename to `rho_irr` (+ sorry) | missing/renamed | pass: `missing: rho_irrational (renamed to rho_irr?)` | `q3_audit_sorry_rename` |
| audit twice | cache | pass: the second run answers within 1 s, no new worker | — |
| (e) delete `Challenge.lean` | no-pair message | **diff of an empty Challenge, `✓ … 0 declarations`, rows `✓ helper`** (QA6-303) | `q3_audit_nopair2` |
| `/tmp/ideil-preflight-mathlib` | no pair | pass: first `Comparator: scanning the workspace for Challenge.lean / Solution.lean; run it again`, then `Comparator: no Challenge.lean with a Solution.lean next to it` | — |
| watchdog regression on Challenge.lean | one worker | pass: one worker pid (5.8 GB, 0 % CPU) for > 2.5 min | `ps` log in §8 |

TUI text for QA6-302 (Challenge opened first, then Solution):

```
error 1/1: unknown module prefix 'RokickiConstant'  No directory 'RokickiConstant' or file 'RokickiConstant.olean' in the search path entries:
    /Users/eric/Documents/GitHub/Rokicki-s-Constant/.lake/packages/aesop/.lake/build/lib/lean
    /Users/eric/Documents/GitHub/Rokicki-s-Constant/.lake/packages/batteries/.lake/build/lib/lean
IDEIL  Comparator/Solution.lean  [2/2]  Ln 6, Col 1  | supervised ✓ (pid 60204) rss=1367M | kernel: cpp | check: - | F1 help
```

## 5. Code actions (E3) — `RokickiConstant/QaActions.lean` (import Mathlib) in the copy

| step | expected | GUI | evidence |
|---|---|---|---|
| `exact?` on `a + b = b + a`, Alt-Enter | pick `Try this: …`, Enter applies, Cmd-Z reverts | pass: `Quick Fix (Enter applies, Esc closes)` with `Try this: exact Nat.add_comm a b  quickfix`; Enter → `exact Nat.add_comm a b`, `Goals accomplished ✓`; one Cmd-Z restores `exact?` | `q3_actions_exact_pick` |
| status `N fixes` / lightbulb | visible hint | neither visible on the `exact?` line (QA6-305); `✦` shows on the theorem line (Make implicit) | `q3_actions_line3` |
| `simp?`, Cmd-. | | pass: `Try this: simp only [List.append_nil]` | `q3_actions_simp` |
| `rw?` | | pass: `Try this: rw [Nat.left_distrib]` | `q3_actions_rw` |
| `decide` | (no suggestion expected) | `✓`, no actions | — |
| unused variable `m` | `_` prefix | pass: `Prefix unused variable `m` with `_`` (preferred) + `Make implicit: {n m : ℕ}`; applied → `_m`, warning gone | `q3_actions_unused` |
| `#guard_msgs` mismatch | update | pass: `Update #guard_msgs with generated message` → `/-- info: 3 -/` | `q3_actions_guard` |
| right-click → Quick Fix… | | pass once the answer is in (≈ 2 s after the cursor arrives); right-clicking at once shows the menu without it | `q3_actions_ctxmenu`, `q3_actions_ctxmenu2` |
| `exact?` that fails (ℝ goal), Alt-Enter right after typing | message | `No code actions here` at once (the elaboration was still running; nothing blocked, typing stayed responsive); after it finished the error `exact? could not close the goal` | `q3s_*` (scratch) |
| external engine | message | not exercised (no v4.34 project this pass) | — |

## 6. Goal hover and coloured spans (E2a/E2b) — `CharacterSums.lean` line 164 (`hC`, `hf`, `hg`, `hfg`, 1 goal)

| step | expected | GUI | evidence |
|---|---|---|---|
| span colours | per kind | pass: consts yellow-green, locals blue, sorts dim, keywords blue; long hypotheses wrap with indentation | `q3_hover_goals.crop` |
| click a const span + F4 | hover box | pass: `AnalyticOnNhd : (𝕜 : Type) → {E F : Type} → [inst : NontriviallyNormedField 𝕜] → …` cut with `…` at the box edge (no clipping past the pane) | `q3_hover_const` |
| `ℝ` | | pass: `Real : Type (const) defined in Basic.lean:36 (Mathlib.Basic.Real.Basic)` + doc | `q3_hover_R` |
| bound local `n` | | pass: `n : ℕ (local)` | `q3_hover_local` |
| mouse rest on `range` | | pass: `Finset.range : ℕ → Finset ℕ (const) defined in Range.lean:53` + doc | `q3_hover_mouse` |
| Enter on a const | read-only Mathlib tab | pass: `…/mathlib/Mathlib/Analysis/Analytic/Basic.lean:120` (`def AnalyticOnNhd`), breadcrumbs, `[read-only]`, `(symbols unavailable)`, Cmd-S → `Read-only file: edits are disabled` | `q3_hover_jump_mathlib` |
| hover while the engine is busy | stale note | inconclusive: my edit click also moved the cursor (line 150), so the goals changed for that reason; the previous hover box (`n : ℕ (local)`) stayed on screen while the selection was on another row until Esc. Retry in Q | `q3_hover_busy` |
| `Goals accomplished ✓` | | pass (end of a finished proof) | — |
| `𝓝` in `=ᶠ[𝓝 2]` | glyph | **filled box** in the editor and infoview (QA6-214 reproduced) | `q3_glyph_editor`, `q3_glyph_nhds.crop` |

## 7. Infoview checklist (quick pass; QA-1/QA-2 covered the rest)

| item | GUI | TUI (`unsolved.lean`) |
|---|---|---|
| F9 toggle, goals, `n goals` | pass (`1 goal` in `Chi4.lean:64`) | pass: `▾ Tactic state (2 goals)`, `▾ case left`, `▾ case right` |
| `Goals accomplished ✓` | pass | — |
| pin / unpin | pause `‖` from the editor focus pass (QA6-209 not reproduced) | Ctrl-K Ctrl-P: `[pinned]` stays at `Ln 2` while the cursor is on line 1; again → `Infoview unpinned` |
| read-only tab `(read-only file; no engine)` | pass (diff tabs, Mathlib tab) | — |
| hover on a goal term (F4, mouse rest) | pass (§6) | — |
| 40x12, 300x80 | — | 40x12: the infoview is hidden with no hint; 300x80 fine |
| stale marker while busy | not checked cleanly this pass (§6) | — |

## 8. F-2 regression spot checks

| check | result |
|---|---|
| watchdog on `Challenge.lean` | pass: one worker pid 56996 at 5.8 GB, 0 % CPU, for > 150 s |
| idle GUI CPU (CharacterSums, engine idle) | pass: 1.3–1.8 % (`ps -o %cpu`, 5 samples over 10 s; `top` 1.8 %) |
| deleted runaway `#eval loop 0` | pass: worker 78042 at 100 % replaced by 78348 (0 %) about 6 s after the line was deleted |
| terminal drag from the strip left of the body | pass: drag from column 25 → clipboard `copy-me-77` |
| Alt-` then `echo hi` | pass: `hi`, no stray characters |
| panel ⤢ with 3 tabs | pass: fills the window, the second click on ⤢ restores |
| quick open `Comparator/` | pass: `Comparator/Solution.lean`, `Comparator/Challenge.lean` |

Unexplained: GUI instance 73988 (CharacterSums/Chi4, after the panel ⤢ test) was gone a few minutes later; no
crash report under `~/Library/Logs/DiagnosticReports`, nothing in `log show`. Not filed (no repro); worth watching
in Q.

## What felt wrong as a Lean user

1. **The audit can say ✓ when it checked nothing** (QA6-301, QA6-303). For a tool whose only job is to say "this
   solution is honest", a green tick on 0 declarations is the worst possible failure; it happened on the most natural
   path (open the Challenge, run the audit). The verdict should require a non-empty Challenge and a Solution that
   elaborated without errors.
2. **Challenge first, then Solution breaks the Solution** (QA6-302): the error `unknown module prefix
   'RokickiConstant'` looks like a broken project, not like an IDE problem, and sends the user to `lake build`.
3. **No way to type `ℝ` into Find in Files in the GUI** (QA6-304); in a Mathlib project half of the useful queries
   contain a unicode symbol.
4. Audits are slow (~20 s on the real pair after both files were idle) because every tab switch respawns the worker
   and re-imports Mathlib; the audit tab-switches twice.
5. Code-action hints are invisible in the GUI (QA6-305); you have to know to press Cmd-. on the `Try this` line.
6. Replace in Files never shows the query step after a search, and the diff tab has no "next change".

## Bugs (priority order)

| ID | Pri | title |
|---|---|---|
| QA6-301 | P1 | audit shows `✓ Solution matches: 0 declarations` when it compared nothing |
| QA6-302 | P1 | worker started for Challenge.lean lacks the project's build dir; Solution then fails `unknown module prefix` |
| QA6-303 | P2 | audit with Challenge.lean deleted diffs an empty file and passes instead of "no pair" |
| QA6-304 | P2 | GUI quick-pick inputs ignore Cmd-V and `\` abbreviations (no unicode search) |
| QA6-305 | P3 | no visible fix hint on `Try this` lines in the GUI |
| QA6-306 | P3 | `Committed:` message is empty |
| QA6-307 | P3 | branch/marks stale after git commands in the integrated terminal |
| QA6-308 | P3 | no next/previous change in diff tabs |
| QA6-309 | P3 | diff-tab breadcrumbs wrong/reversed |
| QA6-310 | P3 | Find in Files cap has no truncation row |
| QA6-214 | P3 | (reproduced) `𝓝` draws as a box |
