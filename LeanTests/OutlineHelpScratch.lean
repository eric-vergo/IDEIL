/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PaneScroll
import LeanTests.SmoothScroll
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# The OUTLINE section, the key reference and the scratchpad by points

Run from `LeanTests/Gui.lean`'s `main` (`docs/design/scrolling.md`). With
pixel chrome the last three surfaces that scrolled by rows scroll by points, as VS Code's Outline
view and Keyboard Shortcuts list do (and as the build output, for the scratchpad): a position is
the first row shown and the points of it scrolled out; the rows are drawn moved by those points,
the row after the last whole row in part. Checked on a 1440 × 900 point scene with 18 point cells,
for each surface:

1. **distance**: through the shared wheel path a notch is 50 points, Option makes it five times
   that, a hundred 0.1-step precise deltas are 125, and a recorded trackpad swipe travels the same
   distance at 120 and 60 Hz (the editor's distance for that swipe); at the end the last row ends
   at the view's bottom (the scratchpad: the oldest whole page);
2. **hit**: at every whole-point offset of a row, a press in the visible part of the drawn rows
   lands on the row drawn there, through the shell's hit map (`Mouse.nextRow`) and the reducer (the
   OUTLINE section jumps to its symbol, the scratchpad runs the row's command again; the key
   reference's rows are not targets, so the row under the pointer is the one its painter hovers);
3. **frame**: the rows are drawn moved (the scratchpad's window one row longer, its input line in
   place); the slider follows the part of a row;
4. **keys and jumps** move by whole rows; the frame trace's `lp` is the surface's position;
5. **smooth scrolling** eases a notch over each to the same 50 points;
6. **terminal**: the terminal UI still scrolls them by rows;
7. **the hover through the shell**: a notch over the hover through one step of the GUI shell's loop
   scrolls it (the range the shell's point pass sets is kept for the reducer).
-/

namespace OutlineHelpScratch

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)
open PaneScroll (at_ wheel wheels press rowsAt heights monotone swipeTrace)

/-- A wheel event `kind` at window point (`x`, `y`) with modifiers `mods` through the shell's point
events and the reducer, settled (`amount`: hundredths of a step, 0 a notch). -/
def wheelK (s : State) (kind : MouseKind) (x y : Nat) (amount : Nat := 0) (mods : Mods := {}) :
    State :=
  let m := { at_ s kind x y amount with mods }
  let (s, ms, _) := pxPass s #[m]
  PixelHitPath.settle (ms.foldl (fun s m => (update s (.mouse m)).1) s)

/-- `s` after the wheel events of `amounts` (hundredths of a step) of `kind`, `per` of them in each
pass of the shell's point events (one a frame at 120 Hz, two at 60 Hz). -/
def swipeK (s : State) (kind : MouseKind) (x y : Nat) (amounts : List Nat) (per : Nat) :
    State := Id.run do
  let mut s := s
  let mut rest := amounts
  while !rest.isEmpty do
    let now := rest.take per
    rest := rest.drop per
    let (s', ms, _) := pxPass s (now.toArray.map fun a => at_ s kind x y a)
    s := PixelHitPath.settle (ms.foldl (fun s m => (update s (.mouse m)).1) s')
  return s

/-- The editor's travel in points for the recorded swipe (the measured path of the pixel scroll
checks): the reference every surface's swipe is checked against. It takes `()`, so the program
computes it in the check that uses it and not when it starts. -/
def editorSwipe (_ : Unit) : Nat :=
  let base := PaneScroll.base
  match (layout base).px.bind fun p => (p.tiles.find? (·.name == "editor")).map (p, ·) with
  | some (ep, et) =>
    let er := ep.tileRect et
    (PaneScroll.swipe base (er.x + 200) (er.y + 200) swipeTrace 1).scrollPos / 100
  | none => 0

/-! ### The OUTLINE section -/

/-- The scene's OUTLINE section: its symbol rows (`body`), their view in points and a point in it.
-/
structure OutlineGeo where
  /-- The symbol rows the section shows. -/
  body : Nat
  /-- The rows' view in points. -/
  view : PxRect
  /-- The layout. -/
  l : Layout
  /-- The rows' header flags. -/
  hdr : Array Bool

/-- The OUTLINE section of `s`, `none` without one. -/
def outlineGeo? (s : State) : Option OutlineGeo := do
  let l := layout s
  let p ← l.px
  let hdr := PxSide.headerFlags s l
  let orc := Chrome.outlineRect s l
  if orc.h < 2 then none
  return { body := orc.h - 1, view := PxSide.outlineBody s l p hdr, l, hdr }

/-- The section's position in points: the rows above the first shown and the part of it. -/
def outlinePos (s : State) : Nat :=
  let l := layout s
  let body := (Chrome.outlineRect s l).h - 1
  Chrome.outlineScroll s body * VsM.rowH + PxSide.outlineSub s l

/-- The scene with its three hundred declarations in the OUTLINE section (`v0` on line 0 …). -/
def outlineScene : State :=
  let syms := (Array.range 300).map fun i =>
    ({ name := s!"v{i}", kind := "def", depth := 0, range := (⟨i, 0⟩, ⟨i, 9⟩),
       selection := (⟨i, 4⟩, ⟨i, 4 + (toString i).length + 1⟩) } : UISymbol)
  PixelHitPath.settle (PaneScroll.base.modifyDoc fun d =>
        { d with symbols := syms, symbolsGot := some d.editGen })

/-- The OUTLINE section's checks. -/
def outline (check : Check) : IO Unit := do
  let editorSwipe := editorSwipe ()
  let s0 := outlineScene
  let n := s0.cur.symbols.size
  let some G := outlineGeo? s0 | check "points outline: the section" false ""; return
  check "points outline: the scene's section has more symbols than rows" (n > G.body + 10)
    s!"{n} {G.body}"
  let (x, y) := (G.view.x + 60, G.view.y + 10)
  let s1 := wheel s0 x y
  check "points outline: a notch is 50 points, by part of a row; the caret and the tree stay"
    (outlinePos s1 == 50 && PxSide.outlineSub s1 (layout s1) == 6 &&
      s1.buf.cur == s0.buf.cur && s1.tree.scroll == s0.tree.scroll) s!"{outlinePos s1}"
  check "points outline: the frame trace's pane position (`lp`) is the section's"
    (FrameTrace.paneField s1 == "5000") s!"{FrameTrace.paneField s1}"
  check "points outline: Option makes a notch 250 points"
    (outlinePos (wheelK s0 .wheelDown x y (mods := { alt := true })) == 250)
    s!"{outlinePos (wheelK s0 .wheelDown x y (mods := { alt := true }))}"
  check "points outline: a hundred 0.1-step precise deltas are 125 points"
    (outlinePos (wheels s0 x y 100 10) == 125) s!"{outlinePos (wheels s0 x y 100 10)}"
  let t120 := outlinePos (swipeK s0 .wheelDown x y swipeTrace 1)
  let t60 := outlinePos (swipeK s0 .wheelDown x y swipeTrace 2)
  check "points outline: a trackpad swipe travels the same distance at 120 and 60 Hz, the \
      editor's distance" (t120 == t60 && t120 == editorSwipe) s!"{t120} {t60} {editorSwipe}"
  let back := wheelK s1 .wheelUp x y
  check "points outline: a notch up comes back to the top" (outlinePos back == 0) ""
  let deep := wheels s0 x y 400
  check "points outline: at the end the last row ends at the bottom of the section's rows"
    (outlinePos deep == (n - G.body) * VsM.rowH && PxSide.outlineSub deep (layout deep) == 0)
    s!"{outlinePos deep} {(n - G.body) * VsM.rowH}"
  -- the rows drawn moved up, the row after them in part, cut at the section's rows
  let ops := PxSide.ops s1
  let clip := ChromeOp.clip G.view.x G.view.y G.view.w G.view.h
  let firstShown := (s1.cur.symbols[Chrome.outlineScroll s1 G.body]?.map (·.name)).getD "?"
  let afterName := (s1.cur.symbols[Chrome.outlineScroll s1 G.body + G.body]?.map (·.name)).getD "?"
  let textY (t : String) : Option Nat := ops.findSome? fun
    | .text _ y tt .. => if tt == t then some y else none | _ => none
  check "points outline: the rows are drawn moved up by the part of a row, cut at the section"
    (ops.contains clip && (textY firstShown).any (· < G.view.y) && (textY afterName).isSome)
    s!"{textY firstShown} {G.view.y} {textY afterName}"
  -- a press at every offset lands on the drawn row
  let mut bad : Array String := #[]
  let mut presses := 0
  for k in [0:22] do
    let s := PixelHitPath.settle { s0 with outlineScroll? := some 3, outlineSub := k }
    for r in rowsAt k 22 G.body do
      for yy in heights G.view.y G.view.h 22 k r do
        let s' := press s x yy
        presses := presses + 1
        if s'.buf.cur.line != 3 + r then
          bad := bad.push s!"offset {k} row {r} y {yy}: line {s'.buf.cur.line}"
  check s!"points outline: a press jumps to the drawn row's symbol at every offset \
      ({presses} presses)" (bad.isEmpty && presses > G.body + 20 * 4) s!"{bad.extract 0 6}"
  -- the slider follows the part of a row (shown while the pointer is over the section)
  let at3 (k : Nat) : State :=
    PixelHitPath.settle
      { s0 with outlineScroll? := some 3, outlineSub := k, hoverPt := some (x, y) }
  let thumb (k : Nat) : Option Nat := do
    let s := at3 k
    let l := layout s
    let p ← l.px
    let t ← PxSide.outlineThumb? s l p (PxSide.headerFlags s l)
    -- drawn as the section's slider
    if !(PxSide.ops s l).any (fun | .rect tx ty 8 _ .. => tx == t.x && ty == t.y | _ => false) then
      none
    return t.y
  let ts := (List.range 22).map thumb
  check "points outline: the slider is drawn and its thumb follows the part of a row"
    (monotone ts && thumb 0 != thumb 21) s!"{ts}"
  check "points outline: no slider while the pointer is elsewhere"
    (!(PxSide.ops (PixelHitPath.settle { s0 with outlineScroll? := some 3, hoverPt := none })).any
      fun | .rect _ _ 8 _ _ _ 133 => true | _ => false) ""
  -- following the cursor: whole rows
  check "points outline: following the cursor shows whole rows"
    (PxSide.outlineSub (PixelHitPath.settle { s1 with outlineScroll? := none }) (layout s1) == 0) ""
  -- smooth scrolling eases the notch
  let e0 := SmoothScrollTests.tick { s0 with smoothScroll := true } 1000
  let e1 := wheel e0 x y
  let (e2, ps) := SmoothScrollTests.ticks e1 (SmoothScrollTests.frames 1000 16) outlinePos
  check "smooth outline: a notch eases to 50 points"
    (outlinePos e1 == 0 && ps.getLast? == some 50 && (ps.filter (· < 50)).length ≥ 10 &&
      !e2.smooth.active) s!"{ps}"
  -- the terminal UI: rows
  let t0 := PixelHitPath.settle { s0 with pxGeom := none }
  let orc := Chrome.outlineRect t0 (layout t0)
  let t1 := (update t0 (.mouse { kind := .wheelDown, col := orc.x + 3, row := orc.y + 2 })).1
  check "points outline: the terminal UI scrolls the section by rows, no part of a row"
    (t1.outlineScroll? == some 3 && t1.outlineSub == 0) s!"{repr t1.outlineScroll?}"

/-! ### The key reference -/

/-- The key reference's position in points. -/
def helpPos (s : State) : Nat := s.helpScroll * VM.Help.pxRowH + s.helpSub

/-- The key reference's checks. -/
def keyReference (check : Check) : IO Unit := do
  let editorSwipe := editorSwipe ()
  let s0 := PixelHitPath.run1 PaneScroll.base .help
  let some (vm0, hs) := PxHelp.frame? s0 | check "points help: the page" false ""; return
  let some box := hs.get? .box | check "points help: the box" false ""; return
  let v := VM.Help.pxView box
  let n := vm0.rows.size
  let (x, y) := (v.x + 100, v.y + 60)
  let s1 := wheel s0 x y
  check "points help: a notch is 50 points, by part of a row; the reference stays open"
    (helpPos s1 == 50 && s1.helpSub == 6 && s1.mode == .help) s!"{helpPos s1}"
  check "points help: the frame trace's pane position (`lp`) is the reference's"
    (FrameTrace.paneField s1 == "5000") s!"{FrameTrace.paneField s1}"
  check "points help: Option makes a notch 250 points"
    (helpPos (wheelK s0 .wheelDown x y (mods := { alt := true })) == 250) ""
  check "points help: a hundred 0.1-step precise deltas are 125 points"
    (helpPos (wheels s0 x y 100 10) == 125) s!"{helpPos (wheels s0 x y 100 10)}"
  let t120 := helpPos (swipeK s0 .wheelDown x y swipeTrace 1)
  let t60 := helpPos (swipeK s0 .wheelDown x y swipeTrace 2)
  check "points help: a trackpad swipe travels the same distance at 120 and 60 Hz, the editor's \
      distance" (t120 == t60 && t120 == editorSwipe) s!"{t120} {t60} {editorSwipe}"
  let deep := wheels s0 x y 400
  let maxOff := VM.Help.pxPad + n * VM.Help.pxRowH - v.h
  let lastBottom (s : State) : Option Nat := do
    let (vm, hs) ← PxHelp.frame? s
    let b ← hs.get? .box
    let (off, _) := PxHelp.offsets vm b
    return v.y + VM.Help.pxPad + n * VM.Help.pxRowH - off
  check "points help: at the end the last row ends at the bottom of the list's view"
    (helpPos deep == maxOff && lastBottom deep == some (v.y + v.h))
    s!"{helpPos deep} {maxOff} {lastBottom deep} {v.y + v.h}"
  -- keys move by whole rows
  let k1 := PixelHitPath.runE s1 [.key .down {}]
  check "points help: Down moves a whole row and shows whole rows"
    (k1.helpScroll == s1.helpScroll + 1 && k1.helpSub == 0) s!"{k1.helpScroll} {k1.helpSub}"
  let kEnd := (List.range 400).foldl (fun s _ => PixelHitPath.runE s [.key .down {}]) s0
  check "points help: Down at the end stops at the list's end" (helpPos kEnd == maxOff)
    s!"{helpPos kEnd} {maxOff}"
  -- the row under the pointer at every offset is the one drawn there (the painter's hover); a
  -- press inside stays inside
  let mut bad : Array String := #[]
  let mut points := 0
  let shown := (v.h - VM.Help.pxPad) / VM.Help.pxRowH
  for k in [0:22] do
    let s := PixelHitPath.settle { s0 with helpScroll := 3, helpSub := k }
    let some (vm, _) := PxHelp.frame? s | bad := bad.push s!"{k}: no page"; continue
    for r in rowsAt k 22 shown do
      for yy in heights (v.y + VM.Help.pxPad) (v.h - VM.Help.pxPad) 22 k r do
        points := points + 1
        let row? := PxHelp.rowAt? vm box x yy
        let sh := { s with hoverPt := some (x, yy) }
        -- the hover's rectangle and the title drawn in it
        let ops := PxHelp.ops vm sh hs
        let hov := ops.findSome? fun
          | .rect rx ry _ rh _ rr _ =>
            if rr == VsM.radiusSmall && rx == v.x + 4 && ry ≤ yy && yy < ry + rh then some ry
            else none
          | _ => none
        let title := ops.findSome? fun
          | .text tx ty t .. =>
            if tx == v.x + 4 + 12 && hov.any fun ry => ry ≤ ty && ty < ry + 22 then some t else none
          | _ => none
        let want := (vm.rows[3 + r]?.map (·.title)).getD "?"
        let pressed := press s x yy
        if row? != some (3 + r) || hov.isNone || title != some want || pressed.mode != .help then
          bad := bad.push s!"offset {k} row {r} y {yy}: {row?} {hov} {title} {want}"
  check s!"points help: the row under the pointer is the drawn row at every offset, a press stays \
      inside ({points} points)" (bad.isEmpty && points > shown + 20 * 4) s!"{bad.extract 0 4}"
  -- the slider follows the part of a row
  let thumb (k : Nat) : Option Nat := do
    let s := PixelHitPath.settle { s0 with helpScroll := 3, helpSub := k }
    let (vm, hs) ← PxHelp.frame? s
    let b ← hs.get? .box
    (PxHelp.ops vm s hs).findSome? fun
      | .rect tx ty 8 _ .. => if tx == b.x + b.w - 10 then some ty else none | _ => none
  let ts := (List.range 22).map thumb
  check "points help: the slider's thumb follows the part of a row"
    (monotone ts && thumb 0 != thumb 21) s!"{ts}"
  -- smooth scrolling eases the notch
  let e0 := SmoothScrollTests.tick { s0 with smoothScroll := true } 1000
  let e1 := wheel e0 x y
  let (e2, ps) := SmoothScrollTests.ticks e1 (SmoothScrollTests.frames 1000 16) helpPos
  check "smooth help: a notch eases to 50 points"
    (helpPos e1 == 0 && ps.getLast? == some 50 && (ps.filter (· < 50)).length ≥ 10 &&
      !e2.smooth.active) s!"{ps}"
  -- the terminal UI: rows
  let t0 := PixelHitPath.settle { s0 with pxGeom := none }
  let some vmT := VM.Help.compute t0 | check "points help: terminal" false ""; return
  let hr := CellHelp.rect vmT t0.cols t0.rows
  let t1 := (update t0 (.mouse { kind := .wheelDown, col := hr.x + 5, row := hr.y + 5 })).1
  check "points help: the terminal UI scrolls the reference by rows, no part of a row"
    (t1.helpScroll == 3 && t1.helpSub == 0) s!"{t1.helpScroll}"

/-! ### The scratchpad -/

/-- The scene with the scratchpad shown, holding `rows` commands (`#eval 0` …). -/
def scratchScene (rows : Nat := 80) : State :=
  let s := PixelHitPath.run1 PaneScroll.base .scratchpad
  PixelHitPath.settle { s with scratch := { s.scratch with
        rows := (Array.range rows).map fun i => { text := s!"#eval {i}", kind := .cmd } } }

/-- The scratchpad's position in hundredths of a point, counted up from the newest rows. -/
def scratchPos (s : State) : Nat :=
  let b := ScratchState.bodyRect (layout s).panel (Panel.buttonRows .scratch)
  s.scratch.scroll * s.rowHund + s.scratch.subShown (b.h - 1)

/-- The scratchpad's checks. -/
def scratchpad (check : Check) : IO Unit := do
  let editorSwipe := editorSwipe ()
  let total := 80
  let s0 := scratchScene total
  let l := layout s0
  let some p := l.px | check "points scratch: layout" false ""; return
  let b := ScratchState.bodyRect l.panel (Panel.buttonRows .scratch)
  let n := b.h - 1
  let ch := p.geom.cellH
  let (x0, y0) := p.cellPt p.tiles b.x b.y
  check "points scratch: the scene shows more rows than fit" (n ≥ 4 && total > n + 10)
    s!"{n}"
  let (x, y) := (x0 + 100, y0 + 10)
  let s1 := wheelK s0 .wheelUp x y
  check "points scratch: a notch up is 50 points, by part of a row"
    (scratchPos s1 == 5000 && s1.scratch.subShown n == 5000 % ch) s!"{scratchPos s1}"
  check "points scratch: a notch down comes back to the newest rows"
    (scratchPos (wheelK s1 .wheelDown x y) == 0) ""
  check "points scratch: Option makes a notch 250 points"
    (scratchPos (wheelK s0 .wheelUp x y (mods := { alt := true })) == 25000) ""
  let prec := (List.range 100).foldl (fun s _ => wheelK s .wheelUp x y 10) s0
  check "points scratch: a hundred 0.1-step precise deltas are 125 points"
    (scratchPos prec == 12500) s!"{scratchPos prec}"
  let t120 := scratchPos (swipeK s0 .wheelUp x y swipeTrace 1)
  let t60 := scratchPos (swipeK s0 .wheelUp x y swipeTrace 2)
  check "points scratch: a trackpad swipe travels the same distance at 120 and 60 Hz, the \
      editor's distance" (t120 == t60 && t120 == editorSwipe * 100)
    s!"{t120} {t60} {editorSwipe}"
  check "points scratch: the frame trace's pane position (`lp`) counts down from the oldest row"
    (FrameTrace.paneField s1 == toString ((total - n) * ch - 5000)) s!"{FrameTrace.paneField s1}"
  let deep := (List.range 200).foldl (fun s _ => wheelK s .wheelUp x y) s0
  check "points scratch: at the oldest end the rows are whole"
    (scratchPos deep == (total - n) * ch && deep.scratch.subShown n == 0) s!"{scratchPos deep}"
  -- the frame: the window one row longer moved, the input line in place
  let scr := PxFrame.screen s1 (render s1 s1.cols s1.rows)
  let up := ch - 5000 % ch
  let moved := ChromeOp.tile b.x b.y b.w (n + 1) (x0 * 100) (Int.ofNat (y0 * 100) - up)
  let input := ChromeOp.tile b.x (l.panel.y + l.panel.h) b.w 1 (x0 * 100) (y0 * 100 + n * ch)
  let rowText (r : Array Cell) : String := String.ofList (r.toList.map (·.ch))
  let extraInput := scr.extra.any fun (_, _, r) => (rowText r).startsWith ScratchState.prompt
  let lastSlot := rowText ((scr.cells.getD (b.y + n) #[]).extract b.x (b.x + b.w))
  let newestShown := total - s1.scratch.scroll - 1
  check "points scratch: the rows drawn moved by the part of a row, the input line in place"
    (scr.chrome.contains moved && scr.chrome.contains input && extraInput &&
      lastSlot.startsWith s!"› #eval {newestShown}")
    s!"{lastSlot.take 12} {extraInput} {repr moved} {repr input}"
  check "points scratch: at rest the frame is drawn as before (no rows moved)"
    (!(PxFrame.screen s0 (render s0 s0.cols s0.rows)).chrome.any fun
      | .tile _ r w h _ _ => r == b.y && w == b.w && h == n + 1 | _ => false) ""
  -- a press at every offset runs the drawn row's command again
  let mut bad : Array String := #[]
  let mut presses := 0
  let rh := ch / 100
  for k in [0:rh] do
    let st := { s0.scratch with scroll := 3, scrollSub := k * 100 }
    let s := PixelHitPath.settle { s0 with scratch := st }
    -- the rows drawn: moved up by `u` points, the first one row earlier while moved
    let u := if k == 0 then 0 else rh - k
    let first := total - n - 3 - (if k == 0 then 0 else 1)
    for r in rowsAt u rh n do
      for yy in heights y0 (n * rh) rh u r do
        let s' := press s x yy
        presses := presses + 1
        let want := s!"#eval {first + r}"
        if s'.scratch.input != want && s'.scratch.pending?.map (·.2) != some want then
          bad := bad.push s!"offset {k} row {r} y {yy}: {s'.scratch.input}"
    let s' := press s x (y0 + n * rh + rh / 2)
    if s'.focus != .panel || s'.scratch.pending?.isSome then bad := bad.push s!"{k}: input"
  check s!"points scratch: a press runs the drawn row's command again at every offset, the input \
      line focuses ({presses} presses)" (bad.isEmpty && presses > n + 16 * 4)
    s!"{bad.extract 0 6}"
  -- keys move by whole rows
  let k1 := PixelHitPath.settle (update { s1 with focus := .panel } (.key .pageUp {})).1
  check "points scratch: Page Up moves whole rows" (k1.scratch.scrollSub == 0 &&
    k1.scratch.scroll == s1.scratch.scroll + 3) s!"{k1.scratch.scroll}"
  -- smooth scrolling eases the notch
  let e0 := SmoothScrollTests.tick { s0 with smoothScroll := true } 1000
  let e1 := wheelK e0 .wheelUp x y
  let (e2, ps) := SmoothScrollTests.ticks e1 (SmoothScrollTests.frames 1000 16) scratchPos
  check "smooth scratch: a notch eases to 50 points"
    (scratchPos e1 == 0 && ps.getLast? == some 5000 && (ps.filter (· < 5000)).length ≥ 10 &&
      !e2.smooth.active) s!"{ps}"
  -- the terminal UI: rows
  let t0 := PixelHitPath.settle { s0 with pxGeom := none }
  let tb := RunScratch.bodyRect t0
  let t1 := (update t0 (.mouse { kind := .wheelUp, col := tb.x + 3, row := tb.y + 1 })).1
  check "points scratch: the terminal UI scrolls the rows by rows, no part of a row"
    (t1.scratch.scroll == 3 && t1.scratch.scrollSub == 0) s!"{t1.scratch.scroll}"

/-! ### The hover through the GUI shell -/

/-- The hover's wheel through one step of the GUI shell's loop (`IdeilGui.step` on the stub
backend): the shell's point pass gives the hover its scroll range (`PxHover.wheelEvents`), and the
shell must keep that state for the reducer to scroll the hover by. -/
def hoverShell (check : Check) : IO Unit := do
  let doc := "\n\n".intercalate ((List.range 30).map fun i =>
    s!"Paragraph {i} of the docstring, long enough to take a row of the box.")
  let h := Hover.ofAnswer { signature := "double (n : Nat) : Nat", doc } ⟨0, 4⟩
  let s0 := PixelHitPath.settle { PaneScroll.base with hover? := some h }
  let some hg := PxHover.hoverGeo? s0 | check "points hover: geometry" false ""; return
  let (x, y) := hg.box.centre
  let r ← Stub.new 140 40
  r.mouseRef.set #[{ kind := .wheelDown, col := 0, row := 0, pt := some (x, y) }]
  let some sh ← step (Stub.backend r) {} { st := s0 } | check "points hover: a step" false ""
  check "points hover: a notch over the hover through the GUI shell's loop step scrolls it 50 \
      points (the scroll range the shell's point pass sets is kept)"
    (sh.st.hover?.any (·.scrollPt == 50)) s!"{repr (sh.st.hover?.map (·.scrollPt))}"

/-- Every check. -/
def run (check : Check) : IO Unit := do
  outline check
  keyReference check
  scratchpad check
  hoverShell check

end OutlineHelpScratch
