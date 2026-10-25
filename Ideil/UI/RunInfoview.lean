import Ideil.UI.RunCore

/-!
# Infoview commands (WP2-P5)

* `pinInfoview` (Ctrl-K Ctrl-P): pin the infoview at the cursor (the goals stop following the
  cursor; the title shows `[pinned]`), or unpin.
* `toggleInfoview` (F9): RunCore's toggle, plus: a manual toggle ends auto-show for the document,
  and hiding the focused pane gives the focus back to the editor.
* `sidebarNarrower` / `sidebarWider` (Ctrl-Shift-Left/Right) while the infoview has the focus:
  resize the infoview instead (Left narrower, Right wider, 2 columns a step, at least
  `Layout.minInfoWidth`, at most what still fits the window).
-/

namespace Ideil.UI

open Ideil.Core

namespace RunInfoview

/-- Change the infoview width by `d` columns. -/
def widthBy (s : State) (d : Int) : State × Array Cmd :=
  let fit := s.cols - Layout.infoReserve - (layout s).sidebar.w
  let w := Int.toNat (Int.ofNat s.prefs.infoWidth + d)
  let w := max Layout.minInfoWidth (min w fit)
  ({ s with prefs := { s.prefs with infoWidth := w }, message := s!"Infoview width {w}" }.ensureVisible,
   #[.redraw])

def pin (s : State) : State × Array Cmd :=
  let info := s.cur.info.togglePin s.buf.cur
  let message := match info.pinned with
    | some p => s!"Infoview pinned at Ln {p.line + 1}, Col {p.col + 1} (Ctrl-K Ctrl-P unpins)"
    | none => "Infoview unpinned"
  ({ s.modifyDoc (fun d => { d with info }) with message }, #[])

def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .pinInfoview => some (pin s)
  | .toggleInfoview =>
    let (s', cmds) := s.toggleInfoview
    let s' := s'.modifyDoc fun d => { d with info := { d.info with autoShown := true } }
    some (s'.normalizeFocus, cmds)
  | .sidebarNarrower => if s.focus == .infoview then some (widthBy s (-2)) else none
  | .sidebarWider => if s.focus == .infoview then some (widthBy s 2) else none
  | _ => none

end RunInfoview

end Ideil.UI
