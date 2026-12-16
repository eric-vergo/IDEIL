/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Find in Files searches as you type

VS Code's `search.searchOnType` (on by default) with `search.searchOnTypeDebounce` (300 ms): the
query box of Find in Files searches 300 ms after the last key, a newer query stopping the older
search; Enter searches at once; an empty box stops the search and clears the list; Replace in
Files never searches by itself. The clock is the reducer's: `Event.tick` sets `State.nowMs`.
-/

namespace SearchOnTypeTests

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check evs typed hasJob)

/-- A state with one Lean file open in a folder `/w`. -/
def base (gui : Bool) : State :=
  { docs := #[{ buf := Buffer.ofString "theorem a : True := trivial",
                doc := { path := "/w/A.lean" } }],
    cols := 120, rows := 30, tree := FileTree.ofRoot "/w" "/", isGui := gui }

/-- Type `t` into the open box, the clock at `now`, returning the commands too. -/
def typeAt (s : State) (t : String) (now : Nat) : State × Array Cmd :=
  let (s, c) := evs { s with nowMs := now } (t.toList.map fun c => .key (.char c) {})
  (s, c)

/-- The query text of the job `cs` starts, with its id. -/
def jobs (cs : Array Cmd) : Array (Nat × String) :=
  cs.filterMap fun | .io (.searchFiles id _ q) => some (id, q.text) | _ => none

/-- The checks. -/
def run (check : Check) : IO Unit := do
  for (ui, gui) in [("TUI", false), ("GUI", true)] do
    let s0 := (Command.findInFiles.run (base gui)).1
    -- keys at 1000 and 1100; the search waits 300 ms after the last
    let (s1, c1) := typeAt s0 "ne" 1000
    let (s2, c2) := evs s1 [.tick 1100]
    let (s3, c3) := typeAt s2 "e" 1100
    let (s4, c4) := evs s3 [.tick 1399]
    check s!"search on type: nothing searched before 300 ms after the last key ({ui})"
      ((jobs (c1 ++ c2 ++ c3 ++ c4)).isEmpty && s4.search.running.isNone) s!"{repr c4}"
    let (s5, c5) := evs s4 [.tick 1400]
    check s!"search on type: 300 ms after the last key one search runs for the whole text ({ui})"
      ((jobs c5).map (·.2) == #["nee"] && s5.search.running.isSome && s5.search.query == "nee")
      s!"{jobs c5}"
    check s!"search on type: the box stays open, with the focus where it was ({ui})"
      (s5.overlay.isSome && s5.focus == s0.focus) ""
    let (s6, c6) := evs s5 [.tick 1500, .tick 1900]
    check s!"search on type: the same text is not searched again ({ui})"
      ((jobs c6).isEmpty && s6.search.running == s5.search.running) ""
    -- a newer query: its job has a newer id (the older job stops at its next file)
    let (s7, c7) := typeAt s6 "d" 2000
    let (s8, c8) := evs s7 [.tick 2300]
    check s!"search on type: a newer query starts a newer search, the older one's answers drop \
      ({ui})"
      (jobs (c7 ++ c8) == #[((s5.search.running.getD 0) + 1, "need")] &&
        s8.search.running == some ((s5.search.running.getD 0) + 1))
      s!"{jobs (c7 ++ c8)}"
    -- Enter searches at once and cancels the wait
    let (s9, c9) := typeAt s0 "xy" 5000
    let (s10, c10) := evs s9 [.key .enter {}]
    check s!"search on type: Enter searches at once ({ui})"
      ((jobs (c9 ++ c10)).map (·.2) == #["xy"] && s10.overlay.isNone &&
        s10.searchTyped?.isNone) s!"{jobs (c9 ++ c10)}"
    let (_, c11) := evs s10 [.tick 6000]
    check s!"search on type: and the pending wait does not search a second time ({ui})"
      (jobs c11).isEmpty ""
    -- Enter after the typed search has started searches again at once, as VS Code's Enter does
    let (sa, ca) := evs s5 [.key .enter {}]
    check s!"search on type: Enter searches again at once, the newer search replacing it ({ui})"
      ((jobs ca).map (·.2) == #["nee"] && sa.overlay.isNone &&
        sa.search.running == s5.search.running.map (· + 1)) s!"{jobs ca}"
    -- an empty box stops the search and clears the list
    let sd := (evs s5 [.app (.searchDone (s5.search.running.getD 0)
      #[{ path := "/w/B.lean", pos := ⟨0, 0⟩, len := 3, text := "nee" }] { count := 1 })]).1
    let (sd, cd) := evs sd (List.replicate 3 (Event.key .backspace {}) ++ [.tick 7000])
    check s!"search on type: an empty box runs no search and clears the list ({ui})"
      ((jobs cd).isEmpty && sd.search.hits.isEmpty && sd.search.query.isEmpty &&
        sd.search.running.isNone) s!"{sd.search.query}"
    let (sg, cg) := typeAt s0 "needle" 8000
    let (sg, cg2) := evs sg [.tick 8300]
    let (sh, ch) := evs sg (List.replicate 6 (Event.key .backspace {}) ++ [.tick 8400])
    check s!"search on type: emptying the box while a search runs stops it ({ui})"
      (hasJob ch (· matches .searchCancel) && sh.search.running.isNone &&
        (jobs (cg ++ cg2)).size == 1) ""
    -- Replace in Files never searches by itself
    let r0 := (Command.replaceInFiles.run (base gui)).1
    let (r1, rc) := typeAt r0 "needle" 100
    let (r2, rc2) := evs r1 [.tick 1000, .tick 2000]
    check s!"search on type: Replace in Files' query step never searches by itself ({ui})"
      ((jobs (rc ++ rc2)).isEmpty && r2.search.running.isNone) s!"{jobs (rc ++ rc2)}"
    -- a toggle searches the box's last query at once (as before)
    let (st, ct) := Command.searchToggleCase.run s5
    check s!"search on type: toggling an option searches the last query again ({ui})"
      (st.search.query == "nee" && (jobs ct).size == 1) ""

end SearchOnTypeTests
