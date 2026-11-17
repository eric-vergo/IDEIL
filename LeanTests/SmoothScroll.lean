/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PaneScroll
import LeanTests.Library
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Smooth scrolling

Run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP7-FE17-smooth-scrolling.md`). With the
`smoothScrolling` setting on, a wheel notch and the editor's keys and jumps ease to their target
over 125 ms on VS Code's curve, as observed in the pinned VS Code
(`docs/measurements/smooth-scrolling.md`):

1. **the curve** (`SmoothScroll.Ease`): a 50 point notch's positions at 120 Hz frames are within two
   points of VS Code's observed ones, frame by frame, and it ends at the target exactly; a jump of
   many views is composed (three quarters of a view, the middle skipped, the last three quarters);
2. **interruption**: a second notch 60 ms into an ease eases on from where the view is to the old
   target plus 50, over another 125 ms;
3. **no drift**: a list's eased notches posted at uneven frame times travel exactly 50 points each;
4. **the reducer**: the editor's notch, Page Down and a key during an ease; a trackpad's precise
   deltas are not eased; with the setting off every scroll is as before; switching it off ends an
   ease at its target; nothing is left running once an ease is over;
5. **the setting**: off by default, its config key read and written, the palette command;
6. **the last surfaces by points**: the build output (VS Code's Output view) and the Library page
   (as the Welcome page) scroll by points, a notch 50 and a hundred precise deltas 125.
-/

namespace SmoothScrollTests

open Ideil.Core Ideil.Term Ideil.UI IdeilGui SmoothScroll
open LeanTests.Support (Check)

/-- VS Code's positions of one notch (50 px) in the frames after it, at 120 Hz (the notch of the
second run in `docs/measurements/smooth-scrolling.md`): the first changed frame on. -/
def observed : List Int := [10, 17, 24, 29, 34, 38, 41, 43, 46, 47, 48, 49, 49, 49, 49, 50]

/-- The frame times of a 120 Hz display from `t0` (ms, rounded): `t0 + 8.333 × k`. -/
def frames (t0 n : Nat) : List Nat := (List.range n).map fun k => t0 + (k + 1) * 8333 / 1000

/-- The pure ease: the curve against VS Code's, the end, a composed jump, a retarget. -/
def curve (check : Check) : IO Unit := do
  let e : Ease := { start := 0, target := 50, t0 := 1000 }
  -- VS Code's first frame comes about one frame after the notch: the frames from 8 ms on
  let ours := (frames 1000 16).map e.pos
  let off := (ours.zip observed).map fun (a, b) => (a - b).natAbs
  check "smooth: a notch's 16 frames at 120 Hz are within two points of VS Code's"
    (off.all (· ≤ 2) && ours.length == observed.length) s!"{ours} vs {observed}"
  check "smooth: the positions only grow and end at the target exactly"
    ((ours.zip ours.tail).all (fun (a, b) => a ≤ b) && e.pos 1125 == 50 && e.pos 5000 == 50 &&
      e.pos 1124 < 50 && e.pos 1000 == 0) s!"{ours}"
  check "smooth: the ease lasts 125 ms (VS Code's smoothScrollDuration)"
    (!e.over 1124 && e.over 1125 && durationMs == 125) ""
  -- upwards the same curve
  let up : Ease := { start := 50, target := 0, t0 := 0 }
  check "smooth: upwards the same curve" (((frames 0 15).map up.pos).zip ours |>.all
    fun (a, b) => a == 50 - b) s!"{(frames 0 15).map up.pos}"
  -- a jump of ten views (777 point view): three quarters of a view in the first third of the time
  let j : Ease := { start := 0, target := 7770, t0 := 0, view := 777 }
  let cut := durationMs * cutPct / 100
  check "smooth: a jump over 2.5 views goes three quarters of a view in the first third, then \
      from three quarters of a view before the target"
    (j.pos (cut - 1) ≤ 583 && j.pos (cut - 1) > 500 && j.pos cut == 7770 - 582 &&
      j.pos 125 == 7770 && j.pos 124 < 7770) s!"{j.pos (cut - 1)} {j.pos cut}"
  -- a second notch 60 ms in: from where the view is to the old target plus 50
  let cur := e.pos 1060
  let e2 := e.retarget cur 100 1060
  let ps := (frames 1060 20).map e2.pos
  check "smooth: a notch 60 ms into an ease eases on from where the view is to 100 over 125 ms"
    (e2.start == cur && (ps.zip ps.tail).all (fun (a, b) => a ≤ b) && e2.pos 1185 == 100 &&
      e2.pos 1184 < 100 && (ps.headD 0) ≥ cur) s!"{cur} {ps}"
  -- the editor's step: whole points from the start, the target at the end
  let ed : Ease := { start := 1234, target := 1234 + 50 * 100, t0 := 0 }
  check "smooth: the editor's positions are whole points from the start, the target at the end"
    ((frames 0 14).all (fun t => (step ed t - 1234) % 100 == 0) && step ed 125 == 1234 + 5000) ""

/-- The scene: the 300-line Lean tab at 1440 × 900 points, with smooth scrolling on or off. -/
def scene (on : Bool) : State := { PaneScroll.base with smoothScroll := on }

/-- A point over the focused editor's text. -/
def edPt (s : State) : Nat × Nat :=
  match (layout s).px with
  | some p => match p.tiles.find? (·.name == "editor") with
    | some t => (t.x + 120, t.y + 120)
    | none => (600, 300)
  | none => (600, 300)

/-- `s` after a tick at `now` (the shell's clock) and the step after the batch
(`State.afterEvents`, which advances the eases). -/
def tick (s : State) (now : Nat) : State :=
  PixelHitPath.settle (update s (.tick now)).1.afterEvents.1

/-- `s` after ticks at `ts`, with the editor's position after each. -/
def ticks (s : State) (ts : List Nat) (pos : State → Nat) : State × List Nat :=
  ts.foldl (fun (s, ps) t => let s := tick s t; (s, ps ++ [pos s])) (s, [])

/-- The editor's position in points. -/
def edPos (s : State) : Nat := s.scrollPos / 100

/-- The editor: a notch, a second notch, Page Down, a trackpad, the setting off. -/
def editor (check : Check) : IO Unit := do
  let s0 := tick (scene true) 1000
  let (x, y) := edPt s0
  -- off: the notch moves 50 points at once, as before
  let off := PaneScroll.wheel (tick (scene false) 1000) x y
  check "smooth off: a notch moves the editor 50 points at once, nothing eases"
    (edPos off == 50 && !off.smooth.active) s!"{edPos off}"
  let s1 := PaneScroll.wheel s0 x y
  check "smooth on: right after a notch the editor is still where it was, easing to 50"
    (edPos s1 == 0 && s1.smooth.active &&
      (s1.smooth.editor?.map (·.ease.target)) == some (5000 : Int)) s!"{edPos s1}"
  let (s2, ps) := ticks s1 (frames 1000 16) edPos
  check "smooth on: the notch eases over 15 frames at 120 Hz and ends at 50 exactly"
    ((ps.zip ps.tail).all (fun (a, b) => a ≤ b) && ps.getLast? == some 50 &&
      (ps.filter (· < 50)).length ≥ 12 && !s2.smooth.active) s!"{ps}"
  -- a second notch 60 ms in: the target is 100, from where the view is
  let (s3, _) := ticks s1 [1008, 1017, 1025, 1033, 1042, 1050, 1058] edPos
  let s3 := { s3 with nowMs := 1060 }
  let at60 := edPos s3
  let s4 := PaneScroll.wheel s3 x y
  let (s5, ps2) := ticks s4 (frames 1060 18) edPos
  check "smooth on: a second notch 60 ms in eases on to 100 without a jump back"
    (edPos s4 == at60 && ps2.all (· ≥ at60) && ps2.getLast? == some 100 && !s5.smooth.active)
    s!"{at60} {ps2}"
  -- Page Down eases; the caret moves at once
  let k := PixelHitPath.runE s0 [.key .pageDown {}]
  let (_, kp) := ticks k (frames 1000 16) edPos
  let off2 := PixelHitPath.runE (tick (scene false) 1000) [.key .pageDown {}]
  check "smooth on: Page Down eases to the position it scrolls to with the setting off"
    (edPos k == 0 && k.buf.cur.line == off2.buf.cur.line && kp.getLast? == some (edPos off2) &&
      edPos off2 > 0 && (kp.filter (· != edPos off2)).length ≥ 10) s!"{kp} {edPos off2}"
  -- a key that does not scroll leaves the ease running; one that does aims it again
  let k3 := PixelHitPath.runE (tick k 1040) [.key .pageDown {}]
  let (_, kp3) := ticks k3 (frames 1040 16) edPos
  let off3 := PixelHitPath.runE off2 [.key .pageDown {}]
  check "smooth on: a second Page Down during the ease goes on to the second page"
    (kp3.getLast? == some (edPos off3) && kp3.all (· ≥ edPos (tick k 1040))) s!"{kp3}"
  -- a trackpad's precise deltas are not eased
  let tp := (List.range 6).foldl (fun s _ => PaneScroll.wheel s x y 37) s0
  check "smooth on: a trackpad's precise deltas move at once, nothing eases"
    (edPos tp > 0 && !tp.smooth.active) s!"{edPos tp}"
  -- the setting off during an ease: at the target at once
  -- (a command shows the caret's line, as without the setting: the same command after a notch)
  let sw := PixelHitPath.settle (update s1 (.app (.command .toggleSmoothScrolling))).1
  let ow := PixelHitPath.settle (update off (.app (.command .toggleSmoothScrolling))).1
  check "smooth: switched off during an ease, nothing eases and the editor is where the command \
      leaves it after a notch without the ease"
    (!sw.smoothScroll && edPos sw == edPos ow && !sw.smooth.active)
    s!"{edPos sw} {edPos ow}"
  -- a key that does not move the caret (Escape) during the ease leaves it running to 50
  -- (the caret on line 20 first, so it stays in view)
  let q0 := PixelHitPath.runE s0 ((List.range 20).map fun _ => .key .down {})
  let q1 := tick (PaneScroll.wheel q0 x y) 1030
  let kq := PixelHitPath.settle (update q1 (.key .esc {})).1
  let (_, kqp) := ticks kq (frames 1030 16) edPos
  check "smooth on: a key that scrolls nothing leaves the ease running to its target"
    (edPos q0 == 0 && kqp.getLast? == some 50 && kqp.all (· ≥ edPos q1)) s!"{kqp}"

/-- A list (the command palette's rows): notches at uneven frame times travel exactly. -/
def list (check : Check) : IO Unit := do
  let s0 := PixelHitPath.run1 (tick (scene true) 1000) .palette
  let some G := PxPick.geo? s0 | check "smooth list: geometry" false ""; return
  let (x, y) := (G.list.x + 40, G.list.y + 30)
  let pos (s : State) : Nat :=
    ((PaneScroll.pickOf s).map fun q => q.scroll * 22 + q.scrollSub).getD 0
  let s1 := PaneScroll.wheel s0 x y
  check "smooth list: right after a notch the list is where it was"
    (pos s1 == 0 && s1.smooth.active)
    s!"{pos s1}"
  -- frames 7 to 19 ms apart, two more notches during the ease
  let gaps := [7, 19, 11, 8, 16, 9, 13, 7, 18, 8, 12, 10, 17, 9, 8, 14, 9, 11, 19, 8, 12, 7, 15]
  let mut s := s1
  let mut t := 1000
  let mut ps := #[]
  for (g, i) in gaps.zipIdx do
    t := t + g
    s := tick s t
    ps := ps.push (pos s)
    if i == 2 || i == 5 then s := PaneScroll.wheel s x y
  check "smooth list: three notches at uneven frames travel 150 points exactly, never back"
    (pos s == 150 && !s.smooth.active && (ps.toList.zip ps.toList.tail).all fun (a, b) => a ≤ b)
    s!"{ps}"
  -- off: as before
  let off := PaneScroll.wheel (PixelHitPath.run1 (tick (scene false) 1000) .palette) x y
  check "smooth off: a notch moves the list 50 points at once" (pos off == 50) s!"{pos off}"

/-- The setting: default, config, palette. -/
def setting (check : Check) : IO Unit := do
  let st : State := {}
  check "smooth setting: off by default" (!st.smoothScroll) ""
  let c := UIConfig.ofLines #["version = 1", "smoothScrolling = on"]
  check "smooth setting: the config key is read" (c.smoothScrolling == some true) ""
  check "smooth setting: written back as it was read"
    ((UIConfig.ofLines c.toLines).smoothScrolling == some true &&
      c.toLines.contains "smoothScrolling = on") s!"{c.toLines}"
  check "smooth setting: not written while never set"
    (!(({} : UIConfig).toLines.any (·.startsWith "smoothScrolling"))) ""
  let s := ({ State.ofDoc {} 80 24 with configOn := true } : State).withConfig (some (some c))
  check "smooth setting: the config switches it on" s.smoothScroll ""
  let (t, _) := update s (.app (.command .toggleSmoothScrolling))
  check "smooth setting: the palette command switches it off, and the change is saved"
    (!t.smoothScroll && t.uiConfig.smoothScrolling == some false)
    s!"{repr t.uiConfig.smoothScrolling}"
  let (t2, _) := update t (.app (.command .toggleSmoothScrolling))
  check "smooth setting: on again, saved as on"
    (t2.smoothScroll && t2.uiConfig.smoothScrolling == some true) ""
  check "smooth setting: the palette names it, app only"
    (Command.title .toggleSmoothScrolling == "View: Toggle Smooth Scrolling" &&
      Command.guiOnly .toggleSmoothScrolling) ""
  -- the terminal never eases
  let term := { State.ofDoc { buf := Buffer.ofString (String.join ((List.range 200).map
    fun i => s!"l{i}\n")) } 80 24 with smoothScroll := true }
  let (tt, _) := update term (.mouse { kind := .wheelDown, col := 10, row := 5 })
  check "smooth setting: the terminal UI scrolls at once" (tt.scrollLine > 0 && !tt.smooth.active)
    s!"{tt.scrollLine}"

/-- A wheel event `up` or down at (`x`, `y`) through the shell's point events and the reducer,
settled (`amount`: hundredths of a step, 0 a notch). -/
def wheelAt (s : State) (x y : Nat) (up : Bool) (amount : Nat := 0) : State :=
  let (s, ms, _) := pxPass s #[PaneScroll.at_ s (if up then .wheelUp else .wheelDown) x y amount]
  PixelHitPath.settle (ms.foldl (fun s m => (update s (.mouse m)).1) s)

/-- The build output by points (VS Code's Output view scrolls by pixels). -/
def buildOutput (check : Check) : IO Unit := do
  let lines := (List.range 300).map fun i => s!"line {i} of the build"
  let s0 := PixelHitPath.settle { PaneScroll.base with
    build := { data := { lines := lines.toArray, summary := "exit 0" }, visible := true },
    panel := { PaneScroll.base.panel with tab := .build } }
  let some p := (layout s0).px | check "points build: layout" false ""; return
  let (x, y) := (p.panel.x + 200, p.panel.y + p.panel.h / 2)
  let body := s0.buildBodyRows (layout s0).panel.h
  let pos (s : State) : Nat := s.build.firstLine body * s.rowHund + s.build.subShown body
  let p0 := pos s0
  let s1 := wheelAt s0 x y true
  check "points build: a notch up moves the output 50 points, by part of a line"
    (p0 - pos s1 == 5000 && s1.build.subShown body > 0) s!"{p0} {pos s1}"
  let tile := ((layout s1).px.bind fun p => p.tiles.find? (·.name == "panel"))
  check "points build: the panel's cells drawn moved up by that part of a line"
    ((tile.map (·.dy)) == some (s1.build.subShown body)) s!"{repr (tile.map (·.dy))}"
  let scr := LeanTests.Support.frame s1
  let nextLine := s1.build.firstLine body + body
  let extra := scr.extra.any fun (_, _, row) =>
    (String.ofList (row.toList.map (·.ch))).contains s!"line {nextLine} "
  check "points build: the line after the body is drawn in part under it" extra
    s!"{nextLine} {scr.extra.size}"
  let s2 := (List.range 100).foldl (fun s _ => wheelAt s x y true 10) s0
  check "points build: a hundred 0.1-step precise deltas are 125 points" (p0 - pos s2 == 12500)
    s!"{p0 - pos s2}"
  let s3 := wheelAt s1 x y false
  check "points build: a notch back down follows the tail again"
    (s3.build.scroll.isNone && s3.build.subShown body == 0) s!"{repr s3.build.scroll}"
  let k := PixelHitPath.settle (update { s1 with focus := .panel } (.key .up {})).1
  check "points build: a key shows whole lines" (k.build.subShown body == 0) ""

/-- The Library page by points, as the Welcome page: the page scrolls as one, its top margin too. -/
def libraryPage (check : Check) : IO Unit := do
  let (items, _) ← LeanTests.Library.shipped
  let many := (List.range 6).foldl (fun a k => a ++ items.map fun it =>
    { it with id := s!"{it.id}{k}" }) #[]
  let s := PixelHitPath.run1 (PixelHitPath.scene 1440 700 #["/w/a.lean"]) .libraryOpen
  let s0 := PixelHitPath.runE s
    [.app (.libraryScanned { items := many, dir := "/lib", lean := "4.35.0" })]
  let some r := PxLibrary.area? s0 | check "points library: the page" false ""; return
  let (x, y) := (r.x + 200, r.y + r.h / 2)
  let h := (Library.area (layout s0)).h
  let rs := Library.rows s0.library
  let pos (s : State) : Nat :=
    (List.range (Library.top s h)).foldl (fun a j => a + PxLibrary.scrollH rs j) 0 +
      Library.subShown s h
  let s1 := wheelAt s0 x y false
  check "points library: a notch is 50 points, by part of a row; the selection stays"
    (pos s1 == 50 && Library.selected? s1 == Library.selected? s0)
    s!"{pos s1}"
  let s2 := wheelAt s0 x (r.y + r.h - 3) false
  check "points library: the wheel anywhere on the page, a gap between rows too" (pos s2 == 50)
    s!"{pos s2}"
  let s3 := (List.range 100).foldl (fun s _ => wheelAt s x y false 10) s0
  check "points library: a hundred 0.1-step precise deltas are 125 points" (pos s3 == 125)
    s!"{pos s3}"
  -- 10 points more: inside a row
  let s4 := (List.range 8).foldl (fun s _ => wheelAt s x y false 10) s1
  let pl := PxLibrary.placed s4 r
  check "points library: the rows drawn moved up by the points, the first cut by the page's top"
    (pos s4 == 60 && Library.subShown s4 h > 0 &&
      (pl[0]?.map fun p => decide (p.box.y < r.y)) == some true)
    s!"{pos s4} {r.y} {repr (pl.map (·.box.y))}"
  let deep := (List.range 200).foldl (fun s _ => wheelAt s x y false) s0
  let last := (PxLibrary.placed deep r).back?
  check "points library: at the end the last row ends at the page's bottom"
    ((last.map fun p => p.j + 1 == rs.size && p.box.y + p.box.h == r.y + r.h).getD false)
    s!"{repr (last.map fun p => (p.j, p.box.y + p.box.h))} {r.y + r.h} {rs.size}"
  -- smooth: a notch on the page eases too
  let e0 := tick { s0 with smoothScroll := true } 1000
  let e1 := wheelAt e0 x y false
  let (e2, ps) := ticks e1 (frames 1000 16) pos
  check "smooth library: a notch on the page eases to 50 points"
    (pos e1 == 0 && ps.getLast? == some 50 && (ps.filter (· < 50)).length ≥ 10 &&
      !e2.smooth.active) s!"{ps}"

/-- Every smooth-scrolling check, and the last two surfaces by points. -/
def run (check : Check) : IO Unit := do
  curve check
  editor check
  list check
  setting check
  buildOutput check
  libraryPage check

end SmoothScrollTests
