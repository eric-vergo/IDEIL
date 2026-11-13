/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.SplitView
import LeanTests.Support.Check

/-!
# The split view: VS Code's layout of a row or a column of panes

Run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP7-FE8-point-first.md`).

1. The workbench row on a window resize, the two cases the resize traces measured
   (`docs/qa/round8/resize-scroll/README.md`, "What still moves"): from 1500 to 400 points in
   10-point steps the side bar keeps its 196 points and the editor's left edge stays put until
   the editor is at its 220-point minimum; then the side bar shrinks to 170; below that the
   views overflow (`layout`, as Code-OSS) or the side bar is hidden and comes back
   (`layoutFit`). With the infoview shown, both Low views keep their widths.
2. Two editor groups (a proportional split nested in the row): the right group's left edge moves
   at half the drag (the split's ratio is kept), never jumps, and never falls onto the left
   group's place; the row's editor minimum is the groups' (440), so the side bar gives way
   before a group goes under 220. A ratio the user dragged survives a resize and comes back
   exactly.
3. Sash drags: limits, snap past half the minimum, the cached size, showing a hidden view by
   dragging; hide and show; `resizeView`; `distributeViewSizes`.
4. Properties over generated split views (a fixed seed): every view within its limits; the
   sizes sum to the container whenever the limits allow; a resize changes only the High view
   while it stays within its limits; a layout to `s'` and back to `s` returns the first sizes
   when nothing was clamped; a proportional layout depends only on the saved proportions; a
   sash drag keeps the content and moves by the delta it applies.
-/

namespace SplitViewTests

open Ideil.UI
open Ideil.UI.SplitView
open LeanTests.Support (Check)

/-- The activity bar's width in these tables. -/
def actW : Nat := 48

/-- The workbench row at window `win`: activity bar, side bar of `side` (hidden at 0), editor,
infoview of `info` (hidden at 0); the editor's minimum `edMin` (a nested split's). -/
def row (win side : Nat) (info : Nat := 0) (edMin : Nat := 0) : SplitView :=
  let ed := win - actW - side - info
  { size := win, items := [
      { view := Part.activityBar actW, size := actW },
      if side == 0 then { view := Part.sideBar, visible := false, cachedSize := some 196 }
      else { view := Part.sideBar, size := side },
      { view := Part.editorW edMin, size := ed },
      if info == 0 then { view := Part.infoview, visible := false, cachedSize := some 280 }
      else { view := Part.infoview, size := info }] }

/-- The window widths from `a` down to `b` (or up), in steps of 10. -/
def steps (a b : Nat) : List Nat :=
  if a ≥ b then (List.range ((a - b) / 10 + 1)).map (a - 10 * ·)
  else (List.range ((b - a) / 10 + 1)).map (a + 10 * ·)

/-- Lay `sv` out at each width in turn (a live resize); every intermediate split view. -/
def drag (sv : SplitView) (ws : List Nat) (fit := false) : List (Nat × SplitView) :=
  (ws.foldl (init := (sv, [])) fun (cur, acc) w =>
    let nxt := if fit then cur.layoutFit w else cur.layout w
    (nxt, acc ++ [(w, nxt)])).2

/-- The size of view `i`. -/
def sz (sv : SplitView) (i : Nat) : Nat := sv.sizes.getD i 0

/-- The offset of view `i`. -/
def off (sv : SplitView) (i : Nat) : Nat := sv.offsets.getD i 0

/-- The first failing width of a run, for the detail. -/
def firstBad (run : List (Nat × SplitView)) (ok : Nat → SplitView → Bool) : String :=
  match run.find? (fun (w, sv) => !ok w sv) with
  | none => ""
  | some (w, sv) => s!"at {w}: sizes {sv.sizes} visible {sv.items.map (·.visible)}"

/-- Part 1: the workbench row on a window resize. -/
def rowResize (check : Check) : IO Unit := do
  let r0 := row 1500 196
  let down := drag r0 (steps 1500 600)
  let ok1 (w : Nat) (sv : SplitView) : Bool :=
    sz sv 1 == 196 && off sv 2 == actW + 196 && sz sv 2 == w - actW - 196 &&
      sv.contentSize == w
  check "split view: row 1500 → 600 pt: side bar 196 pt, editor x 244 pt in every step"
    (down.all fun (w, sv) => ok1 w sv) (firstBad down ok1)
  -- on down to 400: the editor reaches 220 at 464, then the side bar gives way to 170 at 438
  let low := drag (down.getLast?.map (·.2) |>.getD r0) (steps 590 400)
  let ok2 (w : Nat) (sv : SplitView) : Bool :=
    if w ≥ 464 then sz sv 1 == 196 && sz sv 2 == w - 244
    else if w ≥ 438 then sz sv 2 == 220 && sz sv 1 == w - actW - 220
    else sz sv 2 == 220 && sz sv 1 == 170 && sv.contentSize == 438
  check "split view: … to 400 pt: the side bar keeps 196 until the editor is at 220, then 170; \
      then the views overflow (Code-OSS's layout never hides)"
    (low.all fun (w, sv) => ok2 w sv) (firstBad low ok2)
  -- the same run with `layoutFit`: under 438 the side bar is hidden, then comes back
  let fitDown := drag r0 (steps 1500 400) (fit := true)
  let ok3 (w : Nat) (sv : SplitView) : Bool :=
    if w ≥ 438 then ok2 w sv && (sv.items.getD 1 default).visible
    else !(sv.items.getD 1 default).visible && (sv.items.getD 1 default).fitHidden &&
      sz sv 2 == w - actW && sv.contentSize == w
  check "split view: layoutFit: under 438 pt the side bar is hidden and the editor takes its room"
    (fitDown.all fun (w, sv) => ok3 w sv) (firstBad fitDown ok3)
  let fitUp := drag (fitDown.getLast?.map (·.2) |>.getD r0) (steps 410 1500) (fit := true)
  let side (sv : SplitView) := sv.items.getD 1 default
  let ok4 (w : Nat) (sv : SplitView) : Bool :=
    if w < 438 then !(side sv).visible && sz sv 2 == w - actW
    else (side sv).visible && sz sv 1 ≥ 170 && sz sv 2 ≥ 220 && sv.contentSize == w &&
      off sv 2 == actW + sz sv 1
  let back := fitUp.find? (fun (w, _) => w == 440) |>.map (·.2)
  check "split view: layoutFit: growing back, the side bar returns at 438 pt with the width it \
      had, and keeps it (the editor takes the growth)"
    (fitUp.all (fun (w, sv) => ok4 w sv) && (back.map (sz · 1)) == some 172 &&
      (fitUp.getLast?.map (sz ·.2 1)) == some 172)
    (firstBad fitUp ok4 ++ s!" back {back.map (·.sizes)}")
  -- the infoview shown: both Low views keep their widths while the editor is above 220
  let ri := drag (row 1500 196 280) (steps 1500 800)
  let ok5 (w : Nat) (sv : SplitView) : Bool :=
    sz sv 1 == 196 && sz sv 3 == 280 && off sv 2 == 244 && sz sv 2 == w - 244 - 280
  check "split view: with the infoview, 1500 → 800 pt: side bar 196, infoview 280, editor x 244"
    (ri.all fun (w, sv) => ok5 w sv) (firstBad ri ok5)
  -- below the editor's minimum the side bar gives way before the infoview (Code-OSS's order)
  let riLow := drag (row 800 196 280) (steps 800 680)
  let at680 := riLow.getLast?.map (·.2.sizes)
  check "split view: with the infoview, to 680 pt: editor 220, then the side bar gives way first"
    (at680 == some [48, 170, 220, 242]) s!"{at680}"
  -- growing: the editor (High) takes every point; the Low views do not move
  let up := drag r0 (steps 1500 2000)
  check "split view: row 1500 → 2000 pt: the editor takes the growth, side bar 196"
    (up.all fun (w, sv) => sz sv 1 == 196 && sz sv 2 == w - 244) ""

/-- The two editor groups at editor-part width `e`, split evenly, proportional. -/
def groups (e : Nat) : SplitView :=
  SplitView.ofViews [(Part.editorGroup, e / 2), (Part.editorGroup, e - e / 2)] e
    (proportional := true)

/-- A window resize with two editor groups: the row, then the groups in the editor part. -/
def splitRun (g0 : SplitView) (ws : List Nat) : List (Nat × SplitView × SplitView) :=
  let r0 := row 1500 196 (edMin := g0.minimumSize)
  (ws.foldl (init := (r0, g0, [])) fun (r, g, acc) w =>
    let r := r.layout w
    let g := g.layout (sz r 2)
    (r, g, acc ++ [(w, r, g)])).2.2

/-- Part 2: two editor groups. -/
def editorGroups (check : Check) : IO Unit := do
  let g0 := groups 1256
  check "split view: two groups of 1256 pt: 628 + 628, proportions saved"
    (g0.sizes == [628, 628] && g0.proportions == some [some 628, some 628] &&
      g0.minimumSize == 440) s!"{g0.sizes} {g0.proportions}"
  let run := splitRun g0 (steps 1500 600)
  -- the right group's left edge in the window
  let rx (r g : SplitView) : Nat := off r 2 + off g 1
  let xs := (run.filter (·.1 ≥ 690)).map fun (_, r, g) => rx r g
  let pairs := xs.zip (xs.drop 1)
  let all := run.map fun (_, r, g) => rx r g
  check "split view: two groups, 1500 → 690 pt: the right group moves at half the drag (4 to 6 pt \
      a 10-pt step); to 600 pt never back, never onto the left group's place"
    (pairs.all (fun (a, b) => a - b ≥ 4 && a - b ≤ 6) &&
      (all.zip (all.drop 1)).all (fun (a, b) => a ≥ b) &&
      run.all fun (_, r, g) => sz g 0 ≥ 220 && sz g 1 ≥ 220 && rx r g ≥ 48 + 170 + 220)
    s!"{all}"
  let atW (w : Nat) := (run.find? (·.1 == w)).map fun (_, r, g) => (r.sizes, g.sizes)
  check "split view: … the groups' 440 pt is the editor's minimum: at 690 pt side bar 196 and \
      groups 223 + 223; at 680 the side bar gives way (192), groups 220 + 220; at 660, 172"
    (atW 690 == some ([48, 196, 446, 0], [223, 223]) &&
      atW 680 == some ([48, 192, 440, 0], [220, 220]) &&
      atW 660 == some ([48, 172, 440, 0], [220, 220])) s!"{atW 690} {atW 680} {atW 660}"
  -- the user drags the split to 377 / 879; the ratio survives a resize and comes back exactly
  let d := g0.dragStart 0
  let g1 := (g0.dragTo d (-251)).dragEnd
  check "split view: dragging the split: 377 + 879, proportions saved"
    (g1.sizes == [377, 879] && g1.proportions == some [some 377, some 879]) s!"{g1.sizes}"
  let run2 := splitRun g1 (steps 1500 900 ++ steps 910 1500)
  let at900 := (run2.find? (·.1 == 900)).map (·.2.2.sizes)
  let last := run2.getLast?.map (·.2.2.sizes)
  check "split view: … 1500 → 900 → 1500 pt: the left group held at 220, the ratio kept, and \
      377 + 879 again at 1500"
    (at900 == some [220, 436] && last == some [377, 879]) s!"{at900} {last}"
  let mid := (run2.find? (·.1 == 1200)).map (·.2.2.sizes)
  check "split view: … at 1200 pt (956 pt of groups): 287 + 669 (3 : 7 rounded)"
    (mid == some [287, 669]) s!"{mid}"

/-- Part 3: sash drags, snap, hide and show, `resizeView`, `distributeViewSizes`. -/
def sashes (check : Check) : IO Unit := do
  let r0 := row 1500 196
  let d := r0.dragStart 1
  let to (x : Int) := (r0.dragTo d x).sizes
  check "split view: side bar sash: −20 → 176, −26 → 170, −60 stays 170 (not past half the minimum)"
    (to (-20) == [48, 176, 1276, 0] && to (-26) == [48, 170, 1282, 0] &&
      to (-60) == [48, 170, 1282, 0] && to (-111) == [48, 170, 1282, 0]) s!"{to (-60)}"
  let hid := r0.dragTo d (-112)
  check "split view: … −112 snaps the side bar (hidden, 196 cached), the editor takes 1452"
    (hid.sizes == [48, 0, 1452, 0] && !(hid.items.getD 1 default).visible &&
      (hid.items.getD 1 default).cachedSize == some 196) s!"{hid.sizes}"
  let back := hid.dragTo d (-100)
  check "split view: … back to −100 shows it again at 170, and 0 gives the first sizes"
    (back.sizes == [48, 170, 1282, 0] && (back.dragTo d 0).sizes == r0.sizes) s!"{back.sizes}"
  check "split view: … +2000 stops at the editor's 220"
    (to 2000 == [48, 1232, 220, 0]) s!"{to 2000}"
  -- dragging out a hidden side bar: nothing until half its minimum, then at least 170
  let h0 := r0.setViewVisible 1 false
  let dh := h0.dragStart 1
  check "split view: a hidden side bar: dragging 84 shows nothing; 85 shows it at 170; 250 at 250"
    (h0.sizes == [48, 0, 1452, 0] && (h0.dragTo dh 84).sizes == [48, 0, 1452, 0] &&
      (h0.dragTo dh 85).sizes == [48, 170, 1282, 0] &&
      (h0.dragTo dh 250).sizes == [48, 250, 1202, 0]) s!"{(h0.dragTo dh 85).sizes}"
  check "split view: hide then show the side bar: back at 196, the editor at 1256"
    ((h0.setViewVisible 1 true).sizes == r0.sizes) s!"{(h0.setViewVisible 1 true).sizes}"
  let iv := r0.setViewVisible 3 true
  check "split view: showing the infoview (280 cached) takes its room from the editor"
    (iv.sizes == [48, 196, 976, 280]) s!"{iv.sizes}"
  check "split view: resizeView: the side bar to 300 (the editor gives), to 50 (its minimum 170), \
      to 2000 (the editor keeps 220)"
    ((r0.resizeView 1 300).sizes == [48, 300, 1152, 0] &&
      (r0.resizeView 1 50).sizes == [48, 170, 1282, 0] &&
      (r0.resizeView 1 2000).sizes == [48, 1232, 220, 0]) s!"{(r0.resizeView 1 2000).sizes}"
  let g := (groups 1256).resizeView 0 300
  check "split view: distributeViewSizes: two groups back to 628 + 628"
    (g.sizes == [300, 956] && g.distributeViewSizes.sizes == [628, 628]) s!"{g.sizes}"
  -- the editor column: editor High (70), panel Normal (77)
  let col : SplitView := { size := 900, items := [{ view := Part.editorH, size := 600 },
    { view := Part.panel, size := 300 }] }
  check "split view: the editor column: the editor takes a height change, the panel keeps 300 \
      until the editor is at 70"
    ((col.layout 500).sizes == [200, 300] && (col.layout 300).sizes == [70, 230] &&
      (col.layout 100).sizes == [70, 77]) s!"{(col.layout 300).sizes}"

/-- A pseudo-random stream (a 64-bit linear congruential generator): `n` numbers from `seed`. -/
def rands (seed n : Nat) : List Nat :=
  ((List.range n).foldl (init := (seed, [])) fun (s, acc) _ =>
    let s := (s * 6364136223846793005 + 1442695040888963407) % 2 ^ 64
    (s, acc ++ [s / 2 ^ 33])).2

/-- A generated split view (from 24 random numbers `r`): 1 to 5 views, minimums up to 200, a third
unbounded, random priorities and snap flags, about one in six hidden; `allProp` makes every view
shown and proportional, `noSnap` clears the snap flags, `oneHigh` makes view 0 the only High one;
sizes within the limits, the container the content (so it starts laid out) or `r`'s choice. -/
def gen (r : List Nat) (prop allProp noSnap oneHigh : Bool) : SplitView :=
  let g (i k : Nat) : Nat := r.getD i 0 % k
  let n := 1 + g 0 5
  let items := (List.range n).map fun j =>
    let b := 1 + 4 * j
    let mn := g b 201
    let mx := if g (b + 1) 3 == 0 then none else some (mn + g (b + 1) 401)
    let pr : Priority :=
      if oneHigh then (if j == 0 then .high else if g (b + 2) 2 == 0 then .low else .normal)
      else match g (b + 2) 3 with | 0 => .high | 1 => .low | _ => .normal
    let vis := allProp || g (b + 3) 6 != 0
    let room := match mx with | none => 300 | some m => m - mn
    let s := mn + g (b + 3) (room + 1)
    let v : View := { minimumSize := mn, maximumSize := mx, priority := pr,
                      snap := !noSnap && g (b + 2) 2 == 0, proportional := allProp || g b 4 != 0 }
    if vis then { view := v, size := s } else { view := v, visible := false, cachedSize := some s }
  let sv : SplitView := { items, proportionalLayout := prop }
  let sv := { sv with size := sv.contentSize }
  sv.saveProportions

/-- Every view within its effective limits. -/
def inLimits (sv : SplitView) : Bool :=
  sv.items.all fun it => it.minimum ≤ it.size && match it.maximum with
    | none => true
    | some m => it.size ≤ m

/-- The container's size is between the sums of the minimums and maximums. -/
def feasible (sv : SplitView) (s : Nat) : Bool :=
  sv.minimumSize ≤ s && match sv.maximumSize with
    | none => true
    | some m => s ≤ m

/-- Run `prop` on `count` generated cases; the number of failures and the first failing seed. -/
def forAll (count : Nat) (p : List Nat → Bool) : Nat × Option Nat :=
  (List.range count).foldl (init := (0, none)) fun (bad, first) k =>
    if p (rands (1000 + k) 32) then (bad, first)
    else (bad + 1, first.orElse fun _ => some (1000 + k))

/-- Part 4: properties over generated split views. -/
def properties (check : Check) : IO Unit := do
  let s1 (r : List Nat) : Nat := r.getD 30 0 % 1600
  let s2 (r : List Nat) : Nat := r.getD 31 0 % 1600
  let report (name : String) (res : Nat × Option Nat) : IO Unit :=
    check name (res.1 == 0) s!"{res.1} failures, first seed {res.2}"
  report "split view: property: after a layout every view is within its limits" <| forAll 2000
    fun r => let sv := gen r (r.getD 25 0 % 2 == 0) false false false
      inLimits (sv.layout (s1 r)) && inLimits ((sv.layout (s1 r)).layout (s2 r))
  report "split view: property: the sizes sum to the container whenever the limits allow" <|
    forAll 2000 fun r =>
      let sv := gen r (r.getD 25 0 % 2 == 0) false false false
      let a := sv.layout (s1 r)
      (!feasible sv (s1 r) || a.contentSize == s1 r) &&
        (!feasible sv (s2 r) || (a.layout (s2 r)).contentSize == s2 r)
  report "split view: property: layoutFit keeps the limits; it overflows only with every snap view \
      hidden, and leaves room only when the maximums do" <| forAll 2000 fun r =>
      let sv := gen r false false false false
      let a := sv.layoutFit (s1 r)
      inLimits a && (a.contentSize == s1 r || (a.contentSize < s1 r && !feasible a (s1 r)) ||
        (a.contentSize > s1 r && a.items.all fun it => !(it.visible && it.view.snap)))
  -- one High view (view 0), shown, that stays within its limits: only it changes
  let highCase (r : List Nat) : Option SplitView :=
    let sv := gen r false false false true
    let h := sv.items.getD 0 default
    let t : Int := (h.size : Int) + (s1 r : Int) - sv.size
    let room := t ≥ h.minimum && match h.maximum with
      | none => true
      | some m => t ≤ m
    if h.visible && room then some sv else none
  report "split view: property: a resize changes only the High view while it stays within its \
      limits" <| forAll 2000 fun r => match highCase r with
      | none => true
      | some sv =>
        let a := sv.layout (s1 r)
        (sz a 0 : Int) == (sz sv 0 : Int) + (s1 r : Int) - sv.size &&
          a.sizes.drop 1 == sv.sizes.drop 1
  report "split view: property: a layout to s' and back to s gives the first sizes when \
      nothing was clamped" <| forAll 2000 fun r => match highCase r with
      | none => true
      | some sv => ((sv.layout (s1 r)).layout sv.size).sizes == sv.sizes
  report "split view: property: a proportional layout depends only on the saved proportions \
      and the size" <| forAll 2000 fun r =>
      let sv := gen r true true false false
      sv.proportions.isNone || ((sv.layout (s1 r)).layout (s2 r)).sizes == (sv.layout (s2 r)).sizes
  report "split view: property: a sash drag keeps the content, moves the views before the sash by \
      the delta it applies, and 0 gives the start" <| forAll 2000 fun r =>
      let sv := gen r false false true false
      -- the sashes are between views: after views 0 … n − 2
      sv.items.length < 2 ||
      let i := r.getD 26 0 % (sv.items.length - 1)
      let d := sv.dragStart i
      let delta : Int := (r.getD 27 0 % 1201 : Nat) - (600 : Int)
      let a := sv.dragTo d delta
      let before (x : SplitView) : Int := ((x.sizes.take (i + 1)).sum : Nat)
      let applied := before a - before sv
      inLimits a && a.contentSize == sv.contentSize && (sv.dragTo d 0).sizes == sv.sizes &&
        applied * delta ≥ 0 && applied.natAbs ≤ delta.natAbs &&
        (!sv.items.all (·.visible) || applied == clampDelta delta d.minDelta d.maxDelta)
  report "split view: property: resizeView, setViewVisible and distributeViewSizes keep the limits \
      and fill a feasible container" <| forAll 2000 fun r =>
      let sv := gen r (r.getD 25 0 % 2 == 0) false false false
      let i := r.getD 26 0 % sv.items.length
      let ok (x : SplitView) := inLimits x && (!feasible x x.size || x.contentSize == x.size)
      ok (sv.resizeView i (s1 r)) && ok (sv.setViewVisible i false) &&
        ok (sv.setViewVisible i true) && ok sv.distributeViewSizes

/-- Run every check. -/
def run (check : Check) : IO Unit := do
  rowResize check
  editorGroups check
  sashes check
  properties check

end SplitViewTests
