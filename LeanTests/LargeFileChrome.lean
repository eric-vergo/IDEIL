/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.LargeFileKeys

/-!
# Keystrokes in a very large file of declarations, with the chrome a user has

`LargeFileKeys` measures the parity runner's file, 500,001 comment lines: no declaration, so
nothing for the side bar's OUTLINE section, the breadcrumbs or the current-symbol highlight to
show. This module measures a file of 500,001 declarations (`def f<i> : Nat := <i> -- n`, as the
QA pass's file) on the pixel GUI state with the side bar shown and every chrome part on (the GUI's
default), the outline being the file's syntactic one, at its start, at line 100,000, its middle and
line 400,000 and at its end.

1. The keystroke frame at line 400,000 costs at most 2 × the one at line 1 (the current symbol was
   found by a scan of every symbol before it, with a structural comparison, four times a frame).
2. Enter and Backspace in the middle cost at most 2 × a typed character there.
3. The frame after the outline's answer for the edited text is adopted costs at most 2 × a
   keystroke frame.

Every bound compares two places of the same file measured in the same run, so a loaded machine slows
both alike; a check over its bound is measured up to twice more before it fails.

`IDEIL_LARGE_FILE_CHROME_BENCH=1 ideil-gui-test` prints the phase table only (`bench`).
-/

namespace LargeFileChrome

open Ideil.Core Ideil.Term Ideil.UI IdeilGui LargeFileKeys
open LeanTests.Support (Check)

/-- The QA pass's file: `n` declarations, one a line, and an empty last line. -/
def declLines (n : Nat) : Array String :=
  (Array.range n).map (fun i => s!"def f{i} : Nat := {i} -- n") ++ #[""]

/-- The pixel GUI state (1440 × 900 pt, every chrome part and the side bar on, the math preview
on) on one Lean tab of `n` declarations whose outline is its syntactic one, drawn once. -/
def declState (n : Nat) : State :=
  let lines := declLines n
  let s := V1Pixel.guiPx 1440 900 (m := { icons := true })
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
def keyFrameOf (s : State) (now : Nat) (k : Key) : IO (State × Nat) := do
  let t0 ← IO.monoNanosNow
  let s ← IO.lazyPure fun _ => (update (update s (.tick now)).1 (.key k {})).1
  let s ← IO.lazyPure fun _ => s.prepareFrame
  let h := VM.Hit.Map.of s
  let scr ← IO.lazyPure fun _ => screenOf s h.l
  let t1 ← IO.monoNanosNow
  return ({ s with nowMs := now + scr.cells.size % 1 + h.lines.size % 1 }, t1 - t0)

/-- `k` pairs of Enter and Backspace on `s`, 60 ms apart: each frame's time. -/
def enterBackspace (s : State) (k : Nat) : IO (Array Nat) := do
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

/-- `s` after one typed character, and the syntactic outline of its text (the answer the outline
task would bring). -/
def afterKey (s : State) : IO (State × Array UISymbol) := do
  let (s, _) ← keyFrame s (s.nowMs + 1000)
  return (s, Outline.symbols .lean s.buf.lines)

/-- The frame that adopts the outline's answer `syms` for the current text of `s`
(`outlineAnswer`): its time. -/
def outlineFrame (s : State) (syms : Array UISymbol) : IO Nat := do
  let s := s.modifyDoc fun d => { d with symbolsSynJob := some (77, s.nowMs) }
  let t0 ← IO.monoNanosNow
  let s ← IO.lazyPure fun _ => (update s (.app (.leanOutline s.doc.path s.cur.editGen 77 syms))).1
  let s ← IO.lazyPure fun _ => s.prepareFrame
  let h := VM.Hit.Map.of s
  let scr ← IO.lazyPure fun _ => screenOf s h.l
  let t1 ← IO.monoNanosNow
  return t1 - t0 + scr.cells.size % 1

/-- Prints the phase table of the declarations file. -/
def bench : IO Unit := do
  let s := declState 500000
  for (w, p) in places s do
    IO.println (report s!"500,001 declarations, {w}" (← keys s p 20))
  let mid := at' s ⟨250000, 5⟩
  let eb ← enterBackspace mid 10
  IO.println s!"Enter / Backspace in the middle: median {median eb / 1000} µs, \
    max {maxOf eb / 1000} µs"
  let (ms, syms) ← afterKey mid
  let mut os := #[]
  for _ in [0:5] do os := os.push (← outlineFrame ms syms)
  IO.println s!"the frame adopting the outline's answer: median {median os / 1000} µs"

/-- 1. Keystrokes at line 400,000 against keystrokes at line 1: the whole frame and the screen with
the targets at most 1.5 × (both grew with the symbols before the caret). -/
def placeChecks (check : Check) (s : State) : IO Unit := do
  let (first, far) := (at' s ⟨0, 5⟩, at' s ⟨399999, 5⟩)
  let (ok, d) ← twice do
    let a ← keysOn first 12
    let b ← keysOn far 20
    let c ← keysOn first 12
    let near := a ++ c
    let tot (ps : Array Phases) := median (ps.map Phases.total)
    let scr (ps : Array Phases) := median (ps.map fun p => p.screen + p.targets)
    return (2 * tot b ≤ 3 * tot near && 2 * scr b ≤ 3 * scr near,
      s!"{report "line 400,000" b}; {report "line 1" near}")
  IO.println s!"declarations, keystrokes by line: {d}"
  check "large file of declarations: a keystroke at line 400,000 costs at most 1.5 × one at line 1, \
    the screen and the targets too (the current symbol is not searched from the first symbol)" ok d

/-- 2. Enter and Backspace in the middle against typed characters there: at most 2 ×. -/
def lineChecks (check : Check) (s : State) : IO Unit := do
  let mid := at' s ⟨250000, 5⟩
  let (ok, d) ← twice do
    let a ← keysOn mid 10
    let eb ← enterBackspace mid 6
    let c ← keysOn mid 10
    let k := median ((a ++ c).map Phases.total)
    return (median eb ≤ 2 * k, s!"Enter / Backspace median {median eb / 1000} µs, a character \
      {k / 1000} µs")
  IO.println s!"declarations, Enter and Backspace in the middle: {d}"
  check "large file of declarations: Enter and Backspace in the middle cost at most 2 × a typed \
    character there" ok d

/-- 3. The frame adopting the outline's answer for the edited text against a keystroke frame: at
most 2 ×. -/
def outlineChecks (check : Check) (s : State) : IO Unit := do
  let mid := at' s ⟨250000, 5⟩
  let (st, syms) ← afterKey mid
  let (ok, d) ← twice do
    let a ← keysOn mid 10
    let mut os := #[]
    for _ in [0:5] do os := os.push (← outlineFrame st syms)
    let k := median (a.map Phases.total)
    return (median os ≤ 2 * k, s!"adoption frame median {median os / 1000} µs, a keystroke \
      {k / 1000} µs")
  IO.println s!"declarations, the outline's answer adopted: {d}"
  check "large file of declarations: the frame adopting the outline's answer costs at most 2 × a \
    keystroke frame" ok d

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

/-- The checks of this module that measure nothing (`spliceChecks`). -/
def run (check : Check) : IO Unit := spliceChecks check

/-- Runs the checks of this module (one timing unit: each bounds one measured time by another of
the same run). -/
def timing (check : Check) : IO Unit := do
  let t0 ← IO.monoMsNow
  let s := declState 500000
  placeChecks check s
  lineChecks check s
  outlineChecks check s
  IO.println s!"large file of declarations checks: {(← IO.monoMsNow) - t0} ms"

end LargeFileChrome
