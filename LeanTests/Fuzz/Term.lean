/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Vt
import Ideil.Term.Input
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: the terminal

The integrated terminal's emulator reads whatever a program in it prints, and the terminal UI's
input decoder reads the keyboard and pastes; both get their bytes in reads of any size.

* `vt-chunks`: feeding the emulator a byte stream whole or in reads of any size gives the same
  grid, cursor and title.
* `vt-shape`: after any stream and any resize the grid has `rows` rows of `cols` cells and the
  cursor is inside it.
* `input-chunks`: the input decoder gives the same events for a stream decoded whole or fed in
  reads of any size (then a timeout).
-/

namespace LeanTests.Fuzz.Term

open Ideil.Term
open LeanTests.Fuzz

/-- Escape-heavy bytes: ESC, CSI and OSC introducers, parameters, finals, controls, UTF-8 lead
and continuation bytes, invalid bytes. -/
private def vtBytes : Array UInt8 := #[0x1b, 0x1b, 0x1b, 0x5b, 0x5b, 0x5d, 0x3b, 0x3b, 0x3f, 0x30,
  0x31, 0x32, 0x35, 0x39, 0x07, 0x5c, 0x0a, 0x0d, 0x08, 0x09, 0x41, 0x42, 0x43, 0x44, 0x48, 0x4a,
  0x4b, 0x6d, 0x68, 0x6c, 0x72, 0x50, 0x40, 0x4c, 0x4d, 0x53, 0x54, 0x58, 0x63, 0x6e, 0x74, 0x61,
  0x37, 0x38, 0x28, 0x30, 0x3d, 0x3e, 0x20, 0x21, 0x22, 0x71, 0x73, 0x75, 0x67, 0x66, 0x64,
  0xe2, 0x82, 0xac, 0xf0, 0x9f, 0x98, 0x80, 0xc3, 0xa9, 0xff, 0x00, 0x7e, 0x9b, 0x90, 0x9c]

/-- Escape sequences whole, so the stream reaches deep states (alt screen, scroll regions,
insert and delete, saved cursors, wide characters). -/
private def vtToks : Array String := #["\x1b[", "\x1b]0;", "\x1b]8;;", "\x07", "\x1b\\",
  "\x1b[?1049h", "\x1b[?1049l", "\x1b[2;5r", "\x1b[r", "\x1b[4h", "\x1b[4l", "\x1b7", "\x1b8",
  "\x1b[s", "\x1b[u", "\x1b[2J", "\x1b[3J", "\x1b[K", "\x1b[3L", "\x1b[2M", "\x1b[4P", "\x1b[3@",
  "\x1b[5S", "\x1b[2T", "\x1b[3X", "\x1b[99;99H", "\x1b[0;0H", "\x1b[38;5;196m", "\x1b[48;2;1;2;3m",
  "\x1b[1;4;7m", "\x1b[0m", "\x1b(0", "\x1b(B", "\x1b[?7l", "\x1b[?7h", "\x1b[?6h", "\x1bD",
  "\x1bM", "\x1bE", "\x1bc", "\x1b[6n", "\x1b[c", "\x1b[?25l", "\x1b[3 q", "\x1b[10b", "\x1b#8",
  "a", "b", "é", "中", "😀", "́", "\r\n", "\n", "\t", "\x08", "     ", "xxxxxxxxxxxx"]

/-- A stream: raw bytes or whole sequences, behind five parameter bytes. -/
private def vtGen : Gen ByteArray :=
  Gen.withParams 5 do
    if (← Gen.below 2) == 0 then Gen.bytesOver vtBytes 300 else Gen.tokens vtToks 80

/-- `b` cut into reads: lengths from 1 to `maxRead`, from `seed` on. -/
private def reads (b : ByteArray) (seed maxRead : Nat) : Array ByteArray := Id.run do
  let mut out := #[]
  let mut i := 0
  let mut k := seed
  while i < b.size do
    let n := 1 + k % max maxRead 1
    out := out.push (b.extract i (i + n))
    i := i + n
    k := k * 7 + 3
  return out

/-- What two emulators must agree on besides the grid: the cursor, the title, the alt screen, the
scrollback's length and the replies owed. -/
private def vtView (v : Vt.VtScreen) : String :=
  s!"{repr (v.cur, v.title, v.modes.altScreen, v.scrollback.size, v.pendingReplies.toList)}"

/-- Whole versus chunked: the same screen. -/
private def vtChunks : Target := .pure "vt-chunks"
  "the terminal emulator: a stream fed whole or in reads of any size gives the same screen"
  vtGen fun b => Reader.run b do
    let cols := 1 + (← Reader.below 30)
    let rows := 1 + (← Reader.below 8)
    let seed ← Reader.byte
    let maxRead := 1 + (← Reader.below 8)
    let _ ← Reader.byte
    let s ← Reader.rest
    let whole := (Vt.VtScreen.new cols rows).feed s
    let parts := (reads s seed maxRead).foldl (fun v c => v.feed c) (Vt.VtScreen.new cols rows)
    return firstFail [
      fun _ => expect (whole.grid == parts.grid) fun _ => s!"grids differ ({cols}×{rows})",
      fun _ => expect (vtView whole == vtView parts) fun _ =>
        s!"whole {vtView whole} vs chunked {vtView parts}"]

/-- The first way `v` is out of shape, if any. -/
private def badShape (v : Vt.VtScreen) : Option String :=
  firstFail [
    fun _ => expect (v.grid.size == v.rows) fun _ => s!"{v.grid.size} rows, not {v.rows}",
    fun _ => expect (v.grid.all (·.size == v.cols)) fun _ =>
      s!"row widths {v.grid.map (·.size)}, not {v.cols}",
    fun _ => expect (v.cur.row < v.rows && v.cur.col < v.cols) fun _ =>
      s!"cursor {v.cur.row},{v.cur.col} outside {v.cols}×{v.rows}",
    fun _ => expect (v.scrollTop ≤ v.scrollBottom && v.scrollBottom < v.rows) fun _ =>
      s!"scroll region {v.scrollTop}-{v.scrollBottom} of {v.rows}",
    fun _ => expect (v.tabStops.size == v.cols) fun _ => s!"{v.tabStops.size} tab stops"]

/-- The grid's shape and the cursor after a stream, a resize and more of the stream. -/
private def vtShape : Target := .pure "vt-shape"
  "the terminal emulator: rows × cols cells and the cursor inside, across resizes"
  vtGen fun b => Reader.run b do
    let cols := 1 + (← Reader.below 30)
    let rows := 1 + (← Reader.below 8)
    let cols2 := 1 + (← Reader.below 30)
    let rows2 := 1 + (← Reader.below 8)
    let at_ ← Reader.byte
    let s ← Reader.rest
    let cut := at_ * s.size / 256
    let v := (Vt.VtScreen.new cols rows).feed (s.extract 0 cut)
    match badShape v with
    | some m => return some s!"before the resize: {m}"
    | none =>
      let v := v.resize cols2 rows2
      match badShape v with
      | some m => return some s!"after resizing {cols}×{rows} to {cols2}×{rows2}: {m}"
      | none =>
        let v := v.feed (s.extract cut s.size)
        return (badShape v).map (s!"after the resize and more output: " ++ ·)

/-- Keyboard and paste input: CSI and SS3 keys, modifiers, mouse reports, bracketed pastes,
UTF-8, a lone ESC. -/
private def inputToks : Array String := #["\x1b", "\x1b[", "\x1bO", "[", "O", ";", "1", "2", "5",
  "9", "~", "A", "B", "C", "D", "H", "F", "P", "Q", "R", "S", "u", "<", "M", "m", "\x7f", "\t",
  "\r",
  " ", "a", "é", "😀", "\x1b[200~", "\x1b[201~", "\x1b[1;5C", "\x1b[3~", "\x1b[<0;10;5M",
  "\x1b[<64;3;4M", "\x1b[M !!", "\x1b[13;2u", "\x1b[I", "\x1b[O", "\x00", "\x1a", "\x1b\x1b"]

/-- Decoded whole versus fed in reads, then a timeout (an empty read). -/
private def inputChunks : Target := .pure "input-chunks"
  "the input decoder: the same events whole or in reads of any size, then a timeout"
  (Gen.withParams 2 (Gen.tokens inputToks 40)) fun b => Reader.run b do
    let seed ← Reader.byte
    let maxRead := 1 + (← Reader.below 8)
    let s ← Reader.rest
    let whole := (Input.decodeAllEv true s.toList).1
    let (d, evs) := (reads s seed maxRead).foldl (init := (({} : Input.Decoder), #[]))
      fun (d, acc) c => let (d, es) := d.feedEvents c; (d, acc ++ es)
    let (_, last) := d.feedEvents .empty
    let parts := evs ++ last
    return expect (whole == parts) fun _ => s!"whole {repr whole} vs chunked {repr parts}"

/-- This module's targets. -/
def targets : List Target := [vtChunks, vtShape, inputChunks]

end LeanTests.Fuzz.Term
