import Ideil.UI.RunCore
import Ideil.UI.RunPanel
import Ideil.UI.RunInfoview
import Ideil.UI.CodeActions
import Ideil.UI.RunDocs
import Ideil.UI.RunScratch  -- B6  -- B4

/-!
# Engine-backed navigation (WP2-P7)

The reducer side of go to definition (F12, Ctrl-], Ctrl-click), hover peek (F4, Ctrl-K Ctrl-I,
the GUI's mouse rest), references (Shift-F12), rename (F2), outline (Ctrl-T, `@` in quick open)
and the completion popup (Ctrl-Space, auto trigger). Back / forward are P4's (`RunPanel`).

Flow: a command puts a `NavRequest` (fresh id) into `State.navReq?`; the bridge sees it in its
next `poll`, runs it on the engine in a background task and returns the answer in an
`EngineUpdate` field; `applyEngineUpdate` queues it in `navInbox`, and the next `.tick`
(`navTick`) handles it, so it can emit commands (`Cmd.openFile`). An answer whose id is not the
latest request's is dropped. With the external engine the bridge answers
`Not available with the external engine` instead.

Hooks in `Ideil/UI/Update.lean`: `navPopupKey` (completion / hover keys, first in the Esc stack),
`navAfterKey` (popups follow edits and movements; auto completion), `navMouse` (Ctrl-click, mouse
rest), `navTick`, `kickSymbols` (quick open's `@`), and `pickAccepted?` for rename's input box.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-! ## Requests -/

/-- Put a new request for the engine (the bridge starts it on its next poll). -/
def navRequest (s : State) (kind : NavKind) (pos : Pos := s.buf.cur) (auto : Bool := false) : State :=
  { s with navReq? := some { id := s.navNextId, kind, pos, path := s.doc.path, auto },
           navNextId := s.navNextId + 1 }

/-- The id of the latest request (0: none). -/
def navReqId (s : State) : Nat := (s.navReq?.map (·.id)).getD 0

/-- Ask for completions at the cursor (`auto`: typed, not Ctrl-Space). -/
def requestCompletion (s : State) (auto : Bool) : State :=
  let start := Completion.prefixStartAt s.buf s.buf.cur
  let id := s.navNextId
  { s.navRequest .completion (auto := auto) with completionPending? := some (id, start) }

/-- The character before `p` lies in a comment, docstring, string or char literal (lexer). -/
def inCommentOrString (s : State) (p : Pos) : Bool :=
  if p.col == 0 then false else
  let hl := s.cur.hl.ensure s.buf.lines p.line
  let (sp, _) := Ideil.Lang.Lex.scanLine (hl.startOf p.line) (s.buf.getLine p.line)
  let c := p.col - 1
  sp.any fun x => x.start ≤ c && c < x.stop &&
    (x.kind == .comment || x.kind == .docComment || x.kind == .string || x.kind == .char)

/-- Auto completion is allowed: an embedded engine, a writable file, not in a comment/string. -/
def autoCompleteOk (s : State) : Bool :=
  !s.engineLabel.startsWith "external" && !s.readOnly && !s.inCommentOrString s.buf.cur

/-- After a typed character: `.` right after an identifier, or the second character of an
identifier component, asks for completions (unless a popup or request is already there). -/
def autoTrigger (s : State) (ch : Char) : State :=
  if s.completion?.isSome || s.completionPending?.isSome || !s.autoCompleteOk then s else
  let p := s.buf.cur
  let cs := (s.buf.getLine p.line).toList.take p.col
  if ch == '.' then
    match cs.reverse with
    | _ :: prev :: _ => if Completion.isIdChar prev then s.requestCompletion true else s
    | _ => s
  else if Completion.isIdChar ch then
    let st := Completion.prefixStartAt s.buf p
    let word := cs.drop st.col
    if word.length == 2 && !(word.headD ' ').isDigit then s.requestCompletion true else s
  else s

/-! ## Outline -/

/-- The open quick pick shows symbols that were not asked for yet: ask. -/
def kickSymbols (s : State) : State :=
  match s.overlay with
  | some (.quickPick q) =>
    if q.effMode == .symbols && q.symbols.isEmpty && !q.symbolsLoading then
      { s.navRequest .symbols with overlay := some (.quickPick { q with symbolsLoading := true }) }
    else s
  | _ => s

/-- Ctrl-T: quick open in `@` mode, symbols requested. -/
def openOutline (s : State) : State := (s.openQuickPick .files true "@").kickSymbols

def symbolItems (ss : Array UISymbol) : Array PickItem :=
  ss.map fun x =>
    { label := String.ofList (List.replicate (2 * x.depth) ' ') ++ x.name,
      detail := if x.kind == "declaration" then "" else x.kind, action := .jump x.selection.1 }

/-! ## Rename -/

/-- F (QA6-503): rename only edits this file, and says so. -/
def renamePrompt : String := "Rename in this file to (Enter renames, Esc cancels)"

/-- F (QA6-503): the tail of a references / rename message while the other files are counted. -/
def mentionsPending : String := "other files: counting…"

/-- F (QA6-503): the job that completes message `msg` with the other files mentioning `name`
(none without a workspace root or a name). -/
def mentionsJob (s : State) (name msg : String) : Array Cmd :=
  if s.tree.root.toString.isEmpty || name.isEmpty then #[]
  else #[.io (.countMentions s.tree.root name (FileTree.absOf s.tree.cwd s.doc.path) msg)]

/-- The message once the count is in: `… in this file; 2 other files mention chi4: Find in
Files` / `…; no other file mentions it`. -/
def mentionsText (msg name : String) (n : Nat) : String :=
  let tail := if n == 0 then "no other file mentions it"
    else s!"{n} other file{if n == 1 then "" else "s"} mention{if n == 1 then "s" else ""} {name}: Find in Files"
  msg.replace mentionsPending tail

/-- F2: open the input box pre-filled with the identifier under the cursor; on Enter
(`pickAccepted?`), ask the engine for the edits. -/
def renameCmd (s : State) : State × Array Cmd :=
  match s.pickAccepted? with
  | some name =>
    let s := { s with pickAccepted? := none }
    let name := name.trimAscii.toString
    if name.isEmpty then ({ s with message := "Rename cancelled: empty name" }, #[])
    else (s.navRequest (.rename name), #[])
  | none =>
    -- F1a (QA5-10): refuse before asking for a name when no engine can answer
    if s.engineLabel.startsWith "external" then
      ({ s with message := "Not available with the external engine" }, #[]) else
    if s.readOnly then ({ s with message := "No engine for this file (read-only)" }, #[]) else
    let p := s.buf.cur
    let (a, b) := s.buf.wordAt p
    let w := s.buf.textRange ⟨p.line, a⟩ ⟨p.line, b⟩
    if w.isEmpty || !w.all Completion.isIdChar then
      ({ s with message := "Nothing to rename at the cursor" }, #[])
    else (s.openQuickPick (.input renamePrompt fun _ => some .rename) (query := w), #[])

/-! ## Answers -/

/-- Jump to a definition target: in this file, or `Cmd.openFile` (read-only outside the
workspace) at the name. Records the place for Go Back. -/
def gotoLocation (s : State) (l : UILocation) : State × Array Cmd :=
  if l.path.toString.isEmpty then
    ({ s with message := s!"Definition is in module {l.module?.getD "?"} (source not found)" }, #[])
  else
    let s := s.pushNav
    if l.path == s.doc.path then ({ s.setCursorAt l.selection.1 with focus := .editor }, #[])
    else ({ s with focus := .editor }, #[.openFile l.path l.readOnly (some l.selection.1)])

/-- E2b: a goal-term hover as the hover box shows it: `name : type` (bold), `(kind)` and where a
constant is defined, then the docstring. -/
def goalTermHoverText (h : UIGoalTermHover) : UIHover :=
  let sig := match h.name? with
    | some n => if h.typeText.isEmpty then n else s!"{n} : {h.typeText}"
    | none => h.typeText
  let defLine := match h.defOf? with
    | some l =>
      let file := if l.path.toString.isEmpty then (l.module?.getD "?") ++ " (source not found)"
        else s!"{(l.path.fileName).getD l.path.toString}:{l.selection.1.line + 1}"
      s!"({h.kind}) defined in {file}{match l.module? with | some m => s!" ({m})" | none => ""}"
    | none => s!"({h.kind})"
  let doc := match h.doc? with
    | some d => if d.trimAscii.isEmpty then defLine else defLine ++ "\n" ++ d.trimAscii.toString
    | none => defLine
  { signature := sig, doc }

/-- Handle one engine answer (dropped when it is not for the latest request). -/
def handleAnswer (s : State) (a : NavAnswer) : State × Array Cmd :=
  let req := s.navReq?
  let latest (id : Nat) := req.any (·.id == id)
  let auto := req.any (·.auto)
  match a with
  | .hover id h =>
    if !latest id then (s, #[]) else
    match h, req with
    | some h, some r =>
      if !r.auto && s.buf.cur != r.pos then (s, #[]) else
      ({ s with hover? := some (Hover.ofAnswer h r.pos r.auto (layout s).text.w) }, #[])  -- F-4 (QA6-417)
    | _, _ => (if auto then s else { s with message := "No hover information" }, #[])
  | .definitions id ls =>
    if !latest id then (s, #[]) else
    if h : ls.size = 1 then s.gotoLocation ls[0]
    else if ls.isEmpty then ({ s with message := "No definition found" }, #[])
    else
      let items := ls.map fun l =>
        let name := (l.path.fileName).getD l.path.toString
        { label := s!"{name}:{l.selection.1.line + 1}:{l.selection.1.col + 1}",
          detail := l.module?.getD "",
          action := if l.path.toString.isEmpty then .none
            else if l.path == s.doc.path then .jump l.selection.1
            else .openAt l.path l.selection.1 l.readOnly : PickItem }
      -- a plain filterable list (the `symbols` mode, as the outline)
      let q := ({ mode := .symbols, symbols := items } : QuickPickState).refresh
      ({ s with overlay := some (.quickPick q) }, #[])
  | .completions id items =>
    match s.completionPending? with
    | some (pid, start) =>
      if pid != id then (s, #[]) else
      let s := { s with completionPending? := none }
      match CompletionState.make items start s.buf with
      | some c => ({ s with completion? := some c }, #[])
      | none =>
        let explicit := latest id && !auto
        (if explicit && items.isEmpty then { s with message := "No completions" } else s, #[])
    | none => (s, #[])
  | .references id rs =>
    if !latest id then (s, #[]) else
    if rs.isEmpty then ({ s with message := "No references found" }, #[]) else
    let rows := rs.map fun (a, _) => (s.doc.path, a, (s.buf.getLine a.line).trimAscii.toString)
    let n := rs.size
    -- F (QA6-503): only this file's references; the other files that mention the name are counted
    let name := match rs[0]? with | some (a, b) => s.buf.textRange a b | none => ""
    let base := s!"{n} reference{if n == 1 then "" else "s"} in this file (Enter jumps)"
    let job := s.mentionsJob name s!"{base}; {mentionsPending}"
    let s := { s with panel := s.panel.setReferences rows, build := { s.build with visible := true },
                      focus := .panel, message := if job.isEmpty then base else s!"{base}; {mentionsPending}" }
    (s.normalizeFocus, job)
  | .renameEdits id es =>
    if !latest id then (s, #[]) else
    match es with
    | none => ({ s with message := "Cannot rename: defined in another file" }, #[])
    | some es =>
      if es.isEmpty then ({ s with message := "Nothing to rename" }, #[]) else
      let cur := s.buf.cur
      let old := match es[0]? with | some e => s.buf.textRange e.start e.stop | none => ""
      let (s', cs) := s.edit (fun b => let b' := applyTextEdits b es; b'.setCursor (b'.clamp cur)) .other
      let n := es.size
      -- F (QA6-503): never claims the project: the other files still using the old name are counted
      let base := s!"Renamed {n} occurrence{if n == 1 then "" else "s"} in this file only"
      let job := s'.mentionsJob old s!"{base}; {mentionsPending}"
      ({ s' with message := if job.isEmpty then base else s!"{base}; {mentionsPending}" }, cs ++ job)
  | .goalHover id h =>  -- E2b
    if !latest id then (s, #[]) else
    let jump := match req with
      | some { kind := .goalHover _ _ _ _ j, .. } => j
      | _ => false
    match h with
    | none => (if auto then s else { s with message := "No hover information" }, #[])
    | some h =>
      if jump then
        match h.defOf? with
        | some l => s.gotoLocation l
        | none => ({ s with message := s!"No definition for {h.name?.getD h.kind}" }, #[])
      else
        let hs := Hover.ofAnswer (goalTermHoverText h) s.buf.cur auto
        ({ s with hover? := some { hs with infoAt? := s.goalHoverAnchor? } }, #[])
  | .codeActions id cas => (s.codeActionsAnswer id cas, #[])  -- E3 (its own staleness rule)
  | .docs id loc? name => if !latest id then (s, #[]) else s.docsAnswer loc? name  -- B4
  | .scratch id ds => s.scratchAnswer id ds  -- B6 (its own id rule: `ScratchState.pending?`)
  | .symbols id ss =>
    -- WP3-U8: cache for the outline section and the breadcrumbs
    let s := if latest id || s.cur.symbolsAsk.any (·.1 == id) then
        s.modifyDoc fun d => if ss.isEmpty then d else { d with symbols := ss, symbolsGot := some d.editGen } else s  -- none yet (elaborating): asked again
    if !latest id then (s, #[]) else
    match s.overlay with
    | some (.quickPick q) =>
      if q.effMode != .symbols then (s, #[]) else
      let items := symbolItems ss
      -- F-2 (QA6-222): the same list again keeps the selection (the breadcrumb's preselection)
      let same := q.symbols.map (·.label) == items.map (·.label)
      let q' := { q with symbols := items, symbolsLoading := false }.refresh
      let q' := if same then { q' with sel := q.sel, scroll := q.scroll } else q'
      ({ s with overlay := some (.quickPick q') }, #[])
    | _ => (s, #[])

/-! ## Mouse (GUI) -/

/-- How long the mouse has to rest on an identifier before the GUI asks for its hover.
Policy (for P8 to tune): only motion events (`.drag` with no button) start the clock, a moved
mouse closes a mouse-opened hover and restarts it, any press cancels it; the terminal reports
no motion without a button, so this never fires in the TUI. -/
def hoverRestMs : Nat := 600

/-- The buffer position under screen cell (col, row), when it is on text. -/
def bufPosAt (s : State) (col row : Nat) : Option Pos :=
  let l := layout s
  if l.hit col row != some .text then none else
  let line := s.scrollLine + (row - l.text.y)
  if line ≥ s.buf.lineCount then none else
  let cs := (s.buf.getLine line).toList.drop s.scrollCol
  let c := s.scrollCol + Ideil.Term.listColAtWidth cs (col - l.text.x)
  if c ≥ (s.buf.getLine line).length then none else some ⟨line, c⟩

/-- Every press closes the popups. -/
def navMouseClose (s : State) (m : Mouse) : State :=
  if m.kind == .press then { s with hover? := none, completion? := none, mouseRest? := none } else s

/-- Ctrl-click: go to the definition of what is under the mouse. Motion: remember where the
mouse rests (`navTick` asks for the hover). `none`: the usual handling. -/
def navMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome then none else
  if m.kind == .drag && m.button == .none then
    let moved := match s.mouseRest? with
      | some (c, r, _) => c != m.col || r != m.row
      | none => true
    if !moved then some (s, #[]) else
    let hover? := if s.hover?.any (·.byMouse) then none else s.hover?
    some ({ s with mouseRest? := some (m.col, m.row, s.nowMs), mouseHoverAsked := false, hover? }, #[])
  else if m.kind == .press && m.button == .left && m.mods.ctrl then
    match s.bufPosAt m.col m.row with
    | some p => some ((s.setCursorAt p).navRequest .definition |>.ensureVisible |> ({ · with focus := .editor }), #[])
    | none => none
  else none

/-! ## Tick -/

/-- Each tick: handle the queued answers; ask for the hover under a resting mouse (GUI). -/
def navTick (s : State) : State × Array Cmd := Id.run do
  let inbox := s.navInbox
  let mut s := { s with navInbox := #[] }
  let mut cmds : Array Cmd := #[]
  for a in inbox do
    s := { s with navAnswered := max s.navAnswered a.id }  -- E3: the slot is free again
    let (s', c) := s.handleAnswer a
    s := s'
    cmds := cmds ++ c
  -- the shell only repaints after a tick when something asks it to: an answer changed the
  -- screen after the frame that followed its arrival, so ask for one (`Cmd.redraw`)
  if !inbox.isEmpty then
    s := s.ensureVisible
    cmds := cmds.push .redraw
  if let some (c, r, t) := s.mouseRest? then
    if !s.mouseHoverAsked && s.nowMs ≥ t + hoverRestMs && s.overlay.isNone && s.mode == .normal then
      s := { s with mouseHoverAsked := true }
      if let some p := s.bufPosAt c r then
        if Completion.isIdChar ((s.buf.getLine p.line).toList.getD p.col ' ') then
          s := s.navRequest .hover p (auto := true)
      else if let some (i, c0, _, ref) := RunInfoview.spanUnder s c r then  -- E2b
        s := RunInfoview.requestGoalHover s i c0 ref (auto := true)
  return (s, cmds)

/-! ## Keys -/

/-- Keys for an open completion popup (Up/Down/Tab/Enter/Esc) or hover box (Esc), first in the
Esc stack; `none`: the usual dispatch. -/
def navPopupKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  match s.completion? with
  | some c =>
    if s.focus != .editor || m.ctrl || m.alt then none else
    match k with
    | .esc => some ({ s with completion? := none }, #[])
    | .up => some ({ s with completion? := some (c.move (-1)) }, #[])
    | .down => some ({ s with completion? := some (c.move 1) }, #[])
    | .tab | .enter =>
      -- F-A: Enter on an untouched popup whose suggestion is exactly the typed word inserts a
      -- newline (VS Code); Tab, or Enter after Up/Down, accepts
      let exact := match c.selected?, Completion.prefixOf s.buf c.prefixStart with
        | some it, some pre => (it.insertText?.getD it.label) == pre
        | _, _ => false
      if k == .enter && !c.navigated && exact then none else
      match c.accept s.buf with
      | some b =>
        let s := { s with completion? := none }
        let (s', cs) := s.edit (fun _ => b) .other
        some (s', cs)
      | none => none
    | _ => none
  | none =>
    match s.hover? with
    | some _ => if k == .esc then some ({ s with hover? := none }, #[]) else none
    | none => none

/-- After every key: the hover box closes (the hover command reopens it through the engine);
the completion popup follows the prefix (closes when the cursor leaves the word, when nothing
matches, or when Backspace empties the prefix); a typed character may trigger completion. -/
def navAfterKey (s0 s : State) (k : Key) (m : Mods) (cmds : Array Cmd) : State :=
  let s := { s with hover? := none }
  let changed := cmds.contains .docChanged
  let leftEditor := s.overlay.isSome || s.focus != .editor || s.active != s0.active
  let s := match s.completion? with
    | some c =>
      if leftEditor then { s with completion? := none }
      else if !changed && s.buf.cur == s0.buf.cur then s
      else match c.refilter s.buf with
        | some c' =>
          let empty := (Completion.prefixOf s.buf c'.prefixStart).all (fun (t : String) => t.isEmpty)
          if k == Key.backspace && empty then { s with completion? := none }
          else { s with completion? := some c' }
        | none => { s with completion? := none }
    | none => s
  -- a request still waiting follows the typing: asked again at the new cursor (the bridge
  -- waits 150 ms after each new id, so this is the debounce)
  let s := match s.completionPending? with
    | some (_, st) =>
      if leftEditor || (Completion.prefixOf s.buf st).isNone then { s with completionPending? := none }
      else if changed && s.completion?.isNone then s.requestCompletion (s.navReq?.any (·.auto))
      else s
    | none => s
  match k with
  | .char ch =>
    if m.ctrl || m.alt || !changed || leftEditor then s else s.autoTrigger ch
  | _ => s

end State

namespace RunNav

/-- P7's commands; `none` for the rest. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .gotoDefinition => some (s.navRequest .definition, #[])
  | .hover => some (s.navRequest .hover, #[])
  | .references => some (s.navRequest .references, #[])
  | .completion => some (s.requestCompletion false, #[])
  | .rename => some s.renameCmd
  | .outline => some (s.openOutline, #[])
  | _ => none

end RunNav

end Ideil.UI
