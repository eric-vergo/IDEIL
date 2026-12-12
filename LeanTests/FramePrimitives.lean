/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Lower
import IdeilGui.Render
import LeanTests.PixelChrome
import LeanTests.ThProv

/-!
# The frame's primitives

The GUI's stored layers lowered to the primitives that the C side draws (`IdeilGui.Lower`,
`IdeilGui.Prim`). The frames are drawn as the native backend draws them: `IdeilGui.frame` on a
stub backend whose chrome, tiles and cursor go into a `Lower.Store` (`Lower.withStore`), then
`Store.frame` at a 2x geometry. The checks:

* snapping: ties up at every position, a rule at least one device pixel thick, the sample of the
  sub-point ops (`IdeilGui.subPointSample`) on its device pixels;
* clip balance: the frames of real states (two windows and every scene of `Ideil.UI.Scene`, the
  states of the frame guards) and stored ops with stray clips and unclips, every list within the
  clips that the C side keeps (`IdeilGui.clipKept`); chrome that nests ten clips draws each op in
  the clip that it asked for, by a model of the C side's stack (`CStack`), also when a clip deeper
  than the C side keeps reaches out of the clip before it;
* the encoding: the bytes decode to the frame's primitives (`IdeilGui.decode`);
* the cache: a frame whose ops did not change is not lowered again, and gives the same bytes; a
  new generation of the caches' view lowers it again;
* glyphs as quads: a glyph op, UI text, a Codicon, a mask and a run of editor cells drawn from the
  glyph table of a view, at their device pixels, and nothing for what the view does not hold;
* the glyph atlas emptied while the chrome's glyphs are given to it: the chrome's glyphs that the
  view held before are dropped with it and given again (`Needs.supply`), so the chrome is lowered
  with all of them.
-/

namespace FramePrimitives

open Ideil.Term Ideil.UI IdeilGui IdeilGui.Lower
open IdeilGui.CacheState (View Req)
open LeanTests.Support (Check)

/-- A glyph of the table: page texture 7, `w × h` texels at (`x`, 0), its bitmap's offsets (`ox`,
`oy`) and the advance `adv`. -/
def glyphOf (x w h : Nat) (ox oy : Int) (adv : Float32) : Atlas.Glyph :=
  { tex := 7, rect := ⟨x, 0, w, h⟩, ox, oy, adv := adv.toBits }

/-- `v` with a glyph for each request of `rs` (6 × 10 texels, offsets 1 and 8, advance 7), the
text metrics of `ms` (a line box of 16, an ascent of 12) and the pictures of `ps` (texture 9,
64 × 32). -/
def viewWith (v : View) (rs : Array Req) (ms : Array (Nat × Nat)) (ps : Array String) : View :=
  let v := rs.foldl (init := v) fun v r =>
    { v with glyphs := v.glyphs.insert r.tableKey (glyphOf r.cp.toNat 6 10 1 8 7) }
  let v := ms.foldl (init := v) fun v (sz, wt) =>
    { v with metrics := v.metrics.insert (CacheState.metricKey sz wt) (16, 12) }
  ps.foldl (fun v p => { v with pictures := v.pictures.insert p (9, 64, 32) }) v

/-- The view with every glyph, metric and picture that the ops `ops` need (`chromeNeeds`). -/
def viewFor (g : Geom) (ops : Array PxOp) : View :=
  let n := chromeNeeds g 0 { icons := true } ops
  { (viewWith { icons := true } n.glyphs n.metrics n.pictures) with gen := 1 }

/-- A 1440 × 900 point window at 2 device pixels a point. -/
def geom2x : Geom := { sw := 1440, gw := 2880, gh := 1800, cw := 14, ch := 36 }

/-- A 1440 × 900 point window at 1 device pixel a point. -/
def geom1x : Geom := { sw := 1440, gw := 1440, gh := 900, cw := 7, ch := 18 }

/-- The floats of a box. -/
def floats (b : Box) : List Float32 := [b.x, b.y, b.w, b.h].map Float32.ofBits

/-- The chrome ops `ops` as the backend stores them (through `IdeilGui.drawChrome`). -/
def stored (ops : Array ChromeOp) : IO (Array PxOp) := do
  let (_, sb) ← PixelChrome.pxShell 1440 900
  let r ← IO.mkRef ({} : Store)
  let b := withStore r sb
  for op in ops do drawChrome b op
  return (← r.get).ops

/-- The stub backend with a store, and the store. -/
def shell : IO (Backend × IO.Ref Store) := do
  let (_, sb) ← PixelChrome.pxShell 1440 900
  let r ← IO.mkRef ({} : Store)
  return (withStore r sb, r)

/-- The bytes of the next frame of `scr` after `prev`, drawn as the native backend draws it. -/
def frameOf (b : Backend) (r : IO.Ref Store) (prev : Option Screen) (scr : Screen) (g : Geom) :
    IO ByteArray := do
  r.modify (·.begin)
  discard <| IdeilGui.frame b prev scr
  r.modifyGet fun s => s.frame g (viewFor g s.ops)

/-- Checks of `snap` and of the snapped ops. -/
def snapping (check : Check) : IO Unit := do
  check "snap: the nearest integer, a tie up at every position (so a whole-pixel move keeps it)"
    (snap 149 100 == 1 && snap 150 100 == 2 && snap (-150) 100 == -1 && snap (-151) 100 == -2 &&
      snap 50 100 == 1 && snap (-50) 100 == 0 && snap 7 0 == 0 &&
      (List.range 400).all fun i =>
        snap ((i : Int) - 200 + 300) 100 == snap ((i : Int) - 200) 100 + 3)
    s!"{snap 150 100} {snap (-150) 100} {snap 50 100}"
  check "snapH at 2x: hundredths of a point onto device pixels (900.5 pt = 1801 px, 0.25 = 1)"
    (geom2x.snapH 90050 == 1801 && geom2x.snapH 25 == 1 && geom2x.snapH (-25) == 0 &&
      geom2x.snapH 24 == 0 && geom1x.snapH 90050 == 901)
    s!"{geom2x.snapH 90050} {geom2x.snapH 25} {geom1x.snapH 90050}"
  let ops ← stored subPointSample
  let (_, over) := lowerChrome geom2x 0 (viewFor geom2x ops) ops
  let rects := over.filterMap fun | .rect b _ => some (floats b) | _ => none
  -- the first rule (90050 70050 5000 30): x 1801 px, y 1401 px, w 100 px, h 1 px (30 is 0.6 px)
  check "a rule's edges on device pixels, at least one device pixel thick"
    (rects[0]? == some ([900.5, 700.5, 50, 0.5] : List Float32)) s!"{rects[0]?}"
  check "a thinner rule than a device pixel at 1x is one device pixel"
    (((lowerChrome geom1x 0 {} #[.rule 0 0 10 10 0]).2.filterMap fun
        | .rect b _ => some (floats b) | _ => none) == #[[0, 0, 1, 1]]) ""
  let quads := over.filterMap fun | .quad t s d _ => some (t, floats s, floats d) | _ => none
  -- the glyph's origin at 1801, 1461 device pixels; its bitmap 1 right and 8 above (`viewWith`)
  check "a glyph's origin on its device pixel (900.5 pt, 730.5 pt at 2x: 1801, 1461), as a quad"
    (quads.any fun (t, _, d) => t == 7 && d == [901, 726.5, 3, 5]) s!"{quads}"
  let blocks := quads.filter (·.1 == texCanvas)
  check "a canvas block's top-left on its device pixel (1050.5 pt, 700.5 pt)"
    (blocks.map (·.2.2.take 2) == #[([1050.5, 700.5] : List Float32)]) s!"{blocks}"

/-- The C side's clip stack as `c/ideil_r_metal_rec.c` keeps it: at most `clipKept` rectangles,
each met with the one below when pushed, and the clip in force. -/
structure CStack where
  /-- The kept rectangles, the top last. -/
  kept : Array (List Float32) := #[]
  /-- The clip in force, `none` when there is none. -/
  cur : Option (List Float32) := none

/-- The C side's `meet`: the intersection of two rectangles `[x, y, w, h]`. -/
def meetF : List Float32 → List Float32 → List Float32
  | [ax, ay, aw, ah], [bx, by_, bw, bh] =>
    let (x0, y0) := (if ax > bx then ax else bx, if ay > by_ then ay else by_)
    let x1 := if ax + aw < bx + bw then ax + aw else bx + bw
    let y1 := if ay + ah < by_ + bh then ay + ah else by_ + bh
    [x0, y0, if x1 > x0 then x1 - x0 else 0, if y1 > y0 then y1 - y0 else 0]
  | a, _ => a

/-- One primitive on the C side's clip stack. -/
def CStack.step (c : CStack) : Prim → CStack
  | .clipPush b =>
    let r := match c.kept.back? with | some t => meetF (floats b) t | none => floats b
    { kept := if c.kept.size < clipKept then c.kept.push r else c.kept, cur := some r }
  | .clipPop => let kept := c.kept.pop; { kept, cur := kept.back? }
  | _ => c

/-- The clip in force at each rectangle of `ps`, as the C side draws them. -/
def clipsAtRects (ps : Array Prim) : Array (Option (List Float32)) :=
  (ps.foldl (init := (({} : CStack), #[])) fun (c, out) p =>
    match p with
    | .rect .. => (c, out.push c.cur)
    | _ => (c.step p, out)).2

/-- Chrome that nests `n` clips, each one inside the one before, with a fill after each clip and
after each unclip: the ops, and the clip that each fill asks for (the innermost in force). -/
def nested (n : Nat) : Array PxOp × Array (Option (List Float32)) := Id.run do
  let fn := Nat.toFloat32
  let box (k : Nat) : List Float32 := [fn (100 * k), fn (100 * k), fn (10000 - 200 * k),
    fn (10000 - 200 * k)]
  let mut ops : Array PxOp := #[]
  let mut want : Array (Option (List Float32)) := #[]
  for k in [0:n] do
    ops := ops ++ #[.clip (100 * k) (100 * k) (10000 - 200 * k) (10000 - 200 * k),
      .fill 0 0 20000 20000 0 0xFF]
    want := want.push (some (box k))
  for k in [0:n] do
    ops := ops ++ #[.unclip, .fill 0 0 20000 20000 0 0xFF]
    want := want.push (if k + 1 < n then some (box (n - 2 - k)) else none)
  return (ops, want)

/-- Chrome that opens the clips `boxes` (`[x, y, w, h]` in points), each inside the clips before
it, and closes them again, with a fill after each clip and after each unclip: the ops, and the clip
that each fill asks for, which is the meet of every clip in force (`meetF`). A box need not be
inside the box before it. -/
def clipped (boxes : List (List Nat)) : Array PxOp × Array (Option (List Float32)) := Id.run do
  let fill : PxOp := .fill 0 0 20000 20000 0 0xFF
  let inForce (open_ : List (List Nat)) : Option (List Float32) :=
    match open_.map (·.map Nat.toFloat32) with
    | [] => none
    | b :: rest => some (rest.foldl meetF b)
  let mut ops : Array PxOp := #[]
  let mut want : Array (Option (List Float32)) := #[]
  let mut open_ : List (List Nat) := []
  for b in boxes do
    if let [x, y, w, h] := b then
      ops := ops ++ #[.clip x y w h, fill]
      open_ := b :: open_
      want := want.push (inForce open_)
  for _ in boxes do
    ops := ops ++ #[.unclip, fill]
    open_ := open_.tail
    want := want.push (inForce open_)
  return (ops, want)

/-- Eight nested clips, the most that the C side keeps, then two deeper clips that each reach out
of the clip before: the ninth to the right of the eighth, the tenth above and below the ninth. -/
def reachingOut : List (List Nat) :=
  (List.range 8).map (fun k => [100 * k, 100 * k, 10000 - 200 * k, 10000 - 200 * k]) ++
    [[800, 800, 9000, 300], [0, 850, 20000, 100]]

/-- Checks of the clip balance. -/
def clips (check : Check) : IO Unit := do
  let stray : Array PxOp := #[.unclip, .clip 0 0 10 10, .clip 1 1 5 5, .fill 0 0 1 1 0 0,
    .tiles, .unclip, .unclip, .clip 2 2 3 3, .fill 0 0 1 1 0 0]
  let (u, o) := lowerChrome geom2x 0 {} stray
  let pushes (ps : Array Prim) := ps.filter (· matches .clipPush _) |>.size
  let pops (ps : Array Prim) := ps.filter (· matches .clipPop) |>.size
  check "stray clips: each part balanced, stray pops dropped, open clips popped at the end"
    (decide (balanced u.toList) && decide (balanced o.toList) && pushes u == 2 && pops u == 2 &&
      pushes o == 1 && pops o == 1) s!"{pushes u} {pops u} {pushes o} {pops o}"
  let (b, r) ← shell
  let mut bad : Array String := #[]
  for (name, s) in [("docs", PixelChrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]),
      ("second tab", { PixelChrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"] with
        active := 1 })] do
    let scr := Draw.frame s
    let bytes ← frameOf b r none scr geom2x
    match decode bytes with
    | some ps => if !decide (balanced ps.toList) then bad := bad.push name
    | none => bad := bad.push s!"{name}: no decode"
  for (fe, sc, st) in ThProv.builtAll () do
    if fe != .gui then continue
    let bytes ← frameOf b r none (ThProv.frameOf st) geom2x
    match decode bytes with
    | some ps => if !decide (balanced ps.toList) then bad := bad.push sc.id.key
    | none => bad := bad.push s!"{sc.id.key}: no decode"
  check "real frames: the decoded primitives are balanced, within the clips that the C side keeps"
    bad.isEmpty s!"{bad}"
  -- ten nested clips: two more than the C side keeps
  let (ops, want) := nested 10
  let (_, o) := lowerChrome geom1x 0 {} ops
  check "deep clips: chrome that nests ten clips lowers to a list within the clips kept"
    (decide (balanced o.toList)) s!"{depthAfter 0 o.toList}"
  check "deep clips: each fill is drawn in the clip that it asked for, on the C side's stack"
    (clipsAtRects o == want) s!"{clipsAtRects o}"
  -- two clips deeper than the C side keeps, each reaching out of the clip before it: a fill in
  -- them is drawn in the meet of the clips, not in the deep clip alone
  let (ops, want) := clipped reachingOut
  let (_, o) := lowerChrome geom1x 0 {} ops
  check "deep clips: a deep clip that reaches out of the clip before it draws in their meet"
    (decide (balanced o.toList) && clipsAtRects o == want &&
      want[8]? == some (some [800, 800, 8500, 300]) &&
      want[9]? == some (some [800, 850, 8500, 100]) &&
      want[10]? == some (some [800, 800, 8500, 300]) &&
      want[11]? == some (some [700, 700, 8600, 8600]))
    s!"{clipsAtRects o} against {want}"
  -- the decorations: a box with its top corners only pushes a clip and pops it
  let ds : Array DecoOp := #[⟨2, 1, 1, 10, 5, 4, 0xFF, 2⟩, ⟨0, 2, 0, 8, 1, 0, 0xFF, 1⟩]
  let dp := lowerDecos geom2x ds
  check "decorations: a top-corners box clipped and popped"
    (decide (balanced dp.toList) && pushes dp == 1 && pops dp == 1) s!"{dp.size}"

/-- Checks of the encoding and of the cache. -/
def encodingAndCache (check : Check) : IO Unit := do
  let (b, r) ← shell
  let s := PixelChrome.guiDocs 1440 900 #["/w/a.lean", "/w/b.lean"]
  let scr := withSample true (Draw.frame s)
  let b1 ← frameOf b r none scr geom2x
  let st ← r.get
  let want := (st.parts geom2x (viewFor geom2x st.ops)).prims
  check "encoding: the frame's bytes decode to its parts' primitives"
    (decode b1 == some want && want.size > 20) s!"{want.size}"
  check "encoding: encode then decode gives the primitives back"
    (decode (encode want) == some want) ""
  let n1 := (← r.get).lowered
  let b2 ← frameOf b r (some scr) scr geom2x
  check "cache: the next frame with the same ops is not lowered again, and its bytes are the same"
    ((← r.get).lowered == n1 && b2.data == b1.data) s!"{n1} {(← r.get).lowered}"
  let b3 ← frameOf b r (some scr) scr geom1x
  check "cache: a new geometry lowers the chrome again"
    ((← r.get).lowered == n1 + 1 && b3.data != b1.data) s!"{(← r.get).lowered}"
  let scr2 := withSample true (Draw.frame { s with active := 1 })
  discard <| frameOf b r (some scr) scr2 geom1x
  check "cache: changed ops lower the chrome again" ((← r.get).lowered == n1 + 2) ""
  let st ← r.get
  let v := viewFor geom1x st.ops
  let (_, st) := st.frame geom1x v
  let (_, st) := st.frame geom1x { v with gen := v.gen + 1 }
  check "cache: a new generation of the caches' view lowers the chrome again"
    (st.lowered == n1 + 3) s!"{st.lowered}"

/-- The destinations of the quads of texture `t` in `ps`. -/
def dsts (ps : Array Prim) (t : UInt32) : Array (List Float32) :=
  ps.filterMap fun | .quad t' _ d _ => if t' == t then some (floats d) else none | _ => none

/-- Checks of the glyphs, UI text, Codicons, masks and cell runs drawn as quads from a view. -/
def tableQuads (check : Check) : IO Unit := do
  let ops ← stored subPointSample
  let (_, over) := lowerChrome geom2x 0 (viewFor geom2x ops) ops
  let mirrored := over.filterMap fun | .quad 7 s d _ => some (floats s, floats d) | _ => none
  -- `R` at 960.5 pt (1921 px): its bitmap 1 + 6 px left of the origin, its texels read leftward
  check "a mirrored glyph: its bitmap left of its origin, its texels read right to left"
    (mirrored.any fun (s, d) =>
      (s.drop 2).head? == some (-6 : Float32) && d.take 2 == [957, 726.5]) s!"{mirrored}"
  let (_, bare) := lowerChrome geom2x 0 {} ops
  check "a glyph, text or icon that the view does not hold draws nothing"
    (dsts bare 7).isEmpty s!"{dsts bare 7}"
  -- `ab` at (10, 20) pt, 13 pt: the baseline at 20 + 12; the pen at 10 pt, then 10 + 7 pt
  let txt : Array PxOp := #[.text 10 20 "ab" 13 400 0xFF, .icon 0xEA60 100 50 16 0xFF,
    .mask "m" 1025 2050 0xFF]
  let v := { viewFor geom2x txt with masks := (({} : View).masks.insert "m" (11, 20, 10)) }
  let (_, o) := lowerChrome geom2x 0 v txt
  check "UI text: each glyph's origin on a whole device pixel, the pen moved by the advances"
    ((dsts o 7).extract 0 2 == #[[10.5, 28, 3, 5], [17.5, 28, 3, 5]]) s!"{dsts o 7}"
  check "UI text: the width is the sum of the advances"
    ((LowerText.textFold v false #[] 0 0 "ab" 13 400 0 2).2 == 14) ""
  check "a Codicon: its em box's bottom on the baseline, on whole device pixels"
    ((dsts o 7)[2]? == some ([100.5, 62, 3, 5] : List Float32)) s!"{dsts o 7}"
  check "a mask: its top-left on the nearest device pixel, its size in device pixels"
    (dsts o 11 == #[[10.5, 20.5, 10, 5]]) s!"{dsts o 11}"
  -- a run of editor cells: em 26, a line box of 30 and an ascent of 22, cells of 14 × 36
  let rv : View := { mono := { em := 26, box := 30, asc := 22 } }
  let rs := LowerText.runNeeds rv 14 "a b" 2
  let rv := viewWith rv rs #[] #[]
  let run := LowerText.runPrims rv 14 36 2 1 "a b" 0xFF 0x11 2
  let rects := run.filterMap fun | .rect b c => some (floats b, c) | _ => none
  check "cells: the background, then each glyph centered in its cell, then the underline"
    (rs.size == 2 && rects == #[([28, 36, 42, 36], 0x11), ([28, 70, 42, 1], 0xFF)] &&
      dsts run 7 == #[[33, 53, 6, 10], [61, 53, 6, 10]]) s!"{rects} {dsts run 7}"
  let none' := LowerText.monoReq 0xE000 26 false
  let nofont := { rv with glyphs := rv.glyphs.insert none'.tableKey { adv := Atlas.noFont } }
  let qv := viewWith nofont (LowerText.runNeeds nofont 14 "\uE000" 0) #[] #[]
  check "cells: a code point that no font has is drawn as `?`"
    (dsts (LowerText.runPrims qv 14 36 0 0 "\uE000" 0xFF 0 0) 7 == #[[5, 17, 6, 10]] &&
      (LowerText.runNeeds qv 14 "\uE000" 0).isEmpty) ""

/-- The rasters of the requests `rs` as the native rasterizer gives them
(`CacheState.State.glyphs`): each a glyph of 500 × 500 pixels, all covered, its advance 8. Four
of them fill an atlas page. -/
def bigRasters (rs : Array Req) : ByteArray := Id.run do
  let mut b : ByteArray := ByteArray.empty
  for _ in rs do
    for w in [1, 0x41000000, 500, 500, 0, 0, 250000] do
      let w : UInt32 := w
      b := (((b.push w.toUInt8).push (w >>> 8).toUInt8).push (w >>> 16).toUInt8).push
        (w >>> 24).toUInt8
    b := b ++ ⟨Array.replicate 250000 200⟩
  return b

/-- The glyphs of `n` given to the caches `s` with the rasters of `bigRasters`. -/
def giveBig (n : Needs) : StateM CacheState.State Unit :=
  modify fun s => (s.glyphs n.glyphs (bigRasters n.glyphs)).1

/-- Checks of the chrome's glyphs when the glyph atlas is emptied while they are given to it. -/
def atlasEmptied (check : Check) : IO Unit := do
  let g := geom1x
  let ops : Array PxOp := #[.glyph 0 0 0x41 0 1600 false 0xFF, .glyph 0 0 0x42 0 1600 false 0xFF]
  let held := glyphReq g 0x41 0 1600
  -- fifteen other glyphs and the chrome's `A` fill the four pages; the chrome lacks only `B`
  let others := (Array.range 15).map fun i => glyphReq g (0x4E00 + i) 0 1600
  let s0 := ((({} : CacheState.State).glyphs (others.push held)
    (bigRasters (others.push held))).1)
  let n := chromeNeeds g 0 s0.view ops
  check "atlas emptied: the chrome needs only the glyph that the full atlas lacks"
    (n.glyphs.map (·.cp) == #[0x42] && s0.atlas.pages.size == Atlas.maxPages) s!"{n.glyphs.size}"
  let once := (giveBig n).run s0 |>.2
  check "atlas emptied: one call empties the atlas and drops the chrome's glyph that it held"
    (once.atlas.resets == 1 && !once.view.glyphs.contains held.tableKey &&
      !(chromeNeeds g 0 once.view ops).isEmpty) ""
  let read : StateM CacheState.State (Nat × CacheState.View) := do
    let s ← get
    return (s.atlas.resets, s.view)
  let s := (n.supply read giveBig).run s0 |>.2
  let (under, over) := lowerChrome g 0 s.view ops
  let quads := (under ++ over).filter fun | .quad .. => true | _ => false
  check "atlas emptied: the chrome's glyphs are given again, and the chrome is lowered with both"
    ((chromeNeeds g 0 s.view ops).isEmpty && s.view.glyphs.contains held.tableKey &&
      quads.size == 2) s!"{quads.size}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  atlasEmptied check
  tableQuads check
  snapping check
  clips check
  encodingAndCache check

end FramePrimitives
