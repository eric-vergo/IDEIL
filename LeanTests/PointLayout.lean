/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.ResizeScroll
import LeanTests.TrustPrompt
import LeanTests.Support.Events
import LeanTests.Support.Check
import LeanTests.Support.Fixtures
import Ideil.UI.Layout.Points

/-!
# The GUI's point-first layout

Run from `LeanTests/Gui.lean`'s `main` (`docs/design/split-view-layout.md`). With pixel
chrome the panes are laid out in points by VS Code's split views (`Ideil/UI/Layout/Points.lean`)
and the cell grid is derived from them. Checked here through the stub shell's own frames
(`IdeilGui.step`: the window's size read, the grid derived, the reducer's `.resize`, the pane
sizes kept) and through mouse events in window points, as a pointer sends them:

1. **a resize keeps the text where it is**: the window's right edge dragged from 1500 to 600
   points in 10-point steps, the caret at column 5 and at column 200: document column 0 stays at
   the same x and the side bar keeps its width in every frame;
2. **who gives way**: with two editor groups and a 300-point side bar (the setup of the VS Code
   measurement) the side bar keeps its width until the editor part is at its minimum (two groups
   of 220 points), then gives way down to 170; below that the panes overflow the window and
   nothing is hidden; the groups keep their ratio; when the window grows again the editor takes
   the room; with the infoview the side bar gives way first, then the infoview;
3. **sash drags**: the side bar's (its minimum, its snap, back again in the same drag), the
   infoview's (no snap), the panel's, the split's (the ratio saved, kept by a resize); every sash
   pressed anywhere on it moves by the pointer's travel from the press (VS Code's); the panel's
   automatic height is a third of the window, a height set by hand and a session's are kept;
4. **the cells follow the points**: every pane's cells fit in its points with less than a cell
   to spare, at three cell sizes; a zoom keeps the panes' points;
5. **narrow windows**: every pane is shown at 640 points, a split is never refused;
6. **a function of the state and a size**: `PxFrame.sized` lays a state out for any rectangle,
   whatever grid the state carries;
7. **the trust banner**: the cards start under it and their rows fit;
8. **the shortcut**: a split view that is laid out already is not laid out again
   (`SplitView.laidOut`), and that gives what `SplitView.layout` gives.

It also prints what one layout costs (`timing`).
-/

namespace PointLayout

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-! ## The shell -/

/-- The stub shell showing `st` after its first frames in a `w × h` point window (200 %). -/
def shellAt (w h : Nat) (st : State) : IO (Stub.Rec × Backend × Shell) := do
  let (r, b) ← PixelChrome.pxShell w h
  let some sh ← IdeilGui.step b {} { st := { st with pxGeom := none } }
    | throw (IO.userError "the shell quit")
  let some sh ← IdeilGui.step b {} sh | throw (IO.userError "the shell quit")
  discard <| Stub.take r
  return (r, b, sh)

/-- One step of the loop with the events `es` and the pointer events `ms`, then one more (the
grid follows a layout that an event changed in the next step, as in the app). -/
def stepWith (r : Stub.Rec) (b : Backend) (sh : Shell) (es : Array Event := #[])
    (ms : Array Mouse := #[]) : IO Shell := do
  r.events.set es
  r.mouseRef.set ms
  let some sh ← IdeilGui.step b {} sh | throw (IO.userError "the shell quit")
  let some sh ← IdeilGui.step b {} sh | throw (IO.userError "the shell quit")
  discard <| Stub.take r
  return sh

/-- The window resized to `w × h` points and one step of the loop run: the frame the app draws
for the new size. -/
def resizeStep (r : Stub.Rec) (b : Backend) (sh : Shell) (w h : Nat) : IO Shell := do
  r.pixRef.set (w * 2, h * 2)
  r.events.set #[]
  let some sh ← IdeilGui.step b {} sh | throw (IO.userError "the shell quit")
  discard <| Stub.take r
  return sh

/-- The window dragged through the widths `ws` (height `h`), one frame each; every frame's
state with its width. -/
def dragWidths (r : Stub.Rec) (b : Backend) (sh : Shell) (ws : List Nat) (h : Nat) :
    IO (List (Nat × State) × Shell) := do
  let mut sh := sh
  let mut out := []
  for w in ws do
    sh ← resizeStep r b sh w h
    out := out ++ [(w, sh.st)]
  return (out, sh)

/-- A command through the shell. -/
def run1 (r : Stub.Rec) (b : Backend) (sh : Shell) (c : Command) : IO Shell :=
  stepWith r b sh #[.app (.command c)]

/-- A pointer event at the window point `(x, y)`. -/
def at_ (k : MouseKind) (x y : Nat) : Mouse :=
  { kind := k, button := .left, col := 0, row := 0, pt := some (x, y) }

/-- A press at `(x0, y0)` and a drag through the points `to`, the button still down. -/
def dragFrom (r : Stub.Rec) (b : Backend) (sh : Shell) (x0 y0 : Nat) (to : List (Nat × Nat)) :
    IO Shell := do
  let mut sh ← stepWith r b sh #[] #[at_ .press x0 y0]
  for (x, y) in to do
    sh ← stepWith r b sh #[] #[at_ .drag x y]
  return sh

/-- The button released at `(x, y)`. -/
def release (r : Stub.Rec) (b : Backend) (sh : Shell) (x y : Nat) : IO Shell :=
  stepWith r b sh #[] #[at_ .release x y]

/-! ## What a frame shows -/

/-- The composed layout of `s` (the default one without pixel chrome). -/
def px (s : State) : PxLayout := (layout s).px.getD default

/-- The side bar card's width in points (0: hidden). -/
def sideW (s : State) : Nat := (px s).sidebar.w

/-- The editor part's width in points: the editor card less the infoview. -/
def editorW (s : State) : Nat := (layout s).editorPt

/-- The infoview's width in points (0: hidden). -/
def infoW (s : State) : Nat := (layout s).infoPt

/-- The widths of the left and the right editor group in points (the right one with its
border). -/
def groups (s : State) : Nat × Nat :=
  let p := px s
  (p.splitRoom - min p.splitRoom p.splitRightPt, p.splitRightPt)

/-- The right edge of the editor card (with the infoview in it). -/
def cardRight (s : State) : Nat := (px s).editor.x + (px s).editor.w

/-- The window widths from `a` to `b` in steps of 10 points, without `a`. -/
def steps (a b : Nat) : List Nat :=
  if a ≥ b then (List.range ((a - b) / 10)).map fun i => a - 10 * (i + 1)
  else (List.range ((b - a) / 10)).map fun i => a + 10 * (i + 1)

/-- The first frame of `frames` where `ok` fails, for a check's detail. -/
def firstBad (frames : List (Nat × State)) (ok : Nat → State → Bool) : String :=
  match frames.find? (fun (w, s) => !ok w s) with
  | none => ""
  | some (w, s) =>
    s!"at {w}: side {sideW s} editor {editorW s} info {infoW s} groups {groups s} \
      x {ResizeScroll.contentX s} scroll {s.scrollCol}"

/-- The activity bar's view: 48 points. -/
def act : Nat := Layout.Points.actPt

/-! ## 1. A resize keeps the text where it is -/

/-- The right edge dragged from 1500 to 600 points with the caret at column `col`. -/
def resizeText (check : Check) (col : Nat) : IO Unit := do
  let (r, b, sh) ← shellAt 1500 900 (ResizeScroll.wide 1500 900 0 col)
  let s0 := sh.st
  let (frames, sh) ← dragWidths r b sh (steps 1500 600) 900
  let ok (w : Nat) (s : State) : Bool :=
    ResizeScroll.contentX s == ResizeScroll.contentX s0 && s.scrollCol == s0.scrollCol &&
      sideW s == sideW s0 && (px s).editor.x == (px s0).editor.x &&
      cardRight s + VsM.gap == w
  check s!"point layout: 1500 → 600 pt, the caret at column {col}: the text's x moves 0 pt and \
      the side bar keeps its width in every frame"
    (frames.length == 90 && sideW s0 > 0 && (col < 100 || s0.scrollCol > 0) &&
      frames.all fun (w, s) => ok w s)
    (firstBad frames ok)
  let (back, _) ← dragWidths r b sh (steps 600 1500) 900
  check s!"point layout: … and back to 1500 pt, the caret at column {col}: still 0 pt"
    (back.all (fun (w, s) => ok w s) &&
      (back.getLast?.map fun (_, s) => layout s == layout s0) == some true)
    (firstBad back ok)

/-! ## 2. Who gives way -/

/-- The side bar's sash dragged so that the card is `pt` wide: pressed on the sash and moved by
the difference (a sash follows the pointer's travel from the press). -/
def sideBarTo (r : Stub.Rec) (b : Backend) (sh : Shell) (pt : Nat) : IO Shell := do
  let p := px sh.st
  let y := p.sidebar.y + p.sidebar.h / 2
  let x0 := p.sidebar.x + p.sidebar.w + 1
  let sh ← dragFrom r b sh x0 y [(x0 + pt - p.sidebar.w, y)]
  release r b sh (x0 + pt - p.sidebar.w) y

/-- Two groups and a 300-point side bar: the side bar keeps its width until the editor part is
at its two groups' minimum, then gives way to 170; then the panes overflow. -/
def giveWay (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1500 900 #["/w/a.lean", "/w/b.lean"] (dpi := 100)
  let (r, b, sh) ← shellAt 1500 900 g
  let sh ← run1 r b sh .splitEditor
  let sh ← sideBarTo r b sh 300
  let s0 := sh.st
  check "point layout: two groups, the side bar dragged to 300 pt"
    (s0.isSplit && sideW s0 == 300 && (groups s0).1 + (groups s0).2 + 2 == editorW s0)
    s!"side {sideW s0} groups {groups s0} editor {editorW s0}"
  -- the editor part's minimum: two groups of 220 points and the card's two borders
  let edMin := 2 * SplitView.Part.editorMinW + 2
  let fixed := act + VsM.gap + VsM.gap
  let atMin := fixed + 300 + edMin
  let at170 := fixed + SplitView.Part.sideBarMin + edMin
  let (frames, sh) ← dragWidths r b sh (steps 1500 600) 900
  let ok (w : Nat) (s : State) : Bool :=
    s.prefs.sidebar && s.isSplit && !(layout s).splitBorder.isEmpty &&
    (if w ≥ atMin then sideW s == 300 && editorW s == w - fixed - 300
     else if w ≥ at170 then editorW s == edMin && sideW s == w - fixed - edMin
     else editorW s == edMin && sideW s == 170 && cardRight s + VsM.gap == at170) &&
    (groups s).1 ≥ 220 && (groups s).2 ≥ 220
  check s!"point layout: 1500 → 600 pt, two groups: the side bar keeps 300 pt until the editor \
      part is at its minimum ({atMin} pt of window), gives way to 170 ({at170} pt), then the \
      panes overflow; nothing is hidden, no group under 220 pt"
    (atMin == 798 && at170 == 668 && frames.all fun (w, s) => ok w s) (firstBad frames ok)
  -- the split is proportional: the right group's left edge moves at half the drag
  let xs := (frames.filter (·.1 ≥ atMin)).map fun (_, s) => (px s).splitX
  let moves := (xs.zip (xs.drop 1)).map fun (a, c) => a - c
  check "point layout: … the even split stays even: its border moves 5 pt (± 1) a 10-pt step"
    (moves.length > 60 && moves.all fun d => 4 ≤ d && d ≤ 6) s!"{moves.eraseDups}"
  check "point layout: … and the groups differ by at most a point in every frame"
    ((frames.filter (·.1 ≥ atMin)).all fun (_, s) =>
      let (a, c) := groups s; a ≤ c + 1 && c ≤ a + 1) ""
  -- growing back: the side bar stays as narrow as it became, the editor part takes the room
  let (back, _) ← dragWidths r b sh (steps 600 1500) 900
  let okBack (w : Nat) (s : State) : Bool :=
    sideW s == 170 && (if w ≥ at170 then editorW s == w - fixed - 170 else editorW s == edMin)
  check "point layout: … growing back to 1500 pt the side bar keeps its 170 pt and the editor \
      part takes the room (VS Code's views keep their sizes)"
    (back.all fun (w, s) => okBack w s) (firstBad back okBack)

/-- With the infoview: the side bar gives way first, then the infoview, each to its 170. -/
def giveWayInfo (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1500 900 #["/w/a.lean"] (dpi := 100)
  let (r, b, sh) ← shellAt 1500 900 g
  let sh ← run1 r b sh .toggleInfoview
  let s0 := sh.st
  let (side, info) := (sideW s0, infoW s0)
  -- the editor part beside the infoview: one group of 220 points and its left border
  let edMin := SplitView.Part.editorMinW + 1
  let fixed := act + VsM.gap + VsM.gap
  let atMin := fixed + side + info + edMin
  let side170 := fixed + 170 + info + edMin
  let info170 := fixed + 170 + 170 + edMin
  let (frames, _) ← dragWidths r b sh (steps 1500 560) 900
  let ok (w : Nat) (s : State) : Bool :=
    s.prefs.sidebar && s.prefs.infoview &&
    (if w ≥ atMin then sideW s == side && infoW s == info && editorW s == w - fixed - side - info
     else if w ≥ side170 then infoW s == info && editorW s == edMin &&
       sideW s == w - fixed - info - edMin
     else if w ≥ info170 then sideW s == 170 && editorW s == edMin &&
       infoW s == w - fixed - 170 - edMin
     else sideW s == 170 && infoW s == 170 && editorW s == edMin &&
       cardRight s + VsM.gap == info170)
  check s!"point layout: 1500 → 560 pt with the infoview: both keep their widths ({side}, \
      {info} pt) until the editor part is at its minimum, then the side bar gives way to 170, \
      then the infoview to 170, then the panes overflow"
    (side > 170 && info > 170 && info170 < 640 && frames.all fun (w, s) => ok w s)
    (firstBad frames ok ++ s!" thresholds {atMin} {side170} {info170}")
  let x0 := ResizeScroll.contentX s0
  check "point layout: … and the text's x moves 0 pt while the editor part is above its minimum"
    ((frames.filter (·.1 ≥ atMin)).all fun (_, s) => ResizeScroll.contentX s == x0) ""

/-! ## 3. Sash drags -/

/-- The side bar's sash: follows the pointer, stops at 170, snaps shut and comes back. -/
def sashSide (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"] (dpi := 100)
  let (r, b, sh) ← shellAt 1440 900 g
  let s0 := sh.st
  let p := px s0
  let y := p.sidebar.y + p.sidebar.h / 2
  let x0 := p.sidebar.x + p.sidebar.w + 1
  -- the pointer's x for a side bar `w` points wide: the press's x moved by the difference
  let to (w : Nat) : Nat := x0 + w - sideW s0
  let sh1 ← dragFrom r b sh x0 y [(to 300, y)]
  check "point layout: the side bar's sash follows the pointer (300 pt), the editor part gives \
      the room"
    (sh1.st.drag == some .sidebarBorder && sideW sh1.st == 300 &&
      editorW sh1.st + 300 == editorW s0 + sideW s0 && sh1.st.sash?.isSome)
    s!"side {sideW sh1.st} editor {editorW sh1.st} drag {repr sh1.st.drag}"
  -- below the minimum: 170 while the pointer is less than half of it (85 pt) further left
  let sh2 ← stepWith r b sh1 #[] #[at_ .drag (to (170 - 80)) y]
  check "point layout: … it stops at 170 pt while the pointer is under 85 pt below that"
    (sideW sh2.st == 170 && sh2.st.prefs.sidebar) s!"{sideW sh2.st}"
  let sh3 ← stepWith r b sh2 #[] #[at_ .drag (to (170 - 90)) y]
  check "point layout: … further left it snaps shut: the editor card starts after the activity \
      bar, and the width it had when the drag began is kept for the next time"
    (!sh3.st.prefs.sidebar && sideW sh3.st == 0 && (px sh3.st).editor.x == act + VsM.gap &&
      sh3.st.prefs.sidebarPt == sideW s0)
    s!"shown {sh3.st.prefs.sidebar} pt {sh3.st.prefs.sidebarPt} x {(px sh3.st).editor.x}"
  let sh4 ← stepWith r b sh3 #[] #[at_ .drag (to 250) y]
  check "point layout: … and dragged back in the same drag it opens under the pointer (250 pt)"
    (sh4.st.prefs.sidebar && sideW sh4.st == 250) s!"{sideW sh4.st}"
  -- far right: the editor part keeps its minimum
  let sh5 ← stepWith r b sh4 #[] #[at_ .drag 1400 y]
  check "point layout: … far right it stops where the editor part is at its minimum (222 pt)"
    (editorW sh5.st == 222 && cardRight sh5.st + VsM.gap == 1440) s!"{editorW sh5.st}"
  let sh6 ← release r b sh5 1400 y
  check "point layout: … the release ends the drag and the width stays"
    (sh6.st.drag.isNone && sh6.st.sash?.isNone && sideW sh6.st == sideW sh5.st) ""

/-- The infoview's sash (no snap), the panel's and the split's. -/
def sashOthers (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"] (dpi := 100)
  let (r, b, sh) ← shellAt 1440 900 g
  -- the infoview's border: the first point of its pane
  let sh ← run1 r b sh .toggleInfoview
  let s0 := sh.st
  let ix := (px s0).editor.x + editorW s0
  let y := 400
  let sh1 ← dragFrom r b sh (ix + 1) y [(ix + 1 - 100, y)]
  check "point layout: the infoview's sash follows the pointer (100 pt wider), the editor part \
      gives the room, the side bar stays"
    (sh1.st.drag == some .infoBorder && infoW sh1.st == infoW s0 + 100 &&
      editorW sh1.st + 100 == editorW s0 && sideW sh1.st == sideW s0)
    s!"info {infoW s0} → {infoW sh1.st} drag {repr sh1.st.drag}"
  let right := ix + infoW s0
  let sh2 ← stepWith r b sh1 #[] #[at_ .drag (right - 20) y]
  check "point layout: … to the right it stops at 170 pt and does not snap shut"
    (infoW sh2.st == 170 && sh2.st.prefs.infoview) s!"{infoW sh2.st}"
  let sh ← release r b sh2 (right - 20) y
  let sh ← run1 r b sh .toggleInfoview
  -- the panel's top edge
  let sh ← run1 r b sh .problems
  let s1 := sh.st
  let pn := (px s1).panel
  let sh3 ← dragFrom r b sh (pn.x + 300) (pn.y + 3) [(pn.x + 300, pn.y + 3 - 120)]
  let pn3 := (px sh3.st).panel
  check "point layout: the panel's sash: its top edge follows the pointer (120 pt higher), the \
      editor card gives the room"
    (sh3.st.drag == some .panelHeader && pn3.y + 120 == pn.y && pn3.h == pn.h + 120 &&
      (px sh3.st).editor.h + 120 == (px s1).editor.h)
    s!"{repr pn} → {repr pn3} drag {repr sh3.st.drag}"
  let sh4 ← stepWith r b sh3 #[] #[at_ .drag (pn.x + 300) 40]
  check "point layout: … far up it stops where the editor card is 70 pt high"
    ((px sh4.st).editor.h == SplitView.Part.editorMinH) s!"{(px sh4.st).editor.h}"
  let sh5 ← stepWith r b sh4 #[] #[at_ .drag (pn.x + 300) 860]
  check "point layout: … far down the panel keeps 77 pt"
    ((px sh5.st).panel.h == SplitView.Part.panelMinH) s!"{(px sh5.st).panel.h}"
  let sh ← release r b sh5 (pn.x + 300) 860
  let sh ← run1 r b sh .togglePanel
  -- the split's border
  let sh ← run1 r b sh .splitEditor
  let s2 := sh.st
  let p2 := px s2
  let sh6 ← dragFrom r b sh p2.splitX y [(p2.edX + 400, y)]
  let s6 := sh6.st
  check "point layout: the split's sash follows the pointer: the left group 400 pt, the ratio \
      saved"
    (s6.drag == some .splitBorder && (groups s6).1 == 400 && (px s6).splitX == p2.edX + 400 &&
      s6.prefs.splitProp == some (groups s6))
    s!"{groups s2} → {groups s6} prop {s6.prefs.splitProp} drag {repr s6.drag}"
  let sh7 ← stepWith r b sh6 #[] #[at_ .drag (p2.edX + 100) y]
  check "point layout: … far left the left group keeps 220 pt"
    ((groups sh7.st).1 == 220) s!"{groups sh7.st}"
  let sh8 ← stepWith r b sh7 #[] #[at_ .drag (p2.edX + 400) y]
  let sh ← release r b sh8 (p2.edX + 400) y
  let s8 := sh.st
  -- a resize keeps the dragged ratio, and it is exact again at the starting width
  let (frames, sh) ← dragWidths r b sh (steps 1440 1000) 900
  let ratioOk (s : State) : Bool :=
    let (a, c) := groups s
    let (a0, c0) := groups s8
    -- a : c = a0 : c0 within a point
    a * (a0 + c0) ≤ (a + c) * a0 + (a0 + c0) && (a + c) * a0 ≤ a * (a0 + c0) + (a0 + c0)
  check "point layout: … a dragged ratio (400 : the rest) is kept by a resize, within a point"
    (frames.all fun (_, s) => ratioOk s) s!"{frames.map fun (_, s) => groups s}"
  let (_, sh) ← dragWidths r b sh (steps 1000 1440) 900
  check "point layout: … and is exact again at the starting width"
    (groups sh.st == groups s8) s!"{groups sh.st} vs {groups s8}"

/-! ## 3b. A drag is measured from the press -/

/-- What `size` gains when a press at `(x, y)` that starts a drag of kind `k` is moved by
`(dx, dy)` points; `none` when the press does not start that drag. -/
def travel (r : Stub.Rec) (b : Backend) (sh : Shell) (k : Drag) (x y : Nat) (dx dy : Int)
    (size : State → Nat) : IO (Option Int) := do
  let sh1 ← stepWith r b sh #[] #[at_ .press x y]
  if sh1.st.drag != some k then return none
  let sh2 ← stepWith r b sh1 #[] #[at_ .drag (x + dx).toNat (y + dy).toNat]
  discard <| release r b sh2 (x + dx).toNat (y + dy).toNat
  return some ((size sh2.st : Int) - size sh.st)

/-- Every press within 3 points of `(x, y)` (along `x` when `horiz`) that starts a drag of kind
`k`, moved by `d` points: what `size` gained, per offset. -/
def travels (r : Stub.Rec) (b : Backend) (sh : Shell) (k : Drag) (x y : Nat) (horiz : Bool)
    (d : Int) (size : State → Nat) : IO (List (Int × Int)) := do
  let mut out := []
  for i in [0:7] do
    let o : Int := (i : Int) - 3
    let (px, py) := if horiz then ((x + o).toNat, y) else (x, (y + o).toNat)
    let (dx, dy) := if horiz then (d, 0) else (0, d)
    if let some g ← travel r b sh k px py dx dy size then out := out ++ [(o, g)]
  return out

/-- The four sashes of the three split views (the root row's side bar and infoview borders, the
editor column's panel edge, the groups' border), each pressed at every point of its hit area
within 3 points of its line and moved 40 points: the pane gains exactly the pointer's travel, as
VS Code's sash measures a drag from where the pointer was pressed. -/
def sashFromPress (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"] (dpi := 100)
  let (r, b, sh) ← shellAt 1440 900 g
  let ok (gs : List (Int × Int)) (d : Int) : Bool :=
    gs.length ≥ 2 && gs.all (·.2 == d) && gs.any (·.1 != 0)
  let p := px sh.st
  let y := p.sidebar.y + p.sidebar.h / 2
  let gs ← travels r b sh .sidebarBorder (p.sidebar.x + p.sidebar.w + 1) y true 40 sideW
  check "point layout: the side bar's sash pressed anywhere on it and moved 40 pt: the side bar \
      grows 40 pt" (ok gs 40) s!"{gs}"
  let sh ← run1 r b sh .toggleInfoview
  let ix := (px sh.st).editor.x + editorW sh.st
  let gs ← travels r b sh .infoBorder (ix + 1) 400 true (-40) infoW
  check "point layout: the infoview's sash pressed anywhere on it and moved 40 pt left: the \
      infoview grows 40 pt" (ok gs 40) s!"{gs}"
  let sh ← run1 r b sh .toggleInfoview
  let sh ← run1 r b sh .problems
  let pn := (px sh.st).panel
  let gs ← travels r b sh .panelHeader (pn.x + 300) (pn.y + 3) false (-40) fun s => (px s).panel.h
  check "point layout: the panel's edge pressed anywhere on it and moved 40 pt up: the panel \
      grows 40 pt" (ok gs 40) s!"{gs}"
  let sh ← run1 r b sh .togglePanel
  let sh ← run1 r b sh .splitEditor
  let gs ← travels r b sh .splitBorder (px sh.st).splitX 400 true 40 fun s => (groups s).1
  check "point layout: the groups' sash pressed anywhere on it and moved 40 pt: the left group \
      grows 40 pt" (ok gs 40) s!"{gs}"

/-- The panel's automatic height is a third of the window (VS Code's first panel size), at every
window height; a height the user set is kept, and an old session's `panelRows` still loads. -/
def panelThird (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"] (dpi := 100)
  let (r, b, sh) ← shellAt 1440 900 g
  let sh ← run1 r b sh .problems
  let h900 := (px sh.st).panel.h
  let (r6, b6, sh6) ← shellAt 1440 600 (PixelChrome.guiDocs 1440 600 #["/w/a.lean"] (dpi := 100))
  let sh6 ← run1 r6 b6 sh6 .problems
  let h600 := (px sh6.st).panel.h
  check "point layout: the panel's automatic height is a third of the window (300 pt of 900, \
      200 pt of 600)" (h900 == 300 && h600 == 200 && sh.st.prefs.panelRows.isNone)
    s!"{h900} {h600}"
  -- VS Code takes the third once, when the layout is made, and keeps it while the window changes
  let (rA, bA, shA) ← shellAt 1440 900 g
  let shA ← run1 rA bA shA .problems
  let shS ← resizeStep rA bA shA 1440 700
  let shS ← resizeStep rA bA shS 1440 700
  let shG ← resizeStep rA bA shS 1440 1100
  let shG ← resizeStep rA bA shG 1440 1100
  check "point layout: … taken once: the automatic height stays 300 pt when the window becomes \
      700 and then 1100 pt high, and it is not saved"
    ((px shS.st).panel.h == 300 && (px shG.st).panel.h == 300 && shG.st.prefs.panelRows.isNone &&
      shG.st.uiConfig.panelRows.isNone && shG.st.uiConfig.panePts.panel.isNone)
    s!"{(px shS.st).panel.h} {(px shG.st).panel.h} {repr shG.st.uiConfig.panelRows}"
  -- opened only after the window changed: the third of the window the layout was first made in
  let (r7, b7, sh7) ← shellAt 1440 600 (PixelChrome.guiDocs 1440 600 #["/w/a.lean"] (dpi := 100))
  let sh7 ← resizeStep r7 b7 sh7 1440 900
  let sh7 ← resizeStep r7 b7 sh7 1440 900
  let sh7 ← run1 r7 b7 sh7 .problems
  check "point layout: … a panel first opened after the window grew from 600 to 900 pt is 200 pt"
    ((px sh7.st).panel.h == 200) s!"{(px sh7.st).panel.h}"
  let pn := (px sh.st).panel
  let sh1 ← dragFrom r b sh (pn.x + 300) (pn.y + 3) [(pn.x + 300, pn.y + 3 + 60)]
  let sh1 ← release r b sh1 (pn.x + 300) (pn.y + 3 + 60)
  let sh2 ← resizeStep r b sh1 1440 800
  let sh2 ← resizeStep r b sh2 1440 800
  check "point layout: … a height set by a drag (240 pt) is kept when the window changes"
    ((px sh1.st).panel.h == 240 && (px sh2.st).panel.h == 240)
    s!"{(px sh1.st).panel.h} {(px sh2.st).panel.h}"
  -- an older session's height in rows: 8 rows under the header
  let old := { g with prefs := { g.prefs with panelRows := some 8, panelPt := 0 } }
  let (r3, b3, sh3) ← shellAt 1440 900 old
  let sh3 ← run1 r3 b3 sh3 .problems
  check "point layout: … and a session's height in rows still gives that many rows"
    ((px sh3.st).panel.h == 2 + VsM.paneTitleH + 7 * (px sh3.st).geom.cellH / 100 &&
      sh3.st.prefs.panelRows == some 8)
    s!"{(px sh3.st).panel.h}"

/-! ## 4. The cells follow the points -/

/-- Every pane's cells fit in its points with less than a cell to spare. -/
def cellsFit (s : State) : Bool :=
  let l := layout s
  let p := px s
  let cw := p.geom.cellW
  let ch := p.geom.cellH
  -- `n` cells fill `pt` points but for less than one cell
  let fill (n pt unit : Nat) : Bool := n * unit ≤ pt * 100 && pt * 100 < (n + 1) * unit
  let (gl, gr) := groups s
  let cols1 := l.gutter.w + l.text.w
  let cols2 := l.gutter2.w + l.text2.w
  let (colsL, colsR) := if s.activeGroup == 1 then (cols2, cols1) else (cols1, cols2)
  let edOk := if l.splitBorder.isEmpty then
      fill cols1 (l.editorPt - (if l.infoview.isEmpty then 2 else 1)) cw
    else fill colsL gl cw && fill colsR (gr - 1) cw
  let infoOk := l.infoview.isEmpty || fill l.infoview.w l.infoPt cw
  -- the text rows under the tab strip and the breadcrumbs, the card's bottom border below them
  let textRoom := p.editor.y + p.editor.h - 1 - p.textTop
  let rowsOk := fill l.text.h textRoom ch
  -- the panel's body rows under its border and header
  let panelOk := l.panel.isEmpty ||
    fill (l.panel.h - 1) (p.panel.h - (2 + VsM.paneTitleH)) ch
  edOk && infoOk && rowsOk && panelOk && l.status.w == s.cols && l.status.y + 1 == s.rows

/-- The cells of every pane at three cell sizes and a set of window sizes; a zoom. -/
def cells (check : Check) : IO Unit := do
  let mut bad : Array String := #[]
  let mut n := 0
  for (cw, ch) in [(722, 1800), (602, 1500), (842, 2100)] do
    for (w, h) in [(1440, 900), (1203, 777), (997, 641), (640, 420)] do
      let s0 := PixelHitPath.scene w h #["/w/a.lean", "/w/b.lean"] cw ch
      for s in [s0, PixelHitPath.run1 s0 .toggleInfoview, PixelHitPath.run1 s0 .problems,
          PixelHitPath.run1 s0 .splitEditor,
          PixelHitPath.run1 (PixelHitPath.run1 (PixelHitPath.run1 s0 .splitEditor) .problems)
            .toggleInfoview] do
        n := n + 1
        if !cellsFit s then
          bad := bad.push s!"{cw}×{ch} {w}×{h} split {s.isSplit} info {infoW s} \
            panel {(px s).panel.h} grid {s.cols}×{s.rows}"
  check s!"point layout: every pane's cells fit in its points with less than a cell to spare \
      ({n} layouts: three cell sizes, four windows, panes shown and hidden)"
    (n == 60 && bad.isEmpty) s!"{bad.toList.take 4}"
  -- a zoom changes the cell, not the panes' points
  let s := PixelHitPath.run1 (PixelHitPath.run1 (PixelHitPath.run1
    (PixelHitPath.scene 1440 900 #["/w/a.lean", "/w/b.lean"]) .splitEditor) .problems)
    .toggleInfoview
  let zoomed := PixelHitPath.settle { s with pxGeom := s.pxGeom.map fun g =>
    { g with cellW := g.cellW * 15 / 12, cellH := g.cellH * 15 / 12, fontPt := 15 } }
  check "point layout: a zoom keeps every pane's points (side bar, editor part, infoview, the \
      split's border, the panel) and derives fewer cells"
    (sideW zoomed == sideW s && editorW zoomed == editorW s && infoW zoomed == infoW s &&
      (px zoomed).splitX == (px s).splitX && (px zoomed).panel == (px s).panel &&
      zoomed.cols < s.cols && zoomed.rows < s.rows && cellsFit zoomed)
    s!"side {sideW s}/{sideW zoomed} editor {editorW s}/{editorW zoomed} info \
      {infoW s}/{infoW zoomed} split {(px s).splitX}/{(px zoomed).splitX} panel \
      {(px s).panel.h}/{(px zoomed).panel.h} grid {s.cols}×{s.rows}/{zoomed.cols}×{zoomed.rows}"

/-! ## 5. Narrow windows -/

/-- At the smallest window every pane is shown; what does not fit runs past the right edge. -/
def narrow (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 640 420 #["/w/a.lean", "/w/b.lean"] (dpi := 100)
  let (r, b, sh) ← shellAt 640 420 g
  let s0 := sh.st
  check "point layout: 640 pt: the side bar is shown, the editor part takes the rest"
    (sideW s0 > 170 && editorW s0 == 640 - act - sideW s0 - 2 * VsM.gap &&
      cardRight s0 + VsM.gap == 640)
    s!"side {sideW s0} editor {editorW s0}"
  check "point layout: 640 pt: a split is not refused (as VS Code; the terminal refuses under \
      80 editor columns)"
    (s0.splitRefused?.isNone &&
      ({ s0 with pxGeom := none, cols := 70 }).splitRefused?.isSome) ""
  let sh ← run1 r b sh .splitEditor
  let sh ← run1 r b sh .toggleInfoview
  let sh ← run1 r b sh .problems
  let s := sh.st
  let p := px s
  let l := layout s
  check "point layout: 640 pt, two groups, the infoview and the panel: every pane is shown at \
      its minimum or more, and the editor card runs past the window's right edge"
    (s.isSplit && !l.splitBorder.isEmpty && s.prefs.sidebar && sideW s == 170 &&
      (groups s).1 == 220 && (groups s).2 == 220 && infoW s == 170 && !l.infoview.isEmpty &&
      p.panel.h ≥ 77 && p.editor.h ≥ 70 && cardRight s > 640 && p.window.w == 640)
    s!"side {sideW s} groups {groups s} info {infoW s} panel {p.panel.h} editor {repr p.editor}"
  check "point layout: … the grid holds every pane's cells, and the frame composes"
    (cellsFit s && !(screenOf s).chrome.isEmpty && (PxFrame.tiles s).size == 4)
    s!"grid {s.cols}×{s.rows} tiles {(PxFrame.tiles s).map (·.name)}"

/-! ## 6. A function of the state and a size -/

/-- `PxFrame.sized` lays a state out for any rectangle. -/
def pure_ (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"] (dpi := 100)
  let (r, b, sh) ← shellAt 1440 900 g
  let sh ← run1 r b sh .splitEditor
  let sh ← run1 r b sh .problems
  let s := sh.st
  let small := PxFrame.sized s 900 686
  let sh' ← resizeStep r b sh 900 686
  check "point layout: PxFrame.sized 900 × 686 is the layout and the grid of a window resized \
      to that size"
    (layout small == layout sh'.st && (small.cols, small.rows) == (sh'.st.cols, sh'.st.rows) &&
      (px small).window == ⟨0, 0, 900, 686⟩)
    s!"{small.cols}×{small.rows} vs {sh'.st.cols}×{sh'.st.rows}"
  check "point layout: … and its frame is the one that window draws"
    (let a := screenOf small.prepareFrame
     let c := screenOf sh'.st.prepareFrame
     a.cells == c.cells && a.chrome == c.chrome && a.tiles == c.tiles) ""
  check "point layout: the layout does not read the grid the state carries"
    (let other := PxFrame.sized { s with cols := 7, rows := 3 } 900 686
     layout { s with cols := 7, rows := 3 } == layout s && layout other == layout small &&
      (other.cols, other.rows) == (small.cols, small.rows)) ""
  check "point layout: without pixel chrome `sized` changes nothing (the terminal's cells)"
    (let t := PxFrame.sized { s with pxGeom := none } 900 686
     t.pxGeom.isNone && (t.cols, t.rows) == (s.cols, s.rows)) ""

/-! ## 7. The trust banner -/

/-- The cards start under the banner; the side bar's and the editor's rows fit their cards. -/
def banner (check : Check) : IO Unit := do
  let s0 := PixelHitPath.scene 1280 800 #["/w/proj/A.lean"]
  let plain := PixelHitPath.settle s0
  let s0 := { s0 with tree := FileTree.ofRoot "/w/proj" "/", trust := { enabled := true } }
  let (s, _) := LeanTests.TrustPrompt.answered
    (PixelHitPath.settle (LeanTests.Support.evs s0 [.focus false]).1)
  let (s, _) := LeanTests.TrustPrompt.pressButton s "Stay restricted"
  let s := PixelHitPath.settle s
  let l := layout s
  let p := px s
  let q := px plain
  check "point layout: the trust banner: a row of the grid under the command bar, 26 pt of the \
      window; every card starts 26 pt lower and ends where it did"
    (!l.banner.isEmpty && l.banner.y == l.commandBar.y + 1 && l.tabBar.y == l.banner.y + 1 &&
      p.banner == ⟨0, VsM.titleH, 1280, VsM.bannerH⟩ &&
      p.editor.y == q.editor.y + VsM.bannerH && p.sidebar.y == q.sidebar.y + VsM.bannerH &&
      p.editor.y + p.editor.h == q.editor.y + q.editor.h &&
      p.sidebar.y + p.sidebar.h == q.sidebar.y + q.sidebar.h && p.editor.x == q.editor.x)
    s!"{repr p.banner} editor {repr p.editor} vs {repr q.editor}"
  check "point layout: … the editor's rows fit its shorter card, the grid has the banner's row"
    (cellsFit s && l.text.h < (layout plain).text.h && LeanTests.Support.tilesFit p) ""
  -- the side bar's 22-point rows end inside its card
  let top := p.sidebar.y + 2 + VsM.paneTitleH + 12
  check "point layout: … the side bar's rows end inside its card"
    (l.sidebar.h > 0 && top + l.sidebar.h * VsM.rowH ≤ p.sidebar.y + p.sidebar.h &&
      l.sidebar.h < (layout plain).sidebar.h)
    s!"rows {l.sidebar.h} (without the banner {(layout plain).sidebar.h}) card {repr p.sidebar}"

/-! ## 8. The shortcut -/

/-- `SplitView.laidOut` skips `SplitView.layout` for a split view that is laid out already;
over a grid of inputs the three split views it gives are the ones `SplitView.layout` gives. -/
def shortcut (check : Check) : IO Unit := do
  let mut n := 0
  let mut same := 0
  let mut bad : Array String := #[]
  for k in List.range 60 do
    let w := 300 + 29 * k
    for (side, sideShown) in [(0, false), (150, true), (170, true), (202, true), (700, true)] do
      for (info, infoShown) in [(0, false), (120, true), (289, true)] do
        for split in [Layout.Points.Split.one, .even, .ratio 400 700, .right 500,
            .ratio 571 571] do
          let i : Layout.Points.Input :=
            { winW := w, top := 32, bottom := 300 + w / 3, side, sideShown, info, infoShown,
              split, panel := 199, panelShown := k % 2 == 0 }
          n := n + 1
          let r := Layout.Points.rowOf i
          let room := Layout.Points.groupRoom i (Layout.Points.sizeAt (Layout.Points.row i) 3)
          let h := i.bottom - min i.bottom i.top
          let c := Layout.Points.columnOf i h
          let okGroups := match Layout.Points.proportionsOf i.split room with
            | none => true
            | some (l, rt) =>
              Layout.Points.groups l rt room == (Layout.Points.groupsOf l rt).layout room
          if r.layout w == r then same := same + 1
          if !(Layout.Points.row i == r.layout w && Layout.Points.column i == c.layout h &&
              okGroups) then
            bad := bad.push s!"{w} side {side} {sideShown} info {info} {infoShown} {repr split}"
  check s!"point layout: the shortcut for a split view that is laid out already gives what \
      SplitView.layout gives ({n} inputs)"
    (bad.isEmpty && n == 4500 && same > n / 5 && same < n * 4 / 5)
    s!"{bad.toList.take 3} (the layout changes nothing in {same} of {n})"

/-! ## The layout's cost -/

/-- Prints what one `layout` costs (two groups, the panel and the infoview at 1440 × 900 points):
with every pane at the size the last layout gave it, and in a window 500 points narrower before
the sizes are synced, where the split views hand the difference out. Not a check: the frame's
budget is measured by the frame traces. -/
def timing : IO Unit := do
  let s := PixelHitPath.run1 (PixelHitPath.run1 (PixelHitPath.run1
    (PixelHitPath.scene 1440 900 #["/w/a.lean", "/w/b.lean"]) .splitEditor) .problems)
    .toggleInfoview
  let narrow := { s with pxGeom := s.pxGeom.map fun g => { g with winW := 940 } }
  -- (the argument keeps the work in the loop)
  let v (t : State) (i : Nat) : State :=
    { t with nowMs := t.nowMs + (if i == 1000000000 then 1 else 0) }
  let fits ← PixelHitPath.perCall 2000 fun i => (layout (v s i)).status.w
  let gives ← PixelHitPath.perCall 2000 fun i => (layout (v narrow i)).status.w
  LeanTests.Support.say note!"point layout: one layout {fits.usText} µs when every pane keeps \
    its size, {gives.usText} µs when panes give way (1440 × 900 pt, split, panel, infoview)"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  timing
  resizeText check 5
  resizeText check 200
  giveWay check
  giveWayInfo check
  sashSide check
  sashOthers check
  sashFromPress check
  panelThird check
  cells check
  narrow check
  pure_ check
  banner check
  shortcut check

end PointLayout
