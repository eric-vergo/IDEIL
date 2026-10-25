import Ideil.UI.State
import Ideil.Term.Input

/-!
# Reducer

`update` is pure: it maps an event to a new state plus commands for the IO
shell (`Ideil.UI.App`). It can be tested without a terminal. `updateKey` is the
key-only core (and what the older tests drive).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

def quitPrompt : String := "Unsaved changes. Ctrl-Q again to quit, Esc to cancel"

namespace State

def readOnlyMessage : String := "Read-only file: edits are disabled"

/-- Apply an edit, recording an undo snapshot (grouped with the previous edit of the same
`kind`, `Undo.recordGrouped`) and marking the document dirty; the selection is dropped.
An edit that leaves the text unchanged (e.g. Delete at end of file) only moves the
cursor. The comparison is cheap: unchanged lines share pointers. Read-only tabs refuse. -/
def edit (s : State) (f : Buffer → Buffer) (kind : EditKind := .other) : State × Array Cmd :=
  if s.readOnly then ({ s with message := readOnlyMessage }, #[]) else
  let b := f s.buf
  if b.lines == s.buf.lines then (s.modifyDoc fun d => { d with buf := b, anchor := none }, #[]) else
  let o := s.buf.cur
  let delta : Int := Int.ofNat b.lineCount - Int.ofNat s.buf.lineCount
  let lenDelta : Int := Int.ofNat (b.getLine o.line).length - Int.ofNat (s.buf.getLine o.line).length
  let diagnostics := shiftDiags s.diagnostics o b.cur delta lenDelta
  -- line splits and joins are their own undo steps
  let kind := if delta != 0 then .other else kind
  let now := s.nowMs
  (s.modifyDoc fun d => { d with buf := b, undo := d.undo.recordGrouped d.buf b.cur kind now,
                                 doc := { d.doc with dirty := true }, diagnostics, anchor := none,
                                 hl := d.hl.invalidateFrom b.lines },  -- P3: lexer cache
   #[.docChanged])

/-- An inserting edit: replaces the selection first (one undo step). -/
def editText (s : State) (f : Buffer → Buffer) (kind : EditKind := .other) : State × Array Cmd :=
  match s.selection? with
  | some (a, c) => s.edit (fun b => f (b.deleteRange a c)) .other
  | none => s.edit f kind

/-- Backspace / Delete: deletes the selection when there is one. -/
def editDelete (s : State) (f : Buffer → Buffer) : State × Array Cmd :=
  match s.selection? with
  | some (a, c) => s.edit (·.deleteRange a c) .other
  | none => s.edit f .deleting

/-- A plain movement: drops the selection and closes the undo group. -/
def move (s : State) (f : Buffer → Buffer) : State × Array Cmd :=
  (s.modifyDoc fun d => { d with buf := f d.buf, anchor := none, undo := d.undo.breakGroup }, #[])

/-- A movement that extends the selection (`extend`) or drops it. -/
def moveSel (s : State) (extend : Bool) (f : Buffer → Buffer) : State × Array Cmd :=
  if !extend then s.move f else
  (s.modifyDoc fun d => { d with anchor := some (d.anchor.getD d.buf.cur), buf := f d.buf,
                                 undo := d.undo.breakGroup }, #[])

/-- Ctrl-C (`cut = false`) / Ctrl-X: the selection to the clipboard (platform and internal). -/
def copySel (s : State) (cut : Bool) : State × Array Cmd :=
  match s.selection? with
  | none => ({ s with message := "Nothing selected" }, #[])
  | some (a, c) =>
    let t := s.buf.textRange a c
    let s := { s with clipboard := t }
    if cut && !s.readOnly then
      let (s', cs) := s.edit (·.deleteRange a c) .other
      (s', #[Cmd.setClipboard t] ++ cs)
    else (s, #[.setClipboard t])

/-- Ctrl-A. -/
def selectAll (s : State) : State :=
  s.modifyDoc fun d =>
    let (a, b) := d.buf.selectAll
    { d with anchor := some a, buf := b, undo := d.undo.breakGroup }

/-! ## Tabs (WP2-C) -/

/-- Make tab `i` active (emits `docSwitched`; no-op for the active tab). -/
def switchTab (s : State) (i : Nat) : State × Array Cmd :=
  if i ≥ s.docs.size || i == s.active then (s, #[]) else
  let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
  ({ s with active := i, focus := .editor }, #[.docSwitched])

def nextTab (s : State) : State × Array Cmd := s.switchTab ((s.active + 1) % s.docs.size)
def prevTab (s : State) : State × Array Cmd :=
  s.switchTab ((s.active + s.docs.size - 1) % s.docs.size)

/-- Open `d` in a new tab and make it active; a document with the same path already open is
focused instead. The caller tells the engine (`Cmd.docSwitched` / `Hooks.onDocSwitched`). -/
def openDoc (s : State) (d : EditorDoc) : State :=
  let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
  match s.docs.findIdx? (·.doc.path == d.doc.path) with
  | some i => { s with active := i, focus := .editor }
  | none => { s with docs := s.docs.push d, active := s.docs.size, focus := .editor }

def closePrompt (name : String) : String :=
  s!"Unsaved changes in {name}. Ctrl-W again closes, Esc cancels"

/-- Close tab `i` without asking. The last tab is replaced by an empty untitled document. -/
def closeTabNow (s : State) (i : Nat) : State × Array Cmd :=
  if i ≥ s.docs.size then (s, #[]) else
  let docs := s.docs.extract 0 i ++ s.docs.extract (i + 1) s.docs.size
  let (docs, active) :=
    if docs.isEmpty then (#[({} : EditorDoc)], 0)
    else (docs, if i < s.active then s.active - 1 else if i == s.active then min i (docs.size - 1)
                else s.active)
  ({ s with docs, active, mode := .normal }, if i == s.active then #[.docSwitched] else #[])

/-- Ctrl-W: close tab `i`; a dirty one asks first (`Mode.confirmClose`). -/
def closeTab (s : State) (i : Nat) : State × Array Cmd :=
  match s.docs[i]? with
  | none => (s, #[])
  | some d =>
    if d.doc.dirty && !d.readOnly then
      ({ s with mode := .confirmClose i, message := closePrompt d.tabName }, #[])
    else s.closeTabNow i

/-- Normalise pasted line endings to `\n`. -/
def normalizePaste (t : String) : String :=
  (t.replace "\r\n" "\n").replace "\r" "\n"

def doUndo (s : State) : State × Array Cmd :=
  match s.undo.undo s.buf with
  | some (u, b) =>
    (s.modifyDoc fun d => { d with buf := b, undo := u, doc := { d.doc with dirty := true }, anchor := none },
     #[.docChanged])
  | none => ({ s with message := "Nothing to undo" }, #[])

def doRedo (s : State) : State × Array Cmd :=
  match s.undo.redo s.buf with
  | some (u, b) =>
    (s.modifyDoc fun d => { d with buf := b, undo := u, doc := { d.doc with dirty := true }, anchor := none },
     #[.docChanged])
  | none => ({ s with message := "Nothing to redo" }, #[])

/-- Select build entry `i` and move there when it is in the open file, otherwise name its
`file:line:col` (WP-05). -/
def jumpToBuildEntry (s : State) (i : Nat) : State × Array Cmd :=
  let b := { s.build with visible := true, sel := some i, scroll := none }
  let n := b.data.entries.size
  match b.data.entries[i]? with
  | none => ({ s with build := b }, #[])
  | some e =>
    let pos : Pos := ⟨e.line - 1, e.col⟩
    let msg := s!"build {i + 1}/{n}: {e.label}"
    let s := { s with build := b }
    let goHere (s : State) : State := (s.setBuf (s.buf.setCursor pos)).setAnchor none
    if e.file.isEmpty then
      if e.inOpenFile then (goHere { s with message := msg }, #[])
      else ({ s with message := s!"{msg} (not the open file)" }, #[])
    else
      -- WP2-C: an open tab is switched to; another file is opened in a new tab
      match s.docs.findIdx? (·.doc.path.toString == e.file) with
      | some j =>
        let (s', cs) := s.switchTab j
        (goHere { s' with message := msg }, cs)
      | none => ({ s with message := msg }, #[.openFile e.file false (some pos)])

/-- Ctrl-E / F8: select the next build error; move there when it is in the open
file, otherwise name its `file:line:col` (WP-05). -/
def nextBuildError (s : State) : State × Array Cmd :=
  let b := { s.build with visible := true }
  match b.nextEntry with
  | none =>
    let msg := if b.data.lines.isEmpty then "No build output (Ctrl-B builds)" else "No build errors"
    ({ s with build := b, message := msg }, #[])
  | some i => { s with build := b }.jumpToBuildEntry i

/-! ## Focus and pane scrolling -/

/-- Panes that can take the focus, in F6 order; hidden ones are skipped. -/
def visiblePanes (s : State) : Array Focus :=
  let l := layout s
  #[Focus.editor] ++ (if l.sidebar.w > 0 then #[Focus.sidebar] else #[]) ++
    (if l.infoview.w > 0 then #[Focus.infoview] else #[]) ++
    (if l.panel.h > 0 then #[Focus.panel] else #[])

/-- F6 (`forward`) / Shift-F6. -/
def cycleFocus (s : State) (forward : Bool) : State :=
  let ps := s.visiblePanes
  let n := ps.size
  let i := (ps.findIdx? (· == s.focus)).getD 0
  let j := if forward then (i + 1) % n else (i + n - 1) % n
  { s with focus := ps.getD j .editor }

/-- A focused pane that got hidden (Ctrl-G, Esc on the panel, a resize) gives the focus back. -/
def normalizeFocus (s : State) : State :=
  if s.visiblePanes.contains s.focus then s else { s with focus := .editor }

/-- The build panel's body rows and its first shown line. -/
private def panelView (s : State) : Nat × Nat :=
  let body := (layout s).panel.h - 1
  (body, s.build.firstLine body)

/-- Scroll pane `p` with `f cur max` giving the new first row. -/
def scrollPaneBy (s : State) (p : Focus) (f : Nat → Nat → Nat) : State :=
  match p with
  | .infoview => { s with infoScroll := f s.infoScroll s.infoMaxScroll }
  -- placeholder pane: nothing to scroll yet (P6 fills the tree)
  | .sidebar => { s with sidebar := { s.sidebar with scroll := f s.sidebar.scroll 0 } }
  | .panel =>
    let (body, cur) := s.panelView
    let n := s.build.data.lines.size
    let mx := n - min body n
    let v := f cur mx
    -- back at the tail with no selected entry: follow new output again
    { s with build := { s.build with scroll := if v ≥ mx && s.build.sel.isNone then none else some v } }
  | .editor =>
    let mx := s.buf.lineCount - 1
    s.setScrollLine (f s.scrollLine mx)

/-- Move by `d` rows (negative = up), clamped to `[0, max]`. -/
def stepBy (d : Int) (cur mx : Nat) : Nat := min mx (Int.toNat (Int.ofNat cur + d))

/-- Rows a page key scrolls in pane `p`. -/
def panePage (s : State) (p : Focus) : Nat :=
  let l := layout s
  let h := match p with
    | .infoview => l.infoview.h - 1 | .panel => l.panel.h - 1 | .sidebar => l.sidebar.h
    | .editor => l.text.h
  max 1 (h - 1)

/-- Enter in the build panel: jump to the selected entry (or the next error), back to the editor. -/
def panelEnter (s : State) : State × Array Cmd :=
  let (s', c) := match s.build.sel with
    | some i => s.jumpToBuildEntry i
    | none => s.nextBuildError
  ({ s' with focus := .editor }, c)

/-- Keys while a pane other than the editor has the focus: movement keys scroll it, Esc
returns to the editor, Enter in the build panel jumps; text-editing keys do nothing; the
other keys (Ctrl-*, F-keys) keep their editor meaning. -/
def paneKey (normalKey : State → Key → State × Array Cmd) (s : State) (k : Key) :
    State × Array Cmd :=
  let p := s.focus
  let pg : Int := Int.ofNat (s.panePage p)
  match k with
  | .esc => ({ s with focus := .editor }, #[])
  | .up => (s.scrollPaneBy p (stepBy (-1)), #[])
  | .down => (s.scrollPaneBy p (stepBy 1), #[])
  | .pageUp => (s.scrollPaneBy p (stepBy (-pg)), #[])
  | .pageDown => (s.scrollPaneBy p (stepBy pg), #[])
  | .home | .ctrlHome => (s.scrollPaneBy p (fun _ _ => 0), #[])
  | .endKey | .ctrlEnd =>
    if p == .panel then ({ s with build := { s.build with scroll := none, sel := none } }, #[])
    else (s.scrollPaneBy p (fun _ mx => mx), #[])
  | .enter => if p == .panel then s.panelEnter else (s, #[])
  | .char _ | .tab | .backspace | .delete | .paste _ | .left | .right => (s, #[])
  | _ => normalKey s k

/-! ## Overlays -/

/-- Enter in a prompt. The feature packages (palette, quick open, find, go to line, ...)
add their cases; for now every kind just closes the prompt. -/
def _root_.Ideil.UI.Prompt.accept (_k : PromptKind) (s : State) : State × Array Cmd :=
  ({ s with overlay := none }, #[])

/-- Keep the selected item inside the visible window of `rows` items. -/
def _root_.Ideil.UI.Prompt.fixScroll (p : Prompt) (rows : Nat) : Prompt :=
  let rows := max rows 1
  let sel := min p.sel (p.items.size - 1)
  let scroll := if sel < p.scroll then sel else if sel ≥ p.scroll + rows then sel + 1 - rows else p.scroll
  { p with sel, scroll }

/-- Generic text-field editing for prompts: characters, Backspace/Delete, Left/Right/Home/End
move in the input; Up/Down/PgUp/PgDn move the selection; Esc closes; Enter accepts. -/
def promptKey (s : State) (p : Prompt) (k : Key) : State × Array Cmd :=
  let page := max 1 (s.rows / 2)
  let cs := p.input.toList
  let cur := min p.cursor cs.length
  let put (p : Prompt) : State × Array Cmd :=
    ({ s with overlay := some (.prompt (p.fixScroll (s.promptItemRows p))) }, #[])
  let edit (cs' : List Char) (cur' : Nat) : State × Array Cmd :=
    put { p with input := String.ofList cs', cursor := cur', sel := 0, scroll := 0 }
  match k with
  | .esc => ({ s with overlay := none }, #[])
  | .enter => Prompt.accept p.kind s
  | .char c => edit (cs.take cur ++ [c] ++ cs.drop cur) (cur + 1)
  | .paste t =>
    let ins := t.toList.map fun c => if c == '\n' || c == '\r' || c == '\t' then ' ' else c
    edit (cs.take cur ++ ins ++ cs.drop cur) (cur + ins.length)
  | .backspace => if cur == 0 then (s, #[]) else edit (cs.take (cur - 1) ++ cs.drop cur) (cur - 1)
  | .delete => if cur ≥ cs.length then (s, #[]) else edit (cs.take cur ++ cs.drop (cur + 1)) cur
  | .left => put { p with cursor := cur - 1 }
  | .right => put { p with cursor := min (cur + 1) cs.length }
  | .home => put { p with cursor := 0 }
  | .endKey => put { p with cursor := cs.length }
  | .up => put { p with sel := p.sel - 1 }
  | .down => put { p with sel := p.sel + 1 }
  | .pageUp => put { p with sel := p.sel - page }
  | .pageDown => put { p with sel := p.sel + page }
  | _ => (s, #[])

/-- Show or hide the sidebar (bound by P6). Below 100 columns it stays hidden, with a message. -/
def toggleSidebar (s : State) : State × Array Cmd :=
  let s' := { s with prefs := { s.prefs with sidebar := !s.prefs.sidebar } }
  let message := if s'.prefs.sidebar && (layout s').sidebar.w == 0 then
    s!"Sidebar needs at least {Layout.sidebarMinCols} columns (now {s.cols})" else ""
  ({ s' with message }.normalizeFocus, #[.redraw])

/-- Keys in normal mode. -/
def normalKey (s : State) (k : Key) : State × Array Cmd :=
  let page := max s.editorRows 1
  match k with
  | .char c => s.editText (·.insertChar c) .typing
  | .enter => s.editText (·.insertNewline)
  | .tab => s.editText (·.insertInline "  ")
  | .backspace => s.editDelete (·.backspace)
  | .delete => s.editDelete (·.delete)
  | .paste t => s.editText (·.insertText (normalizePaste t))
  | .left => s.move (·.moveLeft)
  | .right => s.move (·.moveRight)
  | .up => s.move (·.moveUp)
  | .down => s.move (·.moveDown)
  | .home => s.move (·.moveHome)
  | .endKey => s.move (·.moveEnd)
  | .pageUp => s.move (·.pageUp page)
  | .pageDown => s.move (·.pageDown page)
  | .ctrlHome => s.move (·.moveDocStart)
  | .ctrlEnd => s.move (·.moveDocEnd)
  | .ctrl 's' => if s.readOnly then ({ s with message := readOnlyMessage }, #[]) else (s, #[.save])
  | .ctrl 'q' =>
    if s.anyDirty then ({ s with mode := .confirmQuit, message := quitPrompt }, #[])
    else (s, #[.quit])
  | .ctrl 'a' => (s.selectAll, #[])
  | .ctrl 'c' => s.copySel false
  | .ctrl 'x' => s.copySel true
  | .ctrl 'v' => if s.readOnly then ({ s with message := readOnlyMessage }, #[]) else (s, #[.requestPaste])
  | .ctrl 'w' => s.closeTab s.active
  | .ctrl 'z' => s.doUndo
  | .ctrl 'y' => s.doRedo
  | .ctrl 'l' => (s, #[.redraw])
  | .ctrl 'r' => ({ s with message := "Restarting engine" }, #[.restartEngine])
  | .fn 6 => (s.cycleFocus true, #[])
  | .ctrl 'g' =>
    let s' := s.setShowGoals !s.showGoals
    let message := if s'.showGoals && !s'.goalsVisible then
      s!"Goals pane needs a window at least {s'.goalsMinCols} columns wide (now {s.cols})"
      else ""
    ({ s' with message }, #[.redraw])
  | .ctrl 'h' | .fn 1 => ({ s with mode := .help }, #[])
  | .ctrl 'b' => ({ s with message := "Building (lake build)" }, #[.build])
  | .ctrl 'e' | .fn 8 => s.nextBuildError
  | .esc =>
    if s.selection?.isSome then (s.setAnchor none, #[])
    else if s.build.visible then ({ s with message := "", build := { s.build with visible := false } }, #[])
    else ({ s with message := "" }, #[])
  | _ => (s, #[])

/-- A key in normal mode: an open overlay takes it, else the focused pane. -/
def dispatchKey (s : State) (k : Key) : State × Array Cmd :=
  match s.overlay with
  | some (.prompt p) => s.promptKey p k
  | some (.popup p) =>
    match k, p.sel with
    | .esc, _ => ({ s with overlay := none }, #[])
    | .up, some i => ({ s with overlay := some (.popup { p with sel := some (i - 1) }) }, #[])
    | .down, some i =>
      ({ s with overlay := some (.popup { p with sel := some (min (i + 1) (p.lines.size - 1)) }) }, #[])
    -- any other key closes the popup and acts as usual
    | _, _ =>
      let s := { s with overlay := none }
      if s.focus == .editor then normalKey s k else paneKey normalKey s k
  | none =>
    if s.focus == .editor || k == .fn 6 then normalKey s k else paneKey normalKey s k

/-- The key reducer. Clears the transient message on every key, then dispatches on mode. -/
def updateKey (s : State) (k : Key) : State × Array Cmd :=
  -- a pending "overwrite?" only survives an immediate second Ctrl-S
  let s := if k == .ctrl 's' then s else s.setOverwriteArmed false
  let (s', cmds) := match s.mode with
    | .confirmClose i =>
      match k with
      | .ctrl 'w' => let (s, c) := s.closeTabNow i; ({ s with message := "" }, c)
      | .esc => ({ s with mode := .normal, message := "" }, #[])
      | _ => dispatchKey { s with mode := .normal, message := "" } k
    | .confirmQuit =>
      match k with
      | .ctrl 'q' => (s, #[Cmd.quit])
      | .esc => ({ s with mode := .normal, message := "" }, #[])
      | _ => dispatchKey { s with mode := .normal, message := "" } k
    | .help =>
      match k with
      | .esc | .fn 1 | .ctrl 'h' => ({ s with mode := .normal }, #[])
      | .ctrl 'q' => normalKey { s with mode := .normal } k
      | _ => (s, #[])
    | .normal => dispatchKey { s with message := "" } k
  (s'.normalizeFocus.ensureVisible, cmds)

/-! ## Mouse -/

/-- Put the cursor on the buffer cell under screen cell (col, row) of the text area. -/
def placeCursor (s : State) (col row : Nat) : State :=
  let t := (layout s).text
  let line := min (s.scrollLine + (row - t.y)) (s.buf.lineCount - 1)
  -- screen cells to a codepoint index: a click on either half of a wide glyph lands on it (WP2-D)
  let c := s.scrollCol +
    Ideil.Term.listColAtWidth ((s.buf.getLine line).toList.drop s.scrollCol) (col - t.x)
  { s.setBuf (s.buf.setCursor ⟨line, c⟩) with focus := .editor }

/-- A left press in the text: 1 click places the cursor and starts a selection drag (Shift
extends the selection instead), 2 select the word, 3 the line. Closes the undo group. -/
def pressText (s : State) (m : Mouse) (col : Nat) : State :=
  let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
  if m.mods.shift then
    let a := s.anchor.getD s.buf.cur
    (s.placeCursor col m.row).setAnchor (some a)
  else
  let s := (s.placeCursor col m.row).setAnchor none
  let p := s.buf.cur
  match m.clicks with
  | 1 => { s with drag := some .select }
  | 2 =>
    let (a, b) := s.buf.wordAt p
    (s.setBuf (s.buf.setCursor ⟨p.line, b⟩)).setAnchor (some ⟨p.line, a⟩)
  | _ =>
    let stop : Pos := if p.line + 1 < s.buf.lineCount then ⟨p.line + 1, 0⟩
      else ⟨p.line, (s.buf.getLine p.line).length⟩
    (s.setBuf (s.buf.setCursor stop)).setAnchor (some ⟨p.line, 0⟩)

/-- Wheel scroll step. -/
def wheelLines : Nat := 3

private def mouseIn (s : State) (m : Mouse) : State × Array Cmd :=
  let l := layout s
  let region := l.hit m.col m.row
  match m.kind with
  | .release => ({ s with drag := none }, #[])
  | .drag =>
    match s.drag with
    | some .sidebarBorder =>
      let w := max Layout.minSidebarWidth
        (min (m.col + 1) (s.cols - l.infoview.w - Layout.gutterCols - 20))
      ({ s with prefs := { s.prefs with sidebarWidth := w } }.ensureVisible, #[])
    | some .infoBorder =>
      let w := max Layout.minInfoWidth (min (s.cols - m.col) (s.cols - Layout.infoReserve - l.sidebar.w))
      ({ s with prefs := { s.prefs with infoWidth := w } }.ensureVisible, #[])
    | some .panelHeader =>
      ({ s with prefs := { s.prefs with panelRows := some (s.rows - 2 - m.row) } }.ensureVisible, #[])
    | some .select =>
      let a := s.anchor.getD s.buf.cur
      (((s.placeCursor (max m.col l.text.x) m.row).setAnchor (some a)).ensureVisible, #[])
    | none => (s, #[])
  | .wheelUp | .wheelDown =>
    let d : Int := if m.kind == .wheelUp then -(Int.ofNat wheelLines) else Int.ofNat wheelLines
    let pane? : Option Focus := match region with
      | some .text | some .gutter => some .editor
      | some .sidebar | some .sidebarBorder => some .sidebar
      | some .infoview | some .infoBorder => some .infoview
      | some .panel | some .panelHeader => some .panel
      | _ => none
    match pane? with
    | some p => (s.scrollPaneBy p (stepBy d), #[])
    | none => (s, #[])
  | .press =>
    if m.button != .left then (s, #[]) else
    match region with
    | some .text => (s.pressText m m.col, #[])
    | some .gutter => (s.pressText m l.text.x, #[])
    | some .tabBar =>
      match s.tabAt l.tabBar.x m.col with
      | some i => s.switchTab i
      | none => (s, #[])
    | some .sidebar => ({ s with focus := .sidebar }, #[])
    | some .sidebarBorder => ({ s with drag := some .sidebarBorder }, #[])
    | some .infoview => ({ s with focus := .infoview }, #[])
    | some .infoBorder => ({ s with drag := some .infoBorder }, #[])
    | some .panel => ({ s with focus := .panel }, #[])
    | some .panelHeader => ({ s with focus := .panel, drag := some .panelHeader }, #[])
    | _ => (s, #[])

/-- Mouse events: a left press focuses the pane under it (and places the cursor in the
text); a press on a border or the panel header starts a resize drag; the wheel scrolls the
pane under the mouse by 3 rows, whichever pane has the focus. A press outside an open popup
closes it; an open prompt ignores the mouse. Messages are left alone (WP2-A). -/
def mouseEvent (s : State) (m : Mouse) : State × Array Cmd :=
  if s.mode != .normal then (s, #[]) else
  match s.overlay with
  | some (.prompt _) => (s, #[])
  | some (.popup p) =>
    if m.kind == .press && !(s.popupRect p).contains m.col m.row then
      mouseIn { s with overlay := none } m
    else (s, #[])
  | none => mouseIn s m

/-- Keys whose modifiers mean something (WP2-C): Shift extends the selection with the
movement keys, Ctrl-Left/Right move by words (Ctrl-Shift selects), Ctrl-PgUp/PgDn and
Alt-1..9 switch tabs. `none`: the key goes the old way (modifiers dropped). -/
def modKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome then none else
  let page := max s.editorRows 1
  match k, m.ctrl, m.shift with
  | .pageUp, true, false => some s.prevTab
  | .pageDown, true, false => some s.nextTab
  | .char c, _, _ =>
    if m.alt && s.docs.size > 1 && '1' ≤ c && c ≤ '9' then
      let i := c.toNat - '1'.toNat
      some (if i < s.docs.size then s.switchTab i else ({ s with message := s!"No tab {i + 1}" }, #[]))
    else none
  | _, _, _ =>
    if s.focus != .editor then none else
    match k, m.ctrl, m.shift with
    | .left, true, sh => some (s.moveSel sh (·.wordLeft))
    | .right, true, sh => some (s.moveSel sh (·.wordRight))
    | .home, true, true => some (s.moveSel true (·.moveDocStart))
    | .endKey, true, true => some (s.moveSel true (·.moveDocEnd))
    | .left, false, true => some (s.moveSel true (·.moveLeft))
    | .right, false, true => some (s.moveSel true (·.moveRight))
    | .up, false, true => some (s.moveSel true (·.moveUp))
    | .down, false, true => some (s.moveSel true (·.moveDown))
    | .home, false, true => some (s.moveSel true (·.moveHome))
    | .endKey, false, true => some (s.moveSel true (·.moveEnd))
    | .pageUp, false, true => some (s.moveSel true (·.pageUp page))
    | .pageDown, false, true => some (s.moveSel true (·.pageDown page))
    | _, _, _ => none

/-- The event reducer without the title bookkeeping (see `update`). Keys with meaningful
modifiers go to `modKey`; the others through `updateKey` (modifiers dropped, so the terminal
behaves as before: Alt+key is Esc then the key, Shift-Tab does nothing); `.closeRequest` is
Ctrl-Q (confirm when dirty); `.resize` is `State.resize`; `.tick` only records the clock;
mouse events go to `mouseEvent` (Shift-F6 cycles the focus backwards). Focus and app
messages have no handler yet. -/
def updateCore (s : State) (e : Event) : State × Array Cmd :=
  match e with
  | .key .tab m => if m.shift then (s, #[]) else s.updateKey .tab
  | .key (.fn 6) m =>
    if m.shift && s.mode == .normal && s.overlay.isNone then
      ({ s.cycleFocus false with message := "" }.setOverwriteArmed false, #[])
    else s.updateKey (.fn 6)
  | .key k m =>
    -- the same bookkeeping as `updateKey` in normal mode: the message is cleared first
    match ({ s with message := "" }.setOverwriteArmed false).modKey k m with
    | some (s', cmds) => (s'.normalizeFocus.ensureVisible, cmds)
    | none =>
    let k' := (Event.key k m).toKey?.getD k
    if m.alt && (match k with | .char _ => true | _ => false) then
      let (s1, c1) := s.updateKey .esc
      let (s2, c2) := s1.updateKey k'
      (s2, c1 ++ c2)
    else s.updateKey k'
  | .closeRequest => s.updateKey (.ctrl 'q')
  | .resize cols rows => (s.resize cols rows, #[.redraw])
  | .tick now => ({ s with nowMs := now }, #[])
  | .mouse m => s.mouseEvent m
  | .focus _ | .app _ => (s, #[])

/-- The reducer on events (`updateCore`), plus `Cmd.setTitle` whenever the title
(`IDEIL - name*`: active tab, dirty mark) changed. -/
def update (s : State) (e : Event) : State × Array Cmd :=
  let (s', cmds) := s.updateCore e
  if s'.title != s.title then (s', cmds.push (.setTitle s'.title)) else (s', cmds)

/-- Called by the shell after a successful save. -/
def markSaved (s : State) (doc : Document) : State :=
  let n := s.buf.lineCount
  { (s.setDoc doc).setOverwriteArmed false with
    message := s!"Saved {doc.displayName} ({n} line{if n == 1 then "" else "s"})" }

def changedOnDiskMessage : String :=
  "File changed on disk since it was opened. Ctrl-S again overwrites it; Ctrl-Q, then reopen, reloads"

end State

export State (update updateKey)

end Ideil.UI
