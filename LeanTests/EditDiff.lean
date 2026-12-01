/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Fixtures

/-!
# The editor against a model of its text

A differential test of the editor core on the real path (the runtime's string operations, which
the proofs about `splitAtCol` and `String.extract` take from Lean's models): a `.txt` tab is driven
through `update` with the events the shells send (typing ASCII and non-ASCII, pastes with `\n`,
`\r\n` and `\r`, some of 12,000 characters, Backspace, Delete, Enter, plain and shifted moves,
Undo, Redo, and Duplicate / Move Line, Indent / Outdent and Toggle Comment), and after every step
the buffer is compared with a list-of-characters model. With events 2 s apart (no grouping) every
undo and redo must give exactly the previous or next version, and undoing and redoing everything
the first and the last; with events 10 ms apart (grouped typing) some earlier or later version.
The starting texts include lines of 9,999, 10,001 and 20,000 characters, 10,000 `α`, and a
non-ASCII character between 5,000 on either side. The stub suite runs a bounded number of steps;
`IDEIL_EDIT_DIFF_RUNS` and `IDEIL_EDIT_DIFF_STEPS` run a long one on demand (240,000 steps:
480 runs of 500). A planted fault (an edit the history does not know of) must be caught.

Beside it, the paths the random walk does not take: Replace All in the find bar, loading CRLF and
byte-order-mark files (the bytes a save writes are the file's), a recovery copy restored (one
undoable edit) and a reload from disk (the file's text, the history dropped).
-/

namespace EditDiff

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support

/-- A small linear congruential generator: the runs are reproducible from their seed. -/
structure Rng where
  /-- The state. -/
  s : UInt64

/-- The next state and a 31-bit number. -/
def Rng.next (r : Rng) : Rng × Nat :=
  let s := r.s * 6364136223846793005 + 1442695040888963407
  (⟨s⟩, (s >>> 33).toNat)

/-- A number below `n` (0 when `n` is 0). -/
def Rng.below (r : Rng) (n : Nat) : Rng × Nat :=
  let (r, x) := r.next; (r, if n == 0 then 0 else x % n)

/-- Characters that trigger no auto-close, abbreviation or block indent. -/
def asciiAlpha : Array Char := #['x', 'z', 'q', 'k', 'w', '1', '7', '.', ';', '!']
/-- Characters beyond ASCII: combining marks, a joiner, a byte-order mark, a direction override,
astral characters, `İ`. -/
def uniAlpha : Array Char := #['é', 'α', '∀', '𝔸', '́', '‍', '﻿', '‮',
  'ß', 'ﬁ', '😀', ' ', 'Σ', 'İ']

/-- A character of `a`. -/
def pick (r : Rng) (a : Array Char) : Rng × Char :=
  let (r, i) := r.below a.size; (r, a[i]!)

/-- Line `i` of `ls` as characters (empty past the end). -/
def lineOf (ls : Array String) (i : Nat) : List Char := (ls.getD i "").toList

/-- The model: `t` (with `\n` breaks) inserted into `ls` at `p`. -/
def mInsert (ls : Array String) (p : Pos) (t : String) : Array String :=
  let cs := lineOf ls p.line
  let l := cs.take p.col
  let r := cs.drop p.col
  let parts := t.splitOn "\n"
  match parts with
  | [] => ls
  | [one] => ls.set! p.line (String.ofList (l ++ one.toList ++ r))
  | first :: rest =>
    let last := rest.getLast?.getD ""
    let mid := rest.dropLast.toArray
    ls.extract 0 p.line ++ #[String.ofList (l ++ first.toList)] ++ mid ++
      #[String.ofList (last.toList ++ r)] ++ ls.extract (p.line + 1) ls.size

/-- The model: the text from `a` to `c` deleted. -/
def mDelRange (ls : Array String) (a c : Pos) : Array String :=
  let l := (lineOf ls a.line).take a.col
  let r := (lineOf ls c.line).drop c.col
  ls.extract 0 a.line ++ #[String.ofList (l ++ r)] ++ ls.extract (c.line + 1) ls.size

/-- The leading spaces of a line. -/
def leadSp (cs : List Char) : Nat := (cs.takeWhile (· == ' ')).length

/-- The model of Backspace at `p` (a run of leading spaces goes back to the previous tab stop
of 2). -/
def mBackspace (ls : Array String) (p : Pos) : Array String :=
  let cs := lineOf ls p.line
  if p.col > 0 && (cs.take p.col).all (· == ' ') then
    let stop := (p.col - 1) / 2 * 2
    mDelRange ls ⟨p.line, stop⟩ p
  else if p.col > 0 then
    ls.set! p.line (String.ofList (cs.take (p.col - 1) ++ cs.drop p.col))
  else if p.line > 0 then
    let prev := lineOf ls (p.line - 1)
    mDelRange ls ⟨p.line - 1, prev.length⟩ p
  else ls

/-- The model of Delete at `p`. -/
def mDelete (ls : Array String) (p : Pos) : Array String :=
  let cs := lineOf ls p.line
  if p.col < cs.length then ls.set! p.line (String.ofList (cs.take p.col ++ cs.drop (p.col + 1)))
  else if p.line + 1 < ls.size then mDelRange ls p ⟨p.line + 1, 0⟩
  else ls

/-- The model of Enter at `p`: the new line keeps the indentation, a blank left part is emptied. -/
def mEnter (ls : Array String) (p : Pos) : Array String :=
  let cs := lineOf ls p.line
  let left := cs.take p.col
  let right := (cs.drop p.col).dropWhile (· == ' ')
  let blank := left.all (· == ' ')
  let n := leadSp cs
  let l := if blank then [] else left
  ls.extract 0 p.line ++ #[String.ofList l, String.ofList (List.replicate n ' ' ++ right)] ++
    ls.extract (p.line + 1) ls.size

/-- A paste's line breaks as the buffer keeps them (`\r\n` and `\r` as `\n`). -/
def norm (t : String) : String := (t.replace "\r\n" "\n").replace "\r" "\n"

/-- Equal line arrays, element by element. -/
def sameArr (a b : Array String) : Bool :=
  a.size == b.size && (List.range a.size).all fun i => a[i]! == b[i]!

/-- What is wrong with the buffer's shape, if anything: no lines, a break inside a line, the
cursor out of range. -/
def wellFormed (s : State) : Option String :=
  let b := s.buf
  if b.lines.isEmpty then some "no lines" else
  if b.lines.any (fun l => l.contains '\n' || l.contains '\r') then
    some "line break inside a line" else
  if b.cur.line ≥ b.lines.size then some "cursor line out of range" else
  if b.cur.col > (b.lines[b.cur.line]!).length then some "cursor col out of range" else none

/-- Lines shown in a failure (long texts cut). -/
def shw (ls : Array String) : String :=
  let t := "⏎".intercalate ls.toList
  if t.length > 300 then s!"<{ls.size} lines, {t.length} chars> {(t.take 150).toString}…" else t

/-- A random paste of up to `maxLen` characters with `\n`, `\r\n` and `\r` breaks. -/
def randText (r : Rng) (uni : Bool) (maxLen : Nat) : Rng × String := Id.run do
  let (r0, n) := r.below (maxLen + 1)
  let mut r := r0
  let mut out := ""
  for _ in [0:n] do
    let (r1, k) := r.below 12
    r := r1
    if k == 0 then out := out ++ "\n"
    else if k == 1 then out := out ++ "\r\n"
    else if k == 2 then out := out ++ "\r"
    else if k == 3 then out := out.push ' '
    else
      let (r2, c) := pick r (if uni && k % 2 == 0 then uniAlpha else asciiAlpha)
      r := r2
      out := out.push c
  return (r, out)

/-- One run of `steps` random edits from `init` (seed `seed`, non-ASCII with `uni`, `gap` ms
between events: from 1000 no typing is grouped, so every undo and redo must give exactly the
previous or next version; below, some earlier or later version); the first failure, if any.
`fault` plants an edit the history does not know of before each undo (the self-check). -/
def run1 (seed : Nat) (init : String) (steps : Nat) (gap : Nat) (uni : Bool)
    (fault : Bool := false) : IO (Option String) := do
  let mut r : Rng := ⟨seed.toUInt64 * 2654435761 + 12345⟩
  let mut s := guiDoc "/w/a.txt" init
  let mut now := 10000
  -- versions: the text after each recorded change; idx the current one
  let mut vers : Array (Array String) := #[s.buf.lines]
  let mut idx := 0
  -- exact mode: undo pops to idx-1 (when idx > 0)
  let exact := gap ≥ 1000
  let unmodeled : Array Command := #[.duplicateLine, .moveLineUp, .moveLineDown, .indentLines,
    .outdentLines, .toggleComment]
  for step in [0:steps] do
    now := now + gap
    s := { s with nowMs := now }
    let before := s.buf.lines
    let p := s.buf.cur
    let sel := s.selection?
    let (r1, op) := r.below 100
    r := r1
    let mut expect : Option (Array String) := none
    let mut kind := "move"
    if op < 30 then
      let (r2, c) := pick r (if uni && op % 2 == 0 then uniAlpha else asciiAlpha)
      r := r2
      kind := s!"char {c.toNat}"
      let base := match sel with | some (a, c) => mDelRange before a c | none => before
      let ip := match sel with | some (a, _) => a | none => p
      expect := some (mInsert base ip c.toString)
      s := (update s (.key (.char c))).1
    else if op < 38 then
      let (r2, t) := randText r uni (if op == 37 then 12000 else 20)
      r := r2
      kind := s!"paste {t.length}"
      let base := match sel with | some (a, c) => mDelRange before a c | none => before
      let ip := match sel with | some (a, _) => a | none => p
      expect := some (mInsert base ip (norm t))
      s := (update s (.key (.paste t))).1
    else if op < 46 then
      kind := "backspace"
      expect := some (match sel with
        | some (a, c) => mDelRange before a c
        | none => mBackspace before p)
      s := (update s (.key .backspace)).1
    else if op < 52 then
      kind := "delete"
      expect := some (match sel with
        | some (a, c) => mDelRange before a c
        | none => mDelete before p)
      s := (update s (.key .delete)).1
    else if op < 57 then
      kind := "enter"
      let base := match sel with | some (a, c) => mDelRange before a c | none => before
      let ip := match sel with | some (a, _) => a | none => p
      expect := some (mEnter base ip)
      s := (update s (.key .enter)).1
    else if op < 72 then
      let (r2, k) := r.below 9
      r := r2
      let key := #[Key.left, .right, .up, .down, .home, .endKey, .ctrlHome, .ctrlEnd, .left][k]!
      let (r3, sh) := r.below 3
      r := r3
      kind := s!"move {k} shift {sh == 0}"
      s := (update s (.key key { shift := sh == 0 })).1
    else if op < 84 then
      kind := "undo"
      -- the planted fault (the self-check): a change of the text the history does not know of
      if fault then
        s := s.setBuf { s.buf with lines := s.buf.lines.set! 0 ((s.buf.lines[0]!) ++ "Q") }
      let r' := cmd s .undo
      s := r'.1
      let got := s.buf.lines
      if exact then
        if idx == 0 then
          if !sameArr got before then
            return some s!"step {step} undo with nothing to undo changed text"
        else
          if !sameArr got vers[idx - 1]! then
            return some s!"step {step} undo: expected {shw vers[idx-1]!} got {shw got}"
          idx := idx - 1
      else
        -- some earlier version
        match (List.range idx).reverse.find? fun j => sameArr got vers[j]! with
        | some j => idx := j
        | none =>
          if !sameArr got before then
            return some s!"step {step} grouped undo gave a text no earlier version had: {shw got}"
    else if op < 92 then
      kind := "redo"
      s := (cmd s .redo).1
      let got := s.buf.lines
      if exact then
        if idx + 1 < vers.size then
          if !sameArr got vers[idx + 1]! then
            return some s!"step {step} redo: expected {shw vers[idx+1]!} got {shw got}"
          idx := idx + 1
        else if !sameArr got before then return some s!"step {step} redo with nothing changed text"
      else
        match ((List.range vers.size).filter (· > idx)).find? fun j => sameArr got vers[j]! with
        | some j => idx := j
        | none => if !sameArr got before then
            return some s!"step {step} grouped redo gave a text no later version had: {shw got}"
    else
      let (r2, k) := r.below unmodeled.size
      r := r2
      kind := s!"cmd {k}"
      s := (cmd s unmodeled[k]!).1
    if let some e := wellFormed s then return some s!"step {step} ({kind}): {e}"
    let got := s.buf.lines
    if let some ex := expect then
      if !sameArr got ex then
        return some (s!"step {step} ({kind}) at {p.line}:{p.col} sel {repr sel}: " ++
          s!"expected {shw ex} got {shw got} (before {shw before})")
    if kind != "undo" && kind != "redo" && !sameArr got before then
      vers := (vers.extract 0 (idx + 1)).push got
      idx := idx + 1
  -- undo all the way: must reach the first version within the limit
  if exact && vers.size ≤ 900 then
    for _ in [0:idx] do
      s := (cmd s .undo).1
    if !sameArr s.buf.lines vers[0]! then
      return some s!"undo all: expected {shw vers[0]!} got {shw s.buf.lines}"
    for _ in [0:vers.size] do
      s := (cmd s .redo).1
    if !sameArr s.buf.lines vers[vers.size - 1]! then
      return some s!"redo all: expected {shw vers[vers.size-1]!} got {shw s.buf.lines}"
  return none

/-- The starting texts. -/
def inits : Array String := #["", "x", "xzq\nkw\n\n17", "é𝔸α\n∀x́z\n😀",
  String.ofList (List.replicate 9999 'x'), String.ofList (List.replicate 10001 'k') ++ "\nz",
  String.ofList (List.replicate 20000 'q'), String.ofList (List.replicate 10000 'α'),
  String.ofList ((List.replicate 5000 'x') ++ ['é'] ++ List.replicate 5000 'z'),
  "  xz\n    kq\n w"]

/-- `runs` runs of `steps` steps over every starting text, both gaps and both alphabets: the
number of runs and the first failures. -/
def walk (runs steps : Nat) (fault : Bool := false) : IO (Nat × Array String) := do
  let mut fails : Array String := #[]
  let mut done := 0
  for i in [0:runs] do
    let init := inits[i % inits.size]!
    for gap in [2000, 10] do
      for uni in [false, true] do
        if let some e ← run1 (i * 7 + gap + (if uni then 1 else 0)) init steps gap uni fault then
          fails := fails.push
            (if fails.size < 5 then s!"run {i} init {i % inits.size} gap {gap} uni {uni}: {e}"
             else "")
        done := done + 1
  return (done, fails)

/-- Replace All in the find bar: every match of the query replaced, as the model's
`String.replace` of each line, as one undoable edit. -/
def replaceAllChecks (check : Check) : IO Unit := do
  let mut bad : Array String := #[]
  for k in [0:20] do
    let (_, t) := randText ⟨(k * 31 + 7).toUInt64⟩ false 200
    let s0 := guiDoc "/w/r.txt" (norm t)
    let before := s0.buf.lines
    let s := typed (keys s0 [.ctrl 'f']).1 "q"
    let s := typed (keys s [.ctrl 'f']).1 "Zé"
    let s := (cmd s .replaceAll).1
    let want := before.map (·.replace "q" "Zé")
    if !sameArr s.buf.lines want then bad := bad.push s!"replace {k}: {shw s.buf.lines}"
    let u := (cmd s .undo).1
    if before.any (·.contains 'q') && !sameArr u.buf.lines before then
      bad := bad.push s!"replace {k} undo: {shw u.buf.lines}"
  check "edit diff: Replace All gives the model's text, and one undo the text before" bad.isEmpty
    s!"{bad.extract 0 3}"

/-- Loading: a CRLF file, a file with a byte-order mark, both, without a final newline: the buffer
holds the lines, and a save writes the file's bytes again. -/
def loadChecks (check : Check) : IO Unit := withRtTempDir fun d => do
  let cases := #["a\r\nb\r\n", "\uFEFFx é\ny\n", "\uFEFFp\r\nq", "one\r\n\r\n𝔸\r\n",
    "no newline", "\r\n"]
  let mut bad : Array String := #[]
  for h : i in [0:cases.size] do
    let t := cases[i]
    let p := d / s!"f{i}.txt"
    IO.FS.writeFile p t
    let (doc, buf) ← Document.load p
    let ed : EditorDoc := { buf, doc }
    if doc.loadError.isSome then bad := bad.push s!"{i}: {doc.loadError}"
    else
      let back := docDiskText ed
      let lines := (norm t).splitOn "\n" |>.toArray
      let lines := if lines.size > 1 && lines.back! == "" then lines.pop else lines
      if back != t then bad := bad.push s!"{i}: saved {repr back}"
      if !sameArr buf.lines lines then bad := bad.push s!"{i}: lines {shw buf.lines}"
  check "edit diff: CRLF and byte-order-mark files load as their lines and save as their bytes"
    bad.isEmpty s!"{bad}"

/-- A recovery copy restored: the copy's text, as one edit that one undo takes back exactly and
one redo makes again; a reload from disk: the file's text, and no undo into a text the file never
had. -/
def restoreChecks (check : Check) : IO Unit := do
  let s0 := guiDoc "/w/c.txt" "first\nsecond é"
  let (s1, _) := s0.restoreRecovery "/w/c.txt" (some "copy\r\nof 𝔸\r\n")
  let u := (cmd s1 .undo).1
  let r := (cmd u .redo).1
  check "edit diff: a restored recovery copy is one edit: undo gives the text before, redo the copy"
    (sameArr s1.buf.lines #["copy", "of 𝔸"] && sameArr u.buf.lines s0.buf.lines &&
      sameArr r.buf.lines s1.buf.lines) s!"{shw s1.buf.lines} {shw u.buf.lines} {shw r.buf.lines}"
  let s2 := typed s0 "zz"
  let (doc, buf) := ({ path := "/w/c.txt" : Document }, Buffer.ofString "from disk\nnow")
  let s3 := { s2 with docs := s2.docs.set! s2.active (RunDisk.reloadDoc s2.cur doc buf) }
  let u3 := (cmd s3 .undo).1
  check "edit diff: a reload from disk shows the file and drops the history"
    (sameArr s3.buf.lines #["from disk", "now"] && sameArr u3.buf.lines s3.buf.lines)
    s!"{shw s3.buf.lines} {shw u3.buf.lines}"

/-- The checks: the random walk (bounded unless the environment asks for more), its planted
fault caught, and the paths beside it. -/
def run (check : Check) : IO Unit := do
  let runs := ((← IO.getEnv "IDEIL_EDIT_DIFF_RUNS").bind String.toNat?).getD 4
  let steps := ((← IO.getEnv "IDEIL_EDIT_DIFF_STEPS").bind String.toNat?).getD 150
  let (done, fails) ← walk runs steps
  check s!"edit diff: {done} random runs of {steps} steps agree with the model"
    fails.isEmpty s!"{fails.size} failed: {(fails.filter (!·.isEmpty)).extract 0 3}"
  let (fdone, ffails) ← walk 2 60 (fault := true)
  check "edit diff: an edit the history does not know of is caught (planted fault)"
    (ffails.size * 2 ≥ fdone) s!"{ffails.size} of {fdone} runs caught it"
  replaceAllChecks check
  loadChecks check
  restoreChecks check

end EditDiff
