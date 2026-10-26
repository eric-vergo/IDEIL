# IDEIL round 3 plan: VS Code parity, terminal, navigation depth, supervised engine, Comparator

## Context

Round 2 (`docs/NIGHT-REPORT-2.md`, HEAD `610d802`) made IDEIL a usable Lean IDE: tabs, tree, infoview,
highlighting, navigation, completion, HiDPI app. The user tried it, liked it, and asked for more, with
their VS Code + Lean setup (`style_guide.png` in the repo root, since deleted; the layout is described
below) as the target look. This round delivers:

User's asks: right-click context menus; real pixel boundaries and well-defined tabs (plus, from the
screenshot discussion: draggable borders with pointer feedback, rounded corners, a VS Code-style command
bar at the top, a theme editor page with a colour picker and live sample); syntax highlighting inside the
infoview; an integrated terminal; the macOS menu bar not switching to IDEIL (symptom: the previous app's
menu stays when IDEIL is frontmost); per-declaration check marks like the Lean extension.
Chosen from my suggestions: supervised child-process engine; elaboration progress bar + inline error
lens; code actions ("Try this"); project-wide search and replace; git marks and diff; infoview
interactions (hover/click on goal terms, "Goals accomplished", docstrings). Not chosen: soft wrap,
multi-cursor, light theme as a feature (a Light preset ships with the theme editor anyway), session
restore. Dropped from the VS Code list by the user: the minimap and the activity-bar icon strip.
Test project: `/Users/eric/Documents/GitHub/Rokicki-s-Constant` (Mathlib, Verso blueprint, a
`Comparator/Challenge.lean` + `Solution.lean` pair). **The user is bumping it to Lean v4.35.0** so the
embedded engine applies; the orchestrator fetches its Mathlib cache during Phase 0 (user approved,
~7 GB). "Integrate comparator" = (a) a "Comparator: Audit" command comparing the two files'
declarations by name and type, sorry counts, axioms of the main theorem, verdict in the panel; (b) a
side-by-side diff view (also used for git diff against HEAD).

Decisive exploration facts (verified): Lean 4.35 with `Elab.inServer` logs a silent
`goalsAccomplished`-tagged message per theorem/Prop-example that has no error and no `sorry`, which is
exactly VS Code's checkmark source, and IDEIL currently drops it (`Embedded.lean:84`, `Types.lean:296`).
`ppExprWithInfos` + `TaggedText.prettyTagged` give the same layout as today's `.pretty` plus tags, so
goal colouring costs no layout change. The GUI can draw pixel lines/rounded rects by replaying a
decoration list after the canvas blit (never into the diff-driven canvas). The menu-bar problem is most
likely the launcher's `execv` into a binary named `ideil-gui` plus missing activation; the fix is a
rename + activation + our own menus through a small Objective-C shim, with a single-binary fallback.
The terminal needs one new C file (`posix_openpt` + `fork`/`setsid`/`TIOCSCTTY`/`execve`, `TIOCSWINSZ`,
`poll`) and a Lean VT emulator tested against `pyte`. Each header re-import leaks ~0.4 GB in-process;
a worker process (`ideil-engine --serve`) makes `restart` reclaim it and makes runaway `#eval` killable.

Designs (written to `docs/plan3/{ui,engine,terminal}.md` in Phase 0, verbatim from the planning
agents) are the reference for every brief; this file is the contract. Where they differ, this file wins.

## Interface contract (names pinned; briefs use these)

**Decorations** (`Ideil/Term/Screen.lean`): `Edge`, `Corners (all | top)`, `Deco = hline row col len edge
color (thick := false) | vline col row len edge color (thick := false) | box x y w h color (radius := 0)
(corners := .all) | boxFill x y w h color radius`; `Screen.decos : Array Deco := #[]` (TUI ignores);
`Op.deco`, `Backend.decoClear/drawDeco` defaulted; C store+replay in `c/ideil_gui_win.c` after the blit
(`DrawLineEx`, `DrawRectangleRoundedLinesEx`, scissor for `.top`); decos re-sent only when changed.
TUI borders become `│` with `┴` where the panel header meets a border. `Theme.gui` (Dark+: sidebar
#252526, editor #1E1E1E, tabs #1E1E1E/#2D2D2D, border #474747, accent #3794FF, success #89D185),
`Theme.radiusPx := 6`.

**Theme data** (`Ideil/UI/ThemeSlot.lean`, `ThemeSpec.lean`): `ThemeSlot` enumerating every slot
(editor, tokens, semantic, chrome, infoview, panel, diagnostics/lens, git/diff), `ThemeSpec {name,
styles : Array (ThemeSlot × Style), radiusPx}` with presets `darkPlus`, `dark16`, `light`;
`Theme.ofSpec spec caps`; text format `key = #rrggbb bold italic` (`fg:`/`bg:` forms, `idx:N`, `std:N`,
`default`); file `~/.config/ideil/theme.conf` (`IDEIL_THEME=path|light|dark|off`); `State.themeSpec`,
`State.caps`, `State.setTheme`. UI config `~/.config/ideil/config` (`IDEIL_CONFIG`, widths/prefs).

**Events/overlays**: `Overlay.contextMenu (m : ContextMenu {items : Array MenuItem {title keys action :
MenuAction}, sel, rect, from : Region})`; right press opens it (cursor moves unless inside the
selection); Shift-F10 keyboard. `Layout.commandBar/breadcrumbs : Rect`, `LayoutPrefs.commandBar`,
`LayoutPrefs.chrome : ChromePrefs {breadcrumbs tabClose indentGuides statusItems outlineSection
infoButtons panelButtons}` (GUI on, TUI off, `IDEIL_CHROME=on|off`); `Layout.hit col row (wide := isGui)`
widens border hits ±1 cell; `CursorShape.resizeNS`; double-click on a border resets its size.

**Engine** (`Ideil/Engine/Types.lean`, all new fields defaulted, every new type `deriving BEq, Repr,
Inhabited, ToJson, FromJson`): `DiagTag (goalsAccomplished | hasSorry | unsolvedGoals | unusedVariable |
deprecated)`, `Diagnostic.tag?`; `DeclKind`, `DeclState (pending | error | sorry | warning |
accomplished | ok)`, `KernelState (notRun | pending | verified | failed)`, `DeclStatus {name constants
kind range selection status kernel axioms}`, `DeclStatuses {decls version coveredThroughLine complete}`;
`AuditDecl {name kind line typeText hasSorry axioms}`; `SpanKind (const name | local | keyword | sort |
literal | mvar | other)`, `Span {start stop kind}`, `Hyp.typeSpans/valueSpans`, `Goal.typeSpans`,
`StructuredGoals.accomplished`; `GoalPart`, `GoalTermHover {kind typeText doc? defOf?}`; `CodeAction
{title kind? isPreferred edits unavailable?}`; `EngineStatus.note?`; kernel types moved into Types with
`Route.Outcome.okLines`, `Verify.Verdict.failingDecl?`. Fields: `declStatus`, `auditDecls`,
`goalsStructuredAt pos width (spans := false)`, `hoverGoalTerm`, `codeActionsAt`, `kernelCheck`,
`verify`. Engines: `embedded | supervised | external`, **`supervised` the new default** in both shells
(`ideil-engine --serve`, newline-delimited JSON over `Ideil.Rt.IO` pipes, `Notify.status/diagnostics`
pushed, header-change respawn, RSS watchdog via `ps`, `IDEIL_WORKER_*` knobs; `elabResult` is `none`
for supervised; the import cap stays for `embedded` only).
UI mirrors (no `Lean.*` under `Ideil/UI`): `UIDeclStatus(es)`, `UISpan`, `UIGoalTermHover`,
`UICodeAction`, `UIAuditDecl`; `EngineUpdate.declStatus/progressLine/goalHover/codeActions/audit`;
`NavKind.goalHover/codeActions/audit`.

**Terminal**: `c/ideil_pty.c` (`ideil_pty_spawn/resize/poll`, < 80 lines), `Ideil/Rt/Pty.lean` (`Pty
{master child cols rows outQ}`, `spawn resolveProgram resize write flush readAvailable tryWait close`,
`poll`), `Ideil/Term/Encode.lean` (`Encode.key : Key → Mods → TermModes → ByteArray`, `paste`),
`Key.insert`, `.ctrl '\\'`/`'^'`, `Mods.cmd` (GUI bit 27; Cmd stays `ctrl` for the key map),
`Ideil/Term/Vt.lean` (`VtScreen`, `feed`, `resize`, `render off`, `cursorPos?`, `takeReplies`,
`termModes`; scrollback cap 2000), `PanelTab.terminal`, `TerminalState`, `AppJob.spawnShell/ptyInput/
ptyResize/ptyKill`, `AppMsg.ptySpawned/ptyOutput/ptyExited` with a `Bytes` wrapper, `Shell.term?`,
`drainTerminal` in `tickOnce`, TUI `readInput` via `poll` on stdin + masters; keys captured before
`KeyMap.lookup` when the terminal is focused except F6/Shift-F6, Ctrl-Q, the toggle, zoom, and any
Cmd-key in the GUI; `IDEIL_SHELL`, `IDEIL_SHELL_ARGS` for tests.

**Key map additions** (TUI / GUI): context menu Shift-F10; terminal toggle Alt-` / Ctrl-`; find in
files Alt-Shift-F or Ctrl-K Ctrl-F / Ctrl-Shift-F; replace in files palette / Ctrl-Shift-H; GUI replace
moves from Ctrl-H to Ctrl-Alt-F (Cmd-H becomes Hide); code actions Alt-Enter / Ctrl-. and Cmd-.;
F5 also refreshes git; everything else via the palette and the macOS menus (File/Edit/View/Go/Window).

## Work packages

Protocol as `docs/PLAN-2.md`: two Opus agent slots in worktrees (`git merge --ff-only` the branch first,
symlink `vendor/lean4lean` and `tests/harness/node_modules`, `source scripts/env.sh`), acceptance on the
merged tree before merge, push after every merge, decision file per deviation (`docs/decisions/WP3-*.md`),
status file per package, 40-min heartbeat, resume point `docs/NIGHT-LOG-3.md`. Common acceptance:
`lake build --wfail && ideil-test && ideil-gui-test && purity-check.sh && pty suite` (+ `tests/engine/run.sh`
for engine packages, `ideil-engine-test` once it exists). Agents after E4a must add the forwarding lines
for any new `Engine` field to `Protocol/Worker/Supervised` ("engine field checklist"). No drop order:
run until every package is merged (two nights if needed), per the user's round-2 instruction.

Phase 0 (orchestrator): write `docs/PLAN-3.md` + `docs/plan3/{ui,engine,terminal}.md`; start
`docs/NIGHT-LOG-3.md`; in the Rokicki project (once on v4.35.0) run `lake exe cache get && lake build`
in the background (`/tmp/ideil-rokicki.log`); arm the heartbeat; dispatch U1 and E1a.

| # | Slot | Package | Needs | Acceptance (beyond common) |
|---|---|---|---|---|
| U1 | A | **GUI decorations + tabs + TUI box borders**: `Deco`/`Screen.decos`/`Op.deco`/`Backend.drawDeco`, C store+replay after the blit, `Theme.gui`, `View.decorations` (pane edges, lifted active tab with `box` radius, separator, panel/find edges), `│`/`┴` in the TUI, tests updated from `|` to `│` | Phase 0 | unit `│`/`┴` cells; GUI stub `deco vline/hline/box` lines once per change; scenario `50_box_borders`; gui-smoke |
| E1a | B | **Tags + declaration status + accomplished**: `tag?` before the silent drop, `ReportState.silent`, `Embedded/Status.lean` (command-chain walk with the symbol matcher + `mutual`, constants per command, `collectAxioms`, `classify`), `goalsStructuredAt … accomplished`, CLI `--decl-status`, fixture `status.lean`, `ideil-engine-test` exe + qa stage | Phase 0 | `status.status.expected` has `viaHoled sorry`, `dropsArg warning`, `fine accomplished`, `isOdd ok`, `complete=true`; old `.expected` unchanged |
| E4a | A | **Protocol, worker, Supervised core**: `Protocol.lean` (`Req/Resp/Notify`), `Worker.lean` (`ideil-engine --serve`), `Supervised.lean` (reader task, promises, status/diag mirrors, crash → `lastError`, restart = respawn, header respawn, RSS watchdog), `--engine supervised` in the CLI, run.sh three-engine loops + crash test, SIGPIPE probe first | U1 (slot order only) | every supervised output identical to embedded in `run.sh`; `IDEIL_FAULT=worker-exit-on-goals` → exit 2 with `worker exited (exit code 3)` |
| E1b | B | **Kernel merge, bridge push, progressLine, audit**: `Route.okLines`, `Verify.parseFailingDecl?`, `mergeKernel`, `EngineBridge` decl slot (like `startSemTokens`), `EngineUpdate.declStatus/progressLine`, `UIDeclStatuses.atLine` with the shared stale-line index, `auditDecls` + `--audit`, `NavKind.audit` → `EngineUpdate.audit` | E1a | `status.audit.expected` lists `viaHoled sorry=true axioms=sorryAx`; unit merge cases; kernel tests green |
| E4b | A | **Kernel/verify behind the engine, default switch, tests**: `kernelCheck`/`verify` on Embedded + Supervised, bridge uses them, `EngineKind.supervised`, `createSupervised`, guard rules (no import cap, no eval warn for supervised), default `supervised` in both mains, `ideil-engine` default target + bundled, `--header-cycles` memory check, scenarios `46_supervised_default`, `47_supervised_worker_crash`, kernel/interp/crash pty tests under supervised, BUGS rows QA1-02/QA1-06/QA5-17 | E4a, E1b | `--header-cycles 6` parent RSS < 400 MB with 6 worker pids; `test_kernel.py` green under both; `bundle-app.sh --test` ships `ideil-engine`; qa.sh PASS with the new default |
| T2 | B | **VT emulator** `Ideil/Term/Vt.lean`: parser state machine (UTF-8 across chunks, param caps), `VtScreen` (grid, cursor + pending wrap, region, tab stops, saved cursor, modes incl. 1049/47/2004/DECCKM/DECTCEM, title, scrollback, replies), full command set incl. SGR 256/truecolour/colon forms, `render off`; `scripts/gen-vt-fixtures.py` with pyte oracle + hand-written cases; chunk-size invariance; 1 MB < 500 ms | — | fixtures `tests/fixtures/vt/*` green for chunk sizes 1/7/64/4096/whole; throughput check |
| U3 | A | **macOS identity**: binary rename (`Contents/MacOS/IDEIL` = GUI, `IDEIL-launcher`), activation after `InitWindow`, `c/ideil_gui_menu.m` (NSMenu built from `IdeilGui/Menu.lean` table, command-id queue, `pollMenu`), App/File/Edit/View/Go/Window menus wired to `Command`s via `AppMsg.command`, Cmd-H = Hide (Replace → Ctrl-Alt-F), `scripts/mac-menu-check.sh` (osascript lists `Apple, IDEIL, File, Edit, View, Go, Window`), purity glob for `c/*.m` + ledger | U1 | `mac-menu-check.sh` PASS; `bundle-app.sh --test` PASS; stub: every menu entry has a title and key; a menu command closes an open palette first |
| T1 | B | **Pty + poll shim, Pty binding, key encoder**: `c/ideil_pty.c`, `Ideil/Rt/Pty.lean`, `Ideil/Term/Encode.lean` + decoder additions (`insert`, Ctrl-\ Ctrl-^), `Mods.cmd` bit 27, TUI `readInput` via `poll` with the 50 ms Esc-flush rule, harness keys `<Ins>` `<A-Grave>` | — | unit: encode↔decode round trips, `/bin/echo` and `sh -c 'stty size; cat'` through the pty, 200 KB write never blocks; pty suite unchanged |
| U2 | A | **Context menus**: `Menu.lean` builders (text/tree/tab/panel), `RunMenu.lean`, right-press hook before `navMouseClose`, Shift-F10, keyboard + mouse, completion-row drawing, GUI pointing hand; harness `click` step | U3 | scenario `51_context_menu`; unit items per context, right press inside selection keeps anchor, Close Others |
| T3 | B | **Terminal panel**: `PanelTab.terminal`, `TerminalState`, jobs/messages, `App` shell side (`spawnShell` env: `TERM=xterm-256color`, `COLORTERM`, minus `TERM_PROGRAM*`; `drainTerminal` ≤ 256 KB/tick; close on quit), key capture before `KeyMap.lookup` with the pass-through set, Shift-Tab passthrough, wheel scrollback, cursor placement, `termSync` resize after every update, `[process exited N]` + Enter restarts, `toggleTerminal` Alt-` / Ctrl-`, `killTerminal` | T1, T2 | scenarios `50_terminal_echo` (`zsh -f` isolated: `HOME/ZDOTDIR=$TMP`, `PS1='$ '`, `no_prompt_sp`), `51_terminal_resize_scroll`, `52_terminal_focus_keys` (Ctrl-C interrupts `sleep 5`; F6 leaves; Ctrl-Q confirms); unit termTests; GUI stub output renders in panel cells |
| U10a | A | **Data-driven theme**: `ThemeSlot`, `ThemeSpec` + presets (darkPlus = today's `Theme.dark` field-wise, dark16, light), `Theme.ofSpec`, text format + `~/.config/ideil/theme.conf` (`IDEIL_THEME`), `State.themeSpec/caps/setTheme`, live apply + redraw, commands Color Theme…/Save/Reset/Light | U1 | unit: round trip for all presets, `ofSpec darkPlus == Theme.dark`, `IDEIL_THEME=light` renders blue keywords |
| U4 | B | **Progress bar + error lens**: `EngineUpdate.progressLine` forwarded, gutter `▎` from the progress line down (orange), label `⟳ L42`; first line of each diagnostic dimmed italic after the text (`IDEIL_ERROR_LENS`, toggle command) | — | scenario `52_progress_lens`; unit marker precedence, lens truncation, never on `»` rows |
| U9 | A | **Boundaries + rounded corners + command bar**: wide border hits in the GUI, `resizeNS` pointer, border highlighted while dragging (thick accent deco), double-click reset, widths persisted in `~/.config/ideil/config` (`IDEIL_CONFIG`, debounced save), `Deco.box radius/corners` + `boxFill` for popups/tabs/panes/menu, top command bar (◀ ▶, centred `file — workspace` box opening quick open, right-side layout toggles; the quick pick's input lives in the bar when visible) | U1, U10a | unit: drag press/drag/release per border, reset, config round trip, bar shifts every rect by one row; GUI stub pointer shapes, `deco box … r6 top`, quick pick query on row 0; scenario `57_boundaries` |
| U5 | B | **Project-wide search and replace**: `Ideil/UI/Search.lean` (pure merge of disk hits with open buffers) + `Ideil/Project/Search.lean` (task over `Tree.walk`, skips binaries, cap 2000), `PanelTab.search`, QuickPick input prompts, replace-in-files (open docs = one undo group each, disk via `Document.load/save`, confirm count), keys per contract | — | scenario `53_find_in_files`; unit smart case, buffer precedence, cap, stale id, two-doc undo |
| E2a | B | **Tagged goals (spans)**: `ppExprSpans` (`ppExprWithInfos` + `prettyTagged` flatten; string == `.pretty`), `goalToPlain (spans)`, `--goals-structured --spans`, `IDEIL_SPANS_CHECK` assertion | E1a (test exe) | old `goals2` expected unchanged; spans list `const` and `local` entries; unit `stripTags == pretty` at two widths |
| U6 | B | **Git marks**: `Project/Git.lean` (status `--porcelain=v1 -z -b`, `diff -U0`, `show`, run), `UI/Git.lean` parsers + `GitMark`, tree suffix marks, gutter change bars (priority diag > progress > git), status bar `⑂ branch`, commands Commit…/Stash/Refresh, `gitKick` on save/focus/F5, `IDEIL_GIT`; harness `run` step | U4, U5 | scenario `54_git_marks` on a temp repo; unit parsers + gutter + status drop rule |
| E2b | B | **Hover inside goals**: `hoverGoalTerm` (recompute goals, innermost tag at line/col, `inferType` + `ppExpr`, doc, `defOf?` via factored `resolveTargets`), `--hover-goal`, bridge `NavKind.goalHover`, `uiGoalsOf` spans → `UISpan`, `UIGoals.accomplished`; stretch: `HoverInfo.signatureSpans` | E2a | `--hover-goal` on `features.lean` 18:24 prints kind, type and an `Init/Prelude.lean` definition |
| U7 | B | **Diff view + Comparator audit**: `Ideil/Edit/Diff.lean` (LCS with cap, `changed` pairing), `DocKind.diff` read-only doc rendered side by side (`drawDiffRow`, synced scroll, Esc closes), "Git: Diff with HEAD", "Compare: Active File with…", "Comparator: Audit" (finds the Challenge/Solution pair, asks the engine for each tab's `auditDecls`, verdict + per-declaration rows in `PanelTab.audit`, opens the diff) | U5, U6, E1b | scenario `55_diff_view`; unit `diffLines` 6 cases, audit rows/verdict on hand-built data; audit end-to-end on `tests/engine` pair fixture |
| E3 | B | **Code actions**: `codeActionsAt` via `handleCodeAction` + resolve + `handleUnknownIdentifierCodeAction` + IDEIL's unused-variable `_` fix, normalised `TextEdit`s, `--code-actions`, fixture `actions.lean` (`exact?` → `Try this: exact Nat.add_comm a b`, `#guard_msgs`), bridge `NavKind.codeActions`, UI: lightbulb glyph in the marker cell, `N fixes (Alt-Enter)` status, Alt-Enter / Ctrl-. QuickPick of titles, apply as one undo group | E1a | expected files contain the Try-this title and `-> _`; scenario `59_code_actions` (embedded, `exact?` applied: buffer contains `Nat.add_comm`) |
| U8 | A | **VS Code chrome**: breadcrumbs row (`dir › file › symbol`, clickable), tab `×`, indent guides, status items (`⑂ main ⊗ 2 ⚠ 0 … Spaces: 2 UTF-8 LF {} lean4` with drop order), Outline section in the sidebar (cached symbols), infoview title buttons `⌖ ‖`, `n goals` count, `Goals accomplished!` rows in green, `[ Restart File ]`, panel `⤢ ×`, decl marks in the gutter's leading cell (`✓`/`✓✓` accomplished, `?` sorry, `!` warning, `✗` kernel failed, `⟳` pending) from `EngineUpdate.declStatus`; `ChromePrefs` gating (GUI on) | U1, U5, U6, E1b | scenario `56_chrome_tui` (`IDEIL_CHROME=on`); unit geometry invariance with chrome off, decl glyph precedence; GUI stub frame has breadcrumbs and `×` |
| U10b | B | **Theme editor page + colour picker**: `DocKind.themeEditor` tab listing every slot (group headers, swatch, hex, flags), right half = live sample file through the real `drawEditorRow` + mini infoview + status strip, `ColorPicker.lean` (hue strip, 16×8 S/L grid, RGB/hex fields, flags; keys per design; mouse incl. GUI drag), live apply to every tab, Save/Reset/Light, Esc closes; GUI pointing hand | U10a, U7 (`DocKind`) | scenario `58_theme_editor` (`IDEIL_COLORS=24`: set `token.keyword` to `ff0000`, `expect_cell_re` on the sample); unit picker arithmetic, slot edit changes the sample render |
| U11 | B | **Infoview mouse interactions** (user ask 2026-10-25: "interacting with the dropdowns and the like"; today a left press in the infoview only focuses the pane and the `▸`/`▾` toggles are keyboard-only via F6/Down/Enter): a left press on a body row sets `sel` and, when `rowToggles` has a toggle on that row (`▾ Tactic state`, `▾ case left`, `Messages`, `All messages`), toggles it, same as Enter; a press on an `All messages` row (`L12:C3 error: …`) or a `Messages` row moves the cursor to that diagnostic (as F8 does) and keeps the pane open; Left/Right on the selected row collapse/expand it (VS Code tree idiom); wheel keeps scrolling without changing `sel`; the collapsed set survives a goals refresh when the goal count is unchanged (existing rule, now tested) and `sel` is clamped when rows disappear; GUI pointer `pointingHand` over toggle and jump rows (`IdeilGui.shapeAt`); the title row is never a toggle (U8 adds `⌖ ‖` there and extends `rowToggles` with `pin | pause | restart`: U11 lands first and U8 merges onto it). Hook: `Reduce` `.press` `| some .infoview =>` becomes `RunInfoview.press s m` (row → `rowToggles`, col ignored except for the title row). Tests: unit (press on the `Tactic state` row collapses it and a second press expands; press on a hypothesis row only selects; press on an `All messages` row moves the cursor to its line; collapsed `case left` survives a goals update with the same count; wheel leaves `sel`); `GuiFeatures`: pointer `pointing-hand` over a header row and `arrow` over a hypothesis row; pty scenario `60_infoview_mouse.txt` (100x30, `ok.lean`, `raw \e[<0;C;RM` press on the `▾ Tactic state` row → `▸ Tactic state`, press again → `▾`, F10 off, expand `All messages`, press on a row → `Ln N, Col M` in the status bar); `tests/gui/infoview_click.txt` for `gui-drive.sh` (mouse press on the row, shot shows `▸`), run by `gui-smoke.sh` | F-A | scenario 60 green; GUI stub pointer lines; gui-smoke PASS |
| U3b | A (conditional) | **Single-binary launcher**: fold `mac/launcher.m` into `c/ideil_gui_cocoa.m` run from the entry trampoline before the Lean thread (Apple Events, dialog, PATH), `CFBundleExecutable=IDEIL`; only if `mac-menu-check.sh` still fails after U3 | U3 | `mac-menu-check.sh` PASS; `bundle-app.sh --test` PASS |
| QA-0 | solo | **QA tooling (prerequisite for every manual QA pass)**: `IDEIL_GUI_SHOT` captures the full window framebuffer via `LoadImageFromScreen` at the end of the frame (decorations, cursor, popups included; Retina resolution) instead of the canvas texture; a permanent scripted driver `IDEIL_GUI_SCRIPT=<file>` (one step per line: `wait <ms>`, `key <name>` using the harness key names, `type <text>`, `mouse press|release|drag|wheel <col> <row> [left|right]`, `shot <png>`, `quit`), replacing the demo-key hack in `IdeilGui/Demo.lean`; `scripts/gui-drive.sh <script> [file]` that builds, runs the app with the script and prints the shot paths; `scripts/mac-window-shot.sh` using `screencapture -l <windowid>` (works once Screen Recording is granted; prints a clear message otherwise); `scripts/mac-drive.sh` (osascript/System Events helpers, now that the user granted Terminal both Screen Recording and Accessibility: `activate`, `click <x> <y>` in screen points, `rightclick`, `drag <x1> <y1> <x2> <y2>`, `key <keystroke> [cmd|shift|alt|ctrl…]`, `menu <Menu> <Item>` (clicks a real menu-bar item), `menus` (lists the menu bar), `window` (prints the IDEIL window's id and bounds so cell coordinates map to points), `shot <png>` via `screencapture -l <windowid>`, `fullshot <png>`); `docs/QA-GUI.md` describing the two ways an agent drives the app (real input through `mac-drive.sh` for QA passes; `IDEIL_GUI_SCRIPT` for deterministic smoke/CI) and how to read the PNGs with the Read tool. GUI stub check for the script parser; a sample script `tests/gui/qa_smoke.txt` run by `gui-smoke.sh`; `scripts/mac-menu-check.sh` (U3's verification) is built on `mac-drive.sh menus` | U1 | `gui-drive.sh tests/gui/qa_smoke.txt tests/fixtures/ok.lean` writes PNGs that show the pane lines and the tab box; `mac-drive.sh window` prints the IDEIL window bounds; `mac-drive.sh click` on the file tree opens a file and `mac-drive.sh shot` shows it (an agent-run end-to-end check recorded in the status file) |
| QA-A | solo | **Manual QA pass A: every existing feature in the real app** (right after QA-0, before any further coding dispatch): a single agent reinstalls the app from the merged tree and walks the complete round-1/round-2 feature list from `docs/NIGHT-REPORT-2.md` section (b) with real mouse and keyboard (`mac-drive.sh`) and real captures, in the app and the TUI, on real files (IDEIL repo, Rokicki, Mathlib): open/edit/save/undo grouping, tabs, selection + clipboard, mouse selection/wheel, highlighting and bracket match, abbreviations (`\alpha`, `\<>`, Tab/Space/Enter finalisers), auto-indent/comment/line ops, find/replace, Problems/F8, palette/quick open/go-to-line/outline, file tree (open, reveal, long names, binaries), infoview (goals, pin, scroll, sections, auto-show), hover/definition (in-file, Init, Mathlib)/back/forward/references/rename/completion, build panel + F7 + errors in other files, HiDPI/zoom/title/close-confirm/recovery/restore, the external engine on a file with `#eval`, every status bar state, every key in the key map, Cmd-as-Ctrl, resize storms, 40x12, 300x80; tries to break each one (rapid typing, huge paste, 50k-line file, kill the engine, unplug the display size); writes `docs/qa/round4/PASS-A.md` and `BUGS.md` QA6-A* rows with repros | QA-0 | findings file; PNG evidence; each bug reproducible |
| F-A | next | **Fix pass A**: every P0–P2 from QA-A and quick P3s, regression scenarios, before the coding slots resume | QA-A | qa.sh PASS |
| QA-1 | solo | **Manual QA pass 1: look, menus, context menus, terminal** (after QA-A, U1, U3, U2, T3): a single agent, no worktree, drives the real `/Applications/IDEIL.app` with real mouse and keyboard through `scripts/mac-drive.sh` (Accessibility) and reads real window captures (Screen Recording), plus the TUI through the harness, on real files (the IDEIL repo, Rokicki, `/tmp/ideil-preflight-mathlib`), and tries to break them: borders at every window size and zoom, rounded tabs with 10+ tabs, menu bar via osascript and by hand-scripted key equivalents, right-click in every region incl. read-only tabs and the tree, the terminal with `vim`, `less`, `git log`, `lake build`, a 50k-line `yes`, resize storms, Ctrl-C/Ctrl-Z/Ctrl-D, closing the app with a running shell; the infoview checklist (first pass after U11: every click target in the pane); writes `docs/qa/round4/PASS-1.md` + `BUGS.md` QA6-* rows with repros | U1, U3, U2, T3, U11 | findings file; each bug reproducible by its repro |
| F-1 | next | **Fix pass 1**: every P0–P2 from QA-1, quick P3s, regression scenarios | QA-1 | qa.sh PASS |
| QA-2 | solo | **Manual QA pass 2: engine, status, chrome** (after E4b, E1b, U4, U8): supervised engine on Rokicki and Mathlib files (open-to-idle time, RSS over 30 min of editing incl. 10 header edits, kill the worker mid-request, runaway `#eval`, deep recursion), ✓/sorry/error marks on every file of Rokicki vs `lake build` output, progress bar on `Heavy.lean`, error lens on long messages, breadcrumbs/outline/status items/infoview buttons/panel buttons, external engine fallbacks; + the infoview checklist; `PASS-2.md` | E4b, E1b, U4, U8, U11 | findings; worker RSS table |
| F-2 | next | **Fix pass 2** | QA-2 | qa.sh PASS |
| QA-3 | solo | **Manual QA pass 3: search, git, diff, audit, code actions, goal hover** (after U5, U6, U7, E3, E2b): find/replace across Rokicki (incl. replace-in-files then `git diff` to confirm exact edits), git marks after real commits/stash/branch switch, diff view on large files, Comparator audit on the real pair and on a deliberately broken solution (statement changed, extra axiom, sorry), `exact?`/`simp?` suggestions applied on Mathlib-backed goals, hover on goal terms in `Chi4.lean`; + the infoview checklist; `PASS-3.md` | U5, U6, U7, E3, E2b, U11 | findings |
| F-3 | next | **Fix pass 3** | QA-3 | qa.sh PASS |
| QA-4 | solo | **Manual QA pass 4: boundaries, command bar, theme editor** (after U9, U10b): drag every border to its limits in both shells, double-click resets, persistence across restarts, command bar quick pick, theme editor: every slot, picker extremes (black/white/greys), hex typos, save/reload, light preset legibility on every pane, 16-colour TUI rendering of a custom theme; `PASS-4.md` | U9, U10b | findings |
| F-4 | next | **Fix pass 4** | QA-4 | qa.sh PASS |
| Q | solo | **Final QA round** (both shells, whole product): 30+ scenarios across every round-3 feature, Rokicki end to end, a 20-min soak under the supervised engine with RSS, `docs/qa/round4/FINDINGS.md`, QA6 table consolidated, the infoview checklist in full | F-4 | findings file; every bug with a repro |
| F | next | **Final fix round**: every P0–P2 and quick P3s | Q | qa.sh PASS; BUGS rows updated |
| R | A | **Final regression + report**: qa.sh, engine (3 engines), gui tests, purity, mac-smoke, `mathlib-check`, `bundle-app --dmg --install`, `docs/NIGHT-REPORT-3.md` (feature table, key map, menus, measurements incl. worker RSS and VT throughput, decisions to review, open bugs, next steps), HANDOFF/MAC-APP updates, memory | F | report complete, pushed, app reinstalled |

Order per slot. **A**: U1 → E4a → [QA-0 → QA-A → F-A, solo] → E4b → U3 → U2 → U10a → U9 → U8 → (U3b) → R.
**B**: E1a → E1b → U11 → T2 → T1 → T3 → U4 → U5 → E2a → U6 → E2b → U7 → E3 → U10b.
Cross-slot needs are explicit; when a slot would wait, the orchestrator pulls the next package whose needs
are met (e.g. U9 before U10a is not allowed, but U8 may run before U3b).

**Manual QA rule (user's instruction):** QA passes run **solo** and use the QA-0 tooling. The user has granted Terminal both Screen Recording and Accessibility (verified from this session on 2026-10-25 22:13: `screencapture -x` and System Events menu queries work), so QA agents drive the real app with real clicks, drags, keystrokes and menu-bar clicks via `scripts/mac-drive.sh`, look at real window captures with the Read tool after every step, and only fall back to the `IDEIL_GUI_SCRIPT` driver for deterministic repros to file in `BUGS.md`. Each QA pass reinstalls the app from the merged tree first (`bundle-app.sh --install`) and records what it saw (PNG paths under `docs/qa/round4/shots/`, gitignored). When a QA pass's prerequisites are all
merged, the orchestrator lets the other slot finish its current package, dispatches nothing new, and
runs the QA agent alone (no worktree, against the merged branch, real files, both shells, trying to
break things). Its fix pass runs next, also alone, before the two coding slots resume. QA agents never
change code; fix agents never change behaviour beyond the filed bugs. Expected timeline with the four
passes: about 14–16 hours of wall clock across two nights. Hot spots the orchestrator
resolves: `State.lean` (append-only blocks), `Update.lean` (hook lines), `View.lean` (per-package draw
functions), `EngineBridge.lean` (one slot per package), `Types.lean`/`EngineMain.lean`/`run.sh`
(append-only), `App.lean` (job arms), `Panel.lean` exhaustive matches, `Commands.lean`/`KeyMap.lean`/
`Run.lean` (one line each), `harness_py.py` (keys/steps/env defaults: `IDEIL_ERROR_LENS/GIT/CHROME/
CONFIG/THEME=off`).

**Infoview coverage (user's instruction, 2026-10-25):** every manual QA pass from QA-1 on, and Q, executes this
checklist in the real app (`mac-drive.sh`, real captures) and in the TUI, on `ok.lean`, `unsolved.lean`, a Mathlib
file (`inst✝`, long hypotheses) and a Rokicki file, and records a row per item in its PASS file: F9 toggle and
Ctrl-Shift-Enter; auto-show on the first goals; click on `▾ Tactic state`, `▾ case …`, `Messages`, `All messages`
(collapse, expand, state kept while typing and after the goal count changes; reset when it changes); F6 into the pane,
Up/Down/PgUp/PgDn/Home/End, Enter and Left/Right on every row kind; click and Enter on an `All messages` row jumps
to the diagnostic; wheel scroll in a 10-row pane with 40 body rows, then keyboard navigation (`sel` visible);
Ctrl-K Ctrl-P pin, edit elsewhere, goals stay, unpin; infoview width via Ctrl-Alt-Left/Right and by dragging the
border; `⌖ ‖` buttons and `[ Restart File ]` once U8 is in; `Goals accomplished ✓`, `n goals`, coloured goal spans and
hover on a goal term (F4, mouse rest) once E2a/E2b are in; read-only tab `(read-only file; no engine)`; 40x12 and
300x80; stale marker while the engine is busy; `IDEIL_INFOVIEW_AUTO=off`. Anything that does not react to a click
that looks clickable is a bug.

## Verification (end of round)

1. `bash scripts/qa.sh`, `bash tests/engine/run.sh` (embedded = supervised outputs), `bash scripts/mac-smoke.sh`,
   `bash scripts/mac-menu-check.sh`, `bash scripts/bundle-app.sh --dmg --install` all PASS.
2. In `/Applications/IDEIL.app` on the Rokicki project (v4.35.0, Mathlib cached): the menu bar shows
   IDEIL with File/Edit/View/Go menus; pane borders are lines, tabs rounded, borders drag with a resize
   pointer, the command bar opens quick open; `Chi4.lean` shows ✓ marks on proven theorems, orange
   progress while elaborating, inline errors; the infoview shows coloured goals, "Goals accomplished",
   hover on a goal term, `n goals`; right-click gives Go to Definition/Rename/Copy; Alt-Enter on a
   `sorry` theorem offers `exact?`'s suggestion; Cmd-Shift-F finds across the project; the tree shows
   `M` marks and "Git: Diff with HEAD" opens the side-by-side view; "Comparator: Audit" reports the
   challenge/solution verdict; Ctrl-` opens a zsh that can run `lake build`; the theme editor recolours
   the sample live and persists.
3. Terminal `ideil` at 120x40 in Terminal.app: the same features with `│` borders, Alt-` terminal,
   Shift-F10 menus, `IDEIL_CHROME=on` chrome.
4. Memory: 20-minute soak and `--header-cycles 6` under `supervised` stay under 400 MB in the parent;
   Ctrl-R stops a runaway `#eval` (QA1-06 closed), overflow no longer aborts the editor (QA1-02 closed).
5. Language bar still ≥ 90% Lean; `docs/PURITY.md` lists `c/ideil_pty.c`, `c/ideil_gui_menu.m` and any
   moved shim code, each under 100 lines.
