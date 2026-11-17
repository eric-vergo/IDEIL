/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelHitPath
import LeanTests.ChromePolish
import LeanTests.Support.Events
import LeanTests.Support.Check
import LeanTests.Support.Fixtures
import IdeilGui.FrameTrace
import Ideil.UI.Panel

/-!
# Pixel scrolling in the panes, the lists and the other tab kinds

Run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP7-FE13-pane-scroll.md`). With pixel chrome
the quick pick, the Explorer tree, the panel's lists (Problems, Search, References …), the hover,
the infoview, the diff and Markdown preview tabs and the Welcome page scroll by points, as VS Code's
lists, trees, hovers and editors do: a position is the first row shown and the points of it scrolled
out above the surface; the rows are drawn moved up by those points and the row after the last whole
row shows in part. Checked on a 1440 × 900 point scene with 18 point cells:

1. **distance**: on every surface a notch is 50 points and a hundred 0.1-step precise deltas 125
   (the wheel step and the trackpad factor), the selection stays where it is;
2. **hit**: at every sub-row offset of a row, a press in the visible part of drawn rows (the top,
   the middle and the bottom of a row shown in part, the middle of a whole one; all of them at
   offset 0 and at half a row; elsewhere the first two, the middle one, the last whole one and the
   one shown in part under it) lands on the row drawn there, through the shell's hit map
   (`remapMouse`) and the reducer;
3. **frame**: the Markdown preview's toolbar stays in place over the rows moved up under it; the
   sliders of the infoview and the tree follow the part of a row;
4. **terminal**: the terminal UI still scrolls these surfaces by rows (`scrollSub` stays 0).
-/

namespace PaneScroll

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The scene: one Lean tab of three hundred lines, 1440 × 900 points, 18 point cells. -/
def base : State :=
  PixelHitPath.scene 1440 900 #["/w/a.lean"]
    (text := "\n".intercalate ((List.range 300).map fun i => s!"def v{i} : Nat := {i}"))

/-- A mouse event of `kind` at window point (`x`, `y`), as the GUI shell hands it to the reducer
(the hit map's cell, `Mouse.nextRow`). -/
def at_ (s : State) (kind : MouseKind) (x y : Nat) (amount : Nat := 0) : Mouse :=
  remapMouse (VM.Hit.Map.of s)
    { kind, button := if kind == .press then .left else .none, col := 0, row := 0,
      pt := some (x, y), amount }

/-- `s` after a wheel event down at (`x`, `y`) (`amount`: hundredths of a step, 0 a notch), through
the shell's point pass (`pxPass`, the step the shell runs) and the reducer, settled. -/
def wheel (s : State) (x y : Nat) (amount : Nat := 0) : State :=
  let (s, ms, _) := pxPass s #[at_ s .wheelDown x y amount]
  PixelHitPath.settle (ms.foldl (fun s m => (update s (.mouse m)).1) s)

/-- `s` after `n` wheel events. -/
def wheels (s : State) (x y n : Nat) (amount : Nat := 0) : State :=
  (List.range n).foldl (fun s _ => wheel s x y amount) s

/-- `s` after a left press at (`x`, `y`), settled. -/
def press (s : State) (x y : Nat) : State :=
  PixelHitPath.settle (update s (.mouse (at_ s .press x y))).1

/-- The drawn rows a press is tried on at offset `k` of rows `h` high, of `n` whole rows and the
two after them (shown in part where the view reaches them: `heights` gives none elsewhere): all at
offset 0 and at half a row, else the first two, the middle one, the last whole one and the two
after it. -/
def rowsAt (k h n : Nat) : List Nat :=
  let all := List.range (n + 2)
  if k == 0 || k == h / 2 then all else
    all.filter fun r => r ≤ 1 || r == n / 2 || r + 1 ≥ n

/-- Heights inside the visible part of drawn row `r` of rows `h` high from `top`, the first moved up
by `sub`, cut to `[top, top + vis)`: the middle of a whole row, the top, middle and bottom of one
shown in part; none when nothing of it shows. -/
def heights (top vis h sub r : Nat) : List Nat :=
  let a := top + r * h - sub
  let y0 := max top a
  let y1 := min (top + vis) (a + h)
  if y1 ≤ y0 then [] else
  -- a whole row by its middle, a row shown in part at its edges too
  if y1 - y0 == h then [(y0 + y1) / 2] else [y0, (y0 + y1) / 2, y1 - 1]

/-- Whether every value is there and none is below the one before. -/
def monotone (ys : List (Option Nat)) : Bool :=
  ys.all (·.isSome) && (ys.zip ys.tail).all fun (a, b) => a.getD 0 ≤ b.getD 0

/-- The open quick pick of `s`. -/
def pickOf (s : State) : Option QuickPickState :=
  match s.overlay with | some (.quickPick q) => some q | _ => none

/-- The quick pick (the command palette's rows). -/
def pick (check : Check) : IO Unit := do
  let s0 := PixelHitPath.run1 base .palette
  let some G := PxPick.geo? s0 | check "pane scroll pick: geometry" false ""; return
  let (x, y) := (G.list.x + 40, G.list.y + 30)
  let pos (s : State) : Nat := ((pickOf s).map fun q => q.scroll * 22 + q.scrollSub).getD 0
  let s1 := wheel s0 x y
  check "pane scroll pick: a notch is 50 points, the selection stays"
    (pos s1 == 50 && (pickOf s1).map (·.sel) == some G.q.sel) s!"{pos s1}"
  check "pane scroll pick: a hundred 0.1-step precise deltas are 125 points"
    (pos (wheels s0 x y 100 10) == 125) s!"{pos (wheels s0 x y 100 10)}"
  -- a key brings whole rows back
  let s2 := PixelHitPath.runE s1 [.key .down {}]
  check "pane scroll pick: a key shows whole rows" ((pickOf s2).any (·.scrollSub == 0)) ""
  let mut bad : Array String := #[]
  let mut presses := 0
  for k in [0:22] do
    let q := { G.q with scroll := 3, scrollSub := k }
    let s := PixelHitPath.settle { s0 with overlay := some (.quickPick q) }
    let some G := PxPick.geo? s | bad := bad.push s!"{k}: no geometry"; continue
    for r in rowsAt k 22 G.g.nRows do
      for yy in heights G.list.y G.list.h 22 k r do
        let m := at_ s .press x yy
        presses := presses + 1
        match q.rowAt G.g m.col m.row (m.nextRow > 0) with
        | some (i, _) => if i != 3 + r then bad := bad.push s!"offset {k} row {r} y {yy}: {i}"
        | none => bad := bad.push s!"offset {k} row {r} y {yy}: none"
  check s!"pane scroll pick: a press lands on the drawn row at every offset ({presses} presses)"
    (bad.isEmpty && presses > G.g.nRows + 20 * 4) s!"{bad.extract 0 6}"

/-- The scene with a workspace of eighty files in the Explorer. -/
def treeScene : State :=
  let files := (Array.range 80).map fun i =>
    ({ name := s!"f{i}.lean", path := s!"/w/f{i}.lean", isDir := false } : TreeNode)
  let t := { base.tree with
    root := "/w", cwd := "/w", scroll := 0,
    rootNode := { name := "w", path := "/w", isDir := true, expanded := true,
                  children := some files } }
  PixelHitPath.settle { base with tree := t }

/-- The Explorer tree. -/
def tree (check : Check) : IO Unit := do
  let s0 := treeScene
  let l := layout s0
  let some p := l.px | check "pane scroll tree: geometry" false ""; return
  let hdr := PxSide.headerFlags s0 l
  let x := p.sidebar.x + 60
  let r2 := PxSide.rowRectH p hdr 2
  -- the folder's header is 28 points, its rows 22
  let pos (s : State) : Nat :=
    (if s.tree.scroll > 0 then 28 + (s.tree.scroll - 1) * 22 else 0) + s.tree.scrollSub
  let s1 := wheel s0 x (r2.y + 5)
  check "pane scroll tree: a notch is 50 points over the 28 point header and 22 point rows"
    (pos s1 == 50 && s1.tree.sel == s0.tree.sel) s!"{s1.tree.scroll} {s1.tree.scrollSub}"
  check "pane scroll tree: the frame trace's pane position (`lp`) is the tree's"
    (FrameTrace.paneField s1 == "5000" && FrameTrace.paneField s0 == "-")
    s!"{FrameTrace.paneField s1}"
  check "pane scroll tree: a hundred 0.1-step precise deltas are 125 points"
    (pos (wheels s0 x (r2.y + 5) 100 10) == 125) s!"{pos (wheels s0 x (r2.y + 5) 100 10)}"
  let mut bad : Array String := #[]
  let mut presses := 0
  let n := PxSide.treeRows s0 l
  let tail := PxSide.treeTail s0 l p hdr
  check "pane scroll tree: the side bar has points under the tree's whole rows (less than a row)"
    (tail > 0 && tail < 22) s!"{tail}"
  let mut atRest := 0
  for k in [0:22] do
    let s := PixelHitPath.settle { s0 with tree := { s0.tree with scroll := 3, scrollSub := k } }
    let tc := PxSide.treeRect p (PxSide.headerFlags s l) n tail
    for r in rowsAt k 22 n do
      for yy in heights tc.y tc.h 22 k r do
        let s' := press s x yy
        presses := presses + 1
        if k == 0 && r ≥ n then atRest := atRest + 1
        if s'.tree.sel != 3 + r then bad := bad.push s!"offset {k} row {r} y {yy}: {s'.tree.sel}"
  check s!"pane scroll tree: a press lands on the drawn row at every offset, the rows shown in \
      part under the whole ones at rest too ({presses} presses)"
    (bad.isEmpty && presses > n + 20 * 4 && atRest > 0) s!"{bad.extract 0 6} {atRest}"
  -- the deepest position: the last row ends at the bottom of the tree's view
  let sEnd := wheels s0 x (r2.y + 5) 200
  let hs := FileTree.rowPt sEnd.tree.rows
  let total := (List.range sEnd.tree.rows.size).foldl (fun a j => a + hs j) 0
  -- (its OUTLINE section has the settled document's symbols by then: the tree's view is shorter)
  let lE := layout sEnd
  let some pE := lE.px | check "pane scroll tree: geometry at the end" false ""; return
  let hE := PxSide.headerFlags sEnd lE
  let view := (PxSide.treeRect pE hE (PxSide.treeRows sEnd lE) (PxSide.treeTail sEnd lE pE hE)).h
  check "pane scroll tree: at its end the last row ends at the bottom of the tree's view"
    (pos sEnd + view == total) s!"{pos sEnd} + {view} vs {total}"
  -- the slider follows the part of a row
  let at3 (k : Nat) : State :=
    PixelHitPath.settle { s0 with tree := { s0.tree with scroll := 3, scrollSub := k } }
  let thumb (k : Nat) : Option Nat :=
    ((PxScroll.sliders (at3 k)).find? (·.pane == .tree)).map (·.thumb.y)
  let ts := (List.range 22).map thumb
  check "pane scroll tree: the slider's thumb follows the part of a row"
    (monotone ts && thumb 0 != thumb 21) s!"{ts}"

/-- The scene with the panel shown on list tab `tab`: eighty problems in a.lean, and sixty search
hits in ten files. -/
def panelScene (tab : PanelTab) : State :=
  let diags := (Array.range 80).map fun i =>
    ({ start := ⟨i, 0⟩, stop := ⟨i, 3⟩, severity := .error, message := s!"problem {i}" } :
      Diag)
  let hits := (Array.range 60).map fun i =>
    ({ path := s!"/w/f{i / 6}.lean", pos := ⟨i % 6, 0⟩, len := 3, text := s!"def v{i} := 1" } :
      SearchHit)
  let s := base.modifyDoc fun d => { d with diagnostics := diags }
  let s := { s with build := { s.build with visible := true },
                    panel := { s.panel with tab, search := { s.panel.search with hits } } }
  PixelHitPath.settle s

/-- The panel's Problems and Search lists. -/
def panel (check : Check) : IO Unit := do
  for tab in [PanelTab.problems, .search] do
    let s0 := panelScene tab
    let some p := (layout s0).px | check "pane scroll panel: geometry" false ""; continue
    let b := PxPanel.bodyRect p
    let n := b.h / VsM.rowH
    let x := b.x + 120
    let view (s : State) : Nat := ((PxPanelList.view? s).map fun (st, sub) => st * 22 + sub).getD 0
    let s1 := wheel s0 x (b.y + 30)
    check s!"pane scroll panel {repr tab}: a notch is 50 points, the selection stays"
      (view s1 == 50 && s1.panel.listPos.map (·.1) == s0.panel.listPos.map (·.1))
      s!"{view s1}"
    check s!"pane scroll panel {repr tab}: a hundred 0.1-step precise deltas are 125 points"
      (view (wheels s0 x (b.y + 30) 100 10) == 125) ""
    let ds := PxPanelList.drows s0
    let mut bad : Array String := #[]
    let mut presses := 0
    for k in [0:22] do
      let s := PixelHitPath.settle { s0 with panel := s0.panelWheelPt (Int.ofNat (5 * 22 + k)) n }
      for r in rowsAt k 22 n do
        let want := if tab == .problems then some (5 + r) else ds[5 + r]?.bind (·.item?)
        for yy in heights b.y b.h 22 k r do
          let s' := press s x yy
          presses := presses + 1
          let got := if tab == .problems then s'.panel.probSel else s'.panel.searchSel
          if some got != want then
            bad := bad.push s!"offset {k} row {r} y {yy}: {got} want {want}"
    check s!"pane scroll panel {repr tab}: a press lands on the drawn row at every offset, the \
      rows shown in part under the whole ones at rest too ({presses} presses)"
      (bad.isEmpty && presses > n + 20 * 4 && b.h % 22 > 0) s!"{bad.extract 0 6} {b.h}"
    -- the deepest position: the last row at the bottom of the body
    let total := if tab == .problems then 80 else ds.size
    let sEnd := wheels s0 x (b.y + 30) 200
    check s!"pane scroll panel {repr tab}: at its end the last row ends at the body's bottom"
      (view sEnd + b.h == total * 22) s!"{view sEnd} + {b.h} vs {total * 22}"

/-- The scene with the infoview shown on sixty messages at the caret's line. -/
def infoScene : State :=
  let diags := (Array.range 60).map fun i =>
    ({ start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .warning, message := s!"message {i}" } :
      Diag)
  PixelHitPath.run1 (base.modifyDoc fun d => { d with diagnostics := diags }) .toggleInfoview

/-- The infoview. -/
def infoview (check : Check) : IO Unit := do
  let s0 := infoScene
  let some p := (layout s0).px | check "pane scroll infoview: geometry" false ""; return
  let some t := p.tiles.find? (·.name == "infoview") | check "pane scroll infoview: tile" false ""
  let r := p.tileRect t
  let x := r.x + 60
  let pos (s : State) : Nat := s.infoState.scroll * 1800 + s.infoState.subShown
  let s1 := wheel s0 x (r.y + 40)
  check "pane scroll infoview: a notch is 50 points" (pos s1 == 5000) s!"{pos s1}"
  check "pane scroll infoview: a hundred 0.1-step precise deltas are 125 points"
    (pos (wheels s0 x (r.y + 40) 100 10) == 12500) ""
  let some t1 := ((layout s1).px.bind fun p => p.tiles.find? (·.name == "infoview"))
    | check "pane scroll infoview: tile" false ""
  let f1 := PxFrame.screen s1 (render s1 s1.cols s1.rows)
  check "pane scroll infoview: the tile is drawn moved up, the row after it in the canvas"
    (t1.dy == 1400 && f1.chrome.any (· == .clip r.x r.y r.w r.h) &&
      f1.extra.any fun (row, col, _) => row == t1.src.y + t1.src.h && col == t1.src.x) ""
  let h := t.src.h
  let mut bad : Array String := #[]
  let mut presses := 0
  for k in [0:18] do
    let s := s0.setInfo (s0.infoState.scrollByPt s0.infoWidth s0.infoBodyRows 1800
      (Int.ofNat (2 * 18 + k)))
    let s := PixelHitPath.settle s
    for row in rowsAt k 18 h do
      for yy in heights r.y r.h 18 k row do
        let s' := press s x yy
        presses := presses + 1
        if s'.infoState.sel != 3 + row then
          bad := bad.push s!"offset {k} row {row} y {yy}: {s'.infoState.sel}"
  check s!"pane scroll infoview: a press lands on the drawn row at every offset, the rows shown \
    in part under the whole ones at rest too ({presses} presses)"
    (bad.isEmpty && presses > h + 16 * 4 && t.tail > 0) s!"{bad.extract 0 6} {t.tail}"
  -- the deepest position: the last row at the bottom of the body; a goals update keeps the
  -- position in points (the part of a row too)
  let sEnd := wheels s0 x (r.y + 40) 200
  let body := (Infoview.rowToggles sEnd.infoState sEnd.infoWidth).size - 1
  check "pane scroll infoview: at its end the last row ends at the body's bottom"
    (pos sEnd + h * 1800 + t.tail == body * 1800) s!"{pos sEnd} {h} {t.tail} {body}"
  let sMid := wheels s0 x (r.y + 40) 1 30
  let u : EngineUpdate := { goals := some (sMid.infoState.goals, sMid.infoState.pos) }
  let sUp := sMid.applyInfoUpdate u
  check "pane scroll infoview: a goals update keeps the position in points, the part of a row too"
    (pos sMid % 1800 > 0 && pos sUp == pos sMid) s!"{pos sMid} → {pos sUp}"
  let thumb (k : Nat) : Option Nat :=
    ((PxScroll.sliders (PixelHitPath.settle (s0.setInfo
      (s0.infoState.scrollByPt s0.infoWidth s0.infoBodyRows 1800 (Int.ofNat (36 + k))))))).find?
        (·.pane == .infoview) |>.map (·.thumb.y)
  let ts := (List.range 18).map thumb
  check "pane scroll infoview: the slider's thumb follows the part of a row"
    (monotone ts && thumb 0 != thumb 17) s!"{ts}"

/-- The hover over a long docstring. -/
def hover (check : Check) : IO Unit := do
  let doc := "\n\n".intercalate ((List.range 30).map fun i =>
    s!"Paragraph {i} of the docstring, long enough to take a row of the box.")
  let h := Hover.ofAnswer { signature := "double (n : Nat) : Nat", doc } ⟨0, 4⟩
  let s0 := PixelHitPath.settle { base with hover? := some h }
  let some hg := PxHover.hoverGeo? s0 | check "pane scroll hover: geometry" false ""; return
  let (x, y) := hg.box.centre
  let s1 := wheel s0 x y
  let off (s : State) : Nat := ((PxHover.hoverGeo? s).map (·.off)).getD 0
  check "pane scroll hover: a notch is 50 points of its contents"
    (s1.hover?.any (·.scrollPt == 50) && off s1 == 50) s!"{off s1}"
  let s2 := wheels s0 x y 60
  let mx := hg.flow.y - min hg.flow.y hg.view.h
  check "pane scroll hover: the contents stop at their end"
    (s2.hover?.any (·.scrollPt == mx) && off s2 == mx) s!"{off s2} {mx}"
  let s3 := PixelHitPath.settle (update s2 (.mouse (at_ s2 .wheelUp x y))).1
  check "pane scroll hover: back up from the end at once" (off s3 == mx - 50) s!"{off s3}"

/-- A diff tab of two hundred rows. -/
def diffScene : State :=
  let ls := (Array.range 200).map fun i => s!"line {i}"
  let dd := DiffData.make "a" "b" ls (ls.set! 7 "changed")
  PixelHitPath.settle (base.modifyDoc fun d =>
        { d with kind := .diff dd, buf := Buffer.ofString ("\n".intercalate ls.toList) })

/-- A Markdown preview of a list of two hundred items (a row each). -/
def mdScene : State :=
  let txt := "\n".intercalate ((List.range 200).map fun i => s!"- plain line {i}")
  PixelHitPath.run1 (PixelHitPath.scene 1440 900 #["/w/b.md"] (text := txt)) .mdPreview

/-- The diff and Markdown preview tabs. -/
def tabs (check : Check) : IO Unit := do
  for (name, s0) in [("diff", diffScene), ("markdown", mdScene)] do
    let l := layout s0
    let some p := l.px | check s!"pane scroll {name}: geometry" false ""; continue
    let some t := p.tiles.find? (·.name == "editor") | check s!"pane scroll {name}: tile" false ""
    let r := p.tileRect t
    let x := (p.tilePt t (l.text.x + 3) l.text.y).1 + 2
    let s1 := wheel s0 x (r.y + 60)
    check s!"pane scroll {name}: a notch is 50 points" (s1.scrollPos == 5000) s!"{s1.scrollPos}"
    let fixed := if name == "markdown" then 1 else 0
    let f1 := PxFrame.screen s1 (render s1 s1.cols s1.rows)
    let some t1 := ((layout s1).px.bind fun p => p.tiles.find? (·.name == "editor"))
      | check s!"pane scroll {name}: tile" false ""
    check s!"pane scroll {name}: the tile is drawn moved up{if fixed > 0 then
        ", the toolbar row in place" else ""}"
      (t1.dy == 1400 && t1.fixed == fixed &&
        (fixed == 0 || f1.chrome.any (· == .tile t1.src.x t1.src.y t1.src.w 1 (t1.x * 100)
          (t1.y * 100)))) ""
    let h := l.text.h
    let mut bad : Array String := #[]
    let mut presses := 0
    for k in [0:18] do
      let s := PixelHitPath.settle (s0.scrollByPt (Int.ofNat (18 * 3 + k)))
      for c in rowsAt k 18 (h - fixed) do
        let row := c + fixed
        let top := r.y + fixed * 18
        for yy in heights top (r.h - fixed * 18) 18 k (row - fixed) do
          let s' := press s x yy
          presses := presses + 1
          if s'.buf.cur.line != 3 + (row - fixed) then
            bad := bad.push s!"offset {k} row {row} y {yy}: {s'.buf.cur.line}"
    check s!"pane scroll {name}: a press lands on the drawn row at every offset \
      ({presses} presses)" (bad.isEmpty && presses > (h - fixed) + 16 * 4) s!"{bad.extract 0 6}"

/-- The Welcome page with thirty recent files. -/
def welcomeScene : State :=
  let s := { base with recent := (Array.range 30).map fun i => s!"/w/r{i}.lean" }
  PixelHitPath.run1 s .showWelcome

/-- The Welcome page. -/
def welcome (check : Check) : IO Unit := do
  let s0 := welcomeScene
  let l := layout s0
  let some r := PxWelcome.area? s0 l | check "pane scroll welcome: geometry" false ""; return
  let rs := Welcome.rows s0
  let h := (Welcome.area l).h
  let drop := if PxWelcome.showsLogo s0 r l then PxWelcome.logoShift else 0
  -- the page's position in points: its top margin is part of the first row's travel
  let pos (s : State) : Nat :=
    let t := Welcome.top s h
    (if t > 0 then 40 + drop else 0) +
      ((rs.extract 0 t).foldl (fun a row => a + Welcome.advancePt row) 0) + Welcome.subShown s h
  let s1 := wheel s0 (r.x + 100) (r.y + 200)
  check "pane scroll welcome: a notch is 50 points over the page's rows"
    (pos s1 == 50 && Welcome.selected s1 == Welcome.selected s0) s!"{pos s1}"
  -- the page scrolls as one: its top margin moves up with the rows (VS Code's Welcome page)
  let titleY (s : State) : Option Nat :=
    ((PxWelcome.placed s r l).find? (·.row == .title)).map (·.box.y)
  check "pane scroll welcome: the top margin scrolls with the page (the title 30 points higher)"
    (titleY s0 == some (r.y + 40 + drop) && titleY (wheels s0 (r.x + 100) (r.y + 200) 1 240) ==
      some (r.y + 40 + drop - 30))
    s!"{titleY s0} {titleY (wheels s0 (r.x + 100) (r.y + 200) 1 240)}"
  -- every point on a drawn selectable row stands for that row's cell, the row the page's bottom
  -- cuts too
  let mut bad : Array String := #[]
  let mut presses := 0
  let mut cut := 0
  -- `d` points for `d` < 24 (0.08 of a step is 0.8 points, 1 point at the trackpad's 1.25), then
  -- three and four notches: past the first row, which takes the top margin with it
  for d in [0:26] do
    let s := if d == 0 then s0 else if d < 24 then wheels s0 (r.x + 100) (r.y + 200) 1 (d * 8)
      else wheels s0 (r.x + 100) (r.y + 200) (d - 21)
    let t := Welcome.top s h
    let sub := Welcome.subShown s h
    let mut y : Int := Int.ofNat (r.y + (if t == 0 then 40 + drop else 0)) - sub
    for j in [t:rs.size] do
      let row := rs[j]!
      let bh := match row with | .title => 36 | .blank => 12 | .header _ => 34 | _ => 24
      if y ≥ Int.ofNat (r.y + r.h) then break
      let y0 := max (Int.ofNat r.y) y
      let y1 := min (Int.ofNat (r.y + r.h)) (y + bh)
      if Welcome.selectable row && y1 > y0 then
        let yy := ((y0 + y1) / 2).toNat
        let m := at_ s .press (r.x + 100) yy
        presses := presses + 1
        if y + bh > Int.ofNat (r.y + r.h) then cut := cut + 1
        if m.row != (Welcome.area l).y + (j - t) then
          bad := bad.push s!"sub {sub} row {j} y {yy}: {m.row}"
      y := y + Int.ofNat (Welcome.advancePt row)
  check s!"pane scroll welcome: a press stands for the drawn row, the one the page cuts too \
      ({presses} presses)" (bad.isEmpty && presses > 24 && cut > 0) s!"{bad.extract 0 6} {cut}"
  -- the deepest position: the last row at the page's bottom
  let sEnd := wheels s0 (r.x + 100) (r.y + 200) 100
  let total := 40 + drop + rs.foldl (fun a row => a + Welcome.advancePt row) 0
  check "pane scroll welcome: at its end the last row ends at the page's bottom"
    (pos sEnd + r.h == total) s!"{pos sEnd} {r.h} {total}"

/-- The scene with the completion list open on sixty items (`w000` …), more than its rows. -/
def complScene : State :=
  let s := base.setBuf ((Buffer.ofString "w").setCursor ⟨0, 1⟩)
  let items : Array UICompletionItem := (Array.range 60).map fun i =>
    { label := s!"w{if i < 10 then "0" else ""}{i}", kind := "function" }
  match CompletionState.make items ⟨0, 0⟩ s.buf with
  | some c => PixelHitPath.settle { s with completion? := some c }
  | none => s

/-- `s` after the wheel events of `amounts` (hundredths of a step), `per` of them in each pass of
the shell's point events (one a frame at 120 Hz, two at 60 Hz), settled after each pass. -/
def swipe (s : State) (x y : Nat) (amounts : List Nat) (per : Nat) : State := Id.run do
  let mut s := s
  let mut rest := amounts
  while !rest.isEmpty do
    let now := rest.take per
    rest := rest.drop per
    let (s', ms, _) := pxPass s (now.toArray.map fun a => at_ s .wheelDown x y a)
    s := PixelHitPath.settle (ms.foldl (fun s m => (update s (.mouse m)).1) s')
  return s

/-- A recorded trackpad swipe with its momentum tail (hundredths of a step), as in the
pixel scroll checks. -/
def swipeTrace : List Nat := [30, 60, 90, 120, 150, 150, 120, 100, 80, 64, 51, 41, 33, 26, 21, 17,
  13, 11, 9, 7, 5, 4, 3, 2, 2, 1, 1, 1, 1, 1]

/-- The completion list (VS Code's suggest widget scrolls by pixels). -/
def completion (check : Check) : IO Unit := do
  let s0 := complScene
  let some sg := PxHover.suggestGeo? s0 | check "pane scroll completion: geometry" false ""; return
  let x := sg.box.x + 60
  let y := sg.box.y + 10
  let ih := sg.itemH
  let pos (s : State) : Nat := (s.completion?.map fun c => c.scroll * ih + c.scrollSub).getD 0
  let s1 := wheel s0 x y
  check "pane scroll completion: a notch is 50 points, the selection stays"
    (pos s1 == 50 && s1.completion?.map (·.sel) == s0.completion?.map (·.sel)) s!"{pos s1}"
  check "pane scroll completion: a hundred 0.1-step precise deltas are 125 points"
    (pos (wheels s0 x y 100 10) == 125) s!"{pos (wheels s0 x y 100 10)}"
  -- one direction: a stream of notches never moves back
  let ps := (List.range 30).foldl (fun (acc : List Nat × State) _ =>
    let s := wheel acc.2 x y; (acc.1 ++ [pos s], s)) ([], s0)
  check "pane scroll completion: a stream of notches moves one way, to the list's end"
    (monotone (ps.1.map some) && ps.1.getLast? == some ((60 - sg.rows) * ih)) s!"{ps.1}"
  let s120 := swipe s0 x y swipeTrace 1
  let s60 := swipe s0 x y swipeTrace 2
  -- the editor's travel for the same swipe (the pixel scroll checks' path) is the reference
  let some (ep, et) := ((layout base).px.bind fun p =>
      (p.tiles.find? (·.name == "editor")).map (p, ·)) | check "pane scroll: editor" false ""
  let er := ep.tileRect et
  let ed := (swipe base (er.x + 200) (er.y + 200) swipeTrace 1).scrollPos / 100
  check "pane scroll completion: a trackpad swipe travels the same distance at 120 and 60 Hz, \
      the editor's distance" (pos s120 == pos s60 && pos s120 == ed) s!"{pos s120} {pos s60} {ed}"
  -- a press on the drawn row accepts it, at every offset of a row
  let mut bad : Array String := #[]
  let mut presses := 0
  for k in [0:ih] do
    let s := PixelHitPath.settle { s0 with completion? := s0.completion?.map fun c =>
      { c with scroll := 3, scrollSub := k } }
    for r in rowsAt k ih sg.rows do
      for yy in heights (sg.box.y + 1) (sg.rows * ih) ih k r do
        let s' := press s x yy
        presses := presses + 1
        let want := s!"w{if 3 + r < 10 then "0" else ""}{3 + r}"
        if s'.buf.getLine 0 != want then
          bad := bad.push s!"offset {k} row {r} y {yy}: {s'.buf.getLine 0}"
  check s!"pane scroll completion: a press accepts the drawn row at every offset ({presses} \
      presses)" (bad.isEmpty && presses > sg.rows + 16 * 4) s!"{bad.extract 0 6}"

/-- The terminal UI scrolls these surfaces by rows. -/
def terminal (check : Check) : IO Unit := do
  let s0 := LeanTests.Support.guiDoc "/w/a.lean" "def a := 1" 120 40
  let s0 := (Command.palette.run s0).1
  match s0.pickGeo? with
  | some (q, g) =>
    let m : Mouse := { kind := .wheelDown, col := g.box.x + 4, row := g.firstItem + 1 }
    let s1 := (update s0 (.mouse m)).1
    check "pane scroll terminal: the pick scrolls three rows a notch, no part of a row"
      ((pickOf s1).any fun q' => q'.scroll == q.scroll + 3 && q'.scrollSub == 0) ""
  | none => check "pane scroll terminal: a pick" false ""

/-- Every check. -/
def run (check : Check) : IO Unit := do
  pick check
  tree check
  panel check
  infoview check
  hover check
  tabs check
  welcome check
  completion check
  terminal check

end PaneScroll
