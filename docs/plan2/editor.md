# Round 2 design: editor features and the GUI layer

Reference for packages P1–P8 of `docs/PLAN-2.md`. Written by the planning agent on 2026-10-25 from the
tree at `081dde5`. Builds on `docs/plan2/core.md` (events, multi-doc, layout, loop, theme, selection,
wcwidth) and `docs/plan2/engine.md` (engine types, lexer). Where names differ between the three
documents, `docs/PLAN-2.md` "Interface contract" wins; the notable reconciliations: `Event` is
`core.md`'s (with `app (m : AppMsg)` added), the async shell job is `Cmd.io (job : AppJob)`, mouse
events carry `clicks`, engine types are `engine.md`'s (`StructuredGoals`/`Goal`/`Hyp`, `HoverInfo`,
`Location`, `CompletionItem`, `Token/Tokens`, `Symbol`), the lexer is `Ideil.Lang.Lex` with `Span`
(`start stop kind`) and `LexCache`.

## 1. Syntax highlighting and editor decorations

New file `Ideil/UI/Highlight.lean` (pure; cache lives in `EditorDoc`):

```lean
structure HighlightCache where
  lex : Lex.LexCache := {}             -- state at the start of each line
  valid : Nat := 0                    -- lines [0, valid) are current

/-- Called from `State.edit`: everything from the first edited line is stale. -/
def HighlightCache.invalidateFrom (c : HighlightCache) (line : Nat) : HighlightCache
/-- Re-lex lines `[valid, upTo]` carrying state; stop early once a re-lexed line's
exit state equals the cached one and we are past the edit. O(visible) per keystroke. -/
def HighlightCache.ensure (c : HighlightCache) (buf : Buffer) (upTo : Nat) : HighlightCache
```

`ensure` is invoked by a `State.prepareFrame : State → State` step (called by the shared loop before
`render`; also what the unit tests call), never inside `render`, so `render` stays `State → Screen` and
never recomputes. Semantic overlay: `EditorDoc.semTokens : Tokens` with per-line text identity check
(engine.md §3); kinds override lexer `ident` tokens only, never comments/strings/numbers.

`drawEditorRow` (View.lean:117) is rewritten as a layered pass; later layers win:

| layer | source | style effect | theme slot |
|---|---|---|---|
| 1 | base | bg | `editorBg` |
| 2 | current line (cursor line, no selection on it) | bg | `lineHighlightBg` |
| 3 | lexer span | fg (+bold for `hashCommand`) | `tok.keyword/command/ident/number/string/char/comment/docComment/attribute/symbol/sorry` |
| 4 | semantic token | fg | `sem.variable/property/function/keyword/sorry` |
| 5 | trailing whitespace (not on cursor line) | bg | `trailingWsBg` (dim red) |
| 6 | selection | bg | `selectionBg` |
| 7 | find matches / current match | bg / reverse | `findMatchBg`, `findCurrentBg` |
| 8 | matching bracket pair (cursor on/just after a bracket; skips brackets inside string/comment spans) | bold + bg on both cells | `bracketMatchBg` |
| 9 | pending abbreviation `\abc` | underline | `abbrevFg` |
| 10 | diagnostics | underline; error/warning also set fg to the severity colour (exactly today's `severityStyle`); info keeps the token fg | existing |

Keeping layer 10 identical to today's fg behaviour keeps `tests/pty/test_engine_ui.py` (`cell.fg ==
"red"`) green; gutter `E/W/I` markers are untouched. Bracket matching: `Ideil/Edit/Brackets.lean`,
`matchAt : Buffer → (spans per line) → Pos → Option (Pos × Pos)` over `()[]{}⟨⟩⦃⦄«»`, bounded scan of
2000 lines.

16 vs 24 colours: the Theme carries both a `Color.rgb` and a 16-colour fallback per slot (or the Ansi
quantiser handles it); pty tests run with `IDEIL_COLORS=16` forced in `tests/pty/harness_py.py` (one
scenario sets `env IDEIL_COLORS=24` and checks a hex `fg`).

Harness additions (`tests/pty/harness_py.py`, `tests/scenarios/README.md`): step `expect_cell <row>
<col> <attr>=<value> [...]` where attr is one of pyte's `data fg bg bold underscore reverse` (e.g.
`expect_cell 0 6 fg=blue bold=True`), and `expect_cell_re <row> <regex> fg=…` (attributes of the regex
match's first cell). Text-only assertions elsewhere stay valid because no printable text changes.

## 2. Unicode abbreviations

Files: `Ideil/Edit/AbbrevTable.lean` (generated), `Ideil/Edit/Abbrev.lean` (state machine),
`scripts/gen-abbrev.py`, `docs/THIRD-PARTY.md`.

Generation: `python3 -I scripts/gen-abbrev.py <abbreviations.json> > Ideil/Edit/AbbrevTable.lean` from
leanprover/vscode-lean4 `lean4-unicode-input/src/abbreviations.json` (Apache-2.0; attribution header in
the generated file and a notice with the licence text in `docs/THIRD-PARTY.md`; the JSON itself is
committed under `vendor/vscode-lean4-abbreviations.json` so `--check` can diff; note `.gitignore` has
`vendor/*/` so a plain file under `vendor/` is tracked). Output: `def table : Array (String × String)`
sorted by key (keys without the leading `\`), ~1600 entries, split into 4 chunks concatenated once (`def
table := c0 ++ c1 ++ c2 ++ c3`) to keep elaboration time low. `$CURSOR` in values (e.g. `\<>` →
`⟨$CURSOR⟩`) becomes `(value, cursorOffset?)`.

```lean
namespace Ideil.Edit.Abbrev
def lookup (k : String) : Option (String × Option Nat)   -- binary search
def hasLongerKey (k : String) : Bool                     -- some key ≠ k starting with k (neighbour probe)

structure Pending where
  start : Pos      -- position of the '\'
  len : Nat        -- length including '\'
deriving BEq, Repr

inductive Outcome where
  | keep (p : Pending)                    -- char inserted, still pending
  | replace (text : String) (cursorOff : Option Nat) (thenInsert : Option Key)
  | cancel (thenHandle : Key)             -- leave text as typed, process key normally
```

State machine (per key, consulted first in `normalKey` when `doc.abbrev? = some p`; `text` = buffer
slice after the `\`):
1. `char c` with `hasLongerKey (text ++ c) || lookup (text ++ c) ≠ none`: insert `c`, `keep`. If `lookup
   (text ++ c)` is some and `!hasLongerKey (text ++ c)` → eager `replace` (unique complete abbreviation,
   e.g. `\alpha` → `α` as soon as nothing extends it).
2. `char c` otherwise: if `lookup text` is some → `replace` then handle `c` normally (`thenInsert`); else
   `cancel` (text stays, e.g. `\foo `). A `\` typed while pending with `text == ""` → `\\` lookup gives
   `\` literal.
3. `tab`: `replace` if exact match, nothing inserted; if no exact match → cancel (Tab inserts indent).
4. `char ' '`, `enter`: `replace` (if exact) then the key is handled normally, so `\to ` gives `→ ` and
   `\to<Enter>` gives `→` + newline. Mirrors the VS Code extension.
5. `backspace`: shrink `len`; deleting the `\` cancels.
6. Any movement/mouse/Esc/paste/other command: `cancel` (Esc also just drops the pending state,
   consuming the key).
7. `char '\\'` when not pending starts a pending at the cursor (`len := 1`) and inserts `\`.

Undo: the replacement is recorded as its own snapshot (via `State.edit`), so Ctrl-Z restores `\alpha`
(and the pending is not revived). Cue: layer 9 underline over `[start, start+len)`. Toggle:
`State.abbrevEnabled` (palette command "Toggle unicode abbreviations"); `.paste` text never triggers.

Unit checks: `\a` pending, `\alpha` eager, `\to ` → `→ `, `\<` → `⟨`, `\lam` → `λ`, `\N` → `ℕ`, `\\` →
`\`, `\foo` cancel, backspace to `\` then `b` keeps pending, Ctrl-Z after `α`, Tab finalises without
insertion, `table` sorted and unique.

## 3. Editor usability, command registry, key map

Backbone: `Ideil/UI/Commands.lean` with one closed inductive listing every command up front (later
packages only fill in implementations in their own files):

```lean
inductive Command where
  | save | quit | undo | redo | redraw | restartEngine | build
  | cut | copy | paste | selectAll                       -- core
  | find | findReplace | findNext | findPrev | replaceOne | replaceAll
  | gotoLine | palette | quickOpen | outline | help
  | toggleComment | duplicateLine | moveLineUp | moveLineDown
  | wordLeft | wordRight | deleteWordLeft | deleteWordRight
  | nextDiag | prevDiag | problems | toggleSidebar | focusNext | toggleInfoview | pinInfoview
  | gotoDefinition | back | forward | hover | references | rename | completion
  | newFile | closeTab | nextTab | prevTab                 -- core
  | revealInSidebar | refreshTree | zoomIn | zoomOut | zoomReset | toggleAbbrev
deriving Repr, BEq, Inhabited

def Command.all : Array Command
def Command.title : Command → String          -- "Go to Line…", "Toggle Line Comment"
def Command.run : Command → State → State × Array Cmd   -- dispatch; a few are GUI-only (`zoom*`)
```

`Ideil/UI/KeyMap.lean`: `KeyMap.lookup : Focus → Event → Option Command` for the shared map;
`KeyMap.gui` adds GUI-only chords; `KeyMap.keysFor : Command → Array String` (for the palette and the
help overlay, so documentation can never drift from behaviour). Chord prefix `Ctrl-K` kept in
`State.chord? : Option Key` and cleared on the next key.

### Key map (TUI column is also the GUI default; Cmd = Ctrl on macOS GUI)

| Command | TUI | GUI extra | VS Code | note |
|---|---|---|---|---|
| save / quit | Ctrl-S / Ctrl-Q | | same / Ctrl-Q | |
| undo / redo | Ctrl-Z / Ctrl-Y | Ctrl-Shift-Z | same | |
| cut/copy/paste/select all | Ctrl-X/C/V/A | | same | core |
| find | Ctrl-F | | Ctrl-F | Ctrl-F again in the bar shows the replace row |
| replace (open with replace row) | Ctrl-F, Ctrl-F | Ctrl-H | Ctrl-H | TUI Ctrl-H is Backspace (fix QA2-08) |
| find next / prev (bar open) | Enter / Up, Down; F3 / Shift-F3 | | Enter / Shift-Enter, F3 | Shift-Enter is not decodable in most terminals |
| replace one / all (bar open) | Enter in replace field / Alt-Enter | Ctrl-Alt-Enter | Enter / Ctrl-Alt-Enter | |
| go to line | Ctrl-G | | Ctrl-G | moves from "goals toggle" |
| command palette | F1 | Ctrl-Shift-P, F1 | Ctrl-Shift-P / F1 | palette = help: it lists every command with its key |
| key reference overlay (old help box) | palette "Help: Key Reference" | | | scenarios 04/QA1-17 updated to F1 → palette |
| quick open | Ctrl-P | | Ctrl-P | prefixes `>` commands, `@` symbols, `:` line (one `QuickPick` widget) |
| outline (symbols) | Ctrl-T | Ctrl-Shift-O | Ctrl-Shift-O | |
| toggle comment | Ctrl-/ (0x1f) | Ctrl-/ (KEY_SLASH) | Ctrl-/ | also Ctrl-K Ctrl-C / Ctrl-K Ctrl-U |
| duplicate line | Ctrl-D | | Ctrl-Shift-Alt-Down | |
| move line up/down | Alt-Up/Down, Ctrl-Shift-Up/Down | | Alt-Up/Down | Terminal.app sends nothing for Opt-Up by default: second binding |
| word left/right | Ctrl-Left/Right; ESC b / ESC f | Alt-Left/Right too | Ctrl-arrows (Alt on mac) | ESC b/f is Terminal.app's Option-arrow |
| delete word left/right | Alt-Backspace / Alt-D, Alt-Delete | Ctrl-Backspace / Ctrl-Delete | | 0x08 stays plain Backspace |
| Home | Home toggles first-non-blank / col 0 | | same | |
| next / prev diagnostic | F8 / Shift-F8 (Ctrl-E alias for F8, TUI only) | | F8 / Shift-F8 | replaces "next build error" |
| problems panel | F10 | Ctrl-Shift-M | Ctrl-Shift-M | |
| build | F7 | Ctrl-Shift-B | Ctrl-Shift-B | moves from Ctrl-B |
| toggle sidebar | Ctrl-B | | Ctrl-B | |
| focus next region | F6 | | F6 | editor → sidebar → infoview → panel |
| toggle infoview | F9 | Ctrl-Shift-Enter | Ctrl-Shift-Enter (lean4) | replaces Ctrl-G |
| pin infoview | palette "Infoview: Pin/Unpin" (Ctrl-K Ctrl-P) | | | |
| goto definition | F12, Ctrl-] (0x1d) | Ctrl-click | F12 / Ctrl-click | |
| back / forward | Alt-Left / Alt-Right; Ctrl-O back | Ctrl-- / Ctrl-Shift-- | Alt-Left/Right (Win), Ctrl-- (mac) | Terminal.app users get Ctrl-O + palette |
| hover (peek) | Ctrl-K Ctrl-I, F4 | | Ctrl-K Ctrl-I | |
| references | Shift-F12 | | Shift-F12 | list in the bottom panel |
| rename | F2 | | F2 | prompt via QuickPick input mode |
| completion | Ctrl-Space (0x00) + auto trigger | | Ctrl-Space | |
| close tab / next / prev | Ctrl-W / Ctrl-PgDn / Ctrl-PgUp | Alt-1..9 | same | core |
| sidebar width | Ctrl-Shift-Left/Right (CSI 1;6D/C) | mouse drag on border | | |
| refresh tree | F5 (sidebar focused) | | | |
| zoom in/out/reset | — | Ctrl-= / Ctrl-- / Ctrl-0 | same | GUI only (TUI Ctrl-- is 0x1f) |
| Esc | closes the topmost: completion → hover → pending abbrev → find bar → selection → panel → message | | | |
| redraw / restart engine | Ctrl-L / Ctrl-R | | | unchanged |

Conflicts with today's bindings and the decision:
1. Ctrl-H help → Backspace in the TUI decoder (`Ideil/Term/Input.lean:113`: `0x08 → .backspace`),
   superseding `docs/decisions/WP-01-ctrl-h.md` (new decision file). GUI Ctrl-H = replace.
2. F1 help → F1 palette; help box becomes a palette entry. Scenarios `04_help_overlay.txt`,
   `QA1-17_help_small_terminal.txt`, `QA2-03_f1_hint_when_bar_full.txt` are updated (the "F1 help"
   status hint stays; it now opens the palette whose title row reads `IDEIL commands (type to filter,
   Esc closes)`).
3. Ctrl-G goals → go to line; infoview F9. Scenarios `05_goals_pane.txt`,
   `QA1-15_goals_narrow_feedback.txt` and `test_engine_ui.py` use `C-g` today → `F9`.
4. Ctrl-B build → sidebar; build F7. `tests/pty/test_project.py` uses `C-b` → `F7`.
5. Ctrl-E/F8 next build error → F8 next diagnostic (build entries for other files show in Problems);
   Ctrl-E alias kept in TUI.
6. Esc hides build panel → the Esc stack above (panel still closes when nothing else is open).
7. Tab = two spaces → indent to the next 2-column stop at line start, accept completion when the popup
   is open, finalise abbreviation when pending; otherwise two spaces (today's `01_open_type_save` and
   paste tests unaffected).

Editing operations, pure, in `Ideil/Edit/`:
- `Indent.lean`: `indentOf`, `opensBlock (l : String) : Bool` (trimmed line ends with one of `by`,
  `:=`, `where`, `do`, `=>`, `then`, `else`, `(`, `[`, `{`, `⟨`, or the trimmed line is exactly `·`),
  `newlineIndent : Buffer → Pos → Nat`; Enter inserts newline + indent (and re-indents the split-off
  right part); Backspace inside leading whitespace removes to the previous stop.
- `Comment.lean`: `toggleComment (lines) (range)`: if every non-blank line in the range starts with `--`
  after its indent, strip `-- `/`--`; else insert `-- ` at the minimum indent.
- `Words.lean`: word class via Lean identifier rules (`h₁`, `α'`, `Nat.succ?` behave like Lean
  identifiers); `wordLeft/Right`, `deleteWordLeft/Right`. (WP-C adds `Buffer.wordLeft/Right`; P2 reuses
  them and adds the delete variants.)
- `LineOps.lean`: `duplicateLine`, `moveLineUp/Down` (keeps cursor on the moved line; with a selection,
  moves the whole block), `homeToggle`.
- `Fuzzy.lean` (`Ideil/UI/Fuzzy.lean`): subsequence match with score (consecutive run bonus, word-start
  bonus, shorter-candidate tie-break); shared by palette, quick open, outline.

Overlays in `Ideil/UI/QuickPick.lean`:
```lean
inductive QuickPick.Mode | commands | files | symbols | line | input (prompt : String) (onAccept : String → Option Command)
structure QuickPickState where
  mode : Mode; query : String; items : Array Item; filtered : Array (Nat × Nat) /- idx, score -/
  sel : Nat; scroll : Nat; previewOrigin? : Option Pos   -- go-to-line previews, Esc restores
def QuickPick.draw : Screen → QuickPickState → Theme → (cols rows : Nat) → Screen  -- centred box, width min 70 cols, up to 12 rows
```
Typing `>`/`@`/`:` as the first character of the `files` mode switches mode (VS Code behaviour); F1,
Ctrl-T, Ctrl-G open the box pre-filled. Enter runs/jumps, Esc closes, Up/Down/PgUp/PgDn move.

Find bar: `Ideil/UI/Find.lean`, drawn on the row above the message line (editor shrinks by 1-2 rows
while open; same mechanism as the build panel height). Literal, single-line, smart case (any uppercase →
case-sensitive), `matches : Array (Pos × Pos)` recomputed on query or doc change (cap 10k matches, then
"10000+"), `current` index, `origin` cursor restored on Esc only if the user never pressed Enter. Layer 7
highlights all matches on visible rows. Replace: Enter in the replace field replaces the current match
and advances; Alt-Enter replaces all in one undo group.

Diagnostics navigation: `nextDiag/prevDiag` by position from the cursor (wraps, message shows `error
2/5: …`), Problems panel lists `severity file:line:col message` for all open docs plus build entries
not in open files; Enter jumps (opening the file through `Cmd.openFile`).

Bottom panel generalisation (`Ideil/UI/Panel.lean` wrapping today's `BuildPanel`): `tab : .build |
.problems | .references`, `visible`, per-tab selection, `height` unchanged (`BuildPanel.height` rules),
header shows tabs `[Build] Problems (3) References`, Up/Down/Enter/Esc when focused (F6), click on a tab
or row.

Navigation stack (`Ideil/UI/Nav.lean`): `NavStack := {back fwd : Array Location}` (cap 100), pushed by
goto definition, references/problems/outline/quick-open jumps and go-to-line; `back` pushes the current
location to `fwd`.

Hover peek: `HoverState := {lines : Array String, anchor : Pos}`, box of up to 8 rows × 60 cols below
the cursor row (above when no room), closes on any edit/movement/Esc.

Completion popup: `CompletionState := {items, filtered, sel, prefixStart : Pos, version, visible}`;
reducer sets `completionWanted := some (pos, version)` after `.` or after the second identifier char of
a word (not inside comment/string spans, lexer cache tells); the bridge debounces 150 ms with its own
clock and answers through `EngineUpdate.completions`; items with a stale version are dropped.
Client-side prefix filtering as the user keeps typing; Backspace keeps the popup while the prefix is
non-empty; Tab/Enter accept (replace `[prefixStart, cursor)` with the label or `insertText?`), Esc
closes, Up/Down select. Drawn as a 10-row × 40-col box below the cursor; detail (type) dimmed on the
right when the width allows.

Rename: F2 opens `QuickPick.input "Rename to"` pre-filled with the identifier under the cursor; accept →
`Cmd.io (.rename pos name)`; the bridge's edits come back as `EngineUpdate.renameEdits` and are applied
as one undo group (in-file only).

Recent files / session restore: `~/.config/ideil/recent` (20 paths) written by the shell on open; shown
as the initial list of Ctrl-P when the query is empty.

## 4. File tree sidebar

`Ideil/UI/FileTree.lean` (pure) + `Ideil/Project/Tree.lean` (IO, uses `Ideil.Rt.IO.listDir`/`stat`):

```lean
structure TreeNode where
  name : String; path : System.FilePath; isDir : Bool
  expanded : Bool := false
  children : Option (Array TreeNode) := none   -- none: not listed yet
deriving Inhabited, Repr

structure FileTree where
  root : System.FilePath         -- Workspace.root, else the file's directory
  rootNode : TreeNode
  sel : Nat := 0                 -- index into `rows`
  scroll : Nat := 0
  width : Nat := 28              -- clamped to [16, cols/2]
  visible : Bool := false
  pending : Array System.FilePath := #[]  -- listings requested, not yet answered

structure Row where depth : Nat; node : TreeNode; path : System.FilePath
def FileTree.rows : FileTree → Array Row          -- pre-order flatten of expanded nodes
def FileTree.setChildren (t) (dir : System.FilePath) (entries : Array (String × Bool)) : FileTree
def FileTree.toggle / expandPath (reveal) / parentOf
def FileTree.draw : Screen → FileTree → Theme → Rect → (dirtyPaths openPaths : Array System.FilePath) → (activePath) → Screen
```

Listing: `Tree.listEntries : System.FilePath → IO (Array (String × Bool))` filters `.lake`, `.git`,
`node_modules`, `.DS_Store`, sorts dirs first then case-insensitive; result delivered as `Event.app
(.dirLoaded path entries)`. Expand/collapse: Enter/Right expands a dir (Enter on a file opens it in a new
tab or focuses the existing one), Left collapses or jumps to the parent row; Home/End/PgUp/PgDn; F5
re-lists every expanded dir; typing a letter jumps to the next row starting with it. Glyphs: `▸`/`▾` for
dirs, two spaces for files, `●` after dirty open files, active file in bold; `.lean` files plain, others
dimmed. Reveal: command "Reveal in Sidebar" and automatically when the sidebar gains focus (F6). Width:
Ctrl-Shift-Left/Right in 2-col steps; mouse drag on the border column (cursor shape `resize-ew` in the
GUI). Toggle: Ctrl-B.

Visibility rule at small sizes: `Layout` drops the sidebar when `cols < 100` even if `visible`, and
Ctrl-B at such widths gives the message "Sidebar needs at least 100 columns (now 80)". Defaults: TUI off,
GUI on; GUI default window 140x40 (today 100x32, `IdeilGui/Main.lean:84-85`).

Quick open file mode reuses `Tree.walk root (ignore) (cap := 20000) : IO (Array String)` run once per
session in a task (`Cmd.io (.scanWorkspace root)` → `Event.app (.treeScanned paths)`), fuzzy-filtered by
`Fuzzy`, and re-scanned by F5 in the picker.

## 5. Infoview pane

`Ideil/UI/Infoview.lean` replaces `drawGoals` (View.lean:166) and the `goalsText : Array String` field.

```lean
namespace Ideil.UI.Infoview
inductive Toggle where
  | section (s : Section) | goal (i : Nat)      -- collapses a goal's hypotheses
deriving BEq, Repr
inductive Section | tacticState | expectedType | messages | allMessages deriving BEq, Repr

structure InfoviewState where
  goals : StructuredGoals := {}       -- for `pos`
  pos : Pos := ⟨0, 0⟩                 -- the position the goals are for (cursor, or pinned)
  pinned : Option Pos := none
  messagesAt : Array Diag := #[]      -- diagnostics whose range covers the cursor line
  allMessages : Array Diag := #[]     -- whole file (set from State.diagnostics on apply)
  collapsed : Array Toggle := #[.section .allMessages]
  scroll : Nat := 0
  sel : Nat := 0                      -- focused row, for Enter
  focused : Bool := false
  stale : Bool := false               -- engine busy since the last update
  autoShown : Bool := false           -- auto-show fired once for this doc
deriving Inhabited

/-- Pure. One `Array Cell` per row, each exactly `width` cells (wrapped with `wrapLine`,
continuation indent 4). Row 0 is the title. Callers clip with `scroll`. -/
def render (st : InfoviewState) (theme : Theme) (width : Nat) : Array (Array Cell)
/-- Which rows are toggles (same row indexing as `render`), for Enter/click. -/
def rowToggles (st : InfoviewState) (width : Nat) : Array (Option Toggle)
def update (st : InfoviewState) (k : Key) (height : Nat) : InfoviewState  -- Up/Down/PgUp/PgDn/Home/End/Enter
def toggle (st : InfoviewState) (t : Toggle) : InfoviewState
def apply (st : InfoviewState) (g : StructuredGoals) (pos : Pos) (diags : Array Diag) : InfoviewState
```

Row layout (width w, title bold on `panelHeaderBg`):
```
 Infoview  Ln 12, Col 5  [pinned]        (title; "(updating…)" dimmed when stale)
 ▾ Tactic state (2 goals)                (section header; ▸ when collapsed; "No goals" / "Not in a tactic block")
   ▾ case left                           (goal header: case name or "goal 1"; Enter collapses hyps)
     p q : Prop
     hp : p                              (instances dimmed; values as `x : T := v`; + / - marks for inserted/removed)
     ⊢ p                                 (bold, theme `goalTargetFg`, row bg `goalTargetBg`)
   ▾ case right …
 ▾ Expected type                         (only for term goals: hyps + ⊢ type)
 ▾ Messages (1)                          (full text, header coloured by severity: "error:")
 ▸ All messages (7)                      (collapsed by default; expanded: `L12:C5 error: first line…`)
```
Behaviour: `pinned = some p` freezes `pos`; cursor moves no longer update goals (title shows
`[pinned]`; Ctrl-K Ctrl-P toggles). Auto-show: when `goals.goals` becomes non-empty for the first time
in a doc and the pane is hidden and `cols ≥ infoviewMinCols`, set the infoview visible once
(`autoShown`). F6 focuses it; Up/Down/PgUp/PgDn scroll, Enter toggles the row under `sel`, Esc/F6
returns focus. Width 40 as today, resizable by Ctrl-Shift-Left/Right when focused. Hover inside goals:
out of scope. External engine: the pane shows the plain `goalsAt` text in a single pseudo-goal (`hyps :=
#[]`, `type := joined lines`) so nothing is lost versus today.

The bridge's goals task (`EngineBridge.lean`) now requests `goalsStructuredAt (pinned.getD cursor)
width` (falling back to `goalsAt` when it returns `none`) and fills `EngineUpdate.goals`; `messagesAt`
is computed by the reducer from `State.diagnostics`.

## 6. GUI layer

Current room: `c/ideil_gui.c` 94 lines, `c/ideil_gui_main.c` 79 (WP-A adds `c/ideil_gui_input.c`
with mouse/clipboard/title/dpi). Moves and new files (each `#ifdef __APPLE__`, each under 100 lines,
each gets PURITY.md rows):

| file | content | lines (est.) |
|---|---|---|
| `c/ideil_gui_font.c` (new) | `ideil_gui_load_font`, `ideil_gui_font_for`, `ideil_gui_unload_fonts` moved from `ideil_gui_main.c:12-44`; new `ideil_gui_font_metrics` (`MeasureTextEx(font, "M", fs, 0)` → cw, line height ch; returns pair ×100 for sub-pixel), `ideil_gui_set_font_size(px)` (unload, reload atlas at `px * dpi`, returns metrics) | ~70 |
| `c/ideil_gui_win.c` (new) | `ideil_gui_shot` and `ideil_gui_size` moved from `ideil_gui.c:78-89`; `ideil_gui_set_cell(cw, ch, fs)` (writes the globals, which move to a tiny shared header `c/ideil_gui.h` declaring `extern int g_cw, g_ch, g_fs; extern RenderTexture2D g_canvas;`); title/dpi live in `ideil_gui_input.c` from WP-A | ~40 |
| `c/ideil_gui_input.c` (WP-A) | mouse packed array, cursor shape `ideil_gui_set_cursor(kind)` (`MOUSE_CURSOR_DEFAULT/IBEAM/RESIZE_EW/POINTING_HAND`), clipboard get/set, title, dpi | ~60 |
| `c/ideil_gui.c` (edited) | after the move: ~82 lines. `ideil_gui_init` adds `FLAG_WINDOW_HIGHDPI`; `ideil_gui_begin` sizes the canvas with `GetRenderWidth/Height`; `ideil_gui_poll` lets Ctrl-key events through for `KEY_SLASH/MINUS/EQUAL/RIGHT_BRACKET/SPACE/ZERO` (the Lean decoder gains the cases); `ideil_gui_should_close` unchanged (verify the edge semantics empirically in the smoke run) | ~90 |
| `c/ideil_gui_main.c` (edited) | ~46 lines after the font move; add `ideil_gui_log_stderr` (`freopen("$TMPDIR/ideil-gui-stderr-<pid>.log", "a", stderr)` before Lean starts, removed when empty at exit) for stderr-log parity | ~55 |

Lean side (`IdeilGui/`):
- `Backend` gains `setCursorShape`, `fontMetrics : IO (Nat × Nat)`, `setFontSize : Nat → IO (Nat ×
  Nat)`, `dpiScale : IO Nat` (on top of WP-A's `pollMouse`, `clipboardGet/Set`, `setTitle`,
  `pollInput`). `Stub` records all of them (`title …`, `clip set …`, `font 18`, `cursor ibeam`) and
  takes injected events.
- `Keys.decode` gets the Ctrl-symbol keys; `IdeilGui/Mouse.lean` (WP-A) gains double-click (two downs
  within 350 ms and one cell) → `clicks := 2`, wheel in cells (3 lines per notch).
- HiDPI: `init` reads `dpiScale`, loads the font at `fs * dpi`, cell size from `fontMetrics`; `size`
  divides render size by cell size. Zoom: `Command.zoomIn/Out/Reset` → `Cmd.io (.setFontSize px)` →
  backend returns new metrics → `Event.app (.fontChanged cols rows)` → full repaint.
- Close: the loop feeds `Event.closeRequest` (WP-A); quit happens only via `Cmd.quit`.
- Title: shell calls `platform.setTitle s!"{name}{if dirty then " •" else ""} — IDEIL"` whenever
  `(activePath, dirty)` changes.
- Recovery parity (no C): shell writes `recoveryPath` via `Ideil.Rt.IO.writeFile` 2 s after the last
  dirty edit (same `IDEIL_RECOVERY=off` switch), deletes it on save and on clean quit; `openMessage`
  already reports leftovers. Covers the SIGKILL case (QA2-07) better than today's TUI.
- Line-count guard parity: `Ideil/UI/Launch.lean` with `chooseEngine (name path) : IO (String ×
  String)` wrapping `EngineBridge.guardEngine` plus the foreign-toolchain rule, called from both
  `Main.lean` and `IdeilGui/Main.lean`.
- Loop: `IdeilGui/Loop.lean` becomes a thin adapter over core's `App.runWith` with a GUI `Platform`;
  `scripted` wrapper in `IdeilGui/Main.lean` keeps working on `pollEvents`.
- Second-file open via LaunchServices: ignored this round (noted in MAC-APP).

Every raylib call stays inside `MAIN(...)`.

## 7. Tests

Per feature, three layers. Unit checks go in `LeanTests/Unit.lean` (or new `LeanTests/Unit/*.lean`
imported by it to keep files small); GUI stub checks in `LeanTests/Gui.lean` plus
`LeanTests/GuiFeatures.lean`; pty scenarios in `tests/scenarios/`.

| feature | unit (reducer + render) | GUI stub | pty scenario(s) |
|---|---|---|---|
| highlighting | lexer cache invalidation/resync; `theorem` keyword fg; comment fg; string fg; current-line bg; bracket pair bold; trailing ws bg not on cursor line; diag fg still red | `run 6 0 "theorem" fg=rgb … bold` in the log; second frame after typing re-colours only edited row | `29_highlight_colours` (`expect_cell`), `30_current_line_bracket`, `QA3-xx_truecolor_env` |
| abbreviations | table sorted/unique; the 12 cases in section 2 | type `\alpha` through `step`, log shows `α` and no underline after | `27_abbrev_alpha`, `28_abbrev_eager_space_tab` |
| indent/comment/words/lines | each op on fixtures incl. unicode idents | one check that Ctrl-/ works through the loop | `23_auto_indent`, `24_comment_toggle`, `25_word_motions`, `26_line_ops_home` |
| commands/palette/go-to-line | `KeyMap.lookup` round trip for every `Command.all` (every command has a title; no two commands share a TUI key in the same focus); palette filter; `:42` jumps; Esc restores | F1 draws the box; typing filters; Enter runs | `20_palette`, `21_goto_line`, `22_ctrl_h_backspace`, updated `04`, `QA1-17`, `QA2-03` |
| find/replace | matches, smart case, wrap-around, replace one/all in one undo step, Esc restore | find bar drawn; Enter moves cursor | `31_find_bar`, `32_replace_all` |
| diagnostics/problems | next/prev order, panel list and jump | F10 shows panel | `33_problems_panel`, `34_diag_next_prev` (embedded engine, `type_error.lean`) |
| infoview | `render` width 40 for a 2-goal fixture equals an expected `Array String`; toggles; pin; scroll bounds; stale flag | F9 shows `Tactic state`; Enter collapses | `35_infoview_sections`, `36_infoview_pin_scroll`, updated `05`, `QA1-15` |
| sidebar/quick open | `rows` flatten; `setChildren` sort/filter; reveal; width clamp; hidden at 80 cols | Ctrl-B shows tree; click row opens (mouse event) | `37_sidebar_tree` (120x40, `$TMP` project with dirs), `38_sidebar_80x24_hidden`, `39_quick_open` |
| navigation (engine) | nav stack push/back/forward; hover box placement; completion filter/accept; rename applies edits in one undo; outline filter | Ctrl-click → `Cmd.openFile`; completion popup drawn | `40_goto_definition`, `41_hover_peek`, `42_references_rename`, `43_completion_popup`, `44_outline` (embedded engine on small fixtures) |
| GUI layer | `Keys.decode` alt bit and Ctrl-symbols; `Mouse` px→cell, double-click, wheel | title updates on dirty; `closeRequest` with dirty → confirm; clipboard set/get through stub; zoom changes `size`; recovery file written to a temp dir and removed on save | none (GUI); `scripts/gui-smoke.sh` extended to demo keys incl. F9/Ctrl-B and to assert the window title via the stub log |

`scripts/qa.sh` additions (Phase 0 adds `gui-test-build`, `gui-test`, `purity`; P2 adds `abbrev-sync`):
```
stage gui-test-build 600 lake build --wfail ideil-gui-test
stage gui-test 120 ./.lake/build/bin/ideil-gui-test
stage purity 60 bash scripts/purity-check.sh
stage abbrev-sync 30 python3 -I scripts/gen-abbrev.py --check vendor/vscode-lean4-abbreviations.json Ideil/Edit/AbbrevTable.lean
```
Harness: `IDEIL_COLORS=16` forced in `harness_py.py` spawn env (WP-B); new steps `expect_cell`,
`expect_cell_re` (P1); key names added to `KEYS`: `<S-F8> <S-F12> <S-F3> <C-Left> <C-Right> <A-Left>
<A-Right> <A-Up> <A-Down> <A-BS> <A-Enter> <C-Space> <C-Slash> <C-]> <C-S-Left> <C-S-Right> <C-S-Up>
<C-S-Down>` with their CSI/ESC byte sequences (P1; WP-C adds the Shift-arrow and tab keys).

## 8. Work packages (P1–P8; the schedule and "needs" columns are in PLAN-2)

**P1 — Commands, key map, QuickPick (palette + go-to-line), Ctrl-H fix, harness steps.**
Goal: the command registry and key map from section 3 with every constructor present (unimplemented
ones return the message "Not available yet"), F1/Ctrl-P/Ctrl-G/Ctrl-T overlays, Ctrl-H = Backspace, help
box as a palette command, harness steps/keys from section 7, updated scenarios 04/QA1-17/QA2-03/05/QA1-15
and `test_engine_ui.py`/`test_project.py` key renames (F9, F7).
Owns: `Ideil/UI/Commands.lean`, `Ideil/UI/KeyMap.lean`, `Ideil/UI/QuickPick.lean`, `Ideil/UI/Fuzzy.lean`,
`Ideil/Term/Input.lean` (0x08 only), `Ideil/UI/Update.lean` (dispatch through `KeyMap`; leaves
`normalKey` editing cases in place), `View.lean` single hook line calling `QuickPick.draw`,
`tests/pty/harness_py.py`, `tests/scenarios/README.md`, `tests/scenarios/20-22_*`,
`docs/decisions/WP2-P1-keymap.md`, `docs/decisions/WP2-P1-ctrl-h.md`.
Acceptance: `ideil-test` includes "every command has a title and no TUI key collision"; scenarios 20,
21, 22 and updated 04/QA1-17/QA2-03/05/QA1-15 pass.
Risks: scenario churn; Ctrl-G/Ctrl-B/F8 semantics change in `test_engine_ui.py`/`test_project.py` (P1
updates those key names too, so later packages do not).

**P3 — Syntax highlighting and editor decorations.**
Owns: `Ideil/UI/Highlight.lean`, `Ideil/Edit/Brackets.lean`, `View.lean` `drawEditorRow` and
`State.prepareFrame`, Theme rows for the slots in section 1, the bridge's `semanticTokens` single-flight
slot, `tests/scenarios/29_*, 30_*`, `LeanTests/Unit/Highlight.lean`, `tests/fixtures/big50k.lean`
(generated by a script, or checked for existence and generated in the test).
Acceptance: `expect_cell` scenarios pass at 16 colours; `test_engine_ui` red-fg assertions still pass; a
50k-line fixture jump to end renders under 100 ms in a unit timing check (`IO.monoMsNow` around
`prepareFrame`+`render`).
Risks: `expect_cell` depends on P1's harness step; P3 adds the step itself if P1 has not merged yet
(the orchestrator resolves to one copy); truecolour vs pyte colour names (mitigated by `IDEIL_COLORS=16`).

**P2 — Editing operations + unicode abbreviations.**
Owns: `Ideil/Edit/Indent.lean`, `Comment.lean`, `Words.lean`, `LineOps.lean`, `Abbrev.lean`,
`AbbrevTable.lean`, `scripts/gen-abbrev.py`, `vendor/vscode-lean4-abbreviations.json`,
`docs/THIRD-PARTY.md`, `Command.run` cases in `Ideil/Edit/Run.lean`, `Update.lean` abbrev pre-dispatch
(one call at the top of `normalKey`), layer 9 in `drawEditorRow` (one line, after P3), scenarios 23-28,
`scripts/qa.sh` `abbrev-sync` stage.
Acceptance: unit cases of sections 2-3; scenarios 23-28; `abbrev-sync` stage passes; `01_open_type_save`
still passes (no opener → indent 0).
Risks: elaboration time of the 1600-entry literal (chunked; fallback: parse the JSON string at
`initialize`); Terminal.app Option-arrow bytes (ESC b/f handled).

**P4 — Find/replace bar, bottom panel with Problems/References tabs, diagnostics navigation.**
Owns: `Ideil/UI/Find.lean`, `Ideil/UI/Panel.lean` (wraps `BuildPanel.lean`, which stays),
`Ideil/UI/Nav.lean`, `Command.run` cases in `Ideil/UI/RunPanel.lean`, `State` fields `find? panel nav`,
scenarios 31-34, `tests/pty/test_project.py` adjustments for the panel header.
Acceptance: scenarios 31-34; unit: replace-all is one undo step; F8/Shift-F8 order; Problems jump to
another file issues `Cmd.openFile`.
Risks: editor row count changes while the bar is open interact with `ensureVisible` and the message-wrap
rule (QA1-09); keep the bar at exactly one or two rows and extend `editorRows`.

**P5 — Infoview.**
Owns: `Ideil/UI/Infoview.lean`, `EngineBridge.lean` goals task (fill `EngineUpdate.goals`, honour
pinned position, fallback to `goalsAt`), `State` fields `infoview`, `View.lean` replacing `drawGoals`
with `Infoview.render` clipped by scroll, `Command.run` for toggle/pin/focus, scenarios 35-36 and the
updated 05/QA1-15 expectations, `LeanTests/Unit/Infoview.lean` with a golden `Array String` for a
two-goal state at width 40.
Acceptance: golden render equality; scenarios; `test_engine_ui.py` goals assertions updated to `⊢` rows.
Risks: external engine path must still show plain goals (pseudo-goal); row/toggle indexing must agree
between `render` and `rowToggles` (single internal builder producing both).

**P6 — Sidebar file tree, quick open, recent files.**
Owns: `Ideil/UI/FileTree.lean`, `Ideil/Project/Tree.lean`, shell handling of `.listDir/.scanWorkspace`
jobs (one match arm each in `App.runCmds`), `State.tree`, `Layout` sidebar width source, `Command.run`
for sidebar commands (`Ideil/UI/RunTree.lean`), `IdeilGui/Main.lean` default size 140x40 and sidebar-on
default, scenarios 37-39.
Acceptance: scenarios 37-39 (37 builds a `$TMP` project with nested dirs, `.lake` and `.git` folders that
must not appear); unit flatten/sort/reveal/width; GUI stub click-to-open.
Risks: directory listing latency on big trees (lazy per dir; scan capped at 20k with "(truncated)" in the
picker); symlink loops (depth cap 12 and the ignore list).

**P7 — Engine-backed navigation: goto definition, back/forward, hover peek, references, rename,
outline, completion popup.**
Owns: `Ideil/UI/Hover.lean`, `Ideil/UI/Completion.lean`, `Ideil/UI/RunNav.lean` (`Command.run` cases),
`EngineBridge.lean` request plumbing (hover/definition/completion debounce 150 ms/references/rename/symbols;
single-flight per kind keyed by `(pos, version)`), `State` fields `hover? completion symbols`,
`View.lean` popup draw hook, scenarios 40-44, `tests/fixtures/nav.lean` (two decls referencing each
other, a `Nat.succ` use for cross-module definition).
Acceptance: scenarios 40-44 on the embedded engine; unit: completion filter/accept, rename in one undo,
nav stack; external engine shows "Not available with the external engine" for each.
Risks: cross-module definition targets under the toolchain `src/lean` (if a path does not exist, show the
message with the module name instead of opening); completion result size (cap 200 items, engine side).

**P8 — GUI layer: shims, HiDPI, zoom, title, recovery, shared launch; GUI stub coverage for every
feature.**
Owns: `c/ideil_gui.c`, `c/ideil_gui_main.c`, `c/ideil_gui_font.c`, `c/ideil_gui_win.c`,
`c/ideil_gui_input.c` (extends WP-A's), `c/ideil_gui.h`, `lakefile.lean` (new `target`s added to
`moreLinkObjs`), `IdeilGui/*` (Backend, Raylib, Keys, Mouse, Stub, Loop adapter, Main),
`Ideil/UI/Launch.lean` + the two `Main`s' call sites, `docs/PURITY.md` GUI table,
`scripts/gui-smoke.sh`, `LeanTests/Gui.lean`, `LeanTests/GuiFeatures.lean`,
`docs/decisions/WP2-P8-gui-close-and-recovery.md`, `docs/MAC-APP.md` updates.
Acceptance: `ideil-gui-test` (all feature checks of section 7's GUI column); `purity-check` with every
GUI C file under 100 lines; `gui-smoke.sh` PASS on the Mac with a demo that toggles F9/Ctrl-B, types
`\alpha`, and quits through `closeRequest` + confirm (scripted `shouldClose` returns true once);
`bundle-app.sh --test` PASS.
Risks: `WindowShouldClose` edge semantics (verify; fallback: Lean-side edge detection plus a 500 ms
re-arm); HiDPI canvas vs `GetScreenWidth` (use `GetRenderWidth`); font atlas rebuild time at large zoom
(cap 40 px); `-Wl,-e` entry and the new objects must all be in `moreLinkObjs`.
