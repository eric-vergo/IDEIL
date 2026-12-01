/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunMenu

/-!
# The quick pick and the mouse

`State.quickPickMouse` takes the mouse when a quick pick is open. This is the palette, quick open,
go to symbol or line, Color Theme, Quick Fix, or the input prompts. `Update.updateCore` calls it
immediately after `menuMouse` of the context menu:

* A left press on an item row selects it and accepts it (`quickPickAccept`, the path of Enter). On
  the `×` cell of the row (`PickItem.closeAction`), it runs that action and keeps the pick open. On
  the title or input rows, nothing occurs. When the pick is anchored in the command bar, the center
  box of the bar is the input row.
* A right press inside the box closes the pick and opens a context menu. On the anchored input row,
  this is the menu of the bar (`ContextMenu.forBar`). In the command palette, it is
  `ContextMenu.forPalette`. In other picks, the box takes the press.
* The wheel scrolls the list through `State.wheelRows`. With pixel chrome, it scrolls by points
  (`QuickPickState.scrollByPt`). The rows are drawn moved up by the part of a row, as in the list of
  VS Code. In the terminal, it scrolls by rows (`QuickPickState.scrollBy`). The selection stays
  where it is. The box takes drags, releases, motion and other presses inside it.
* A press outside the box returns `none`. The caller replaces the state with `quickPickOutside` (the
  exact state of Esc), and handles the press as usual. Thus a click in the text places the cursor.

The geometry is `QuickPickState.geometry` with `Layout.barAnchor?`, the numbers with which the view
draws. `quickPickAccept` and `restorePreview` are in `Update.lean` (they run commands), so they come
in as arguments.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- The open quick pick and its geometry in this state (`none`: no pick, or too small to draw). -/
def pickGeo? (s : State) : Option (QuickPickState × PickGeo) :=
  match s.overlay with
  | some (.quickPick q) =>
    -- the Explorer's name prompt, drawn in the tree, has no box (`treeInline?`)
    if s.treeInline?.isSome then
      none else (q.geometry s.cols s.rows (layout s).barAnchor?).map (q, ·)
  | _ => none

/-- The state of Esc: the go-to-line preview is undone (`restore` is `State.restorePreview`), and
the pick and a pending Compare With are closed. -/
def pickClosed (restore : State → QuickPickState → State) (s : State) (q : QuickPickState) :
    State :=
  { (restore s q).clearCloseAfterSave with overlay := none, compareFrom? := none }

/-- The mouse when a quick pick is open (see the module doc). The value is `none` for no pick, a
press outside its box, or a mode that captures the input. `accept` is `State.quickPickAccept`, and
`restore` is `State.restorePreview`. -/
def quickPickMouse (accept : State → QuickPickState → State × Array Cmd)
    (restore : State → QuickPickState → State) (s : State) (m : Mouse) : Option
      (State × Array Cmd) :=
  if s.mode != .normal then none else
  match s.pickGeo? with
  | none => none
  | some (q, g) =>
    let inside := g.box.contains m.col m.row
    let swallow := some (s, #[])
    match m.kind with
    | .press =>
      if !inside then none else
      if m.button == .right then
        if (layout s).barAnchor?.isSome && m.row == g.inputRow then
          some
            ((s.pickClosed restore q).openMenuWith (ContextMenu.forBar s.isGui) m.col m.row
              .commandBar, #[])
        else if q.effMode == .commands then
          -- `Forget "<title>"` when the press is on a recently used row
          let forget? := (q.rowAt g m.col m.row (m.nextRow > 0)).bind fun (k, _) =>
            (q.filtered[k]?).bind fun (i, _) =>
            (q.items[i]?).bind fun it => match it.closeAction with
              | some (.forgetMru key) => some (it.label, key) | _ => none
          some
            ((s.pickClosed restore q).openMenuWith (ContextMenu.forPalette forget?) m.col m.row
              .text, #[])
        else swallow
      else if m.button != .left then swallow else
      match q.rowAt g m.col m.row (m.nextRow > 0) with
      | none => swallow
      | some (k, false) => some (accept s { q with sel := k })
      | some (k, true) =>
        -- the row's `×`: its action runs, the pick stays open (unless the action opened another)
        match q.filtered[k]? with
        | none => swallow
        | some (i, _) =>
          match (q.items[i]?.bind (·.closeAction)) with
          | none => swallow
          | some a =>
            let (s', cs) := accept s
              { q with sel := k, items := q.items.modify i fun it => { it with action := a } }
            if s'.overlay.isSome then some (s', cs) else
            some
              ({ s' with overlay := some
                           (.quickPick { q with sel := min k (q.filtered.size - 1) }) }, cs)
    | .wheelUp | .wheelDown =>
      if !inside then swallow else
      -- with pixel chrome by points (VS Code's list scrolls by pixels), in the terminal by rows
      if s.pxGeom.isSome then
        let (d, s) := s.wheelRows .pick m Wheel.unitsPerPt
        some ({ s with overlay := some (.quickPick (q.scrollByPt d g.nRows Wheel.pickRowPt)) },
          #[]) else
      let (d, s) := s.wheelRows .pick m (s.wheelUnit (some Wheel.pickRowPt))
      some ({ s with overlay := some (.quickPick (q.scrollBy d g.nRows)) }, #[])
    | _ => swallow

/-- A press outside the box of the open quick pick closes it (the state of Esc). Anything else does
not change. The caller then handles the press as usual. -/
def quickPickOutside (restore : State → QuickPickState → State) (s : State) (m : Mouse) : State :=
  if s.mode != .normal || m.kind != .press then s else
  match s.pickGeo? with
  | some (q, g) => if g.box.contains m.col m.row then s else s.pickClosed restore q
  | none => s

/-- The GUI pointer over an open quick pick. `some true` is over an item row (and its `×`).
`some false` is in other places in the box. `none` is outside it, or with no pick. -/
def pickPointer? (s : State) (col row : Nat) : Option Bool :=
  match s.pickGeo? with
  | some (q, g) => if g.box.contains col row then some (q.rowAt g col row).isSome else none
  | none => none

end State

end Ideil.UI
