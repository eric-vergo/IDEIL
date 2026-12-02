/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Keys

/-!
# The input method's messages among the key words

The native view (`c/ideil_native_mark.m`) puts two more kinds of words into the queue of the key
and character words (`IdeilGui.Keys`). Each has bit 31, which no key or character word has:

* A composition (macOS marked text): the header `markWord n k` (bit 31, `n` in bits 0..15 and `k`
  in bits 16..28), the `n` code points of the text, then the first code point of the selected part
  and the number of its code points. The view sends it each time that its marked text changes, and
  the empty text when the composition ends. `k` is the number of code points before the caret that
  the composition takes the place of (press-and-hold marks the held letter, a reconversion marks
  committed text): they stay in the document until the commit, so a composition that ends without
  one leaves the text as it was.
* `takenWord` (bits 31 and 30): the input method took the key whose word came last before it (a key
  pressed while text was marked). The key word is removed, so the key does not go to the key map.
  The one exception is Alt-` (the terminal toggle, a dead key on a US layout), which acts on each
  press, as it does without an input method.
* `eraseWord k` (bits 31 and 29, and `k` in bits 0..15): the committed text that follows replaces
  the `k` code points before the caret (macOS press-and-hold: `e` held, then `é` chosen). It
  decodes to `Event.replace k` in its place among the key events: the reducer gives the text box
  that has the caret (the editor, an input of the pixel chrome, the terminal) `k` Backspace keys,
  and in the editor the deletes and the text make one undo step.

`decode` gives the key and character events of `Keys.decodeEvents` with the replacements among
them, then the last composition of the frame as one `Event.compose`. Only the last one counts,
because the composition is shown, not applied: committed text comes as character words.

The module is pure, so the stub tests cover it.

## Main definitions

* `scan`: the key and character words, and the last composition.
* `events`: the key and character words, and the erase words among them, as editor events.
* `decode`: the words of one frame as editor events.
-/

namespace IdeilGui.Compose

open Ideil.Term

/-- Bit 31: a word of the input method's messages. -/
def msgBit : UInt32 := 0x80000000

/-- The header of a composition of `n` code points (`n` < 2¹⁶) that takes the place of the `k` code
points before the caret (`k` < 2¹³, in bits 16..28). -/
def markWord (n : Nat) (k : Nat := 0) : UInt32 := msgBit ||| (k.toUInt32 <<< 16) ||| n.toUInt32

/-- Bits 31 and 30: the input method took the key of the last key word. -/
def takenWord : UInt32 := 0xC0000000

/-- Bit 29: with bit 31, a word that erases code points before the caret (`eraseWord`). -/
def eraseBit : UInt32 := 0x20000000

/-- The message that the committed text after it replaces the `k` code points before the caret
(`k` < 2¹⁶). -/
def eraseWord (k : Nat) : UInt32 := msgBit ||| eraseBit ||| k.toUInt32

/-- The composition of the code points `cps`, with the selected part from `a` for `l` code points,
both cut to the text, that takes the place of the `k` code points before the caret. -/
def ofWords (cps : List UInt32) (a l : UInt32) (k : Nat) : Composition :=
  let start := min a.toNat cps.length
  { text := String.ofList (cps.map fun c => Char.ofNat c.toNat), start,
    len := min l.toNat (cps.length - start), replaces := k }

/-- The number of code points before the caret that a composition with the header `w` takes the
place of: bits 16..28. -/
def coverOf (w : UInt32) : Nat := ((w >>> 16) &&& 0x1FFF).toNat

/-- True for the key word of Alt-` (the grave key 96 with bit 26). -/
def isAltGrave (w : UInt32) : Bool := w &&& 0xFFFF == 96 && w &&& Keys.altBit != 0

/-- `ks` without its last key word (bits 30 and 31 clear), which an input method took. The key word
of Alt-` stays (the terminal toggle). -/
def withdraw (ks : Array UInt32) : Array UInt32 :=
  match (List.range ks.size).reverse.find? fun i =>
      ks.getD i 0 &&& Keys.charBit == 0 && ks.getD i 0 &&& msgBit == 0 with
  | some i => if isAltGrave (ks.getD i 0) then ks else ks.eraseIdxIfInBounds i
  | none => ks

/-- The words `ws` after the key and character words `ks` and the composition `c` (the last one
seen): the key and character words in their order, with the erase words (`eraseWord k`) among
them, and the last composition. A message cut short at the end of the words ends the scan. -/
def scan : List UInt32 → Array UInt32 → Option Composition → Array UInt32 × Option Composition
  | [], ks, c => (ks, c)
  | w :: rest, ks, c =>
    if w &&& msgBit == 0 then scan rest (ks.push w) c
    else if w == takenWord then scan rest (withdraw ks) c
    else if w &&& eraseBit != 0 then scan rest (ks.push w) c
    else
      let n := (w &&& 0xFFFF).toNat
      match _hd : rest.drop n with
      | a :: l :: more => scan more ks (some (ofWords (rest.take n) a l (coverOf w)))
      | _ => (ks, c)
termination_by ws => ws.length
decreasing_by
  all_goals simp_wf
  all_goals first
    | omega
    | have := congrArg List.length _hd
      simp at this
      omega

/-- The key and character words `ws` after the words `run` as events: each run of them between
erase words through `Keys.decodeEvents`, and each erase word (`eraseWord k`) as `Event.replace k`
in its place. -/
def events : List UInt32 → Array UInt32 → Array Event
  | [], run => Keys.decodeEvents run
  | w :: rest, run =>
    if w &&& msgBit != 0 then
      Keys.decodeEvents run ++ #[Event.replace (w &&& 0xFFFF).toNat] ++ events rest #[]
    else events rest (run.push w)

/-- The words of one frame as editor events: the key and character events (`Keys.decodeEvents`)
with the replacements among them (`events`), then the last composition, if one came. -/
def decode (ws : Array UInt32) : Array Event :=
  let (ks, c) := scan ws.toList #[] none
  events ks.toList #[] ++ (c.map Event.compose).toArray

end IdeilGui.Compose
