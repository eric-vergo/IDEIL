# IDEIL round 2 plan: editor features, infoview, file tree, navigation, GUI polish

## Context

The overnight build delivered a working Lean IDE in Lean (terminal `ideil` and the raylib
`IDEIL.app`), but the editor is minimal: one file, no selection or clipboard, no colouring beyond
diagnostics, a plain-text goals pane, keys only, 16 colours, fixed layout. The user wants it to feel
like VS Code with the Lean extension: syntax highlighting, an infoview, a file tree on the left,
go-to-definition and friends, plus the usability features that make an editor usable daily.

Decisions already made by the user:
- TUI and GUI get every feature (both share `Ideil/UI`; pty scenarios and GUI stub tests gate merges).
- Engine features are **embedded only**; the external engine returns `none` and the UI says
  "not available with the external engine".
- Integrated terminal: skipped this round.
- `#eval` guard default becomes `warn` (stay embedded, one message); `IDEIL_EVAL_GUARD=external` keeps
  the old routing. Honest cost: runaway `#eval` unstoppable in-process (QA1-06), deep recursion aborts
  the process (recovery file saves edits).
- VS Code-like key map, moving Ctrl-G → go to line (infoview F9), Ctrl-B → sidebar (build F7),
  F1 → command palette (help box becomes a palette entry), Ctrl-H → Backspace (QA2-08 fixed).
- Autonomous overnight-style build, same protocol as `docs/PLAN.md`; **no drop order**: run until every
  package is merged, a second night if needed.

Exploration findings that shape the work (verified in tree and toolchain):
- `update : State → Key → State × Array Cmd` is pure; effects run in `App.step` and a duplicated copy in
  `IdeilGui/Loop.lean`. No mouse anywhere; `Key` has no modifiers.
- `Screen`/`Style` are 16-colour; pyte reports truecolour as hex, so diagnostics must keep `std` colours
  (pty tests assert `fg == "red"`); pty tests pin today's geometry at 80x24 (text at col 6, status last
  row, `| Goals` header), so the layout model must reproduce it for one document with the sidebar off.
- `Embedded.lean` imports all of `Lean.Server`; the toolchain's request handlers (`handleHover`,
  `handleCompletion`, `handleDocumentSymbol`, `computeSemanticTokens`, `findModuleRefs`,
  `goalToInteractive`) are callable in-process by building a `RequestContext` on the existing
  `toEditableDocument`. `handleDefinition` cannot be used as is: `documentUriFromModule?` resolves via
  `IO.appDir/../src/lean`, which is ideil's own bin, so module → source path must be ours.
- Lean's semantic tokens only give keyword / variable / property / function / sorry-like: a Lean lexer
  is needed for comments, strings, numbers, attributes.
- `Embedded.openDoc` re-points one engine at another file; `Lean.initSearchPath` is process-global:
  one engine instance, following the active tab.
- C shim budget: `c/ideil_gui.c` 94/100 lines, `c/ideil_gui_main.c` 79; new C goes in new files.

The three detailed designs (core architecture, embedded engine surface, editor/GUI layer) were produced
by planning agents; their full text is written to `docs/plan2/{core,engine,editor}.md` in Phase 0 and
is the reference for every brief. This file is the contract.

## Interface contract (names pinned; briefs use these verbatim)

Events (`Ideil/Term/Input.lean`): `Mods {shift alt ctrl}`, `MouseButton`, `MouseKind (press | release |
drag | wheelUp | wheelDown)`, `Mouse {kind button col row mods clicks}`, `Event = key k mods | mouse m |
resize cols rows | focus gained | closeRequest | tick nowMs | app (m : AppMsg)`. `Key` unchanged plus
`Event.toKey?` so `decodeString`/old tests keep working. `AppMsg` (in `Ideil/UI/State.lean`) carries
async shell answers: `dirLoaded path entries | treeScanned paths | clipboard text | fontChanged cols rows`.
TUI: SGR 1006 mouse + focus reporting on; `IDEIL_NO_MOUSE=1` off. GUI: new `c/ideil_gui_input.c`.

State (`Ideil/UI/State.lean`): `EditorDoc {buf undo doc scrollLine scrollCol anchor diagnostics goals
semTokens lex readOnly overwriteArmed}`, `State {docs active cols rows mode overlay focus prefs theme
message labels build infoview sidebar find panel nav completion hover chord clipboard nowMs drag}`;
projections `State.buf/doc/undo/diagnostics/showGoals/editorRows/…` keep old callers compiling;
`State.ofDoc` for tests. `Cmd` adds `saveAll | openFile path readOnly goto | docSwitched | setClipboard |
requestPaste | setTitle | io (job : AppJob)` with `AppJob = listDir | scanWorkspace | writeRecovery |
removeRecovery | setFontSize | rename pos name`. `Layout`/`Rect`/`Focus (editor | sidebar | infoview |
panel)` in `Ideil/UI/Layout.lean`; overlays `Overlay = quickPick | popup | hover | find`.
`Platform {setClipboard getClipboard setTitle setRecovery …}`; `App.applyEvents/afterTick/runWith` shared
by both shells. `Color` adds `idx n | rgb r g b`; `Style` adds `italic`; `Theme` in `Ideil/UI/Theme.lean`
(dark default; diagnostics stay `std`). `Ideil/Term/Width.lean` wcwidth; `Cell.cont`.

Engine (`Ideil/Engine/Types.lean`, all new fields defaulted): `HoverInfo {signature doc range}`,
`Location {path range selection module? isFallback}`, `CompletionItem/Completions`, `Token/Tokens
{tokens version coveredThroughLine complete}`, `Symbol {name kind range selection depth}`, `Hyp`, `Goal`,
`StructuredGoals {goals isTermGoal termRange?}`, `TextEdit`; fields `hoverAt`, `definitionAt`,
`completionsAt pos maxItems resolveTop`, `semanticTokens`, `symbols`, `referencesAt`, `renameAt`,
`goalsStructuredAt pos width`. `goalsAt`/`Goals` untouched (engine test expectations stay valid).
Lexer `Ideil/Lang/Lex.lean`: `Kind`, `State`, `Span`, `scanLine`, `LexCache.rescan`, `overlay`.
Commands `Ideil/UI/Commands.lean` (closed `Command` inductive, `title`, `run`), `Ideil/UI/KeyMap.lean`
(`lookup : Focus → Event → Option Command`, `keysFor`), `Ideil/UI/QuickPick.lean`, `Ideil/UI/Fuzzy.lean`.

Key map (TUI; GUI adds Cmd=Ctrl and the listed extras): Ctrl-S/Q/Z/Y/X/C/V/A; Ctrl-F find (twice =
replace; GUI Ctrl-Alt-F, shown Cmd-Alt-F, since F-A/WP3-U3 made Cmd-H Hide); F3/Shift-F3 next/prev match; Ctrl-G go to line; F1 palette (GUI Ctrl-Shift-P);
Ctrl-P quick open (`>` commands, `@` symbols, `:` line); Ctrl-T outline (GUI Ctrl-Shift-O); Ctrl-/
comment; Ctrl-D duplicate line; Alt-Up/Down and Ctrl-Shift-Up/Down move line; Ctrl-Left/Right and ESC b/f
words; Alt-Backspace/Alt-D delete word; F8/Shift-F8 next/prev diagnostic (Ctrl-E alias); F10 problems;
F7 build (GUI Ctrl-Shift-B); Ctrl-B sidebar; F6/Shift-F6 focus cycle; F9 infoview (GUI
Ctrl-Shift-Enter); Ctrl-K Ctrl-P pin; F12 / Ctrl-] / Ctrl-click definition; Alt-Left/Right, Ctrl-O
back/forward; Ctrl-K Ctrl-I / F4 hover; Shift-F12 references; F2 rename; Ctrl-Space completion;
Ctrl-W/Ctrl-PgUp/PgDn/Alt-1..9 tabs; Ctrl-Shift-Left/Right pane width; F5 refresh tree; GUI Ctrl-= / - /
0 zoom; Ctrl-L redraw, Ctrl-R restart; Esc closes the topmost thing (completion → hover → abbrev → find →
selection → panel → message). Help box = palette entry "Help: Key Reference".

## Work packages

Two slots, worktree isolation, `model: "opus"`; acceptance on the merged tree before merge; push after
every merge; decision file per deviation; `docs/status/WP-xx.md` per package; heartbeat every 40 min;
`docs/NIGHT-LOG-2.md` is the resume point. Common acceptance for every package: `source scripts/env.sh &&
lake build --wfail && ./.lake/build/bin/ideil-test && ./.lake/build/bin/ideil-gui-test && bash
scripts/purity-check.sh && python3 -m unittest discover -s tests/pty -v` (engine packages also
`bash tests/engine/run.sh`). Each package: goal, owned files, specific acceptance. Details for each are
in the design docs; briefs copy the relevant section.

Phase 0 (orchestrator): write `docs/PLAN-2.md` (this contract) and `docs/plan2/{core,engine,editor}.md`
(the three designs verbatim); add `ideil-gui-test`, `purity-check` stages to `scripts/qa.sh`; start
`docs/NIGHT-LOG-2.md`; arm heartbeat; dispatch WP-A and WP-L1.

| # | Slot | Package | Needs | Acceptance (beyond common) |
|---|---|---|---|---|
| A | A | **Events + shared loop + Platform**: `Event`/`Mods`/`Mouse`, SGR-1006 + modifier decoding, GUI `c/ideil_gui_input.c` (mouse, clipboard, title) + `IdeilGui/Mouse.lean`, `App.applyEvents/afterTick/runWith`, `Platform` (TUI: OSC 52 clipboard write, OSC 2 title), GUI close button → `closeRequest` → confirm-quit, `.tick` | Phase 0 | unit: decoder cases (`CSI 1;2A`, `CSI <0;10;5M`, drag, wheel, `CSI Z`, `ESC x`), closeRequest on dirty → confirmQuit; GUI stub: packed mouse decode, resize/close events, `title` in log; pty suite unchanged |
| L1 | B | **Lean lexer**: `Ideil/Lang/Lex.lean` (`scanLine` with carried state: nested/doc comments, strings incl. `s!"{}"` holes and raw strings, chars vs `h'`, numbers, static keyword list, `#command`, `@[…]`, sorry), `LexCache.rescan`, `overlay` | Phase 0 | unit: the 10 lexer cases + whole-fixture end state `normal` + 10k lines < 200 ms |
| B | A | **Layout, focus, colour, theme, overlay plumbing**: `Layout.lean` (rects reproducing today's 80x24 geometry; tab bar hidden for one doc; collapse order panel → sidebar → infoview), `Focus` + F6 cycling + per-pane scrolling + wheel/drag, `Color.idx/rgb`, `italic`, `Ansi` 38;2 / 38;5 with `COLORTERM` detection + `IDEIL_COLORS` override and quantisation, `Theme.dark`, `Overlay` types with generic `promptKey`/`drawPrompt`/`drawPopup`, `BuildPanel.scroll` | A | unit: `layout` at 80x24 / 100x30 / 50x20 / 40x12, `Layout.hit`, `Ansi.sgr` rgb+italic, quantisation, F6 skips hidden panes; GUI stub `rgb`/`italic` strings; scenario `10_focus_cycle`; `harness_py` forces `IDEIL_COLORS=16` |
| E1 | B | **Request plumbing, hover, structured goals**: `Types.lean` additions (all of section 1 of the engine design), `Embedded/Requests.lean` (`mkRequestContext`, `runRequest` with timeout, cancel-on-edit in `startRun`), `hoverAt`, `Embedded/Goals.lean` (`goalToPlain` at width, insert/remove flags, term goal), `ideil-engine --hover/--goals-structured/--width`, fixture `features.lean`, `run.sh` embedded-only section, external prints `unavailable` | L1 | `tests/engine/run.sh` green with old `.expected` unchanged and new hover/goals2 files; external `--hover` prints `unavailable` |
| C | A | **Multi-document + selection + clipboard + undo grouping + engine follows tab**: `EditorDoc`, `docs/active`, tabs (open/switch/close with confirm, `*` dirty, title), `Buffer` ranges/word motions, `anchor` selection with Shift/mouse drag/double-triple click, Ctrl-X/C/V/A, `Undo.recordGrouped`, `EngineBridge.onDocSwitched` + `switchEpoch` + per-path `EngineUpdate`, `guardEngine` shared in the bridge with default `warn`, `ideil a.lean b.lean`, read-only tabs | B | unit: selection/typing replace, Ctrl-A/X/V cmds, word motions, grouping incl. 1 s gap, tab ops, stale update dropped; GUI stub openFile/paste; scenarios `11_selection_clipboard`, `12_tabs`, `13_undo_grouping`; guard tests flipped (`QA1-01` scenario sets `IDEIL_EVAL_GUARD=external`, `test_crash.py` updated); decision `eval-guard-default.md` |
| E2 | B | **Definition, references, rename, symbols**: `Ideil/Project/SrcPath.lean` (`LEAN_SRC_PATH` from `lake env`, `.lake/packages/*`, sysroot `src/lean/{lake,}`; never `IO.appDir`), `SetupResult.srcPath`, `Embedded/GoTo.lean` (own dispatch mirroring `locationLinksOfInfo`; `findModuleOf?` + `findDeclarationRanges?`), `referencesAt`/`renameAt` via `findModuleRefs`, `symbols` via `toDocumentSymbols` on the finished prefix, CLI `--def/--refs/--rename/--symbols`, lakeproj cross-package `--def` | E1 | `run.sh` green; `--def` on `Nat.add_comm` prints an existing `$SYSROOT/src/lean/Init/...` path; lakeproj `--def` resolves `$ROOT/Lakeproj/A.lean` |
| D | A | **Wide characters**: `Ideil/Term/Width.lean`, `Cell.cont`, `putStr`, Ansi skips `cont`, GUI continuation-first runs, cursor x by width, `ensureVisible` in cells, mouse col → codepoint | B | unit: `charWidth` table, `putStr "a漢b"`, cursor after `漢`; GUI stub plan order; scenario `14_wide_chars` (`Ln 1, Col 12` with pyte wcwidth) |
| E3 | B | **Semantic tokens + completion**: `semanticTokens` (delta decode via `Pos.ofLsp`, `coveredThroughLine`), `completionsAt` (`insertReplaceSupport`, sort/truncate, resolve top N), CLI `--tokens/--complete` | E1 | `run.sh` green; `--tokens` lists `sorryLike` and `function`; `--complete Nat.su` lists `Nat.succ` in top 20 with detail |
| P1 | A | **Commands, key map, QuickPick, qa/harness stages**: `Commands.lean` (every constructor; unimplemented → "Not available yet"), `KeyMap.lean`, `QuickPick.lean` (commands/files/symbols/line/input modes), `Fuzzy.lean`, F1 palette / Ctrl-P / Ctrl-G / Ctrl-T, Ctrl-H = Backspace in the decoder, help box as palette entry, harness `expect_cell` step + new key names, updated scenarios `04`, `QA1-17`, `QA2-03`, `05`, `QA1-15`, `test_engine_ui.py`/`test_project.py` key renames (F9, F7) | C, D | unit: every command has a title, no TUI key collision per focus, palette filter, `:42` jump, Esc restores; scenarios `20_palette`, `21_goto_line`, `22_ctrl_h_backspace` |
| P3 | B | **Syntax highlighting + decorations**: `Ideil/UI/Highlight.lean` (per-doc `LexCache` kept current in `State.prepareFrame`, semantic overlay with per-line text identity check), layered `drawEditorRow` (base, current line, lexer, semantic, trailing ws, selection, find, bracket match, abbrev underline, diagnostics last with today's fg rule), `Ideil/Edit/Brackets.lean`, Theme token slots, bridge requests `semanticTokens` on idle and every 1 s while busy | B, L1, E3 (overlay written against the contract if E3 is late) | scenarios `29_highlight_colours` (`expect_cell`), `30_current_line_bracket`, `QA_truecolor_env`; `test_engine_ui` red-fg assertions pass; 50k-line fixture frame < 100 ms (unit timing) |
| P2 | A | **Editing ops + unicode abbreviations**: `Ideil/Edit/{Indent,Comment,Words,LineOps}.lean`, `Abbrev.lean` state machine (eager unique, space/Enter/Tab finalise, Backspace shrink, Esc cancel, own undo step), `AbbrevTable.lean` generated by `scripts/gen-abbrev.py` from vscode-lean4's `abbreviations.json` (committed under `vendor/`, Apache-2.0 notice in `docs/THIRD-PARTY.md`, `--check` qa stage), `Command.run` cases in `Ideil/Edit/Run.lean` | P1, P3 | unit: 12 abbrev cases, indent/comment/word/line ops incl. unicode idents; scenarios `23_auto_indent`…`28_abbrev_eager_space_tab`; `01_open_type_save` unchanged |
| P4 | B | **Find/replace, bottom panel tabs, diagnostics navigation, nav stack**: `Find.lean` (bar above the message line, literal smart-case, all-match highlight, replace one/all in one undo group), `Panel.lean` wrapping `BuildPanel` with Build/Problems/References tabs, F8/Shift-F8 by position, Problems lists all open docs + build entries, `Nav.lean` back/forward | P1, P3 | scenarios `31_find_bar`, `32_replace_all`, `33_problems_panel`, `34_diag_next_prev`; unit replace-all one undo, F8 order, cross-file jump emits `openFile` |
| P5 | A | **Infoview**: `Infoview.lean` (`InfoviewState`, pure `render` to cell rows at width, `rowToggles`, sections Tactic state / Expected type / Messages at cursor line / All messages, collapsible goals, `⊢` styling, inserted/removed hyp marks, pin, stale marker, auto-show once per doc), bridge fills `EngineUpdate.goals` from `goalsStructuredAt (pinned.getD cursor) width`, external engine → plain pseudo-goal from `goalsAt`, F9/F6/Ctrl-K Ctrl-P, width resize | E1, P2 | unit golden render for a two-goal fixture at width 40, toggles, pin, scroll bounds; scenarios `35_infoview_sections`, `36_infoview_pin_scroll`; `test_engine_ui` goal assertions updated to `⊢` rows |
| P6 | B | **File tree sidebar + quick open + recent files**: `FileTree.lean` (lazy tree, dirs first, hides `.lake/.git/node_modules/.DS_Store`, ▸/▾, `●` dirty, reveal, width 28 clamp, F5), `Ideil/Project/Tree.lean` (listDir/stat via `Ideil.Rt.IO`, workspace scan capped 20k, depth cap), `AppJob.listDir/scanWorkspace` in the shell, Ctrl-B, hidden below 100 cols with message, quick-open files mode, `~/.config/ideil/recent`, GUI default 140x40 with sidebar on | P4, C | scenarios `37_sidebar_tree` (120x40 `$TMP` project with nested dirs and ignored folders), `38_sidebar_80x24_hidden`, `39_quick_open`; unit flatten/sort/reveal/width; GUI stub click-to-open |
| P7 | A | **Engine-backed navigation UI**: `Hover.lean` popup (Ctrl-K Ctrl-I / F4; GUI mouse hover after 600 ms), definition (F12 / Ctrl-] / Ctrl-click; opens other files read-only when outside the workspace; message with module name if unresolved), back/forward, references into the panel, rename via QuickPick input applied as one undo group, outline (Ctrl-T / `@`), `Completion.lean` popup (Ctrl-Space, auto after `.` or 2 ident chars outside comments/strings, 150 ms debounce, prefix filter, Tab/Enter accept), bridge single-flight per request kind keyed by `(pos, version)`, "not available with the external engine" | E2, E3, P5, P4 | scenarios `40_goto_definition` (in-file + into `Init`), `41_hover_peek`, `42_references_rename`, `43_completion_popup`, `44_outline` on `tests/fixtures/nav.lean`; unit completion filter/accept, rename one undo, nav stack |
| P8 | B | **GUI layer**: `c/ideil_gui_font.c` (font load moved + metrics from `MeasureTextEx` + `set_font_size`), `c/ideil_gui_win.c` (shot/size moved + title + DPI + cell setters, `c/ideil_gui.h`), `ideil_gui.c` HiDPI flag + `GetRenderWidth` + Alt bit + Ctrl-symbol keys, stderr log parity, `Backend` fields (`fontMetrics`, `setFontSize`, `dpiScale`, `setCursorShape`), zoom Ctrl-=/-/0, HiDPI cells from font, title with `•`, recovery file written 2 s after dirty edit and removed on save/quit, `Ideil/UI/Launch.lean` shared `chooseEngine` for both mains, `Loop.lean` as thin adapter over `App.runWith`, `gui-smoke.sh` demo extended (F9, Ctrl-B, `\alpha`, close + confirm), `LeanTests/GuiFeatures.lean` stub checks for every merged feature, PURITY rows, `bundle-app.sh --test` | P6, P7 | `ideil-gui-test` all green; purity-check with five GUI C files each < 100 lines; `gui-smoke.sh` PASS; `scripts/bundle-app.sh --test` PASS; canvas screenshot reviewed |
| Q1 | A | **QA round 3** (no worktree): agent drives TUI via harness and GUI via `IDEIL_GUI_DEMO`/screenshots through 25 scenarios covering every new feature (mouse in TUI via SGR bytes, abbreviations, tabs, find, infoview on Mathlib file from `/tmp/ideil-preflight-mathlib` if present, sidebar on a Lake project, definition into Init, completion, HiDPI app), 20-min monkey soak with RSS, writes `docs/qa/round3/FINDINGS.md` and `docs/qa/BUGS.md` entries | P8 | findings file; every bug has a repro |
| F1 | B | **Fix round 3**: all P0/P1 and the P2s that are quick, each with a regression scenario | Q1 | `qa.sh` green; BUGS.md updated |
| R | A | **Final regression + report**: `qa.sh`, engine, gui tests, purity, `mac-smoke.sh`, `bundle-app.sh --dmg --install`, `docs/NIGHT-REPORT-2.md` (feature table TUI/GUI, key map, measurements, decisions, open bugs, next steps), update `docs/HANDOFF.md`, `docs/MAC-APP.md`, memory | F1 | report complete; branch pushed; app reinstalled in /Applications |

Order per slot: A: A → B → C → D → P1 → P2 → P5 → P7 → Q1 → R. B: L1 → E1 → E2 → E3 → P3 → P4 →
P6 → P8 → F1. Cross-slot waits are explicit in "Needs"; when a slot would wait, the orchestrator pulls
the next package whose needs are met. Shared-file hot spots (orchestrator resolves): `State.lean`
(packages append fields in their own block), `Update.lean` (dispatch through `KeyMap`, each package adds
its handler in its own `Ideil/UI/Run*.lean` / `Ideil/Edit/Run.lean`), `View.lean` (P1 adds one overlay
hook line; P3 owns `drawEditorRow`; P5 replaces `drawGoals`; P6 fills `drawSidebar`), `EngineBridge.lean`
(C, P3, P5, P7 each add one single-flight slot following `startGoals`).

Brief constraints (every package): `source scripts/env.sh`; worktree agents symlink `vendor/lean4lean`
and `tests/harness/node_modules`; `git merge --ff-only claude/ideil-research-scope-az6yia` first; Lean
only, C only in `c/` under 100 lines and listed in `docs/PURITY.md`; no edits outside owned files except
the designated hook lines; every deviation → `docs/decisions/WP2-xx-<topic>.md`; report = changed files,
test output verbatim, deviations, open issues; attribution line `Co-Authored-By: Claude Fable 5.1
<noreply@anthropic.com>`; commit only what passes at the 90-min box.

## Verification (end of night)

1. `bash scripts/qa.sh` (now including `ideil-gui-test`, `purity-check`, `abbrev-sync`), `bash
   tests/engine/run.sh`, `bash scripts/mac-smoke.sh` all PASS on the merged tree.
2. `bash scripts/bundle-app.sh --test --dmg --install`; open `/Applications/IDEIL.app` on
   `tests/fixtures/lakeproj`: sidebar lists the project, highlighting visible, F9 infoview shows
   hypotheses and `⊢`, F12 on `Nat.add_comm` opens `Init/.../Nat` read-only, Ctrl-Space lists completions,
   `\alpha` → `α`, Ctrl-F finds, Ctrl-P opens files, mouse click/drag/wheel work, Cmd-= zooms, close
   button asks on dirty. Screenshots in `docs/qa/round3/`.
3. Terminal: `ideil a.lean b.lean` at 120x40 in Terminal.app: tab bar, Ctrl-B sidebar, mouse click
   places cursor, Shift-arrows select, Ctrl-C/V round trip via OSC 52, F1 palette lists every key.
4. Mathlib check: `scripts/mathlib-check.sh --reuse-preflight` still PASS; infoview on a Mathlib
   theorem shows structured goals; definition into Mathlib resolves to `.lake/packages/mathlib/...`.
5. Language bar unchanged in spirit: new code is Lean except the listed C shims (`.gitattributes`
   already excludes tooling); `docs/PURITY.md` ledger complete.
