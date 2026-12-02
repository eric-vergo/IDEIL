/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Paint.Types
import Ideil.UI.ThemePalette
import Std.Data.HashMap

/-!
# Paint provenance: the probe specs

The app runs its own code that draws on specs whose slot colors are unique codes. Thus each drawn
color names the slot channel that it came from:

- `valueProbe`: each explicit `.rgb` slot channel is coded. `.default`, `std`, `bright`, `idx` and
  the flags are kept. Its decode names the *value that is drawn*;
- `ownerProbe`: each slot channel is coded, and the flags are kept. Its decode names the *owner*,
  the first slot that the code that draws examined;
- `nudge`: the real spec with only one slot channel (or a few) coded, for the reach of an edit.

**Codes.** There is one fixed code for each slot channel (`code`). The codes are on a lattice of 21
values for each channel (3, 15, …, 243). They are scrambled so that neighboring channels get distant
colors. In some channel, each code is more than 6 from each constant that the painters draw
(`avoid`).

The tab hover mix is `PxTabs.hoverBg`, `(6f + 94g + 50) / 100` for each channel. The mix of two
lattice values lands exactly on the lattice when all three channel differences are in {0, ±192,
±204}. Thus no two codes are different in that way (`aliases`).

**Sides.** The code that draws tests some colors for light or dark (`sideSites`). A code of a tested
channel answers each test as the real value does (`answers`), through one of four variants for each
tested channel. A value that is not `.rgb` takes the arm of each test for values that are not
`.rgb`, which is dark everywhere now.

Probe specs are built by slot index over `ThemeSlot.all`, never through the linear search of
`ThemeSpec.get` for a complete spec.

## References

* `docs/design/theme-designer.md`: paint provenance.
-/

namespace Ideil.UI.Paint

open Ideil.Term

/-! ## Side tests -/

/-- A light/dark test that the code that draws applies to a color. -/
inductive SideTest
  /-- `r + g + b > 384`. -/
  | sum384
  /-- Luma `299 r + 587 g + 114 b > 128000`. -/
  | luma
deriving BEq, Repr, Inhabited

/-- True if the test reads the 8-bit color as light. -/
def SideTest.light (t : SideTest) (r g b : Nat) : Bool :=
  match t with
  | .sum384 => r + g + b > 384
  | .luma => r * 299 + g * 587 + b * 114 > 128000

/-- A place where the code that draws tests the color of a slot channel for light or dark. -/
structure SideSite where
  /-- The slot tested. -/
  slot : ThemeSlot
  /-- Its channel. -/
  ch : Channel
  /-- The test. -/
  test : SideTest
  /-- What the test answers for a color that is not `.rgb`. -/
  nonRgbLight : Bool := false
  /-- The site in the code that draws. -/
  site : String
deriving Repr, Inhabited

/-- Each light/dark test of a slot color in the code that draws. A new painter adds no side test. A
test that must exist is added here in the same commit (a unit test checks each code against each
site). -/
def sideSites : Array SideSite := #[
  { slot := .editor, ch := .bg, test := .sum384, site := "PxFrame.cardOps: inactive window shell" },
  { slot := .editor, ch := .bg, test := .sum384, site := "PxSide.validationColors" },
  { slot := .editor, ch := .bg, test := .sum384, site := "PxPick.lightTheme" },
  { slot := .editor, ch := .bg, test := .sum384, site := "PxIcons.drawnLight" },
  { slot := .tabActiveBg, ch := .bg, test := .luma, site := "PxPick: key caps" },
  { slot := .tabActiveBg, ch := .bg, test := .luma,
    site := "IdeilGui.Loop: following the macOS appearance (outside any scene)" }]

/-- True if the test of the site `s` reads the color `c` as light. -/
def SideSite.answer (s : SideSite) (c : Color) : Bool :=
  match c with
  | .rgb r g b => s.test.light r.toNat g.toNat b.toNat
  | _ => s.nonRgbLight

/-- The tested channels, in a fixed order (`variant`'s first index). -/
def sideChannels : Array (ThemeSlot × Channel) := #[(.editor, .bg), (.tabActiveBg, .bg)]

/-- The answers that color `c` gives to the two tests, as a two-bit class (bit 0 `sum384`, bit 1
`luma`). A color that is not `.rgb` takes the arms for non-`.rgb` values. -/
def answers (c : Color) : Nat :=
  match c with
  | .rgb r g b =>
    (if SideTest.sum384.light r.toNat g.toNat b.toNat then 1 else 0) +
      (if SideTest.luma.light r.toNat g.toNat b.toNat then 2 else 0)
  | _ => 0

/-! ## Codes -/

/-- The constants that the painters and the GUI palette draw (`0xRRGGBB`):

* the file icon colors of Seti;
* the key caps;
* the validation colors;
* the colors of the built-in theme, and the built-in words of the palette;
* black and white.

No code is in 6 of a constant in each channel. -/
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

/-- True if two packed colors are in `d` of each other in each channel. -/
def near (d a b : Nat) : Bool :=
  let (r, g, bl) := unpack a
  let (r', g', bl') := unpack b
  dist r r' ≤ d && dist g g' ≤ d && dist bl bl' ≤ d

/-- True if the hover mix of two lattice colors can land on the lattice: each channel difference is
in {0, ±192, ±204}. -/
def aliases (a b : Nat) : Bool :=
  let (r, g, bl) := unpack a
  let (r', g', bl') := unpack b
  let ok (x y : Nat) := let d := dist x y; d == 0 || d == 192 || d == 204
  ok r r' && ok g g' && ok bl bl'

/-- The lattice points in scrambled order, none near black, white or a constant of `avoid`. -/
def latticeFor (avoid : Array Nat) : Array Nat := Id.run do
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

/-- The code allocation. It gives one code for each slot channel (in the order of `chIndex`). Then
it gives four variants for each tested channel (in the order of `sideChannels`, class 0 to 3: the
code with those `answers`). Each code is the first lattice point (`latticeFor avoid`) that is not
used, has the class asked for, and aliases no code before it. -/
def allocateCodes (avoid : Array Nat) : Array Nat := Id.run do
  let lat := latticeFor avoid
  let mut used : Array Bool := Array.replicate lat.size false
  let mut out : Array Nat := #[]
  let want : Array (Option Nat) := (Array.replicate channelCount none) ++
    ((sideChannels.flatMap fun _ => #[0, 1, 2, 3]).map some)
  for w in want do
    for h : j in [0:lat.size] do
      let v := lat[j]
      let (r, g, b) := unpack v
      let cls := answers (.rgb r.toUInt8 g.toUInt8 b.toUInt8)
      if !used.getD j true && w.all (· == cls) && !out.any (aliases v) then
        used := used.set! j true
        out := out.push v
        break
  return out

/-- The codes, `allocateCodes avoid` written out (a unit test checks they are equal), so no binary
spends the allocation's time at start-up. -/
def codes : Array Nat :=
  #[0xCFF31B, 0xABE733, 0x87DB4B, 0x63CF63, 0x3FC37B, 0x1BB793, 0xF3ABAB, 0xCF9FC3, 0xAB93DB,
    0x8787F3, 0x63870F, 0x3F7B27, 0x1B6F3F, 0xF36357, 0xCF576F, 0xAB4B87, 0x873F9F, 0x6333B7,
    0x3F27CF, 0x1B1BE7, 0xF31B03, 0xCF0F1B, 0xAB0333, 0x7BF34B, 0x57E763, 0x33DB7B, 0x0FCF93,
    0xE7C3AB, 0xC3B7C3, 0x9FABDB, 0x7B9FF3, 0x579F0F, 0x339327, 0x0F873F, 0xE77B57, 0xC36F6F,
    0x9F6387, 0x7B579F, 0x574BB7, 0x333FCF, 0xE73303, 0xC3271B, 0x9F1B33, 0x7B0F4B, 0x570363,
    0x27F37B, 0x03E793, 0xB7CFC3, 0x93C3DB, 0x6FB7F3, 0x4BB70F, 0x27AB27, 0x039F3F, 0xDB9357,
    0xB7876F, 0x937B87, 0x6F6F9F, 0x4B63B7, 0x2757CF, 0x034BE7, 0xDB4B03, 0xB73F1B, 0x933333,
    0x6F274B, 0x4B1B63, 0x270F7B, 0x030393, 0xCFF3AB, 0xABE7C3, 0x87DBDB, 0x63CFF3, 0x3FCF0F,
    0x1BC327, 0xF3B73F, 0xCFAB57, 0xAB9F6F, 0x879387, 0x63879F, 0x3F7BB7, 0x1B6FCF, 0xF363E7,
    0xCF6303, 0xAB571B, 0x874B33, 0x633F4B, 0x3F3363, 0x1B277B, 0xF31B93, 0xCF0FAB, 0xAB03C3,
    0x7BF3DB, 0x57E7F3, 0x33E70F, 0x0FDB27, 0xE7CF3F, 0xC3C357, 0x9FB76F, 0x7BAB87, 0x579F9F,
    0x3393B7, 0x0F87CF, 0xE77BE7, 0xC37B03, 0x9F6F1B, 0x7B6333, 0x57574B, 0x334B63, 0x0F3F7B,
    0xE73393, 0xC327AB, 0x9F1BC3, 0x7B0FDB, 0x5703F3, 0x33030F, 0x03F327, 0xDBE73F, 0xB7DB57,
    0x93CF6F, 0x6FC387, 0x4BB79F, 0x27ABB7, 0x039FCF, 0xDB93E7, 0x93871B, 0x6F7B33, 0x4B6F4B,
    0x276363, 0x03577B, 0xDB4B93, 0xB73FAB, 0x9333C3, 0x6F27DB, 0x4B1BF3, 0x271B0F, 0x030F27,
    0xDB033F, 0xABF357, 0x87E76F, 0x63DB87, 0x3FCF9F, 0x1BC3B7, 0xF3B7CF, 0xCFABE7, 0xABAB03,
    0x879F1B, 0x639333, 0x3F874B, 0x1B7B63, 0xF36F7B, 0xCF6393, 0xAB57AB, 0x874BC3, 0x633FDB,
    0x3F33F3, 0x1B330F, 0xF32727, 0xCF1B3F, 0xAB0F57, 0x87036F, 0x57F387, 0x33E79F, 0x0FDBB7,
    0xE7CFCF, 0xC3C3E7, 0x9FC303, 0x7BB71B, 0x57AB33, 0x339F4B, 0x0F9363, 0xE7877B, 0xC37B93,
    0x9F6FAB, 0x7B63C3, 0x5757DB, 0x334BF3, 0x0F4B0F, 0xE73F27, 0xC3333F, 0x9F2757, 0x7B1B6F,
    0x570F87, 0x33039F, 0x03F3B7, 0xDBE7CF, 0xB7DBE7, 0x93DB03, 0x6FCF1B, 0x4BC333, 0x27B74B,
    0x03AB63, 0xDB9F7B, 0xB79393, 0x9387AB, 0x6F7BC3, 0x4B6FDB, 0x2763F3, 0x03630F, 0xDB5727,
    0xB74B3F, 0x933F57, 0x6F336F, 0x4B2787, 0x271B9F, 0x030FB7, 0xDB03CF, 0xABF3E7, 0x87F303,
    0x63E71B, 0x3FDB33, 0x1BCF4B, 0xF3C363, 0xCFB77B, 0xABAB93, 0x879FAB, 0x6393C3, 0x3F87DB,
    0x1B7BF3, 0xF37B0F, 0xCF6F27, 0xAB633F, 0x875757, 0x634B6F, 0x3F3F87, 0x1B339F, 0xF327B7,
    0xCF1BCF, 0xAB0FE7, 0x870F03, 0x63031B, 0x33F333, 0x0FE74B, 0xE7DB63, 0xC3CF7B, 0x9FC393,
    0x7BB7AB, 0x57ABC3, 0x339FDB, 0x0F93F3, 0xE7930F, 0xC38727, 0x9F7B3F, 0x7B6F57, 0x57636F,
    0x335787, 0x0F4B9F, 0xE73FB7, 0xC333CF, 0x9F27E7, 0x7B2703, 0x330F33, 0x0F034B, 0xDBF363,
    0xB7E77B, 0x93DB93, 0x6FCFAB, 0x4BC3C3, 0x03ABF3, 0xDBAB0F, 0xB79F27, 0x93933F, 0x6F8757,
    0x4B7B6F, 0x276F87, 0x03639F, 0xDB57B7, 0xB74BCF, 0x933FE7, 0x6F3F03, 0x4B331B, 0x031B4B,
    0xDB0F63, 0xB7037B, 0x87F393, 0x63E7AB, 0x3FDBC3, 0x1BCFDB, 0xF3C3F3, 0xCFC30F, 0xABB727,
    0x87AB3F, 0x639F57, 0x3F936F, 0x1B8787, 0xF37B9F, 0xCF6FB7, 0xAB63CF, 0x8757E7, 0x635703,
    0x3F4B1B, 0x1B3F33, 0xF3334B, 0xCF2763, 0xAB1B7B, 0x870F93, 0x6303AB, 0x33F3C3, 0x0FE7DB,
    0xE7DBF3, 0xC3DB0F, 0x9FCF27, 0x7BC33F, 0x57B757, 0x33AB6F, 0x0F9F87, 0xE7939F, 0xC387B7,
    0x9F7BCF, 0x7B6FE7, 0x576F03, 0x0F5733, 0xE74B4B, 0xC33F63, 0x9F337B, 0x7B2793, 0x571BAB,
    0x330FC3, 0xB7F30F, 0x93E727, 0x6FDB3F, 0x4BCF57, 0x27C36F, 0x03B787, 0xDBAB9F, 0xB79FB7,
    0x9393CF, 0x6F87E7, 0x4B8703, 0x036F33, 0xDB634B, 0xB75763, 0x934B7B, 0x6F3F93, 0x4B33AB,
    0x2727C3, 0xB70F0F, 0x930327, 0x63F33F, 0x3FE757, 0x1BDB6F, 0xF3CF87, 0xCFC39F, 0xABB7B7,
    0x87ABCF, 0x639FE7, 0x3F9F03, 0xF38733, 0xCF7B4B, 0xAB6F63, 0x87637B, 0x635793, 0x3F4BAB,
    0x1B3FC3, 0xF333DB, 0xAB270F, 0x871B27, 0x630F3F, 0x3F0357, 0x0FF36F, 0xE7E787, 0xC3DB9F,
    0x9FCFB7, 0x7BC3CF, 0x57B7E7, 0xE79F33, 0xC3934B, 0x9F8763, 0x576F93, 0x3363AB, 0x0F57C3,
    0xE74BDB, 0xC33FF3, 0x9F3F0F, 0x7B3327, 0x57273F, 0x331B57, 0x0F0F6F, 0xE70387, 0xB7F39F,
    0x93E7B7, 0x6FDBCF, 0x4B8793, 0xF33F6F, 0x6F937B, 0x4BCFE7, 0x277BAB, 0xCF3387, 0x3F9F93,
    0xDBB733]

/-- A packed color as a theme color. -/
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

/-- Codes again the channels of `sp` for which `pick` holds, and keeps all of the rest. `pick` sees
the slot, the channel and the real value. Returns also the code book of the codes used. -/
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

/-- True if a color is an explicit `.rgb`. -/
def isRgb : Color → Bool
  | .rgb .. => true
  | _ => false

/-- The value probe: each explicit `.rgb` slot channel is replaced by its code. `.default`, `std`,
`bright`, `idx`, the flags and the side of each tested color are kept. -/
def valueProbe (sp : ThemeSpec) : ThemeSpec × CodeBook := recode sp fun _ _ c => isRgb c

/-- The owner probe: each slot channel is replaced by its code, including channels relative to the
palette and `.default` channels. The flags are kept. The code of each tested channel answers the
side tests as the real value does. -/
def ownerProbe (sp : ThemeSpec) : ThemeSpec × CodeBook := recode sp fun _ _ _ => true

/-- The real spec with only the slot channels `chs` set to their codes (with the sides of their real
values). One render shows where an edit of them shows. -/
def nudgeAll (sp : ThemeSpec) (chs : Array (ThemeSlot × Channel)) : ThemeSpec :=
  (recode sp fun k ch _ => chs.contains (k, ch)).1

/-- The real spec with slot channel `k`/`ch` alone set to its code (for the reach). -/
def nudge (sp : ThemeSpec) (k : ThemeSlot) (ch : Channel) : ThemeSpec := nudgeAll sp #[(k, ch)]

/-! ## Keys -/

/-- The kind of a color for the value probe: `.default`, relative to the palette, or explicit. -/
private def kindOf : Color → UInt64
  | .default => 0
  | .rgb .. => 2
  | _ => 1

/-- A style's flags. -/
private def flagsOf (st : Style) : UInt64 :=
  (if st.bold then 1 else 0) + (if st.underline then 2 else 0) + (if st.reverse then 4 else 0) +
    (if st.italic then 8 else 0)

/-- What the two probes depend on, other than the colors. These are the flags, the sides of the
tested channels, the corner radius and the color depth. -/
private def baseKey (sp : ThemeSpec) (sts : Array Style) (caps : Ansi.Caps) : UInt64 := Id.run do
  let mut h : UInt64 :=
    mixHash (hash sp.radiusPx) (mixHash (hash caps.truecolor) (hash caps.colors))
  for st in sts do
    h := mixHash h (flagsOf st)
  for (k, ch) in sideChannels do
    let st := sts.getD k.index {}
    h := mixHash h (hash (answers (if ch == .fg then st.fg else st.bg)))
  return h

/-- What the value probe depends on, other than the scene. For each slot channel, this is
`.default`, relative to the palette, or explicit. It also includes the flags, the side of each
tested color, and the radius and depth. -/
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
