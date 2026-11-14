/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.ColorQuery

/-!
# Input decoding

Pure decoder from terminal input bytes to `InputEvent`s. The IO side feeds it
chunks; an incomplete trailing sequence is kept in `pending` and flushed
(as a bare `Esc` etc.) when a read times out with no new bytes (`Decoder.timeout`; a bracketed
paste stays open across short silences, until its end marker).

`InputEvent` carries keys with modifiers (xterm `CSI 1;<m>X` parameters, `CSI Z`,
`ESC <char>` = Alt), SGR 1006 mouse reports and focus reports (DECSET 1004): what a
terminal can say. The shells' own `Event` (`Ideil.UI.Event`) adds resize, window
close, clock tick and async answers; `Event.ofInput` embeds an input event in it.
The key-only API (`decodeOne`, `decodeAll`, `Decoder.feed`, `decodeString`) is kept
through `InputEvent.toKey?`.

The decoder also recognises what the terminal says back to IDEiL's own queries
(`Ideil.Term.ColorQuery`): a colour answer (an OSC string, `ESC ]` and a digit, of at most
`ColorQuery.maxBody` bytes up to BEL or ST) and a device attributes answer (`CSI ? … c`,
`CSI > … c`). Neither ever becomes an event: a colour answer is stored in the decoder while the
query window is open (`Decoder.accept`), everything else is dropped. An unterminated OSC string
that may still become a colour answer is kept across a read timeout instead of being flushed as
keys, so an answer split across reads never arrives as typed text; with `Decoder.hold` (the
attributes answer is outstanding) a bare `ESC ]` is kept too.

**String control sequences are never keys.** Every string control sequence (OSC `ESC ]`, DCS
`ESC P`, APC `ESC _`, PM `ESC ^`, SOS `ESC X`) is swallowed whole, whatever its first byte and its
length, up to its terminator: BEL, ST (`ESC \`), CAN or SUB. Inside one, every other byte
(controls, `ESC` followed by anything but `\`, bytes above `0x7f`) belongs to it. Its bytes are
discarded as they arrive (`Decoder.str?` keeps one flag, not the bytes), so an endless one costs
no memory, and it stays open across reads and across read timeouts until `stringQuietMs` of
stdin silence, after which it is dropped and decoding starts afresh: the same rule as an
unfinished bracketed paste. The one ambiguity left is a read timeout right after an introducer
with nothing after it: `ESC ]`, `ESC P`, `ESC _`, `ESC ^` and `ESC X` alone are then the Alt
chords they also are (`ESC ]` is kept while an answer is outstanding, as above).
-/

namespace Ideil.Term

open ColorQuery (Reply)

/-- A decoded key, without its modifiers (see `Mods`). -/
inductive Key where
  /-- A printable character. -/
  | char (c : Char)
  /-- Enter. -/
  | enter
  /-- Tab. -/
  | tab
  /-- Backspace. -/
  | backspace
  /-- Delete (forward delete). -/
  | delete
  /-- Cursor up. -/
  | up
  /-- Cursor down. -/
  | down
  /-- Cursor left. -/
  | left
  /-- Cursor right. -/
  | right
  /-- Home. -/
  | home
  /-- End. -/
  | endKey
  /-- Page up. -/
  | pageUp
  /-- Page down. -/
  | pageDown
  /-- Ctrl+Home (also what a Home with the Ctrl modifier folds into, see
  `InputEvent.toKey?`). -/
  | ctrlHome
  /-- Ctrl+End (also what an End with the Ctrl modifier folds into). -/
  | ctrlEnd
  /-- Insert (`CSI 2~`). -/
  | insert
  /-- Function key `F<n>`. -/
  | fn (n : Nat)
  /-- Ctrl + lowercase letter (`'a'`..`'z'`), except Tab/Enter/Backspace (0x08) which have
  their own keys; also `' '` (Ctrl-Space, 0x00), `']'` (0x1d), `'/'` (0x1f), `'\\'` (0x1c) and
  `'^'` (0x1e). -/
  | ctrl (c : Char)
  /-- Escape. -/
  | esc
  /-- A bracketed paste: the pasted text. -/
  | paste (text : String)
  /-- A sequence that decodes to no key. -/
  | unknown
deriving Repr, BEq, Inhabited

/-- The modifier keys held with a key or a mouse event. -/
structure Mods where
  /-- Shift was held. -/
  shift : Bool := false
  /-- Alt (Option) was held. -/
  alt   : Bool := false
  /-- Ctrl was held. -/
  ctrl  : Bool := false
  /-- GUI only: the Cmd key was held; `ctrl` is set for both so the key map is unchanged (the
  terminal panel passes Cmd chords through). -/
  cmd   : Bool := false
deriving Repr, BEq, Inhabited

/-- The mouse button of a press, release or drag. -/
inductive MouseButton
  /-- The left button. -/
  | left
  /-- The middle button. -/
  | middle
  /-- The right button. -/
  | right
  /-- No button: wheel events. -/
  | none
deriving Repr, BEq, Inhabited

/-- What a mouse event is. -/
inductive MouseKind
  /-- A button went down. -/
  | press
  /-- A button went up. -/
  | release
  /-- The pointer moved with a button held. -/
  | drag
  /-- One wheel step up. -/
  | wheelUp
  /-- One wheel step down. -/
  | wheelDown
  /-- The horizontal wheel, left (GUI: GLFW's x-offset; terminal: SGR button 66). -/
  | wheelLeft
  /-- The horizontal wheel, right (terminal: SGR button 67). -/
  | wheelRight
deriving Repr, BEq, Inhabited

/-- A mouse event on the cell grid (plus, in the GUI, the pointer in window points). -/
structure Mouse where
  /-- What happened. -/
  kind : MouseKind
  /-- The button involved; `MouseButton.none` for the wheel. -/
  button : MouseButton := .none
  /-- 0-based screen column. -/
  col : Nat
  /-- 0-based screen row. -/
  row : Nat
  /-- The modifier keys held. -/
  mods : Mods := {}
  /-- 1 = single, 2 = double, 3 = triple; filled in by the shell from timestamps, not the
  decoder. -/
  clicks : Nat := 1
  /-- (GUI) The pointer in window points, for the pixel chrome's hit tests; `none` from the
  terminal and from scripted cell events (those keep the cell rules). -/
  pt : Option (Nat × Nat) := none
  /-- (GUI scripts) A named chrome target (`Ideil.UI.PxTargets`); the GUI shell sends the event at
  that target's centre (`pt`, and the cell it stands for). Empty: none. -/
  target : String := ""
  /-- (GUI) A wheel event's size in hundredths of a wheel step as the OS delivered it (a
  trackpad's precise deltas, momentum included); 0: unknown (one step). -/
  amount : Nat := 0
  /-- (GUI) A wheel event's other axis, in hundredths of a step: the same OS event also moved the
  axis it does not scroll (only the larger one does); the wheel classifier reads it. 0: none. -/
  cross : Nat := 0
  /-- (GUI) Where the pointer is inside its cell, in hundredths of the cell's width (0 from the
  terminal and scripted cells): a text press rounds to the nearest glyph boundary. -/
  frac : Nat := 0
  /-- (GUI) The point is on a row a list shows in part under its last whole row (scrolled by part of
  a row, or its pane taller than its whole rows): `row` is the last whole row's cell, and the event
  stands for the row this many after it (1 or 2; the hit map's `nextRow`; 0 from the terminal and
  scripted cells). -/
  nextRow : Nat := 0
  /-- (GUI) A wheel event that smooth scrolling posts for an eased notch (`Ideil.UI.RunSmooth`):
  its distance in whole points, taken as it is (no classifier, no Option); 0: an event of the
  OS or a script. -/
  easedPt : Nat := 0
deriving Repr, BEq, Inhabited

/-- What the terminal's input decoder produces: a key with its modifiers, a mouse report or a
focus report. The shells' `Event` (`Ideil.UI.Event`) has a constructor of the same name and
arguments for each. -/
inductive InputEvent where
  /-- A key with its modifiers. -/
  | key (k : Key) (mods : Mods := {})
  /-- An SGR 1006 mouse report. -/
  | mouse (m : Mouse)
  /-- DECSET 1004 focus report: `CSI I` / `CSI O` (GUI: never). -/
  | focus (gained : Bool)
deriving Repr, BEq, Inhabited

/-- The key-only view of an input event: modifiers are dropped, except that Ctrl+Home/End
fold into the legacy `ctrlHome`/`ctrlEnd` keys. Mouse and focus reports give `none`. -/
def InputEvent.toKey? : InputEvent → Option Key
  | .key .home m => some (if m.ctrl then .ctrlHome else .home)
  | .key .endKey m => some (if m.ctrl then .ctrlEnd else .endKey)
  | .key k _ => some k
  | _ => none

namespace Input

/-- Decode bytes as UTF-8, replacing invalid input byte-wise. -/
def utf8Lossy (bs : List UInt8) : String :=
  match String.fromUTF8? (ByteArray.mk bs.toArray) with
  | some s => s
  | none => String.ofList (bs.map fun b => if b < 0x80 then Char.ofNat b.toNat else '�')

/-- Outcome of decoding one key (legacy API). -/
inductive Step where
  /-- A key was decoded; `rest` is what follows it. -/
  | key (k : Key) (rest : List UInt8)
  /-- The input ends inside a sequence; more bytes are needed. -/
  | incomplete

/-- Outcome of decoding one event from the front of the input. `skip` consumed
bytes that mean nothing (e.g. a malformed mouse report). -/
inductive StepEv where
  /-- An event was decoded; `rest` is what follows it. -/
  | ev (e : InputEvent) (rest : List UInt8)
  /-- Bytes that mean nothing were consumed; `rest` is what follows. -/
  | skip (rest : List UInt8)
  /-- The terminal's answer to a query was consumed; `rest` is what follows. -/
  | reply (r : Reply) (rest : List UInt8)
  /-- The input ends inside a sequence; more bytes are needed. -/
  | incomplete
  /-- The input ends inside a string control sequence: every byte of it was consumed and
  discarded; `esc` when its last byte was an `ESC` (the first half of ST). -/
  | str (esc : Bool)

private def isParam (b : UInt8) : Bool := b ≥ 0x20 && b ≤ 0x3f
private def isFinal (b : UInt8) : Bool := b ≥ 0x40 && b ≤ 0x7e

/-- Split a CSI body into (parameter bytes, final byte, rest). -/
private def splitCsi : List UInt8 → List UInt8 → Option (List UInt8 × UInt8 × List UInt8)
  | acc, b :: rest =>
    if isFinal b then some (acc.reverse, b, rest)
    else if isParam b then splitCsi (b :: acc) rest
    else some (acc.reverse, b, rest)  -- malformed: treat b as final
  | _, [] => none

/-- Find `ESC [ 2 0 1 ~`; returns (content, rest after the marker). -/
private def findPasteEnd : List UInt8 → List UInt8 → Option (List UInt8 × List UInt8)
  | acc, 0x1b :: 0x5b :: 0x32 :: 0x30 :: 0x31 :: 0x7e :: rest => some (acc.reverse, rest)
  | acc, b :: rest => findPasteEnd (b :: acc) rest
  | _, [] => none

/-- xterm modifier parameter `m` (1 + bitmask: 1 shift, 2 alt, 4 ctrl). -/
def modsOfParam (m : Nat) : Mods :=
  let b := m - 1
  { shift := b % 2 == 1, alt := (b / 2) % 2 == 1, ctrl := (b / 4) % 2 == 1 }

/-- SGR 1006 mouse report `CSI < b ; x ; y (M|m)`. -/
def sgrMouse (params : String) (final : Char) : Option Mouse :=
  match (String.ofList (params.toList.drop 1)).splitOn ";" |>.map String.toNat? with
  | [some b, some x, some y] =>
    let mods : Mods := { shift := b &&& 4 != 0, alt := b &&& 8 != 0, ctrl := b &&& 16 != 0 }
    let button : MouseButton := match b &&& 3 with
      | 0 => .left | 1 => .middle | 2 => .right | _ => .none
    let kind : MouseKind :=
      if b &&& 64 != 0 then
        -- buttons 64 / 65 are the vertical wheel, 66 / 67 the horizontal one
        (match b &&& 3 with
          | 0 => .wheelUp | 1 => .wheelDown | 2 => .wheelLeft | _ => .wheelRight)
      else if final == 'm' then .release
      else if b &&& 32 != 0 then .drag
      else .press
    let button := if b &&& 64 != 0 then .none else button
    some { kind, button, col := x - 1, row := y - 1, mods }
  | _ => none

private def csiEvent (params : String) (final : Char) : Option InputEvent :=
  if params.startsWith "<" then
    if final == 'M' || final == 'm' then (sgrMouse params final).map .mouse else none
  else
  let ps := params.splitOn ";"
  let p0 := (ps.headD "").toNat?.getD 1
  let mods := modsOfParam ((ps.getD 1 "").toNat?.getD 1)
  let k (key : Key) := some (InputEvent.key key mods)
  let ks (key : Key) := some (InputEvent.key key { mods with shift := true })
  match final with
  | 'A' => k .up | 'B' => k .down | 'C' => k .right | 'D' => k .left
  | 'H' => k .home | 'F' => k .endKey
  | 'P' => k (.fn 1) | 'Q' => k (.fn 2) | 'R' => k (.fn 3) | 'S' => k (.fn 4)
  | 'Z' => some (.key .tab { mods with shift := true })
  | 'I' => if params.isEmpty then some (.focus true) else none
  | 'O' => if params.isEmpty then some (.focus false) else none
  | '~' =>
    match p0 with
    | 1 | 7 => k .home
    | 2 => k .insert
    | 4 | 8 => k .endKey
    | 3 => k .delete
    | 5 => k .pageUp
    | 6 => k .pageDown
    | 11 => k (.fn 1) | 12 => k (.fn 2) | 13 => k (.fn 3) | 14 => k (.fn 4) | 15 => k (.fn 5)
    | 17 => k (.fn 6) | 18 => k (.fn 7) | 19 => k (.fn 8) | 20 => k (.fn 9) | 21 => k (.fn 10)
    | 23 => k (.fn 11) | 24 => k (.fn 12)
    -- VT220 F13..F20 numbering, which Terminal.app's default profile sends for Shift-F5..F12
    -- (measured: 25 26 28 29 31 32 33 34; its Shift-F1..F4 send nothing)
    | 25 => ks (.fn 5) | 26 => ks (.fn 6) | 28 => ks (.fn 7) | 29 => ks (.fn 8)
    | 31 => ks (.fn 9) | 32 => ks (.fn 10) | 33 => ks (.fn 11) | 34 => ks (.fn 12)
    | _ => some (.key .unknown)
  | _ => some (.key .unknown)

private def ss3Key (b : UInt8) : Key :=
  match Char.ofNat b.toNat with
  | 'A' => .up | 'B' => .down | 'C' => .right | 'D' => .left
  | 'H' => .home | 'F' => .endKey
  | 'P' => .fn 1 | 'Q' => .fn 2 | 'R' => .fn 3 | 'S' => .fn 4
  | 'M' => .enter
  | _ => .unknown

/-- Length of a UTF-8 sequence from its lead byte (1 for invalid leads). -/
private def utf8Len (b : UInt8) : Nat :=
  if b < 0x80 then 1 else if b &&& 0xe0 == 0xc0 then 2
  else if b &&& 0xf0 == 0xe0 then 3 else if b &&& 0xf8 == 0xf0 then 4 else 1

/-- Whether `b` ends a string control sequence by itself: BEL, CAN or SUB. -/
def endsString (b : UInt8) : Bool := b == 0x07 || b == 0x18 || b == 0x1a

/-- The second byte of a string control sequence's introducer (after `ESC`): `]` (OSC), `P`
(DCS), `X` (SOS), `^` (PM) or `_` (APC). -/
def isStringIntro (b : UInt8) : Bool :=
  b == 0x5d || b == 0x50 || b == 0x58 || b == 0x5e || b == 0x5f

/-- Skip the body of a string control sequence, `bs` being what follows the bytes already
skipped (`esc`: the last of those was an `ESC`): `.inl rest`, the input after its terminator
(BEL, CAN, SUB, or ST, `ESC \`, possibly split across reads), or `.inr esc'` when the input ends
first (`esc'`: it ends with an `ESC`). Nothing is kept. -/
def skipString : Bool → List UInt8 → List UInt8 ⊕ Bool
  | true, 0x5c :: rest => .inl rest
  | _, b :: rest => if endsString b then .inl rest else skipString (b == 0x1b) rest
  | esc, [] => .inr esc

/-- The bytes of an OSC string after `ESC ]`, up to its terminator: BEL or ST (`ESC \`), or the
first byte that cannot be in a colour answer (a control, DEL, a byte above `0x7f`, an `ESC` not
followed by `\`), where the rest of the string is skipped (`skipString`); at most
`ColorQuery.maxBody + 1` bytes are read. `none` when the input ends inside it. Returns (body,
terminated, rest). -/
private def scanOsc : List UInt8 → List UInt8 → Option (List UInt8 × Bool × List UInt8)
  | acc, 0x07 :: rest => some (acc.reverse, true, rest)
  | acc, 0x1b :: 0x5c :: rest => some (acc.reverse, true, rest)
  | _, [0x1b] => none
  | acc, b :: rest =>
    if b < 0x20 || b ≥ 0x7f || acc.length > ColorQuery.maxBody then
      some (acc.reverse, false, b :: rest)
    else scanOsc (b :: acc) rest
  | _, [] => none

/-- Whether a CSI body may still become a device attributes answer: empty, or `?` or `>` then
digits and `;`. -/
private def isAttrsPrefix : List UInt8 → Bool
  | b :: rest => (b == 0x3f || b == 0x3e) && rest.all fun c => (c ≥ 0x30 && c ≤ 0x39) || c == 0x3b
  | [] => true

/-- The rest of a string control sequence whose body (after its introducer) is `body`: dropped up
to its terminator (`skipString`), or `str` when the input ends inside it. -/
private def stringStep (body : List UInt8) : StepEv :=
  match skipString false body with
  | .inl rest => .reply .dropped rest
  | .inr esc => .str esc

/-- Decode an OSC string, `ESC ]` followed by a digit (`body` starts after the `]`). A terminated
colour answer is a `reply`; anything else is dropped whole, up to its terminator (`stringStep`).
When the input ends inside the string it is `incomplete` while it may still become a colour answer
(also with `force`, so a split answer is never flushed as keys), else `str`. -/
private def oscStep (body : List UInt8) : StepEv :=
  match scanOsc [] body with
  | some (b, true, rest) => .reply (ColorQuery.reply b) rest
  | some (_, false, rest) => stringStep rest
  | none =>
    if ColorQuery.isPrefix (body.filter (· != 0x1b)) then .incomplete
    else .str (body.getLast? == some 0x1b)

/-- Decode one event. With `force`, never report `incomplete` (timeout flush), except for an
unfinished OSC string that may still become a colour answer and, with `hold`, a bare `ESC ]`. A
string control sequence gives `str` when the input ends inside it (module doc). -/
def decodeOneEv (force : Bool) (bs : List UInt8) (hold : Bool := false) : StepEv :=
  match bs with
  | [] => .incomplete
  | 0x1b :: rest =>
    match rest with
    | [] => if force then .ev (.key .esc) [] else .incomplete
    -- the terminal's answer to an OSC query (a digit after `ESC ]`); a bare `ESC ]` waits for
    -- the next byte, so that an answer split right after it is still recognised
    | [0x5d] => if force && !hold then .ev (.key (.char ']') { alt := true }) [] else .incomplete
    | 0x5d :: b :: body =>
      if b ≥ 0x30 && b ≤ 0x39 then oscStep (b :: body) else stringStep (b :: body)
    | 0x5b :: body =>
      match splitCsi [] body with
      | none =>
        -- with `hold`, an unfinished attributes answer (`?` or `>`, then digits and `;`)
        if force && !(hold && isAttrsPrefix body) then .ev (.key .esc) rest else .incomplete
      | some (ps, fin, after) =>
        let params := utf8Lossy ps
        if params == "200" && fin == 0x7e then
          match findPasteEnd [] after with
          | some (content, after') => .ev (.key (.paste (utf8Lossy content))) after'
          | none => if force then .ev (.key (.paste (utf8Lossy after))) [] else .incomplete
        -- a device attributes answer to IDEiL's query
        else if fin == 0x63 && (params.startsWith "?" || params.startsWith ">") then
          .reply .attrs after
        else match csiEvent params (Char.ofNat fin.toNat) with
          | some e => .ev e after
          | none => .skip after
    | 0x4f :: b :: after => .ev (.key (ss3Key b)) after
    | [0x4f] => if force then .ev (.key .esc) rest else .incomplete
    -- Alt+printable arrives as ESC + char (the pty harness pauses after a bare Esc)
    -- Alt-Backspace and Alt-Enter
    | 0x7f :: after => .ev (.key .backspace { alt := true }) after
    | 0x0d :: after => .ev (.key .enter { alt := true }) after
    | b :: after =>
      let alt := InputEvent.key (.char (Char.ofNat b.toNat)) { alt := true }
      -- the other string control sequences (DCS, SOS, PM, APC); alone at a timeout, the Alt chord
      if isStringIntro b then
        if !after.isEmpty then stringStep after else if force then .ev alt [] else .incomplete
      else if b ≥ 0x20 && b ≤ 0x7e then .ev alt after
      else .ev (.key .esc) rest
  | b :: rest =>
    if b == 0x0d || b == 0x0a then .ev (.key .enter) rest
    else if b == 0x09 then .ev (.key .tab) rest
    -- 0x08 is what many terminals send for Backspace / Ctrl-Backspace; Ctrl-H is not a key of its
    -- own in the terminal
    else if b == 0x7f || b == 0x08 then .ev (.key .backspace) rest
    -- Ctrl-Space, Ctrl-], Ctrl-/ (also Ctrl-- and Ctrl-_)
    else if b == 0x00 then .ev (.key (.ctrl ' ')) rest
    else if b == 0x1d then .ev (.key (.ctrl ']')) rest
    else if b == 0x1f then .ev (.key (.ctrl '/')) rest
    else if b == 0x1c then .ev (.key (.ctrl '\\')) rest
    else if b == 0x1e then .ev (.key (.ctrl '^')) rest
    else if b ≥ 0x01 && b ≤ 0x1a then .ev (.key (.ctrl (Char.ofNat (b.toNat + 0x60)))) rest
    else if b < 0x20 then .ev (.key .unknown) rest
    else
      let n := utf8Len b
      let all := b :: rest
      if all.length < n then
        if force then .ev (.key .unknown) rest else .incomplete
      else
        match String.fromUTF8? (ByteArray.mk (all.take n).toArray) with
        | some s => .ev (.key (.char (s.toList.headD '�'))) (all.drop n)
        | none => .ev (.key .unknown) rest

/-- Decode as many events as possible; returns the events, the terminal's answers, the undecoded
tail and, when the input ends inside a string control sequence, `some esc` (`StepEv.str`; the
tail is then empty) (`hold`: as for `decodeOneEv`). -/
def decodeAllSt (force : Bool) (bs : List UInt8) (hold : Bool := false) :
    Array InputEvent × Array Reply × List UInt8 × Option Bool := Id.run do
  let mut evs := #[]
  let mut reps := #[]
  let mut cur := bs
  -- every step consumes at least one byte, so `bs.length + 1` steps suffice
  for _ in [0:bs.length + 1] do
    if cur.isEmpty then break
    match decodeOneEv force cur hold with
    | .ev e rest => evs := evs.push e; cur := rest
    | .skip rest => cur := rest
    | .reply r rest => reps := reps.push r; cur := rest
    | .incomplete => break
    | .str esc => return (evs, reps, [], some esc)
  return (evs, reps, cur, none)

/-- Decode as many events as possible; returns the events, the terminal's answers and the
undecoded tail (`hold`: as for `decodeOneEv`); an unterminated string control sequence at the end
is consumed (`decodeAllSt`). -/
def decodeAllRep (force : Bool) (bs : List UInt8) (hold : Bool := false) :
    Array InputEvent × Array Reply × List UInt8 :=
  let (evs, reps, rest, _) := decodeAllSt force bs hold
  (evs, reps, rest)

/-- Decode as many events as possible; returns events and the undecoded tail (the terminal's
answers are consumed and left out). -/
def decodeAllEv (force : Bool) (bs : List UInt8) : Array InputEvent × List UInt8 :=
  let (evs, _, rest) := decodeAllRep force bs
  (evs, rest)

/-- Decode one key (legacy API): events without a key view are reported as `unknown`. -/
def decodeOne (force : Bool) (bs : List UInt8) : Step :=
  match decodeOneEv force bs with
  | .ev e rest => .key (e.toKey?.getD .unknown) rest
  | .skip rest | .reply _ rest => .key .unknown rest
  | .str _ => .key .unknown []
  | .incomplete => .incomplete

/-- Decode as many keys as possible; returns keys and the undecoded tail. -/
def decodeAll (force : Bool) (bs : List UInt8) : Array Key × List UInt8 :=
  let (evs, rest) := decodeAllEv force bs
  (evs.filterMap InputEvent.toKey?, rest)

/-- Decoder state held by the main loop. -/
structure Decoder where
  /-- The undecoded tail: an incomplete trailing sequence, kept until more bytes arrive or a read
  times out. -/
  pending : List UInt8 := []
  /-- Inside a bracketed paste whose end marker has not arrived, the bytes after `ESC [ 2 0 0 ~`
  so far, kept as a `ByteArray` and only the new chunk scanned for the end: re-decoding the whole
  `List` pending on every chunk would make a 2 MB paste quadratic. -/
  paste? : Option ByteArray := none
  /-- Whether colour answers are stored (the query window is open). -/
  accept : Bool := false
  /-- Whether the terminal's attributes answer is outstanding: a bare `ESC ]` is then kept across
  a read timeout (it may be the start of a colour answer). -/
  hold : Bool := false
  /-- Whether a device attributes answer arrived. -/
  answered : Bool := false
  /-- The colours the terminal answered while `accept` was on. -/
  colors : ColorQuery.Store := {}
  /-- With `hold`, the last read timeout flushed a bare `ESC` as the Esc key: if the next read
  starts with `]` or `[`, it may be the rest of an answer split right after its `ESC`. -/
  escFlushed : Bool := false
  /-- `pending` starts with an `ESC` that was already delivered as the Esc key (`escFlushed`): it
  only completes an answer of the terminal, and is dropped when the bytes turn out to be anything
  else. -/
  virtEsc : Bool := false
  /-- Inside a string control sequence whose terminator has not arrived (module doc): `some esc`,
  `esc` when the last byte was an `ESC` (the first half of ST). Its bytes are not kept. -/
  str? : Option Bool := none
deriving Inhabited

/-- The decoder after the terminal's answers `rs`: colour answers stored while `accept` is on, an
attributes answer noted (and `hold` ended); dropped strings change nothing. -/
def Decoder.withReplies (d : Decoder) (rs : Array Reply) : Decoder :=
  rs.foldl (init := d) fun d r =>
    match r with
    | .color i w => if d.accept then { d with colors := d.colors.set i w } else d
    | .attrs => { d with answered := true, hold := false }
    | .dropped => d

private def pasteStart : List UInt8 := [0x1b, 0x5b, 0x32, 0x30, 0x30, 0x7e]
private def pasteEndMark : ByteArray := ⟨#[0x1b, 0x5b, 0x32, 0x30, 0x31, 0x7e]⟩

/-- The first index ≥ `from` where `pasteEndMark` starts in `b`. -/
private def findMark (b : ByteArray) (start : Nat) : Option Nat := Id.run do
  let n := pasteEndMark.size
  if b.size < n then return none
  for i in [start:b.size - n + 1] do
    if b[i]! == 0x1b && (List.range n).all (fun j => b[i + j]! == pasteEndMark[j]!) then
      return some i
  return none

/-- Whether bytes read right after a flushed `ESC` may be the rest of an answer of the terminal:
`]` and a digit, `[` and `?` or `>`, or a lone `]` or `[`. -/
private def startsAnswer : List UInt8 → Bool
  | 0x5d :: b :: _ => b ≥ 0x30 && b ≤ 0x39
  | 0x5b :: b :: _ => b == 0x3f || b == 0x3e
  | [0x5d] | [0x5b] => true
  | _ => false

/-- Feed a chunk read from stdin. An empty chunk means the read timed out,
which flushes any pending partial sequence (e.g. a bare `Esc`); inside a string control sequence it
drops the sequence (`Decoder.timeout` sends it only after `stringQuietMs` of silence). -/
partial def Decoder.feedEvents (d : Decoder) (chunk : ByteArray) : Decoder × Array InputEvent :=
  match d.str? with
  | some esc =>
    if chunk.isEmpty then ({ d with str? := none }, #[]) else
    match skipString esc chunk.toList with
    | .inr esc' => ({ d with str? := some esc' }, #[])
    | .inl rest =>
      let d := { d with str? := none }
      if rest.isEmpty then (d, #[]) else d.feedEvents (ByteArray.mk rest.toArray)
  | none =>
  match d.paste? with
  | some buf =>
    if chunk.isEmpty then
      -- a timeout flushes the paste received so far
      ({ d with paste? := none, pending := [] }, #[.key (.paste (utf8Lossy buf.toList))])
    else
      let start := buf.size - min buf.size (pasteEndMark.size - 1)
      let buf := buf ++ chunk
      match findMark buf start with
      | none => ({ d with paste? := some buf }, #[])
      | some i =>
        let ev : InputEvent := .key (.paste (utf8Lossy (buf.extract 0 i).toList))
        let rest := buf.extract (i + pasteEndMark.size) buf.size
        let (d', es) := { d with paste? := none, pending := [] }.feedEvents rest
        (d', #[ev] ++ es)
  | none =>
  let force := chunk.isEmpty
  let bs := d.pending ++ chunk.toList
  -- the rest of an answer split right after its `ESC`, which a read timeout flushed as Esc: it
  -- is decoded behind a virtual `ESC` that completes an answer only and is dropped otherwise
  let wasVirt := d.virtEsc
  let virt := wasVirt || (!force && d.escFlushed && d.pending.isEmpty && startsAnswer bs)
  let d := { d with escFlushed := false, virtEsc := false, pending := [] }
  let (d, bs, held) := if !virt then (d, bs, false) else
    let vs := if wasVirt then bs else 0x1b :: bs
    match decodeOneEv force vs (d.hold && vs.length > 2) with
    | .reply .dropped _ => (d, vs.drop 1, false)
    | .reply r rest => (d.withReplies #[r], rest, false)
    | .incomplete => ({ d with pending := vs, virtEsc := true }, [], true)
    | .str esc => ({ d with str? := some esc }, [], true)
    | _ => (d, vs.drop 1, false)
  if held || bs.isEmpty then (d, #[]) else
  let (es, rs, rest, str?) := decodeAllSt force bs d.hold
  if str?.isSome then ({ d.withReplies rs with pending := [], str? }, es) else
  if force then
    -- a bare `ESC` flushed as Esc while an answer is outstanding
    let flushedEsc := d.hold && bs.getLast? == some 0x1b && es.back? == some (.key .esc)
    ({ d.withReplies rs with pending := rest, escFlushed := flushedEsc }, es)
  else
    let d := d.withReplies rs
    -- an unfinished paste: switch to the `ByteArray` accumulator
    if rest.take pasteStart.length == pasteStart then
      ({ d with paste? := some (ByteArray.mk (rest.drop pasteStart.length).toArray) }, es)
    else ({ d with pending := rest }, es)

/-- Key-only `feedEvents`. -/
def Decoder.feed (d : Decoder) (chunk : ByteArray) : Decoder × Array Key :=
  let (d, es) := d.feedEvents chunk
  (d, es.filterMap InputEvent.toKey?)

/-- How long stdin may stay silent inside a bracketed paste before the paste received so far is
delivered and the decoder leaves the paste (ms): long enough that a writer that pauses in the
middle of a paste (a terminal or a process starved of the processor) still delivers one paste. -/
def pasteQuietMs : Nat := 5000

/-- How long stdin may stay silent inside a string control sequence (or an unfinished colour
answer) before it is dropped and decoding starts afresh (ms): the paste's rule and number
(`pasteQuietMs`), for the same reason: a terminal or a process starved of the processor may pause
in the middle of a long reply, and the rest must not arrive as typed keys. A broken sender that
never ends a string costs this much silence before typing works again. -/
def stringQuietMs : Nat := pasteQuietMs

/-- Whether `pending` holds an unfinished OSC string that may still become a colour answer (kept
across short silences, `oscStep`). -/
private def Decoder.oscPending (d : Decoder) : Bool :=
  match d.pending with
  | 0x1b :: 0x5d :: b :: _ => b ≥ 0x30 && b ≤ 0x39
  | _ => false

/-- A read timeout after `silentMs` of stdin silence (the main loop's tick): `feedEvents` with an
empty chunk, which flushes a pending bare `Esc` or partial sequence; but a bracketed paste whose end
marker has not arrived stays open until `pasteQuietMs` of silence, and a string control sequence
(or an unfinished colour answer) until `stringQuietMs`, after which it is dropped. Ending a paste
at the first timeout delivered the rest of a paste that paused for a moment as typed keys: slow for
a large paste, and not the pasted text (typed keys expand abbreviations and close brackets). -/
def Decoder.timeout (d : Decoder) (silentMs : Nat) : Decoder × Array InputEvent :=
  if d.paste?.isSome && silentMs < pasteQuietMs then (d, #[])
  else if d.str?.isSome && silentMs < stringQuietMs then (d, #[])
  else if d.oscPending && silentMs ≥ stringQuietMs then
    ({ d with pending := [], virtEsc := false }, #[])
  else d.feedEvents .empty

/-- Convenience for tests: decode a string's UTF-8 bytes completely. -/
def decodeString (s : String) : Array Key :=
  (decodeAll true s.toUTF8.toList).1

/-- Same, as events. -/
def decodeStringEv (s : String) : Array InputEvent :=
  (decodeAllEv true s.toUTF8.toList).1

end Input

end Ideil.Term
