import Ideil.UI.RunCore
import Ideil.UI.RunPanel

/-!
# Infoview commands (WP2-P5)

* `pinInfoview` (Ctrl-K Ctrl-P): pin the infoview at the cursor (the goals stop following the
  cursor; the title shows `[pinned]`), or unpin.
* `toggleInfoview` (F9): RunCore's toggle, plus: a manual toggle ends auto-show for the document,
  and hiding the focused pane gives the focus back to the editor.
* `sidebarNarrower` / `sidebarWider` (Ctrl-Shift-Left/Right) while the infoview has the focus:
  resize the infoview instead (Left narrower, Right wider, 2 columns a step, at least
  `Layout.minInfoWidth`, at most what still fits the window).
* U11 `press` (a left press in the pane, from `Update.updateCore` before `mouseEvent`): focus the
  pane; on a body row select it and toggle its section or goal (as Enter); on a `Messages` /
  `All messages` row move the cursor to the diagnostic's start (Go Back returns). `key`
  (from `Update.baseKey`): Enter on such a row jumps the same way; Left/Right collapse/expand.
  `clickable` tells the GUI pointer (`IdeilGui.shapeAt`) which rows take a click.

`press` and `key` are hooked in `Update.lean` (as `RunTree.treeMouse` / `treeKey` are), not in
the `Reduce` `.press` arm: `Reduce` sits below this module in the import graph.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunInfoview

/-- Change the infoview width by `d` columns. -/
def widthBy (s : State) (d : Int) : State × Array Cmd :=
  let fit := Layout.maxInfoWidth s.cols (layout s).sidebar.w  -- F-4 (QA6-404)
  let w := Int.toNat (Int.ofNat s.prefs.infoWidth + d)
  let w := max Layout.minInfoWidth (min w fit)
  ({ s with prefs := { s.prefs with infoWidth := w }, message := s!"Infoview width {w}" }.ensureVisible,
   #[.redraw])

def pin (s : State) : State × Array Cmd :=
  let info := s.cur.info.togglePin s.buf.cur
  let message := match info.pinned with
    | some p => s!"Infoview pinned at Ln {p.line + 1}, Col {p.col + 1} ({s.shellKey "Ctrl-K Ctrl-P"} unpins)"  -- F-2 (QA6-217)
    | none => "Infoview unpinned"
  ({ s.modifyDoc (fun d => { d with info }) with message }, #[])

/-- U11: the infoview row (`render` indexing, 0 = title) under screen cell `(col, row)`;
`none` outside the pane's text (its border column is `.infoBorder`). -/
def rowUnder (s : State) (col row : Nat) : Option Nat :=
  let l := layout s
  match l.hit col row with
  | some .infoview =>
    let rc := l.infoview
    if row == rc.y then some 0 else
    some (s.infoState.rowAt s.infoWidth s.infoBodyRows (row - rc.y - 1))
  | _ => none

-- E2b begin: hover inside goals
/-- E2b: the hoverable goal span under screen cell `(col, row)`: its row (`render` indexing) and
`[c0, c1)` cell columns in the pane, and what it refers to. -/
def spanUnder (s : State) (col row : Nat) : Option (Nat × Nat × Nat × SpanRef) := do
  let i ← rowUnder s col row
  guard (i > 0)
  let rc := (layout s).infoview
  guard (col > rc.x)
  let (c0, c1, r) ← s.infoState.spanAtCell? s.infoWidth i (col - rc.x - 1)
  return (i, c0, c1, r)

/-- E2b: ask the engine for the hover of span `r` on infoview row `i` (box anchored at cell
column `c0`); `jump`: go to its definition instead (Enter / Ctrl-click on a `const`). -/
def requestGoalHover (s : State) (i c0 : Nat) (r : SpanRef) (jump : Bool := false)
    (auto : Bool := false) : State :=
  let part : UIGoalPart := r.part
  { s with navReq? := some { id := s.navNextId, kind := .goalHover r.goal part r.line r.col jump,
                             pos := s.infoState.pos, path := s.doc.path, auto },
           navNextId := s.navNextId + 1, goalHoverAnchor? := some (i, c0), hover? := none }

/-- E2b: the span F4 / Enter acts on: the span cursor's, else the selected row's first. -/
def cursorSpan? (s : State) : Option (Nat × Nat × SpanRef) :=
  let st := s.infoState
  match st.selectedSpan? s.infoWidth with
  | some x => some x
  | none => ((st.rowSpans s.infoWidth).getD st.sel #[])[0]?

/-- E2b: F4 / Ctrl-K Ctrl-I with the infoview focused. -/
def hoverCmd (s : State) : State × Array Cmd :=
  if s.engineLabel.startsWith "external" then
    ({ s with message := "Not available with the external engine" }, #[]) else
  match cursorSpan? s with
  | some (c0, _, r) => (requestGoalHover s s.infoState.sel c0 r, #[])
  | none => ({ s with message := "No term on this infoview row (Left/Right select one on a goal row)" }, #[])
-- E2b end

/-- U11: does a click on `(col, row)` act (a toggle row or a message row)? E2b: or a hoverable
goal span. -/
def clickable (s : State) (col row : Nat) : Bool :=
  match rowUnder s col row with
  | some i =>
    let st := s.infoState
    i > 0 && (((st.rowToggles s.infoWidth).getD i none).isSome ||
      ((st.rowTargets s.infoWidth).getD i none).isSome || (spanUnder s col row).isSome)
  | none => false

/-- U11: move the cursor to diagnostic start `p` of the active document, as a Problems row does
(`pushNav`, so Go Back returns; the jump is centred). The editor takes the focus; the pane stays. -/
def jumpTo (s : State) (p : Pos) : State × Array Cmd :=
  ({ s.pushNav.setCursorAt p with focus := .editor, centerJump := true }.ensureVisible, #[])

/-- U11: a left press in the infoview. `none`: not ours (other panes, other buttons, the
border drag, an open overlay). -/
def press (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome || m.kind != .press || m.button != .left then none else
  match rowUnder s m.col m.row with
  | none => none
  | some i =>
    let span? := spanUnder s m.col m.row
    let s := { s with focus := .infoview }
    let (st, target) := s.infoState.press i s.infoWidth s.infoBodyRows
    let s := s.setInfo st
    match target with
    | some p => some (jumpTo s p)
    | none =>
      -- E2b: a click on a goal span selects it and shows its hover (Ctrl-click: definition)
      match span? with
      | some (i, c0, _, r) =>
        let st := s.infoState
        let j := ((st.rowSpans s.infoWidth).getD i #[]).findIdx? (·.2.2 == r)
        let s := s.setInfo { st with sel := i, spanSel := j }
        let jump := m.mods.ctrl && r.kind == "const"
        some (requestGoalHover s i c0 r jump, #[])
      | none => some (s, #[])

/-- U11: keys while the pane has the focus: Enter on a message row jumps to the diagnostic,
Left/Right collapse/expand the selected row's toggle. `none`: `paneKey` has the rest (Enter
on a toggle, movement keys, Esc). -/
def key (s : State) (k : Key) : Option (State × Array Cmd) :=
  if s.focus != .infoview then none else
  match k with
  | .left | .right => some (s.setInfo (s.infoState.update k s.infoWidth s.infoBodyRows), #[])
  | .enter =>
    let st := s.infoState
    -- E2b: Enter on a `const` span under the span cursor goes to its definition
    match st.selectedSpan? s.infoWidth with
    | some (c0, _, r) =>
      if r.kind == "const" then some (requestGoalHover s st.sel c0 r (jump := true), #[]) else
      some (requestGoalHover s st.sel c0 r, #[])
    | none =>
    match (st.rowTargets s.infoWidth).getD st.sel none with
    | some p => if st.sel == 0 then none else some (jumpTo s p)
    | none => none
  | _ => none

def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .pinInfoview => some (pin s)
  | .hover => if s.focus == .infoview then some (hoverCmd s) else none  -- E2b
  | .toggleInfoview =>
    let (s', cmds) := s.toggleInfoview
    let s' := s'.modifyDoc fun d => { d with info := { d.info with autoShown := true } }
    some (s'.normalizeFocus, cmds)
  | .sidebarNarrower => if s.focus == .infoview then some (widthBy s (-2)) else none
  | .sidebarWider => if s.focus == .infoview then some (widthBy s 2) else none
  -- F-1 (QA6-110): from any pane while the infoview is shown
  | .infoviewWider | .infoviewNarrower =>
    if !s.prefs.infoview then some ({ s with message := "The infoview is hidden (F9 shows it)" }, #[])
    else some (widthBy s (if c == .infoviewWider then 2 else -2))
  | _ => none

end RunInfoview

end Ideil.UI
