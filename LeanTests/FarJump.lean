/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.LargeFileKeys

/-!
# Far jumps in very large files

A jump far down a very large file (C-End, Go to Line, the scroll bar pressed and dragged far
down) on the pixel GUI state of `LargeFileKeys` (the parity runner's file of 500,001 lines, the VS
Code chrome, the math preview on). The frame after the jump lexes at most a budget of lines itself
and shows the lines past the exact states from a guessed window; a task (`LexAhead.run`) lexes the
rest and the reducer adopts its answer (`RunLexAhead`).

1. The far-jump frame (the reducer, `prepareFrame`, the hit map and the composed screen) in
   500,001 lines at most 4 × the same jump in 5,001 lines, for each kind of jump, measured
   interleaved; and the catch-up's answer, once adopted, makes every line's state exact.
2. No stale colours: a frame drawn before the catch-up shows no colours of an earlier version of
   the text (a comment opened near the top and deleted again leaves no comment colours far down),
   and the catch-up answered for an older version is rebased onto the current text, not adopted.
3. The engine outline of a large file is merged with the syntactic one in a task: the reducer's
   step for the engine's answer at most 4 × a small file's, and the task's rows the synchronous
   merge's.

`IDEIL_FAR_JUMP_BENCH=1 ideil-gui-test` prints the far-jump table, the catch-up's time and, with
`IDEIL_FAR_JUMP_CORPUS=<dir>`, how often a guessed window's start state differs from the exact one
over the Lean files of that folder, for several look-back distances (`bench`).
-/

namespace FarJump

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check Span Stamp)
open LargeFileKeys (bigState median)

/-- The far jumps the checks measure. -/
inductive Jump where
  /-- C-End: the caret to the end, the view after it. -/
  | cEnd
  /-- Go to Line: the caret to the line three quarters down, centred. -/
  | goLine
  /-- A press on the scroll bar's thumb dragged nine tenths down its track (the reducer's scroll bar
  path, `State.scrollbarMouse`: `Scrollbar.topFor`, `setScrollTop`, `lineAtRow`), released there:
  the view nine tenths down, the caret where it was. -/
  | thumb
deriving Repr, BEq, Inhabited

/-- The jump's name in the checks. -/
def Jump.name : Jump → String
  | .cEnd => "C-End"
  | .goLine => "Go to Line"
  | .thumb => "a press on the scroll bar dragged far down"

/-- What the jump does to `s` (the reducer's steps for it; the thumb's press, drag and release at
the editor's scroll bar as cells, as the GUI shell hands them over; `s` itself when the editor shows
no scroll bar). -/
def Jump.apply (j : Jump) (s : State) : State :=
  let n := s.buf.lines.size
  match j with
  | .cEnd => (update s (.key .endKey { ctrl := true })).1
  | .goLine => (s.jumpTo ⟨n * 3 / 4, 0⟩).1
  | .thumb =>
    match s.scrollThumbs.find? (·.1 == .editor) with
    | some (_, r, off, _) =>
      let press : Mouse := { kind := .press, button := .left, col := r.x, row := r.y + off }
      let to := { press with kind := .drag, row := r.y + r.h * 9 / 10 }
      let s := (update s (.mouse press)).1
      let s := (update s (.mouse to)).1
      (update s (.mouse { to with kind := .release })).1
    | none => s

/-- The frame of jump `j` from `s`: the state after it and its time (ns), the reducer's step,
`prepareFrame`, the hit map and the composed screen. -/
def jumpFrame (s : State) (j : Jump) : IO (State × Span) := do
  let t0 ← Stamp.now
  let s ← IO.lazyPure fun _ => (j.apply s).prepareFrame
  let h := VM.Hit.Map.of s
  let scr ← IO.lazyPure fun _ => screenOf s h.l
  let t1 ← Stamp.now
  return ({ s with nowMs := s.nowMs + scr.cells.size % 1 }, t0.span t1)

/-- The median time of jump `j` from `s` over `k` tries (each from `s`). -/
def jumpTimes (s : State) (j : Jump) (k : Nat) : IO Span := do
  let mut ts := #[]
  for _ in [0:k] do
    ts := ts.push (← jumpFrame s j).2
  return median ts

/-- The catch-up the frame after a jump asks for, run here as the task runs it, and its answer
applied by the reducer: the state after it, the next jobs (a rebase), and the task's time. -/
def catchUp (s : State) : IO (State × Array AppJob × Span) := do
  let (s, jobs) := RunLexAhead.kick s
  let mut s := s
  let mut next := #[]
  let mut t := Span.zero
  for j in jobs do
    if let .lexAhead p seed := j then
      let (a, dt) ← LeanTests.Support.timeOfPure fun _ => LexAhead.run seed
      t := t + dt
      let (s', cs) := RunLexAhead.answer s p a
      s := s'
      next := next ++ cs.filterMap fun | .io j => some j | _ => none
  return (s, next, t)

/-- The visible lines' frame spans of the active tab, against those of the exact states
(`Scan.Cache.build`): the first line that differs, if any. -/
def staleLine? (s : State) : Option Nat := Id.run do
  let d := s.cur
  let built := Ideil.Lang.Scan.Cache.build d.lang d.buf.lines
  for r in [0:d.hl.vis.size] do
    let l := d.hl.visFrom + r
    let want := (Ideil.Lang.Scan.scanLine d.lang (built.starts.getD l default) d.buf.lines[l]!).1
    if d.hl.spansFor? l != some want then return some l
  return none

/-- Prints the far-jump table for the parity file and a small one, the catch-up's time, and the
guess statistics of `IDEIL_FAR_JUMP_CORPUS`. -/
def bench : IO Unit := do
  for n in [5000, 500000] do
    let s := bigState n
    for j in [Jump.cEnd, .goLine, .thumb] do
      LeanTests.Support.say note!"{n} lines, {j.name}: {(← jumpTimes s j 5).usText} µs median of 5"
    let (s1, _) ← jumpFrame s .cEnd
    let (s2, _, t) ← catchUp s1
    LeanTests.Support.say note!"{n} lines: the catch-up task {t.msText} ms"
    -- keystrokes at the end before the catch-up's answer and after it
    let p : Pos := ⟨s1.buf.lines.size - 2, 0⟩
    LeanTests.Support.say (LargeFileKeys.report s!"{n} lines, keys at the end before the catch-up"
      (← LargeFileKeys.keysOn (s1.setBuf (s1.buf.setCursor p)).prepareFrame 20))
    LeanTests.Support.say (LargeFileKeys.report s!"{n} lines, keys at the end after the catch-up"
      (← LargeFileKeys.keysOn (s2.setBuf (s2.buf.setCursor p)).prepareFrame 20))
  if let some dir ← IO.getEnv "IDEIL_FAR_JUMP_CORPUS" then guessStats dir

where
  /-- For each look-back distance, the share of sampled lines whose guessed start state (lexed
  from the first state that many lines above) differs from the exact one, over the `.lean` files
  under `dir` (`.lake` skipped). -/
  guessStats (dir : System.FilePath) : IO Unit := do
    let files := (← dir.walkDir fun p => pure (p.fileName != some ".lake")).filter
      (·.extension == some "lean")
    let ws := #[0, 50, 200, 500, 1000, 2000]
    let mut wrong : Array Nat := ws.map fun _ => 0
    let mut samples := 0
    let mut lines := 0
    for f in files do
      let some text ← (some <$> IO.FS.readFile f).catchExceptions fun _ => pure none | continue
      let ls := (Buffer.ofString text).lines
      lines := lines + ls.size
      let built := Ideil.Lang.Scan.Cache.build .lean ls
      let mut l := 37
      while l < ls.size do
        samples := samples + 1
        for h : k in [0:ws.size] do
          let w0 := l - min l ws[k]
          let mut st := Ideil.Lang.Scan.initState .lean
          for i in [w0:l] do st := (Ideil.Lang.Scan.scanLine .lean st ls[i]!).2
          if st != built.starts[l]! then wrong := wrong.modify k (· + 1)
        l := l + 97
    IO.println s!"guessed window start states: {files.size} files, {lines} lines, \
      {samples} sampled lines"
    for h : k in [0:ws.size] do
      IO.println s!"  look-back {ws[k]} lines: {wrong[k]!} wrong \
        ({wrong[k]! * 10000 / max 1 samples / 100}.{wrong[k]! * 10000 / max 1 samples % 100} %)"

/-- 1. Each far jump in the large file against the same jump in the small file, and the catch-up
after C-End in the large file. -/
def jumpChecks (check : Check) (small big : State) : IO Unit := do
  let mut table : Array LeanTests.Support.Note := #[]
  for j in [Jump.cEnd, .goLine, .thumb] do
    let m ← LeanTests.Support.measureTwice do
      let a ← jumpTimes small j 3
      let b ← jumpTimes big j 5
      let c ← jumpTimes small j 3
      let sm := median #[a, c, Span.least #[a, c]]
      return { bounds := #[(s!"far jump: the frame after {j.name} in 500,001 lines at most 4 × the \
                 same jump in 5,001 lines", b, 4 * sm)]
               detail := note!"{j.name}: 500,001 lines {b.usText} µs, 5,001 lines {sm.usText} µs" }
    table := table.push m.detail
    m.report check
  LeanTests.Support.say note!"far jumps: {LeanTests.Support.Note.join "; " table}"
  -- the scroll bar's jump is the press path's own: the view lands nine tenths down
  let t := Jump.thumb.apply big
  check "far jump: the scroll bar's thumb pressed and dragged nine tenths down moves the view there"
    (t.scrollLine * 10 ≥ big.buf.lines.size * 8 && t.buf.cursor == big.buf.cursor &&
      t.drag.isNone) s!"line {t.scrollLine} of {big.buf.lines.size}"
  -- the frame after C-End showed guessed lines and asks for the catch-up; its answer is adopted
  let (s1, _) ← jumpFrame big .cEnd
  let lexed := s1.cur.hl.lastLexed
  let (s2, next, t) ← catchUp s1
  let s3 := s2.prepareFrame
  let d := s3.cur
  LeanTests.Support.say
    note!"far jump: the frame lexed {lexed} lines; the catch-up task {t.msText} ms"
  check "far jump: the frame lexes at most its budget and the guessed window"
    (s1.cur.hl.wants && lexed ≤ s1.cur.hl.far.budget + s1.cur.hl.far.lookback + 200 &&
      s1.cur.hl.valid < 1000) s!"lexed {lexed}, valid {s1.cur.hl.valid}"
  check "far jump: the catch-up's answer makes every line's state and the math spans exact"
    (next.isEmpty && d.hl.valid == d.buf.lines.size && !d.hl.wants && d.lexAhead?.isNone &&
      d.math.valid == d.buf.lines.size && d.hl.prov.isEmpty)
    s!"valid {d.hl.valid} of {d.buf.lines.size}, math {d.math.valid}, next {next.size}"

/-- A Lean text of `n` code lines whose line 3 opens a block comment that is never closed. -/
def openedComment (n : Nat) : Array String :=
  #["import Foo", "", "def a := 1", "/- an opened comment"] ++
    (Array.range n).map fun i => s!"def x{i} : Nat := {i} -- a line comment"

/-- 2. No stale colours before the catch-up, and an answer for an older text rebased. -/
def staleChecks (check : Check) : IO Unit := do
  let far : FarLex := { budget := 100, lookback := 20, mathLookback := 10, windowMax := 400 }
  let d : EditorDoc :=
    ({ buf := Buffer.ofLines (openedComment 3000), doc := { path := "/w/stale.lean" } } :
      EditorDoc).withLang
  let s := PixelChromeBase.guiPx 1440 900 (m := { icons := true })
  let s := { s with docs := #[{ d with hl := { d.hl with far } }], active := 0,
                    mathPreview := State.mathPreviewDefault }
  let s := s.withChrome (some "on")
  let (cols, rows) := PxFrame.gridFor s s.pxGeom.get!
  let s := { s with cols, rows }.ensureVisible.prepareFrame
  -- every line exact in the comment's version: the jump to the end, then the catch-up
  let (s, _, _) ← catchUp (Jump.cEnd.apply s).prepareFrame
  let s := s.prepareFrame
  let commentFar := s.cur.hl.startState (s.buf.lines.size - 2) matches .lean (.blockComment ..)
  -- back to the top, the comment's opener deleted: the lines far down are code again
  let s := ((update s (.key .home { ctrl := true })).1).prepareFrame
  let s := (s.setBuf (s.buf.setCursor ⟨3, 0⟩)).edit (·.deleteRange ⟨3, 0⟩ ⟨3, 2⟩) |>.1
  let s := s.prepareFrame
  -- the jump: drawn before any catch-up
  let s := (Jump.cEnd.apply s).prepareFrame
  let hl := s.cur.hl
  let comments := (Array.range hl.vis.size).foldl (init := 0) fun k r =>
    k + ((hl.spansFor? (hl.visFrom + r)).getD #[]).foldl (init := 0) fun k sp =>
      if sp.kind == .comment && sp.start == 0 then k + 1 else k
  check "far jump: a frame drawn before the catch-up shows no colours of an earlier text"
    (commentFar && hl.wants && hl.valid < s.buf.lines.size - 100 && comments == 0 &&
      staleLine? s == none)
    s!"comment far down before: {commentFar}, valid {hl.valid}, comment lines shown {comments}, \
      first wrong line {staleLine? s}"
  -- the catch-up answered for this text, an edit before its answer: rebased, then adopted
  let (s, jobs) := RunLexAhead.kick s
  let seed? := jobs.findSome? fun | .lexAhead _ sd => some sd | _ => none
  let s := (s.edit (·.insertText "-- typed")).1
  let s := s.prepareFrame
  match seed? with
  | none => check "far jump: the catch-up is asked for after a guessed frame" false ""
  | some seed =>
    let (s, cs) := RunLexAhead.answer s "/w/stale.lean" (LexAhead.run seed)
    let rebased := cs.filterMap fun | .io (.lexAhead _ sd) => some sd | _ => none
    let notAdopted := s.cur.hl.valid < s.buf.lines.size
    let s := match rebased[0]? with
      | some sd => (RunLexAhead.answer s "/w/stale.lean" (LexAhead.run sd)).1
      | none => s
    let s := s.prepareFrame
    check "far jump: an answer for an older text is rebased onto the current one, then adopted"
      (notAdopted && rebased.size == 1 && s.cur.hl.valid == s.buf.lines.size &&
        staleLine? s == none)
      s!"rebased {rebased.size}, valid {s.cur.hl.valid}, first wrong line {staleLine? s}"

/-- 3. The engine outline of a large file: merged in a task. -/
def outlineChecks (check : Check) (small big : State) : IO Unit := do
  let answer (s : State) : IO (State × Array Cmd × Span) := do
    let s := s.navRequest .symbols (auto := true)
    let eng := #[({ name := "t", kind := "declaration", depth := 0,
                    range := (⟨s.buf.lines.size - 2, 0⟩, ⟨s.buf.lines.size - 2, 10⟩),
                    selection := (⟨s.buf.lines.size - 2, 8⟩, ⟨s.buf.lines.size - 2, 9⟩) } :
                  UISymbol)]
    let ((s, cs), t) ← LeanTests.Support.timeOfPure fun _ =>
      s.handleAnswer (.symbols s.navReqId eng)
    return ({ s with nowMs := s.nowMs + cs.size % 1 }, cs, t)
  let m ← LeanTests.Support.measureTwice do
    let (_, _, tS) ← answer small
    let (_, _, tB) ← answer big
    let (_, _, tS2) ← answer small
    let tS := Span.least #[tS, tS2]
    return { bounds := #[("large file: the reducer's step for the engine outline of 500,001 lines \
               at most 4 × 5,001 lines' (the merge in a task)", tB, 4 * tS + .ofMs 1)]
             detail := note!"500,001 lines {tB.usText} µs, 5,001 lines {tS.usText} µs" }
  LeanTests.Support.say note!"engine outline answer: {m.detail}"
  m.report check
  let (s, cs, _) ← answer big
  let job := cs.findSome? fun
    | .io (.outlineMerge p _ j eng syn? cur lines) => some (p, j, eng, syn?, cur, lines)
    | _ => none
  match job with
  | none => check "large file: the engine outline merge is a task" false s!"{cs.size} commands"
  | some (p, j, eng, syn?, cur, lines) =>
    let rows := Outline.engineMerge eng syn? cur lines
    let s := s.outlineMergeAnswer p j rows
    let want := State.engineOutline { s.cur with symbolsSyn := false } 0 eng
    check "large file: the engine outline merge is a task, its rows the synchronous merge's"
      (s.cur.symbols.map (·.name) == want.map (·.name) && !s.cur.symbolsSyn &&
        s.cur.outlineMerge?.isNone) s!"{s.cur.symbols.size} rows, want {want.size}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let t0 ← Stamp.now
  let (small, big) := (bigState 5000, bigState 500000)
  jumpChecks check small big
  staleChecks check
  outlineChecks check small big
  LeanTests.Support.say note!"far jump checks: {(← t0.elapsed).msText} ms"

/-- `LargeFileKeys.timing`, then `run`: the large-file checks in one call of the GUI test binary;
most bound a time against the small file's, so this is one timing unit (the timing stage of
`scripts/qa.sh` runs it). -/
def timingWithKeys (check : Check) : IO Unit := do
  LargeFileKeys.timing check
  run check

/-- With `IDEIL_LARGE_FILE_BENCH=1` or `IDEIL_FAR_JUMP_BENCH=1`, prints that table and answers
true (the test binary then stops); false otherwise. -/
def benchesAsked : IO Bool := do
  if (← IO.getEnv "IDEIL_LARGE_FILE_BENCH") == some "1" then LargeFileKeys.bench; return true
  if (← IO.getEnv "IDEIL_FAR_JUMP_BENCH") == some "1" then bench; return true
  return false

end FarJump
