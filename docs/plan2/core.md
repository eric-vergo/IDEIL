# Round 2 design: core architecture (events, multi-document, layout, loop, colour, selection, width)

Reference for packages WP-A, WP-B, WP-C, WP-D of `docs/PLAN-2.md`. Written by the planning agent on
2026-10-25 from the tree at `081dde5`; names here are the contract (see PLAN-2 "Interface contract"
for the pinned subset; where this document and PLAN-2 differ, PLAN-2 wins).

Facts from exploration that shape the design (verified in the tree):

- `Embedded.openDoc path text` is `run path 0 text (fresh := true)` (`Ideil/Engine/Embedded.lean:340`):
  one engine can be re-pointed at another file at any time. `Lean.initSearchPath` is process-global, so
  two embedded engines with different Lake search paths in one process are not viable anyway. The engine
  follows the active tab.
- pyte reports SGR `38;2;205;49;49` as `fg == "cd3131"` and `31` as `"red"`;
  `tests/pty/test_engine_ui.py:107,122,156` assert `fg == "red"`. The default theme must keep diagnostic
  colours as `Color.std`; truecolour is for tokens and chrome. `harness_py` forces `IDEIL_COLORS=16`.
- Every pty test and scenario assumes row 0 is the first buffer line, text at column 6, status on the
  last row, message on row -2, goals header `| Goals` at the right (`tests/scenarios/05_goals_pane.txt`,
  `test_editor.py` `TEXT_COL = 6`). The layout model must produce exactly today's geometry when: one
  document, sidebar hidden, infoview hidden/at 40 columns. The tab bar is hidden for one document.
- raylib's `WindowShouldClose` is edge-triggered per frame (rcore resets the GLFW flag in
  `PollInputEvents`), so the GUI close button can become an event that the reducer confirms.
- `c/ideil_gui.c` has 5 lines of budget; `IsKeyDown(KEY_LEFT_ALT)` can be folded into the existing
  `mods` expression (lines 65-67) without adding lines. Everything else GUI-side goes in a new
  `c/ideil_gui_input.c`.
- `LeanTests/Unit.lean` builds states with structure instances (`{ buf := …, rows := 12 } : State`, 7
  sites) and `LeanTests/Gui.lean` with `stateOf`; these are the test edits forced by multi-doc.

## 1. Event model

File: `Ideil/Term/Input.lean` (extend; `Key` unchanged).

```lean
structure Mods where
  shift : Bool := false
  alt   : Bool := false
  ctrl  : Bool := false
deriving Repr, BEq, Inhabited

inductive MouseButton | left | middle | right | none deriving Repr, BEq, Inhabited
inductive MouseKind
  | press | release | drag | wheelUp | wheelDown
deriving Repr, BEq, Inhabited

structure Mouse where
  kind : MouseKind
  button : MouseButton := .none
  /-- 0-based screen cell. -/
  col : Nat
  row : Nat
  mods : Mods := {}
  /-- 1 = single, 2 = double, 3 = triple; filled in by the shell from timestamps, not the decoder. -/
  clicks : Nat := 1
deriving Repr, BEq, Inhabited

inductive Event where
  | key (k : Key) (mods : Mods := {})
  | mouse (m : Mouse)
  | resize (cols rows : Nat)
  | focus (gained : Bool)          -- DECSET 1004: CSI I / CSI O (GUI: never)
  | closeRequest                    -- GUI window close button; TUI: SIGHUP later
  | tick (nowMs : Nat)              -- shell clock, once per tick/frame (undo grouping, double click)
  | app (m : AppMsg)                -- async shell answers (PLAN-2: dirLoaded, treeScanned, clipboard, fontChanged)
deriving Repr, BEq, Inhabited
```

Decoder changes (pure, in `Ideil.Term.Input`):
- Core becomes `decodeOneEv : Bool → List UInt8 → StepEv` producing `Event`. `csiKey params final`
  becomes `csiEvent`: parameter 2 is the xterm modifier (`m-1` bitmask: 1 shift, 2 alt, 4 ctrl) and
  applies to arrows, Home/End (`H`/`F`, `1~`/`4~`/`7~`/`8~`), PgUp/PgDn, Delete, Insert, and F-keys.
  `CSI Z` = `.key .tab {shift := true}`. `ESC <printable 0x20..0x7e>` = `.key (.char c) {alt := true}`
  (today: Esc then char; the pty harness already pauses 300 ms after a bare Esc so scenarios are
  unaffected). `ESC [ < b ; x ; y M|m` = mouse: button `b &&& 3` (3 = none), `b &&& 4` shift, `b &&& 8`
  alt, `b &&& 16` ctrl, `b &&& 32` motion → `.drag`, `b &&& 64` wheel (64 up, 65 down), final `m` →
  `.release`; col = x-1, row = y-1. `CSI I`/`CSI O` → focus. Bracketed paste stays `.key (.paste t)`.
- Compatibility layer: `Event.toKey? : Event → Option Key` maps `.key k m` to `k` with the two legacy
  foldings (`home`+ctrl → `.ctrlHome`, `endKey`+ctrl → `.ctrlEnd`) and drops everything else.
  `decodeOne`, `decodeAll`, `Decoder.feed`, `decodeString` keep their signatures through `toKey?`; new
  `Decoder.feedEvents : Decoder → ByteArray → Decoder × Array Event` is what `App` uses. The existing
  `"decode"` unit test (`\x1b[1;5F` → `.ctrlEnd`) keeps passing.

Terminal enabling, in `Ideil/Term/Ansi.lean`: `mouseOn := CSI ?1000h ?1002h ?1006h`, `mouseOff` (reverse
order), `focusOn/Off` (`?1004`). `App.run` writes them after `pasteOn` and before `pasteOff` in the
`finally`. `IDEIL_NO_MOUSE=1` skips them (pyte ignores private modes so tests need nothing). Shift-drag
still selects in the terminal emulator; document this in help.

GUI: `IdeilGui/Keys.lean` gets `decodeEvents : Array UInt32 → Array Event` (bits 24 ctrl/cmd, 25 shift,
26 alt → `Mods`); `decode` stays as `decodeEvents.filterMap Event.toKey?` so the stub test's `key map`
check is unchanged. A new `IdeilGui/Mouse.lean` decodes the mouse shim's packed array: 3 `UInt32` per
event, `hdr` (bits 0-2 kind: 0 press, 1 release, 2 drag, 3 wheelUp, 4 wheelDown; bits 3-4 button; bit 5
shift, 6 ctrl/cmd, 7 alt), `x px`, `y px`; Lean divides by `cellW/cellH` (which `Backend.init` already
receives, so `Raylib.backend` stores them in a ref). `Backend` grows `pollMouse : IO (Array Mouse) :=
pure #[]`, `getClipboard : IO (Option String) := pure none`, `setClipboard`, `setTitle`; `pollEvents`
keeps returning `Array Key` for the stub test, plus `pollInput : IO (Array Event)` defaulting to keys
mapped through `.key k {}`. The stub records `clipboard`/`title` calls in its log and exposes `mouseRef`.

New C shim `c/ideil_gui_input.c` (~55 lines, `#ifdef __APPLE__`, `MAIN(...)` marshalling as the other
file), functions: `ideil_gui_mouse` (loops `IsMouseButtonPressed/Released/Down` for buttons 0-2,
`GetMouseDelta` to decide drag, `GetMouseWheelMove` sign → wheel events, `GetMousePosition`),
`ideil_gui_clipboard_get` (`GetClipboardText` → `lean_mk_string`, empty → `""`),
`ideil_gui_clipboard_set`, `ideil_gui_set_title`, `ideil_gui_dpi_scale` (`GetWindowScaleDPI().x`,
reserved for the HiDPI feature). Add rows to `docs/PURITY.md` and an `ideil_gui_input_o` target in
`lakefile.lean` next to `ideil_gui_o`, appended to `moreLinkObjs`.

Resize and close as events: both loops now feed `.resize cols rows` and (GUI) `.closeRequest` through
`update`; `State.resize` becomes the `.resize` handler, `.closeRequest` is handled exactly like `Ctrl-Q`
(confirm when dirty). `.tick now` sets `s.nowMs` (used by undo grouping and nothing else in the reducer);
the shell emits it once per tick/frame before the input events.

## 2. Multi-document state

File: `Ideil/UI/State.lean`.

```lean
structure EditorDoc where
  buf : Buffer := {}
  undo : Undo := {}
  doc : Document := { path := "untitled.lean" }
  scrollLine : Nat := 0
  scrollCol : Nat := 0
  /-- Selection anchor; the selection is [min anchor cur, max anchor cur). -/
  anchor : Option Pos := none
  diagnostics : Array Diag := #[]
  /-- Stale snapshot while the tab is inactive. -/
  goalsText : Array String := #[]
  /-- Toolchain / package source opened by go-to-definition: no edits, no engine. -/
  readOnly : Bool := false
  overwriteArmed : Bool := false
deriving Inhabited

structure State where
  docs : Array EditorDoc := #[{}]      -- invariant: nonempty
  active : Nat := 0
  cols : Nat := 80
  rows : Nat := 24
  mode : Mode := .normal
  overlay : Option Overlay := none     -- §3
  focus : Focus := .editor             -- §3
  prefs : LayoutPrefs := {}            -- §3 (sidebar/infoview/panel sizes)
  theme : Theme := Theme.dark          -- §5
  message : String := ""
  engineLabel/kernelLabel/checkLabel   -- unchanged (engine follows active)
  build : BuildPanel := {}
  infoScroll : Nat := 0
  sidebar : SidebarState := {}         -- placeholder {scroll, sel}; the file-tree package fills it
  clipboard : String := ""             -- internal fallback (TUI has no clipboard read)
  nowMs : Nat := 0
  drag : Option Drag := none           -- mouse: .select | .sidebarBorder | .infoBorder | .panelBorder
deriving Inhabited
```

Compatibility projections so `View`, `EngineBridge`, `BuildPanel` callers and most tests keep compiling:
`def State.cur (s) : EditorDoc := s.docs[s.active]!`, `def buf := s.cur.buf`, `doc`, `undo`,
`scrollLine`, `scrollCol`, `diagnostics`, `goalsText`, `overwriteArmed`, `dirty`, plus `showGoals :=
s.prefs.infoview`. Mutation goes through `State.modifyDoc (f : EditorDoc → EditorDoc)`, `setBuf`,
`setDoc`; `Update.lean`'s `{ s with buf := …, undo := …, doc := … }` sites (6) are rewritten with these.
A constructor for tests and the shells: `State.ofDoc (d : EditorDoc) (cols rows) : State`.

Tabs (pure, in `Update.lean`): `openDoc (d : EditorDoc) : State` (focuses an existing tab with the same
path), `switchTab i`, `nextTab/prevTab` (`Ctrl-PgDn/PgUp` = `CSI 6;5~`/`5;5~`, `Alt-1..9`),
`closeTab i` → if dirty: `mode := .confirmClose i` with message `"Unsaved changes in X. Ctrl-W again
closes, Esc cancels"`; closing the last tab leaves an empty untitled doc (never zero docs). `Mode`
grows `confirmClose (i : Nat)`. Dirty marker `*` in the tab label; title `IDEIL - name*` via
`Cmd.setTitle`.

`Cmd` additions (effects only; everything with a pure answer stays in the reducer):

```lean
inductive Cmd
  | save | saveAll | quit | redraw | docChanged | restartEngine | build
  | openFile (path : System.FilePath) (readOnly : Bool := false) (goto : Option Pos := none)
  | docSwitched            -- active tab changed (switch, close, open): engine follows
  | setClipboard (text : String)
  | requestPaste           -- shell: platform clipboard, else `s.clipboard`, fed back as `.paste`
  | setTitle (title : String)
  | io (job : AppJob)      -- PLAN-2: listDir | scanWorkspace | writeRecovery | removeRecovery | setFontSize | rename
```

Engine follows the active tab (memory is the deciding factor: one embedded engine imports one
environment, Mathlib's is gigabytes). In `Ideil/UI/EngineBridge.lean`:
- `Bridge.path` moves into `Local.path`; `guardEngine` (now duplicated in `Main.lean` and
  `IdeilGui/Main.lean`) moves to `EngineBridge.kindFor (cfg) (path) : IO (EngineKind × String)` so the
  per-tab routing (`#eval` → warn by default, `> maxLines` → external) happens on every switch.
  `Shared.engine` carries `(Engine × EngineKind × root : Option FilePath)`.
- New hook `onDocSwitched : State → IO Unit`: read-only tab → no op, label `engine: - (read-only)`,
  goals pane says `(read-only file; no engine)`; otherwise reset `Local` (`version := 0, pending := none,
  lastDiags := #[], goalsKey := none, openCheckDone := false, kernelDiags := #[]`), record
  `switchEpoch := opEpoch + 1`, and `runOp`: same kind and workspace root → `eng.openDoc newPath text`;
  different → `shutdown` old, `createEngine`, `openDoc`. `poll` ignores diagnostics and goals while
  `opEpoch < switchEpoch`, so answers for the previous document never land in the new tab. Inactive tabs
  keep their last `diagnostics`/`goalsText` as a stale snapshot.
- `EngineUpdate` gets `path : Option FilePath` (the doc the update is for); `applyEngineUpdate` applies
  doc-level fields only when `path` matches the active doc's path (late answers are dropped), global
  fields (labels, build) always.
- `onBuild`/`buildData` resolve `inOpenFile` against all open docs (`BuildEntry.inOpenFile` becomes
  `openDoc? : Option Nat`); `nextBuildError` switches tab when the error is in another open tab, else
  opens it via `Cmd.openFile`.

Shell side (`App.runCmds`, §4): `.openFile` → `Document.load`, `State.openDoc`, then
`hooks.onDocSwitched`; `.saveAll` iterates dirty non-read-only docs with the same mtime policy as `.save`
(message lists failures); `.docSwitched` → `hooks.onDocSwitched` and `pf.setTitle`. `Main.lean` and
`IdeilGui/Main.lean` accept several paths (`ideil a.lean b.lean`), giving the pty tests a way to exercise
tabs before quick-open exists.

## 3. Layout, panes, focus, overlays

New file `Ideil/UI/Layout.lean` (the small types `Rect`/`Focus`/`LayoutPrefs` may live in `State.lean`
if the import order requires it).

```lean
structure Rect where
  x : Nat := 0
  y : Nat := 0
  w : Nat := 0
  h : Nat := 0
deriving Repr, BEq, Inhabited
def Rect.isEmpty (r : Rect) : Bool := r.w == 0 || r.h == 0
def Rect.contains (r : Rect) (col row : Nat) : Bool :=
  r.x ≤ col && col < r.x + r.w && r.y ≤ row && row < r.y + r.h

inductive Focus | editor | sidebar | infoview | panel deriving Repr, BEq, Inhabited

structure LayoutPrefs where
  sidebar : Bool := false
  sidebarWidth : Nat := 28
  infoview : Bool := false         -- was `showGoals`
  infoWidth : Nat := 40            -- includes the border column; today's goalsWidth
  /-- `none`: the build panel's current rule (min 10, rows/3, hidden below 12 rows). -/
  panelRows : Option Nat := none
deriving Repr, BEq, Inhabited

structure Layout where
  tooSmall : Bool := false
  sidebar : Rect := {}        -- w = 0 when hidden; includes its right border column
  tabBar : Rect := {}         -- h = 0 when hidden (one document)
  gutter : Rect := {}         -- line numbers + marker column (width 6 today)
  text : Rect := {}
  infoview : Rect := {}       -- w = 0 when hidden; x is the border column
  panel : Rect := {}          -- h = 0 when hidden
  message : Rect := {}        -- 1 row; long messages still wrap upward over `text` (WP-08 rule)
  status : Rect := {}         -- 1 row
deriving Repr, BEq, Inhabited

inductive Region
  | sidebar | sidebarBorder | tabBar | gutter | text | infoBorder | infoview
  | panelHeader | panel | message | status
def Layout.hit (l : Layout) (col row : Nat) : Option Region

def layout (s : State) : Layout
```

Rules in `layout`, chosen to reproduce today's numbers: `tooSmall := rows < 3 || cols < 8`; status =
last row, message = row above; panel height = `s.build.height rows` (unchanged rule) or
`prefs.panelRows` when the panel is focused/resized, collapsing first when `rows < 12`; tab bar shown iff
`docs.size > 1` (1 row at the top of the editor column); infoview shown iff `prefs.infoview && cols -
sidebar.w ≥ infoWidth + 6 + 11` (today's 57-column rule, same message otherwise); sidebar shown iff
`prefs.sidebar && cols - sidebarWidth - infoview.w ≥ 6 + 20` (PLAN-2/editor design: hidden below 100
columns with a message), otherwise collapsed with a message; gutter width 5 + marker 1
(`State.gutterWidth`/`textLeft` stay as the constants and become `l.text.x - l.gutter.x`). Collapse
order on shrink: panel, sidebar, infoview. At 80x24, one doc, no sidebar: `text = {x := 6, y := 0, w :=
74, h := 22}`, `message.y = 22`, `status.y = 23`, identical to today.

`State.editorRows/editorCols/textCols/goalsVisible/goalsMinCols` are kept as definitions over `layout s`
so `ensureVisible`, `BuildPanel`, `EngineBridge` and the unit tests (`sb.editorRows == 22 - 8`) are
untouched. `View.render` is reorganised into `drawTabBar l`, `drawEditor l`, `drawInfoview l` (renders
`goalsText` under the ` Goals` header exactly as `drawGoals` does now, so scenario 05 passes; the
infoview package replaces the body), `drawSidebar l` (placeholder: empty pane with a border; the
file-tree package fills it), `drawPanel l` (`BuildPanel.draw` with the rect), message, status, then
overlays. Each pane scrolls independently: `infoScroll`, `sidebar.scroll`, `build.scroll : Option Nat`
(added to `BuildPanel`; `none` = follow the tail as today).

Focus: `F6` cycles editor → sidebar → infoview → panel (skipping hidden panes), `Shift-F6` backwards,
`Esc` in a pane returns to the editor, a mouse press focuses the pane under it. The reducer dispatches
`normalKey` only when `focus == .editor`; `sidebarKey`, `infoviewKey`, `panelKey` handle
Up/Down/PgUp/PgDn/Home/End as scrolling (and `Enter` in the panel = jump to the selected build entry,
`Ctrl-E` keeps working from anywhere). Wheel events scroll the pane under the mouse, not the focused one
(3 lines). Dragging `sidebarBorder`/`infoBorder` changes `prefs.sidebarWidth/infoWidth` (clamped to
minimums 12/20), dragging `panelHeader` sets `prefs.panelRows`.

Overlays (types and generic plumbing now; behaviours later):

```lean
inductive PromptKind | palette | quickOpen | find | replace | gotoLine | openPath
structure Prompt where
  kind : PromptKind
  title : String
  input : String := ""
  cursor : Nat := 0
  items : Array String := #[]      -- filtered candidates
  sel : Nat := 0
  scroll : Nat := 0
structure Popup where                -- completion list / hover text, anchored in the text
  anchor : Pos
  lines : Array String
  sel : Option Nat := none
  width : Nat
inductive Overlay | prompt (p : Prompt) | popup (p : Popup)
```

Help stays `Mode.help` for now (the `"help on"` test and `drawHelp` are untouched); P1 turns it into a
palette entry. An open overlay captures all keys: `promptKey` implements the text-field editing
(char/backspace/left/right/home/end/up/down/pgup/pgdn/esc) once; `Enter` calls `Prompt.accept :
PromptKind → State → State × Array Cmd`, which the feature packages extend. `View.drawPrompt` draws a
centred box (width `min 60 (cols-4)`) with the input row and up to `rows/2` items; `drawPopup` draws
below the anchor when there is room, else above, clipped to the text rect. Popups close on any mouse
press outside them.

## 4. Shared loop and platform

In `Ideil/UI/App.lean`:

```lean
structure Platform where
  setClipboard : String → IO Unit := fun _ => pure ()
  getClipboard : IO (Option String) := pure none
  setTitle : String → IO Unit := fun _ => pure ()
  /-- TUI only: crash-recovery copy of a dirty buffer. -/
  setRecovery : (path text : String) → IO Unit := fun _ _ => pure ()

structure Shell where
  st : State
  prev : Option Screen := none
  changed : Bool := false      -- a `.docChanged` was seen this tick
  quit : Bool := false
  lastClick : Option (Nat × Nat × Nat) := none   -- ms, col, row: for double/triple clicks

def runCmds (hooks : Hooks) (pf : Platform) (sh : Shell) (cmds : Array Cmd) : IO Shell
def applyEvents (hooks : Hooks) (pf : Platform) (sh : Shell) (evs : Array Event) : IO Shell
  -- stamps `.tick`, fills `Mouse.clicks`, calls `update`, then `runCmds`; stops at quit
def afterTick (hooks : Hooks) (pf : Platform) (sh : Shell) : IO Shell
  -- onDocChanged + recovery when `changed`; poll; clears `changed`
def runWith (hooks) (pf) (initial : State) (readInput : IO (Array Event)) (present : Shell → IO Shell) …
```

`Hooks` gains `onDocSwitched : State → IO Unit := fun _ => pure ()`. `App.step` becomes: size/winch →
`.resize` events, `Decoder.feedEvents`, `applyEvents`, `afterTick`, render/diff/write. The TUI
`Platform`: `setClipboard` writes OSC 52 (`ESC ] 52 ; c ; <base64> BEL`, needs a 25-line
`Ideil/Term/Base64.lean`), `setTitle` writes OSC 2, `getClipboard := none` (paste arrives as bracketed
paste; `Ctrl-V` falls back to `s.clipboard`), `setRecovery := Raw.setRecovery` (gated by
`IDEIL_RECOVERY` as today).

`IdeilGui/Loop.lean` deletes its `runCmds` and calls `App.applyEvents`/`afterTick` with a `Platform`
built from the backend (`b.setClipboard`, `b.getClipboard`, `b.setTitle`); `step` keeps its frame pacing
and the 100 ms poll throttle, and turns `b.shouldClose` into `.closeRequest` so a dirty buffer gets the
confirmation (the loop exits only on `sh.quit`). `IdeilGui.run`/`App.run` take `paths : Array FilePath`.

## 5. Rendering: colour, style, theme

`Ideil/Term/Screen.lean`:

```lean
inductive Color
  | default | std (n : Nat) | bright (n : Nat)
  | idx (n : Nat)                 -- xterm 256
  | rgb (r g b : UInt8)
structure Style where
  fg bg : Color := .default
  bold underline reverse italic : Bool := false
```

`Ideil/Term/Ansi.lean`: `fgCode`/`bgCode` return `List Nat` (`38;5;n`, `38;2;r;g;b`, `48;…`), italic =
`3`. `Caps := { truecolor : Bool }` from `COLORTERM ∈ {truecolor, 24bit}` (else `IDEIL_COLORS=256|16`
override): without truecolour, `rgb` is quantised to the nearest `idx` (6x6x6 cube + greys, pure
arithmetic); with `IDEIL_COLORS=16`, to the nearest of the 16. `renderUpdates`/`frame` take `caps` with
a default of truecolour so existing callers compile. `IdeilGui/Raylib.lean`: `rgba` handles `.idx` (the
256-colour formula) and `.rgb`; italic is ignored on the GUI side for now (flags bit 2 reserved).
`IdeilGui/Stub.lean`: `colorStr` prints `idx n` / `rgb r g b`, `styleStr` adds `italic`.

New `Ideil/UI/Theme.lean`:

```lean
inductive TokenKind
  | keyword | comment | docComment | string | number | attribute | sorry | typeName
  | function | variable | symbol | tactic
structure Theme where
  editor : Style := {}                       -- TUI default: terminal colours (keeps "plain cell" test)
  gutter : Style := { fg := Color.gray }
  gutterCurrent : Style := { bold := true }
  currentLineBg : Color := .default           -- GUI theme sets rgb 0x28 0x28 0x28
  selection : Style := { bg := .rgb 0x26 0x4F 0x78 }
  tabBar : Style := { reverse := true }
  tabActive : Style := { bold := true }
  border : Style := { fg := Color.gray }
  status : Style := { reverse := true }
  diag : Severity → Style                     -- must stay `std` colours (pty tests)
  messageFg : Severity → Color
  token : TokenKind → Style                   -- truecolour, dark palette (VS Code Dark+ values)
  popup : Style := { bg := .idx 236 }
  popupSel : Style := { reverse := true }
```

`Theme.dark` is the default in `State`; `View` reads every colour from `s.theme`, nothing hard-coded.
`Theme` holds functions, so `State` keeps deriving only `Inhabited`.

## 6. Selection, clipboard, undo grouping

Buffer (`Ideil/Core/Buffer.lean`) gains range primitives: `textRange (a b : Pos) : String`,
`deleteRange (a b : Pos) : Buffer` (cursor at `a`), `wordLeft`, `wordRight` (identifier chars incl.
Unicode letters/`_`/`'`/digits, else one symbol), `selectAll`. The anchor lives in `EditorDoc.anchor`,
not `Buffer`, so undo snapshots and the buffer API stay as they are.

Reducer: `State.moveSel (extend : Bool) (f : Buffer → Buffer)` sets `anchor := some cur` on the first
extended move and clears it on a plain move; `Shift` + arrows/Home/End/PgUp/PgDn/Ctrl-Home/Ctrl-End
extend, `Ctrl-Left/Right` word motion, `Ctrl-Shift-Left/Right` word select, `Ctrl-A` select all, `Esc`
clears. `State.edit` first replaces a selection (typing, paste, Enter, Tab, Backspace, Delete). `Ctrl-C`
→ `setClipboard` (plus `s.clipboard`), `Ctrl-X` same then delete, `Ctrl-V` → `requestPaste`. Mouse:
press sets cursor and `anchor := none` and `drag := .select`; drag extends; double click selects the
word, triple the line (`clicks` from the shell). Raw mode already disables ISIG, so `Ctrl-C` arrives as
`.ctrl 'c'`. `View.drawEditorRow` paints `theme.selection` over selected cells (and `currentLineBg` on
the cursor line). (`Ctrl-H` becomes Backspace in P1, not here.)

Undo grouping in `Ideil/Core/Undo.lean`:

```lean
inductive EditKind | typing | deleting | other
structure Undo where
  past …; future …; limit …; lineBudget …
  /-- Open group: kind, time of the last edit, cursor after it. -/
  group : Option (EditKind × Nat × Pos) := none
def Undo.recordGrouped (u : Undo) (before : Buffer) (after : Pos) (kind : EditKind)
    (nowMs : Nat) (gapMs : Nat := 1000) : Undo
def Undo.breakGroup (u : Undo) : Undo
```

`recordGrouped` skips the snapshot when the open group has the same kind, `nowMs - last < gapMs`, and
the edit is contiguous (`typing`: new cursor = old + 1 column on the same line; `deleting`: old - 1 or
unchanged, same line; line joins and splits are `other`). Any movement key, undo/redo, tab switch, or
mouse press calls `breakGroup`. The `"undo"`, `"redo"` and `"redo cursor after edit"` unit tests keep
passing under this rule (the join before `delete` is `other`, `endKey` breaks the group).

## 7. Wide characters (QA1-13)

New `Ideil/Term/Width.lean`: `charWidth : Char → Nat` as a sorted range table with binary search: 0 for
combining marks (0300-036F, 0483-0489, 0591-05BD, 20D0-20FF, FE00-FE0F, FE20-FE2F, 200B-200D, FEFF), 2
for East Asian Wide/Fullwidth and emoji (1100-115F, 2E80-303E, 3041-33FF, 3400-4DBF, 4E00-9FFF,
A000-A4CF, AC00-D7A3, F900-FAFF, FE30-FE4F, FF00-FF60, FFE0-FFE6, 1F300-1F64F, 1F900-1F9FF,
20000-3FFFD), 1 otherwise (so ∀ ⊢ ℕ ⟨⟩ stay 1, matching Terminal.app and pyte's `wcwidth`).
`String.displayWidth`, `prefixWidth (s) (cols : Nat)`, and `colAtWidth (s) (x : Nat) : Nat` (inverse,
for mouse clicks).

`Cell` gets `cont : Bool := false` (continuation of the wide glyph to its left). `Screen.putStr`
advances by `charWidth`, writes a continuation cell after a width-2 glyph, drops width-0 chars, and never
starts a wide glyph in the last column (writes a space). `Ansi.renderUpdates` emits nothing for `cont`
cells (the terminal already advanced). `IdeilGui.Render.splitRun` emits, for each wide char, the blank
continuation run first (`.run (c+1) r " " st`) and then the 1-codepoint wide run, so the C side's
background rectangles are painted before the glyph that overhangs into the next cell; no C change.
`View.drawEditorRow` computes the x position per character from widths; the cursor x is `textLeft +
displayWidth(line[scrollCol..cur.col))`; `ensureVisible` compares widths instead of codepoint counts
(`scrollCol` stays a codepoint index). Diagnostic underlines cover both cells of a wide glyph.

## Work packages (WP-A, WP-B, WP-C, WP-D)

Dependencies: A → B → {C, D in parallel}. Acceptance on the merged tree per PLAN-2's common command.

### WP-A: Events, shared loop, platform (≈80 min)

Goal: `Event` with modifiers/mouse/resize/close/tick, decoded in the TUI and GUI, one command
dispatcher, `Platform`, GUI close confirmation. No visible behaviour change in the TUI except mouse mode
enabled.

Files: `Ideil/Term/Input.lean` (Mods, Mouse, Event, `decodeOneEv`, `feedEvents`, `toKey?`),
`Ideil/Term/Ansi.lean` (mouse/focus/OSC sequences), `Ideil/Term/Base64.lean` (new), `Ideil/UI/State.lean`
(`nowMs`, `AppMsg`, `AppJob`, `Cmd.setClipboard/requestPaste/setTitle/io`), `Ideil/UI/Update.lean`
(`update : State → Event → …`; `updateKey` wrapper used by tests; `.resize`, `.closeRequest`, `.tick`),
`Ideil/UI/App.lean` (`Platform`, `Shell`, `runCmds`, `applyEvents`, `afterTick`, mouse mode on/off),
`IdeilGui/Backend.lean` (`pollMouse`, `getClipboard`, `setClipboard`, `setTitle` with defaults),
`IdeilGui/Keys.lean` (`decodeEvents`), `IdeilGui/Mouse.lean` (new), `IdeilGui/Raylib.lean`,
`IdeilGui/Stub.lean`, `IdeilGui/Loop.lean` (use `App.applyEvents`, closeRequest), `c/ideil_gui.c` (alt
bit inside the existing expression), `c/ideil_gui_input.c` (new), `lakefile.lean`, `docs/PURITY.md`,
`docs/decisions/WP2-A-events.md`.

Acceptance: `Unit.lean` new checks: `decodeString "\x1b[1;2A"` keeps returning `.up` while
`feedEvents` gives `.key .up {shift := true}`; `"\x1b[<0;10;5M"` → press left at (9,4);
`"\x1b[<32;11;5M"` → drag; `"\x1b[<64;1;1M"` → wheelUp; `"\x1b[<16;3;3m"` → release with ctrl;
`"\x1b[Z"` → shift-tab; `"\x1bx"` → alt-x; `.closeRequest` on a dirty state yields `confirmQuit` and no
`.quit`. `Gui.lean`: `Mouse.decode` of a 3-word packed event; `step` processing `.resize` and
`.closeRequest`; stub log shows `title …` after a `.setTitle` cmd; `Keys.decode` test unchanged. pty:
whole suite green unchanged. Risks: `ESC <char>` as Alt (a user who types very fast after Esc), covered
by the 300 ms rule the harness already follows; raylib close-flag semantics must be confirmed against
raylib 6.2's `rcore_desktop_glfw.c` (fallback: keep today's immediate quit and note it).

### WP-B: Rect/Layout, focus, overlay plumbing, colour and theme (≈85 min)

Goal: every cell of `View` placed by `layout s`; truecolour and italic end to end; `Theme.dark`; focus
cycling and pane scrolling; `Prompt`/`Popup` types with generic editing and drawing (no features).

Files: `Ideil/UI/Layout.lean` (new), `Ideil/UI/Theme.lean` (new), `Ideil/UI/State.lean` (`LayoutPrefs`,
`Focus`, `Overlay`, `infoScroll`, `sidebar`, `drag`; `showGoals` projection), `Ideil/UI/Update.lean`
(F6/Shift-F6, pane keys, wheel, border drags, `promptKey`, click-to-focus and click-to-place-cursor),
`Ideil/UI/View.lean` (rect-driven drawing, tab bar/sidebar placeholders, `drawPrompt`, `drawPopup`,
theme colours), `Ideil/UI/BuildPanel.lean` (`scroll`, draw into a rect), `Ideil/Term/Screen.lean`
(`Color.idx/rgb`, `italic`), `Ideil/Term/Ansi.lean` (`Caps`, 38;5/38;2, quantisation),
`IdeilGui/Raylib.lean`, `IdeilGui/Stub.lean`, `LeanTests/Unit.lean`, `LeanTests/Gui.lean`,
`tests/pty/harness_py.py` (`IDEIL_COLORS=16` in the spawn env), `docs/decisions/WP2-B-layout.md`.

Acceptance: `Unit.lean`: `layout` at 80x24 equals `{text := ⟨6,0,74,22⟩, message.y = 22, status.y =
23, tabBar.h = 0}`; with `infoview` at 100x30 `infoview.x = 60, w = 40`; at 50x20 the infoview collapses
and the 57-column message appears (existing `"narrow goals message"` test); build panel + sidebar +
infoview collapse order at 40x12; `Layout.hit`; `Ansi.sgr {fg := .rgb 1 2 3, italic := true} ==
"\x1b[0;3;38;2;1;2;3m"`; quantisation of `rgb 0 0 0` → `idx 16`; F6 cycles focus only through visible
panes; wheel over the infoview changes `infoScroll` not the buffer. `Gui.lean`: `styleStr` prints
`rgb`/`italic`. pty: suite green (header `| Goals`, geometry unchanged); new scenario
`10_focus_cycle.txt` (F6 with the goals pane open, Down scrolls the pane, Esc returns; status bar `Ln`
unchanged). Risks: `View` rewrite is the largest diff of the round, so keep `drawEditorRow`'s cell-level
logic intact and only re-base it on rects (P3 rewrites that function later).

### WP-C: Multi-document, selection, clipboard, undo grouping, engine follows the tab (≈90 min; needs B)

Files: `Ideil/UI/State.lean` (`EditorDoc`, `docs/active`, projections, `modifyDoc`, `ofDoc`,
`Mode.confirmClose`, `Cmd.openFile/docSwitched/saveAll`, `EngineUpdate.path`), `Ideil/UI/Update.lean`
(tabs, selection, copy/cut/paste, grouping), `Ideil/Core/Buffer.lean` (ranges, word motions),
`Ideil/Core/Undo.lean` (grouping), `Ideil/UI/View.lean` (`drawTabBar` with `*` markers,
selection/current-line colouring, status bar `[2/3]`), `Ideil/UI/App.lean` (`openFile`, `saveAll`,
`docSwitched`, several paths, title), `IdeilGui/Loop.lean` (paths), `Ideil/UI/EngineBridge.lean`
(`kindFor`/`guardEngine` with default `warn`, `onDocSwitched`, `switchEpoch`, per-path updates, build
entries against all tabs), `Main.lean`, `IdeilGui/Main.lean` (multiple paths; `guardEngine` moved),
`tests/pty/harness_py.py` (`<S-Right>` `\x1b[1;2C`, `<S-Left>`, `<S-Up>`, `<S-Down>`, `<S-Home>`,
`<S-End>`, `<C-PgUp>` `\x1b[5;5~`, `<C-PgDn>`, `<A-1>` `\x1b1`), `tests/scenarios/11_selection_clipboard.txt`,
`12_tabs.txt`, `13_undo_grouping.txt`, `tests/scenarios/QA1-01_*.txt` (`env IDEIL_EVAL_GUARD=external`),
`tests/pty/test_crash.py` (new default), `docs/decisions/WP2-C-multidoc.md`,
`docs/decisions/WP2-C-eval-guard-default.md`.

Acceptance: `Unit.lean`: shift-right x3 then typing replaces 3 chars; `Ctrl-A`, `Ctrl-X` empties the
buffer and emits `.setClipboard`; `Ctrl-V` emits `.requestPaste`; word motions on `foo_bar  (baz)`;
typing `abc` then `Ctrl-Z` restores `""` in one step, `abc`, `Left`, `d`, `Ctrl-Z` only removes `d`; a
gap > 1 s via `.tick` splits groups; two docs opened with `openDoc`, `nextTab` wraps, `closeTab` on a
dirty doc needs a second `Ctrl-W`, closing the last tab leaves one untitled doc; `applyEngineUpdate {
path := other }` does not touch the active doc. `Gui.lean`: loop runs `.openFile` from a stub and the
tab bar row appears; `requestPaste` with a stub clipboard inserts text. pty: `12_tabs.txt` opens `ideil
a.lean b.lean` at 80x24, expects the tab bar on row 0 with `a.lean` highlighted and `b.lean`, `<C-PgDn>`
switches (status shows `b.lean`), typing marks `b.lean*` in the tab bar, `<C-w>` prompts, `<Esc>`
cancels; `11_selection_clipboard.txt` uses `<S-Right>` x4, `<C-x>`, `<End>`, `<C-v>` and asserts the
row; the existing suite stays green (single file, no tab bar). Risks: the `EngineBridge` switch while an
op is in flight (covered by `switchEpoch`); embedded re-elaboration cost on each switch for big files
(acceptable, documented); `Unit.lean`'s 7 structure-instance states and `Gui.lean`'s `stateOf` must move
to `State.ofDoc` (mechanical).

### WP-D: Wide characters (≈60 min; needs B, parallel with C)

Files: `Ideil/Term/Width.lean` (new), `Ideil/Term/Screen.lean` (`Cell.cont`, `putStr`, `set` of wide
cells), `Ideil/Term/Ansi.lean` (skip `cont`), `IdeilGui/Render.lean` (continuation-first ordering),
`Ideil/UI/View.lean` (`drawEditorRow` x positions, cursor x, status/tab labels already via `putStr`),
`Ideil/UI/State.lean` (`ensureVisible` in cells), `Ideil/UI/Update.lean` (mouse column → codepoint via
`colAtWidth`), `tests/fixtures/wide.lean`, `tests/scenarios/14_wide_chars.txt`,
`docs/decisions/WP2-D-wide-chars.md` (supersedes WP-01-cell-width.md).

Acceptance: `Unit.lean`: `charWidth '漢' == 2`, `'α' == 1`, `'∀' == 1`, `'́' == 0`; `putStr` of
`"a漢b"` gives cells `a`, `漢`, cont, `b`; a render of a line `"漢x"` puts the cursor after `漢` at
`textLeft + 2`; `Ansi.renderUpdates` output for that row contains `漢x` with no filler. `Gui.lean`:
`plan` for `"漢"` yields the blank run at col+1 before the glyph run at col. pty: `14_wide_chars.txt`
opens a fixture with `-- 漢字 テスト` at 80x24, `End` then `expect_row -1 Ln 1, Col 12` and `expect_row
0 ^   1  -- 漢字 テスト$` (pyte applies `wcwidth` itself, so the pty model agrees). Risks: terminals
disagree on ambiguous-width symbols (we pick 1, as Terminal.app does); `Screen.diff` compares cells so
`cont` participates automatically.

Existing tests needing edits overall: `LeanTests/Unit.lean` (state construction sites for WP-C; new
checks per package), `LeanTests/Gui.lean` (`stateOf`, `step` arity if `Platform` is not defaulted, style
strings), `tests/pty/harness_py.py` (new key names, `IDEIL_COLORS=16`). Scenarios and pty tests
otherwise keep their geometry because the tab bar is hidden for one document, the sidebar is off by
default, and the infoview keeps the 40-column width and ` Goals` header.
