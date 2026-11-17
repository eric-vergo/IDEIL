/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.Markdown
import Ideil.UI.MathView
import Ideil.UI.RunSplit
import Ideil.Core.Url

/-!
# Markdown preview tabs: open, live refresh, keys and mouse

* `openPreview side` (`Markdown: Open Preview`, Ctrl-Shift-V / Cmd-Shift-V; `… to the Side`,
  Ctrl-K V) opens (or refreshes and focuses) a read-only tab of kind `DocKind.markdown src` for
  the active Markdown tab: path `<src> ▸ preview`, name `Preview: README.md`, no engine, no git
  marks. `side`: in the other editor group (`openInOtherGroup`), or a tab in this group when the
  window is too narrow for a split.
* `refreshPreviews` (an `update` hook after `RunChrome.kick`): a preview whose source tab's
  `editGen` moved re-renders `debounceMs` after the edit (on the tick that passes `md.dueAt`), at
  once when opened, and when the text area's width changed (resize, sidebar, tab switch). The
  rows' text is the tab's buffer, so Up/Down/PgDn/Home/End, the wheel and `Ln` work as usual.
* Row 0 of the editor area is the toolbar `Preview: name  [Edit source] [Open to the side]`
  (`buttons`); the rows below are `Infoview.layoutLines md.rows width` from `scrollLine`.
* Keys (`mdKey`): Esc closes the tab; Enter on a heading row folds / unfolds it, on a row with a
  link follows the first link (`followLink`: `http(s)`/`mailto` → `Cmd.openUrl`, `#anchor` →
  scroll to the heading, else `.openFile` relative to the source's directory). Mouse (`mdMouse`):
  the toolbar buttons, a left press on a heading row folds it, on a link opens it; the wheel is
  the editor's. Closing the source keeps the preview (its last text); `[Edit source]` reopens it.

## References

* `docs/design/workspace-and-files.md`: the preview's design.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunMarkdown

/-- The pseudo path of the preview of `src`. -/
def previewPath (src : System.FilePath) : System.FilePath := ⟨s!"{src} ▸ preview"⟩

/-- `Preview: README.md` (tab and toolbar title). -/
def displayName (src : System.FilePath) : String := s!"Preview: {src.fileName.getD src.toString}"

/-- Re-render this long after the last edit of the source. -/
def debounceMs : Nat := 300

/-- A preview toolbar button. -/
inductive Action
  /-- `[Edit source]`: open (or focus) the source file. -/
  | editSource
  /-- `[Open to the side]`: the source in the other editor group. -/
  | openSide
deriving Repr, BEq, Inhabited

/-- The toolbar buttons after the title: (column offset from `l.text.x`, label, action). -/
def buttons (src : System.FilePath) : Array (Nat × String × Action) :=
  let x := (displayName src).length + 2
  #[(x, "[Edit source]", .editSource), (x + 14, "[Open to the side]", .openSide)]

/-- The editor area of a preview tab: gutter and text. -/
def area (l : Layout) : Rect := ⟨l.gutter.x, l.text.y, l.gutter.w + l.text.w, l.text.h⟩

/-- The toolbar button under a cell. -/
def buttonAt (l : Layout) (src : System.FilePath) (col row : Nat) : Option Action :=
  if row != l.text.y || col < l.text.x || l.text.h == 0 then none else
  ((buttons src).find? fun (bx, label, _) =>
    l.text.x + bx ≤ col && col < l.text.x + bx + label.length && bx + label.length ≤ l.text.w).map
      (·.2.2)

/-- The buffer row (wrapped preview row) on screen row `row`: the body starts below the toolbar. -/
def rowAt (s : State) (l : Layout) (row : Nat) : Option Nat :=
  -- the text area also shows the rows after it in part (`State.textRowOf`, `textRowsAfter`)
  let after := s.textRowsAfter l
  if row ≤ l.text.y || row ≥ l.text.y + l.text.h + after then none else
  let i := s.scrollLine + (row - l.text.y - 1)
  if i < s.buf.lineCount then some i else none

/-- The wrapped rows of a preview tab at `width` cells: the ones its render made (`md.built`, the
preview's per-document layout cache) when they are for these lines and this width, else laid out
now. -/
def layoutAt (d : EditorDoc) (width : Nat) : Infoview.Built :=
  if width == d.md.width && samePtr d.md.layFor d.md.rows then d.md.built
  else Infoview.layoutLines d.md.rows width

/-- The wrapped rows of a preview tab (as laid out for its `md.width`). -/
def layoutOf (d : EditorDoc) : Infoview.Built := layoutAt d d.md.width

/-- The logical line of wrapped row `i`. -/
def lineAt? (d : EditorDoc) (i : Nat) : Option Infoview.Line :=
  (layoutOf d).lines[i]?.bind (d.md.rows[·]?)

/-- The heading (block index) on row `i`. -/
def headingAt? (d : EditorDoc) (i : Nat) : Option Nat :=
  match (lineAt? d i).bind (·.toggle) with
  | some (.mdHeading k) => some k
  | _ => none

/-- The link URL at cell column `c` of row `i`; `none` for `c`: the row's first link (else its
line's). -/
def linkAt? (d : EditorDoc) (i : Nat) (c : Option Nat) : Option String :=
  let sp := (layoutOf d).spans.getD i #[]
  match c with
  | some c => (sp.find? fun (a, z, _) => a ≤ c && c < z).bind (·.2.2.name?)
  | none => match sp[0]? with
    | some (_, _, r) => r.name?
    | none => ((lineAt? d i).bind fun l => l.spans[0]?).bind (·.2.2.name?)

/-- The row of heading `k` (its first row). -/
def headingRow? (d : EditorDoc) (k : Nat) : Option Nat :=
  (layoutOf d).toggles.findIdx? (· == some (.mdHeading k))

/-- GUI: a line under the visible H1 and H2 rows of the active preview. -/
def decos (s : State) (l : Layout) : Array Deco := Id.run do
  if !s.isGui || !s.cur.kind.isMarkdown || l.tooSmall || l.text.h < 2 then return #[]
  let levels := Markdown.headingLevels s.cur.md.text
  let tg := (layoutOf s.cur).toggles
  let mut out : Array Deco := #[]
  for r in [0:l.text.h - 1] do
    match tg[s.scrollLine + r]? with
    | some (some (.mdHeading k)) =>
      if (levels.find? (·.1 == k)).any (·.2 ≤ 2) then
        out := out.push (.hline (l.text.y + 1 + r) l.text.x l.text.w .bottom s.theme.borderLine)
    | _ => pure ()
  return out

end RunMarkdown

namespace State

/-- Render preview `d` from its `md.text` at `width`: the rows, and the buffer as their text
(the cursor row and the scroll kept, clamped). -/
def mdRender (th : Theme) (d : EditorDoc) (width : Nat) (look : Option Markdown.MathLook := none)
    (mathGen : Nat := 0) : EditorDoc :=
  let rows := Markdown.render d.md.text width th d.md.collapsed look
  let built := Infoview.layoutLines rows width
  let buf := Buffer.ofLines (Infoview.rowStrings built.rows)
  -- the formulas to ask the GUI for
  let math := if look.isNone then #[] else
    (Markdown.formulas (d.md.text.splitOn "\n").toArray).map fun sp => (sp.tex, sp.display)
  { d with md := { d.md with rows, width, dueAt := none, math, mathOn := look.isSome, mathGen,
                             texWarm := false, built, layFor := rows, theme := th },
           buf := buf.setCursor ⟨min d.buf.cur.line (buf.lineCount - 1), 0⟩,
           scrollLine := min d.scrollLine (buf.lineCount - 1), anchor := none }

/-- The width preview tab `i` renders at: the text area's while it is the active tab, else the
width it was last rendered at. -/
def mdWidth (s : State) (i : Nat) : Nat :=
  let w := (layout s).text.w
  if i == s.active then w else ((s.docs[i]?.map (·.md.width)).filter (· > 0)).getD w

/-- The text of an editor tab. -/
def _root_.Ideil.UI.EditorDoc.text (d : EditorDoc) : String := "\n".intercalate d.buf.lines.toList

/-- Update hook (after `RunChrome.kick`): every preview follows its source tab (300 ms after
the last edit) and the width of the text area. -/
def refreshPreviewsGroup (s : State) : State := Id.run do
  if !s.docs.any (·.kind.isMarkdown) then return s
  let mut s := s
  for i in [0:s.docs.size] do
    let d := s.docs[i]!
    let some src := d.kind.markdownSrc? | continue
    let w := s.mdWidth i
    let mut d' := d
    let mut redo := d.md.width != w
    -- the math preview toggled, or the formulas laid out again for a preview with formulas
    redo :=
      redo || d.md.mathOn != s.mathPreview || (!d.md.math.isEmpty && d.md.mathGen != s.mathGen)
    -- a theme change: the rows' styles come from the theme
    redo := redo || (d.md.srcGen.isSome && !samePtr d.md.theme s.theme)
    -- the source tab may be in the other editor group
    if let some sd := s.allDocs.find? (fun d => !d.kind.isMarkdown && d.doc.path == src) then
      if d.md.srcGen != some sd.editGen then
        let due := d.md.dueAt.getD (s.nowMs + RunMarkdown.debounceMs)
        if d.md.srcGen.isNone || s.nowMs ≥ due then
          d' := { d' with md := { d'.md with text := sd.text, srcGen := some sd.editGen } }
          redo := true
        else d' := { d' with md := { d'.md with dueAt := some due } }
    if redo then d' := mdRender s.theme d' w s.mdLook s.mathGen
    if redo || d'.md.dueAt != d.md.dueAt then s := { s with docs := s.docs.set! i d' }
  return s

/-- `refreshPreviewsGroup` for both editor groups. -/
def refreshPreviews (s : State) : State :=
  let s := s.refreshPreviewsGroup
  if s.isSplit then s.swapped.refreshPreviewsGroup.swapped else s

/-- Open the preview of the active Markdown tab (or focus and refresh the one it has). `side`:
in the other editor group, or a tab here when the window is too narrow for a split. -/
def openPreview (s : State) (side : Bool) : State × Array Cmd :=
  if let some src := s.cur.kind.markdownSrc? then
    s.say s!"This is the preview of {src.fileName.getD src.toString}" else
  if s.cur.lang != .markdown then
    s.say "Markdown: Open Preview: the active tab is not a Markdown file" else
  let d := s.cur
  let src := d.doc.path
  let md : MarkdownView := { text := d.text, srcGen := some d.editGen }
  let newDoc : EditorDoc :=
    { doc :=
        { path := RunMarkdown.previewPath src, displayName := RunMarkdown.displayName src,
          existed := true },
      readOnly := true, kind := .markdown src, previewOf := some src, gitHunks := some #[],
      lang := .text, md }
  -- to the side = in the other editor group (moved / focused there when it exists);
  -- a window too narrow for a split gets a tab in this group
  if side && (s.isSplit || s.splitRefused?.isNone) then
    let (s, c) := s.openInOtherGroup ((s.allDocs.find? (·.kind == .markdown src)).getD newDoc)
    if s.cur.kind != .markdown src then (s, c) else
    let s := s.modifyDoc fun x =>
      { x with md := { x.md with text := md.text, srcGen := md.srcGen } }
    (s.modifyDoc fun x => mdRender s.theme x (layout s).text.w s.mdLook s.mathGen, c)
  else
  let (s, c0) := s.toGroupWith (·.kind == .markdown src)  -- a preview in the other group
  match s.docs.findIdx? (·.kind == .markdown src) with
  | some i =>
    let (s, c) := s.switchTab i
    let s := s.modifyDoc fun x =>
      { x with md := { x.md with text := md.text, srcGen := md.srcGen } }
    (s.modifyDoc fun x => mdRender s.theme x (layout s).text.w s.mdLook s.mathGen, c0 ++ c)
  | none =>
    let doc := newDoc
    let s := s.modifyDoc fun x => { x with undo := x.undo.breakGroup }
    let s := { s with docs := s.docs.push doc, active := s.docs.size, focus := .editor,
                      message := RunMarkdown.displayName src }
    (s.modifyDoc fun x => mdRender s.theme x (layout s).text.w s.mdLook s.mathGen, #[.docSwitched])

/-- Fold / unfold heading `k` of the active preview; the cursor stays on its row. -/
def mdToggle (s : State) (k : Nat) : State :=
  let w := (layout s).text.w
  let s := s.modifyDoc fun d =>
    let c := d.md.collapsed
    mdRender s.theme
      { d with md :=
                 { d.md with collapsed := if c.contains k then
                               c.filter (· != k) else c.push k } } w s.mdLook s.mathGen
  match RunMarkdown.headingRow? s.cur k with
  | some r => (s.setBuf (s.buf.setCursor ⟨r, 0⟩)).ensureVisible
  | none => s

/-- Follow link `url` of the preview of `src`. -/
def followLink (s : State) (src : System.FilePath) (url : String) : State × Array Cmd :=
  let lower := url.toLower
  if lower.startsWith "http://" || lower.startsWith "https://" || lower.startsWith "mailto:" then
    (s.withMessage s!"Opening {url}", #[.openUrl url])
  else if url.startsWith "#" then
    let anchor := String.ofList (url.toList.drop 1)
    match (Markdown.anchorBlock? s.cur.md.text anchor).bind (RunMarkdown.headingRow? s.cur) with
    | some r => ((s.setBuf (s.buf.setCursor ⟨r, 0⟩)).setScroll r 0, #[])
    | none => s.say s!"No visible heading for {url}"
  else
    -- every `%HH` decoded (`%23`, `%C3%A9`); a malformed one is
    -- kept as written (a file named `100%.md`)
    let raw := (url.splitOn "#").headD url
    let path := (Ideil.Core.Url.percentDecode raw).getD raw
    if path.isEmpty then (s, #[]) else
    let p : System.FilePath := if path.startsWith "/" then path else
      match src.parent with
      | some dir => dir / path
      | none => path
    (s, #[.openFile p])

/-- Enter (or a press) on wrapped row `row` (`col?`: the cell column of a press): fold the
heading there, else follow the link there. -/
def mdActivate (s : State) (row : Nat) (col? : Option Nat) : State × Array Cmd :=
  match s.cur.kind.markdownSrc? with
  | none => (s, #[])
  | some src =>
    match RunMarkdown.headingAt? s.cur row with
    | some k => (s.mdToggle k, #[])
    | none =>
      match RunMarkdown.linkAt? s.cur row col? with
      | some u => s.followLink src u
      | none => (s, #[])

/-- Keys on a preview tab: Esc closes it, Enter folds / follows on the cursor row. -/
def mdKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if s.focus != .editor || !s.cur.kind.isMarkdown || s.overlay.isSome || s.mode != .normal then
    none else
  if m.ctrl || m.alt then none else
  match k with
  | .esc => some (s.closeTabNow s.active)
  | .enter => some (s.mdActivate s.buf.cur.line none)
  | _ => none

/-- A toolbar button: Edit source opens (or focuses) the source file; Open to the side opens
it in the other editor group. -/
def mdButton (s : State) (src : System.FilePath) : RunMarkdown.Action → State × Array Cmd
  | .editSource => (s, #[.openFile src])
  | .openSide => s.openFileInOther src

/-- The mouse on a preview tab: toolbar buttons; a left press on a body row puts the cursor
there and folds a heading / opens a link under it; the wheel and the right button are left to
the editor (scrolling, the context menu). -/
def mdMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if !s.cur.kind.isMarkdown || s.overlay.isSome || s.mode != .normal then none else
  match s.cur.kind.markdownSrc? with
  | none => none
  | some src =>
  let l := layout s
  if !(RunMarkdown.area l).contains m.col m.row then none else
  match m.kind with
  | .press =>
    if m.button != .left then none else
    let s := { s with focus := .editor }
    match RunMarkdown.buttonAt l src m.col m.row with
    | some a => some (s.mdButton src a)
    | none =>
      -- the row drawn under the point (the preview scrolls by points)
      match RunMarkdown.rowAt s l (s.textRowOf m) with
      | none => some (s, #[])
      | some i =>
        let s := s.setBuf (s.buf.setCursor ⟨i, 0⟩)
        if (RunMarkdown.headingAt? s.cur i).isSome then some (s.mdActivate i none) else
        if m.col < l.text.x then some (s, #[]) else
        match RunMarkdown.linkAt? s.cur i (some (m.col - l.text.x)) with
        | some _ => some (s.mdActivate i (some (m.col - l.text.x)))
        | none => some (s, #[])
  | .drag | .release => some (s, #[])
  | _ => none

/-- The pointer over a preview tab: `some true` (a hand) over a toolbar button, a heading row or
a link, `some false` elsewhere in its area, `none` outside or on another tab. -/
def mdPointer? (s : State) (col row : Nat) : Option Bool :=
  if !s.cur.kind.isMarkdown || s.overlay.isSome || s.mode != .normal then none else
  match s.cur.kind.markdownSrc? with
  | none => none
  | some src =>
  let l := layout s
  if !(RunMarkdown.area l).contains col row then none else
  if (RunMarkdown.buttonAt l src col row).isSome then some true else
  match RunMarkdown.rowAt s l row with
  | none => some false
  | some i => some ((RunMarkdown.headingAt? s.cur i).isSome ||
      (col ≥ l.text.x && (RunMarkdown.linkAt? s.cur i (some (col - l.text.x))).isSome))

end State

namespace RunMarkdown

/-- `Markdown: Open Preview` (`… to the Side`). -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .mdPreview, s => some (s.openPreview false)
  | .mdPreviewSide, s => some (s.openPreview true)
  | _, _ => none

end RunMarkdown

end Ideil.UI
