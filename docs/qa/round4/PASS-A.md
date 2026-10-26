# QA pass A (QA6-A): every existing feature, real app + TUI

Build: `claude/ideil-research-scope-az6yia` at `60d9bb7`, `/Applications/IDEIL.app` as installed from that
tree (23:14), macOS 26 Retina, Lean 4.35.0. GUI driven with real input (`scripts/mac-drive.sh`: Quartz
keys/mouse, System Events `keystroke`, `screencapture -l`), one scripted repro with `scripts/gui-drive.sh`;
TUI driven with `tests/harness` (`H` = `node tests/harness/cli.mjs`). Time box 120 min, solo, no code changed.

Files: `/tmp/qa6/proj` = copies of `tests/fixtures/*.lean` + `Ideil/UI/View.lean` + `Ideil/Engine/Embedded.lean`
+ `blob.bin` (3 KB of `/bin/ls`) + `.hidden/h.lean` + `sub/deeper/a_really_long_…_forever.lean`;
`/tmp/qa6/lp` = copy of `tests/fixtures/lakeproj`; `/tmp/ideil-preflight-mathlib/Check/Basic.lean` (present,
opened read only, not saved); `/Users/eric/Documents/GitHub/Rokicki-s-Constant/RokickiConstant/Defs.lean`
(not saved). Evidence: `docs/qa/round4/shots/` — `a*.png` real-app window captures (`*.small.png` scaled,
`*.crop.png` crops), `qa6_*.png` gui-drive shots, `t_*.txt` TUI text dumps. PNGs are git-ignored.

Result: **GUI 46 scenarios run, 37 pass / 9 fail; TUI 24 run, 20 pass / 4 fail.** 14 bugs filed
(`docs/qa/BUGS.md`, "Round 3: QA pass A (QA6-A)"): 4 × P1, 6 × P2, 4 × P3.

## 1. Edit, undo, tabs, clipboard

| id | what | app | TUI | evidence |
|---|---|---|---|---|
| E1 | Type ` -- hello world`, pause 1.2 s, type ` again`; Cmd-Z | pass: only ` again` undone, 2nd Cmd-Z the rest; Cmd-Shift-Z and Cmd-Y redo | pass (`13_undo_grouping` behaviour) | `a02_typed`, `a03_undo1` |
| E2 | Paste (`pbcopy` ` -- αβ⟨x⟩ ∀ 🎉 中文`), Cmd-Z | pass: one step | — | file tail after save |
| E3 | Fast typing burst (one System Events `keystroke` of 36 chars) | **fail: only the first 16 chars arrive (QA6-A04)** | pass (20 ms/char) | `a13_type`, `a14_typeN` |
| E4 | 100 × Ctrl-Z then 100 × Ctrl-Y in one write | — | pass ("Nothing to undo/redo", no hang) | harness |
| E5 | Paste 2.1 MB (40 000 lines) bracketed | not run (A04 makes GUI paste via clipboard the only path; Cmd-V of 10 k chars via `pbcopy` pass) | **fail: 30 s frozen, 31 CPU s (QA6-A10)**; undo of it instant | `proc` output |
| E6 | Open 12 files from the tree; overflow `‹ ›` markers; `[13/13]` | pass | pass (`12_tabs`) | `a06_tabs12` |
| E7 | Cmd-W on a dirty tab | pass (asks), but text says `Ctrl-W again closes` (QA6-A02) | pass | `a08_closedirty` |
| E8 | Binary `blob.bin` click | pass: dim in tree, "Not opened: blob.bin is not UTF-8 text" | — | `a07_binary` |
| E9 | Shift-Home + Cmd-C → `pbpaste`; double click word; triple click line; drag 3 lines | pass (triple-click copy has no trailing newline) | — | `a04_drag` |
| E10 | Unicode rendering of `wide.lean` (CJK), emoji, `pₖ` | **fail: drawn as `?` (QA6-A01)** | pass | `a05_wide`, `a57_rokicki` |
| E11 | External edit then Cmd-S | pass: "File changed on disk… Ctrl-S again overwrites" (Ctrl named, reload needs quit) | — | `a40_mtime` |
| E12 | Delete file on disk, edit, save | pass: file recreated, "Saved" | — | `a41_deleted` |
| E13 | chmod 444, save | pass: "Save failed: permission denied (error code: 13)" | — | `a42_ro` |
| E14 | Non-UTF-8 `latin1.lean` | not reached in the GUI (F5 did not list it, QA6-A09); after palette refresh it is listed | — | `a45_refresh` |
| E15 | Cmd-Q with 3 dirty tabs; close button twice | pass (asks once; second press quits and discards all three without naming them, QA6-A14) | — | `a49_cmdq`, `a50_closebtn` |

## 2. Language editing

| id | what | app | TUI | evidence |
|---|---|---|---|---|
| L1 | `\to`+Space, `\alpha` (eager), `\<>` → `⟨⟩` cursor inside, `\bet` + 2 BS → `\b` pending, Esc, `\l`+Tab | pass (completion popup opens on top of a pending `\b`, noise) | pass (harness `type` turns `\t` into Tab: send `\` as its own key) | `a15_abbrev_pending` |
| L2 | Enter after `:= by`, after `def f :=`, after `· exact hq` | pass (after `·` the new line keeps 2, not 4) | — | file content |
| L3 | Cmd-/ on line and on a 3-line selection, again, Cmd-Z | pass (comment at column 0, not at the indent) | — | file content |
| L4 | Cmd-D duplicate, Alt-Up, Home toggle | pass | — | file content |
| L5 | Cmd-F `exact` 1/2; Cmd-F again = replace row; `apply` + Alt-Enter replace all; one Cmd-Z restores both | pass | pass (palette) | `a19_find2`, `a20_smartcase` |
| L6 | Cmd-H (documented Replace) | **fail: hides the app (QA6-A05)** | n/a | `a18_replace` |
| L7 | Cmd-F reopened: old query kept with the cursor at the end, typing appends (`exactExact`) | usability | — | `a20_smartcase` |
| L8 | F10 problems (8 rows, all files), F8/Shift-F8 wrap, click + Enter on `unsolved.lean:1:53` | pass (cross-file jump) | pass | `a21_problems`, `a23_problem_jump` |
| L9 | Completion: auto after `Nat.su`, Ctrl-Space, Down+Tab accepts `succ`, Esc | pass | pass | `a32_compl_auto`, `a34_ctrlspace` |
| L10 | Cmd-Space (documented Trigger Completion) | **fail: opens Spotlight (QA6-A07)** | n/a | `a33_cmdspace` |
| L11 | Enter right after typing `Nat` (popup open) | accepts the completion, no newline (`q (a : NatNat) y`) — expected VS Code behaviour, surprising with auto-popup | — | — |

## 3. Navigation and panes

| id | what | app | TUI | evidence |
|---|---|---|---|---|
| N1 | F1 palette, all 59 commands run from the TUI palette | GUI opens, shows Cmd keys | pass: every command runs or says "Not available yet" (`File: New File`) | `a24_palette`, `t_palette_all.txt` |
| N2 | Cmd-P fuzzy `okl`, `type_e`, `nav`, `latin` | pass (stale list until refresh) | pass | `a09_quickopen`, `a44_latin_qo` |
| N3 | Cmd-G `5` preview then Enter | pass | pass | `a16_gotoline` |
| N4 | F4 hover (in file; Mathlib `le_antisymm`, raw `*import …*`) | pass | pass ("Not available with the external engine" on Rokicki external) | `a25_hover`, `a55_hover_ml` |
| N5 | F12 in file, into Init (`Nat.succ` → `Prelude.lean:1371` read-only), into Mathlib (`le_antisymm` → `Order/Defs/PartialOrder.lean:187`), `Injective` → `Init/Data/Function.lean:53`; Alt-Left back | pass, **but every F12 / Shift-F12 writes `screenshotNNN.png` into the file's directory (QA6-A08)** | pass | `a26_def`, `a27_def_init`, `a54_mathlib_def`, `a56_def_ml` |
| N6 | Typing in a read-only target | pass: "Read-only file: edits are disabled" | — | `a28_ro_type` |
| N7 | Shift-F12 references (5), F2 rename prefilled + selected → one Cmd-Z | pass | pass | `a29_refs`, `a30_rename` |
| N8 | Tree: expand, click opens, dirty `●`, `.hidden` listed, binary dim | pass; `●` leaves a pixel sliver after it clears (QA6-A03) | pass | `a09_dot`, `a11_dot` |
| N9 | F5 refresh | **fail in GUI (QA6-A09)**; palette "Sidebar: Refresh" works | pass ("Sidebar refreshed") | `a43_latin1`, `a45_refresh` |
| N10 | Ctrl-B with one tab and no infoview | **fail: vertical line left across the text (QA6-A12)** | pass; at 80 cols "Sidebar needs at least 100 columns" | `qa6_nosidebar.png` |
| N11 | Infoview: goals on `ok.lean`, `unsolved.lean`, Mathlib (`inst✝`, `h₁`), "No goals at cursor", auto-show, read-only "(read-only file; no engine)" | pass | pass | `a53_f9again`, `a23_problem_jump` |
| N12 | Infoview F9 on a fresh Mathlib window | first F9 showed nothing, second showed it (not reproduced by script on `nav.lean`, `qa6_f9_once.png`) | — | `a52_mathlib_goal`, `a53_f9again` |
| N13 | F7 build on lakeproj (`Bad.lean` error), F8 opens `Bad.lean:6:9` | — | pass | `t_build_f8.txt` |

## 4. Engine, chrome, windows

| id | what | app | TUI | evidence |
|---|---|---|---|---|
| G1 | `pkill -f 'ideil-engine --serve'` | pass: `supervised ×` + "worker exited (exit code 143) (restarting in 1 s)", then `✓` with a new pid | — | `a46_killed_status`, `a47_recovered` |
| G2 | `big50k.lean` (50 001 lines) | pass: "50001 lines > IDEIL_EMBEDDED_MAX_LINES=10000: using the external engine", `external ✓`, typing at the end works | — | `a48_big50k` |
| G3 | `#eval double 21` | pass: `info: interp: 42` | pass | `a02_typed` |
| G4 | con-leche badge after save | **fail: same `✓ 26 (67 ms)` on files with errors after a tab switch (QA6-A06)** | same (`✓ 1279` on `Bad.lean`) | `a21_problems`, `t_build_f8.txt` |
| G5 | Rokicki (v4.34.1) default engine | **fail: not routed to external; `supervised ✓ [v4.34.1]` + "incompatible header" on every import (QA6-A11)** | same | `a57_rokicki`, `a58_rokicki_err` |
| G6 | Rokicki with `IDEIL_ENGINE=external` | — | pass: `external ✓ [v4.34.1]`, F4 "Not available with the external engine" | `t_rokicki_external.txt` |
| G7 | Engine kill / respawn on tab switch (pid changes) | pass | pass | status bars |
| G8 | Cmd-= ×2, Cmd-- ×3, Cmd-0 with sidebar + infoview | pass (all panes scale) | n/a | `a35_zoomin`, `a36_zoomout` |
| G9 | Title `ok.lean • — IDEIL` when dirty | pass | — | `a02_typed` |
| G10 | Resize storm (12 corner drags), tiny 42×8, back to 140×40 | pass (no crash; side panes hide at 42 cols) | 2×2, 1×1, 40×12, 300×80 pass; stale sidebar message (QA6-A13) | `a38_tiny`, `a39_restored` |
| G11 | Recovery copy after 2 s, `kill -9`, "Restore from Recovery Copy" | (app run with `IDEIL_RECOVERY=off`) | pass | harness |
| G12 | Status bar at 80/100/140/300 | pass (drops `F1 help`, then `pid/rss`) | pass | — |

Not covered (time box): Cmd-click with real modifiers (mac-drive has no modifier click), infoview pin/collapse by
mouse in the GUI, spam F6, hover while busy, `IDEIL_ENGINE=embedded`, `Heavy.lean`, Alt-1..9.

## 5. What felt wrong as a Lean user

- I typed `example (a b : Nat) : a = a` with a text-expansion/fast keystroke and got `example (a b : N`: losing keystrokes silently is the worst kind of editor bug (A04).
- The documented Mac keys Cmd-H and Cmd-Space are taken by macOS: Replace hid the whole app, completion opened Spotlight (A05, A07).
- Go to definition left 700 KB `screenshotNNN.png` files next to my Lean sources (A08); in a git project they show up in `git status`.
- My real Mathlib project on v4.34.1 opens with a green `✓` and errors on every `import`; the fix ("use --engine external") is a CLI flag a GUI user cannot pass (A11).
- The `con-leche ✓` badge is the previous file's result, so a file full of errors can look kernel-checked (A06).
- Chinese comments and emoji are `?` in the GUI while the TUI draws them (A01).
- GUI messages still say Ctrl-W/Ctrl-Q/Ctrl-S; "Ctrl-Q, then reopen, reloads" is the only way to reload a file changed on disk.
- Quick open and the tree go stale (new files invisible) until the palette refresh, and F5 does nothing in the app (A09).
- Comment toggle puts `--` at column 0 instead of at the indentation; Cmd-F reopens with the cursor after the old query.
- Pixel crumbs (old `●`, old infoview text, the sidebar's line) stay until Cmd-L (A03, A12).

## 6. Prioritised bug list

1. QA6-A04 P1 — GUI drops typed characters beyond 16 per frame.
2. QA6-A05 P1 — Cmd-H (Replace) hides the app.
3. QA6-A08 P1 — F12 / Shift-F12 write raylib screenshots into the project.
4. QA6-A11 P1 — v4.34.1 project not routed to the external engine; status `✓` while every import fails.
5. QA6-A06 P2 — con-leche badge stale across tabs.
6. QA6-A07 P2 — Cmd-Space opens Spotlight.
7. QA6-A10 P2 — 2 MB paste freezes the TUI for 30 s.
8. QA6-A01 P2 — CJK, emoji, `ₖ` drawn as `?` in the GUI.
9. QA6-A09 P2 — F5 does not refresh the tree / quick open in the GUI.
10. QA6-A12 P2 — stale vertical line after Ctrl-B (one tab, no infoview).
11. QA6-A02 P3 — GUI messages name Ctrl keys.
12. QA6-A03 P3 — glyph residue after text shrinks.
13. QA6-A13 P3 — TUI stale "Sidebar needs at least 100 columns" message.
14. QA6-A14 P3 — quit/close confirmation does not name the dirty files; second press discards all.

Side note for the orchestrator: when Cmd-H hid IDEIL during L6, the following `type apply` went to the
frontmost app (the Claude Code terminal); its prompt may hold a stray `apply`.
