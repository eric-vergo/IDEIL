/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunMenu

/-!
# The quick pick and the mouse

`State.quickPickMouse` takes the mouse while a quick pick (palette, quick open, go to
symbol / line, Color Theme, Quick Fix, the input prompts) is open. `Update.updateCore` calls it
right after the context menu's `menuMouse`:

* a left press on an item row selects it and accepts it (`quickPickAccept`, Enter's path);
  on the row's `×` cell (`PickItem.closeAction`) it runs that action and keeps the pick open;
  on the title or input rows nothing happens (anchored in the command bar: the bar's centre box
  is the input row);
* a right press inside the box closes the pick and opens a context menu: on the anchored input
  row the bar's (`ContextMenu.forBar`), in the command palette `ContextMenu.forPalette`; in other
  picks it is swallowed;
* the wheel scrolls the list, with pixel chrome by points (`QuickPickState.scrollByPt`: the rows
  drawn moved up by the part of a row, as VS Code's list), in the terminal by rows
  (`QuickPickState.scrollBy`), through `State.wheelRows`; the selection stays where it is;
  drags, releases, motion and other presses inside are swallowed;
* a press outside the box returns `none`: the caller replaces the state with
  `quickPickOutside` (Esc's exact state) and handles the press as usual, so a click in the text
  places the cursor.

The geometry is `QuickPickState.geometry` with `Layout.barAnchor?`, the numbers the view draws
with. `quickPickAccept` and `restorePreview` live in `Update.lean` (they run commands), so they
come in as arguments.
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

/-- Esc's state: the go-to-line preview undone (`restore` is `State.restorePreview`), the pick
and a pending Compare With closed. -/
def pickClosed (restore : State → QuickPickState → State) (s : State) (q : QuickPickState) :
    State :=
  { (restore s q).clearCloseAfterSave with overlay := none, compareFrom? := none }

/-- The mouse while a quick pick is open (see the module doc); `none`: no pick, a press outside
its box, or a mode that captures the input. `accept` is `State.quickPickAccept`, `restore`
`State.restorePreview`. -/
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

/-- A press outside the open quick pick's box closes it (Esc's state); anything else is
unchanged. The caller then handles the press as usual. -/
def quickPickOutside (restore : State → QuickPickState → State) (s : State) (m : Mouse) : State :=
  if s.mode != .normal || m.kind != .press then s else
  match s.pickGeo? with
  | some (q, g) => if g.box.contains m.col m.row then s else s.pickClosed restore q
  | none => s

/-- The GUI pointer over an open quick pick: `some true` over an item row (and its `×`),
`some false` elsewhere in the box, `none` outside it or with no pick. -/
def pickPointer? (s : State) (col row : Nat) : Option Bool :=
  match s.pickGeo? with
  | some (q, g) => if g.box.contains col row then some (q.rowAt g col row).isSome else none
  | none => none

end State

end Ideil.UI
