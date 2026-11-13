/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Paint.Types
import Ideil.UI.ThemePalette
import Std.Data.HashMap

/-!
# Paint provenance: the probe specs

The app's own drawing code is run on specs whose slot colours are unique codes, so that each drawn
colour names the slot channel it came from:

- `valueProbe`: every explicit `.rgb` slot channel coded; `.default`, `std`, `bright`, `idx` and
  the flags kept. Its decode names the *value that is drawn*;
- `ownerProbe`: every slot channel coded; the flags kept. Its decode names the *owner*, the first
  slot the drawing code consulted;
- `nudge`: the real spec with one slot channel (or a few) alone coded, for the reach of an edit.

**Codes.** One fixed code per slot channel (`code`), on a lattice of 21 values per channel
(3, 15, …, 243), scrambled so that neighbouring channels get distant colours, more than 6 from
every constant the painters draw (`avoid`) in some channel. The tab hover mix
(`PxTabs.hoverBg`, `(6f + 94g + 50) / 100` per channel) of two lattice values lands on the lattice
exactly when their three channel differences all lie in {0, ±192, ±204}, so no two codes differ
that way (`aliases`).

**Sides.** The drawing code tests a few colours for light or dark (`sideSites`); a code of a
tested channel answers every test as the real value does (`answers`; a value that is not `.rgb`
takes each test's non-`.rgb` arm, dark everywhere today), through one of four variants per tested
channel.

Probe specs are built by slot index over `ThemeSlot.all`, never through `ThemeSpec.get`'s linear
search for a complete spec.

## References

* `docs/decisions/WP7-TH14-provenance.md`: paint provenance.
-/

namespace Ideil.UI.Paint

open Ideil.Term

/-! ## Side tests -/

/-- A light/dark test the drawing code applies to a colour. -/
inductive SideTest
  /-- `r + g + b > 384`. -/
  | sum384
  /-- Luma `299 r + 587 g + 114 b > 128000`. -/
  | luma
deriving BEq, Repr, Inhabited

/-- Whether the test reads the 8-bit colour as light. -/
def SideTest.light (t : SideTest) (r g b : Nat) : Bool :=
  match t with
  | .sum384 => r + g + b > 384
  | .luma => r * 299 + g * 587 + b * 114 > 128000

/-- A place where the drawing code tests a slot channel's colour for light or dark. -/
structure SideSite where
  /-- The slot tested. -/
  slot : ThemeSlot
  /-- Its channel. -/
  ch : Channel
  /-- The test. -/
  test : SideTest
  /-- What the test answers for a colour that is not `.rgb`. -/
  nonRgbLight : Bool := false
  /-- The drawing code's site. -/
  site : String
deriving Repr, Inhabited

/-- Every light/dark test of a slot colour in the drawing code. A new painter adds no side test; one
that must exist is added here in the same commit (a unit test checks every code against every
site). -/
def sideSites : Array SideSite := #[
  { slot := .editor, ch := .bg, test := .sum384, site := "PxFrame.cardOps: inactive window shell" },
  { slot := .editor, ch := .bg, test := .sum384, site := "PxSide.validationColors" },
  { slot := .editor, ch := .bg, test := .sum384, site := "PxPick.lightTheme" },
  { slot := .tabActiveBg, ch := .bg, test := .luma, site := "PxPick: key caps" },
  { slot := .tabActiveBg, ch := .bg, test := .luma,
    site := "IdeilGui.Loop: following the macOS appearance (outside any scene)" }]

/-- What a site's test answers for colour `c`. -/
def SideSite.answer (s : SideSite) (c : Color) : Bool :=
  match c with
  | .rgb r g b => s.test.light r.toNat g.toNat b.toNat
  | _ => s.nonRgbLight

/-- The tested channels, in a fixed order (`variant`'s first index). -/
def sideChannels : Array (ThemeSlot × Channel) := #[(.editor, .bg), (.tabActiveBg, .bg)]

/-- The answers colour `c` gives to both tests as a two-bit class (bit 0 `sum384`, bit 1
`luma`), with the non-`.rgb` arms for a colour that is not `.rgb`. -/
def answers (c : Color) : Nat :=
  match c with
  | .rgb r g b =>
    (if SideTest.sum384.light r.toNat g.toNat b.toNat then 1 else 0) +
      (if SideTest.luma.light r.toNat g.toNat b.toNat then 2 else 0)
  | _ => 0

/-! ## Codes -/

/-- The constants the painters and the GUI palette draw (`0xRRGGBB`): Seti's file icon colours,
the key caps, the validation colours, the built-in theme's colours and the palette's built-in
words, black and white. No code is within 6 of one in every channel. -/
def avoid : Array Nat :=
  #[0x000000, 0x0DBC79, 0x11A8CD, 0x181818, 0x1E1E1E, 0x202020, 0x23D18B, 0x2472C8, 0x252526,
    0x264F78, 0x282828, 0x29B8DB, 0x2D2D2D, 0x333333, 0x352A05, 0x373D29, 0x3794FF, 0x3A1D1D,
    0x3A3D41, 0x3B8EEA, 0x3C3C3C, 0x404040, 0x444444, 0x454545, 0x474747, 0x4B1818, 0x4EC9B0,
    0x515C6A, 0x519ABA, 0x569CD6, 0x5A1D1D, 0x623315, 0x6A9955, 0x6D8086, 0x75BEFF, 0x767676,
    0x808080, 0x81B88B, 0x89D185, 0x8DC149, 0x969696, 0x9CDCFE, 0xA074C4, 0xA9A9A9, 0xAD0707,
    0xB180D7, 0xB5CEA8, 0xB69500, 0xB89500, 0xBBBBBB, 0xBC3FBC, 0xBE1100, 0xBFBFBF, 0xC586C0,
    0xC74E39, 0xCBCB41, 0xCC3E44, 0xCCA700, 0xCCCCCC, 0xCD3131, 0xCE9178, 0xD4D4D4, 0xD670D6,
    0xDCDCAA, 0xDDDDDD, 0xE09030, 0xE2C08D, 0xE37933, 0xE5E510, 0xE5E5E5, 0xEE9D28, 0xF14C4C,
    0xF44747, 0xF48771, 0xF5F543, 0xFDEDED, 0xFDF6E3, 0xFFC800, 0xFFCC00, 0xFFFFFF]

/-- The channels of a packed `0xRRGGBB`. -/
def unpack (v : Nat) : Nat × Nat × Nat := (v / 65536 % 256, v / 256 % 256, v % 256)

/-- `0xRRGGBB` of three channels. -/
def pack (r g b : Nat) : Nat := r * 65536 + g * 256 + b

/-- `|a - b|`. -/
private def dist (a b : Nat) : Nat := if a ≥ b then a - b else b - a

/-- Whether two packed colours are within `d` of each other in every channel. -/
def near (d a b : Nat) : Bool :=
  let (r, g, bl) := unpack a
  let (r', g', bl') := unpack b
  dist r r' ≤ d && dist g g' ≤ d && dist bl bl' ≤ d

/-- Whether the hover mix of two lattice colours can land on the lattice: every channel
difference in {0, ±192, ±204}. -/
def aliases (a b : Nat) : Bool :=
  let (r, g, bl) := unpack a
  let (r', g', bl') := unpack b
  let ok (x y : Nat) := let d := dist x y; d == 0 || d == 192 || d == 204
  ok r r' && ok g g' && ok bl bl'

/-- The lattice points in scrambled order, none near black, white or a constant. -/
def lattice : Array Nat := Id.run do
  let n := 21 * 21 * 21
  let mut out : Array Nat := #[]
  for k in [0:n] do
    let i := (k * 7919) % n
    let (r, g, b) := (3 + 12 * (i / 441), 3 + 12 * (i / 21 % 21), 3 + 12 * (i % 21))
    if r + g + b < 40 || r + g + b > 700 then continue
    let v := pack r g b
    if avoid.any (near 6 v) then continue
    out := out.push v
  return out

/-- The number of slot channels: two per slot of `ThemeSlot.all`. -/
def channelCount : Nat := 2 * ThemeSlot.all.size

/-- A slot channel's position among the codes: `2 * index + (0 for fg, 1 for bg)`. -/
def chIndex (k : ThemeSlot) (ch : Channel) : Nat := 2 * k.index + (if ch == .fg then 0 else 1)

/-- The codes: one per slot channel (`chIndex` order), then four variants per tested channel
(`sideChannels` order, class 0 to 3: the code with those `answers`). Allocated once, in lattice
order, each the first point that is unused, has the class asked for and aliases no code before
it. -/
def codes : Array Nat := Id.run do
  let lat := lattice
  let mut used : Array Bool := Array.replicate lat.size false
  let mut out : Array Nat := #[]
  let want : Array (Option Nat) := (Array.replicate channelCount none) ++
    ((sideChannels.flatMap fun _ => #[0, 1, 2, 3]).map some)
  for w in want do
    let mut j := 0
    let mut found := false
    while j < lat.size && !found do
      let v := lat[j]!
      let (r, g, b) := unpack v
      let cls := answers (.rgb r.toUInt8 g.toUInt8 b.toUInt8)
      if !used[j]! && w.all (· == cls) && !out.any (aliases v) then
        used := used.set! j true
        out := out.push v
        found := true
      j := j + 1
  return out

/-- A packed colour as a theme colour. -/
def colorOfPacked (v : Nat) : Color :=
  let (r, g, b) := unpack v
  .rgb r.toUInt8 g.toUInt8 b.toUInt8

/-- The code of slot channel `k`/`ch` for a real value `real`: a tested channel's variant with the
real value's answers, otherwise the channel's own code. -/
def code (k : ThemeSlot) (ch : Channel) (real : Color) : Nat :=
  match sideChannels.findIdx? (· == (k, ch)) with
  | some s => codes.getD (channelCount + 4 * s + answers real) 0
  | none => codes.getD (chIndex k ch) 0

/-! ## Probe specs -/

/-- The code book of a probe spec: which code means which slot channel, with the real value it
stands for. -/
structure CodeBook where
  /-- `0xRRGGBB` of a code ↦ the slot channel and its real value. -/
  decode : Std.HashMap Nat (ThemeSlot × Channel × Color) := {}
deriving Inhabited

/-- A spec's styles in `ThemeSlot.all` order: read directly from a complete spec, through
`ThemeSpec.get` otherwise. -/
def stylesOf (sp : ThemeSpec) : Array Style :=
  if sp.isComplete then sp.styles.map (·.2) else ThemeSlot.all.map sp.get

/-- Recode `sp`'s channels for which `pick` holds (it sees the slot, the channel and the real
value), keeping everything else; the code book of the codes used. -/
def recode (sp : ThemeSpec) (pick : ThemeSlot → Channel → Color → Bool) :
    ThemeSpec × CodeBook := Id.run do
  let sts := stylesOf sp
  let mut book : Std.HashMap Nat (ThemeSlot × Channel × Color) := {}
  let mut styles : Array (ThemeSlot × Style) := Array.mkEmpty sts.size
  for h : i in [0:sts.size] do
    let st := sts[i]
    let k := ThemeSlot.all[i]!
    let mut st' := st
    if pick k .fg st.fg then
      let c := code k .fg st.fg
      book := book.insert c (k, .fg, st.fg)
      st' := { st' with fg := colorOfPacked c }
    if pick k .bg st.bg then
      let c := code k .bg st.bg
      book := book.insert c (k, .bg, st.bg)
      st' := { st' with bg := colorOfPacked c }
    styles := styles.push (k, st')
  return ({ sp with styles }, { decode := book })

/-- Whether a colour is an explicit `.rgb`. -/
def isRgb : Color → Bool
  | .rgb .. => true
  | _ => false

/-- The value probe: every explicit `.rgb` slot channel replaced by its code; `.default`, `std`,
`bright`, `idx`, the flags and the side of every tested colour kept. -/
def valueProbe (sp : ThemeSpec) : ThemeSpec × CodeBook := recode sp fun _ _ c => isRgb c

/-- The owner probe: every slot channel replaced by its code, palette-relative and `.default`
ones included; the flags kept; each tested channel's code answers the side tests as the real value
does. -/
def ownerProbe (sp : ThemeSpec) : ThemeSpec × CodeBook := recode sp fun _ _ _ => true

/-- The real spec with the slot channels `chs` alone set to their codes (with the sides of their
real values): one render shows where an edit of them shows. -/
def nudgeAll (sp : ThemeSpec) (chs : Array (ThemeSlot × Channel)) : ThemeSpec :=
  (recode sp fun k ch _ => chs.contains (k, ch)).1

/-- The real spec with slot channel `k`/`ch` alone set to its code (for the reach). -/
def nudge (sp : ThemeSpec) (k : ThemeSlot) (ch : Channel) : ThemeSpec := nudgeAll sp #[(k, ch)]

/-! ## Keys -/

/-- A colour's kind for the value probe: `.default`, palette-relative, or explicit. -/
private def kindOf : Color → UInt64
  | .default => 0
  | .rgb .. => 2
  | _ => 1

/-- A style's flags. -/
private def flagsOf (st : Style) : UInt64 :=
  (if st.bold then 1 else 0) + (if st.underline then 2 else 0) + (if st.reverse then 4 else 0) +
    (if st.italic then 8 else 0)

/-- What both probes depend on besides the colours: the flags, the sides of the tested channels,
the corner radius and the colour depth. -/
private def baseKey (sp : ThemeSpec) (sts : Array Style) (caps : Ansi.Caps) : UInt64 := Id.run do
  let mut h : UInt64 :=
    mixHash (hash sp.radiusPx) (mixHash (hash caps.truecolor) (hash caps.colors))
  for st in sts do
    h := mixHash h (flagsOf st)
  for (k, ch) in sideChannels do
    let st := sts.getD k.index {}
    h := mixHash h (hash (answers (if ch == .fg then st.fg else st.bg)))
  return h

/-- What the value probe depends on besides the scene: per slot channel, `.default` or
palette-relative or explicit; the flags; the side of each tested colour; the radius and depth. -/
def valueKey (sp : ThemeSpec) (caps : Ansi.Caps) : UInt64 := Id.run do
  let sts := stylesOf sp
  let mut h := baseKey sp sts caps
  for st in sts do
    h := mixHash h (kindOf st.fg * 3 + kindOf st.bg)
  return h

/-- What the owner probe depends on: the flags, the sides, the radius and the depth. Setting a
slot to `.default` or back does not change it. -/
def ownerKey (sp : ThemeSpec) (caps : Ansi.Caps) : UInt64 := baseKey sp (stylesOf sp) caps

end Ideil.UI.Paint
