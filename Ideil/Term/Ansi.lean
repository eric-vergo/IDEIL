import Ideil.Term.Screen
import Ideil.Term.Base64

/-!
# ANSI output

Only a conservative subset is emitted: CUP, SGR 0/1/4/7 with 30-37/90-97
foreground and 40-47 background, EL, alt screen, cursor show/hide,
bracketed paste, mouse and focus reporting, OSC 52 clipboard and OSC 2 title. A frame is built as one `String` and written with a
single `putStr` followed by `flush`.
-/

namespace Ideil.Term.Ansi

def esc : String := "\x1b["

def cup (row col : Nat) : String := s!"{esc}{row + 1};{col + 1}H"
def el : String := s!"{esc}K"
def sgr0 : String := s!"{esc}0m"
def altScreenOn : String := s!"{esc}?1049h"
def altScreenOff : String := s!"{esc}?1049l"
def cursorHide : String := s!"{esc}?25l"
def cursorShow : String := s!"{esc}?25h"
def pasteOn : String := s!"{esc}?2004h"
def pasteOff : String := s!"{esc}?2004l"
/-- Mouse reporting: clicks (1000), drags (1002), SGR coordinates (1006). -/
def mouseOn : String := s!"{esc}?1000h{esc}?1002h{esc}?1006h"
def mouseOff : String := s!"{esc}?1006l{esc}?1002l{esc}?1000l"
/-- Focus in/out reports (`CSI I` / `CSI O`). -/
def focusOn : String := s!"{esc}?1004h"
def focusOff : String := s!"{esc}?1004l"

/-- OSC 52: put `text` on the system clipboard (terminals that allow it). -/
def osc52 (text : String) : String := "\x1b]52;c;" ++ Base64.encode text.toUTF8 ++ "\x07"
/-- OSC 2: window title. Control characters are dropped so the title cannot end the sequence. -/
def osc2 (title : String) : String :=
  "\x1b]2;" ++ String.ofList (title.toList.filter fun c => c.toNat ≥ 0x20 && c.toNat != 0x7f) ++ "\x07"

private def fgCode : Color → Option Nat
  | .default => none
  | .std n => some (30 + n % 8)
  | .bright n => some (90 + n % 8)

/-- Bright backgrounds are not in the subset; they map to the normal ones. -/
private def bgCode : Color → Option Nat
  | .default => none
  | .std n | .bright n => some (40 + n % 8)

/-- Full SGR for a style, always starting from a reset. -/
def sgr (st : Style) : String :=
  let codes : List Nat :=
    [0] ++ (if st.bold then [1] else []) ++ (if st.underline then [4] else [])
      ++ (if st.reverse then [7] else []) ++ (fgCode st.fg).toList ++ (bgCode st.bg).toList
  esc ++ ";".intercalate (codes.map toString) ++ "m"

/-- Render updates and the final cursor state into one string. -/
def renderUpdates (ups : Array Update) (cursor : Option (Nat × Nat)) : String := Id.run do
  let mut out := cursorHide
  let mut cur : Option Style := none
  for u in ups do
    match u with
    | .run r c cells eol =>
      out := out ++ cup r c
      for cell in cells do
        if cur != some cell.style then
          out := out ++ sgr cell.style
          cur := some cell.style
        out := out.push cell.ch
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
def frame (old : Option Screen) (new : Screen) : String :=
  let ups := match old with
    | some o => Screen.diff o new
    | none => Screen.full new
  renderUpdates ups new.cursor

/-- Write a string with a single `putStr`, then flush. -/
def write (out : IO.FS.Stream) (s : String) : IO Unit := do
  out.putStr s
  out.flush

end Ideil.Term.Ansi
