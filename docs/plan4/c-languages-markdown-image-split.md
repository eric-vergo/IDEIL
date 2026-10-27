<!-- Round 4 design notes, written by the planning agents on 2026-10-27; PLAN-4.md is the contract and wins where they differ. -->

I have what I need. Here is the plan.

# IDEIL round 4, part C: per-type languages, Markdown preview, image viewer, split editor

## Shared facts and conventions this plan builds on

- Active tab index is `State.active` (not `curIdx`); `State.cur`, `State.docs`, `State.modifyDoc` are the accessor layer (`/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/State.lean:489-520`). 51 `s.docs` / 24 `s.active` uses outside `State.lean` across 15 files; nearly all mean "the tab strip the user is looking at", which is what C4 preserves.
- Hot-spot rules (docs/PLAN-3.md:168-171): `State.lean` append-only blocks (new `EditorDoc`/`State` fields go at the end of the structure, before `deriving`), `Update.lean` one hook line per package, `View.lean` one draw function per package, `Commands.lean`/`KeyMap.lean`/`Run.lean` one line each, `App.lean` job arms, `AppMsg.lean` append, `tests/pty/harness_py.py` keys.
- Special tabs precedent: `RunDiff.openDiffDoc` (`Ideil/UI/RunDiff.lean:40`) and `ThemeEditor.openThemeEditor` (`Ideil/UI/ThemeEditor.lean:369`): pseudo `doc.path`, `readOnly := true`, `kind`, `gitHunks := some #[]`, `#[.docSwitched]`; `View.drawEditor` (`View.lean:473`) dispatches on `s.cur.kind`; Esc-closes in `Update.baseKey`; cursor hidden in `renderCells` (`View.lean:992`).
- Infoview line model: `Infoview.Line {segs fill toggle target indent spans}`, `Toggle` (closed inductive, `Infoview.lean:156-163`), `Built {rows toggles targets spans}` + `buildAll` (`:463-476`), `wrapLineCellsSpans` (`:429`), `rowToggles/rowTargets`. `SpanRef {goal part line col kind name?}` is reusable for links (`kind := "link"`, `name? := some url`).
- GUI drawing path: `Deco` (`Ideil/Term/Screen.lean:69-78`) → `Render.plan` resend-on-change (`IdeilGui/Render.lean:81-86`) → `Raylib.packDeco` → C store + replay in `ideil_gui_end` (`c/ideil_gui.c:62`, 92 lines, `c/ideil_gui_win.c` 76 lines). Stub logs `deco …`.
- `Ideil.Rt.IO` has `readBytes`, `openRead`/`readSome`, `stat` (`Ideil/Rt/IO.lean:68-133`): header-only reads need no new C.
- Pty harness defaults `IDEIL_ENGINE=off`; `unenv IDEIL_ENGINE` gives the supervised default. Key byte for Ctrl-\ (`0x1c`) is already decoded by the TUI (`Ideil/Term/Input.lean:228`) and the GUI (`IdeilGui/Keys.lean:56`), but the harness has no `<C-Backslash>` name yet. Ctrl-Shift-V and Ctrl-1/2 are not distinguishable in a terminal: TUI gets `Ctrl-K` chords.
- Quick pick ignores the mouse today (`Reduce.mouseEvent`, `Reduce.lean:558`). The new mouse-reachability rule makes this a shared prerequisite (C0 below).
- Scenario numbers 78, 79 are free (last is 77); user pinned 80 and 81.

## C0 (prerequisite, S): quick pick mouse

Needed by C1's language pick and by every "pick from a list" step in the mouse-only GUI scripts.

- `Ideil/UI/QuickPick.lean`: `def QuickPickState.rowAt (q) (cols rows : Nat) (anchor : Option (Nat × Nat × Nat)) (col row : Nat) : Option Nat` (item index under a cell, same geometry as `drawCursor`/`drawAnchored`), `def QuickPickState.inBox … : Bool`.
- `Ideil/UI/Update.lean`, `dispatch` of `.mouse` while `overlay = some (.quickPick q)` (new hook before `menuMouse`): left press on an item row → select + `quickPickAccept`; wheel → `moveSel ±3`; press outside the box → close (as Esc). `IdeilGui/Loop.shapeAt`: hand over item rows.
- Tests: unit (press row 2 accepts item 2; outside closes); stub `cursor-shape pointing-hand` over the list.

## C1. Per-type language handling (M)

### Interface contract

New file `/Users/eric/Documents/GitHub/IDEIL/Ideil/Lang/Lang.lean` (no imports beyond core):
```lean
namespace Ideil.Lang
inductive Lang | lean | markdown | toml | json | yaml | shell | python | text
deriving BEq, DecidableEq, Repr, Inhabited
def Lang.all : Array Lang
def Lang.ofPath (p : System.FilePath) : Lang       -- lowercased extension; basenames: lakefile.lean → lean,
                                                    -- lakefile.toml → toml, lake-manifest.json → json, lean-toolchain → text
def Lang.name : Lang → String                       -- "Lean 4" "Markdown" "TOML" "JSON" "YAML" "Shell" "Python" "Plain Text"
def Lang.ofName? : String → Option Lang
def Lang.hasEngine : Lang → Bool                    -- lean only
def Lang.abbrevs : Lang → Bool                      -- lean, markdown
def Lang.commentPrefix : Lang → Option String       -- "--" lean; "#" toml yaml shell python; none md json text
def Lang.isProjectConfig (p : System.FilePath) : Bool  -- lakefile.lean, lakefile.toml, lake-manifest.json, lean-toolchain
```

New file `/Users/eric/Documents/GitHub/IDEIL/Ideil/Lang/Scan.lean` (imports Lex + the six scanners):
```lean
inductive LineState
  | lean (st : Lex.State)
  | markdown (st : MarkdownLex.State)   -- MarkdownLex.State = text | fence (info : String) (marker : Char) (len : Nat) (inner : Option Lex.State)
  | toml (st : TomlLex.State)           -- normal | mlString (basic : Bool)
  | yaml (st : YamlLex.State)           -- normal | blockScalar (indent : Nat)
  | python (st : PythonLex.State)       -- normal | triple (quote : Char)
  | shell | json | text                 -- stateless
deriving BEq, Repr, Inhabited
def initState : Lang → LineState
def scanLine (lang : Lang) (st : LineState) (line : String) : Array Lex.Span × LineState
def LineState.leanState? : LineState → Option Lex.State   -- `.lean st` or a fenced `lean` block's inner state
structure Cache where starts : Array LineState := #[.lean .normal]  -- mirrors Lex.LexCache: build, insertLines, deleteLines
```
Six scanner files `/Users/eric/Documents/GitHub/IDEIL/Ideil/Lang/{Markdown,Toml,Json,Yaml,Shell,Python}Lex.lean`, each `namespace Ideil.Lang.<X>Lex` with `State`, `scanLine (st : State) (line : String) : Array Lex.Span × State`, producing existing `Lex.Kind`s:
- Markdown: ATX heading line → `keyword` (whole line); `**bold**` → `attribute`; `*em*`/`_em_` → `variable`; `` `code` `` → `string`; links `[t](u)` text → `function`, url → `comment`; `> ` quote → `comment`; list markers `- * + 1.` → `symbol`; `---`/`***` rule → `symbol`; fenced block: ```` ```lean ```` lines lexed by `Lex.scanLine` with the carried inner state, other fences → `string`; HTML tags → `comment`. Also exports `MarkdownLex.inlines (s : String) : Array Inline` with `inductive Inline | text | code | bold | em | link (text url) | image (alt url) | html`, shared with C2's renderer so highlighting and preview agree.
- TOML: `[table]`/`[[array]]` → `keyword`; `key =` → `property`; strings (basic, literal, multi-line) → `string`; numbers/dates → `number`; `true false` → `keyword`; `#` → `comment`.
- JSON: object keys → `property`; strings → `string`; numbers → `number`; `true false null` → `keyword`; braces → `symbol`.
- YAML: `key:` → `property`; `- ` → `symbol`; quoted strings → `string`; `|`/`>` block scalars → `string` carried by indent; `#` → `comment`; anchors `&x *x` → `variable`.
- Shell: keyword list (`if then else fi for in do done case esac while function export local return`) → `keyword`; `$VAR ${…}` → `variable`; strings → `string`; `#` → `comment`; `name()` → `function`.
- Python: keywords → `keyword`; `def f`/`class C` names → `function`; strings incl. triple-quoted carried → `string`; `#` → `comment`; decorators `@x` → `attribute`; numbers.

New file `/Users/eric/Documents/GitHub/IDEIL/Ideil/Lang/Outline.lean`:
```lean
def Outline.symbols (lang : Lang) (lines : Array String) : Array Ideil.UI.UISymbol  -- needs UISymbol: put it in Ideil/UI/Outline.lean instead (UI core, imports Nav)
```
Place as `/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Outline.lean` (imports `Ideil.UI.Nav`): Markdown headings (`kind := "heading"`, `depth := level - 1`, `range` to the next heading of ≤ level), TOML `[a.b]`/`[[require]]` (`kind := "table"`, nested by dots), Python `def`/`class`, Shell functions, YAML top-level keys. JSON/text: `#[]`.

Changes in the UI core:
- `Ideil/UI/Highlight.lean`: `HighlightCache.lex : Scan.Cache` (was `Lex.LexCache`), new field `lang : Lang := .lean`; `ensure` scans with `Scan.scanLine c.lang`; `startOf : Nat → Scan.LineState`; new `startOfLean (l) : Lex.State := (startOf l).leanState?.getD .normal` for `Brackets.matchAt`; `invalidateFrom` unchanged in logic.
- `Ideil/UI/State.lean` (append to `EditorDoc`): `lang : Lang := .lean`. (Append to `State`): `projectConfigNoticed : Bool := false`. `prepareFrame` (`State.lean:908`): reset `hl` when `d.hl.lang != d.lang`, scan with `Scan.scanLine d.lang`, apply the semantic overlay only when `d.lang.hasEngine`, brackets via `startOfLean`. New `def abbrevOn (s : State) : Bool := s.abbrevEnabled && s.cur.lang.abbrevs`; `pendingAbbrev?` (`:901`) uses it.
- `Ideil/UI/Reduce.lean:403, 440, 448`: `s.abbrevEnabled` → `s.abbrevOn` (the quick pick in `Update.lean:134-136` stays global). `markSaved` (`Reduce.lean:596`): if `Lang.isProjectConfig doc.path && !s.projectConfigNoticed` then message `project config changed: Restart Engine ({s.shellKey "Ctrl-R"}) to reload the search path`, set the flag.
- Lang assignment, one helper `EditorDoc.withLang (d) : EditorDoc := { d with lang := Lang.ofPath d.doc.path }` in State.lean; call sites: `App.lean:371` (`.openFile`), `App.lean:636` (`initialState`), `RunDisk.saveUntitled` (`RunDisk.lean:102`, Save As), `RunDisk.reloadDoc` keeps `lang`. `newFile` stays Lean.
- `Ideil/UI/EngineBridge.lean:493`: `noEngineFor s := s.readOnly || s.doc.loadError.isSome || !s.cur.lang.hasEngine`. `pollNoEngine` (`:948`): `why := if !s.cur.lang.hasEngine then s!"{s.cur.lang.name} file" else if s.readOnly then "read-only" else "unreadable"`; label `engine: -` for the language case (no parenthesis), goals note `({why}; no engine)` → `(Markdown file; no engine)`. No worker spawns: `onOpen`/`onDocSwitched` return before `runOp` when `noEngineFor` (already the case).
- `State.infoState` (`State.lean:736`): `restart := !s.readOnly && s.cur.lang.hasEngine`.
- `Ideil/UI/RunChrome.lean:34` `kick`: when `!s.cur.lang.hasEngine`, fill `symbols := Outline.symbols lang buf.lines`, `symbolsGot := some editGen` purely (no request). `View.drawOutline` (`View.lean:540`) message rule: `(symbols unavailable)` only when `readOnly` or external; a non-engine language with no headings says `(no symbols)`.
- `Ideil/UI/Chrome.lean:216`: `statusRightParts` last item `s!"{{}} {s.cur.lang.name}"`; `statusPlain` (`View.lean:~100`) appends ` | <name>` when it fits (dropped first, before the git part). New `Chrome.langItemCols (s : State) : Option (Nat × Nat)` (cells of the language item in whichever status text is shown); `RunChrome.statusHit` gains `.lang` → `Command.changeLanguage`.
- `Ideil/UI/FileTree.lean:290`: dim rule `Lang.ofPath n.name == .text` (import `Ideil.Lang.Lang`).
- New command `changeLanguage` ("Change Language Mode") in `Commands.lean` (+`all`, +`title`), handled in new `/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/RunLang.lean` (`handle`, one line in `Run.lean` before `RunCore`): quick pick over `Lang.all` names (current marked), accept → `modifyDoc (lang := …)`, `hl` reset, `#[.docSwitched]` (engine attaches/detaches). GUI menu: View > "Change Language Mode…" (`IdeilGui/Menu.lean`).
- Mouse reachability: status-bar language item click (both chrome modes) opens the pick; pick rows clickable (C0).

### Steps
1. `Lang.lean`, scanners, `Scan.lean`, unit fixtures and tests (no UI change yet).
2. `Highlight.lean` generalisation + `prepareFrame`; verify `ideil-test` lexer tests still pass (`Lex.LexCache` kept for them).
3. `EditorDoc.lang` + assignment sites; `abbrevOn`; bridge guard + labels; `infoState.restart`.
4. Outline + `RunChrome.kick`; status bar text + click; `RunLang` command, palette, menu; tree dim.
5. Lakefile notice. Tests, scenario, GUI script, docs/decisions/WP4-C1-languages.md.

### Tests
- Unit (`LeanTests/Unit.lean`, new `langTests`): `Lang.ofPath` table (incl. `lakefile.lean → lean`, `lakefile.toml → toml`, `lean-toolchain → text`, `.yml/.yaml`, uppercase `.MD`); per scanner: fixture files `tests/fixtures/lang/{sample.md,sample.toml,sample.json,sample.yml,sample.sh,sample.py}` lexed whole (no crash, state returns to initial at EOF) plus per-line expected kind lists (heading → keyword, fenced `lean` line → `keyword` for `theorem`, TOML `[[require]]` → keyword, `name =` → property, YAML block scalar continuation → string, Python triple quote across lines); `Outline.symbols` on `sample.md` (3 headings, depths) and `sample.toml`; `noEngineFor` on an `.md` state is true while a `.lean` read-write state is false; `abbrevOn` false in `.toml`; `statusRightParts` ends `{} TOML`; `prepareFrame` on a `.toml` doc yields `property` spans and no semantic overlay.
- Stub (`LeanTests/R4Lang.lean`, added to `lean_lib GuiFeatures.roots` and called from `LeanTests/Gui.lean`): a `.md` tab drawn with `IDEIL_CHROME` on shows `{} Markdown` in the status run; a click on it logs the quick pick; picking `TOML` changes the status text.
- Pty `tests/scenarios/78_language_modes.txt`: `unenv IDEIL_ENGINE`, `write $TMP/README.md`, open 100x30 → `expect_row -1 engine: -`, F9 → `expect \(Markdown file; no engine\)`, `expect_cell_re 0 #\sTitle fg=...` heading colour; open `$TMP/lakefile.toml`, type `\alpha ` → `expect \\alpha` literal; Ctrl-S → `expect project config changed`.
- GUI script `tests/gui/lang_status.txt` (mouse-only): click the status-bar language item, click the `TOML` row, shot. Acceptance line: every feature in this package is exercised by a mouse-only GUI script in `tests/gui/*.txt`.
- Real-input QA: open `README.md` and `lakefile.toml` in the Rokicki project from the tree; status says `Markdown`/`TOML`, `engine: -`, no `ideil-engine` child in Activity Monitor.

### Acceptance
`lake build --wfail && ideil-test && ideil-gui-test && purity-check.sh && pty suite` plus: `.md` opens editable with `engine: -` and no worker; abbreviations off in `.toml`; outline shows headings; status bar language item clickable; tree `.md/.toml/.json/.yml` rows not dim.

### Risks / fallbacks
- `HighlightCache` type change touches `Brackets.matchAt`'s `startOf` argument (one adapter). Fallback: keep `Lex.LexCache` and add a parallel `Scan.Cache` only for non-Lean (two fields).
- Nested Lean fences in Markdown need the inner `Lex.State` carried; if convergence misbehaves, fences start fresh at `.normal` per block.
- Markdown TeX `$…$` in Verso prose: leave as text (no span).

## C2. Markdown preview, both shells (M-L; needs C1; "to the side" needs C4)

### Interface contract

New file `/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/MarkdownState.lean` (tiny, imported by `State.lean`, like `ColorPicker.ThemeEditorState`):
```lean
structure MarkdownView where
  collapsed : Array Nat := #[]          -- heading block indices folded
  srcGen : Option Nat := none           -- the source EditorDoc.editGen rendered
  dueAt : Option Nat := none            -- debounce: re-render not before this ms
  width : Nat := 0                      -- width the rows were laid out for
  rows : Array Infoview.Line := #[]     -- the rendered logical lines (before wrapping)
deriving Inhabited
```
`Ideil/UI/Diff.lean:35`: `DocKind` gains `| markdown (src : System.FilePath)`; `DocKind.isMarkdown`, `markdownSrc?`.
`Ideil/UI/Infoview.lean`: `Toggle` gains `| mdHeading (i : Nat)` (exhaustive matches: check `RunChrome.infoKey`/`RunInfoview` arms use `_`); new `def layoutLines (ls : Array Line) (width : Nat) : Built` (the fold body of `buildAll`, which then calls it). `State.lean` (append to `EditorDoc`): `previewOf : Option System.FilePath := none`, `md : MarkdownView := {}`.

New file `/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Markdown.lean` (pure; imports `Ideil.Lang.MarkdownLex`, `Ideil.UI.Infoview`, `Ideil.UI.Theme`):
```lean
namespace Ideil.UI.Markdown
inductive Block
  | heading (level : Nat) (inl : Array MarkdownLex.Inline)
  | para (inl : Array MarkdownLex.Inline)
  | code (info : String) (lines : Array String)
  | list (ordered : Bool) (start : Nat) (items : Array (Nat × Array MarkdownLex.Inline))  -- (indent level, inlines)
  | quote (paras : Array (Array MarkdownLex.Inline))
  | rule
  | table (header : Array (Array MarkdownLex.Inline)) (aligns : Array Char) (rows : Array (Array (Array MarkdownLex.Inline)))
  | image (alt url : String)
def parse (lines : Array String) : Array Block
def decodeEntities (s : String) : String                 -- &amp; &lt; &gt; &quot; &#NN;
def render (text : String) (width : Nat) (th : Theme) (collapsed : Array Nat := #[]) : Array Infoview.Line
def renderPlain (text : String) (width : Nat) : Array String   -- rows of `render` as text (tests, hover rows)
def headingToggles (ls : Array Infoview.Line) : Array Nat
```
Styling (new `Theme` fields with defaults, mapped in `Theme.ofSpec` from existing slots, no new `ThemeSlot`): `mdHeading := token .keyword + bold`, `mdEmph := { token .attribute with italic := true }` (decision: italic is kept as `italic := true` for the terminal, and the colour carries it in the GUI, which ignores italic; no underline, which stays reserved for links), `mdCode := token .string`, `mdLink := { accent with underline := true }`, `mdQuote := dim`, `mdRule := borderLine`. Rendering rules: heading rows `▾ `/`▸ ` + text, `toggle := some (.mdHeading i)`, `Deco.hline … bottom` under H1/H2 (GUI); folded headings hide their blocks until the next heading of ≤ level; paragraphs wrap by `wrapLineCellsSpans` (indent 0); lists `  • `/`  1. ` with `indent` = marker width; blockquote rows prefixed `│ ` in `mdQuote`; rule → a row of `─` in `mdRule`; fenced `lean` → `Lex.scanLine` + `th.token` per span, other fences monospace `dim` with a 2-cell indent; tables: column widths = max cell width, `│` separators, header bold, alignment by `aligns`; links: `Line.spans` entry `(c0, c1, {kind := "link", name? := some url, goal := 0, part := default, line := blockIdx, col := 0})`; images → `[image: alt]` row (GUI: C3 may later replace it by an inline image; not in this package); HTML tags stripped, entities decoded; backslash escapes via `Hover.unescapeMd`.

Commands (`Commands.lean`): `mdPreview` ("Markdown: Open Preview"), `mdPreviewSide` ("Markdown: Open Preview to the Side"). Keys (`KeyMap.lean`): `{ key := .ctrl 'v', mods := sh, cmd := .mdPreview, label := "Ctrl-Shift-V", gui := true }` (shown Cmd-Shift-V); chord `{ key := .char 'v', cmd := .mdPreviewSide, label := "Ctrl-K V" }` in `chords`. Menu: View > "Markdown: Open Preview", "Open Preview to the Side". Context menus: `ContextMenu.forText` gets a `markdown : Bool` flag adding "Open Preview" / "Open Preview to the Side"; `ContextMenu.forTab` likewise (callers in `RunMenu.lean:63,92`).

New file `/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/RunMarkdown.lean`:
```lean
def State.previewPath (src : System.FilePath) : System.FilePath := ⟨s!"{src} ▸ preview"⟩
def State.openPreview (s : State) (side : Bool) : State × Array Cmd
  -- active tab must be lang = .markdown (else message); refresh-or-push a tab {kind := .markdown src, previewOf := some src,
  -- readOnly := true, gitHunks := some #[], displayName := "Preview: README.md"}; side: C4's `openInOtherGroup`, else a second tab
def State.refreshPreviews (s : State) (cmds : Array Cmd) : State       -- update hook: for every .markdown tab whose source tab's
  -- editGen ≠ md.srcGen: set dueAt := nowMs + 300 on the edit, re-render on the tick when due (or at once when the preview tab
  -- was just opened / resized / collapsed changed); buf := Buffer.ofLines (plain rows) so Up/Down/PgDn/wheel/Ln work
def State.mdToolbar : Array (String × Command)   -- row 0: `[Edit source] [Open to the side]`  (+ "Preview: name" title)
def State.mdKey (s) (k : Key) : Option (State × Array Cmd)        -- Esc closes; Enter: toggle heading / follow link on the cursor row
def State.mdMouse (s) (m : Mouse) : Option (State × Array Cmd)    -- toolbar buttons; press on a heading row toggles; press on a link span
  -- opens it; wheel scrolls (existing scrollPaneBy .editor on the buf); none when not a markdown tab
def State.followLink (s) (src : System.FilePath) (url : String) : State × Array Cmd
  -- http(s)/mailto → #[.openUrl url]; `#anchor` → scroll to heading; else #[.openFile (src.parent/url)]
def handle : Command → State → Option (State × Array Cmd)   -- mdPreview, mdPreviewSide, and `.save` on a preview tab → message
```
`Cmd.openUrl (url : String)` appended to `Cmd` (`State.lean:86`); `App.lean` arm: `Ideil.Rt.IO.run { cmd := "open", args := #[url] }` on macOS (`xdg-open` otherwise), through `Ideil.Rt.IO` only; part B may replace this arm with its web window.

View: `View.drawMarkdown (scr) (s) (l) (src) : Screen` (dispatched from `drawEditor` like `.themeEditor`): gutter cells blank in `th.editor`, row 0 the toolbar (buttons in `th.popupSel`-style boxes `[Edit source] [Open to the side]`, title dim), rows below from `Infoview.layoutLines s.cur.md.rows l.text.w` offset by `s.scrollLine`, the cursor row in `th.selection.bg` when focused; cursor hidden (`renderCells`, like `.themeEditor`). `decorations`: `+ RunMarkdown.decos s l` (hline under H1/H2 rows visible). Hooks: `Update.commandKey` before `KeyMap.lookup`: `s.mdKey k` (next to `themeEditorKey`); `Update.updateCore` mouse: `s.mdMouse m` next to `themeEditorMouse`; `Update.update`: `s'.refreshPreviews cmds` after `RunChrome.kick`. `IdeilGui/Loop.shapeAt`: hand over toolbar buttons, heading rows, link spans (`RunMarkdown.clickable`).

Closing the source tab keeps the preview (last render; toolbar "Edit source" reopens the file via `.openFile`). Scroll sync: not built (state in the decision file; the preview's cursor row is a plain row).

Hover upgrade (`Ideil/UI/Hover.lean`, `View.drawHover` `View.lean:697`): `HoverState.doc : String := ""` appended; `Hover.layoutLines` doc part becomes `Markdown.renderPlain (unescapeMd h.doc) w` (same `maxRows`, `…` rule unchanged); `drawHover` draws rows `≥ sigRows` from `Infoview.layoutLines (Markdown.render h.doc (rc.w - 2) th) (rc.w - 2)` (code spans in `mdCode`, bold, bullets), falling back to the plain row when the rich row count differs.

### Steps
1. `Markdown.lean` parser + renderer + `renderPlain`, fixture dumps, unit tests (pure, independent of the UI).
2. `Toggle.mdHeading`, `layoutLines` refactor (no behaviour change: `buildAll` golden tests must pass).
3. `MarkdownState`, `DocKind.markdown`, `EditorDoc` fields, `RunMarkdown.openPreview/refreshPreviews`, draw function, Esc, keys, commands, menus, context menu items, toolbar, mouse, `Cmd.openUrl`.
4. Hover upgrade.
5. Scenario 80, GUI script, decision file. "To the side" lands as "second tab" until C4 merges, then one line switches it to `openInOtherGroup`.

### Tests
- Unit: `tests/fixtures/md/{basic,lists,code,table,links}.md` with `*.expected.txt` text dumps compared to `renderPlain` at width 60 (also width 30 for wrapping); `render` segs: heading in `mdHeading` bold, backtick span in `mdCode`, `**x**` bold, `*x*` italic + `mdEmph.fg`, link span `kind = "link"` with url; fenced `lean` block: `theorem` cell in `token .keyword`; entity `&amp;` → `&`; HTML `<br>` stripped; folding: `collapsed := #[0]` hides the H1's body up to the next H1 and the row shows `▸`; `headingToggles` indices; preview tab flow: open on `a.md` → tab `Preview: a.md`, read-only, `buf.lines == renderPlain`; typing in the source then `.tick (now+300)` re-renders; Enter on a heading row toggles; Enter on a link row with `[x](b.md)` emits `.openFile <dir>/b.md`; `http` → `.openUrl`; Esc closes; `mdPreview` on a `.lean` tab → message; hover: `layoutLines { signature := "f : Nat", doc := "Use `foo` **now**" }` rows contain `foo` without backticks and `now` without stars; `drawHover` cell of `foo` has `mdCode.fg`.
- Stub: GUI state with a preview tab → `deco hline <row> … bottom` under the H1 row; toolbar click on `[Edit source]` switches tabs (`title a.md — IDEIL`).
- Pty `tests/scenarios/80_markdown_preview.txt`: `write $TMP/doc.md "# Title\n\nsome *text* and `code`\n"`, open 100x30, `type <F1>Markdown: Open Preview<Enter>`, `expect_row 1 Preview: doc\.md`, `expect ▾ Title`, `expect_cell_re 3 code fg=...`, `expect_cell_re 3 text italics=True`, `key C-PgUp`, `type <C-End><Enter>## Second<Enter>`, `key C-PgDn`, `expect ▾ Second`, `key Down Down` to the heading row, `key Enter`, `expect ▸ Second`, `key Esc`, `expect_not Preview:`.
- GUI script `tests/gui/markdown.txt` (mouse-only): right-click in the text → click "Open Preview"; click a heading row (folds); click `[Edit source]`; right-click the tab → "Open Preview to the Side"; shot. Acceptance line: every feature in this package is exercised by a mouse-only GUI script in `tests/gui/*.txt`.
- Real-input QA: Rokicki `README.md` and a blueprint chapter; Cmd-Shift-V; links open files; `http` link opens the browser.

### Acceptance
Preview tab renders the fixture set as dumped; live update within 300 ms of an edit; folding and links by keyboard and mouse; hover docstrings show code spans without backticks; Esc closes; `deco hline` in the stub.

### Risks / fallbacks
- Width-dependent re-render on resize: `refreshPreviews` compares `md.width` with `(layout s).text.w` each tick (cheap). Fallback: render at the width on open only.
- `Toggle.mdHeading` in a closed inductive used by `collapsed`: any exhaustive `match` on `Toggle` without `_` must get an arm (grep `| .restart` sites: `Infoview.lean`, `RunChrome.lean`).
- Verso blueprint chapters are `.lean` files, not Markdown: out of scope; stated in the decision file.

## C3. Image viewer (M; independent; GUI + TUI fallback)

### Interface contract

New file `/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Image.lean` (pure):
```lean
structure ImageInfo where w h : Nat; format : String; bytes : Nat   -- "PNG" "GIF" "BMP" "JPEG"
deriving Repr, BEq, Inhabited
def Image.isImagePath (p : System.FilePath) : Bool       -- .png .jpg .jpeg .gif .bmp (lowercased)
def Image.probe? (b : ByteArray) : Option (Nat × Nat × String)
  -- PNG: 8-byte signature, IHDR w/h big-endian at 16/20; GIF: "GIF8", w/h little-endian at 6/8; BMP: "BM", int32 at 18/22 (abs h);
  -- JPEG: FF D8, walk segments FF xx len, SOF0/1/2/3/5/6/7/9/A/B/D/E/F (C0..CF except C4 C8 CC): h at +5, w at +7 big-endian
def Image.probeBytes : Nat := 131072                      -- enough for an EXIF APP1 before SOF
structure ImageView where
  scalePct : Nat := 0                                     -- 0 = fit; else percent of 1:1
  offX offY : Int := 0                                    -- reserved for panning (not built)
deriving Repr, BEq, Inhabited
def ImageInfo.sizeText (i : ImageInfo) : String           -- `640×480 PNG 12 KB`
def Image.fitRect (area : Rect) (cellW cellH : Nat := 1) ... -- NOT needed: fit is computed in C (see below)
```
`Ideil/UI/Diff.lean:35`: `DocKind` gains `| image (info : ImageInfo)` (needs `ImageInfo` defined before `DocKind`: put `ImageInfo`/`ImageView` in `Ideil/UI/Image.lean` imported by `Diff.lean`). `State.lean` (append to `EditorDoc`): `img : ImageView := {}`.

`Ideil/Term/Screen.lean`: 
```lean
/-- GUI-only: a texture drawn over the cell canvas inside the given cell rectangle (round 4, C3). -/
structure ImageDraw where path : String; x y w h : Nat; scalePct : Nat := 0   -- 0 = fit, aspect kept, centred
deriving Repr, BEq, Inhabited
-- Screen: images : Array ImageDraw := #[]   (diff/Ansi ignore it)
```
`IdeilGui/Backend.lean`: `imageClear : IO Unit := pure ()`, `drawImage : ImageDraw → IO Unit := fun _ => pure ()`. `IdeilGui/Render.lean`: `Op.imageClear | Op.image (d : ImageDraw)`, emitted like decos (resend on `prev.images != scr.images` or repaint; lone clear on a lost canvas when images became empty). `IdeilGui/Stub.lean`: logs `image clear` and `image <path> <x> <y> <w> <h> s<scale>`. `IdeilGui/Raylib.lean`:
```lean
@[extern "ideil_gui_image_clear"] opaque rlImageClear : IO Unit
@[extern "ideil_gui_image"] opaque rlImage (path : @& String) (x y w h scale : UInt32) : IO Unit
```
backend `imageClear := rlImageClear`, `drawImage d := rlImage d.path … d.scalePct.toUInt32`.

C additions:
- New `c/ideil_gui_image.c`, **≈ 58 lines** (ledger limit 100; target ≤ 60): texture cache of 8 entries `{char path[1024]; Texture2D tex; int ok; unsigned used;}` loaded on first use inside the replay (main thread) with `LoadTexture` + `SetTextureFilter(TEXTURE_FILTER_BILINEAR)`, LRU eviction with `UnloadTexture`; per-frame list `g_images[64]` of `{char path[1024]; uint16_t x,y,w,h,scale;}`; `LEAN_EXPORT ideil_gui_image_clear(w)`, `LEAN_EXPORT ideil_gui_image(path,x,y,w,h,scale,w)` (both via `MAIN`), `void ideil_gui_replay_images(float k)`: for each entry compute the area in points (`x*cw*k …`), the drawn size (`scale == 0`: fit with aspect kept, else `tex.w * scale/100 * k / dpi`), centred, `BeginScissorMode` on the area, `DrawTexturePro`, `EndScissorMode`; `ideil_gui_images_unload()` called from `ideil_gui_close`. Ledger row (docs/PURITY.md GUI table):
  `| c/ideil_gui_image.c | 58 (47) | ideil_gui_image_clear, ideil_gui_image (per-frame list of ≤ 64 cell rects, via MAIN), ideil_gui_replay_images (called inside ideil_gui_end's MAIN after the decorations: LoadTexture on first use into an 8-entry LRU cache, UnloadTexture on eviction, fit-or-scale with the aspect kept, centred, scissored to the rect, DrawTexturePro), ideil_gui_images_unload (round 4 C3) | LoadTexture/DrawTexturePro take and return Texture2D/Rectangle/Vector2 by value and must run on the main thread inside the same frame as the canvas blit; which image goes where (cells) and the header-parsed dimensions are Lean (Ideil.UI.Image, View.images) | a Lean struct-by-value FFI |`
- `c/ideil_gui.c`: +1 line in `ideil_gui_end` after `ideil_gui_replay_decos(k);`: `ideil_gui_replay_images(k);  /* round 4 C3: image tabs (c/ideil_gui_image.c) */` and +1 call `ideil_gui_images_unload();` in `ideil_gui_close` → **94 lines** (was 92). Ledger: update the `c/ideil_gui.c` row's line count and add "C3: `_end` replays the images after the decorations, `_close` unloads them".
- `c/ideil_gui.h`: +2 declarations (`void ideil_gui_replay_images(float k); void ideil_gui_images_unload(void);`) → **39 lines**; ledger row count updated.
- `lakefile.lean`: `target ideil_gui_image_o` (same flags as `ideil_gui_win_o`) + add to `moreLinkObjs`.

Opening: `App.lean` `.openFile` arm (`App.lean:361`) and `initialState` (`:636`): before `Document.load`, `if Image.isImagePath path then` read `Ideil.Rt.IO.withFd (openRead path) (readSome · Image.probeBytes)` + `stat` size → `st.openImageDoc path info?` (new pure `State.openImageDoc (s) (path) (info? : Option ImageInfo) (bytes : Nat) : State × Array Cmd` in `/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/RunImage.lean`: `kind := .image info`, `readOnly := true`, `gitHunks := some #[]`, `buf := Buffer.ofLines #[""]`, `lang := .text`, message `name 640×480 PNG 12 KB`; unknown header → message `Not opened: name is not a readable image`). `.svg` (UTF-8 text) opens as a text tab with the message `SVG preview is not supported`; `.pdf` stays refused by `isBinaryLoad`. `FileTree.hiddenSuffixes` (`FileTree.lean:70`): drop `.png .jpg .jpeg .gif` (keep `.icns`); images drawn dim (unknown-type rule from C1 stays).

View: `View.drawImage (scr) (s) (l) (info) : Screen`: gutter blank; row 0 toolbar `[Fit] [1:1] [+] [−]` + `fit`/`150%` indicator; last row status `name 640×480 PNG 12 KB`; GUI: rows between filled with `th.editor` bg (the texture is drawn over them); TUI: a centred `┌──┐` box with `[image 640×480 PNG]`. `View.images (s) (l) : Array ImageDraw` (GUI only, text area rows 1..h-2, `scalePct := s.cur.img.scalePct`) set in `render` next to `decos`. Cursor hidden. Pointer `.default` over the image area, hand over buttons (`shapeAt`).

Zoom: `RunImage.handle`: `zoomIn/zoomOut/zoomReset` on an image tab (scale steps 25 50 75 100 150 200 300 400; reset = fit), new `imageFit | imageActual` commands ("Image: Fit to Window", "Image: Actual Size"). `IdeilGui/Loop.zoomEvents` (`Loop.lean:~150`): skip the font-zoom interception when `sh.st.cur.kind matches .image _` (one condition), so Cmd-=/− reach the reducer. TUI keys on an image tab (`RunImage.key` hook in `Update.commandKey` next to `themeEditorKey`): `+`/`=` in, `-` out, `1` actual, `f` fit, Esc closes. Mouse (`RunImage.mouse` hook next to `themeEditorMouse`): toolbar buttons; wheel over the image zooms (steps above); Ctrl-wheel reserved.

### Steps
1. `Image.lean` + fixtures (`scripts/gen-img-fixtures.py`, stdlib only, writes `tests/fixtures/img/{a.png,a.gif,a.bmp,a.jpg}` 2×3 px; the bytes are committed) + unit tests.
2. `Screen.images`, `Op`, `Render`, `Stub`, `Backend` defaults, stub test for resend-on-change (mirror the `deco` tests in `LeanTests/GuiFeatures.lean:213-220`).
3. `DocKind.image`, `openImageDoc`, App.lean routing, tree suffixes, draw function, toolbar, keys, wheel, commands, `zoomEvents` exception.
4. C file + externs + lakefile + ledger rows; `purity-check.sh` passes.
5. GUI script + gui-smoke second run; real-input QA; decision file.

### Tests
- Unit: `probe?` on the four fixtures → `(2, 3, "PNG"/"GIF"/"BMP"/"JPEG")`; truncated/garbage bytes → `none`; JPEG with a 4 KB APP1 before SOF (fixture `b.jpg`) parses; `sizeText`; `openImageDoc` → read-only tab, title, status line; `zoomIn` from fit → 125%? (first step above fit is `100`): pin the step table; Esc closes; `View.images` rect = text area minus toolbar and status rows; TUI render contains `[image 2×3 PNG]`.
- Stub: `initialState #[a.png]` with `isGui := true` → log has `image …/a.png 6 1 <w> <h> s0`; a second frame without change has no `image` line; `zoomIn` → `s100`; `cursor-shape pointing-hand` over `[Fit]`.
- Pty `tests/scenarios/79_image_tab.txt`: open `$FIXTURES/img/a.png` 80x24 → `expect \[image 2×3 PNG\]`, `expect_row -1 a\.png.*\[read-only\]`, `key Esc` closes; `open $ROOT/mac/IDEIL.icns`-style check not needed; open an `.svg` fixture → `expect SVG preview is not supported`.
- GUI script `tests/gui/image.txt` run by `scripts/gui-smoke.sh` (second invocation on `tests/fixtures/img/a.png` copied by gui-drive): click the tree row of `a.png`, click `[1:1]`, click `[+]` twice, `mouse wheel` over the image, click `[Fit]`, shot. Acceptance line: every feature in this package is exercised by a mouse-only GUI script in `tests/gui/*.txt`.
- Real-input QA (`scripts/mac-drive.sh`): open a blueprint PNG from the tree in the app, Cmd-=/−, wheel, toolbar; window capture shows the picture fit and centred.

### Acceptance
Images open from the tree and the command line in both shells; GUI shows the texture fit-to-area, zoomable by keys, wheel and buttons; TUI shows the box and status line; SVG message; `purity-check.sh` PASS with the new rows; `c/ideil_gui.c` ≤ 99 lines.

### Risks / fallbacks
- JPEG decoding by raylib (`SUPPORT_FILEFORMAT_JPG`) is uncertain in Homebrew's build: the Lean side still shows the status line; C draws nothing when `ok == 0`. Fallback message: toolbar shows `(cannot decode)` if a future `ideil_gui_image_ok` extern is added (not planned).
- Texture memory: cache of 8; a 4K PNG is ~50 MB; acceptable.
- The canvas diff never touches the image: the image is replayed every frame like decos, so no flicker.

## C4. Split editor, both shells (L; needed by C2's "to the side")

### State design (least blast radius) and what it breaks

`State.lean` (append to `State`):
```lean
/-- Round 4 C4: the editor group that is not focused (its tabs and active index). `docs`/`active` are
always the focused group's; `focusGroup` swaps. -/
other? : Option EditorGroup := none
/-- 0: the focused group is on the left, 1: on the right. -/
activeGroup : Nat := 0
/-- A tab being dragged to the other group: its index and the cell it is over (`Drag.tab`). -/
```
`structure EditorGroup where docs : Array EditorDoc; active : Nat deriving Inhabited` (declared before `State`). `Drag` gains `| splitBorder | tab (i : Nat)`. `LayoutPrefs.splitWidth : Nat := 0` (0 = half), `UIConfig.splitWidth : Nat := 0` (`Config.lean` + `toLines/ofLines`).

Accessors (State.lean, `Documents` section): `def allDocs (s) : Array EditorDoc`, `def swapped (s) : State` (the other group active, same everything else; identity when `other? = none`), `def isSplit (s) : Bool`, `def focusGroup (s) (g : Nat) : State × Array Cmd` (swap + `.docSwitched` + `focus := .editor`), `def otherHas (s) (p : FilePath) : Option Nat`.

`Layout` (`Layout.lean`): `LayoutPrefs.split : Bool := false` is *not* a pref: `Layout.compute` gets a new argument `split : Option (Nat × Bool)` (right group width incl. its border column, active-is-right); new rects `gutter2 text2 tabBar2 breadcrumbs2 splitBorder : Rect := {}` and `Region.gutter2 | text2 | tabBar2 | breadcrumbs2 | splitBorder`; the focused group's rects are `gutter/text/tabBar/breadcrumbs` whichever side it is on, so every existing handler keeps working; split dropped (rects empty) when `ew < 80` (the editor width without sidebar/infoview), `splitMinCols := 80`. `Layout.hit`: new regions; `wideBorder?` covers the split border ±1 in the GUI. `layout s` (`State.lean:~560`) passes `(s.other?.map fun _ => (splitW, s.activeGroup == 1))`.

What breaks and the fix, per site:
- Drawing: `renderCells` draws the inactive group with the real functions on the swapped state: `let s2 := s.swapped.inactiveLook` (no cursor line bg, selection kept, `focus := .sidebar` so nothing looks focused) and `l2 := layout s2`; `drawTabBar scr s2 l2`, `drawBreadcrumbs scr s2 l2`, `drawEditor scr s2 l2` (their `tabBar/text` rects are the other side by construction). `View.decorations` factors the tab-bar part into `tabDecos (s) (r : Rect)` and adds `tabDecos s2 l2.tabBar` + `vline` on `l.splitBorder` (thick accent while `Drag.splitBorder`); TUI: `│` cells in the border column (`View.drawSplitBorder`, per-package function).
- `prepareFrame` lexes only `s.cur`: add `let s := if s.isSplit then (s.swapped.prepareFrame).swapped else s` so the other group's visible doc has frame data.
- Iterations over `s.docs` that mean "every open tab" → `allDocs`: `anyDirty` (State.lean), `problems` (State.lean, also `isOpen`), `App.lean` `saveAll`, `checkDisk`, `.openFile` lookup (switch to the group that has it), `initialState` untouched, `RunDisk.untitledName`/`saveUntitled` duplicate check, `RunTree.openPath`, `Reduce.openDoc` (if open in the other group → `focusGroup` + switch), `RunDiff.compareDiff`/comparator lookups, `RunSearch` replace-in-open-docs, `View.drawSidebar` dirty list, `ThemeEditor.openThemeEditor` and `RunDiff.openDiffDoc`/`RunMarkdown.openPreview` refresh-by-path (search both groups). `RunMenu.closeOtherTabs` stays per group (documented).
- `closeTabNow` (`Reduce.lean:170`): when the group has one tab and `other?.isSome` → join (the other group becomes the only one, `activeGroup := 0`, `.docSwitched`). `closeTab`/confirm unchanged.
- Same file in both groups: **forbidden** (open focuses the group that has it). Justification: one `Buffer`/`Undo`/`Document` per file keeps dirty state, mtime policy, diagnostics and the engine's text consistent; a shared buffer would need a document-id indirection in every `modifyDoc` site (51 uses) and the engine bridge keys its state by path. A Markdown preview (pseudo path) of a file edited in the other group is the intended "same content twice" case.
- Engine: follows `s.cur`; `focusGroup` emits `.docSwitched`, nothing else changes in `EngineBridge.lean`.
- Infoview: tied to `s.cur` → follows the focused group automatically. Infoview `autoShown` per doc unchanged.
- Mouse: new hook in `Update.updateCore` right after the context-menu branch: `RunSplit.mouse s m`: a left press (or wheel) in `.text2/.gutter2/.tabBar2/.breadcrumbs2` → `focusGroup other` then re-dispatch the same event through `updateCore` (after the swap the hit is `.text/.gutter/…`; recursion depth 1 by construction); press on `.splitBorder` → `drag := some .splitBorder`; drag motion with `.splitBorder` → `prefs.splitWidth := …` clamped to `[30, ew - 30]`; double click resets to half (U9 rule); release ends. Tab drag-and-drop (required): press on a tab label already switches tabs (`mouseIn`), additionally sets `drag := some (.tab i)`; motion over the other group's `text2/tabBar2` shows the message `Move <name> to the other group (release)` and a thick accent `hline` on `tabBar2` (GUI) / `borderActive` tab label (TUI); release over the other group → `moveTabToOther i` (if not split: release over the right half of the text area → `splitEditor` then move, VS Code-style); release elsewhere → nothing. `Drag.select` must not start on a tab press (it starts only on `.text` presses today: unchanged).
- Focus cycle: `cycleFocus` (`Reduce.lean:240`) builds `visiblePanes` as `Array (Focus × Bool)` where `(.editor, true)` is the other group; selecting it calls `focusGroup`. F6 order: editor → other editor → sidebar → infoview → panel.
- `modKey` Alt-1..9 switch tabs of the focused group (unchanged). `tabAt`, `tabBarItems`, `title`, `statusPlain [i/n]` = focused group (unchanged; status shows ` ⫿2` group marker? no: keep text, add `[G2]` only when split: `tabs := … ++ if isSplit then s!" G{activeGroup+1}" else ""`).
- `IDEIL_CHROME` unaffected: `breadcrumbs2` exists only when `chrome.breadcrumbs`.
- Minimum: split refused with `Split needs at least 80 editor columns (now N)`; an existing split hides when the window shrinks below it (other group kept, drawn again when wide) — `resize` adjusts the message like the sidebar's (`State.resize`).

### Interface contract (new file `/Users/eric/Documents/GitHub/IDEIL/Ideil/UI/RunSplit.lean`)
```lean
def State.splitEditor (s) : State × Array Cmd        -- Ctrl-\ : other? := some { docs := #[copy of cur? NO: an empty untitled], active := 0 }
```
Decision for the new group's content (VS Code copies the active tab; we forbid duplicates): the right group opens with the **same file moved**? No: it opens with an untitled empty tab and focus moves there, message `Open a file in this group (Ctrl-P) or drag a tab here`; "Open to the Side" (tab menu, Markdown preview) opens *that* document there instead.
```lean
def State.joinEditors (s) : State × Array Cmd        -- other group's tabs appended after the focused group's (duplicates impossible), other? := none
def State.focusGroup (s) (g : Nat) : State × Array Cmd
def State.focusOtherGroup (s) : State × Array Cmd
def State.moveTabToOther (s) (i : Nat) : State × Array Cmd   -- creates the split when needed; the moved tab becomes active in the other group; a group left empty joins
def State.openInOtherGroup (s) (d : EditorDoc) : State × Array Cmd   -- used by C2 "to the side" and tab menu "Open to the Side"
def State.splitMouse (s) (m : Mouse) : Option (State × Array Cmd)
def State.splitKey? -- none: everything goes through commands
def handle : Command → State → Option (State × Array Cmd)   -- splitEditor joinEditors focusGroup1 focusGroup2 focusOtherGroup moveTabToOther openToSide
```
Commands (`Commands.lean`): `splitEditor` ("View: Split Editor Right"), `joinEditors` ("View: Join Editors"), `focusGroup1`/`focusGroup2` ("View: Focus First/Second Editor Group"), `focusOtherGroup`, `moveTabToOther` ("View: Move Tab to Other Group"), `openToSide` ("Open to the Side", tab context menu). Keys: GUI `{ key := .ctrl '\\', cmd := .splitEditor, label := "Ctrl-\\" }` (works in the TUI too: byte 0x1c), `{ key := .char '1', mods := ct, cmd := .focusGroup1, label := "Ctrl-1", gui := true }`, same for `2`; chords for the TUI: `Ctrl-K 1`, `Ctrl-K 2`, `Ctrl-K J` (join), `Ctrl-K O` (other group). Menu (`IdeilGui/Menu.lean` View): "Split Editor Right", "Join Editors", "Focus Other Editor Group". Context menu: `ContextMenu.forTab` + "Open to the Side", "Move to Other Group"; `RunMenu` arms. `IDEIL_CONFIG`: `splitWidth` persisted via `uiConfig`/`withConfig`.

`shapeAt`: `.splitBorder` → `.resizeEW`, `.text2` → `.ibeam`, `.tabBar2` → hand.

### Steps
1. `EditorGroup`, `other?/activeGroup`, accessors, `swapped`, `allDocs` substitutions (unit: no behaviour change without a split).
2. `Layout.compute` split argument, rects, regions, `hit`, invariants test.
3. `RunSplit` operations + commands + keys + menus + context menu items; `closeTabNow` join; focus cycle.
4. Drawing: swapped-state draw, split border (TUI `│`, GUI `vline`), tab decos per group, `prepareFrame` for both.
5. Mouse: other-group focus + re-dispatch, border drag, tab drag-and-drop, config persistence.
6. Wire C2's `mdPreviewSide` → `openInOtherGroup`. Tests, scenario 81, GUI script, decision file `docs/decisions/WP4-C4-split.md`.

### Tests
- Unit (`SplitT`): split → `isSplit`, focused group is the right one with an untitled tab; `focusGroup 0` swaps back and `cur` is the original; `layout`: `text` and `text2` disjoint, `gutter.w + text.w + splitBorder.w + gutter2.w + text2.w == cols - sidebar.w - infoview.w`, `tabBar/tabBar2` on row 0 of each side, border column `│` in the TUI render; `openPath` of a file open in the other group focuses that group (no duplicate); `moveTabToOther` then `closeTabNow` of the last tab joins; `joinEditors` concatenates; F6 sequence with a split visits both groups; below 80 columns `splitEditor` says so; `resize 60 24` on a split hides `text2` and `resize 120 30` shows it again; `anyDirty`/`problems`/`saveAll` see both groups (a dirty doc in the inactive group blocks quit); `uiConfig.splitWidth` round trip; tab drag: press tab 0, drag to `text2`, release → tab moved; `mdPreviewSide` opens the preview in the other group.
- Stub: GUI split state → `deco vline <border col> <row> <h> left …` plus two tab boxes; drag on the border → `thick`; `cursor-shape resize-ew` over the border.
- Pty `tests/scenarios/81_split_editor.txt` (120x30; harness: add `"<C-Backslash>": "\x1c"` to `KEYS`): open `a.lean b.lean`, `key C-Backslash` → `expect_cell 2 <border col> data=│`, `expect Open a file in this group`, `type <C-p>b.lean<Enter>` (moves? no: b is open in group 1 → focuses group 1; so instead `write $TMP/c.lean` and open it) → right group shows `c.lean`, status `[1/1] G2`; `key C-k 1` → status `a.lean [1/2] G1`; `key C-k 2`; `key C-w` closes c → join, `expect_not │` at the border column; `key C-k j` no split → message.
- GUI script `tests/gui/split.txt` (mouse-only): right-click tab `b.lean` → click "Open to the Side"; click inside the left group (focus follows); press on the split border, drag 10 cells, release; press tab `a.lean`, drag into the right group, release (moves); click the right group's `×` on the last tab (join); shot after each. Acceptance line: every feature in this package is exercised by a mouse-only GUI script in `tests/gui/*.txt`.
- Real-input QA (`mac-drive.sh`): View > Split Editor Right; drag the border with the resize pointer; drag a tab across; Cmd-1/Cmd-2; infoview follows the focused group; Markdown "Open Preview to the Side".

### Acceptance
Two groups side by side in both shells with per-group tab strips and breadcrumbs; the infoview and engine follow the focused group; same file never open twice; closing a group's last tab joins; border draggable and persisted; tab drag-and-drop between groups; 40x12 unaffected; all existing pty scenarios unchanged (no split by default).

### Risks / fallbacks
- Re-dispatching a mouse event after `focusGroup` must not loop: the second dispatch sees `.text`, never `.text2`; guard with a `depth` parameter anyway.
- `drawEditorRow` is `private` in `View.lean`; drawing via `drawEditor scr s2 l2` avoids exposing it.
- Hidden cost: `layout s` is recomputed in many handlers; the swapped layout adds one more per frame only in `renderCells`.
- Fallback if the swapped-state drawing shows artefacts (e.g. hover/completion popups of the inactive group): `inactiveLook` clears `hover?`, `completion?`, `find?` focus and `drag`.

## Dependencies, sizing, order

| Package | Size | Needs | Slot suggestion |
|---|---|---|---|
| C0 quick pick mouse | S | — | with C1 |
| C1 languages | M | C0 | A first |
| C3 image viewer | M (C ≈ 58 + 3 lines) | — | B first (parallel to C1) |
| C2 Markdown preview | M-L | C1 (`Lang.markdown`, `MarkdownLex.inlines`) | A after C1; "to the side" = second tab until C4 |
| C4 split editor | L | — for the core; C2 for `mdPreviewSide` wiring | B after C3 |
| Part B web window | — | reuses `Markdown.render`, replaces the `Cmd.openUrl` arm | later |

New scenarios: 78 (C1), 79 (C3), 80 (C2), 81 (C4). New GUI scripts: `tests/gui/lang_status.txt`, `markdown.txt`, `image.txt`, `split.txt` (all mouse-only), `image.txt` also run by `scripts/gui-smoke.sh`. Harness additions: `<C-Backslash>`. Decision files: `docs/decisions/WP4-C1-languages.md`, `WP4-C2-markdown.md`, `WP4-C3-image.md`, `WP4-C4-split.md`. Ledger: the three rows/updates listed in C3 (`c/ideil_gui_image.c` 58, `c/ideil_gui.c` 94, `c/ideil_gui.h` 39). UI core stays free of `Lean.*` and of `IO.FS`/`IO.Process` (image probing and `open <url>` go through `Ideil.Rt.IO` in `App.lean`).

### Critical Files for Implementation
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/State.lean (EditorDoc/State append-only fields: `lang`, `previewOf`, `md`, `img`, `other?`, `activeGroup`; `prepareFrame`; `abbrevOn`; `allDocs`/`swapped`)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Layout.lean (split rects/regions/hit; `compute` split argument)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/View.lean (`drawMarkdown`, `drawImage`, split drawing via the swapped state, `decorations`/`images`)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/Highlight.lean (`HighlightCache.lex : Scan.Cache`, `lang`, `startOfLean`)
- /Users/eric/Documents/GitHub/IDEIL/Ideil/UI/EngineBridge.lean (`noEngineFor`, `pollNoEngine` labels)
- /Users/eric/Documents/GitHub/IDEIL/c/ideil_gui.c and /Users/eric/Documents/GitHub/IDEIL/c/ideil_gui_image.c (one replay call line; the new ≤ 60-line texture shim)