/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Mouse
import LeanTests.ResizeScroll
import LeanTests.WelcomeTab
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel
import Ideil.UI.WebPolicy

/-!
# The wheel: one size-aware path for every surface

Run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP7-FE5-wheel.md`).

1. The pure helper (`Wheel.advance`, `Wheel.distanceU`): tables of event sequences — single
   notches, a burst of notches in one frame, a hundred 0.1-step precise events, a trackpad stream,
   a momentum tail, mixed axes, Option held — travel exactly their distance (rows × row height +
   the carried remainder), a slow stream moves at once and never backwards, a reversal is
   symmetric.
2. The classifier (`Wheel.isPhysical` after `WheelState.accept`): notches and an accelerated
   wheel are physical, trackpad streams and both-axes events are not; the known misreading (a
   lone first precise delta of exactly one step) is pinned.
3. The C words (`IdeilGui.Mouse.decode`): one event per OS scroll event, a pair to its larger
   axis with the other as `cross`; the size the C side packs for an offset (`Mouse.wheelHund`, its
   model), 0 for a NaN offset.
4. Every consumer: N notches move the surface N × 50 points' worth (rows × its row height plus the
   remainder, nothing dropped; a text tab with pixel chrome by whole points), and the selection
   (caret, list selection, Welcome item, menu row, completion row, theme slot) does not move.
5. The wheel during a selection drag (`dragAfterWheel`): after a press, a drag one row down and
   five notches, the caret is on the line now under the pointer with the anchor at the press and
   the view where the wheel put it; a release without a move keeps both; the wheel right after the
   press (no motion yet) extends the selection the same way; with pixel chrome and in cells.
-/

namespace WheelTests

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A wheel event at cell (`c`, `r`): down (or right with `horiz`) for `d > 0`, of `amount`
hundredths of a step (0: one notch), Option with `alt`, the other axis `cross`. -/
def wev (c r : Nat) (d : Int := 1) (amount : Nat := 0) (horiz := false) (alt := false)
    (cross : Nat := 0) : Event :=
  let kind : MouseKind := if horiz then (if d > 0 then .wheelRight else .wheelLeft)
    else if d > 0 then .wheelDown else .wheelUp
  .mouse { kind, col := c, row := r, amount, mods := { alt }, cross }

/-- `n` notch events (down, or up for `d < 0`) at (`c`, `r`). -/
def notches (n : Nat) (c r : Nat) (d : Int := 1) (horiz := false) : List Event :=
  List.replicate n (wev c r d (horiz := horiz))

/-- The wheel state after the events, as the reducer keeps it (classifier and remainder). -/
def through (es : List Event) : WheelState := (LeanTests.Support.evs {} es).1.wheel

/-- Feed events of `amounts` (hundredths of a step, down) to one surface of rows `u` units high;
the rows moved in total, every step's rows, and the final remainder. -/
def feed (amounts : List Nat) (u : Nat) (alt := false) : Int × List Int × Int :=
  let (w, rows, steps) := amounts.foldl (init := (({} : WheelState), (0 : Int), ([] : List Int)))
    fun (w, rows, steps) a =>
      let m : Mouse := { kind := .wheelDown, col := 0, row := 0, amount := a, mods := { alt } }
      let w := w.accept m
      let (n, w) := w.take (.editor 0) m u
      (w, rows + n, steps ++ [n])
  (rows, steps, w.acc)

/-- 18-point editor rows in wheel units. -/
def lineU : Nat := 18 * Wheel.unitsPerPt

/-- Points in wheel units. -/
def pt (p : Nat) : Int := Int.ofNat (p * Wheel.unitsPerPt)

/-- Part 1: the helper's tables. -/
def pure (check : Check) : IO Unit := do
  let (r1, _, a1) := feed [100] lineU
  check "wheel: one notch = 50 pt: 2 rows of 18 pt and 14 pt carried"
    (r1 == 2 && a1 == pt 14) s!"{r1} {a1}"
  let (r5, s5, a5) := feed (List.replicate 5 100) lineU
  check "wheel: five notches in one frame (five events) travel 250 pt: 13 rows + 16 pt"
    (r5 == 13 && a5 == pt 16 && r5 * lineU + a5 == pt 250) s!"{r5} {s5} {a5}"
  let (r10, _, a10) := feed (List.replicate 10 100) lineU
  check "wheel: ten notches travel 500 pt (never dropped)"
    (r10 * lineU + a10 == pt 500 && r10 == 27) s!"{r10} {a10}"
  -- a hundred 0.1-step precise events: 10 steps of GLFW = 100 points, not 300 lines
  let (rp, sp, ap) := feed (List.replicate 100 10) lineU
  check "wheel: a hundred 0.1-step precise events travel 10 steps (125 pt), not 300 lines"
    (rp * lineU + ap == pt 125 && rp == 7 && (through
      (List.replicate 100 (wev 0 0 (amount := 10)))).physical == false)
    s!"{rp} {ap} {sp.take 20}"
  check "wheel: … and a slow stream moves at once, never backwards"
    (sp.head? == some 1 && sp.all (· ≥ 0)) s!"{sp.take 20}"
  -- a trackpad stream (points × 10 hundredths) and its momentum tail (30 pt × 0.93^k)
  let swipe := [5, 15, 30, 60, 95, 140, 180, 220, 200, 160, 120, 80, 45, 20, 10]
  -- (zero deltas never arrive: GLFW and the C side skip them)
  let tail := ((List.range 60).map fun k => (300 * (93 ^ k) / (100 ^ k) + 5) / 10 * 10).filter
    (· > 0)
  let total := (swipe ++ tail).foldl (· + ·) 0
  let (rt, st, at_) := feed (swipe ++ tail) lineU
  check "wheel: a trackpad swipe and its momentum tail travel 1.25 × their points, monotone"
    (rt * lineU + at_ == Int.ofNat (total * Wheel.preciseU) && st.all (· ≥ 0) &&
      (through ((swipe ++ tail).map fun a => wev 0 0 (amount := a))).physical == false)
    s!"{rt} {at_} total {total}"
  let (ro, _, ao) := feed [100] lineU (alt := true)
  check "wheel: Option multiplies by 5: a notch is 250 pt" (ro * lineU + ao == pt 250) ""
  -- a reversal in the terminal's cells: three notches down, one up = six rows
  let w := [(1 : Int), 1, 1, -1].foldl (init := (({} : WheelState), (0 : Int))) fun (w, rows) d =>
    let k : MouseKind := if d > 0 then .wheelDown else .wheelUp
    let (n, w) := w.take .tree { kind := k, col := 0, row := 0 } Wheel.cellRowU
    (w, rows + n)
  check "wheel: terminal rows: three notches down and one up are six rows (no drift)"
    (w.2 == 6 && w.1.acc == 0) s!"{w.2} {w.1.acc}"
  -- a small event rounds to one row and carries the overshoot (2.4 trackpad points: 3 pt at 1.25)
  check "wheel: 3 pt from rest: one row, −15 pt carried; five more: no row; the seventh: one"
    (Wheel.advance 0 (pt 3) lineU == (1, -pt 15) &&
      (feed (List.replicate 7 24) lineU).2.1 == [1, 0, 0, 0, 0, 0, 1]) ""
  let sums := (List.range 40).all fun i =>
    let acc : Int := Int.ofNat (i * 977 % 9000) - 4500
    let d : Int := Int.ofNat (i * 7919 % 31000) - 15500
    let (n, r) := Wheel.advance acc d lineU
    n * lineU + r == acc + d && r.natAbs < lineU + Int.natAbs d
  check "wheel: rows × height + remainder = remainder before + distance (40 cases)" sums ""
  check "wheel: another surface starts from no remainder"
    (let w : WheelState := { acc := pt 14, at? := some (.editor 0) }
     (w.take .tree { kind := .wheelDown, col := 0, row := 0 } lineU).2.acc == pt 14) ""

/-- Part 2: the classifier on recorded shapes. -/
def classifier (check : Check) : IO Unit := do
  let ph (as : List Nat) (cross : Nat := 0) : Bool :=
    (through (as.map fun a => wev 0 0 (amount := a) (cross := cross))).physical
  check "classifier: notches are a physical wheel" (ph [100, 100, 100, 100, 100, 100]) ""
  check "classifier: an accelerated wheel (1, 2, 4, 3 steps) is physical"
    (ph [100, 200, 400, 300]) ""
  check "classifier: a trackpad stream (non-integer steps) is not"
    (!ph [10, 30, 70, 120, 150] && !ph [5]) ""
  check "classifier: an event over both axes is a trackpad" (!ph [100] (cross := 40)) ""
  check "classifier: a notch after a trackpad stream is weighed with it (still a trackpad)"
    (!ph [10, 30, 70, 120, 100]) ""
  check "classifier: known misreading: a lone first precise delta of exactly one step"
    (ph [100]) ""
  check "classifier: unknown sizes (scripts, the terminal's reports) are notches"
    ((through [wev 0 0, wev 0 0]).physical &&
      Wheel.distanceU 0 false false == Wheel.notchU) ""
  -- the weights: ½ the newest, ¼ the one before, … (VS Code's loop)
  check "classifier: the weights are ½, ¼, ⅛, 1/16, 1/16"
    (Wheel.weighted ((List.range 5).map fun _ => { x := 0, y := 0, score := 1 }) 0 == 16 &&
     Wheel.weighted [{ x := 0, y := 0, score := 4 }] 0 == 64) ""

/-- Part 3: the C side's words. -/
def words (check : Check) : IO Unit := do
  let hdr (k : UInt32) (a : UInt32) (pair : Bool := false) : UInt32 :=
    k ||| ((3 : UInt32) <<< 3) ||| (a <<< 8) ||| (if pair then Mouse.pairBit else 0)
  let ms := Mouse.decode 10 10 #[hdr 4 30, 5, 5, hdr 7 12 true, 5, 5, hdr 4 300, 5, 5,
    hdr 6 90, 5, 5, hdr 3 20, 5, 5, hdr 6 80 true, 5, 5]
  check "decode: one event per OS scroll event; a pair keeps its larger axis, the other as cross"
    (ms.map (fun m => (m.kind, m.amount, m.cross)) ==
      #[(.wheelDown, 30, 12), (.wheelDown, 300, 0), (.wheelLeft, 90, 0), (.wheelLeft, 80, 20)])
    s!"{ms.map fun m => (repr m.kind, m.amount, m.cross)}"
  let pts := Mouse.decodePt 10 10 100 none #[hdr 4 30, 5, 5, hdr 7 12 true, 5, 7, hdr 3 50, 9, 9]
  check "decodePt: the pair's points stay with its event"
    (pts.size == 2 && pts[1]!.pt == some (9, 9)) ""
  -- the C side's size of an offset (`hund`, modelled by `Mouse.wheelHund`): NaN is no step
  let sizes := [(0.0 / 0.0, 0), (1.0, 100), (-0.1, 10), (2.505, 251), (655.35, 65535),
    (1.0e300, 65535), (1.0 / 0.0, 65535), (-1.0 / 0.0, 65535), (0.0, 0)]
  check "wheelHund: NaN 0, |v| in hundredths rounded, at most 65535"
    (sizes.all fun (v, w) => Mouse.wheelHund v == w)
    s!"{sizes.map fun (v, _) => (v, Mouse.wheelHund v)}"

/-- The rows a wheel run moved, its remainder in wheel units, and whether the surface took it. -/
def travelled (s : State) (es : List Event) (pos : State → Int) (sf : Wheel.Surface) :
    State × Int × Bool :=
  let s' := (LeanTests.Support.evs s es).1
  (s', pos s' - pos s, s'.wheel.at? == some sf)

/-- One consumer: `n` notches at (`c`, `r`) move `pos` by n × 50 pt in rows of `u` units (rows ×
`u` + remainder), the surface `sf` took them, `sel` is unchanged. -/
def consumer (check : Check) (name : String) (s : State) (c r : Nat) (sf : Wheel.Surface)
    (u : Nat) (pos : State → Int) (sel : State → String) (n := 3) (d : Int := 1)
    (horiz := false) : IO Unit := do
  let (s', rows, took) := travelled s (notches n c r d horiz) pos sf
  let want : Int := d * Int.ofNat (n * Wheel.notchU)
  check s!"wheel consumer {name}: {n} notches travel {n} × 50 pt, the selection stays"
    (took && rows != 0 && rows * u + s'.wheel.acc == want && sel s' == sel s)
    s!"rows {rows} rem {s'.wheel.acc} want {want} took {took} sel {sel s} → {sel s'}"

/-- The caret as text. -/
def caret (s : State) : String := s!"{s.buf.cur.line}:{s.buf.cur.col}"

/-- Part 4: every consumer. -/
def consumers (check : Check) : IO Unit := do
  -- the editor, pixel chrome (18-point rows, 7-point columns)
  let e := ResizeScroll.wide 1200 800 5 3
  let l := layout e
  -- a text tab with pixel chrome scrolls by points (its position in wheel units, rows of one)
  let posU (s : State) : Int := Int.ofNat (s.scrollPos * Wheel.unitsPerPt / 100)
  consumer check "editor (vertical)" e (l.text.x + 3) (l.text.y + 2) (.editor 0) 1 posU caret
  let colU := (e.pxGeom.map fun g => g.cellW * Wheel.unitsPerPt / 100).getD 1
  consumer check "editor (horizontal wheel)" e (l.text.x + 3) (l.text.y + 2) (.editorCols 0) colU
    (fun s => s.scrollCol) caret (horiz := true)
  let shm : Mouse := { kind := .wheelDown, col := l.text.x + 3, row := l.text.y + 2 }
  let sh := (LeanTests.Support.evs e [.mouse { shm with mods := { shift := true } }]).1
  check "wheel consumer editor (Shift-wheel): sideways by 50 pt of columns"
    (sh.scrollCol * colU + sh.wheel.acc == Int.ofNat Wheel.notchU && sh.scrollLine == 0) ""
  let hx := (LeanTests.Support.evs e (notches 400 (l.text.x + 3) (l.text.y + 2) (horiz := true))).1
  check "wheel consumer editor (horizontal): clamped to `maxScrollCol`"
    (hx.scrollCol == e.maxScrollCol && e.maxScrollCol > 0) s!"{hx.scrollCol} {e.maxScrollCol}"
  -- the second group: the wheel over it scrolls it (it takes the focus first)
  let g := (LeanTests.Support.evs e [.app (.command .splitEditor)]).1
  let g := g.setBuf ((Buffer.ofString ResizeScroll.wideText).setCursor ⟨5, 3⟩)
  let gl := layout g
  consumer check "editor (the focused one of two groups)" g (gl.text.x + 3) (gl.text.y + 2)
    (.editor g.activeGroup) 1 posU caret
  -- the terminal UI's editor: three rows a notch
  let t := (State.ofDoc { buf := Buffer.ofString ResizeScroll.wideText } 100 30).ensureVisible
  let tl := layout t
  consumer check "editor (terminal UI, three rows a notch)" t (tl.text.x + 3) (tl.text.y + 2)
    (.editor 0) Wheel.cellRowU (fun s => s.scrollLine) caret
  -- the build panel's output
  let out : BuildData := { lines := (List.range 300).toArray.map toString }
  let b := { t with build := { t.build with visible := true, scroll := some 0, data := out } }
  let bl := layout b
  consumer check "build panel" b (bl.panel.x + 3) (bl.panel.y + 3) .panelBuild Wheel.cellRowU
    (fun s => s.build.scroll.getD 0) caret
  -- a panel list (References): the view moves, the selected row stays
  let refs : Array RefEntry := (List.range 200).toArray.map fun i =>
    { path := "/w/a.lean", pos := ⟨i, 0⟩, text := s!"ref {i}" }
  let p := { b with panel := { b.panel with tab := .references, refs, refSel := 2 } }
  let pl := layout p
  consumer check "panel list (References)" p (pl.panel.x + 3) (pl.panel.y + 3) .panelList
    Wheel.cellRowU (fun s => s.panel.refScroll) (fun s => s!"{s.panel.refSel}")
  -- the Explorer tree
  let entries := (List.range 120).toArray.map fun i => (s!"f{i}.lean", false)
  let tr := { t with tree := FileTree.ofRoot "/p" "/", prefs := { t.prefs with sidebar := true } }
  let tr := (tr.withTree (tr.tree.setChildren "/p" entries tr.treeHeight)).1
  let trl := layout tr
  consumer check "Explorer tree" tr (trl.sidebar.x + 2) (trl.sidebar.y + 3) .tree Wheel.cellRowU
    (fun s => s.tree.scroll) caret
  -- the quick pick (the command palette): the list moves, the selection stays
  let (q, _) := Command.palette.run t
  let qg := ((q.pickGeo?).map (·.2)).getD default
  let qsel (s : State) : String := match s.overlay with
    | some (.quickPick q) => s!"{q.sel}" | _ => "closed"
  consumer check "quick pick" q (qg.box.x + 3) (qg.firstItem + 2) .pick Wheel.cellRowU
    (fun s => match s.overlay with | some (.quickPick q) => q.scroll | _ => 0) qsel (n := 1)
  -- the key reference
  let h := { t with mode := .help }
  consumer check "key reference" h 20 10 .help Wheel.cellRowU (fun s => s.helpScroll) caret
  -- the terminal's scrollback (three rows a notch; the wheel up scrolls back)
  let big := String.join ((List.range 300).map fun i => s!"line {i}\r\n")
  let tm0 := { b with panel := { b.panel with tab := .terminal } }
  let body := Terminal.bodyRect (layout tm0)  -- the emulator at the body's size (no resize)
  let vt := Vt.VtScreen.new body.w body.h |>.feed big.toUTF8
  let tm := { tm0 with term := { tm0.term with vt, alive := true } }
  let tml := layout tm
  consumer check "terminal scrollback" tm (tml.panel.x + 3) (tml.panel.y + 3) .terminal
    Wheel.cellRowU (fun s => -(s.term.scroll : Int)) caret (d := -1)
  -- the Welcome page: the page moves (or stays when it fits), the selected item stays
  let w := WelcomeTab.gui
  let wl := layout w
  let (w', _, took) := travelled w (notches 3 (wl.text.x + 10) (wl.text.y + 4))
    (fun s => Welcome.top s (Welcome.area (layout s)).h) .welcome
  check "wheel consumer Welcome: taken, the selected item stays"
    (took && Welcome.selected w' == Welcome.selected w && w'.buf.cur == w.buf.cur) ""
  -- the theme editor's slot list: the rows move, the selected slot (the caret's line) stays
  let te := (Command.run .openThemeEditor WelcomeTab.gui).1.showPage .workbench
  let ta := ThemeEditor.area (layout te)
  consumer check "theme editor list" te (ta.x + 4) (ta.y + 6) .themeList Wheel.cellRowU
    (fun s => ThemeEditor.listTop s s.themeRegions) caret
  -- the completion popup: the rows move, the selected row stays
  let items : Array UICompletionItem := (List.range 40).toArray.map fun i =>
    { label := s!"ab{i}" }
  let cb : State := { docs := #[{ buf := (Buffer.ofString "ab").setCursor ⟨0, 2⟩, doc :=
    { path := "/w/c.lean" } }], cols := 80, rows := 24 }
  let cst : CompletionState := { items, filtered := Array.range 40, prefixStart := ⟨0, 0⟩ }
  let cb := { cb with completion? := some cst }
  let crc := completionRect cb (layout cb) cst
  consumer check "completion popup (a terminal: one row a notch)" cb (crc.x + 2) (crc.y + 1)
    .completion Wheel.notchU (fun s => (s.completion?.map (·.scroll)).getD 0)
    (fun s => s!"{s.completion?.map (·.sel)}")
  -- the pixel tab strip: by points
  let ts := PixelChrome.guiDocs 900 600 ((List.range 12).toArray.map fun i =>
    s!"/w/a_rather_long_file_name_{i}.lean") (dpi := 100)
  let tb := (layout ts).tabBar
  consumer check "tab strip (pixel, by points)" ts (tb.x + 4) tb.y .tabStrip Wheel.unitsPerPt
    (fun s => ((s.tabScrollPx?.map (·.1)).getD 0 : Nat)) caret (n := 1)
  -- the context menu (24 rows of View): the rows move, the highlighted row stays
  let mt : State := { docs := #[{}], cols := 120, rows := 24 }
  let mt := mt.showMenu (MenuTree.items false "View") 0 0 .breadcrumbs
  let mr := match mt.overlay with | some (.contextMenu m) => m.rect | _ => default
  consumer check "context menu (a terminal: one row a notch)" mt (mr.x + 2) (mr.y + 5) .menu
    Wheel.notchU (fun s => match s.overlay with | some (.contextMenu m) => m.scroll | _ => 0)
    (fun s => match s.overlay with | some (.contextMenu m) => s!"{m.sel}" | _ => "closed")
  -- a web tab: the page scrolls itself; the reducer changes nothing
  let wt := { e with docs := e.docs.modify 0 fun d =>
    { d with kind := .web { url := "http://127.0.0.1/x", id := 3 } } }
  let wtl := layout wt
  let wt' := (LeanTests.Support.evs wt (notches 3 (wtl.text.x + 3) (wtl.text.y + 3))).1
  check "wheel consumer web tab: the reducer leaves the page to the web view"
    (wt'.scrollLine == wt.scrollLine && wt'.scrollCol == wt.scrollCol) ""

/-- Part 5: the owner's choices on the wheel — the group without the focus scrolls without
taking it, Option is five times faster in the terminal too, a trackpad point is 1.25 points. -/
def choices (check : Check) : IO Unit := do
  -- two groups; the focused one (right) has a selection, the other (left) is scrolled by the wheel
  let e := ResizeScroll.wide 1200 800 5 3
  let g := (LeanTests.Support.evs e [.app (.command .splitEditor)]).1
  let g := (g.setBuf ((Buffer.ofString ResizeScroll.wideText).setCursor ⟨5, 3⟩)).setAnchor
    (some ⟨4, 1⟩)
  let gl := layout g
  let (c2, r2) := (gl.text2.x + 3, gl.text2.y + 2)
  -- (the other group's text tab scrolls by points: its position in points)
  let otherTop (s : State) : Nat := s.swapped.scrollPos / 100
  let same (a b : State) : Bool :=
    a.activeGroup == b.activeGroup && a.focus == b.focus && a.buf.cur == b.buf.cur &&
      a.anchor == b.anchor && a.scrollLine == b.scrollLine &&
      a.swapped.buf.cur == b.swapped.buf.cur && a.swapped.anchor == b.swapped.anchor
  let g' := (LeanTests.Support.evs g (notches 3 c2 r2)).1
  let rows : Int := Int.ofNat (otherTop g') - Int.ofNat (otherTop g)
  check "wheel over the other group: it scrolls 3 × 50 pt, focus, caret and selection stay"
    (gl.text2.w > 0 && same g g' && rows > 0 &&
      g'.wheel.at? == some (.editor (1 - g.activeGroup)) &&
      rows * Int.ofNat Wheel.unitsPerPt + g'.wheel.acc == Int.ofNat (3 * Wheel.notchU))
    s!"rows {rows} group {g.activeGroup}→{g'.activeGroup} focus {repr g'.focus} \
      caret {caret g}→{caret g'}"
  -- the focus elsewhere (the Explorer) stays there too
  let gs := { g with focus := .sidebar }
  let gs' := (LeanTests.Support.evs gs (notches 2 c2 r2)).1
  check "wheel over the other group: the focus on another pane stays there"
    (same gs gs' && otherTop gs' > otherTop gs) s!"{repr gs'.focus} {otherTop gs'}"
  -- a press there still focuses it
  let gp := (LeanTests.Support.evs g [.mouse { kind := .press, col := c2, row := r2 }]).1
  check "a press in the other group still focuses it" (gp.activeGroup != g.activeGroup) ""
  -- the terminal: Option-wheel five times faster, in the scrollback and the alternate screen
  let t := (State.ofDoc { buf := Buffer.ofString ResizeScroll.wideText } 100 30).ensureVisible
  let out : BuildData := { lines := #[] }
  let b := { t with build := { t.build with visible := true, scroll := some 0, data := out },
                    panel := { t.panel with tab := .terminal } }
  let body := Terminal.bodyRect (layout b)
  let big := String.join ((List.range 300).map fun i => s!"line {i}\r\n")
  let vt := Vt.VtScreen.new body.w body.h |>.feed big.toUTF8
  let tm := { b with term := { b.term with vt, alive := true } }
  let tml := layout tm
  let (tc, tr) := (tml.panel.x + 3, tml.panel.y + 3)
  let plain := (LeanTests.Support.evs tm [wev tc tr (-1)]).1
  let fast := (LeanTests.Support.evs tm [wev tc tr (-1) (alt := true)]).1
  check "terminal: Option-wheel scrolls the scrollback five times as far (15 rows a notch)"
    (plain.term.scroll == 3 && fast.term.scroll == 15) s!"{plain.term.scroll} {fast.term.scroll}"
  let alt := { tm with term := { tm.term with vt := tm.term.vt.feed "\x1b[?1049h".toUTF8 } }
  let (_, ca) := LeanTests.Support.evs alt [wev tc tr (-1) (alt := true)]
  let up := Terminal.keyBytes alt.term .up {}
  let sent := ca.foldl (init := 0) fun n c => match c with
    | .io (.ptyInput _ k) => n + k.data.size / max up.size 1 | _ => n
  check "terminal: … and in the alternate screen sends five times the keys (15 Up a notch)"
    (sent == 15) s!"{sent}"
  -- the trackpad: 1.25 points a point
  check "trackpad: a precise delta of 1 point scrolls 1.25 points, 25 points 31.25"
    (Wheel.distanceU 10 false false * 100 == 125 * Wheel.unitsPerPt &&
      Wheel.distanceU 250 false false * 100 == 3125 * Wheel.unitsPerPt) ""
  let (rp, _, ap) := feed (List.replicate 100 10) lineU
  check "trackpad: a hundred 0.1-step precise events travel 10 steps = 125 pt"
    (rp * lineU + ap == pt 125) s!"{rp} {ap}"

/-- Part 5: the wheel during a selection drag. -/
def dragChecks (check : Check) : IO Unit := do
  for px in [true, false] do
    let shell := if px then "pixel chrome" else "cells"
    let s := ResizeScroll.wheeled px 0 0
    let t := (layout s).text
    let (c, r) := (t.x + 10, t.y + 8)
    let ev (kind : MouseKind) (row : Nat) : Event :=
      .mouse { kind, button := .left, col := c, row }
    let (s1, _) := update s (ev .press r)
    let (s2, _) := update s1 (ev .drag (r + 1))
    let (s3, _) := LeanTests.Support.evs s2 (notches 5 c (r + 1))
    let (w3, _) := LeanTests.Support.evs s (notches 5 c (r + 1))
    let want := s3.scrollLine + 9
    check s!"wheel during a drag ({shell}): the caret follows to the line under the pointer"
      (s3.scrollLine > 0 && s3.buf.cur == ⟨want, 10⟩ && s3.anchor == some ⟨8, 10⟩)
      s!"{s3.scrollLine} {repr s3.buf.cur} {repr s3.anchor} {repr s2.buf.cur}"
    check s!"wheel during a drag ({shell}): the view stays where the wheel put it"
      ((s3.scrollLine, s3.scrollSub) == (w3.scrollLine, w3.scrollSub))
      s!"{(s3.scrollLine, s3.scrollSub)} {(w3.scrollLine, w3.scrollSub)}"
    let (s4, _) := update s3 (ev .release (r + 1))
    check s!"wheel during a drag ({shell}): a release without a move keeps selection and scroll"
      (s4.drag.isNone && s4.buf.cur == s3.buf.cur && s4.anchor == s3.anchor &&
        (s4.scrollLine, s4.scrollSub) == (s3.scrollLine, s3.scrollSub))
      s!"{repr s4.buf.cur} {repr s4.anchor} {s4.scrollLine}"
    -- the wheel right after the press: the selection grows from the press
    let (p3, _) := LeanTests.Support.evs s1 (notches 5 c r)
    check s!"wheel during a drag ({shell}): right after the press, the selection grows too"
      (p3.buf.cur == ⟨p3.scrollLine + 8, 10⟩ && p3.anchor == some ⟨8, 10⟩)
      s!"{repr p3.buf.cur} {repr p3.anchor}"
    -- no drag: the wheel leaves the caret where it was
    check s!"wheel without a drag ({shell}): the caret stays"
      (w3.buf.cur == ⟨0, 0⟩ && w3.anchor.isNone) s!"{repr w3.buf.cur}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  pure check
  classifier check
  words check
  consumers check
  choices check
  dragChecks check

end WheelTests
