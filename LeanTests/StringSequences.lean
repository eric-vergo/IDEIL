/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input
import LeanTests.Support.Check

/-!
# String control sequences in the terminal's input are never keys

The terminal UI's input decoder (`Ideil.Term.Input`) swallows every string control sequence
whole: OSC (`ESC ]`, with a digit or anything else after it), DCS (`ESC P`), APC (`ESC _`), PM
(`ESC ^`) and SOS (`ESC X`), up to BEL, ST (`ESC \`), CAN or SUB, whatever its length, across reads
and across read timeouts shorter than `Input.stringQuietMs`. These checks cover:

1. each kind with each terminator, whole, with typed text before and after it: only the typed text
   arrives;
2. the same split into two reads at every byte, and one byte per read;
3. the long replies that were typed before (an OSC 52 reply of 100 bytes, an OSC 4 reply of 70
   digits, a reply ending in designer keys): nothing typed, no Ctrl-G;
4. an endless sequence in reads of 4 KiB keeps nothing (the decoder's pending bytes stay empty);
5. silence: short timeouts keep the sequence open; `stringQuietMs` of silence drops it and typing
   works again; an unfinished colour answer is dropped the same way;
6. what stays: a short colour answer is still read and stored; an introducer alone at a timeout is
   still its Alt chord; `ESC` and a letter is still Alt and the letter.

The pty side (the real `ideil` given the long replies, in the editor and in the theme designer) is
`tests/scenarios/131_long_osc_not_typed.txt` and `132_long_osc_designer.txt`; the fuzz property is
in the `input-answers` target (`LeanTests/Fuzz/Term.lean`).
-/

namespace LeanTests.StringSequences

open LeanTests.Support (Check)
open Ideil.Term

/-- The kinds: their introducers after `ESC`, with a body that starts as that kind's real replies
do (OSC: a colour-like digit body and a letter body). -/
private def kinds : List (String × String) :=
  [("OSC digit", "]52;c;aGVsbG8gd29ybGQ="), ("OSC letter", "]lsome title"),
   ("DCS", "P1$r0m"), ("APC", "_Gi=31;OK"), ("PM", "^private"), ("SOS", "Xstart of string")]

/-- The terminators. -/
private def terms : List (String × String) :=
  [("BEL", "\x07"), ("ST", "\x1b\\"), ("CAN", "\x18"), ("SUB", "\x1a")]

/-- Feed `chunks` (each followed by a short read timeout when `pauses`), then end with the
decoder; every event. -/
private def feed (chunks : List ByteArray) (pauses : Bool := false) (d0 : Input.Decoder := {}) :
    Input.Decoder × Array InputEvent :=
  chunks.foldl (init := (d0, #[])) fun (d, acc) c =>
    let (d, es) := d.feedEvents c
    if pauses then
      let (d, es2) := d.timeout 60
      (d, acc ++ es ++ es2)
    else (d, acc ++ es)

/-- The typed characters among `es`, and whether there is nothing else. -/
private def onlyTyped (es : Array InputEvent) (want : String) : Bool :=
  es == (want.toList.map fun c => InputEvent.key (.char c)).toArray

/-- The checks (see the module docstring). -/
def run (ck : Check) : IO Unit := do
  -- 1 and 2: every kind, every terminator, whole and split at every byte
  let mut bad : Array String := #[]
  let mut badSplit : Array String := #[]
  let mut badOne : Array String := #[]
  for (kn, intro) in kinds do
    for (tn, term) in terms do
      let seq := ("\x1b" ++ intro ++ term).toUTF8
      let all := "ab".toUTF8 ++ seq ++ "cd".toUTF8
      let (d, es) := feed [all]
      if !onlyTyped es "abcd" || d.str?.isSome || !d.pending.isEmpty then
        bad := bad.push s!"{kn}/{tn}: {repr es}"
      for i in [1:all.size] do
        let (d, es) := feed [all.extract 0 i, all.extract i all.size]
        let (d, es2) := d.timeout 60
        if !onlyTyped (es ++ es2) "abcd" || d.str?.isSome then
          badSplit := badSplit.push s!"{kn}/{tn} at {i}"
        -- with a short silence after each read, except right after the `ESC` or the introducer
        -- (there a lone `ESC` is the Esc key and a lone introducer its Alt chord)
        if i != 3 && i != 4 then
          let (_, es) := feed [all.extract 0 i, all.extract i all.size] (pauses := true)
          if !onlyTyped es "abcd" then badSplit := badSplit.push s!"{kn}/{tn} at {i}, paused"
      let one := (List.range all.size).map fun i => all.extract i (i + 1)
      let (_, es) := feed one
      if !onlyTyped es "abcd" then badOne := badOne.push s!"{kn}/{tn}"
  ck "string sequences: every kind with every terminator is swallowed whole, typing kept"
    bad.isEmpty s!"{bad.size}: {bad.take 3}"
  ck "string sequences: split at every byte (also with short silences) nothing of it is a key"
    badSplit.isEmpty s!"{badSplit.size}: {badSplit.take 5}"
  ck "string sequences: one byte per read nothing of it is a key"
    badOne.isEmpty s!"{badOne.size}: {badOne.take 5}"
  -- 3: the replies that were typed
  let osc52 := "\x1b]52;c;" ++ String.ofList (List.replicate 100 'A') ++ "\x07"
  let (d, es) := feed [osc52.toUTF8]
  ck "string sequences: an OSC 52 reply of 100 bytes types nothing (no letters, no Ctrl-G)"
    (es.isEmpty && d.str?.isNone && d.pending.isEmpty) s!"{repr (es.take 4)}"
  let osc4 := "\x1b]4;" ++ String.ofList (List.replicate 70 '1') ++ "\x07"
  let (_, es) := feed [osc4.toUTF8] (d0 := { accept := true, hold := true })
  ck "string sequences: an OSC 4 reply of 70 digits types nothing" es.isEmpty
    s!"{repr (es.take 4)}"
  let designer := "\x1b]52;c;" ++ String.ofList (List.replicate 70 'x') ++ "ip7\x07"
  let (_, es) := feed [designer.toUTF8]
  ck "string sequences: a long reply ending in designer keys (i, p, 7) types none of them"
    es.isEmpty s!"{repr (es.take 4)}"
  let (_, es) := feed [(osc52 ++ "z").toUTF8]
  ck "string sequences: a key typed after a long reply arrives" (onlyTyped es "z") s!"{repr es}"
  -- a body byte above 0x7f inside a reply (UTF-8 in a title, or not UTF-8 at all)
  let (_, es) := feed [("\x1b]2;café  x\x1b\\k").toUTF8, ⟨#[0x1b, 0x50, 0xff, 0x9c, 0x07]⟩]
  ck "string sequences: bytes above 0x7f inside a string are part of it" (onlyTyped es "k")
    s!"{repr es}"
  -- an `ESC` inside a string that is not ST belongs to it; `ESC ESC \` ends it
  let (_, es) := feed ["\x1bPa\x1b[Ab\x1b\x1b\\c".toUTF8]
  ck "string sequences: an ESC inside a string that is not ST is part of it"
    (onlyTyped es "c") s!"{repr es}"
  -- 4: an endless sequence keeps nothing
  let chunk : ByteArray := ⟨(Array.range 4096).map fun i => (0x41 + i % 26).toUInt8⟩
  let mut de : Input.Decoder := {}
  let (d1, _) := de.feedEvents "\x1b]52;c;".toUTF8
  de := d1
  let mut leaked := 0
  let mut held := 0
  for _ in [0:256] do
    let (d', es) := de.feedEvents chunk
    leaked := leaked + es.size
    held := max held d'.pending.length
    de := d'
  let (d', es) := de.feedEvents "\x07q".toUTF8
  ck "string sequences: an endless sequence (1 MiB in 4 KiB reads) keeps no byte and types none"
    (leaked == 0 && held == 0 && de.str?.isSome && onlyTyped es "q" && d'.str?.isNone)
    s!"leaked {leaked}, held {held}"
  -- 5: silence
  ck "string sequences: the silence rule is the paste's, 5 s"
    (Input.stringQuietMs == Input.pasteQuietMs && Input.stringQuietMs == 5000) ""
  let (d, _) := ({} : Input.Decoder).feedEvents "\x1bPq#0;2;0;0;0".toUTF8
  let (d, e1) := d.timeout 60
  let (d, e2) := d.timeout (Input.stringQuietMs - 1)
  let (d, e3) := d.feedEvents "more#1;2;100;100;0\x1b".toUTF8
  let (d, e4) := d.feedEvents "\\x".toUTF8
  ck "string sequences: short silences keep a sequence open; its ST split across reads ends it"
    (e1.isEmpty && e2.isEmpty && e3.isEmpty && onlyTyped e4 "x" && d.str?.isNone) s!"{repr e4}"
  let (d, _) := ({} : Input.Decoder).feedEvents "\x1b_never ends".toUTF8
  let (d, e1) := d.timeout Input.stringQuietMs
  let (_, e2) := d.feedEvents "ok".toUTF8
  ck "string sequences: after stringQuietMs of silence the sequence is dropped; typing works"
    (e1.isEmpty && onlyTyped e2 "ok") s!"{repr e2}"
  let (d, _) := ({ accept := true } : Input.Decoder).feedEvents "\x1b]11;rgb:1".toUTF8
  let (d, e1) := d.timeout 60
  let kept := !d.pending.isEmpty
  let (d, e2) := d.timeout Input.stringQuietMs
  let (_, e3) := d.feedEvents "ok".toUTF8
  ck "string sequences: an unfinished colour answer is kept through short silences, then dropped"
    (kept && e1.isEmpty && e2.isEmpty && onlyTyped e3 "ok") s!"{repr e3}"
  -- 6: what stays
  let (d, es) := ({ accept := true } : Input.Decoder).feedEvents
    "\x1b]11;rgb:1e1e/1e1e/1e1e\x07z".toUTF8
  ck "string sequences: a short colour answer is still read and stored"
    (onlyTyped es "z" && d.colors.known == 1) s!"{repr es}"
  let mut alts : Array String := #[]
  for c in ['P', 'X', '^', '_', ']'] do
    let (d, es) := ({} : Input.Decoder).feedEvents ("\x1b" ++ c.toString).toUTF8
    let (_, es2) := d.timeout 60
    if !es.isEmpty || es2 != #[.key (.char c) { alt := true }] then alts := alts.push c.toString
  ck "string sequences: an introducer alone at a timeout is still its Alt chord" alts.isEmpty
    s!"{alts}"
  let (_, es) := ({} : Input.Decoder).feedEvents "\x1bb\x1bF".toUTF8
  ck "string sequences: ESC and a letter is still Alt and the letter"
    (es == #[.key (.char 'b') { alt := true }, .key (.char 'F') { alt := true }]) s!"{repr es}"

end LeanTests.StringSequences
