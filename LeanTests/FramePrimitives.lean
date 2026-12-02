/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Lower
import IdeilGui.Render
import LeanTests.PixelChrome

/-!
# The frame's primitives

The GUI's stored layers lowered to the primitives that the C side draws (`IdeilGui.Lower`,
`IdeilGui.Prim`). The frames are drawn as the raylib backend draws them: `IdeilGui.frame` on a
stub backend whose chrome, tiles and cursor go into a `Lower.Store` (`Lower.withStore`), then
`Store.frame` at a 2x geometry. The checks:

* snapping: ties away from zero, a rule at least one device pixel thick, the sample of the
  sub-point ops (`IdeilGui.subPointSample`) on its device pixels;
* clip balance: the frames of real states and stored ops with stray clips and unclips;
* the encoding: the bytes decode to the frame's primitives (`IdeilGui.decode`);
* the cache: a frame whose ops did not change is not lowered again, and gives the same bytes.
-/

namespace FramePrimitives

open Ideil.Term Ideil.UI IdeilGui IdeilGui.Lower
open LeanTests.Support (Check)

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

/-- The bytes of the next frame of `scr` after `prev`, drawn as the raylib backend draws it. -/
def frameOf (b : Backend) (r : IO.Ref Store) (prev : Option Screen) (scr : Screen) (g : Geom) :
    IO ByteArray := do
  r.modify (·.begin)
  discard <| IdeilGui.frame b prev scr
  r.modifyGet fun s => s.frame g

/-- Checks of `snap` and of the snapped ops. -/
def snapping (check : Check) : IO Unit := do
  check "snap: the nearest integer, ties away from zero, negatives mirrored"
    (snap 149 100 == 1 && snap 150 100 == 2 && snap (-150) 100 == -2 && snap (-149) 100 == -1 &&
      snap 50 100 == 1 && snap (-50) 100 == -1 && snap 7 0 == 0)
    s!"{snap 150 100} {snap (-150) 100} {snap 50 100}"
  check "snapH at 2x: hundredths of a point onto device pixels (900.5 pt = 1801 px, 0.25 = 1)"
    (geom2x.snapH 90050 == 1801 && geom2x.snapH 25 == 1 && geom2x.snapH (-25) == -1 &&
      geom2x.snapH 24 == 0 && geom1x.snapH 90050 == 901)
    s!"{geom2x.snapH 90050} {geom2x.snapH 25} {geom1x.snapH 90050}"
  let ops ← stored subPointSample
  let (_, over) := lowerChrome geom2x 0 ops
  let rects := over.filterMap fun | .rect b _ => some (floats b) | _ => none
  -- the first rule (90050 70050 5000 30): x 1801 px, y 1401 px, w 100 px, h 1 px (30 is 0.6 px)
  check "a rule's edges on device pixels, at least one device pixel thick"
    (rects[0]? == some ([900.5, 700.5, 50, 0.5] : List Float32)) s!"{rects[0]?}"
  check "a thinner rule than a device pixel at 1x is one device pixel"
    (((lowerChrome geom1x 0 #[.rule 0 0 10 10 0]).2.filterMap fun
        | .rect b _ => some (floats b) | _ => none) == #[[0, 0, 1, 1]]) ""
  let glyphs := over.filterMap fun | .glyph _ _ _ _ ox oy .. => some (ox, oy) | _ => none
  check "a glyph's origin on its device pixel (900.5 pt, 730.5 pt at 2x: 1801, 1461)"
    (glyphs[0]? == some (1801, 1461)) s!"{glyphs}"
  let quads := over.filterMap fun | .quad t _ d _ => some (t, floats d) | _ => none
  check "a canvas block's top-left on its device pixel (1050.5 pt, 700.5 pt)"
    (quads.map (·.2.take 2) == #[([1050.5, 700.5] : List Float32)] && quads.all (·.1 == texCanvas))
    s!"{quads}"

/-- Checks of the clip balance. -/
def clips (check : Check) : IO Unit := do
  let stray : Array PxOp := #[.unclip, .clip 0 0 10 10, .clip 1 1 5 5, .fill 0 0 1 1 0 0,
    .tiles, .unclip, .unclip, .clip 2 2 3 3, .fill 0 0 1 1 0 0]
  let (u, o) := lowerChrome geom2x 0 stray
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
  check "real frames: the decoded primitives are balanced" bad.isEmpty s!"{bad}"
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
  let want := (parts geom2x st.faces st.ops st.decos st.tiles st.shift.1 st.shift.2 st.cell
    st.point st.cursorColor).prims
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

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  snapping check
  clips check
  encodingAndCache check

end FramePrimitives
