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

These are the pure steps that make each built-in scene. A scene starts from a state with the
defaults of the `State` record (never the state of the user). The state is laid out at a
`Scene.Size`, frozen in time and prepared to be drawn.

- `start`: the record defaults with the documents of the scene, the side bar and the default theme.
  Also the command bar and the chrome, as the shell sets them;
- `atSize`: the state at a size. This is the geometry of the GUI window and the grid that the point
  layout derives from it, or a cell grid;
- `freeze`: no clock, no pointer, no fades, no tooltip, no sash drag;
- `settle`: what the shell does after an update and before a frame, frozen. This is the grid that
  the layout derives, `prepareFrame`, the tab scroll, the pane sizes and the toasts;
- `run`: a command through `Command.run`, then `settle`;
- `guiDocs` and `scene`: the GUI fixtures of the hit-path matrix of the stub tests, as pure
  builders.

The top step of the reducer (`update`) is not used. The reason is that modules which the last step
of the reducer will use import the scene library, so the library is below `Ideil.UI.Update`.
Commands go through `Command.run`. A resize goes through the arm of the reducer itself (`closeMenu`,
`resize`).

## References

* `docs/design/theme-designer.md`: the scene library.
-/

namespace Ideil.UI.Scene

open Ideil.Core Ideil.Term

namespace Build

/-- True if the size is a GUI window with pixel chrome. -/
def isPx : Size → Bool
  | .px _ => true
  | .cells .. => false

/-- The root of every scene's file tree (a name only: nothing is read). -/
def root : System.FilePath := "/sample"

/-- A text document at `root / name` (its language from the name). -/
def doc (name : String) (text : String) : EditorDoc :=
  ({ doc := { path := root / name, displayName := name }, buf := Buffer.ofString text } :
      EditorDoc).withLang

/-- `s` with each tab given its identity, and with its sample board that says `v` of the tab that
names its file `path`. This replaces what the board said of that path. The board gives what the
statement of an engine is, for the sample tabs of a scene. These are the previews of the Color Theme
tab and the recorded frames, which no engine ever checks. IDEiL never calls this function for an
open document: only the engine bridge makes the board of the editor. -/
def said (s : State) (path : System.FilePath) (v : DocVerdict) : State :=
  let s := s.withUids
  match s.allDocs.find? (·.doc.path == path) with
  | none => s
  | some d =>
    let rows := s.board.toRows.filter (·.path != path.toString)
    let row : Board.Row := { path := path.toString, uid := d.uid, verdict := v }
    { s with board := Board.ofRows (rows.push row) }

/-- The start of the scenes: the record defaults with `docs`, the front end, the file tree at `root`
and the side bar. It also has Dark 2026, the command bar and the chrome, as the defaults of the
shell set them. Dark 2026 is the theme of the GUI or of the terminal, and `themed` gives a scene a
different theme. -/
def start (docs : Array EditorDoc) (gui : Bool) (sidebar : Bool := true) : State :=
  let s : State := { docs, isGui := gui }
  let s := { s with tree := FileTree.ofRoot root "/", prefs := { s.prefs with sidebar } }
  let s := s.setTheme (if gui then .dark2026 else .dark2026Term)
  (s.withBar none).withChrome none

/-- The grid that the point layout derives for the window of the state. It is taken through the
resize arm of the reducer when it is different. A cell state does not change. -/
def regrid (s : State) : State :=
  match s.pxGeom with
  | some g =>
    let (c, r) := PxFrame.gridFor s g
    if c != s.cols || r != s.rows then s.closeMenu.resize c r else s
  | none => s

/-- `s` laid out at `sz` with the UI metrics `m`. This is a GUI window (pixel geometry, the grid
that it derives) or a terminal grid (no pixel geometry). -/
def atSize (s : State) (m : UiMetrics) : Size → State
  | .px g => regrid { s with isGui := true, pxGeom := some g, uiMetrics := m }
  | .cells c r => { s with pxGeom := none, uiMetrics := m }.resize c r

/-- Frozen in time: the clock at 0, no pointer, no hover delay, no scrollbars that fade, no tooltip,
no thumb or sash drag. -/
def freeze (s : State) : State :=
  { s with nowMs := 0, hoverPt := none, hoverSince := 0, sliderFades := #[], tabBarFade? := none,
           tabThumbDrag? := none, tooltipShown := false, sash? := none }

/-- What the shell does after an update to settle the state, frozen. This is the grid that the point
layout derives and the frame prepared. The tab scroll, the pane points and the toasts are synced. -/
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

/-- A GUI state with pixel chrome on `paths` (Lean, Markdown, image names), in a `w × h` point
window with cells of `cw × ch` hundredths of a point. This is the hit-path scene of the stub tests.
-/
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
