/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.LargeFileKeys
import LeanTests.TabCheckStates

/-!
# What deriving the tabs' marks costs

With the status bar hidden every Lean tab shows its file's check state, derived each time the tab
strip is drawn (`State.tabCheck?`) from what the engines say now. The derivation reads no tab's
text: for a window of 20 tabs it costs the same whether each tab holds 10 lines or 100,000.

`timing` (a timing unit) measures the marks of a 20-tab window, every tab re-checked and
accepted, for both sizes, interleaved, and bounds the large window's median by 4 × the small
one's plus a fixed allowance for the timer; it prints both, per drawing of the 20 marks.
-/

namespace TabMarkCost

open Ideil.Core Ideil.UI
open LeanTests.Support (Check)

/-- A window of `tabs` saved Lean tabs of `lines` lines each, the status bar hidden, each tab
saying its text finished and re-checked (`LeanTests.TabCheckStates.withVerdict`). -/
def window (tabs lines : Nat) : State :=
  let text := Buffer.ofLines ((Array.range lines).map fun i => s!"theorem t{i} : True := trivial")
  let docs := (Array.range tabs).map fun i =>
    ({ doc := { path := s!"/w/T{i}.lean", displayName := s!"T{i}.lean" }, buf := text } : EditorDoc)
  let s : State := LeanTests.Support.acknowledged { docs, cols := 200, rows := 40 }
  let s := { s with prefs := { s.prefs with statusBar := false } }
  (List.range tabs).foldl (init := s) fun s i =>
    LeanTests.TabCheckStates.withVerdict s i .ready .accepted

/-- How many of the window's tabs show the mark of a checked file: the double tick on the
followed tab, the neutral mark of a tab checked when it was last in front on the others. -/
def passed (s : State) : Nat :=
  (List.range s.docs.size).foldl (init := 0) fun n i =>
    match s.tabCheckShown? i with
    | some (.passed _) => if i == s.active then n + 1 else n
    | some .seen => if i == s.active then n else n + 1
    | _ => n

/-- How often one measurement derives the window's marks. -/
def reps : Nat := 200

/-- The median time of deriving every mark of `s` `reps` times, over 31 measurements, and whether
every tab showed the double tick each time. -/
def cost (s : State) : IO (LeanTests.Support.Span × Bool) := do
  let ok ← IO.mkRef true
  let t ← LargeFileKeys.medianTime 31 do
    let mut n := 0
    for _ in [0:reps] do n := n + passed s
    if n != reps * s.docs.size then ok.set false
  return (t, ← ok.get)

/-- The timing unit: the marks of 20 tabs of 100,000 lines against 20 tabs of 10 lines. -/
def timing (check : Check) : IO Unit := do
  let small := window 20 10
  let big := window 20 100000
  let m ← LeanTests.Support.measureTwice do
    let (a, okA) ← cost small
    let (b, okB) ← cost big
    -- (20 µs for the timer and the scheduler over one measurement of `reps` drawings)
    return { bounds := #[("tab marks: deriving the marks of a 20-tab window reads no tab's text: \
               with tabs of 100,000 lines at most 4 × the time with tabs of 10 lines", b,
               4 * a + .ofUs 20)]
             states := #[("tab marks: every tab of the 20-tab windows shows the double tick",
               okA && okB)]
             detail := note!"{(a / reps).nsText} ns per drawing of 20 marks with 10-line tabs, \
               {(b / reps).nsText} ns with 100,000-line tabs" }
  LeanTests.Support.say note!"timing tab marks: {m.detail}"
  m.report check

end TabMarkCost
