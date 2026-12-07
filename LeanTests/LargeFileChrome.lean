/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.LargeFileKeys
import IdeilGui.Probe

/-!
# Keystrokes in a very large file of declarations, with the chrome a user has

`LargeFileKeys` measures the parity runner's file, 500,001 comment lines: no declaration, so
nothing for the side bar's OUTLINE section, the breadcrumbs or the current-symbol highlight to
show. This module measures a file of 500,001 declarations (`def f<i> : Nat := <i> -- n`, as the
large-file fixture) on the pixel GUI state with the side bar shown and every chrome part on
(the GUI's default), the outline being the file's syntactic one, at its start, at line 100,000,
its middle and line 400,000 and at its end.

1. The keystroke frame at line 400,000 costs at most 2 × the one at line 1 (the current symbol was
   found by a scan of every symbol before it, with a structural comparison, four times a frame).
2. Enter and Backspace in the middle cost at most 2 × a typed character there.
3. A frame adopting the outline's answer costs at most 2 × a keystroke frame (the replaced outline
   of half a million symbols was freed in that frame, about 20 ms).
4. The outline task's answer arrives marked as shared between threads: the frame loop of the test
   build, which keeps each state in a global reference, does not walk its symbols to mark them
   (that cost about 10 ms).
5. The product's frame loop keeps no state for scripts (`IdeilGui.Probe.wanted`); the timing unit
   reports what keeping it costs a keystroke at the end of the file.

Every bound compares two places of the same file measured in the same run, so a loaded machine slows
both alike; a check over its bound is measured up to twice more before it fails.

`IDEIL_LARGE_FILE_CHROME_BENCH=1 ideil-gui-test` prints the phase table only (`bench`;
`IDEIL_LARGE_FILE_CHROME_PROFILE=<line>` types 400 keys on that line instead, for a sampler).
-/

namespace LargeFileChrome

open Ideil.Core Ideil.Term Ideil.UI IdeilGui LargeFileKeys
open LeanTests.Support (Check Span Stamp)

/-- The large-file fixture: `n` declarations, one a line, and an empty last line. -/
def declLines (n : Nat) : Array String :=
  (Array.range n).map (fun i => s!"def f{i} : Nat := {i} -- n") ++ #[""]

/-- The pixel GUI state (1440 × 900 pt, every chrome part and the side bar on, the math preview
on) on one Lean tab of `n` declarations whose outline is its syntactic one, drawn once. -/
def declState (n : Nat) : State :=
  let lines := declLines n
  let s := PixelChromeBase.guiPx 1440 900 (m := { icons := true })
  let d : EditorDoc :=
    ({ buf := Buffer.ofLines lines, doc := { path := "/w/decls.lean" } } : EditorDoc).withLang
  let d := { d with symbols := Outline.symbols .lean lines, symbolsSyn := true,
                    symbolsSynAt := some (d.editGen, 0) }
  let s := { s with docs := #[d], active := 0, mathPreview := State.mathPreviewDefault }
  let s := s.withChrome (some "on")
  let s := { s with prefs := { s.prefs with sidebar := true, chrome := ChromePrefs.all true } }
  let (cols, rows) := PxFrame.gridFor s s.pxGeom.get!
  ({ s with cols, rows }.ensureVisible).prepareFrame

/-- The places measured: line 1, line 100,000, the middle, line 400,000 and the last declaration
(each on its third column, inside the declaration's name). -/
def places (s : State) : List (String × Pos) :=
  let last := s.buf.lines.size - 2
  [("line 1", ⟨0, 5⟩), ("line 100,000", ⟨min last 99999, 5⟩), ("middle", ⟨last / 2, 5⟩),
   ("line 400,000", ⟨min last 399999, 5⟩), ("end", ⟨last, 5⟩)]

/-- One frame of a key `k` (Enter, Backspace) on `s` at `now`, timed as `keyFrame` times a
character. -/
def keyFrameOf (s : State) (now : Nat) (k : Key) : IO (State × Span) := do
  let t0 ← Stamp.now
  let s ← IO.lazyPure fun _ => (update (update s (.tick now)).1 (.key k {})).1
  let s ← IO.lazyPure fun _ => s.prepareFrame
  let h := VM.Hit.Map.of s
  let scr ← IO.lazyPure fun _ => screenOf s h.l
  let t1 ← Stamp.now
  return ({ s with nowMs := now + scr.cells.size % 1 + h.lines.size % 1 }, t0.span t1)

/-- `k` pairs of Enter and Backspace on `s`, 60 ms apart: each frame's time. -/
def enterBackspace (s : State) (k : Nat) : IO (Array Span) := do
  let mut s := s
  let mut out := #[]
  let mut now := s.nowMs + 1000
  for _ in [0:k] do
    for key in [Key.enter, Key.backspace] do
      let (s', t) ← keyFrameOf s now key
      s := s'
      out := out.push t
      now := now + 60
  return out

/-- The resident memory of this process (KiB, `ps`), 0 when it cannot be read. -/
def rssKb : IO Nat := do
  let pid := (← IO.Process.getPID).toNat
  let out ← IO.Process.output { cmd := "ps", args := #["-o", "rss=", "-p", toString pid] }
  return out.stdout.trimAscii.toString.toNat?.getD 0

/-- `s` after the in-process jobs of `cmds` ran (the lexer's catch-up, the outline tasks, the
release of a replaced outline), each waited for and its answer reduced, as the shell would, up to
`rounds` times for the jobs those answers start. -/
partial def withJobs (s : State) (cmds : Array Cmd) (rounds : Nat := 3) : IO State := do
  let mut s := s
  let mut more : Array Cmd := #[]
  for c in cmds do
    if let .io j := c then
      match j with
      | .lexAhead .. | .leanOutline .. | .outlineMerge .. | .releaseSymbols .. =>
        let sh ← runJob {} { st := State.ofDoc {} } j
        for t in sh.jobs do
          if let .ok ev := t.get then
            let (s', cs) := update s ev
            s := s'
            more := more ++ cs
      | _ => pure ()
  if rounds == 0 || more.isEmpty then return s
  withJobs s more (rounds - 1)

/-- Mixed edits on the declarations file (typing, Enter, Backspace, a paste of 100 lines, undo,
redo, far jumps), a frame each, the in-process jobs run once every 23 frames (`withJobs`), with
the resident memory and what the tab keeps (the undo history's steps and the lines they hold, the
redo list, the lexer's change log, its per-line states, the outline) every `every` frames:
`IDEIL_LARGE_FILE_CHROME_MEM=<frames>`. -/
def memBench (frames : Nat) (every : Nat := 500) : IO Unit := do
  IO.println s!"mem: process {(← rssKb) / 1024} MB"
  let lines := declLines 500000
  IO.println s!"mem: lines made {(← rssKb) / 1024} MB ({lines.size})"
  let s0 := declState 500000
  IO.println s!"mem: state drawn {(← rssKb) / 1024} MB"
  let mut s ← withJobs s0 (update s0 (.tick (s0.nowMs + 10))).2
  IO.println s!"mem: catch-up and outline adopted {(← rssKb) / 1024} MB"
  s := at' s ⟨250000, 5⟩
  let mut pending : Array Cmd := #[]
  let mut now := s.nowMs + 1000
  let paste := String.intercalate "\n" ((List.range 100).map fun i => s!"def p{i} : Nat := {i}")
  IO.println s!"mem: start {(← rssKb) / 1024} MB"
  for i in [0:frames] do
    let k : Event := match i % 23 with
      | 0 => .key .enter {}
      | 1 => .key .backspace {}
      | 2 => .key (.paste paste) {}
      | 3 => .key (.ctrl 'z') {}
      | 4 => .key (.ctrl 'y') {}
      | 5 => if i % 2 == 0 then .key .ctrlEnd {} else .key .ctrlHome {}
      | 6 => .key (.char 'g') {}
      | _ => .key (.char 'x') {}
    let (s1, c1) ← IO.lazyPure fun _ => update s (.tick now)
    let (s2, c2) ← IO.lazyPure fun _ => update s1 k
    pending := pending ++ c1 ++ c2
    -- the jobs once a cycle of 23 frames (a scan of 500,001 lines takes about a second here), the
    -- newest of each kind (an older one's answer would be dropped)
    let s' ← if i % 23 != 22 then pure s2 else do
      let kind (c : Cmd) : Nat := match c with
        | .io (.lexAhead ..) => 1 | .io (.leanOutline ..) => 2 | .io (.outlineMerge ..) => 3
        | .io (.releaseSymbols ..) => 4 | _ => 0
      let newest := [1, 2, 3].filterMap fun n => pending.reverse.find? (kind · == n)
      let rel := pending.filter (kind · == 4)
      pending := #[]
      withJobs s2 (newest.toArray ++ rel)
    s := { s'.prepareFrame with nowMs := now }
    now := now + 60
    if (i + 1) % every == 0 then
      let u := s.cur.undo
      let pastLines := u.past.foldl (fun n st => n + st.lines) 0
      let futLines := u.future.foldl (fun n st => n + st.lines) 0
      IO.println s!"mem: {i + 1} frames, {(← rssKb) / 1024} MB; undo {u.past.length} steps \
        ({pastLines} lines), redo {u.future.length} ({futLines} lines), lexer log \
        {s.cur.hl.log.steps.size}, lexer states {s.cur.hl.prov.size}, shown spans \
        {s.cur.hl.vis.size}, symbols {s.cur.symbols.size}, {s.buf.lineCount} lines"

/-- Outline answers adopted one after another, each replacing the symbols of the one before
(whose array and symbols are then freed by the adopting frame): each frame's time. -/
def adoptChain (s : State) (n : Nat) : IO (Array Span) := do
  let mut st := s.modifyDoc fun d => { d with symbolsSynJob := some (77, s.nowMs) }
  let mut out := #[]
  for k in [0:n] do
    let syms ← IO.lazyPure fun _ => Outline.symbols .lean st.buf.lines
    let ((st', cmds), t) ← LeanTests.Support.timeOfPure fun _ =>
      update st (.app (.leanOutline st.doc.path st.cur.editGen (77 + k) syms))
    st := st'
    out := out.push t
    -- the replaced outline goes to a job thread, as the shell sends it
    for c in cmds do
      if let .io j@(.releaseSymbols _) := c then discard <| runJob {} { st := State.ofDoc {} } j
    st := st.modifyDoc fun d => { d with symbolsSynJob := some (78 + k, s.nowMs) }
  return out

/-- The state of each frame kept in a global reference, as the test build's frame loop keeps it
for its scripts (`IdeilGui.Probe.record`). -/
initialize keptState : IO.Ref (Option State) ← IO.mkRef none

/-- `k` keystrokes on `s`, 60 ms apart, each frame's time (`keyFrame`'s phases) with the time of
keeping the frame's state in `keptState` after it when `keep`: the frame loop's cost with and
without `IdeilGui.Probe.record`. -/
def keysKept (s : State) (k : Nat) (keep : Bool) : IO (Array Span) := do
  let mut s := s
  let mut out := #[]
  let mut now := s.nowMs + 1000
  for _ in [0:k] do
    let (s', ph) ← keyFrame s now
    let (_, t) ← LeanTests.Support.timeOf (if keep then keptState.set (some s') else pure ())
    out := out.push (ph.total + t)
    s := s'
    now := now + 60
  keptState.set none
  return out

/-- Keystrokes at the end of the declarations file with and without each frame's state kept in a
global reference: the medians (µs), for the bench and the timing unit's report. -/
def keptReport (s : State) : IO LeanTests.Support.Note := do
  let e := at' s ⟨s.buf.lines.size - 2, 5⟩
  let a ← keysKept e 20 false
  let b ← keysKept e 20 true
  return note!"a keystroke at the end {(median a).usText} µs; with the state kept in a global \
    reference after each frame, as the test build's frame loop keeps it, {(median b).usText} µs"

/-- Prints the phase table of the declarations file (`IDEIL_LARGE_FILE_CHROME_MEM=<frames>`: the
memory over
mixed edits instead, `memBench`). -/
def bench : IO Unit := do
  if let some n := (← IO.getEnv "IDEIL_LARGE_FILE_CHROME_MEM").bind String.toNat? then
    memBench n
    return
  -- `IDEIL_LARGE_FILE_CHROME_PROFILE=<line>`: 400 keys typed on that line (1-based), for a sampler
  -- attached from
  -- outside
  if let some l := (← IO.getEnv "IDEIL_LARGE_FILE_CHROME_PROFILE").bind String.toNat? then
    let s := declState 500000
    LeanTests.Support.say
      (report s!"500,001 declarations, line {l}, 400 keys" (← keys s ⟨l - 1, 5⟩ 400))
    return
  let s := declState 500000
  for (w, p) in places s do
    LeanTests.Support.say (report s!"500,001 declarations, {w}" (← keys s p 20))
  let mid := at' s ⟨250000, 5⟩
  let eb ← enterBackspace mid 10
  LeanTests.Support.say note!"Enter / Backspace in the middle: median {(median eb).usText} µs, \
    max {(maxOf eb).usText} µs"
  let os := (← adoptChain mid 6).extract 1 6
  LeanTests.Support.say note!"frames adopting the outline's answers: {os.map (·.usText)} µs"
  LeanTests.Support.say note!"frames kept for scripts: {← keptReport s}"

/-- 1. Keystrokes at line 400,000 against keystrokes at line 1: the whole frame and the screen with
the targets at most 1.5 × (both grew with the symbols before the caret). -/
def placeChecks (check : Check) (s : State) : IO Unit := do
  let (first, far) := (at' s ⟨0, 5⟩, at' s ⟨399999, 5⟩)
  let m ← LeanTests.Support.measureTwice do
    let a ← keysOn first 12
    let b ← keysOn far 20
    let c ← keysOn first 12
    let near := a ++ c
    let tot (ps : Array Phases) := median (ps.map Phases.total)
    let scr (ps : Array Phases) := median (ps.map fun p => p.screen + p.targets)
    return { bounds := #[
               ("large file of declarations: a keystroke at line 400,000 costs at most 1.5 × one \
                 at line 1 (the current symbol is not searched from the first symbol)",
                 2 * tot b, 3 * tot near),
               ("large file of declarations: the screen and the targets of a keystroke at line \
                 400,000 cost at most 1.5 × those at line 1", 2 * scr b, 3 * scr near)]
             detail := note!"{report "line 400,000" b}; {report "line 1" near}" }
  LeanTests.Support.say note!"declarations, keystrokes by line: {m.detail}"
  m.report check

/-- 2. Enter and Backspace in the middle against typed characters there: at most 2 ×. -/
def lineChecks (check : Check) (s : State) : IO Unit := do
  let mid := at' s ⟨250000, 5⟩
  let m ← LeanTests.Support.measureTwice do
    let a ← keysOn mid 10
    let eb ← enterBackspace mid 6
    let c ← keysOn mid 10
    let k := median ((a ++ c).map Phases.total)
    return { bounds := #[("large file of declarations: Enter and Backspace in the middle cost at \
               most 2 × a typed character there", median eb, 2 * k)]
             detail := note!"Enter / Backspace median {(median eb).usText} µs, a character \
               {k.usText} µs" }
  LeanTests.Support.say note!"declarations, Enter and Backspace in the middle: {m.detail}"
  m.report check

/-- 3. The frames adopting outline answers one after another (each replacing the outline before it,
which only the state held) against a keystroke frame: at most 2 × (freeing the replaced half a
million symbols is done on a job thread, not in the frame). -/
def outlineChecks (check : Check) (s : State) : IO Unit := do
  let mid := at' s ⟨250000, 5⟩
  let m ← LeanTests.Support.measureTwice do
    let a ← keysOn mid 10
    -- the first adoption replaces the outline `mid` still holds: not counted
    let os := (← adoptChain mid 6).extract 1 6
    let k := median (a.map Phases.total)
    return { bounds := #[("large file of declarations: a frame adopting the outline's answer (the \
               replaced outline freed elsewhere) costs at most 2 × a keystroke frame", median os,
               2 * k)]
             detail := note!"adoption frames {os.map (·.usText)} µs, a keystroke {k.usText} µs" }
  LeanTests.Support.say note!"declarations, the outline's answers adopted: {m.detail}"
  m.report check

/-- A global reference, as the frame loop's `IdeilGui.Probe` keeps every state it draws. -/
initialize probeLike : IO.Ref (Array UISymbol) ← IO.mkRef #[]

/-- 4. The outline task's answer comes marked as shared between threads (`App.sharedHere`): storing
it in a global reference, as the frame loop stores each state, costs at most a fifth of storing an
outline computed on this thread (whose half a million symbols are walked and marked then). -/
def sharedChecks (check : Check) : IO Unit := do
  let lines := declLines 500000
  let m ← LeanTests.Support.measureTwice do
    let sh ← runJob {} { st := State.ofDoc {} } (.leanOutline "/w/decls.lean" 1 1 lines)
    let ans ← match sh.jobs.back? with
      | some t => pure (match t.get with
          | .ok (.app (.leanOutline _ _ _ ss)) => ss
          | _ => #[])
      | none => pure #[]
    let (_, theirs) ← LeanTests.Support.timeOf (probeLike.set ans)
    probeLike.set #[]
    let own ← IO.lazyPure fun _ => Outline.symbols .lean lines
    let (_, mine) ← LeanTests.Support.timeOf (probeLike.set own)
    probeLike.set #[]
    return { bounds := #[("large file of declarations: the outline task's answer arrives marked as \
               shared, so the frame that keeps it does not walk its symbols", 5 * theirs, mine)]
             states := #[("large file of declarations: the outline task's answer has the symbols \
               of a scan made here", ans.size == own.size)]
             detail := note!"the task's answer stored in {theirs.usText} µs, one made here in \
               {mine.usText} µs" }
  LeanTests.Support.say note!"declarations, the outline answer's marking: {m.detail}"
  m.report check

/-- The per-line caches' splices done in place (`Chars.insertAfter`, `Chars.deleteAt`) and the
buffer's line splits and joins done with one copy (`Buffer.backspace`, `Buffer.delete`,
`Indent.insertNewline`) give what the copying versions gave, on every place of short arrays. -/
def spliceChecks (check : Check) : IO Unit := do
  let refIns (a : Array Nat) (ln k : Nat) : Array Nat :=
    let p := min (ln + 1) a.size
    a.extract 0 p ++ Array.replicate k 99 ++ a.extract p a.size
  let refDel (a : Array Nat) (ln k : Nat) : Array Nat :=
    let p := min (ln + 1) a.size
    a.extract 0 p ++ a.extract (p + k) a.size
  let mut bad : Array String := #[]
  for n in [0:7] do
    let a := Array.range n
    for ln in [0:n + 2] do
      for k in [0:5] do
        if Ideil.Lang.Chars.insertAfter a ln k 99 != refIns a ln k then
          bad := bad.push s!"insert n={n} ln={ln} k={k}"
        if Ideil.Lang.Chars.deleteAt a ln k != refDel a ln k then
          bad := bad.push s!"delete n={n} ln={ln} k={k}"
  check "per-line caches: the in-place insert and delete give the copying versions' arrays"
    bad.isEmpty s!"{bad}"
  let lines := #["def a := 1", "  have h := 2", "", "theorem t : True := by", "  trivial"]
  let mut bufBad : Array String := #[]
  for l in [0:lines.size] do
    for c in [0:(lines[l]!.length + 1)] do
      let b := (Buffer.ofLines lines).setCursor ⟨l, c⟩
      let nl := Ideil.Edit.Indent.insertNewline b
      let left := String.ofList (lines[l]!.toList.take c)
      if nl.lines.size != lines.size + 1 || nl.lines.extract 0 l != lines.extract 0 l ||
          nl.lines.extract (l + 2) nl.lines.size != lines.extract (l + 1) lines.size ||
          !(nl.lines[l]! == left || (nl.lines[l]! == "" && left.all (· == ' '))) then
        bufBad := bufBad.push s!"Enter at {l}:{c}: {nl.lines}"
      let bs := b.backspace
      if c == 0 && l > 0 then
        if bs.lines != (lines.extract 0 (l - 1)).push (lines[l - 1]! ++ lines[l]!) ++
            lines.extract (l + 1) lines.size || bs.cur != ⟨l - 1, lines[l - 1]!.length⟩ then
          bufBad := bufBad.push s!"Backspace at {l}:0: {bs.lines}"
      let dl := b.delete
      if c == lines[l]!.length && l + 1 < lines.size then
        if dl.lines != (lines.extract 0 l).push (lines[l]! ++ lines[l + 1]!) ++
            lines.extract (l + 2) lines.size || dl.cur != ⟨l, c⟩ then
          bufBad := bufBad.push s!"Delete at {l}:{c}: {dl.lines}"
  check "buffer: Enter, Backspace at a line start and Delete at a line end split and join lines as \
    before (one copy of the line array)" bufBad.isEmpty s!"{bufBad}"

/-- 5. The product keeps no frame (`IdeilGui.Probe.wanted` is false without the test build's hook
table, true with one): the frame loop then neither marks each new state as shared nor holds the
state the next edit changes (`keysKept` measures what that cost). -/
def probeChecks (check : Check) : IO Unit := do
  let saved ← Ideil.Rt.TestHooks.table.get
  Ideil.Rt.TestHooks.table.set none
  let product ← IdeilGui.Probe.wanted
  Ideil.Rt.TestHooks.table.set (some { read := fun _ => pure none, names := #[] })
  let test ← IdeilGui.Probe.wanted
  Ideil.Rt.TestHooks.table.set saved
  check "frame loop: the product keeps no presented frame for scripts, the test build keeps each"
    (!product && test) s!"product {product}, test build {test}"

/-- The checks of this module that measure nothing (`spliceChecks`, `probeChecks`). -/
def run (check : Check) : IO Unit := do
  spliceChecks check
  probeChecks check

/-- Runs the checks of this module (one timing unit: each bounds one measured time by another of
the same run). -/
def timing (check : Check) : IO Unit := do
  let t0 ← Stamp.now
  let s := declState 500000
  placeChecks check s
  lineChecks check s
  outlineChecks check s
  sharedChecks check
  LeanTests.Support.say note!"declarations, frames kept for scripts: {← keptReport s}"
  LeanTests.Support.say note!"large file of declarations checks: {(← t0.elapsed).msText} ms"

end LargeFileChrome
