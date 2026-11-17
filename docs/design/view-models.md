# View models, hit maps and the module layering

How IDEiL's two front ends (the terminal UI, which draws cells, and the GUI, which draws VS Code's
point geometry over the same state) agree on what a pointer press means; how what is drawn, what a
press hits and what a background answer belongs to are kept one view; how the modules are layered
and which gate keeps the layering; where shared helpers live; and how dialogs, mouse targets and the
quick pick are built on this.

Where it lives: `Ideil/UI/VM/Types.lean` (the shared vocabulary), `Ideil/UI/VM/Hit.lean` (the GUI's
hit map), `Ideil/UI/VM/CellHit.lean` (the cell front end's hit map), `Ideil/UI/VM/Find.lean` and
`Ideil/UI/VM/Help.lean` (the two surfaces on view models) with their cell painters
`Ideil/UI/CellFind.lean`, `Ideil/UI/CellHelp.lean` and pixel painters `Ideil/UI/PxFind.lean`,
`Ideil/UI/PxHelp.lean`; `Ideil/UI/PxTargets.lean` (named targets); `Ideil/UI/State/Frame.lean`
(`prepareFrame`); `IdeilGui/Loop.lean` (the shell's point pass); `Ideil/UI/Dialog.lean`,
`Ideil/UI/RunDialog.lean`, `Ideil/UI/RunMouse.lean`, `Ideil/UI/Scrollbar.lean`,
`Ideil/UI/QuickPick.lean`, `Ideil/UI/RunPick.lean`; the layer table `scripts/layers.txt` and its gate
`scripts/layer-check.sh` (work in `scripts/layer_check.py`).

## The problem

1. Every pointer surface exists twice: once in cells (the terminal, and the GUI's cell canvas), once
   in points (the GUI's pixel chrome, laid out with VS Code's constants: the find widget is 419 × 34
   points, 14 in from the right, with 22-point button steps). The two geometries are not
   projections of one another: the cell find bar right-aligns `[↑] [↓] [Aa]` labels and shortens its
   hint first; tabs are measured in font advances on one side and in cells on the other.
2. What the two sides must agree on is the content and its meaning: which items exist, their state,
   labels and truncation priorities, counts and error flags, the selection and scroll window, and
   what a hit on an item means.
3. A press must land on what was drawn under the pointer, also while an ease is in progress, after a
   list was replaced under the user, or after a zoom changed the row height.
4. A background answer (a lexer's catch-up, an outline task) must be taken only by the tab that
   asked for it, even when another tab has the same path and text version.
5. The pure UI (state, reducer, views) must stay buildable and testable without the Lean compiler,
   the engine or any IO, and nothing may import upward in the layer stack without the gate saying so.
6. A helper used in several places must have one definition, so that two copies cannot drift.

## The design

### View models carry content and semantic targets, never geometry

A view model (`Ideil/UI/VM/<Surface>.lean`, namespace `Ideil.UI.VM.<Surface>`) holds:

- an inductive `Target` naming what an item *is* (`VM.Find.Target`: `box`, `input`, `toggle`, a
  button, …), with an instance of `VM.Named` giving its scripted `@name` (`find.case`,
  `title.back`). Names are the strings the scripted GUI, `scripts/mac-drive.sh target`, the targets
  file and the feature matrix use, and they do not change when a surface moves onto a view model;
- a structure of content and state flags: texts, rows, counts, `on`, `enabled`, `focused`,
  `selected`, `error`, the selection and scroll window, and each item's target;
- a `State`-free builder (`VM.Find.ofFind (f : FindState)`) so tests and terminal-only callers need
  no `State`, and `compute (s : State) : Option …VM` on top of it (`none`: the surface is not shown).
  Content that depends only on static tables is a closed definition computed once
  (`VM.Help.guiRows`).

Rules:

- No `Rect`, `PxRect`, point or cell appears in a view model. A unit-agnostic rule (shorten the
  hint before the count; drop the replace row when the bar has one row) is data in the view model
  (a priority, a flag), applied by each painter in its own unit.
- Colours stay with the painters. A meaning that picks a colour is a field (`severity`, `error`,
  `dirty`), never re-parsed from drawn text.
- Where the two views differ on purpose, the view model carries both and each painter picks; the
  difference is written in the view model's docstring. The find bar has three such places: a
  terminal label and a codicon per button; the option buttons in the terminal's button row but
  inside the find input in the GUI (`ButtonVM.option`); no count for an empty query in the terminal
  against VS Code's `No results` in the GUI.

### Painters keep their own geometry and return their hit rectangles

Each painter places its items in its own unit and returns, with its drawing, the rectangles of its
targets: `VM.Hits τ := Array (τ × PxRect)` from the pixel painter, `VM.CellHits τ := Array (τ ×
Rect)` from the cell painter.

- The pixel painter is two functions over one geometry: `hits` (pure placement) and then `ops`,
  which receives the hits and decides hover by target: `hits.hover? s.hoverPt` (the topmost target
  under the pointer), compared with each item's target, never a second rectangle test. A part that
  is drawn but is not a target (the find widget's count) is derived from a target's rectangle in
  `ops`, not placed a second time.
- **Hit order is paint order: later entries are on top.** Containers come first (the box, then its
  fields), then what sits on them (buttons, toggles inside a field). `Hits.at?`, `CellHits.at?` and
  `Layer.ofHits` take the topmost rectangle, so the named order and the hit priority are one list. A
  container is a target too, so the named list is `hits.named` with nothing filtered.
- Painters read only the view model, the layout they are given, `s.uiMetrics`, `s.theme` and
  `s.hoverPt`. A painter that needs anything else from `State` means a field is missing from its view
  model.
- The frame's `Layout` is computed once (`layout s` is a pure function of the state) and passed
  down: `PxFrame.screen s scr l` to `PxChrome.ops s l` and every painter, `PxTargets.targets s l`,
  and `Map.of`. Functions that take a layout take it last with the default `(l : Layout := layout
  s)`. The named targets of the status bar are computed from the items' ranges once per frame
  (`RunChrome.statusRanges`).

### One hit-testing function per front end

**GUI.** `VM.Hit.Map.of s` builds one hit map per frame state: the layout once, then one `VM.Layer`
per surface in the fixed priority `VM.Surface` lists, topmost first (status, dialog, help, title,
menu, pick, find, hover, scroll, tabs, side, crumbs, welcome, library, themeEditor, infoStrip,
infoBody, panelList, image, panel, canvas), the press actions (`VM.ActionLayer`: the find chevron,
the tab strips' group actions, the panel's overflow button, the activity bar and the side bar's
title actions), and the named targets as a `Thunk`, computed on first use. A layer answers `pass`,
`gap` or `hit h` (`VM.Answer`), where `h : VM.PointHit` is `cell col row` or `offGrid` (on a surface,
no grid cell). Queries:

| query | answers |
|---|---|
| `pointAt? x y strict` | what a pointer at a window point stands for (`none`: a gap between cards) |
| `cellAt? x y strict` | the grid cell of a mouse event; `offGrid` becomes the cell just outside the grid |
| `actionAt? x y` | the `VM.Action` of a left press |
| `frac x c r` | where the point lies inside its text cell |
| `find? name`, `lines` | the named targets and the targets file |

A surface on its view model contributes `Layer.ofHits surface region hits hitOf` over its painter's
rectangles (`Layer.modal` for a modal surface, which answers every point while it is open: the key
reference). The other surfaces answer through their own point-to-cell function wrapped by
`Layer.ofCellAt`, with the frame's layout and their geometry computed once per map. Both kinds go
through the one map. The shell (`IdeilGui/Loop.lean`) builds one map when it presents a frame
(pointer cell, targets file, title-bar no-drag rectangles, web view rectangles), one for the frame's
pointer events when there are any, and one on the first scripted `@name`.

**Cell front end.** `VM.CellHit.CellMap.of s l` collects the cell painters' hits of the surfaces on
view models (the find bar under the key reference); `CellMap.targetAt? col row` is the topmost target
at a cell, of type `VM.CellHit.Target`, a sum with one constructor per such surface. The reducer's
mouse rules ask it first for those surfaces and keep their own gating (mode, overlay). The other
surfaces keep their cell rules (`State.hitAt` / `Layout.hit`, `RunMouse`, the per-surface
`buttonAt`s). The GUI maps a point to its cell first, so the reducer's cell rules serve both front
ends.

**Which surfaces are on view models.** The title bar (`PxTitle`, typed targets without a view model
of its own), the find bar (`VM.Find`, `CellFind`, `PxFind`) and the key reference (`VM.Help`,
`CellHelp`, `PxHelp`). The others (tabs, breadcrumbs, quick pick, context menu, dialog and toast,
hover and completion, infoview, panel, side bar, pages, status bar, gutter) keep their `geo?` /
`cellAt?` functions, answer the GUI map through `Layer.ofCellAt`, and keep their cell painters in
`Ideil/UI/View/` and the `Run*` modules. A surface is moved onto a view model when it is reworked for
another reason; the move keeps every target's name and every hit (the pinned digests below must not
change).

**Import order of a surface on a view model.** `State` → `VM/<S>` → `Cell<S>` → `VM/CellHit` →
`Run*` → `View` → `Px<S>`. The cell painter is its own module `Ideil/UI/Cell<Surface>.lean` because
`VM/<S>` imports `State`, which imports the surface's own state module, so that module cannot draw a
view model; and the reducer (`Run*`), which asks the cell map, is below `View`.

### What is drawn, what a press hits and what an answer belongs to

- **Eases advance after the batch.** The GUI shell maps a press with the hit map of the frame drawn
  last. A tick only marks the eases due (`SmoothState.due`); they advance once the batch's events are
  through the reducer (`State.afterEvents` → `State.easeFrame`, `Ideil/UI/RunSmooth.lean`). So the
  presses of a batch meet the state that was drawn, and the frame drawn after the batch shows the
  eases at the tick's time. Rewinding the eases for a press was rejected: a wheel run posts its
  points through the surface's own wheel arm and cannot be taken back exactly at a clamp.
  (`scrolling.md` describes the eases themselves.)
- **A run over a surface other than an editor ends where it is when the surface shows another
  document** (the infoview after a tab switch, the panel after a tab change). The editor's ease, and
  a run over an editor group, end at their target on their own document, as VS Code finishes each
  editor's animation on its own scrollable.
- **Normal forms are restored before every frame.** `State.prepareFrame` (`State/Frame.lean`) first
  puts every position kept as a row and a part of a row in its normal form (`State.normRowSubs`: a
  zoom changes the row height), then the panel list's wheel view within the list shown
  (`State.panelViewNorm`, `Ideil/UI/PanelRows.lean`). Restoring at each place a list or the row
  height changes was rejected because some of those places are not reducer steps (the Problems list
  follows diagnostics that engine updates set; a zoom's new cell arrives through the shell's
  geometry). After a zoom the first line moves on by the whole rows the kept offset then holds; the
  fraction of the old row is not carried over. A list replaced by a new one (a new search,
  references answered again, an audit, a Sorries refresh) is shown from its top, as VS Code shows new
  results; a list that only shrinks keeps its view, brought within the list.
- **Background answers carry a job number.** A tab's request takes a fresh number from
  `State.nextJob` (`State.jobSeq`, never given twice in a run, `State/Access.lean`); the answer is
  matched by that number alone. A tab closed and reopened under the same path and text version
  therefore keeps its own colours and outline until its own answer comes, and a tab saved under a
  new name while its job runs still takes its own answer. A document identity given at creation was
  rejected: every place that makes an `EditorDoc`, tests included, would have to take a fresh number.
- **The shell's point pass keeps the whole state.** `IdeilGui.pxPass` runs the pixel-only steps
  (overlay sliders, the panel list's twisties, the hover's wheel, toasts) and keeps the whole state
  they return; each step hands back the very state it got for an event that is not its own, so a
  frame is asked for when an event was taken or the state is not that very state
  (`Ideil.Core.samePtr`). There is no list of changed fields to maintain.
- **Sub-point coordinates are bounded before the back end.** `ChromeOp.fitSub`
  (`Ideil/Term/Screen.lean`) cuts a rule to `subBound` (2^30 hundredths of a point) on each side and
  drops any other op whose origin, size or offset lies past it; `IdeilGui.Backend.subWord` also
  saturates. Saturating alone was rejected: it would keep a glyph at the word's end and turn a rule
  spanning the range into a wrong width.

### The module layering and its gate

The layer table `scripts/layers.txt` lists the layers bottom first, each with the layers it may
import (closed transitively), and assigns modules by exact name or glob, the most specific row
winning:

| Layer | Modules | May import |
|---|---|---|
| Core | `Ideil.Core.*` | — |
| Lang | `Ideil.Lang.*` | Core |
| Term | `Ideil.Term.*` | Core |
| Edit | `Ideil.Edit.*` | Lang, Term |
| UI | `Ideil.UI.*` except the shell's modules | Edit |
| Rt | `Ideil.Rt.*` | Core |
| Kernel | `Ideil.Kernel.*` | Rt |
| Engine | `Ideil.Engine`, `Ideil.Engine.*` | Kernel |
| Project | `Ideil.Project.*` | UI, Engine |
| Shell | `Ideil.UI.App(.*)`, `Ideil.UI.EngineBridge(.*)`, `Ideil.UI.Launch` | Project |
| Gui | `IdeilGui.*` | Shell |
| App | the executables' roots and the umbrella modules | Gui |

Two columns meet at Project: the pure column (Core, Lang, Term, Edit, the UI core) and the system
column (Rt, Kernel, Engine). The reasons for the order:

- Lang is below Edit because `Edit.Brackets` uses the Lean lexer; the abbreviation table is language
  data and lives in `Ideil/Lang/AbbrevTable.lean`.
- Term is below Edit because `Edit.Abbrev` reacts to keys (`Term.Key`). The terminal's input decoder
  yields `Ideil.Term.InputEvent`; the reducer's wider `Event` is defined in `Ideil/UI/Event.lean`
  (namespace `Ideil.Term.Event` kept), with `Event.ofInput`.
- Rt is beside the pure column, not above Term: nothing in Term or Edit needs the runtime, and placing
  Rt lower would let the pure layers do IO.
- Kernel is below Engine: the engine creates kernel checks and hands them what it elaborated
  (`Ideil/Kernel/Types.lean` holds `ElabResult` and `CommandEnv`).
- The UI core is below Project. The project services read and write the UI's own formats
  (`UIConfig`, `Session`, `ThemeSpec`, search hits, git status, tree ordering, the blueprint verdict)
  and the shell joins the reducer to the services. Moving those data types down into a lower layer
  was rejected as a reorganisation of `Ideil/UI` with no gain for what the rule protects.
- The file IO part of documents lives in `Ideil/Project/Document.lean` (namespace
  `Ideil.Core.Document` kept, so that dot notation `d.save b` works).

The table has no `allow` rows. `bash scripts/layer-check.sh` (stage `layer` of `scripts/qa.sh`) first
runs the checker's self-test, then the check, and fails on:

1. an upward import (a layer neither the module's own nor one it may import), unless an
   `allow <from> -> <to> : <reason>` row names it;
2. a cycle between layers in the graph of the actual imports;
3. a production module that no row assigns, or a row that matches no module;
4. an `allow` row for an import that does not exist or is not upward;
5. a forbidden import in the UI core: the `pure-layer` (UI) and every module it imports,
   transitively, must not import `Lean`, `Lean.*`, `Lake`, `Lake.*`, `Lean4Lean(.*)`,
   `LeanExport(.*)`, `Ideil.Rt.*`, `Ideil.Kernel.*`, `Ideil.Engine(.*)` or `Ideil.Project.*`. `Init`
   and `Std` are allowed. The whole `Lean` library is forbidden, not only its elaborator parts, so
   that the reducer stays buildable without the compiler; a later need is a table change with its
   reason;
6. a disagreement between the checker's header parser and `lean --deps-json` over every file, when
   `lean` is on PATH (the wrapper sources `scripts/env.sh`).

The self-test plants, in memory, an upward import, a cycle through a planted exception, an unassigned
module, an unused row, a stale exception, `Lean.Elab.Command` / `Lean.Meta.Basic` /
`Lean.Compiler.IR.Basic` / `Lean` imported by a UI module, and `Lean.Elab.Frontend` imported by a
Core module the UI core reaches; each must be caught. It also parses a header with comments, a doc
comment containing `import`, `public` / `meta` / `all` modifiers and a `«»` name. The tool reads
source text only and writes nothing. The manual's architecture overview
(`manual/Manual/Architecture/Overview.lean`, "The Layers") draws the layer graph from the same table.

**Large modules are split along their subjects and kept as umbrellas.** `Ideil/UI/State.lean` is a
re-export of its parts (`Ideil/UI/State/*.lean`: `Cmd`, `Nav`, `Blueprint`, `Doc`, `Record`, `Access`,
`Math`, `Groups`, `TabCheck`, `TabStrip`, `Layout`, `Engine`, `Frame`, `Problems`); `View.lean`,
`App.lean` and `EngineBridge.lean` keep the declarations that assemble their parts
(`Ideil/UI/View/*.lean`, `Ideil/UI/App/*.lean`, `Ideil/UI/EngineBridge/*.lean`) and import them. The
parts keep the umbrella's namespace (`Ideil.UI`, `Ideil.UI.State`, `Ideil.UI.EngineBridge`), so every
import of an umbrella keeps working and a module needing one part may import just that part. Each
part imports only the modules its declarations use, so the parts form a tree below the umbrella.
`EngineBridge.poll` stays whole in `EngineBridge/Poll.lean`: it threads one state pair and many
locals through its steps, and cutting it would be a rewrite, not an extraction.

### One home per shared helper

Helpers that several modules need have one definition each:

| Module | Holds |
|---|---|
| `Ideil/Core/Hex.lean` | hex digit parsing and formatting (upper and lower case) |
| `Ideil/Core/Num.lean` | `clampTo` |
| `Ideil/Core/KeyValue.lean` | the `key = value` text formats of settings, sessions and themes |
| `Ideil/Core/Text.lean` | `spaces`, `padRight`, `padLeft`, `takeWithin`, `plural`, `leadingSpaces`, `oneLine` |
| `Ideil/Core/Ident.lean` | `isIdentChar`, the identifier word under the cursor, the table of identifier predicates |
| `Ideil/Core/Path.lean` | path normalisation, `isUnder`, `relTo?`, `relToOr`, `absOf` |
| `Ideil/Core/Url.lean` | `percentDecode` |
| `Ideil/Lang/Chars.lean` | the lexers' character helpers and splices |
| `Ideil/Lang/LeanDecl.lean` | declaration keywords, modifiers, the declared name of a line |
| `Ideil/Project/ConfigDir.lean` | the settings folder, its path rule, atomic writes, the empty-value rule per file |
| `Ideil/UI/Theme.lean` | `Theme.bgOr` / `Theme.fgOr` and `Severity.word` |
| `Ideil/UI/Debounce.lean` | the debounce state machine of the settings and session writes |
| `Ideil/UI/PxIcons.lean` | the painters' shared codepoints, hover test and slider fade |

Some variants are kept on purpose because they differ in behaviour, and each is documented where it
lives: the two `ellipsize`s (cells keep one cell for `…`; points reserve `…`'s real advance); the two
path normalisations `Path.normPath` (textual: `../a` and `/..` kept) and `Path.normPathRooted` (`..`
clamps at the root), which differ also on absolute paths; `Path.relTo?` (`none` outside) and
`Path.relToOr` (the path itself outside); hex output case per caller (upper case for theme files, the
colour picker and percent-encoding, lower case for cache keys); `KeyValue.splitKV?` with or without
`=` in the value; and six identifier predicates with different rules for non-ASCII letters, listed
in `Ideil/Core/Ident.lean`'s module docstring.

### Dialogs

`Ideil/UI/Dialog.lean` is pure geometry and drawing, without `State`. A `Dialog` has a title, body
lines, `buttons : Array (String × DialogAction)`, the selected button `sel`, one-key answers
`keys : Array (Key × Nat)`, column stops for table rows in the body, and a scroll offset for a body
taller than the box. `DialogAction` is a closed inductive (`cancel`, `saveAll`, `discard`, `save`,
`overwrite`, `revert`, `replaceAll`, `run c`, `deletePath p toTrash`, the trust actions,
`exportTheme`, `createBlueprint`). A dialog is the overlay `Overlay.prompt d`.

`Ideil/UI/RunDialog.lean` runs it: arrow keys and Tab move the selection, Enter and Space run the
selected button, Esc cancels, the dialog's `keys` run their button, and every other key is
swallowed; a left press on a button runs it, motion over a button selects it, everything else is
swallowed except a press on the `×` of the very tab a close dialog is about. The key handler takes
the dialog before the modes, and the mouse chain begins with `dialogMouse`, then `helpMouse`, then
`popupMouse`.

The confirmations keep their message-line text and their modes (`Mode.confirmQuit`,
`confirmClose i`) under the dialog: the terminal UI and the pty scenarios read the message line, and
it documents the keys the dialog honours. The close dialog's **Save** switches to the tab, saves it,
and the tab closes when the save answer arrives (`EditorDoc.closeAfterSave`,
`State.closeAfterSaved`), as Ctrl-S then Ctrl-W would. In the GUI the body is wrapped, never cut
(`PxDialog.bodyLines`), and scrolls with the wheel when taller than the box.

### Mouse targets

- **Scroll bars** (`Ideil/UI/Scrollbar.lean`): pure geometry `Scrollbar.thumb total visible top
  height`, its inverse `topFor`, `hit` (`above`, `thumb grab`, `below`) and `page`; GUI only. The
  editor's thumb reaches the bottom when the last line is the last shown, while the wheel scrolls on
  until the last line is at the top.
- **Gutter, status bar, tab strip, breadcrumbs, panel, tree, outline** (`Ideil/UI/RunMouse.lean`): a
  diagnostic mark moves the cursor and shows the message (and the Quick Fix list when the line has
  fixes), the lightbulb opens Quick Fix, a git bar opens the hunk's menu, a declaration mark shows its
  status; the status items open their menus or commands (`RunChrome.StatusHit`); the tab strip
  scrolls with the wheel (its scroll is forgotten once the active tab changes, so the strip shows the
  active tab again), closes on a middle press and reorders on a drop within its strip; the
  breadcrumbs' file segment opens the siblings; the panel's header buttons sit before ` ⤢ ×`, where
  VS Code has them, so the terminal body keeps its rows.
- **Explorer operations** (`Ideil/UI/RunTreeOps.lean`): New File / New Folder (a prompt that starts
  with a selected default name, so the mouse-only path has something to create), Rename (tabs under
  the path re-pointed in both groups, text, undo and dirty state kept), Delete (a dialog with Cancel
  selected; the tabs under the path close).

### The quick pick

`QuickPickState.geometry` gives a `PickGeo` (box, input row, first item row, row count, inner width,
the `×` column), the numbers the view draws with, centred or anchored to the command bar
(`Layout.barAnchor?`). `State.quickPickMouse` (`Ideil/UI/RunPick.lean`) takes the mouse while a pick
is open, called right after the context menu's `menuMouse`:

- a left press on an item row selects and accepts it (Enter's path); on the row's `×`
  (`PickItem.closeAction`) it runs that action and keeps the pick open; on the title or input rows
  nothing happens;
- a right press inside closes the pick and opens a context menu: the bar's (`ContextMenu.forBar`)
  on the anchored input row, `ContextMenu.forPalette` in the command palette; in other picks it is
  swallowed;
- the wheel scrolls the list (by points with pixel chrome, `QuickPickState.scrollByPt`; by rows in
  the terminal) without moving the selection; drags, releases, motion and other presses inside are
  swallowed;
- a press outside returns `none`: the caller replaces the state with `quickPickOutside` (Esc's exact
  state, preview restored) and handles the press as usual, so a click in the text places the cursor.

`quickPickAccept` and `restorePreview` live in `Update.lean` (they run commands), which imports
everything else, so they are passed in as arguments, as `menuMouse` takes `Command.run`.

## Alternatives considered

- **A unit-independent box model with cell and point projections.** Rejected: the pixel layout is
  VS Code's point constants and the cell layout its own rules, so a shared box model would be wrong
  for one painter or would carry both geometries.
- **Converting every surface to a view model.** Converting the find bar and the key reference showed
  that a conversion does not reduce code (figures below): the view model adds its types, docstrings
  and semantic targets, while what the twin painters computed twice was small. What it buys is one
  hit path, typed targets and an import order where the reducer sees the painters' rectangles. The
  remaining surfaces answer through the same hit map by `Layer.ofCellAt`.
- **Moving `AppMsg` into Term, parameterising `Event` by the message type, or an opaque payload**, to
  remove the Term → UI import. Rejected: the first drags commands, git and theme types down; the
  second changes every `.app` pattern; the third stops the reducer matching on it. `InputEvent`
  changes four call sites.
- **A per-step "changed" flag in the shell's point pass.** Rejected for touching every step's
  signature; the pointer comparison needs none.

## Measurements

Where a figure below names no machine or no date, it was not recorded.

- Converting the find bar and the key reference to view models (production Lean, lines and code
  lines without comments and docstrings, counted over the modules each conversion touched): find bar
  +125 lines / +39 code lines; key reference +93 / +29; shared modules (`VM/Types` helpers,
  `VM/CellHit`, `VM/Hit`) +79 / +38; total +297 / +106. A line count depends on no machine.

## What is tested and what is proved

- `LeanTests/PixelHitPath.lean`: over a matrix of GUI scenes (window size, zoom, side bar, panel,
  split, overlays, pages, math bitmaps) it probes a grid of window points plus the corners and centre
  of every named target, and digests what the shell makes of each (the cell of a press and of a drag,
  the pixel action, the point's fraction of its cell), the named-target list, a scripted press at
  every target, and the composed frame. The digests are compared with `tests/digests/hit-digests.txt`;
  `IDEIL_HIT_DIGESTS_UPDATE=1` rewrites the file for an intended change.
- `LeanTests/FindHelpViewModels.lean`: the two view models for fixed states, their cell and pixel
  target lists and names, `hitOf`, and the cell hit map.
- `LeanTests/ViewConsistency.lean`: through the reducer and the shell's point events, lists that
  shrink or are replaced, background answers taken only by the tab that asked, presses during an
  ease, and a zoom out with surfaces scrolled by part of a row.
- `LeanTests/DialogsMouse.lean`, `LeanTests/DialogLayout.lean`, `LeanTests/QuitFromDialog.lean`:
  dialog geometry, keys and mouse for each confirmation flow; every dialog's body at the smallest
  window and at 1440 × 900 (nothing cut, everything inside the window, the wheel reaching the last
  line).
- `LeanTests/ScrollbarsTabsMouse.lean`, `LeanTests/MenusMouse.lean`, `LeanTests/QuickPickMouse.lean`:
  scroll bar geometry and drag, gutter and status hit tables, tab strip, breadcrumbs, panel, tree
  operations, outline, menus, and the quick pick's geometry against the drawn rows; with the GUI
  scripts `tests/gui/dialogs_mouse.txt`, `tests/gui/targets_mouse.txt`,
  `tests/gui/quickpick_mouse.txt`, `tests/gui/menus_mouse.txt`, replayed through `update`.
- `LeanTests/SharedHelpers.lean`: for each helper with one home, the edge cases where separate
  copies would differ, pinned through the callers' public functions.
- The layering is checked by `scripts/layer-check.sh` with its self-test (above); it is a stage of
  the quick gate (`gates.md`).
- The rectangle containment the hit maps test is proved (`proofs/IdeilProofs/UI/Layout/Rect.lean`); nothing
  else in this note is.

## Known limits

- Only the title bar, the find bar and the key reference are on view models; the other surfaces keep
  twin cell and point hit functions, and their agreement is held by the pinned digests, not by
  construction.
- A converted surface's `frame?` runs once per consumer (overlay rectangles, overlay ops, cursor,
  targets, hit map); a per-frame record of every surface's view model and hits is not built.
- After a zoom the part of a row that was scrolled out is not carried over to the new row height.
- A wheel event outside an open quick pick is swallowed; VS Code scrolls the editor under it.
- When the quick pick's box is too small to draw (`geometry` is `none`), presses are not taken by it.
- The layer gate reads import headers only; it does not see what a module does through a function
  passed in from above (as `quickPickAccept` is).
