/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Session
import LeanTests.Support.Check
import LeanTests.PixelHitPath
import LeanTests.PointLayout

/-!
# Sessions in points

Run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP7-FE10-terminal-sessions.md`).

1. **The old form loads.** Two session files as IDEiL wrote them before the sizes were points
   (`tests/fixtures/session/old-terminal.session`, cells only, and `old-gui.session`, cells and
   points, both written by that code): the cells become points, a point key wins over its cell
   key, `panelRows = auto` is the automatic height; the terminal gets back the cells it wrote, the
   GUI the points it wrote; written again, the file is in the new form and reads the same.
2. **The new form**: points only, no cell key; the split as `splitRatio`; text and back.
3. **The split's ratio survives a session**: a split dragged to 377 : 803 points in a 1440-point
   window, saved and restored into a 1200-point window, keeps its ratio there, as the groups' split
   view keeps it on a resize; the terminal's split comes back at its right group's width.
4. **The points are the truth**: restored at another cell size (a zoomed editor font), the side
   bar keeps its points and its cells follow; restored before the GUI knows its window (the
   session is read at start, before the first frame's geometry, so the cells are first derived at
   the terminal's default cell), the side bar still comes back at the saved points.
-/

namespace SessionPoints

open Ideil.UI LeanTests.Support

/-- The text of a session fixture. -/
def fixture (name : String) : IO String :=
  IO.FS.readFile (System.FilePath.mk "tests/fixtures/session" / name)

/-- A terminal on the root of the fixtures (`/Users/me/proj`), 160 × 45 cells. -/
def term : State :=
  let root : System.FilePath := "/Users/me/proj"
  { State.ofDoc {} 160 45 with tree := FileTree.ofRoot root root }

/-- The cell sizes a state's layout preferences hold: side bar, infoview, panel rows, split. -/
def cells (s : State) : Nat × Nat × Option Nat × Nat :=
  (s.prefs.sidebarWidth, s.prefs.infoWidth, s.prefs.panelRows, s.prefs.splitWidth)

/-- The cell keys of the old form. -/
def oldKeys : List String := ["sidebarWidth =", "infoWidth =", "panelRows =", "splitWidth ="]

/-- Whether `t` has a line starting with one of the old form's cell keys. -/
def hasOldKey (t : String) : Bool :=
  (t.splitOn "\n").any fun l => oldKeys.any fun k => l.startsWith k

/-- Part 1: the old form. -/
def oldForm (check : Check) : IO Unit := do
  let tt ← fixture "old-terminal.session"
  let t := Session.ofText tt
  let pts (o : Option Session) := o.map fun s => (s.sidebarPt, s.infoPt, s.panelPt, s.splitPt,
    s.splitRatio)
  check "session: the old form as the terminal wrote it loads, its cells turned into points"
    (pts t == some (some (Session.sidebarPtOfCols 31), some (Session.infoPtOfCols 44),
        some (Session.panelPtOfRows 9), some (Session.splitPtOfCols 47), none) &&
      (t.map (·.tabs.size)) == some 2 && (t.map (·.active)) == some 1 &&
      (t.map (·.sidebar)) == some (some true))
    s!"{repr (pts t)}"
  let back := t.map fun s => cells (term.applySessionPrefs s)
  check "session: … and the terminal gets back the cells it wrote (31, 44, 9 rows, 47)"
    (back == some (31, 44, some 9, 47)) s!"{back}"
  let gt ← fixture "old-gui.session"
  let g := Session.ofText gt
  check "session: the old form as the GUI wrote it loads: its points, not its cells"
    (pts g == some (some 223, some 300, some 163, some 355, none) &&
      (g.bind (·.window)) == some (1440, 900))
    s!"{repr (pts g)}"
  -- the cells the GUI had at those points: its own derivation, at the default font's cell
  let gback := g.map fun s => cells (term.applySessionPrefs s)
  check "session: … read by the terminal: 31, 42, 8 rows and the split's 50 columns at 355 points"
    (gback == some (31, 42, some 8, 50)) s!"{gback}"
  check "session: an old file written again is in the new form (no cell key) and reads the same"
    ([t, g].all fun o => match o with
      | some s => !hasOldKey s.toText && Session.ofText s.toText == some s
      | none => false) ""
  -- `panelRows = auto` is the automatic height whatever points the file has beside it; a split
  -- width of 0 is half
  let auto := Session.ofText
    "version = 1\nroot = /r\npanelRows = auto\npanelHeightPt = 200\nsplitWidth = 0\n"
  check "session: the old form's `panelRows = auto` is the automatic height, `splitWidth = 0` half"
    ((auto.map fun s => (s.panelPt, s.splitPt, s.splitRatio)) == some (none, none, none)) ""

/-- Part 2: the new form. -/
def newForm (check : Check) : IO Unit := do
  let s : Session :=
    { root := "/w", sidebar := some true, sidebarPt := some 223, infoPt := some 300,
      panelPt := some 163, splitRatio := some (377, 879), panelVisible := true,
      tabs := #[{ path := "/w/a.lean" }] }
  let t := s.toText
  check "session: the new form writes points and the split's ratio, no cell key"
    (!hasOldKey t && (t.splitOn "sidebarWidthPt = 223\n").length == 2 &&
      (t.splitOn "splitRatio = 377 879\n").length == 2 && Session.ofText t == some s) t
  check "session: a ratio without both widths, or with a zero, is not read"
    ((Session.ofText "version = 1\nroot = /r\nsplitRatio = 0 5\n").bind (·.splitRatio) == none &&
      (Session.ofText "version = 1\nroot = /r\nsplitRatio = 0 0\n").bind (·.splitRatio) == none &&
      (Session.ofText "version = 1\nroot = /r\nsplitRatio = 7\n").bind (·.splitRatio) == none) ""
  -- a session file whose split has zero sizes (`0 0`, a zero right group) restored into a split:
  -- the groups are an even split, the same after the window grows
  let s0 := PixelHitPath.run1 (PixelHitPath.scene 1440 900 #["/w/a.lean", "/w/b.lean"]) .splitEditor
  let even := PointLayout.groups s0
  let mut got : Array (Nat × Nat) := #[]
  for txt in ["splitRatio = 0 0\n", "splitWidthPt = 0\n", "splitWidth = 0\n"] do
    match Session.ofText s!"version = 1\nroot = /w\n{txt}" with
    | some x =>
      let f := PixelHitPath.settle (s0.applySessionPrefs x)
      got := got.push (PointLayout.groups f)
    | none => got := got.push (0, 0)
  check "session: a session file with zero split sizes restores an even split"
    (got.all (· == even) && even.1 == even.2) s!"{got} want {even}"

/-- Part 3: the split's ratio. -/
def ratio (check : Check) : IO Unit := do
  -- the GUI: drag the split's border to give the left group 377 points
  let s0 := PixelHitPath.run1 (PixelHitPath.scene 1440 900 #["/w/a.lean", "/w/b.lean"]) .splitEditor
  let x0 := (PointLayout.px s0).splitX - (PointLayout.groups s0).1
  let s1 := PixelHitPath.settle { s0.sashDragTo .splitBorder (x0 + 377) with sash? := none }
  let (l1, r1) := PointLayout.groups s1
  let sess := Session.ofState s1
  check "session: a GUI split saves its groups' proportions"
    (s1.isSplit && l1 == 377 && (sess.bind (·.splitRatio)) == some (l1, r1) &&
      (sess.bind (·.splitPt)) == none) s!"{l1} {r1} {repr (sess.map (·.splitRatio))}"
  -- restored into a narrower window: the ratio, not the right group's width
  let f0 := PixelHitPath.run1 (PixelHitPath.scene 1200 800 #["/w/a.lean", "/w/b.lean"]) .splitEditor
  let f1 := match sess.bind fun x => Session.ofText x.toText with
    | some x => PixelHitPath.settle (f0.applySessionPrefs x)
    | none => f0
  let (l2, r2) := PointLayout.groups f1
  check "session: … restored into a 1200-point window, the groups keep the ratio 377 : 803 \
      (300 : 640)"
    (f1.prefs.splitProp == some (l1, r1) && r1 == 803 && (l2, r2) == (300, 640) &&
      ((l2 * r1 : Int) - (r2 * l1 : Int)).natAbs ≤ l1 + r1)
    s!"{l2} {r2} prop {f1.prefs.splitProp}"
  -- the terminal: its split as drawn, back at its right group's width
  let t0 := { term with docs := #[{ doc := { path := "/Users/me/proj/A.lean" } },
                                  { doc := { path := "/Users/me/proj/B.lean" } }],
                        active := 1, prefs := { term.prefs with splitWidth := 47 } }
  let t1 := (t0.moveTabToOther 1).1
  let ts := Session.ofState t1
  let t2 := ts.map fun x => term.applySessionPrefs x
  check "session: a terminal split saves the ratio it draws and comes back at its 47 columns"
    (t1.isSplit && !(layout t1).splitBorder.isEmpty &&
      (ts.bind (·.splitRatio)).map (·.2) == some (Session.splitPtOfCols 47) &&
      (t2.map (·.prefs.splitWidth)) == some 47)
    s!"{repr (ts.map (·.splitRatio))} {t2.map (·.prefs.splitWidth)}"

/-- Part 4: the points are the truth. -/
def pointsFirst (check : Check) : IO Unit := do
  let sess : Session := { root := "/w", sidebar := some true, sidebarPt := some 223 }
  -- a zoomed editor font: cells half as wide again
  let z0 := PixelHitPath.scene 1440 900 #["/w/a.lean"] (cw := 1083) (ch := 2700)
  let z1 := PixelHitPath.settle (z0.applySessionPrefs sess)
  check "session: restored at another cell size, the side bar keeps its 223 points and its cells \
      follow"
    (z1.prefs.sidebarPt == 223 && PointLayout.sideW z1 == 223 &&
      z1.prefs.sidebarWidth == (223 * 100 + 1083 / 2) / 1083)
    s!"{z1.prefs.sidebarPt} {PointLayout.sideW z1} {z1.prefs.sidebarWidth}"
  -- read at start, before the window's geometry: the cells at the terminal's cell (722), then the
  -- first frame at the GUI's 7-point cell (36 cells of 7 points, 35 of 7.22)
  let w0 := PixelHitPath.scene 1043 760 #["/w/a.lean"] (cw := 700)
  let w1 := { w0 with pxGeom := none }.applySessionPrefs { sess with sidebarPt := some 252 }
  let w2 := PixelHitPath.settle { w1 with pxGeom := w0.pxGeom }
  check "session: restored before the window's geometry is known, the side bar keeps its 252 \
      points (36 cells of 7 points)"
    (w2.prefs.sidebarPt == 252 && PointLayout.sideW w2 == 252 && w2.prefs.sidebarWidth == 36)
    s!"{w2.prefs.sidebarPt} {PointLayout.sideW w2} {w2.prefs.sidebarWidth}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  oldForm check
  newForm check
  ratio check
  pointsFirst check

end SessionPoints
