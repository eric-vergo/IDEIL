/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import LeanTests.LargeFileKeys
import LeanTests.PaneScroll
import LeanTests.Support

/-!
# Very long lines

The Lean side of the frames that show a very long line (a minified file, a data line, generated
code): the first line of a Lean tab has 2,000, 200,000 or 2,000,000 characters, on the pixel GUI
state of `LargeFileKeys` (1500 × 900 pt, the VS Code chrome, the math preview on).

`IDEIL_LONG_LINE_BENCH=1 ideil-gui-test` prints the phase table of each frame kind (`bench`).
-/

namespace LongLine

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)
open LargeFileKeys (median Phases)

/-- A comment line of `n` characters made of generated words (the same words for every `n`). -/
def longText (n : Nat) : String := Id.run do
  let words := #["alpha", "beta", "gamma", "omega", "lemma", "simp", "ring", "norm", "exact",
    "apply"]
  let mut out := "--"
  let mut i := 0
  while out.length < n do
    out := out ++ " " ++ words[(i * 7 + i / 3) % words.size]!
    i := i + 1
  return String.ofList (out.toList.take n)

/-- The tab's lines: the long line, then 200 short ones. -/
def longLines (n : Nat) : Array String :=
  #[longText n] ++ (Array.range 200).map fun i => s!"-- line {i + 2}"

/-- The pixel GUI state (1500 × 900 pt, chrome and math preview on) on one Lean tab whose first
line has `n` characters, the caret at `p`, drawn once. -/
def longState (n : Nat) (p : Pos := ⟨0, 0⟩) : State :=
  let s := V1Pixel.guiPx 1500 900 (m := { icons := true })
  let d : EditorDoc :=
    ({ buf := (Buffer.ofLines (longLines n)).setCursor p, doc := { path := "/w/long.lean" } } :
      EditorDoc).withLang
  let s := { s with docs := #[d], active := 0, mathPreview := State.mathPreviewDefault }
  let s := s.withChrome (some "on")
  let (cols, rows) := PxFrame.gridFor s s.pxGeom.get!
  ({ s with cols, rows }.ensureVisible).prepareFrame

/-- One frame of the GUI loop on `s` at clock `now` with the events `evs s` (the tick first): the
new state and the phases' times (the reducer, `prepareFrame`, the composed screen, the hit map's
named targets). -/
def frameWith (s : State) (now : Nat) (evs : State → Array Event) : IO (State × Phases) := do
  let t0 ← IO.monoNanosNow
  let s ← IO.lazyPure fun _ =>
    (evs s).foldl (fun s e => (update s e).1) (update s (.tick now)).1
  let t1 ← IO.monoNanosNow
  let s ← IO.lazyPure fun _ => s.prepareFrame
  let t2 ← IO.monoNanosNow
  let h := VM.Hit.Map.of s
  let scr ← IO.lazyPure fun _ => screenOf s h.l
  let k := scr.cells.size
  let t3 ← IO.monoNanosNow
  let n := h.lines.size + k % 1
  let t4 ← IO.monoNanosNow
  let ph : Phases :=
    { update := t1 - t0, prepare := t2 - t1, screen := t3 - t2, targets := t4 - t3 }
  return ({ s with nowMs := now + n % 1 }, ph)

/-- `k` frames on `s`, 60 ms apart on the state's clock, the `i`-th with the events `evs i s`. -/
def framesOn (s : State) (k : Nat) (evs : Nat → State → Array Event) : IO (Array Phases) := do
  let mut s := s
  let mut out := #[]
  let mut now := s.nowMs + 1000
  for i in [0:k] do
    let (s', ph) ← frameWith s now (evs i)
    s := s'
    out := out.push ph
    now := now + 60
  return out

/-- A key as an event. -/
def key (k : Key) : Event := .key k {}

/-- A horizontal wheel notch over the editor's text (right for `i` even after the first ten,
left before). -/
def hwheel (i : Nat) (s : State) : Array Event :=
  let l := layout s
  let m : Mouse := { kind := .wheelDown, col := l.text.x + 3, row := l.text.y + 2,
                     mods := { shift := true } }
  let m := if i < 10 then m else { m with kind := .wheelUp }
  #[.mouse m]

/-- The window's width shrunk by `i` × 10 points (the live resize's step: the geometry, the grid
the point layout derives for it, the reducer's `.resize`). -/
def resizeStep (i : Nat) (s : State) : Array Event :=
  match s.pxGeom with
  | none => #[]
  | some g =>
    let w := 1500 - 10 * (i % 30)
    let s' := { s with pxGeom := some { g with winW := w } }
    let (c, r) := PxFrame.gridFor s' s'.pxGeom.get!
    #[.resize c r]

/-- `s` with the window width of `resizeStep i` (the shell's `pxSync` sets the geometry before the
step's events). -/
def resizedGeom (i : Nat) (s : State) : State :=
  match s.pxGeom with
  | none => s
  | some g => { s with pxGeom := some { g with winW := 1500 - 10 * (i % 30) } }

/-- The Search panel showing every hit of `needle` on the long line of `n` characters (one file),
drawn once. -/
def searchState (n : Nat) (needle : String := "omega") : State :=
  let text := longText n
  let cs := text.toList.toArray
  let nd := needle.toList.toArray
  let cols := occurrences cs nd
  let hits := cols.map fun c =>
    ({ path := "/w/long.lean", pos := ⟨0, c⟩, len := nd.size, text } : SearchHit)
  let s := PaneScroll.base
  let s := { s with build := { s.build with visible := true },
                    panel := { s.panel with tab := .search,
                                            search := { s.panel.search with hits } } }
  R6B5aHit.settle s

/-- A wheel notch over the Search panel's list. -/
def searchWheel (_ : Nat) (s : State) : Array Event :=
  match (layout s).px with
  | some p =>
    let b := PxPanel.bodyRect p
    #[.mouse (PaneScroll.at_ s .wheelDown (b.x + 120) (b.y + 30))]
  | none => #[]

/-- The surfaces that quote the long line of `n` characters: an error on line 1 whose message is
the line (the infoview at the caret shows it, the Problems list lists it), the caret on line 1,
drawn once. -/
def quoteState (n : Nat) : State :=
  let diags := #[({ start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .error,
                    message := longText n } : Diag)]
  let s := PaneScroll.base.modifyDoc fun d => { d with diagnostics := diags }
  let s := { s with build := { s.build with visible := true },
                    panel := { s.panel with tab := .problems } }
  R6B5aHit.run1 s .toggleInfoview

/-- A hover over line 1 whose signature is the long line of `n` characters, drawn once. -/
def hoverState (n : Nat) : State :=
  let h : UIHover := { signature := longText n, doc := "" }
  R6B5aHit.settle { PaneScroll.base with hover? := some (Hover.ofAnswer h ⟨0, 0⟩) }

/-- A key over the quoting surfaces: Down and Up between lines 1 and 2 (the infoview's message
shown and gone). -/
def quoteKey (i : Nat) (_ : State) : Array Event := #[key (if i % 2 == 0 then .down else .up)]

/-- Prints the phase table of each frame kind at 2,000, 200,000 and 2,000,000 characters. -/
def bench : IO Unit := do
  for n in [2000, 200000, 2000000] do
    let s := longState n
    IO.println (LargeFileKeys.report s!"{n}: Down / Up over the long line"
      (← framesOn s 20 fun i _ => #[key (if i < 10 then .down else .up)]))
    let s5 := longState n ⟨10, 3⟩
    IO.println (LargeFileKeys.report s!"{n}: a typed character on line 11"
      (← framesOn s5 10 fun _ _ => #[key (.char 'x')]))
    let s0 := longState n ⟨0, 5⟩
    IO.println (LargeFileKeys.report s!"{n}: a typed character on the long line"
      (← framesOn s0 10 fun _ _ => #[key (.char 'x')]))
    IO.println (LargeFileKeys.report s!"{n}: a horizontal wheel notch"
      (← framesOn s 20 hwheel))
    let mut ps := #[]
    let mut st := s
    for i in [1:21] do
      let (st', ph) ← frameWith (resizedGeom i st) (st.nowMs + 60) (resizeStep i)
      st := st'
      ps := ps.push ph
    IO.println (LargeFileKeys.report s!"{n}: a live-resize step" ps)
    IO.println (LargeFileKeys.report s!"{n}: a Search list frame (hits on the long line)"
      (← framesOn (searchState n) 10 searchWheel))
    IO.println (LargeFileKeys.report s!"{n}: the infoview and Problems quoting it (Down / Up)"
      (← framesOn (quoteState n) 10 quoteKey))
    IO.println (LargeFileKeys.report s!"{n}: a hover quoting it (a frame)"
      (← framesOn (hoverState n) 10 fun _ _ => #[]))

/-- One frame kind (`down`, `type`, `typeOn`, `hwheel`, `resize`, `search`, `quote`, `hover`) at
`n` characters, `k`
frames (a sampler attached from outside reads where the time goes). -/
def profile (kind : String) (n k : Nat) : IO Unit := do
  let ps ← match kind with
    | "type" => framesOn (longState n ⟨10, 3⟩) k fun _ _ => #[key (.char 'x')]
    | "typeOn" => framesOn (longState n ⟨0, 5⟩) k fun _ _ => #[key (.char 'x')]
    | "hwheel" => framesOn (longState n) k hwheel
    | "search" => framesOn (searchState n) k searchWheel
    | "quote" => framesOn (quoteState n) k quoteKey
    | "hover" => framesOn (hoverState n) k fun _ _ => #[]
    | "resize" => do
      let mut ps := #[]
      let mut st := longState n
      for i in [1:k + 1] do
        let (st', ph) ← frameWith (resizedGeom i st) (st.nowMs + 60) (resizeStep i)
        st := st'
        ps := ps.push ph
      pure ps
    | _ => framesOn (longState n) k fun i _ => #[key (if i % 20 < 10 then .down else .up)]
  IO.println (LargeFileKeys.report s!"{n}: {kind}" ps)

/-- With `IDEIL_LONG_LINE_BENCH=1`, prints the table and answers true (the test binary then stops);
with `IDEIL_LONG_LINE_PROFILE=<kind>` runs `profile` (`IDEIL_LONG_LINE_N` characters, default
2,000,000, 200 frames); false otherwise. -/
def benchAsked : IO Bool := do
  if (← IO.getEnv "IDEIL_LONG_LINE_BENCH") == some "1" then bench; return true
  if let some k ← IO.getEnv "IDEIL_LONG_LINE_PROFILE" then
    let n := ((← IO.getEnv "IDEIL_LONG_LINE_N").bind (·.toNat?)).getD 2000000
    profile k n 200
    return true
  return false

end LongLine
