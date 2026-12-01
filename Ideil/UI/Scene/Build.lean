/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Id
import Ideil.UI.PxFrame
import Ideil.UI.Run
import Ideil.UI.Panel
import Ideil.UI.Search

/-!
# Building sample scenes

The pure steps every built-in scene is made of: a state from the `State` record defaults (never
the user's state), laid out at a `Scene.Size`, frozen in time and prepared for drawing.

- `start`: the record defaults with the scene's documents, the side bar, the default theme, the
  command bar and the chrome as the shell sets them up;
- `atSize`: the state at a size (the GUI window's geometry and the grid the point layout derives
  from it, or a cell grid);
- `freeze`: no clock, no pointer, no fades, no tooltip, no sash drag;
- `settle`: what the shell does after an update and before a frame (the grid the layout derives,
  `prepareFrame`, the tab scroll, the pane sizes, the toasts), frozen;
- `run`: a command through `Command.run`, then `settle`;
- `guiDocs` and `scene`: the GUI fixtures of the stub tests' hit-path matrix, as pure builders.

The reducer's top step (`update`) is not used: the scene library is imported by modules the
reducer's last step will use, so it sits below `Ideil.UI.Update`. Commands go through
`Command.run`, a resize through the reducer's own arm (`closeMenu`, `resize`).

## References

* `docs/design/theme-designer.md`: the scene library.
-/

namespace Ideil.UI.Scene

open Ideil.Core Ideil.Term

namespace Build

/-- Whether the size is a GUI window with pixel chrome. -/
def isPx : Size → Bool
  | .px _ => true
  | .cells .. => false

/-- The root of every scene's file tree (a name only: nothing is read). -/
def root : System.FilePath := "/sample"

/-- A text document at `root / name` (its language from the name). -/
def doc (name : String) (text : String) : EditorDoc :=
  ({ doc := { path := root / name, displayName := name }, buf := Buffer.ofString text } :
      EditorDoc).withLang

/-- `s` with every tab given its identity and its sample board saying `v` of the tab that names
its file `path` (in place of what it said of that path): what an engine's statement would be, for
a scene's sample tabs (the Color Theme tab's previews and the recorded frames), which no engine
ever checks. Never called for an open document: the engine bridge alone makes the editor's
board. -/
def said (s : State) (path : System.FilePath) (v : DocVerdict) : State :=
  let s := s.withUids
  match s.allDocs.find? (·.doc.path == path) with
  | none => s
  | some d =>
    let rows := s.board.toRows.filter (·.path != path.toString)
    let row : Board.Row := { path := path.toString, uid := d.uid, verdict := v }
    { s with board := Board.ofRows (rows.push row) }

/-- The scenes' start: the record defaults with `docs`, the front end, the file tree at `root`,
the side bar, Dark 2026 (the GUI's or the terminal's: a scene is re-themed with `themed`), the
command bar and the chrome as the shell's defaults set them. -/
def start (docs : Array EditorDoc) (gui : Bool) (sidebar : Bool := true) : State :=
  let s : State := { docs, isGui := gui }
  let s := { s with tree := FileTree.ofRoot root "/", prefs := { s.prefs with sidebar } }
  let s := s.setTheme (if gui then .dark2026 else .dark2026Term)
  (s.withBar none).withChrome none

/-- The grid the point layout derives for the state's window, taken through the reducer's resize
arm when it differs; a cell state unchanged. -/
def regrid (s : State) : State :=
  match s.pxGeom with
  | some g =>
    let (c, r) := PxFrame.gridFor s g
    if c != s.cols || r != s.rows then s.closeMenu.resize c r else s
  | none => s

/-- `s` laid out at `sz` with the UI metrics `m`: a GUI window (pixel geometry, the grid it
derives) or a terminal grid (no pixel geometry). -/
def atSize (s : State) (m : UiMetrics) : Size → State
  | .px g => regrid { s with isGui := true, pxGeom := some g, uiMetrics := m }
  | .cells c r => { s with pxGeom := none, uiMetrics := m }.resize c r

/-- Frozen in time: the clock at 0, no pointer, no hover delay, no fading scrollbars, no tooltip,
no thumb or sash drag. -/
def freeze (s : State) : State :=
  { s with nowMs := 0, hoverPt := none, hoverSince := 0, sliderFades := #[], tabBarFade? := none,
           tabThumbDrag? := none, tooltipShown := false, sash? := none }

/-- The shell's settling after an update, frozen: the grid the point layout derives, the frame
prepared, the tab scroll, the pane points and the toasts synced. -/
def settle (s : State) : State :=
  let s := freeze (regrid s)
  let s := s.prepareFrame
  freeze (PxDialog.noteMessage s.syncTabScroll.syncPanePts)

/-- A command run as the reducer runs it, then settled. -/
def run (s : State) (c : Command) : State := settle (Command.run c s).1

/-- The GUI state on `docs` (140×40 by default, tree rooted at `/w`, side bar, command bar and
chrome on): the stub tests' GUI fixture. -/
def guiDocs (docs : Array EditorDoc) (cols := 140) (rows := 40)
    (tree : FileTree := FileTree.ofRoot "/w" "/") : State :=
  let s : State := { docs, cols, rows, isGui := true }
  let s := { s with tree, prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none).withChrome (some "on")).ensureVisible

/-- A pixel-chrome GUI state on `paths` (Lean, Markdown, image names) in a `w × h` point window
with cells of `cw × ch` hundredths of a point: the stub tests' hit-path scene. -/
def scene (w h : Nat) (paths : Array String) (cw : Nat := 722) (ch : Nat := 1800)
    (text : String := "") : State :=
  let g : PxGeom := { winW := w, winH := h, cellW := cw, cellH := ch, dpi := 200 }
  let body := if text.isEmpty then
      "\n".intercalate ((List.range 60).map fun i =>
        s!"theorem t{i} (n : Nat) : n + {i} = {i} + n := by omega")
    else text
  let docs : Array EditorDoc := paths.map fun p =>
    ({ doc := { path := (System.FilePath.mk p) }, buf := Buffer.ofString body } :
        EditorDoc).withLang
  let s := guiDocs docs g.cols g.rows
  let s := { s with pxGeom := some g, uiMetrics := { icons := true } }
  let (cols, rows) := PxFrame.gridFor s g
  settle { s with cols, rows }

end Build

end Ideil.UI.Scene
