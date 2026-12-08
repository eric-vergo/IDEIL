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
* scrolling: Page Down, then Page Up.

Each pair leaves the text as it was, so every frame edits a file of the same size. The states: the
text after each sequence is the text before it. The search in a file of 500,001 lines is
`LeanTests/FindLarge.lean`'s; far jumps are `LeanTests/FarJump.lean`'s.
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
   { name := "scrolling", keys := [.pageDown, .pageUp] }]

/-- `reps` runs of the keys of `q` on `s`, 60 ms apart on the state's clock: each frame's phases,
and whether the text after the runs is the text before them. -/
def run (s : State) (q : Sequence) (reps : Nat) : IO (Array Phases × Bool) := do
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
line array (`copyTime`), and the text kept. -/
def measure (q : Sequence) (small big : State) : IO LeanTests.Support.Measured := do
  let (a, okA) ← run small q 6
  let r ← copyTime big.buf.lines
  let (b, okB) ← run big q 10
  let (c, okC) ← run small q 6
  let sm := a ++ c
  return { bounds := #[(s!"large file edits: a frame of {q.name} in 500,001 lines of 70 \
             characters at most 4 × one in 5,001 lines and 4 copies of its line array",
             median (b.map Phases.total), 4 * median (sm.map Phases.total) + 4 * r)]
           states := #[(s!"large file edits: {q.name} leaves the text as it was",
             okA && okB && okC)]
           detail := note!"{report "500,001 lines" b}; {report "5,001 lines" sm}; one copy of \
             the line array {r.usText} µs" }

/-- The timing unit (see the module doc). -/
def timing (check : Check) : IO Unit := do
  let (small, big) := (bigState 5001 (wideLines 5001), bigState 500001 (wideLines 500001))
  let (sp, bp) := (at' small ⟨2500, 10⟩, at' big ⟨250000, 10⟩)
  for q in sequences do
    let r ← LeanTests.Support.measureTries 3 (measure q sp bp)
    say note!"large file edits, {q.name}: {r.detail}"
    r.report check

end LargeFileEdits
