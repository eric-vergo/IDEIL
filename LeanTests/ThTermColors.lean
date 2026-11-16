/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.ColorQuery
import Ideil.Term.Input
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.ThDesigner

/-!
# The terminal's colours

Run from `LeanTests/Gui.lean`'s `main`: the query, the parser, the decoder and the scoring in the
stub suite (`run`); the designer on dark16 in the terminal, which probes every scene, alone with
`IDEIL_TH_ONLY=1` (`runAll`). The pty side (a fake terminal that answers, one that does not, late
and split answers in the editor, a dialog, the find widget and the terminal panel, nothing left
after exit, the start-up time) is `tests/pty/test_th16.py`.

1. the query asks for the default foreground and background, the 16 entries, then the device
   attributes, every string ended by ST;
2. the parser takes the standard `rgb:` forms (1 to 4 hex digits per channel, either case) for
   entries 10, 11 and 4;0..15, and refuses everything else;
3. the decoder turns no answer into an event, in any split and with a read timeout at any point,
   with typing before and after; stores colours only while the window is open; drops other OSC
   strings; still gives Alt-] and Esc;
4. the window closes at the attributes answer or the limit; a quit waits only for the rest of
   it; nothing is asked inside tmux or screen or when an end is not a terminal;
5. `Pair.ratio` measures the terminal sides with the answered colours and not with an unanswered
   entry; the reducer stores `AppMsg.termColors`;
6. (`runAll`) the designer on dark16 in the terminal: pairs not measurable before the answer,
   measured after, marked on the toolbar and the card.
-/

namespace ThTermColors

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check)

/-- The bytes of `s`. -/
def bytes (s : String) : List UInt8 := s.toUTF8.toList

/-- The decoder's reply for an OSC body given as text. -/
def replyOf (s : String) : ColorQuery.Reply := ColorQuery.reply (bytes s)

/-- A fake terminal's answers: foreground, background and the 16 entries (`4;n`), each in the
`rgb:` form with four hex digits, ended by ST, then the attributes answer. -/
def answers (term : String := "\x1b\\") : String := Id.run do
  let mut a := s!"\x1b]10;rgb:d0d0/d0d0/d0d0{term}\x1b]11;rgb:1010/1818/2020{term}"
  for n in [0:16] do
    let v := 0x1111 * (n % 16)
    let h := String.ofList (Nat.toDigits 16 v)
    let h := String.ofList (List.replicate (4 - h.length) '0') ++ h
    a := a ++ s!"\x1b]4;{n};rgb:{h}/{h}/{h}{term}"
  return a ++ "\x1b[?62;22c"

/-- The palette words `answers` stands for. -/
def answerWords : Array UInt32 :=
  #[(0xD0D0D0FF : UInt32), 0x101820FF] ++ (Array.range 16).map fun n =>
    let v : UInt32 := (0x11 * n).toUInt32
    (v <<< 24) ||| (v <<< 16) ||| (v <<< 8) ||| 0xFF

/-- Feed `chunks` to a decoder (`hold`, `accept` on), an empty read (a timeout) after each when
`timeouts`; the decoder and every event. -/
def feedAll (chunks : List ByteArray) (timeouts : Bool) (accept : Bool := true) :
    Input.Decoder × Array InputEvent :=
  chunks.foldl (init := (({ accept, hold := true } : Input.Decoder), #[])) fun (d, acc) c =>
    let (d, es) := d.feedEvents c
    if timeouts then
      let (d, es2) := d.feedEvents .empty
      (d, acc ++ es ++ es2)
    else (d, acc ++ es)

/-- Whether `es` holds nothing but the Esc key: an answer split right after its `ESC` with a read
timeout between is the Esc key and the rest (the ambiguity every terminal program has), and the
rest is never typed. -/
def onlyEsc (es : Array InputEvent) : Bool := es.all (· == .key .esc)

/-- The characters of the key events among `es`. -/
def charsOf (es : Array InputEvent) : String :=
  String.ofList (es.toList.filterMap fun e => match e with
    | .key (.char c) _ => some c
    | _ => none)

/-- The query and the parser. -/
def runParser (ck : Check) : IO Unit := do
  let q := ColorQuery.query
  ck "TH16: the query asks OSC 10, 11 and 4;0..15, then the device attributes"
    (q.startsWith "\x1b]10;?\x1b\\\x1b]11;?\x1b\\\x1b]4;0;?\x1b\\" &&
      (q.splitOn "\x1b]4;").length == 17 && q.endsWith "\x1b]4;15;?\x1b\\\x1b[c")
    (toString (repr q))
  let good : List (String × ColorQuery.Reply) :=
    [("10;rgb:ffff/0000/8080", .color 0 0xFF0080FF), ("11;rgb:1/2/3", .color 1 0x112233FF),
     ("4;0;rgb:00/7f/fF", .color 2 0x007FFFFF), ("4;15;rgb:abc/def/012", .color 17 0xABDE01FF),
     ("4;9;rgb:FFFF/FFFF/FFFF", .color 11 0xFFFFFFFF)]
  for (b, r) in good do
    ck s!"TH16: the parser takes {b}" (replyOf b == r) (toString (repr (replyOf b)))
  let bad := ["", "10", "10;", "10;?", "12;rgb:0/0/0", "4;16;rgb:0/0/0", "4;015;rgb:0/0/0",
    "4;;rgb:0/0/0", "4;1rgb:0/0/0", "10;rgba:0/0/0/0", "10;#ffffff", "10;RGB:0/0/0",
    "10;rgb:fffff/0/0", "10;rgb:/0/0", "10;rgb:0/0", "10;rgb:0/0/0/0", "10;rgb:0/0/0 ",
    "10;rgb:g/0/0", "10;rgb:0/0/", "10;rgb:0//0", "1;rgb:0/0/0", "011;rgb:0/0/0",
    "10;rgb:0/0/0;", "10;" ++ String.ofList (List.replicate 70 'a')]
  for b in bad do
    ck s!"TH16: the parser refuses {repr b}" (replyOf b == .dropped) (toString (repr (replyOf b)))
  ck "TH16: a prefix of an answer may still become one; a wrong byte may not"
    (ColorQuery.isPrefix (bytes "4;1") && ColorQuery.isPrefix (bytes "11;rgb:12") &&
      ColorQuery.isPrefix (bytes "") && !ColorQuery.isPrefix (bytes "11;x") &&
      !ColorQuery.isPrefix (bytes "4;16")) ""

/-- The decoder: answers never become events. -/
def runDecoder (ck : Check) : IO Unit := do
  let a := (answers).toUTF8
  -- whole
  let (d, es) := feedAll [a] false
  ck "TH16: a whole answer gives no event and stores the 18 colours"
    (es.isEmpty && d.colors.words == answerWords && d.answered && !d.hold) s!"{repr es}"
  -- BEL as the terminator
  let (d, es) := feedAll [(answers "\x07").toUTF8] true
  ck "TH16: BEL ends an answer as ST does" (es.isEmpty && d.colors.words == answerWords)
    s!"{repr es}"
  -- every split into two reads, with a timeout after each read
  let mut bad : Array Nat := #[]
  for i in [1:a.size] do
    let (d, es) := feedAll [a.extract 0 i, a.extract i a.size] true
    if !onlyEsc es || d.colors.words != answerWords then bad := bad.push i
  ck "TH16: an answer split at any byte, with a read timeout between, types nothing"
    bad.isEmpty s!"{bad.size} splits, first {bad.take 5}"
  -- one byte per read
  let one := (List.range a.size).map fun i => a.extract i (i + 1)
  let (d, es) := feedAll one false
  ck "TH16: an answer one byte per read gives no event"
    (es.isEmpty && d.colors.words == answerWords) s!"{repr (es.take 4)}"
  -- every split into three reads with a timeout after each, over one colour answer and the
  -- attributes answer; except an `ESC` read alone, a timeout, then one byte read alone and a
  -- timeout (the Esc key followed by a key)
  let b := "\x1b]10;rgb:d0d0/d0d0/d0d0\x1b\\\x1b[?62;22c".toUTF8
  let mut bad3 : Array (Nat × Nat) := #[]
  for i in [1:b.size] do
    for j in [i + 1:b.size] do
      if j == i + 1 && b[i - 1]! == 0x1b then continue
      let (d, es) := feedAll [b.extract 0 i, b.extract i j, b.extract j b.size] true
      if !onlyEsc es || d.colors.words[0]! != 0xD0D0D0FF || !d.answered then
        bad3 := bad3.push (i, j)
  ck "TH16: an answer split into three reads anywhere, a timeout after each, types nothing"
    bad3.isEmpty s!"{bad3.size} splits, first {bad3.take 5}"
  -- typing before, between and after
  let typed := "ab".toUTF8 ++ a ++ "cd".toUTF8
  let (_, es) := feedAll [typed.extract 0 7, typed.extract 7 40, typed.extract 40 typed.size] true
  ck "TH16: typing around an answer arrives as typed, the answer does not"
    (charsOf es == "abcd" && es.size == 4) s!"{repr es}"
  -- after the window: swallowed, not stored
  let (d, es) := feedAll [a] true (accept := false)
  ck "TH16: a late answer (window closed) gives no event and changes no colour"
    (es.isEmpty && d.colors.known == 0) s!"{repr es}"
  -- other OSC strings are dropped
  let other := "\x1b]11;rgba:0/0/0/0\x1b\\\x1b]52;c;aGVsbG8=\x07\x1b]4;99;rgb:0/0/0\x1b\\x"
  let (d, es) := feedAll [other.toUTF8] true
  ck "TH16: an OSC string that is not a colour answer is dropped"
    (charsOf es == "x" && es.size == 1 && d.colors.known == 0) s!"{repr es}"
  -- a too-long string is dropped whole, up to its terminator; decoding resumes after it
  let long := "\x1b]11;" ++ String.ofList (List.replicate 100 '1') ++ "\x1b\\"
  let (d, es) := feedAll [(long ++ "q").toUTF8] true
  ck "TH16: an over-long OSC string stores nothing and types nothing"
    (d.colors.known == 0 && es == #[.key (.char 'q')]) s!"{repr es}"
  -- Alt-] and Esc are still keys
  let altB : InputEvent := .key (.char ']') { alt := true }
  let (_, es) := (({} : Input.Decoder).feedEvents "\x1b]".toUTF8)
  let (_, es2) := (({} : Input.Decoder).feedEvents "\x1b]".toUTF8).1.feedEvents .empty
  ck "TH16: a bare ESC ] is Alt-] after a timeout when no answer is outstanding"
    (es.isEmpty && es2 == #[altB]) s!"{repr es2}"
  let (d, es) := (({} : Input.Decoder).feedEvents "\x1b]x".toUTF8)
  ck "TH16: ESC ] and a non-digit starts an OSC string: nothing is typed"
    (es.isEmpty && d.str?.isSome) s!"{repr es}"
  let (_, es) := (({} : Input.Decoder).feedEvents "\x1b".toUTF8).1.feedEvents .empty
  ck "TH16: a lone Esc is still Esc" (es == #[.key .esc]) s!"{repr es}"
  -- an unfinished answer is kept across a timeout; later bytes that cannot continue it belong to
  -- the string, up to its terminator
  let (d, es) := feedAll ["\x1b]11;rgb:12".toUTF8] true
  ck "TH16: an unfinished answer is kept across a read timeout" (es.isEmpty && !d.pending.isEmpty)
    s!"{repr es}"
  let (d2, es) := (d.feedEvents "\rz".toUTF8)
  let (_, es2) := (d2.feedEvents "\x07y".toUTF8)
  ck "TH16: bytes after an unfinished answer that cannot continue it belong to the string"
    (es.isEmpty && es2 == #[.key (.char 'y')] && d2.colors.known == 0) s!"{repr es} {repr es2}"
  -- the attributes answer alone
  let (d, es) := feedAll ["\x1b[?1;2c".toUTF8] true
  ck "TH16: the device attributes answer gives no event and ends the hold"
    (es.isEmpty && d.answered && !d.hold) s!"{repr es}"
  -- inside a bracketed paste an answer is text the user pasted, not an answer
  let (d, es) := feedAll [("\x1b[200~" ++ "\x1b]11;rgb:0/0/0\x07" ++ "\x1b[201~").toUTF8] true
  ck "TH16: a pasted OSC string stays pasted text and stores nothing"
    (es.size == 1 && d.colors.known == 0) s!"{repr es}"

/-- The window, when to ask, the scoring and the reducer. -/
def runShell (ck : Check) : IO Unit := do
  let w : ColorQuery.Window := { sentAt? := some 1000 }
  ck "TH16: the window closes at the attributes answer or the time limit"
    (w.due 1001 true && !w.due 1001 false && w.due (1000 + ColorQuery.limitMs) false &&
      !({ w with closed := true } : ColorQuery.Window).due 5000 true &&
      !({} : ColorQuery.Window).due 5000 true) ""
  ck "TH16: a quit waits for the rest of the window only, and not after the answer"
    (w.exitWaitMs 1100 false == ColorQuery.limitMs - 100 && w.exitWaitMs 1100 true == 0 &&
      w.exitWaitMs 9000 false == 0 && ({} : ColorQuery.Window).exitWaitMs 1000 false == 0) ""
  let tt := some "xterm-256color"
  ck "TH16: asked on a terminal; not inside tmux or screen, not off, not without a terminal"
    (ColorQuery.wanted true true none none none tt &&
      !ColorQuery.wanted true true none (some "/tmp/tmux-1/default,1,0") none tt &&
      !ColorQuery.wanted true true none none (some "1.ttys001.host") tt &&
      !ColorQuery.wanted true true none none none (some "screen-256color") &&
      !ColorQuery.wanted true true none none none (some "tmux-256color") &&
      !ColorQuery.wanted true true (some "off") none none tt &&
      !ColorQuery.wanted false true none none none tt &&
      !ColorQuery.wanted true false none none none tt) ""
  -- a pair on the terminal's own default colours
  let pr : Paint.Pair :=
    { fg := { drawn := .termDefault }, bg := { drawn := .termDefault }, role := .glyph,
      scene := .workbench, place := ⟨0, 0, 0, 0⟩, where_ := "", count := 1 }
  let want := Color.contrast ⟨0xD0, 0xD0, 0xD0⟩ ⟨0x10, 0x18, 0x20⟩
  let got := pr.ratio .dark16 #[] (some answerWords)
  ck "TH16: Pair.ratio measures the terminal's default sides with the answered colours"
    ((pr.ratio .dark16 #[] none).isNone && got.any (fun r => (r - want).abs < 1e-9) &&
      pr.termMeasured .dark16 #[] (some answerWords)) s!"{got} vs {want}"
  let pa : Paint.Pair := { pr with fg := { drawn := .termAnsi 3 } }
  ck "TH16: an unanswered entry stays not measurable"
    ((pa.ratio .dark16 #[] (some (answerWords.set! 5 0))).isNone &&
      (pa.ratio .dark16 #[] (some answerWords)).isSome) ""
  let s := ThDesigner.base 80 24 .dark16
  let (s', _) := update s (.app (.termColors answerWords))
  ck "TH16: the reducer stores the answered colours" (s'.termColors? == some answerWords) ""

/-- The stub suite's checks. -/
def run (ck : Check) : IO Unit := do
  runParser ck
  runDecoder ck
  runShell ck

/-- The designer on dark16 in the terminal, before and after the answer (probes every scene). -/
def runAll (ck : Check) : IO Unit := do
  let (s, cs) := ThDesigner.openD (ThDesigner.base 140 40 .dark16)
  let s := ThDesigner.runJobs s cs
  let c := ThDesigner.cacheOf s
  let ps := c.pairs.getD #[]
  let termSide (p : Paint.Pair) : Bool :=
    let t (x : Paint.Paint) := match x.drawn with
      | .termDefault | .termAnsi _ => true
      | _ => false
    t p.fg || t p.bg
  let onTerm := (ps.zip c.ratios).filter fun (p, _) => termSide p && p.role != .surface
  ck "TH16: dark16 in the terminal draws pairs on the terminal's own colours, not measurable"
    (onTerm.size > 0 && onTerm.all (·.2.isNone) && !c.termMeasured &&
      !(ThemeEditor.toolbarInfo s 140).endsWith ThemeEditor.termMark)
    s!"{onTerm.size} pairs, {(onTerm.filter (·.2.isSome)).size} measured"
  -- the answer arrives
  let (s, cs) := update s (.app (.termColors answerWords))
  let s := ThDesigner.runJobs s cs
  let c := ThDesigner.cacheOf s
  let onTerm := (c.scoredPairs).filter fun (p, _) => termSide p && p.role != .surface
  let measured := onTerm.filter (·.2.isSome)
  ck "TH16: with the terminal's answer the dark16 pairs are measured"
    (onTerm.size > 0 && measured.size * 2 > onTerm.size && c.termMeasured)
    s!"{measured.size} of {onTerm.size} measured"
  -- a pair on both default sides has the ratio of the answered default colours
  let want := Color.contrast ⟨0xD0, 0xD0, 0xD0⟩ ⟨0x10, 0x18, 0x20⟩
  let both := onTerm.filter fun (p, _) => p.fg.drawn == .termDefault && p.bg.drawn == .termDefault
  ck "TH16: a pair on the default foreground and background has their measured ratio"
    (both.all fun (_, r) => r.any fun r => (r - want).abs < 1e-9) s!"{both.size} pairs"
  ck "TH16: the toolbar says the figures are measured against the terminal's colours"
    ((ThemeEditor.toolbarInfo s 140).endsWith ThemeEditor.termMark)
    (ThemeEditor.toolbarInfo s 140)
  -- some slot's card says so too
  let slots := measured.filterMap fun (p, _) => paintSlot? p.fg
  let cardSays := slots.any fun (k, ch) =>
    let s := s.setThemeEd { (ThDesigner.ted s) with sel := .slot k ch, cardOpen := true }
    (ThemeEditor.cardLines s).contains s!"  {ThemeEditor.termMark}"
  ck "TH16: a card of a slot measured on the terminal's colours says so" cardSays
    s!"{slots.size} slots"

end ThTermColors
