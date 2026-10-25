/-!
# Key decoding

Pure decoder from terminal input bytes to `Key` events. The IO side feeds it
chunks; an incomplete trailing sequence is kept in `pending` and flushed
(as a bare `Esc` etc.) when a read times out with no new bytes.
-/

namespace Ideil.Term

inductive Key where
  | char (c : Char)
  | enter | tab | backspace | delete
  | up | down | left | right
  | home | endKey | pageUp | pageDown
  | ctrlHome | ctrlEnd
  /-- Function key `F<n>`. -/
  | fn (n : Nat)
  /-- Ctrl + lowercase letter (`'a'`..`'z'`), except Tab/Enter which have their own keys. -/
  | ctrl (c : Char)
  | esc
  | paste (text : String)
  | unknown
deriving Repr, BEq, Inhabited

namespace Input

/-- Decode bytes as UTF-8, replacing invalid input byte-wise. -/
def utf8Lossy (bs : List UInt8) : String :=
  match String.fromUTF8? (ByteArray.mk bs.toArray) with
  | some s => s
  | none => String.ofList (bs.map fun b => if b < 0x80 then Char.ofNat b.toNat else '�')

/-- Outcome of decoding one key from the front of the input. -/
inductive Step where
  | key (k : Key) (rest : List UInt8)
  | incomplete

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

private def csiKey (params : String) (final : Char) : Key :=
  let ps := params.splitOn ";"
  let p0 := (ps.headD "").toNat?.getD 1
  let ctrlMod := ps.length ≥ 2 && ps[1]! == "5"
  match final with
  | 'A' => .up | 'B' => .down | 'C' => .right | 'D' => .left
  | 'H' => if ctrlMod then .ctrlHome else .home
  | 'F' => if ctrlMod then .ctrlEnd else .endKey
  | '~' =>
    match p0 with
    | 1 | 7 => if ctrlMod then .ctrlHome else .home
    | 4 | 8 => if ctrlMod then .ctrlEnd else .endKey
    | 3 => .delete
    | 5 => .pageUp
    | 6 => .pageDown
    | 11 => .fn 1 | 12 => .fn 2 | 13 => .fn 3 | 14 => .fn 4 | 15 => .fn 5
    | 17 => .fn 6 | 18 => .fn 7 | 19 => .fn 8 | 20 => .fn 9 | 21 => .fn 10
    | 23 => .fn 11 | 24 => .fn 12
    | _ => .unknown
  | _ => .unknown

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

/-- Decode one key. With `force`, never report `incomplete` (timeout flush). -/
def decodeOne (force : Bool) : List UInt8 → Step
  | [] => .incomplete
  | 0x1b :: rest =>
    match rest with
    | [] => if force then .key .esc [] else .incomplete
    | 0x5b :: body =>
      match splitCsi [] body with
      | none => if force then .key .esc rest else .incomplete
      | some (ps, fin, after) =>
        let params := utf8Lossy ps
        if params == "200" && fin == 0x7e then
          match findPasteEnd [] after with
          | some (content, after') => .key (.paste (utf8Lossy content)) after'
          | none => if force then .key (.paste (utf8Lossy after)) [] else .incomplete
        else .key (csiKey params (Char.ofNat fin.toNat)) after
    | 0x4f :: b :: after => .key (ss3Key b) after
    | [0x4f] => if force then .key .esc rest else .incomplete
    | _ => .key .esc rest  -- Alt+key: report Esc, then the key
  | b :: rest =>
    if b == 0x0d || b == 0x0a then .key .enter rest
    else if b == 0x09 then .key .tab rest
    else if b == 0x7f then .key .backspace rest
    else if b ≥ 0x01 && b ≤ 0x1a then .key (.ctrl (Char.ofNat (b.toNat + 0x60))) rest
    else if b < 0x20 then .key .unknown rest
    else
      let n := utf8Len b
      let all := b :: rest
      if all.length < n then
        if force then .key .unknown rest else .incomplete
      else
        match String.fromUTF8? (ByteArray.mk (all.take n).toArray) with
        | some s => .key (.char (s.toList.headD '�')) (all.drop n)
        | none => .key .unknown rest

/-- Decode as many keys as possible; returns keys and the undecoded tail. -/
def decodeAll (force : Bool) (bs : List UInt8) : Array Key × List UInt8 := Id.run do
  let mut keys := #[]
  let mut cur := bs
  -- every step consumes at least one byte, so `bs.length + 1` steps suffice
  for _ in [0:bs.length + 1] do
    if cur.isEmpty then break
    match decodeOne force cur with
    | .key k rest => keys := keys.push k; cur := rest
    | .incomplete => break
  return (keys, cur)

/-- Decoder state held by the main loop. -/
structure Decoder where
  pending : List UInt8 := []
deriving Inhabited

/-- Feed a chunk read from stdin. An empty chunk means the read timed out,
which flushes any pending partial sequence (e.g. a bare `Esc`). -/
def Decoder.feed (d : Decoder) (chunk : ByteArray) : Decoder × Array Key :=
  if chunk.isEmpty then
    if d.pending.isEmpty then (d, #[])
    else
      let (ks, rest) := decodeAll true d.pending
      ({ pending := rest }, ks)
  else
    let (ks, rest) := decodeAll false (d.pending ++ chunk.toList)
    ({ pending := rest }, ks)

/-- Convenience for tests: decode a string's UTF-8 bytes completely. -/
def decodeString (s : String) : Array Key :=
  (decodeAll true s.toUTF8.toList).1

end Input

end Ideil.Term
