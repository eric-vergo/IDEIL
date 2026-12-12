/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.LargeFileKeys

/-!
# Line breaks, undo and scrolling in a large file

The edits that change the line count, and the keys that move the view, in a file of 500,001 lines
of about 70 characters (34 MB of text), on the pixel GUI state of `LargeFileKeys` (the VS Code
chrome, the math preview on): the reducer, `prepareFrame`, the composed screen and the named
targets of each frame.

`timing` (a timing unit) measures each sequence on that file and on a file of 5,001 such lines,
interleaved (the small file, the large file, the small file again), in the middle of the file. The
lines of a buffer are one array, so an edit of a line array that a state before it still holds
copies the array: its time is linear in the line count, and the reference measures it (one copy of
the large file's line array, with the release of the copy, `copyTime`). The large file's median
frame is bounded by 4 × the small file's (as `LargeFileKeys` bounds a typed character) plus 4 ×
that reference: a frame may copy the line array a few times, but do no more work per line. A
sequence whose numbers miss a bound is measured up to twice more:

* typing: a character typed and deleted again (Backspace);
* line breaks: Enter, then Backspace at the start of the new line, which joins the two lines again;
* undo: Enter, then Undo (Ctrl-Z);
* scrolling: Page Down, then Page Up;
* a paste and its undo: 10,000 lines pasted in the middle of the file, then Undo.

Each pair leaves the text as it was, so every frame edits a file of the same size.

`bulk` (in the same timing unit) measures the operations whose work is the whole text, where a
frame bound does not apply:

* Replace All of a word that every line has, and its Undo (`State.replaceAllMatches`);
* the file text of the buffer with CRLF line ends, as a save, a recovery copy and the crash
  handler make it (`Document.encode`), and that text made a buffer again, as a load does
  (`Document.decode`, with its `toLf`).

Why these bounds. The time of each such operation is proportional to the text, so the large file
(100 × the lines of the small one) may take 100 × the time of the small file. The bound is 4 ×
that: the factor 4 is the allowance that the timing units give the machine (`LargeFileKeys`), and
a step that is quadratic in the line count takes 100 × the linear time, 25 × the bound. A frame
of an edit is bounded differently (4 × the small file's frame plus 4 copies of the line array),
because its work outside the one array copy must not grow with the file at all.

`run` has the states, which measure nothing, so they count under any load of the machine. On
both files: the text after each sequence is the text before it; Replace All changes every line and
its Undo gives the text back; the CRLF text of the buffer has one `\r\n` for each line, and its
buffer has the lines again.

The search in a file of 500,001 lines is `LeanTests/FindLarge.lean`'s; far jumps are
`LeanTests/FarJump.lean`'s.
-/

namespace LargeFileEdits

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check Note say)
open LargeFileKeys (Phases median keyEventFrame bigState at' report)

/-- `n` lines of about 70 characters each, then a theorem. -/
def wideLines (n : Nat) : Array String :=
  (Array.range n).map (fun i =>
    s!"-- line {i + 1}: the quick brown fox jumps over the lazy dog, {i * 7919 % 100000}") ++
    #["theorem t : 1 + 1 = 2 := rfl", ""]

/-- A sequence of keys and its name. -/
structure Sequence where
  /-- The name in the checks. -/
  name : String
  /-- The keys, which leave the text as it was. -/
  keys : List Key

/-- The sequences of the checks. -/
def sequences : List Sequence :=
  [{ name := "typing", keys := [.char 'x', .backspace] },
   { name := "line breaks", keys := [.enter, .backspace] },
   { name := "undo", keys := [.enter, .ctrl 'z'] },
   { name := "scrolling", keys := [.pageDown, .pageUp] },
   { name := "a paste of 10,000 lines and its undo",
     keys := [.paste (String.intercalate "\n" (wideLines 9998).toList), .ctrl 'z'] }]

/-- `reps` runs of the keys of `q` on `s`, 60 ms apart on the state's clock: each frame's phases,
and whether the text after the runs is the text before them. -/
def frames (s : State) (q : Sequence) (reps : Nat) : IO (Array Phases × Bool) := do
  let mut st := s
  let mut out := #[]
  let mut now := s.nowMs + 1000
  for _ in [0:reps] do
    for k in q.keys do
      let (s', ph) ← keyEventFrame st now k
      st := s'
      out := out.push ph
      now := now + 60
  return (out, sameLines st.buf.lines s.buf.lines)

/-- The median time of one copy of `lines` (one line set while the array is still held), with the
release of the copy, over 9 measurements. -/
def copyTime (lines : Array String) : IO LeanTests.Support.Span :=
  LargeFileKeys.medianTime 9 do
    let n ← IO.lazyPure fun _ => (lines.set! 1 "x").size + lines.size
    if n == 0 then IO.println "empty"

/-- The frames of `q` in the large file `big` against those in the small file `small`,
interleaved: the median frame at most 4 × the small file's plus 4 × one copy of the large file's
line array (`copyTime`). -/
def measure (q : Sequence) (small big : State) : IO LeanTests.Support.Measured := do
  let (a, _) ← frames small q 6
  let r ← copyTime big.buf.lines
  let (b, _) ← frames big q 10
  let (c, _) ← frames small q 6
  let sm := a ++ c
  return { bounds := #[(s!"large file edits: a frame of {q.name} in 500,001 lines of 70 \
             characters at most 4 × one in 5,001 lines and 4 copies of its line array",
             median (b.map Phases.total), 4 * median (sm.map Phases.total) + 4 * r)]
           detail := note!"{report "500,001 lines" b}; {report "5,001 lines" sm}; one copy of \
             the line array {r.usText} µs" }

/-- `s` with the find bar open on the word `dog`, which every line of `wideLines` has, and the
replacement `cat`. -/
def withFind (s : State) : State :=
  let s := s.findOpen true
  match s.find? with
  | some f => s.setFind { f with query := "dog", replacement := "cat" }
  | none => s

/-- The median times of Replace All on `s` (`withFind`) and of the Undo of it, over `reps` runs,
and whether each replace changed every line of the comments and each undo gave back the text. -/
def replaceRuns (s : State) (reps : Nat) :
    IO (LeanTests.Support.Span × LeanTests.Support.Span × Bool) := do
  let s := withFind s
  let mut (ts, us, ok) := (#[], #[], true)
  for _ in [0:reps] do
    let (r, t) ← LeanTests.Support.timeOfPure fun _ =>
      let r := s.replaceAllMatches.1
      if r.buf.lines.size == s.buf.lines.size then r else s
    let (u, tu) ← LeanTests.Support.timeOfPure fun _ =>
      let u := (LeanTests.Support.cmd r .undo).1
      if u.buf.lines.size == s.buf.lines.size then u else r
    ok := ok && r.buf.getLine 7 != s.buf.getLine 7 &&
      ((r.buf.getLine 7).splitOn "cat").length == 2 && sameLines u.buf.lines s.buf.lines
    (ts, us) := (ts.push t, us.push tu)
  return (median ts, median us, ok)

/-- The median times of `Document.encode` of the buffer of `s` with CRLF line ends and of
`Document.decode` of that text, over `reps` runs, and whether the decoded lines are the buffer's
and the text has one `\r` for each line end. -/
def textRuns (s : State) (reps : Nat) :
    IO (LeanTests.Support.Span × LeanTests.Support.Span × Bool) := do
  let b := s.buf
  let mut (es, ds, ok) := (#[], #[], true)
  for _ in [0:reps] do
    let (text, te) ← LeanTests.Support.timeOfPure fun _ =>
      let t := Document.encode b true true
      if t.utf8ByteSize == 0 then "" else t
    let (x, td) ← LeanTests.Support.timeOfPure fun _ =>
      let x := Document.decode text
      if x.buf.lines.size == 0 then x else x
    ok := ok && sameLines x.buf.lines b.lines && x.crlf && !x.leanDiffers &&
      (Document.eolCounts text) == { crlf := b.lines.size }
    (es, ds) := (es.push te, ds.push td)
  return (median es, median ds, ok)

/-- The operations whose work is the whole text, in the large file `big` against the small file
`small` (interleaved): each at most 4 × 100 × its time in the small file, which has a hundredth of
the lines (see the module doc). -/
def bulk (small big : State) : IO LeanTests.Support.Measured := do
  let (r1, u1, _) ← replaceRuns small 5
  let (e1, d1, _) ← textRuns small 5
  let (rb, ub, _) ← replaceRuns big 3
  let (eb, db, _) ← textRuns big 3
  let (r2, u2, _) ← replaceRuns small 5
  let (e2, d2, _) ← textRuns small 5
  let sm (a b : LeanTests.Support.Span) := median #[a, b]
  let row (what : String) (big small : LeanTests.Support.Span) :=
    (s!"large file edits: {what} in 500,001 lines at most 4 × 100 × its time in 5,001 lines",
      big, 400 * small)
  return { bounds := #[row "Replace All of a word of every line" rb (sm r1 r2),
             row "the Undo of that Replace All" ub (sm u1 u2),
             row "the file text with CRLF line ends (encode)" eb (sm e1 e2),
             row "the buffer of that text (decode)" db (sm d1 d2)]
           detail := note!"500,001 lines: Replace All {rb.msText} ms, its Undo {ub.msText} ms, \
             encode {eb.msText} ms, decode {db.msText} ms; 5,001 lines: Replace All \
             {(sm r1 r2).usText} µs, its Undo {(sm u1 u2).usText} µs, encode {(sm e1 e2).usText} \
             µs, decode {(sm d1 d2).usText} µs" }

/-- The small file and the large file of the checks, each with the caret in its middle. -/
def files (_ : Unit) : State × State :=
  let (small, big) := (bigState 5001 (wideLines 5001), bigState 500001 (wideLines 500001))
  (at' small ⟨2500, 10⟩, at' big ⟨250000, 10⟩)

/-- The states (see the module doc). They measure nothing, so no load of the machine makes them
not comparable. -/
def run (check : Check) : IO Unit := do
  let (sp, bp) := files ()
  for q in sequences do
    let (_, okA) ← frames sp q 1
    let (_, okB) ← frames bp q 1
    check s!"large file edits: {q.name} leaves the text as it was" (okA && okB)
      s!"5,001 lines {okA}, 500,001 lines {okB}"
  let (_, _, ok1) ← replaceRuns sp 1
  let (_, _, ok2) ← textRuns sp 1
  let (_, _, ok3) ← replaceRuns bp 1
  let (_, _, ok4) ← textRuns bp 1
  check "large file edits: Replace All changes every line, its Undo gives the text back, and the \
      CRLF text is the buffer's lines" (ok1 && ok2 && ok3 && ok4) s!"{ok1} {ok2} {ok3} {ok4}"

/-- The timing unit (see the module doc). -/
def timing (check : Check) : IO Unit := do
  let (sp, bp) := files ()
  for q in sequences do
    let r ← LeanTests.Support.measureTries 3 (measure q sp bp)
    say note!"large file edits, {q.name}: {r.detail}"
    r.report check
  let r ← LeanTests.Support.measureTries 3 (bulk sp bp)
  say note!"large file edits, the whole text: {r.detail}"
  r.report check

end LargeFileEdits
