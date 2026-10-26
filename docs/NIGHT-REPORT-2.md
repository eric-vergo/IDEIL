# IDEIL night report, round 2 (2026-10-25)

Written by package R at the end of round 2, for the morning read. The contract is
[`docs/PLAN-2.md`](PLAN-2.md); the designs are [`docs/plan2/`](plan2/); the timeline is
[`docs/NIGHT-LOG-2.md`](NIGHT-LOG-2.md); every deviation has a file in
[`docs/decisions/`](decisions/) (`WP2-*.md`, 21 files); QA round 3 is
[`docs/qa/round3/FINDINGS.md`](qa/round3/FINDINGS.md) and the bug table is
[`docs/qa/BUGS.md`](qa/BUGS.md). Round 1's report is [`docs/NIGHT-REPORT.md`](NIGHT-REPORT.md).

Machine: Apple M4 Pro, 24 GB, macOS 26.5 (Darwin 25.5), Lean 4.35.0, raylib 6.2. Round 2 ran
from `cdbfbc5` (Phase 0, 15:02 EDT) to `5dccc3d` (20:15 EDT, this report), 65 commits before this one.

## (a) Verdict

**Round 2 is done: all nineteen PLAN-2 packages before this one are merged (P2 and F1 each split
in two), and the final regression is green:** `qa.sh` (478
unit, 87 GUI stub, 126 pty), the engine suite (94, with Mathlib), purity, the bundle and every
other `mac-smoke.sh` step pass, and `scripts/mathlib-check.sh --reuse-preflight` passes in both engines after the orchestrator updated its key presses to round 2's F9/F7/Home (commits 94ac4f7 and the close-out commit; `tests/pty/test_mathlib.py` likewise, 2/2 OK). Every feature of the contract exists
in both the terminal `ideil` and `IDEIL.app` through the shared reducer and view, with an
automated check in at least one shell (section b). This morning the editor opened one file with no
selection, no clipboard, no colour beyond diagnostics, a plain-text goals pane and keys only. Now
you can, in the app or the terminal: open a Lake project and browse it in a file tree (on by
default in the app), work in tabs with mouse selection and the system clipboard, read Lean with
syntax and semantic highlighting and bracket matching, type `\alpha` → `α` with the vscode-lean4
abbreviation table, see goals in a VS Code-style infoview (hypotheses, `⊢`, +/- marks, pin,
collapse), jump with F12 / Cmd-click into your files, `Init` or Mathlib (library sources open
read-only), go back with Alt-Left, hover with F4 (or by resting the pointer in the app), list
references, rename in a file, browse the outline, get completion popups, find and replace, read
errors in a Problems panel and walk them with F8, and drive everything from a command palette (F1)
and quick open (Ctrl-P / Cmd-P). The app is sharp on Retina (cells from the font, 2x canvas),
zooms with Cmd-=/-/0, shows `•` for unsaved changes in its title, asks before the close button
discards edits, and writes a recovery copy 2 s after every edit, so even `kill -9` loses at most
two seconds (QA2-07 fixed). Wide characters now work (QA1-13 fixed) and Ctrl-H is Backspace
(QA2-08 fixed). QA round 3 found no P0 or P1 in 35 scenarios and a 20-minute soak; all its 17
findings and the user's three are fixed except QA5-17 (the embedded engine leaks ~0.4 GB per
header re-import), which is capped, not cured, and the math-alphanumeric half of QA5-04 (`𝔽` still
draws `?` in the app). The honest costs: the `#eval` guard now defaults to `warn`, so a runaway
`#eval` in the editor cannot be stopped (QA1-06), and the embedded engine still shares the
editor's process (QA1-02, QA5-17); the supervised child-process engine is the first next step.
Mouse hover, pointer shapes and zoom on a real screen have not been tried by a human yet (section
i).

## (b) Features

Every feature of PLAN-2, in both shells. "Test" names the main automated check: a pty scenario
(`tests/scenarios/NN_*.txt`), a unit check (`LeanTests/Unit.lean`), a GUI stub check
(`LeanTests/Gui.lean` / `LeanTests/GuiFeatures.lean`, quoted), or an engine check
(`tests/engine/run.sh`). GUI keys: Cmd acts as Ctrl, so every TUI key also works with Cmd.

| Feature | TUI | GUI | Key(s) | Where | Test |
|---|---|---|---|---|---|
| Mouse: click, drag, wheel, double/triple click | ✓ (SGR 1006) | ✓ | mouse | `Ideil/Term/Input.lean`, `IdeilGui/Mouse.lean`, `c/ideil_gui_input.c` | unit decoder cases; `10_focus_cycle`; gui "mouse decode", "step: double click" |
| Modifier keys (Shift/Alt/Ctrl on arrows, F-keys) | ✓ | ✓ | | `Ideil/Term/Input.lean`, `IdeilGui/Keys.lean` | unit `CSI 1;2A` etc.; gui "key mods" |
| Pane layout, focus cycle, per-pane scroll | ✓ | ✓ | F6 / Shift-F6 | `Ideil/UI/Layout.lean`, `Reduce.lean` | unit layout 80x24…40x12; `10_focus_cycle` |
| Truecolour / 256 / 16 colours, dark theme | ✓ | ✓ (rgb) | `IDEIL_COLORS` | `Ideil/Term/Ansi.lean`, `Ideil/UI/Theme.lean` | `QA3_truecolor_env`; gui "styleStr rgb idx italic" |
| Syntax highlighting (lexer) | ✓ | ✓ | | `Ideil/Lang/Lex.lean`, `Ideil/UI/Highlight.lean` | `29_highlight_colours`; unit lexer cases; gui "highlight: theorem keyword fg + bold" |
| Semantic token overlay | ✓ | ✓ | | `EngineBridge.lean`, `Engine/Embedded/Requests.lean` | unit "semantic overlay"; engine `--tokens` |
| Current line, bracket match, trailing whitespace | ✓ | ✓ | | `Ideil/Edit/Brackets.lean`, `View.drawEditorRow` | `30_current_line_bracket` |
| Wide characters (CJK, emoji) | ✓ | ✓ | | `Ideil/Term/Width.lean`, `Screen.lean` | `14_wide_chars`; gui "wide glyph plan order" |
| Tabs: open, switch, close with confirm, `*` dirty | ✓ | ✓ | Ctrl-W, Ctrl-PgUp/PgDn, Alt-1..9, click | `Ideil/UI/State.lean`, `Reduce.lean` | `12_tabs`, `F1b_QA4-02_tab_overflow`; gui "openFile: tab bar on row 0" |
| Engine follows the active tab | ✓ | ✓ | | `Ideil/UI/EngineBridge.lean` | `12_tabs_engine_follows`; unit "stale update dropped" |
| Selection (Shift-motion, drag, word/line click) | ✓ | ✓ | Shift-arrows, Ctrl-A | `Ideil/Edit/Buffer.lean`, `Reduce.lean` | `11_selection_clipboard` |
| Clipboard | ✓ (OSC 52 write, internal paste) | ✓ (system) | Ctrl-X/C/V | `Platform` in `Ideil/UI/App.lean`, `c/ideil_gui_input.c` | `11_selection_clipboard`; gui "ctrl-v pastes the platform clipboard" |
| Undo grouping (typed runs, 1 s gap) | ✓ | ✓ | Ctrl-Z / Ctrl-Y | `Ideil/Edit/Undo.lean` | `13_undo_grouping`, `F1b_QA5-07_undo_to_saved_clean` |
| Command palette, key reference entry | ✓ | ✓ | F1 (GUI Cmd-Shift-P) | `Ideil/UI/Commands.lean`, `QuickPick.lean`, `Fuzzy.lean` | `20_palette`, `04_help_overlay`; gui "loop: F1 draws the palette" |
| Go to line | ✓ | ✓ | Ctrl-G | `QuickPick.lean` | `21_goto_line` |
| Quick open (files, `>` commands, `@` symbols, `:` line), recent files | ✓ | ✓ | Ctrl-P | `RunTree.lean`, `Ideil/Project/Tree.lean` | `39_quick_open` |
| Ctrl-H is Backspace (QA2-08) | ✓ | (GUI: replace) | Ctrl-H | `Ideil/Term/Input.lean` | `22_ctrl_h_backspace` |
| Auto-indent, Home toggle | ✓ | ✓ | Enter, Tab, Home | `Ideil/Edit/Indent.lean`, `LineOps.lean` | `23_auto_indent`, `26_line_ops_home` |
| Comment toggle | ✓ | ✓ | Ctrl-/, Ctrl-K Ctrl-C/U | `Ideil/Edit/Comment.lean` | `24_comment_toggle` |
| Word motion and word delete | ✓ | ✓ | Ctrl-Left/Right, Esc b/f, Alt-Backspace, Alt-D | `Ideil/Edit/Words.lean` | `25_word_motions` |
| Duplicate / move line | ✓ | ✓ | Ctrl-D, Alt-Up/Down, Ctrl-Shift-Up/Down | `Ideil/Edit/LineOps.lean` | `26_line_ops_home` |
| Unicode abbreviations (1865, vscode-lean4 table) | ✓ | ✓ | `\alpha` etc. | `Ideil/Edit/Abbrev.lean`, `AbbrevTable.lean` | `27_abbrev_alpha`, `28_abbrev_eager_space_tab`; gui "loop: \\alpha becomes α" |
| Find / replace (smart case, replace all one undo) | ✓ | ✓ | Ctrl-F (twice = replace; GUI Cmd-H), F3/Shift-F3, Alt-Enter | `Ideil/UI/Find.lean`, `RunPanel.lean` | `31_find_bar`, `32_replace_all`, `F1b_QA5-13_find_count_once` |
| Bottom panel: Build / Problems / References | ✓ | ✓ | F7, F10 | `Ideil/UI/Panel.lean` | `33_problems_panel`; gui "loop: F10 shows the problems panel" |
| Next / previous problem | ✓ | ✓ | F8 / Shift-F8, Ctrl-E | `RunPanel.lean` | `34_diag_next_prev` |
| Navigation stack | ✓ | ✓ | Alt-Left/Right, Ctrl-O | `Ideil/UI/Nav.lean` | unit nav stack; `40_goto_definition` |
| Infoview (sections, `⊢`, +/- marks, collapse, pin, auto-show) | ✓ | ✓ | F9 (GUI Cmd-Shift-Enter), Ctrl-K Ctrl-P | `Ideil/UI/Infoview.lean`, `Engine/Embedded/Goals.lean` | `35_infoview_sections`, `36_infoview_pin_scroll`; engine `--goals-structured` |
| File tree sidebar (lazy, ▸/▾, ● dirty, reveal) | ✓ (≥ 100 cols) | ✓ (on by default) | Ctrl-B, F5, click | `Ideil/UI/FileTree.lean`, `RunTree.lean` | `37_sidebar_tree`, `38_sidebar_80x24_hidden`; gui "click opens the file in a tab" |
| Go to definition (in file, Init, Lake packages, Mathlib) | ✓ | ✓ | F12, Ctrl-], Ctrl-click | `Engine/Embedded/GoTo.lean`, `Ideil/Project/SrcPath.lean`, `RunNav.lean` | `40_goto_definition`; engine `--def`; gui "P7: Ctrl-click emits the definition request" |
| Hover | ✓ | ✓ (+ mouse rest 600 ms) | F4, Ctrl-K Ctrl-I | `Ideil/UI/Hover.lean`, `RunNav.lean` | `41_hover_peek`; gui "mouse: resting pointer asks for the hover (QA5-01)" |
| Find references (in file) | ✓ | ✓ | Shift-F12 | `GoTo.lean`, `Panel.lean` | `42_references_rename` |
| Rename (in file, one undo step) | ✓ | ✓ | F2 | `GoTo.lean`, `RunNav.lean` | `42_references_rename` |
| Outline | ✓ | ✓ | Ctrl-T (GUI Cmd-Shift-O), `@` in Ctrl-P | `RunNav.lean` | `44_outline`; engine `--symbols` |
| Completion popup (auto after `.` / 2 chars, 150 ms debounce) | ✓ | ✓ | Ctrl-Space | `Ideil/UI/Completion.lean`, `Requests.lean` | `43_completion_popup`; engine `--complete`; gui "P7: completion popup drawn" |
| "Not available with the external engine" | ✓ | ✓ | | `EngineBridge.lean` | `45_nav_external`; gui "rename: external engine refuses" |
| Read-only targets (`.lake/`, outside the root) | ✓ | ✓ | | `RunNav.lean`, `EngineBridge.lean` | gui "read-only: <root>/.lake/packages/mathlib/X.lean" |
| Binary files refused; clip markers `»`/`«` | ✓ | ✓ | | `State.openDoc`, `View.lean` | `F1b_QA4-01_binary_not_opened`, `F1b_QA4-03_clip_markers` |
| Recovery copy 2 s after an edit; restore command | ✓ | ✓ | palette "File: Restore from Recovery Copy" | `App.afterTick`, `syncRecovery` | gui "recovery: written after the dirty edit"; `F1b_restore_recovery` |
| `#eval` guard default `warn` | ✓ | ✓ | `IDEIL_EVAL_GUARD` | `EngineBridge.guardEngine` | `test_crash.test_eval_guard_default_warns` |
| Embedded import cap (QA5-17) | ✓ | ✓ | `IDEIL_EMBEDDED_MAX_IMPORTS` | `Engine/Embedded.lean`, `EngineBridge.poll` | none automated (harness experiment in WP2-F1a-memory) |
| Title (OSC 2 / window title with `•`) | ✓ | ✓ | | `App.lean`, `IdeilGui/Loop.lean` | gui "title: dirty shows •" |
| Close button asks on dirty | n/a | ✓ (verified by hand) | window close | `Event.closeRequest` | gui "close: dirty asks", "demo: quits through close + confirm" |
| HiDPI canvas, cells from font metrics | n/a | ✓ | | `c/ideil_gui_win.c`, `c/ideil_gui_font.c` | gui "hidpi metrics" |
| Zoom (side panes scale too) | n/a | ✓ | Cmd-= / Cmd-- / Cmd-0 | `IdeilGui/Loop.lean` | gui "zoom in: font and size", "zoom: side panes shrink…" |
| Pointer shape (I-beam, resize, hand) | n/a | ✓ (unverified by a human) | | `c/ideil_gui_input.c`, `IdeilGui/Loop.lean` | gui "pointer: ibeam over text" |

## (c) Key map

Generated from `KeyMap.table` and `KeyMap.chords` (`KeyMap.tuiKeysFor` / `KeyMap.guiKeysFor`,
dumped with a three-line `lake env lean --run` script); the GUI column is what the GUI palette
shows on macOS (`Ctrl-` written `Cmd-`). Not in the table because they are not commands:
Alt-1..9 (tab by number, with 2+ tabs), Ctrl-click (definition), Esc (closes the topmost thing:
completion → hover → abbreviation → find → selection → panel → message), movement keys.

| Command | TUI | GUI (macOS) |
|---|---|---|
| File: Save | Ctrl-S | Cmd-S |
| Quit | Ctrl-Q | Cmd-Q |
| Undo | Ctrl-Z | Cmd-Z |
| Redo | Ctrl-Y | Cmd-Shift-Z, Cmd-Y |
| Redraw Screen | Ctrl-L | Cmd-L |
| Lean: Restart Engine | Ctrl-R | Cmd-R |
| Lean: Build Project (lake build) | F7 | Cmd-Shift-B, F7 |
| Cut | Ctrl-X | Cmd-X |
| Copy | Ctrl-C | Cmd-C |
| Paste | Ctrl-V | Cmd-V |
| Select All | Ctrl-A | Cmd-A |
| Find | Ctrl-F | Cmd-F |
| Replace | (palette) | Cmd-H |
| Find Next | F3 | F3 |
| Find Previous | Shift-F3 | Shift-F3 |
| Replace One | (palette) | (palette) |
| Replace All | Alt-Enter | Cmd-Alt-Enter, Alt-Enter |
| Go to Line… | Ctrl-G | Cmd-G |
| Show All Commands | F1 | Cmd-Shift-P, F1 |
| Go to File… | Ctrl-P | Cmd-P |
| Go to Symbol in File… | Ctrl-T | Cmd-Shift-O, Cmd-T |
| Help: Key Reference | (palette) | (palette) |
| Toggle Line Comment | Ctrl-/, Ctrl-K Ctrl-C, Ctrl-K Ctrl-U | Cmd-/, Cmd-K Cmd-C, Cmd-K Cmd-U |
| Duplicate Line | Ctrl-D | Cmd-D |
| Move Line Up | Alt-Up, Ctrl-Shift-Up | Alt-Up, Cmd-Shift-Up |
| Move Line Down | Alt-Down, Ctrl-Shift-Down | Alt-Down, Cmd-Shift-Down |
| Cursor Word Left | Ctrl-Left, Esc b | Cmd-Left, Esc b |
| Cursor Word Right | Ctrl-Right, Esc f | Cmd-Right, Esc f |
| Delete Word Left | Alt-Backspace | Cmd-Backspace, Alt-Backspace |
| Delete Word Right | Alt-D, Alt-Delete | Cmd-Delete, Alt-D, Alt-Delete |
| Next Problem | F8, Ctrl-E | F8, Cmd-E |
| Previous Problem | Shift-F8 | Shift-F8 |
| View: Problems | F10 | Cmd-Shift-M, F10 |
| View: Toggle Sidebar | Ctrl-B | Cmd-B |
| Focus Next Pane | F6 | F6 |
| Lean: Toggle Infoview | F9 | Cmd-Shift-Enter, F9 |
| Infoview: Pin/Unpin | Ctrl-K Ctrl-P | Cmd-K Cmd-P |
| Go to Definition | F12, Ctrl-] | F12, Cmd-] |
| Go Back | Alt-Left, Ctrl-O | Alt-Left, Cmd-O |
| Go Forward | Alt-Right | Alt-Right |
| Show Hover | F4, Ctrl-K Ctrl-I | Cmd-K Cmd-I, F4 |
| Find All References | Shift-F12 | Shift-F12 |
| Rename Symbol | F2 | F2 |
| Trigger Completion | Ctrl-Space | Cmd-Space |
| File: New File | (palette) | (palette) |
| Close Tab | Ctrl-W | Cmd-W |
| Next Tab | Ctrl-PgDn | Cmd-PgDn |
| Previous Tab | Ctrl-PgUp | Cmd-PgUp |
| Reveal in Sidebar | (palette) | (palette) |
| Sidebar: Refresh | F5 | F5 |
| View: Zoom In | (palette) | Cmd-= |
| View: Zoom Out | (palette) | Cmd-- |
| View: Reset Zoom | (palette) | Cmd-0 |
| Toggle Unicode Abbreviations | (palette) | (palette) |
| File: Save All | (palette) | (palette) |
| Focus Previous Pane | Shift-F6 | Shift-F6 |
| Sidebar: Narrower | Ctrl-Shift-Left | Cmd-Shift-Left |
| Sidebar: Wider | Ctrl-Shift-Right | Cmd-Shift-Right |
| File: Restore from Recovery Copy | (palette) | (palette) |

**Moved keys** (from [`WP2-P1-keymap.md`](decisions/WP2-P1-keymap.md)): Ctrl-G was the goals
pane, now go to line (infoview is F9); Ctrl-B was `lake build`, now the sidebar (build is F7,
GUI also Cmd-Shift-B); F1 was the help box, now the palette (help is its entry "Help: Key
Reference"); Ctrl-H (0x08) was help, now Backspace in the terminal (QA2-08) and replace in the
GUI; Ctrl-E / F8 now walk the file's diagnostics by position, falling back to build errors;
Ctrl-Shift-Left/Right now resize the sidebar (or infoview when focused), and select by word
only while the sidebar is hidden; ESC b/f, ESC d, ESC Backspace, ESC Enter became Alt keys.

## (d) Packages

Minutes are from the NIGHT-LOG dispatch entry to the merge commit's timestamp (Q1 had no merge;
its commit). Two slots, Opus, worktrees; no package hit its 90-minute box and none was retried.
P2 was split into P2a/P2b and F1 into F1a/F1b by the orchestrator.

| ID | What | Merge | Min | Deviations (one line each) |
|---|---|---|---|---|
| L1 | Lean lexer, `LexCache`, overlay | `4744508` | 9 | none filed |
| A | Events, shared loop, `Platform`, GUI input shim | `eec137c` | 15 | `AppMsg` in its own module; Alt from CSI dropped until P1; edge-triggered close ([A-events](decisions/WP2-A-events.md)) |
| E1 | Request plumbing, hover, structured goals | `44d44bb` | 11 | engine state moved to `Requests.lean` ([E1-state](decisions/WP2-E1-state-location.md)); +/- marks follow Lean's `diffInteractiveGoals` ([E1-goal-diff](decisions/WP2-E1-goal-diff.md)) |
| B | Layout, focus, colour, theme, overlays | `355bb1d` | 18 | `layout` wrapper in `State.lean`, `Severity` in `Theme.lean`, collapse order rows-then-columns ([B-layout](decisions/WP2-B-layout.md)) |
| E2 | Definition, references, rename, symbols | `077f125` | 13 | `symbols` via `handleDocumentSymbol` on the finished prefix; `LEAN_SRC_PATH` always fetched ([E2-navigation](decisions/WP2-E2-navigation.md)) |
| E3 | Semantic tokens, completion | `0bc9a01` | 8 | completion ranked on our side (Lean sets no `sortText`), `replace?` fallback ([E3-completion](decisions/WP2-E3-completion.md)) |
| D | Wide characters | `92dd63d` | 10 | four extra Unicode ranges; status bar/tab labels still count codepoints ([D-wide-chars](decisions/WP2-D-wide-chars.md)) |
| P2a | Abbreviation table + pure state machine | `dd551f4` | 7 | Esc = `cancel .unknown`; space always finalises, so `⊹` is unreachable ([P2a](decisions/WP2-P2a-esc-and-space.md)) |
| C | Tabs, selection, clipboard, undo grouping, engine follows tab, guard `warn` | `7ca4a3d` | 29 | `BuildEntry.file`, three pty expectations changed for grouping, no whole-line copy ([C-multidoc](decisions/WP2-C-multidoc.md), [C-eval-guard](decisions/WP2-C-eval-guard-default.md)) |
| P1 | Commands, key map, QuickPick, Fuzzy | `adda7c0` | 23 | four extra commands, `Update.lean` split into `Reduce.lean`, key reference scrolls ([P1-keymap](decisions/WP2-P1-keymap.md), [P1-ctrl-h](decisions/WP2-P1-ctrl-h.md)) |
| P3 | Highlighting, decorations | `1a45ce4` | 35 | hand-picked 16-colour theme, keywords bold, `SemLines` on the UI side ([P3-highlight](decisions/WP2-P3-highlight.md)) |
| P4 | Find/replace, panel tabs, F8, nav stack | `0495533` | 23 | find bar is a state field, not an overlay; F8 falls back to build errors ([P4-find-panel](decisions/WP2-P4-find-panel.md)) |
| P2b | Editing ops, abbreviation wiring | `6d4860f` | 36 | eager replacement is its own undo step; two pty tests retyped for auto-indent ([P2b-editing](decisions/WP2-P2b-editing.md)) |
| P5 | Infoview | `6444ce0` | 16 | per-document state, one pseudo-goal per external goal, styles not in `Theme` ([P5-infoview](decisions/WP2-P5-infoview.md)) |
| P6 | File tree, quick open, recent files | `a9caa8f` | 29 | width in `LayoutPrefs`, job inbox as tasks, no symlink resolution ([P6-filetree](decisions/WP2-P6-filetree.md)) |
| P8 | GUI layer: shims, HiDPI, zoom, title, recovery, launch | `c60b16e` | 22 | zoom taken before the reducer (palette entries not wired), GUI title separate from OSC title ([P8-gui](decisions/WP2-P8-gui.md)) |
| P7 | Navigation UI: definition, hover, refs, rename, outline, completion | `fd9d7c5` | 36 | requests travel in the state, answers on the next tick, popups are state fields ([P7-navigation](decisions/WP2-P7-navigation.md)) |
| Q1 | QA round 3 (35 scenarios, 20-min soak) | `9fe1f2e` | 21 | GUI driven through a temporary script hook (reverted) ([FINDINGS](qa/round3/FINDINGS.md)) |
| F1a | Fix round: GUI and engine side | `cf8068f` | 28 | import cap instead of a real fix for QA5-17 ([F1a-memory](decisions/WP2-F1a-memory.md)) |
| F1b | Fix round: UI side, restore command | `3d29353` | 44 | tab bar derived per frame, saved lines recorded lazily, auto-show needs 60 editor columns ([F1b-ui-fixes](decisions/WP2-F1b-ui-fixes.md)) |
| R | Final regression + this report | (this commit) | ~34 | this file |

Phase 0 to the last feature merge (P7, 18:34) took 3 h 32 min; to the fix round's end, 4 h 39 min.

## (e) Measurements

Final regression on `5dccc3d` (19:41-20:10 EDT, logs in `/tmp/ideil-mac-smoke` and the R
scratchpad; summary lines verbatim):

| Command | Result |
|---|---|
| `bash scripts/qa.sh` | `QA PASS (full, 280s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok purity=ok abbrev-sync=ok pty=ok` (`unit: 478 passed, 0 failed`, `gui stub: 87 passed, 0 failed`, `purity-check: PASS`, `abbrev-sync: … up to date (1865 entries)`, `Ran 126 tests in 278.065s` / `OK (skipped=2)`) |
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash tests/engine/run.sh` | `engine tests: 94 passed, 0 failed` |
| `bash scripts/mac-smoke.sh` | first run: `MAC SMOKE FAIL (1 failed)` because `mathlib-check.sh` still pressed round 1's keys; every other step PASS (environment, build, TUI, native `20/20`, rt-test `IDENTICAL`, gui-smoke, bundle-app --test). After the key fix, `bash scripts/mathlib-check.sh --reuse-preflight` alone: **`MATHLIB CHECK PASS`** (embedded: PASS, external: PASS; Basic goals `⊢ a = b`, build, Bad jump, Heavy goals all yes) |
| `bash scripts/bundle-app.sh --dmg --install` | `bundle-app: OK …/dist/IDEIL.app`, `== installed /Applications/IDEIL.app`, dmg written |
| `bash scripts/purity-check.sh` | `purity-check: PASS` |
| `IDEIL_MATHLIB_DIR=… python3 -m unittest tests/pty/test_mathlib.py` | `Ran 2 tests in 24.615s` / `FAILED (failures=2)`: both engines time out on `'Ln 11, Col 3 '`; the screen shows `Ln 11, Col 5` (stale test, see below) |

**The mathlib-check failure is the script, not the product.** Its seven engine-CLI checks pass
(embedded and external `--diags`/`--goals` on Basic and Heavy, con-leche: `accepted 5
declarations`); all four TUI checks fail in both engines (`goals=no`, `no exit line`, `Bad: no
exit line`). `scripts/mathlib-check.sh` lines 209, 218, 236 and 253 still send `C-g` to
show goals and `C-b` to build; since WP2-P1 those keys are go to line and the sidebar (goals are
F9, build F7), and the 900 s build waits end in the harness's `error: fetch failed`. P1 renamed
the keys in `tests/pty/test_mathlib.py` (F9) but not in this script. Fix: `C-g` → `F9` (or rely
on auto-show), `C-b` → `F7`; then PLAN-2 verification item 4 can be re-run. The two Mathlib pty tests (skipped inside `qa.sh`, run here by hand) are stale the same
way: they press Home then Right Right to reach column 3 of `  sorry`, but since WP2-P2b Home
goes to the first non-blank (column 3), so the cursor ends at column 5 (fix: drop the two
Rights). Mathlib's structured goals in the infoview were checked by QA round 3 (scenario 17).
Not fixed here (package R is documentation only). The opened files reached idle as before: Basic 2.2 / 1.6 s
at 885 / 1238 MB, Heavy 3.0 / 2.4 s at 2176 / 2522 MB (embedded / external).

Tests per suite (round 1 end from [`NIGHT-REPORT.md`](NIGHT-REPORT.md) (c); now from tonight's
final run, section (h) commands):

| Suite | Round 1 end | Now | Command |
|---|---|---|---|
| unit (`ideil-test`) | 58 | **478** passed, 0 failed | `scripts/qa.sh` |
| GUI stub (`ideil-gui-test`) | 18 | **87** passed, 0 failed | `scripts/qa.sh` |
| pty (`tests/pty`, incl. scenarios and stress) | 85 (2 skipped) | **126** OK (2 skipped: the Mathlib pty tests, which need `IDEIL_MATHLIB_DIR`) | `scripts/qa.sh` |
| scenario files (`tests/scenarios/*.txt`, inside the pty count) | 23 | 63 | |
| engine (`tests/engine/run.sh`, with Mathlib) | 63 (72 after E1) | **94** passed, 0 failed | `IDEIL_MATHLIB_DIR=… tests/engine/run.sh` |
| native, rt-test, kernel, interp, rt | 20/20, IDENTICAL, 7, 50/50, 178,995 + 18 | native 20/20, rt-test IDENTICAL (others not re-run; no code touched) | `scripts/mac-smoke.sh` |

Timings (Apple M4 Pro, from `ideil-test`'s own output; each is a unit check with a bound):

| Measure | Value | Bound |
|---|---|---|
| Highlight, 50,000-line buffer, cursor on the last line: first frame (lexes all lines once) | 85 ms in `qa.sh`; 96 ms in a re-run while the Mathlib check loaded the machine | < 100 ms (thin margin, WP2-P3) |
| Highlight, frame after a keystroke there | 0 ms (1-2 lines re-lexed) | < 100 ms |
| Lexer, 10,000 mixed lines (153,347 spans) | 26 ms | < 200 ms |
| Abbreviation lookup, 10,000 lookups (8,000 hits) | 1-2 ms | < 50 ms |
| Key echo, open → diagnostics, goals latency | not re-measured; round 1's table stands (3 ms echo) | |

Memory (RSS):

| Case | RSS | Source |
|---|---|---|
| QA round 3 soak, 20 min, 71,534 keys, embedded, Lake project file | 57 → **2,983 MB**, steps of 0.4-0.8 GB, no crash | FINDINGS §2 (QA5-17) |
| Header edits, `B.lean` with failing import, embedded (each edit = one `Init` import) | 132 → 552 → 925 → 1336 → 1710 → 2121 → 2494 MB; body edits add nothing | [WP2-F1a-memory](decisions/WP2-F1a-memory.md) |
| Same, after the import cap (default 4) | 132 → … → 1710 MB, then flat through 4 more header edits (`external ✓`) | WP2-F1a-memory |
| 5-min monkey soak after the cap (reaches ~4 imports, cap not hit) | 57, 558, 1371, …, 1798 MB | WP2-F1a-memory |
| Projected 20-min soak with the cap | ~2.1 GB instead of 3 GB | WP2-F1a-memory |
| Mathlib `Check/Basic.lean` / `Heavy.lean`, external engine, tonight | 879 / 2159 MB | mathlib-check log |

Size:

| Measure | Value |
|---|---|
| Lean source (`Ideil/` 72 files, `IdeilGui/` 9, `IdeilSys/` 4, `IdeilNative/` 6, `LeanTests/` 6; `wc -l`) | 15,936 / 796 / 345 / 862 / 2,562 lines (round 1: `Ideil/` 5,471, `IdeilGui/` 482, `LeanTests/` 633); plus 651 lines of root modules and `lakefile.lean` |
| Of which generated | `Ideil/Edit/AbbrevTable.lean` (1865 entries, 49 KB) |
| C (`wc -l`, each < 100) | `ideil_term.c` 99, `ideil_sys.c` 99, `ideil_gui.c` 83, `ideil_gui_font.c` 90, `ideil_gui_main.c` 68, `ideil_gui_input.c` 61, `ideil_gui_win.c` 33, `ideil_rt_glue.c` 58, `ideil_gui.h` 22, `ideil_mem.h` 72 |
| Objective-C | `mac/launcher.m` 99 |
| `dist/IDEIL.app` | 177 MB (`ideil-gui` 175 MB of it: the Lean runtime, elaborator and kernel are linked statically; round 1 173 MB) |
| `dist/IDEIL-0.0.1-arm64.dmg` | 55 MB (57,852,006 bytes, UDZO) |
| Language bar (bytes, Linguist rules: no `docs/ vendor/ tests/ scripts/ native-test/ rt-test/`) | **Lean 95.7 %, C 3.8 %, Objective-C 0.5 %** (round 1 tree `cdbfbc5`: Lean 91.4 %, C 7.3 %, Objective-C 1.4 %) |

## (f) Product decisions to review

| Decision | Now | Alternative |
|---|---|---|
| `#eval` guard default | `warn`: stays embedded, one message; a runaway `#eval` cannot be stopped, deep recursion aborts the process (recovery copy saves edits) ([C-eval-guard](decisions/WP2-C-eval-guard-default.md)) | `external` (round 1's default) until the engine runs in a supervised child |
| Import cap | `IDEIL_EMBEDDED_MAX_IMPORTS=4`: after the 4th header import in a process, tabs move to the external engine (no lean4lean / on-save check there) ([F1a-memory](decisions/WP2-F1a-memory.md)) | 2-3 (less memory, sooner fallback), 0 = unlimited, or an RSS threshold |
| Infoview auto-show | once per document on its first goals, only when the editor keeps 60 columns (100 total by default); any F9 ends it; `IDEIL_INFOVIEW_AUTO=off` | never auto-show; or always (VS Code) |
| GUI sidebar default | on, window 140x40 (`IDEIL_GUI_SIZE` overrides); TUI default off (needs 100 columns) | off in both; or remember per user |
| Read-only rule | definition targets under `.lake/` or outside the workspace root open read-only, with no engine and no recovery copy | read-only only for the toolchain; or a "make writable" command |
| Cmd = Ctrl in the GUI | every Ctrl binding also answers to Cmd; the palette shows `Cmd-` | Mac-native Cmd set, Ctrl kept for terminal habits (Cmd-Space conflicts with Spotlight) |
| Keyword bold | keywords blue and bold in every theme ([P3-highlight](decisions/WP2-P3-highlight.md)) | VS Code Dark+ (not bold) |
| Completion ranking | client-side: prefix tier, then length, then label (Lean 4.35 sets no `sortText`) ([E3-completion](decisions/WP2-E3-completion.md)) | VS Code-style fuzzy score; or follow the server once it ranks |
| Recent files | `~/.config/ideil/recent`, written at startup and on every open; `IDEIL_RECENT=path\|off` | per-workspace list; or `~/Library/Application Support/IDEIL` on macOS |
| Recovery copy | `<file>.ideil-recover` 2 s after the last dirty edit (both shells; covers `kill -9`), removed on save/quit; palette "File: Restore from Recovery Copy" applies it as one undo step and leaves the file | a hidden directory instead of a sibling file; auto-delete after restore |
| Status bar `[i/n]` | dropped first when space is short (QA5-05) | keep it, shorten the path more |

## (g) Open bugs and known limits

Open in [`docs/qa/BUGS.md`](qa/BUGS.md) (no P0 or P1 is fully open; nothing from QA rounds 3/4
is open except QA5-17's mitigation):

| ID | Sev | State |
|---|---|---|
| QA1-02 | P0, partial | 50k-declaration file OOMs the embedded engine; line guard (`IDEIL_EMBEDDED_MAX_LINES=10000`) sends it to the external engine, whose worker still OOMs (editor survives) |
| QA1-06 | P1, partial | runaway `#eval` cannot be stopped in-process; with the `warn` default this is now the default exposure (`IDEIL_EVAL_GUARD=external` avoids it) |
| QA5-17 | P2, mitigated | each header change leaks one imported environment (~0.4 GB for `Init`, ~3 GB for Mathlib); the cap stops growth after 4 imports, memory taken stays until restart |
| QA2-10 | P2 | embedded engine on a project pinned to another toolchain shows green |
| QA2-09 | P3 | external-engine panic fills the 3 message rows with the backtrace |
| QA3-01 | P3 | build counter counts warnings and infos (`build 3/3` next to `1 error`) |
| QA3-02 | P3 | build panel on Mathlib is mostly Lake module-system warnings |

QA2-07 (SIGKILL loses edits) is still marked open in BUGS.md's round-2 table, but P8's periodic
recovery copy fixes it (QA round 3 scenario 27: the copy survives `SIGKILL`); this report's
commit updates that row.

Known limits from the decision files (not filed as bugs):

- GUI: math alphanumerics (𝔽, 𝓝, …) still draw `?` (no installed fallback font has them;
  QA5-04); no IME; palette entries "View: Zoom In/Out/Reset" say "Not available yet" (the keys
  work) ([P8](decisions/WP2-P8-gui.md)).
- Hover shows the docstring as raw markdown; no hover inside the infoview ([P7](decisions/WP2-P7-navigation.md)).
- Completion ignores `isIncomplete` (the first answer is filtered on our side, never re-asked
  while the popup is open); no resolve beyond the top N.
- References and rename are in-file only; F12 inside a read-only target tab says there is no
  engine there.
- Infoview: pins do not follow edits; a click on a row focuses the pane but does not toggle it;
  styles are local constants, not `Theme` slots ([P5](decisions/WP2-P5-infoview.md)).
- File tree: no `.gitignore` awareness (fixed hide list), no file watching (F5 re-lists),
  symlinks not resolved ([P6](decisions/WP2-P6-filetree.md)).
- Find: literal only (no regex, whole word, multi-line, in selection); smart case is ASCII-only.
- Wide characters: status bar, tab and prompt fitting still count codepoints; no grapheme
  clusters (ZWJ emoji show as parts) ([D](decisions/WP2-D-wide-chars.md)).
- Each tab switch re-elaborates the new tab from scratch and counts toward the import cap.
- The infoview shows "No goals" with the cursor inside a `sorry` token (FINDINGS §3, not checked
  against `lean --server`).
- No soft wrap: long lines are clipped with `»`.
- Round 1's limits that still hold: the LSP child is on the runtime's `IO.Process`; the native
  backend and allocator slices are as round 1 left them.

## (h) How to run and verify

```sh
cd ~/Documents/GitHub/IDEIL && source scripts/env.sh       # in every shell
bash scripts/qa.sh                  # build, unit, gui stub, purity, abbrev-sync, full pty incl. stress (~5 min)
IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash tests/engine/run.sh   # engine incl. Mathlib targets
bash scripts/mac-smoke.sh           # environment … mathlib-check; exit code = number of FAILs
bash scripts/bundle-app.sh --test --dmg --install   # dist/IDEIL.app, dist/IDEIL-0.0.1-arm64.dmg, /Applications/IDEIL.app
bash scripts/purity-check.sh
./.lake/build/bin/ideil a.lean b.lean            # terminal, tabs; Ctrl-B sidebar needs ≥ 100 columns
open -a IDEIL tests/fixtures/lakeproj/Lakeproj/B.lean    # the app (or Finder → Open With)
```

The app is `/Applications/IDEIL.app` (reinstalled tonight; also `dist/IDEIL.app`), the disk
image `dist/IDEIL-0.0.1-arm64.dmg`. It needs elan with Lean 4.35.0 at `~/.elan`
([`MAC-APP.md`](MAC-APP.md)).

Environment knobs (new this round in bold):

| Variable | Default | Effect |
|---|---|---|
| `IDEIL_ENGINE` | `embedded` | `embedded` \| `external` \| `off` |
| `IDEIL_EVAL_GUARD` | **`warn`** (was `external`) | `warn` \| `external` \| `off` |
| `IDEIL_EMBEDDED_MAX_LINES` | 10000 | larger files use the external engine; `0` = no limit |
| **`IDEIL_EMBEDDED_MAX_IMPORTS`** | 4 | header imports per process before tabs move to external; `0` = no limit |
| **`IDEIL_COLORS`** | from `COLORTERM`/`TERM` | `16` \| `256` \| `24`/`truecolor` |
| **`IDEIL_NO_MOUSE`** | unset | `1` turns off SGR mouse and focus reporting in the terminal |
| **`IDEIL_INFOVIEW_AUTO`** | on | `off` disables auto-show (the pty harness sets it) |
| **`IDEIL_RECENT`** | `~/.config/ideil/recent` | another path, or `off` |
| `IDEIL_RECOVERY` | on | `off`: no `.ideil-recover` copies (now also the 2 s periodic copy) |
| `IDEIL_KERNEL`, `IDEIL_CHECKER`, `IDEIL_DEBOUNCE_MS`, `IDEIL_INTERP`, `IDEIL_NO_ALT_SCREEN`, `IDEIL_TOOLCHAIN` | as round 1 | unchanged |
| `IDEIL_GUI_SIZE` | **`140x40`** | window in cells |
| `IDEIL_GUI_FONT` | SF Mono, then Apple Symbols, Arial Unicode | a `.ttf` tried first |
| **`IDEIL_GUI_STDERR`** | unset | `1` keeps the inherited stderr (else `$TMPDIR/ideil-gui-stderr-<pid>.log` when not a tty) |
| `IDEIL_GUI_DEMO`, `_SHOT`, `_SHOT_MS`, `_QUIT_MS` | unset | scripted demo and canvas screenshot (test hooks) |

Engine CLI additions: `ideil-engine --hover L:C`, `--goals-structured L:C --width N`, `--def L:C`,
`--refs L:C`, `--rename L:C NAME`, `--symbols`, `--tokens`, `--complete L:C [--top N]`
(embedded only; external prints `unavailable`).

**Caveat (unchanged):** `/tmp/ideil-preflight-mathlib` (made by `scripts/preflight.sh`) is gone
after a reboot; `mathlib-check.sh` rewrites `docs/qa/deps/shots/*.txt` (`git checkout --
docs/qa/deps` restores them).

## (i) Verified by hand, and not

By the user in `IDEIL.app` (NIGHT-LOG-2, 19:12): tabs, the file tree, go to definition, and the
window close button on a dirty buffer (shows the yellow confirm prompt instead of quitting; this
closed P8's open issue). Earlier, the user's screenshot of the app at 18:06 produced QA4-01..03
(all fixed by F1b).

By agents, not by a human: everything else in section (b), through the pty harness (pyte and
xterm.js), the GUI stub backend, and canvas PNGs of the real raylib window. Agents had no Screen
Recording or input permission, so **still unverified by a human**:

- GUI mouse hover after the F1a fix (QA5-01: resting the pointer 600 ms on an identifier);
- pointer shapes (I-beam over text, resize arrow on pane borders, hand on the tab bar);
- zoom (Cmd-= / Cmd-- / Cmd-0) on a real Retina screen, and that the side panes scale with it;
- HiDPI mouse mapping (click lands on the cell under the pointer at 2x), on an external 1x
  display too;
- the window title with `•` (only the stub log sees it), and the system clipboard round trip
  with another app;
- in Terminal.app: OSC 52 copy into the macOS pasteboard, mouse click/drag/wheel at 120x40, and
  F1 palette (PLAN-2 verification item 3 was run in the harness, not in Terminal.app).

## (j) Next steps, ranked

0. **Ten-minute chore first: `scripts/mathlib-check.sh` keys** (`C-g` → `F9`, `C-b` → `F7`)
   and `tests/pty/test_mathlib.py`'s Home + Right Right (section e), then re-run `bash scripts/mac-smoke.sh` for a clean PASS.
1. **Supervised child-process embedded engine.** Run `Language.Lean.process` in an `ideil`
   worker process with the same request surface. Fixes QA5-17 properly (restart on header
   change frees the environment, as Lean's file worker does), QA1-06 (kill the child), QA1-02
   (an OOM kills the child, not the editor), the deep-recursion abort, and lets the `#eval`
   guard and import cap go away.
2. **Soft wrap** (long Lean lines are common; today they clip with `»`).
3. **Import cache** keyed by the import list, if (1) is delayed: reuse the environment on
   header edits that restore an earlier list, tab switches between files of one project, Ctrl-R.
4. **Git marks** in the tree and gutter (modified/added), plus `.gitignore` in the tree and
   quick open.
5. **Light theme** (the `Theme` slots exist; infoview styles must move into it first).
6. **Multi-cursor** (Ctrl-D is duplicate line today; VS Code's add-next-match).
7. **Integrated terminal** (deferred by the user this round).
8. **Completion**: honour `isIncomplete` (re-ask while typing), resolve the selected item's
   detail/doc lazily, VS Code-like fuzzy score.
9. **Hover markdown**: render code spans, emphasis and links in hover and infoview messages.
10. **STIX Two Math (or another math font) fallback** in the GUI atlas for math alphanumerics.
11. Smaller items from the decision files: pins that follow edits, infoview row click toggles,
    project-wide references and rename, find regex/whole word, palette zoom handlers, status-bar
    fitting by display width, file watching instead of F5, symlink resolution, QA2-10 (foreign
    toolchain → external), QA3-01/02 (build panel counting and folding), QA2-09 (panic text).
