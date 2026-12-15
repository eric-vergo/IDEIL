/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Vt
import Ideil.Term.Input
import LeanTests.Fuzz.Harness
import LeanTests.Support.PasteOracle

/-!
# Fuzz targets: the terminal

The integrated terminal's emulator reads whatever a program in it prints, and the terminal UI's
input decoder reads the keyboard and pastes; both get their bytes in reads of any size.

* `vt-chunks`: feeding the emulator a byte stream whole or in reads of any size gives the same
  grid, cursor and title.
* `vt-shape`: after any stream and any resize the grid has `rows` rows of `cols` cells, the
  cursor is inside it, and the scrollback holds no more rows than its bound.
* `input-chunks`: the input decoder gives the same events for a stream decoded whole or fed in
  reads of any size (then a timeout).
* `color-reply`: the strict parser of the terminal's colour answers takes only the standard forms
  (an entry 10, 11 or 4;0..15, `rgb:`, three channels of 1 to 4 hex digits), gives a known
  palette word for a valid entry, and every prefix of an answer may still become one.
* `input-answers`: typed text around a terminal's colour answer, in reads of any size with read
  timeouts between, arrives as typed and the answer never does (only an Esc key when a read ends
  right after the answer's `ESC`), and the colour is stored; and typed text around any byte string
  wrapped in a string control sequence (OSC, DCS, SOS, PM, APC; ended by BEL, ST, CAN or SUB), in
  reads of any size with short silences between, arrives as typed and nothing of the sequence
  does.
* `paste-controls`: any text pasted into the terminal panel (markers whole and in pieces, `ESC`,
  every C0 control, DEL, every C1 control) gives bytes with one end marker, the last bytes, and
  no `ESC` and no C1 control of the text, in either mode (`LeanTests.Support.PasteOracle`).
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
    fun _ => expect (v.tabStops.size == v.cols) fun _ => s!"{v.tabStops.size} tab stops",
    fun _ => expect (v.scrollback.size ≤ v.scrollbackCap && v.maxScroll ≤ v.scrollbackCap &&
        v.sbRows.size == v.scrollback.size) fun _ =>
      s!"{v.scrollback.size} scrollback rows, more than the {v.scrollbackCap} kept"]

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
    -- a scrollback of 0 to 3 rows, so that streams fill it and it wraps round
    let v := (Vt.VtScreen.new cols rows ((cols + rows) % 4)).feed (s.extract 0 cut)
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

/-- Bytes of colour answers and their near misses. -/
private def replyToks : Array String := #["10;", "11;", "4;", "12;", "1", "15;", "16;", "0;",
  "rgb:",
  "rgba:", "RGB:", "#", "/", ";", "?", "0", "7", "9", "a", "f", "F", "g", "ff", "ffff", "fffff",
  "d0d0", " ", "\x07", "\x1b"]

/-- A reference reading of a colour answer by string splitting: the entry and the word, or
`none`. -/
private def refReply (s : String) : Option (Nat × UInt32) := do
  let parts := s.splitOn ";"
  let (i, rgb) ← match parts with
    | ["10", r] => some (0, r)
    | ["11", r] => some (1, r)
    | ["4", n, r] =>
      if (List.range 16).any (toString · == n) then some (2 + n.toNat!, r) else none
    | _ => none
  if !rgb.startsWith "rgb:" then none
  let chans := (rgb.drop 4).toString.splitOn "/"
  if chans.length != 3 then none
  let vals ← chans.mapM fun c => do
    if c.length < 1 || c.length > 4 || !c.all Char.isHexDigit then none
    let v := c.foldl (fun v ch => v * 16 + (if ch.isDigit then ch.toNat - 48
      else (ch.toLower.toNat - 87))) 0
    let m := 16 ^ c.length - 1
    some ((v * 255 + m / 2) / m).toUInt32
  match vals with
  | [r, g, b] => some (i, (r <<< 24) ||| (g <<< 16) ||| (b <<< 8) ||| 0xFF)
  | _ => none

/-- Answers built from parts, many of them valid, and raw token soup. -/
private def replyGen : Gen ByteArray := do
  if (← Gen.below 2) == 0 then Gen.tokens replyToks 14 else
  let head ← Gen.pick #["10;", "11;", "4;0;", "4;15;", "4;9;", "4;10;", "4;16;", "4;01;", "12;",
    "1;", "4;", "10"]
  let lit ← Gen.pick #["rgb:", "rgb:", "rgb:", "rgba:", "RGB:", "rgb", ""]
  let chan : Gen String :=
    Gen.pick #["0", "7f", "fff", "ffff", "FfFf", "a5", "fffff", "", "g", "d0d0"]
  let sep : Gen String := Gen.pick #["/", "/", "/", "/", ";", ""]
  let tail ← Gen.pick #["", "", "", "/", " ", "/0"]
  return s!"{head}{lit}{← chan}{← sep}{← chan}{← sep}{← chan}{tail}".toUTF8

/-- The parser against the reference reading; every prefix of an answer is kept. -/
private def colorReply : Target := .pure "color-reply"
  "the terminal's colour answers: the strict parser agrees with a reference reading"
  replyGen fun b =>
    let bs := b.toList
    let s := text b
    let want := if bs.length ≤ ColorQuery.maxBody then refReply s else none
    match ColorQuery.reply bs, want with
    | .color i w, some (i', w') =>
      firstFail [
        fun _ => expect (i == i' && w == w') fun _ => s!"entry {i} word {w}, reference {i'} {w'}",
        fun _ => expect ((List.range bs.length).all fun k => ColorQuery.isPrefix (bs.take k))
          fun _ => "a prefix of an answer is not kept"]
    | .dropped, none => none
    | r, w => some s!"parser {repr r}, reference {w}"

/-- Printable text a user types, `[` and `]` and digits included. -/
private def typedBytes : Array UInt8 :=
  (" abcxyz019[];:/?rgb".toList.map (·.toNat.toUInt8)).toArray

/-- A valid colour answer from parameter bytes: its entry, channel widths and values, terminator;
with its body's palette word and entry. -/
private def answerOf (r : Reader) : (List UInt8 × Nat × UInt32) × Reader := Id.run do
  let ((e, ds, vs, bel), r) := (do
    let e ← Reader.below 18
    let d1 ← Reader.below 4
    let d2 ← Reader.below 4
    let d3 ← Reader.below 4
    let v1 ← Reader.byte
    let v2 ← Reader.byte
    let v3 ← Reader.byte
    let bel ← Reader.below 2
    return (e, #[d1 + 1, d2 + 1, d3 + 1], #[v1, v2, v3], bel == 1) : StateM Reader _).run r
  let hexOf (d v : Nat) : String :=
    let full := v * (16 ^ d - 1) / 255
    let h := String.ofList (Nat.toDigits 16 full)
    String.ofList (List.replicate (d - min d h.length) '0') ++ h
  let head := if e == 0 then "10" else if e == 1 then "11" else s!"4;{e - 2}"
  let chans := (List.range 3).map fun k => hexOf ds[k]! vs[k]!
  let body := s!"{head};rgb:{"/".intercalate chans}"
  let w := match ColorQuery.reply body.toUTF8.toList with
    | .color _ w => w
    | _ => 0
  let bytes := "\x1b]".toUTF8.toList ++ body.toUTF8.toList ++
    (if bel then [0x07] else "\x1b\\".toUTF8.toList)
  return ((bytes, e, w), r)

/-- A string control sequence (OSC, DCS, SOS, PM, APC by `kind`) whose body is `body` without
its terminators (BEL, CAN, SUB, and every `\\`, so no `ESC \\` either), ended by the terminator
`term` picks (BEL, ST, CAN, SUB). -/
private def wrapString (body : ByteArray) (kind term : Nat) : ByteArray :=
  let intro : UInt8 := #[0x5d, 0x50, 0x58, 0x5e, 0x5f][kind % 5]!
  let b := body.data.filter fun x => !(x == 0x07 || x == 0x18 || x == 0x1a || x == 0x5c)
  let t : Array UInt8 := #[#[0x07], #[0x1b, 0x5c], #[0x18], #[0x1a]][term % 4]!
  ⟨#[0x1b, intro] ++ b ++ t⟩

/-- Every event of `rs` fed to a decoder with a short silence (60 ms, `Decoder.timeout`) after
each read, except a read that ends right after the sequence's `ESC` or its introducer (at offset
`at_` in the input; there a lone `ESC` is the Esc key and an introducer its Alt chord). -/
private def feedPaused (rs : Array ByteArray) (at_ : Nat) : Array InputEvent := Id.run do
  let mut d : Input.Decoder := {}
  let mut evs := #[]
  let mut pos := 0
  for c in rs do
    let (d', es) := d.feedEvents c
    d := d'
    evs := evs ++ es
    pos := pos + c.size
    if pos != at_ + 1 && pos != at_ + 2 then
      let (d', es) := d.timeout 60
      d := d'
      evs := evs ++ es
  let (_, es) := d.timeout Input.stringQuietMs
  return evs ++ es

/-- Typed text, an answer and more text, in reads with a timeout after each; and the same typed
text around a string control sequence wrapping arbitrary bytes, in reads with short silences
between: nothing of the sequence is ever a key. -/
private def inputAnswers : Target := .pure "input-answers"
  "the input decoder: a colour answer around typed text, in any reads, is never typed"
  (Gen.withParams 12 (Gen.bytesOver typedBytes 30)) fun b => Reader.run b do
    let r ← get
    let ((ans, e, w), r) := answerOf r
    set r
    let seed ← Reader.byte
    let maxRead := 1 + (← Reader.below 12)
    let cut ← Reader.byte
    let _ ← Reader.byte
    -- any byte stands for one of the typed characters (a shrunk input may hold any byte)
    let raw ← Reader.rest
    let typed : ByteArray := ⟨raw.data.map fun x => typedBytes[x.toNat % typedBytes.size]!⟩
    let at_ := cut * typed.size / 256
    let input := typed.extract 0 at_ ++ ⟨ans.toArray⟩ ++ typed.extract at_ typed.size
    let rs := reads input seed maxRead
    -- the documented exception: the answer's `ESC` read last, a timeout, then a one-byte read
    let mut pos := 0
    let mut escAlone := false
    for c in rs do
      if pos + c.size == at_ + 1 then
        escAlone := (rs.toList.dropWhile (· != c)).drop 1 |>.head?.any (·.size == 1)
      pos := pos + c.size
    if escAlone then return none
    let (d, evs) := rs.foldl (init := (({ accept := true, hold := true } : Input.Decoder), #[]))
      fun (d, acc) c =>
        let (d, es) := d.feedEvents c
        let (d, es2) := d.feedEvents .empty
        (d, acc ++ es ++ es2)
    let chars := String.ofList (evs.toList.filterMap fun ev => match ev with
      | .key (.char c) _ => some c
      | _ => none)
    let others := evs.filter fun ev => match ev with
      | .key (.char _) _ => false
      | ev => ev != .key .esc
    -- the same typed text around a string control sequence wrapping escape-heavy bytes
    let wrapped := wrapString ⟨raw.data.map fun x => vtBytes[x.toNat % vtBytes.size]!⟩ seed cut
    let input2 := typed.extract 0 at_ ++ wrapped ++ typed.extract at_ typed.size
    let evs2 := feedPaused (reads input2 (seed + 1) maxRead) at_
    let chars2 := String.ofList (evs2.toList.filterMap fun ev => match ev with
      | .key (.char c) m => if m == {} then some c else none
      | _ => none)
    return firstFail [
      fun _ => expect (chars == text typed) fun _ =>
        s!"typed {repr (text typed)}, got {repr chars}",
      fun _ => expect others.isEmpty fun _ => s!"other events {repr others}",
      fun _ => expect (d.colors.words[e]! == w && w != 0) fun _ =>
        s!"entry {e}: stored {d.colors.words[e]!}, answer {w}",
      fun _ => expect (chars2 == text typed && evs2.size == typed.size) fun _ =>
        s!"string sequence: typed {repr (text typed)}, got {repr evs2}"]

/-- Pasted text: the markers whole and in pieces, `CSI` as a C1 control, line ends, other text,
and each C0 control, DEL and each C1 control on its own. -/
private def pasteToks : Array String :=
  #["\x1b[200~", "\x1b[201~", "\x1b[2", "01~", "00~", "\x1b[", "[", "2", "0", "1", "~",
    "\u009b", "\u009b201~", "\r\n", "a", "é", "😀", "␛", " "] ++
  ((List.range 0x20 ++ [0x7f] ++ (List.range 0x20).map (· + 0x80)).map
    fun n => String.singleton (Char.ofNat n)).toArray

/-- The bytes the terminal sends for any pasted text, against the paste's oracle. -/
private def pasteControls : Target := .pure "paste-controls"
  "the terminal's paste: one end marker, the last bytes; no ESC and no C1 control of the text"
  (do
    let b ← Gen.tokens pasteToks 60
    if (← Gen.below 4) == 0 then Gen.mutate b else pure b)
  fun b => LeanTests.Support.PasteOracle.fault? (text b)

/-- This module's targets. -/
def targets : List Target := [vtChunks, vtShape, inputChunks, colorReply, inputAnswers,
  pasteControls]

end LeanTests.Fuzz.Term
