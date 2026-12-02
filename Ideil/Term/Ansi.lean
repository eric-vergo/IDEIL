/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen
import Ideil.Term.Base64

/-!
# ANSI output

IDEiL sends only a conservative subset of sequences:

* CUP;
* SGR 0/1/3/4/7, with foreground 30-37/90-97 and background 40-47;
* `38;5`/`48;5` and `38;2`/`48;2` when `Caps` permits them (if not, the colors are quantized);
* EL, the alternate screen, cursor show and hide, and bracketed paste;
* mouse and focus reports;
* the OSC 52 clipboard and the OSC 2 title.

IDEiL builds a frame as one `String` and writes it with one `putStr` followed by `flush`.
-/

namespace Ideil.Term.Ansi

/-- The control sequence introducer, `ESC [`. -/
def esc : String := "\x1b["

/-- Move the cursor to the 0-based `row` and `col` (written 1-based). -/
def cup (row col : Nat) : String := s!"{esc}{row + 1};{col + 1}H"
/-- Erase from the cursor to the end of the line. -/
def el : String := s!"{esc}K"
/-- Reset all text attributes. -/
def sgr0 : String := s!"{esc}0m"
/-- Switch to the alternate screen. -/
def altScreenOn : String := s!"{esc}?1049h"
/-- Switch back to the main screen. -/
def altScreenOff : String := s!"{esc}?1049l"
/-- Hide the cursor. -/
def cursorHide : String := s!"{esc}?25l"
/-- Show the cursor. -/
def cursorShow : String := s!"{esc}?25h"
/-- Turn on bracketed paste. -/
def pasteOn : String := s!"{esc}?2004h"
/-- Turn off bracketed paste. -/
def pasteOff : String := s!"{esc}?2004l"
/-- Mouse reports: clicks (1000), drags (1002), SGR coordinates (1006). -/
def mouseOn : String := s!"{esc}?1000h{esc}?1002h{esc}?1006h"
/-- Turns mouse reports off (the inverse of `mouseOn`). -/
def mouseOff : String := s!"{esc}?1006l{esc}?1002l{esc}?1000l"
/-- Focus in/out reports (`CSI I` / `CSI O`). -/
def focusOn : String := s!"{esc}?1004h"
/-- Turns focus reports off. -/
def focusOff : String := s!"{esc}?1004l"

/-- OSC 52: puts `text` on the system clipboard (in terminals that permit it). -/
def osc52 (text : String) : String := "\x1b]52;c;" ++ Base64.encode text.toUTF8 ++ "\x07"
/-- OSC 2: the window title. Each character is sent as a cell shows it (`Screen.safeText`). A
bidirectional or invisible character shows as its marker, as in the editor and in the title of the
GUI. No control character is sent (C0, DEL or C1), because a terminal can take each of them as the
end of the sequence. -/
def osc2 (title : String) : String :=
  "\x1b]2;" ++ Ideil.Term.Screen.safeText title ++ "\x07"

/-- What the terminal can show: 24-bit color, the xterm 256 palette, or only the 16 ANSI colors.
`idx` and `rgb` are quantized down to `colors`. `std` and `bright` always pass through. -/
structure Caps where
  /-- True if the terminal can show 24-bit color. -/
  truecolor : Bool := true
  /-- 24, 256 or 16. -/
  colors : Nat := 24
deriving Repr, BEq, Inhabited

namespace Caps
/-- True if the terminal shows 24-bit color. -/
def full (c : Caps) : Bool := c.truecolor || c.colors == 24
/-- True if the terminal shows at least the xterm 256 palette. -/
def has256 (c : Caps) : Bool := c.full || c.colors ≥ 256
/-- A terminal with the xterm 256 palette but no 24-bit color. -/
def c256 : Caps := { truecolor := false, colors := 256 }
/-- A terminal with only the 16 ANSI colours. -/
def c16 : Caps := { truecolor := false, colors := 16 }

/-- The rules, in order:

* `IDEIL_COLORS` (`16`, `256`, `24` or `truecolor`) has priority;
* if not, `COLORTERM` ∈ {truecolor, 24bit} means 24-bit;
* if not, a `TERM` that contains `256color` means 256;
* if not, the result is 16. -/
def ofEnv (ideilColors colorterm term : Option String) : Caps :=
  match ideilColors with
  | some "16" => c16
  | some "256" => c256
  | some "24" | some "truecolor" | some "24bit" => {}
  | _ =>
    if colorterm == some "truecolor" || colorterm == some "24bit" then {}
    else if ((term.getD "").splitOn "256color").length > 1 then c256
    else c16

/-- The capabilities for the current process: `ofEnv` on `IDEIL_COLORS`, `COLORTERM` and `TERM`. -/
def detect : IO Caps :=
  return ofEnv (← IO.getEnv "IDEIL_COLORS") (← IO.getEnv "COLORTERM") (← IO.getEnv "TERM")
end Caps

/-- xterm's default values for the 16 ANSI colours (normal, then bright). -/
def ansi16 : Array (Nat × Nat × Nat) := #[
  (0, 0, 0), (205, 0, 0), (0, 205, 0), (205, 205, 0), (0, 0, 238), (205, 0, 205), (0, 205, 205),
  (229, 229, 229), (127, 127, 127), (255, 0, 0), (0, 255, 0), (255, 255, 0), (92, 92, 255),
  (255, 0, 255), (0, 255, 255), (255, 255, 255)]

private def cubeLevels : Array Nat := #[0, 95, 135, 175, 215, 255]

/-- RGB of an xterm 256-colour index. -/
def idxRgb (n : Nat) : Nat × Nat × Nat :=
  if n < 16 then ansi16.getD n (0, 0, 0)
  else if n < 232 then
    let k := n - 16
    (cubeLevels.getD (k / 36) 0, cubeLevels.getD (k / 6 % 6) 0, cubeLevels.getD (k % 6) 0)
  else let v := 8 + 10 * (n - 232); (v, v, v)

private def dist2 (a b : Nat × Nat × Nat) : Nat :=
  let d (x y : Nat) := if x ≥ y then x - y else y - x
  let (r1, g1, b1) := a
  let (r2, g2, b2) := b
  d r1 r2 * d r1 r2 + d g1 g2 * d g1 g2 + d b1 b2 * d b1 b2

/-- Nearest 6x6x6-cube or grey-ramp index (16..255). -/
def nearest256 (c : Nat × Nat × Nat) : Nat :=
  let (r, g, b) := c
  let lvl (v : Nat) : Nat := Id.run do
    let mut best := 0
    for i in [1:6] do
      if dist2 (v, 0, 0) (cubeLevels[i]!, 0, 0) < dist2 (v, 0, 0) (cubeLevels[best]!, 0, 0) then
        best := i
    return best
  let cube := 16 + 36 * lvl r + 6 * lvl g + lvl b
  let avg := (r + g + b) / 3
  let gi := if avg < 8 then 0 else min 23 ((avg - 8 + 5) / 10)
  let grey := 232 + gi
  if dist2 c (idxRgb grey) < dist2 c (idxRgb cube) then grey else cube

/-- Nearest of the 16 ANSI colours, as `std`/`bright`. -/
def nearest16 (c : Nat × Nat × Nat) : Color := Id.run do
  let mut best := 0
  for i in [1:16] do
    if dist2 c (ansi16[i]!) < dist2 c (ansi16[best]!) then best := i
  return if best < 8 then .std best else .bright (best - 8)

/-- Reduces a color to what `caps` can show. -/
def quantize (caps : Caps) (c : Color) : Color :=
  match c with
  | .idx n =>
    if caps.has256 then c
    else if n < 8 then .std n else if n < 16 then .bright (n - 8) else nearest16 (idxRgb n)
  | .rgb r g b =>
    if caps.full then c
    else if caps.has256 then .idx (nearest256 (r.toNat, g.toNat, b.toNat))
    else nearest16 (r.toNat, g.toNat, b.toNat)
  | c => c

/-- The SGR parameters for a foreground color (after quantization). -/
def fgCode (caps : Caps) (c : Color) : List Nat :=
  match quantize caps c with
  | .default => []
  | .std n => [30 + n % 8]
  | .bright n => [90 + n % 8]
  | .idx n => [38, 5, n % 256]
  | .rgb r g b => [38, 2, r.toNat, g.toNat, b.toNat]

/-- The background parameters. Bright backgrounds are not in the subset, and they map to the normal
backgrounds. -/
def bgCode (caps : Caps) (c : Color) : List Nat :=
  match quantize caps c with
  | .default => []
  | .std n | .bright n => [40 + n % 8]
  | .idx n => [48, 5, n % 256]
  | .rgb r g b => [48, 2, r.toNat, g.toNat, b.toNat]

/-- The full SGR for a style. It always starts from a reset. -/
def sgr (st : Style) (caps : Caps := {}) : String :=
  let codes : List Nat :=
    [0] ++ (if st.bold then [1] else []) ++ (if st.italic then [3] else [])
      ++ (if st.underline then [4] else [])
      ++ (if st.reverse then [7] else []) ++ fgCode caps st.fg ++ bgCode caps st.bg
  esc ++ ";".intercalate (codes.map toString) ++ "m"

/-- Render updates and the final cursor state into one string. -/
def renderUpdates (ups : Array Update) (cursor : Option (Nat × Nat)) (caps : Caps := {}) :
    String := Id.run do
  let mut out := cursorHide
  let mut cur : Option Style := none
  for u in ups do
    match u with
    | .run r c cells eol =>
      out := out ++ cup r c
      for cell in cells do
        -- the right half of a wide glyph: the terminal already advanced past it
        if cell.cont then continue
        if cur != some cell.style then
          out := out ++ sgr cell.style caps
          cur := some cell.style
        -- whatever wrote the cell, no control character reaches the terminal
        out := out.push (Screen.safeChar cell.ch)
      if eol then
        if cur != some {} then
          out := out ++ sgr0
          cur := some {}
        out := out ++ el
  out := out ++ sgr0
  match cursor with
  | some (r, c) => out := out ++ cup r c ++ cursorShow
  | none => pure ()
  return out

/-- Diff two frames (or repaint fully when `old` is `none`) and render. -/
def frame (old : Option Screen) (new : Screen) (caps : Caps := {}) : String :=
  let ups := match old with
    | some o => Screen.diff o new
    | none => Screen.full new
  renderUpdates ups new.cursor caps

/-- Write a string with a single `putStr`, then flush. -/
def write (out : IO.FS.Stream) (s : String) : IO Unit := do
  out.putStr s
  out.flush

end Ideil.Term.Ansi
