/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.LargeFileChrome

/-!
# The find bar in a very large file

The find bar over a file of 500,001 declarations (`LargeFileChrome.declLines`): its search runs in
a task with its matches arriving in batches (`AppJob.findSearch`, `AppMsg.findBatch`), Replace All
replaces every match as one undo step, and an edit with the bar open is followed without a new
search.

1. **Same matches**: the literal search that reads each line in place gives the matches of the
   search it replaced (a character array per line), on random lines with Unicode, case and whole
   word; a large document's search in batches gives the matches of one synchronous search.
2. **Small documents** answer in the frame of the key, as before.
3. **Stale results**: the batches of an older query's search never show under a newer query, nor
   after the bar closed.
4. **Next and previous while the matches arrive**: a step whose match is not found yet waits for the
   batch that brings it, then moves to it.
5. **Replace All**: every match of 500,001 lines replaced (not the first 10,000), one undo step
   back, one redo step forward, the bar then reads `No results`; its time and memory are printed.
6. **Edits with the bar open**: an inserted character, a split line and a joined line keep the
   matches of a search of the new text, without starting a search.
7. **Timing** (a timing unit): each of six keys (`f`, `4`, `9`, `9`, `9`, `9`) typed
   into the bar over 500,001 lines costs at most 2 × a keystroke in the editor of that file.
-/

namespace FindLarge

open Ideil.Core Ideil.Term Ideil.UI IdeilGui LargeFileKeys LargeFileChrome
open LeanTests.Support (Check)

/-- The literal search the find bar used before (a character array of every candidate line), as
the reference for the in-place one. -/
def refLiteral (lines : Array String) (q : SearchQuery) (limit : Nat) :
    Array (Pos × Pos) × Bool := Id.run do
  let cs := q.caseOn
  let norm : Char → Char := if cs then id else Ideil.Core.foldCase
  let qa := (q.text.toList.map norm).toArray
  let qn := qa.size
  let q0 := qa[0]!
  let mut out : Array (Pos × Pos) := #[]
  for li in [0:lines.size] do
    let line := lines[li]!
    if !(line.any fun c => norm c == q0) then continue
    let raw := line.toList.toArray
    let la := raw.map norm
    if la.size < qn then continue
    let mut i := 0
    while i + qn ≤ la.size do
      let mut ok := true
      for j in [0:qn] do
        if la[i + j]! != qa[j]! then ok := false; break
      if ok && q.wholeWord then
        ok := Ideil.Core.Regex.wordEdgeL raw i && Ideil.Core.Regex.wordEdgeR raw (i + qn)
      if ok then
        if out.size ≥ limit then return (out, true)
        out := out.push (⟨li, i⟩, ⟨li, i + qn⟩)
        i := i + qn
      else i := i + 1
  return (out, false)

/-- A small linear congruential generator (the checks are repeatable). -/
def lcg (x : Nat) : Nat := (x * 1103515245 + 12345) % 2147483648

/-- 1a. The in-place literal search against the reference on random lines. -/
def literalChecks (check : Check) : IO Unit := do
  let alphabet := #['a', 'b', 'A', 'B', '_', ' ', 'α', 'Α', 'é', 'É', '.', 'x']
  let mut seed := 7
  let mut bad : Array String := #[]
  for _ in [0:400] do
    let mut lines : Array String := #[]
    for _ in [0:6] do
      seed := lcg seed
      let len := seed % 14
      let mut l := ""
      for _ in [0:len] do
        seed := lcg seed
        l := l.push alphabet[seed % alphabet.size]!
      lines := lines.push l
    seed := lcg seed
    let qlen := 1 + seed % 3
    let mut qt := ""
    for _ in [0:qlen] do
      seed := lcg seed
      qt := qt.push alphabet[seed % alphabet.size]!
    seed := lcg seed
    let q : SearchQuery := { text := qt, wholeWord := seed % 3 == 0,
                             matchCase := if seed % 5 == 0 then some true else none }
    for limit in [2, 10000] do
      let got := Find.searchLiteral lines q limit
      let want := refLiteral lines q limit
      if got != want then bad := bad.push s!"{repr q} on {lines}: {repr got.1} vs {repr want.1}"
    -- the replacement by byte ranges against the replacement of the matches found
    let norm : Char → Char := if q.caseOn then id else Ideil.Core.foldCase
    let qa := (q.text.toList.map norm).toArray
    for li in [0:lines.size] do
      let line := lines[li]!
      let ms := (refLiteral #[line] q 10000).1
      let (got, n) := Find.literalReplaceLine line qa norm q.wholeWord "<é>"
      if got != Find.replaceInLine line ms "<é>" || n != ms.size then
        bad := bad.push s!"replace {repr q} in {line}: {got}"
  check "find: the in-place literal search and replacement give the matches and lines of the \
    per-line copy they replaced (case, whole word, Unicode, the cap)" bad.isEmpty
    s!"{bad.extract 0 3}"

/-- The bar's search jobs among `cmds` run to their end; their batches (in the order the task sent
them, its last answer at the end), and the other commands. -/
def runFindJobs (cmds : Array Cmd) : IO (Array Event) := do
  let mut out := #[]
  for c in cmds do
    match c with
    | .io j@(.findSearch ..) | .io j@(.findCancel) =>
      let sh ← runJob {} { st := State.ofDoc {} } j
      for t in sh.jobs do
        let e ← IO.wait t
        let early ← streamed.modifyGet fun es => (es, #[])
        out := out ++ early
        match e with
        | .ok e => out := out.push e
        | .error _ => pure ()
    | _ => pure ()
  return out

/-- `s` after `e` and every batch of the find searches it started. -/
def stepAll (s : State) (e : Event) : IO State := do
  let (s, cmds) := update s e
  let mut s := s
  for b in ← runFindJobs cmds do
    s := (update s b).1
  return s

/-- `s` with the find bar opened (empty) and `query` typed into it, every search run to its end. -/
def typeQuery (s : State) (query : String) : IO State := do
  let mut s ← stepAll s (.key (.ctrl 'f') {})
  for c in query.toList do
    s ← stepAll s (.key (.char c) {})
  return s

/-- 1b, 2. The batched search gives one synchronous search's matches; a small document's in the
key's frame. -/
def batchChecks (check : Check) (big : State) : IO Unit := do
  for query in ["f49", "Nat", "f4"] do
    let s ← typeQuery big query
    let f := s.find?.get!
    let want := Find.searchCut s.buf.lines f.toQuery
    check s!"find: the search of 500,001 lines in batches gives one search's matches ({query})"
      (f.hits == want.hits && f.capped == want.capped && f.searchJob.isNone && !f.searchWanted &&
        s.findTask.isNone)
      s!"{f.hits.size} {f.capped} / {want.hits.size} {want.capped} {f.countText}"
  let small := declState 5000
  let (s, cmds) := update small (.key (.ctrl 'f') {})
  let (s, cmds2) := update s (.key (.char 'f') {})
  let (s, cmds3) := update s (.key (.char '4') {})
  let f := s.find?.get!
  let jobs := (cmds ++ cmds2 ++ cmds3).filter fun | .io (.findSearch ..) => true | _ => false
  check "find: a document of 5,001 lines answers in the frame of the key (no task)"
    (jobs.isEmpty && f.hits.size == (Find.searchCut s.buf.lines f.toQuery).hits.size &&
      f.current.isSome) s!"{jobs.size} {f.hits.size} {f.countText}"

/-- 3. The batches of an older query never show under a newer one, nor after the bar closed. -/
def staleChecks (check : Check) (big : State) : IO Unit := do
  let s ← typeQuery big "f"
  -- `4` typed: a search for `f4` starts; its batches are held back
  let (s1, c1) := update s (.key (.char '4') {})
  let old ← runFindJobs c1
  -- `9` typed before any of them arrived: a search for `f49`
  let (s2, c2) := update s1 (.key (.char '9') {})
  let cancelled := c2.any fun | .io (.findSearch ..) => true | _ => false
  let mut st := s2
  for b in old do st := (update st b).1
  let f := st.find?.get!
  check "find: the batches of an older query's search are dropped under a newer query"
    (cancelled && f.hits.isEmpty && f.countText == "…" && f.searchJob.isSome)
    s!"{f.hits.size} {f.countText}"
  for b in ← runFindJobs c2 do st := (update st b).1
  let f := st.find?.get!
  let wrong := f.hits.filter fun (a, b) =>
    (String.ofList ((st.buf.getLine a.line).toList.drop a.col |>.take (b.col - a.col))) != "f49"
  check "find: the newer query's matches are all of the newer query"
    (wrong.isEmpty && !f.hits.isEmpty && f.searchJob.isNone) s!"{wrong.size} {f.hits.size}"
  -- the bar closed while a search runs: its batches change nothing, the task is stopped
  let (s3, c3) := update s (.key (.char '4') {})
  let held ← runFindJobs c3
  let (s4, c4) := update s3 (.key .esc {})
  let mut sc := s4
  for b in held do sc := (update sc b).1
  check "find: closing the bar stops its search and drops its batches"
    (sc.find?.isNone && sc.findTask.isNone && c4.any (· matches .io .findCancel))
    s!"{c4.size}"

/-- 4. Next and previous while the matches arrive. -/
def stepChecks (check : Check) (big : State) : IO Unit := do
  -- the cursor at line 300,000; the query's batches held back, then fed one by one
  let at300 := at' big ⟨300000, 0⟩
  let (s, c0) := update at300 (.key (.ctrl 'f') {})
  discard <| runFindJobs c0
  -- `f3999`: 111 matches, the first after line 300,000 at line 399,900
  let mut s := s
  let mut cs : Array Cmd := #[]
  for c in "f3999".toList do
    let (s', c') := update s (.key (.char c) {})
    s := s'
    cs := cs ++ c'
  let batches ← runFindJobs cs
  let id := s.find?.get!.searchJob.getD 0
  let mine := batches.filter fun | .app (.findBatch i ..) => i == id | _ => false
  -- the first batch only (lines below 20,000): the next match after line 300,000 is not known yet
  let mut st := (update s mine[0]!).1
  let (st1, _) := st.findStep true
  check "find: next before the search reached the match waits (the cursor stays)"
    (st1.find?.get!.pendingStep == some true && st1.buf.cur.line == 300000)
    s!"{st1.find?.get!.pendingStep} {repr st1.buf.cur}"
  st := st1
  for b in mine.extract 1 mine.size do st := (update st b).1
  let want := (Find.searchCut st.buf.lines (st.find?.get!.toQuery)).hits
  let next := want.find? fun (a, _) => a.line ≥ 300000
  check "find: the waiting next goes to the first match after the cursor when its batch arrives"
    (some st.buf.cur == next.map (·.1) && st.find?.get!.pendingStep.isNone)
    s!"{repr st.buf.cur} {repr next}"
  -- previous from line 300,000 after the first batch: waits until the search passed the cursor
  let mut sp := (update s mine[0]!).1
  let (sp1, _) := sp.findStep false
  check "find: previous before the search passed the cursor waits"
    (sp1.find?.get!.pendingStep == some false && sp1.buf.cur.line == 300000) ""
  sp := sp1
  for b in mine.extract 1 mine.size do sp := (update sp b).1
  let prev := (want.filter fun (a, _) => a.line < 300000).back?
  check "find: the waiting previous goes to the last match before the cursor"
    (some sp.buf.cur == prev.map (·.1)) s!"{repr sp.buf.cur} {repr prev}"

/-- 5. Replace All over 500,001 matching lines: one undo step. -/
def replaceChecks (check : Check) (big : State) : IO Unit := do
  let s ← typeQuery big "Nat"
  let s ← stepAll s (.key (.ctrl 'h') {})
  let mut s := s
  for c in "Int".toList do s ← stepAll s (.key (.char c) {})
  let before := s.buf.lines
  let m0 ← rssKb
  let t0 ← IO.monoNanosNow
  let (s1, c1) ← IO.lazyPure fun _ => update s (.key .enter { alt := true })
  let t1 ← IO.monoNanosNow
  let mut s1 := s1
  for b in ← runFindJobs c1 do s1 := (update s1 b).1
  let left := (s1.buf.lines.filter (·.contains ": Nat")).size
  let done := (s1.buf.lines.filter (·.contains ": Int")).size
  let m1 ← rssKb
  IO.println s!"find: Replace All of {done} matches: {(t1 - t0) / 1000000} ms (the reducer's \
    frame; the search after it runs in its task); resident memory {m0 / 1024} MB before, \
    {m1 / 1024} MB after (the replaced lines and the undo step's snapshot)"
  check "find: Replace All replaces every match of 500,001 lines, not the first 10,000"
    (left == 0 && done == 500000 && s1.message.startsWith "Replaced 500000 occurrences" &&
      s1.find?.get!.countText == "No results")
    s!"{left} {done} {s1.message} {s1.find?.get!.countText}"
  let s2 ← stepAll s1 (.key (.ctrl 'z') {})
  check "find: one undo restores every replaced line" (sameLines s2.buf.lines before ||
    s2.buf.lines == before) s!"{(s2.buf.lines.filter (·.contains ": Int")).size}"
  let s3 ← stepAll s2 (.key (.ctrl 'y') {})
  check "find: one redo replaces them all again"
    ((s3.buf.lines.filter (·.contains ": Nat")).size == 0) ""

/-- 6. Edits with the bar open on a large document follow the matches without a search. -/
def editChecks (check : Check) (big : State) : IO Unit := do
  let s ← typeQuery big "f49"
  let s := { s with find? := s.find?.map ({ · with focused := false }) }
  let s := at' s ⟨250000, 0⟩
  let mut bad : Array String := #[]
  for (name, k) in [("an inserted f49", Key.paste "f49 "), ("a split line", Key.enter),
      ("a joined line", Key.backspace)] do
    let (s', cmds) := update s (.key k {})
    let f := s'.find?.get!
    let want := Find.searchCut s'.buf.lines f.toQuery
    let searched := cmds.any fun | .io (.findSearch ..) => true | _ => false
    if searched || f.hits != want.hits || f.capped != want.capped then
      bad := bad.push s!"{name}: searched {searched}, {f.hits.size} / {want.hits.size}"
  check "find: an edit with the bar open on 500,001 lines keeps the matches of the new text \
    without a new search" bad.isEmpty s!"{bad}"

/-- The checks of this module that measure nothing. -/
def run (check : Check) : IO Unit := do
  literalChecks check
  let big := declState 500000
  batchChecks check big
  staleChecks check big
  stepChecks check big
  editChecks check big
  replaceChecks check big

/-- 7. Six keys typed into the bar over 500,001 lines against keystrokes in the
editor of that file: the median at most 2 ×, the slowest at most 4 × the editor's median. -/
def timing (check : Check) : IO Unit := do
  let big := declState 500000
  let ed := at' big ⟨250000, 5⟩
  let m ← LeanTests.Support.measureTwice do
    let a ← keysOn ed 12
    let mut s := (update ed (.key (.ctrl 'f') {})).1
    let mut fk := #[]
    let mut now := s.nowMs + 1000
    for c in "f49999".toList do
      let (s', ph) ← keyFrame s now c
      s := s'
      fk := fk.push ph.total
      now := now + 2500
    let b ← keysOn ed 12
    let k := median ((a ++ b).map Phases.total)
    return { bounds := #[
               ("find: each key typed into the bar over 500,001 lines costs at most 2 × an editor \
                 keystroke there (the search runs in a task)", median fk, 2 * k),
               ("find: the slowest key typed into the bar over 500,001 lines costs at most 4 × an \
                 editor keystroke there", maxOf fk, 4 * k)]
             detail := note!"find keys {fk.map (·.usText)} µs,\
               editor keystroke median {k.usText} µs" }
  LeanTests.Support.say note!"find bar keys over 500,001 lines: {m.detail}"
  m.report check

end FindLarge
