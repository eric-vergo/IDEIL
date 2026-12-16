/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Search box and pickers at scale

Run from `LeanTests/Gui.lean`'s `main` (`docs/design/search-and-symbols.md`).

1. Inputs take the text as typed: the Find in Files and Replace in Files prompts, the command
   palette, Go to File and the one-line prompts never rewrite a backslash sequence (`\chapter`
   stays `\chapter`, `\R ` stays `\R `); the editor still expands abbreviations.
2. Go to File: a query and Enter that arrive before the workspace scan open the query's top match
   once the scan arrives; with the scan already there they open it at once.
3. Find in Files streams: the job hands its hits on in batches (`Project.Search.searchFiles`'s
   `emit`), the first right after the first file with a hit; the reducer adds each batch in order
   with the open buffers' hits in place of their disk hits (`Search.addBatch`), the tab's count
   grows and the list is drawn while the search runs; the shell delivers a job's batches before its
   own answer (`drainJobs`); the preview has at most 20,000 rows.
-/

namespace SearchScaleTests

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check evs keys typed hasJob frame withRtTempDir waitUntil)

/-- The open quick pick's query, `<closed>` without one. -/
def queryOf (s : State) : String :=
  match s.overlay with
  | some (.quickPick q) => q.query
  | _ => "<closed>"

/-- A state with one Lean file open in a folder `/w`, terminal or GUI. -/
def base (gui : Bool) : State :=
  { docs := #[{ buf := Buffer.ofString "theorem a : True := trivial",
                doc := { path := "/w/A.lean" } }],
    cols := 120, rows := 30, tree := FileTree.ofRoot "/w" "/", isGui := gui }

/-! ### Inputs take the text as typed -/

/-- The checks of typed input: search and picker inputs keep backslash sequences. -/
def typedChecks (check : Check) : IO Unit := do
  for (ui, gui) in [("TUI", false), ("GUI", true)] do
    let s0 := base gui
    -- Find in Files: the TeX command a LaTeX project is searched for
    let f0 := (Command.findInFiles.run s0).1
    for q in ["\\chapter", "\\R ", "x\\alpha", "t\\d+", "\\\\", "\\to"] do
      let f1 := typed f0 q
      check s!"Find in Files shows `{q}` as typed ({ui})" (queryOf f1 == q) (queryOf f1)
      let (f2, cs) := evs f1 [.key .enter {}]
      check s!"Find in Files searches for `{q}` as typed ({ui})"
        (f2.search.query == q && hasJob cs fun | .searchFiles _ _ sq => sq.text == q | _ => false)
        s!"{f2.search.query} {repr cs}"
    -- Tab and Space after a backslash sequence are text too
    let ft := (evs (typed f0 "\\R") [.key .tab {}]).1
    check s!"Tab after `\\R` leaves the query alone ({ui})" (queryOf ft == "\\R") (queryOf ft)
    -- `.*` turned on afterwards searches for the same text
    let (fr, _) := evs (typed f0 "t\\d+") [.key .enter {}]
    let (fr2, cr) := Command.searchToggleRegex.run fr
    check s!"`.*` on after `t\\d+` searches for `t\\d+` ({ui})"
      (fr2.search.query == "t\\d+" &&
        hasJob cr fun | .searchFiles _ _ sq => sq.regex && sq.text == "t\\d+" | _ => false)
      fr2.search.query
    -- Replace in Files: the query and the replacement
    let r0 := (Command.replaceInFiles.run s0).1
    let r1 := typed r0 "\\alpha"
    check s!"Replace in Files' query as typed ({ui})" (queryOf r1 == "\\alpha") (queryOf r1)
    let r2 := typed (evs r1 [.key .enter {}]).1 "\\beta"
    check s!"Replace in Files' replacement as typed ({ui})" (queryOf r2 == "\\beta")
      (queryOf r2)
    -- the command palette and Go to File
    let p1 := typed (Command.palette.run s0).1 "\\alpha "
    check s!"the palette's query as typed ({ui})" (queryOf p1 == "\\alpha ") (queryOf p1)
    let q1 := typed (Command.quickOpen.run s0).1 "\\to"
    check s!"Go to File's query as typed ({ui})" (queryOf q1 == "\\to") (queryOf q1)
    -- with the editor's abbreviations switched off nothing changes either
    let o1 := typed (Command.findInFiles.run { s0 with abbrevEnabled := false }).1 "\\chapter"
    check s!"abbreviations off: as typed too ({ui})" (queryOf o1 == "\\chapter") (queryOf o1)
    -- the editor still expands
    let e1 := typed s0 "\\alpha "
    check s!"the editor still expands `\\alpha ` ({ui})"
      ((e1.buf.getLine 0).startsWith "α ") (e1.buf.getLine 0)

/-! ### Go to File: the query and Enter in one frame -/

/-- The workspace scan's answer for `/w`. -/
def scanned : Event := .app (.treeScanned #["A.lean", "Lib/Rectangle.lean", "Lib/ZetaConj.lean"])

/-- Whether `cs` opens `p`. -/
def opens (cs : Array Cmd) (p : System.FilePath) : Bool := cs.any (· == .openFile p)

/-- The checks of Go to File's query and Enter in one frame. -/
def goToFileChecks (check : Check) : IO Unit := do
  for (ui, gui) in [("TUI", false), ("GUI", true)] do
    let s0 := base gui
    -- the scan is asked for by Go to File; the query and Enter come before its answer
    let (q0, c0) := s0.openQuickOpen
    check s!"Go to File asks for the workspace scan ({ui})"
      (hasJob c0 fun | .scanWorkspace _ => true | _ => false) s!"{repr c0}"
    let keysIn := "ZetaConj".toList.map (fun c => Event.key (.char c) {}) ++ [.key .enter {}]
    let (q1, c1) := evs q0 keysIn
    check s!"Enter before the scan keeps the picker open ({ui})"
      (q1.overlay.isSome && !opens c1 "/w/Lib/ZetaConj.lean") s!"{queryOf q1} {repr c1}"
    let (q2, c2) := evs q1 [scanned]
    check s!"the scan's answer opens the query's top match ({ui})"
      (q2.overlay.isNone && opens c2 "/w/Lib/ZetaConj.lean") s!"{queryOf q2} {repr c2}"
    -- in one step: the query, Enter and the scan's answer
    let (q3, c3) := evs q0 (keysIn ++ [scanned])
    check s!"query, Enter and scan in one frame open the file ({ui})"
      (q3.overlay.isNone && opens c3 "/w/Lib/ZetaConj.lean") s!"{queryOf q3} {repr c3}"
    -- with the scan there already, at once
    let (r0, _) := evs q0 [scanned]
    let (r1, c4) := evs r0 [.key .esc {}]
    let (r2, _) := r1.openQuickOpen
    let (r3, c5) := evs r2 keysIn
    check s!"with the scan cached, the query and Enter open the file at once ({ui})"
      (r3.overlay.isNone && opens c5 "/w/Lib/ZetaConj.lean" && c4.isEmpty) s!"{repr c5}"
    -- a query typed after the pending Enter cancels it; Esc closes as usual
    let (t1, _) := evs q1 [.key (.char 'x') {}]
    let (t2, ct) := evs t1 [scanned]
    check s!"typing after a pending Enter cancels it ({ui})"
      (t2.overlay.isSome && !opens ct "/w/Lib/ZetaConj.lean") s!"{queryOf t2} {repr ct}"
    let (u1, _) := evs q1 [.key .esc {}]
    let (u2, cu) := evs u1 [scanned]
    check s!"Esc after a pending Enter: nothing opens ({ui})"
      (u2.overlay.isNone && !opens cu "/w/Lib/ZetaConj.lean") s!"{repr cu}"
    -- no match once the scan arrived: the picker stays open, nothing opens
    let (v1, _) := evs q0 ("qqqq".toList.map (fun c => Event.key (.char c) {}) ++ [.key .enter {}])
    let (v2, cv) := evs v1 [scanned]
    check s!"a pending Enter without a match leaves the picker open ({ui})"
      (v2.overlay.isSome && !cv.any (· matches .openFile _)) s!"{queryOf v2} {repr cv}"

/-! ### Streamed results and the cap -/

/-- A hit in `p` at (`l`, `c`), three characters long. -/
def hit (p : System.FilePath) (l c : Nat) : SearchHit :=
  { path := p, pos := ⟨l, c⟩, len := 3, text := "xxx" }

/-- The pure checks: the count's format, the cap, `addBatch`'s order and cut. -/
def pureChecks (check : Check) : IO Unit := do
  check "search: grouped digits use thousands separators"
    (Search.grouped 0 == "0" && Search.grouped 999 == "999" && Search.grouped 20000 == "20,000" &&
      Search.grouped 1234567 == "1,234,567") (Search.grouped 1234567)
  check "the cap is VS Code's search.maxResults (20,000)" (Search.cap == 20000) ""
  check "the cut row names the cap" (Search.cutText.startsWith "Results cut at 20,000")
    Search.cutText
  let a := hit "/r/a.lean" 0 1
  let a5 := hit "/r/a.lean" 5 0
  let bDisk := hit "/r/b.lean" 1 0
  let bBuf := hit "/r/b.lean" 3 2
  let c := hit "/r/c.lean" 2 0
  let st0 : SearchState :=
    { running := some 1, openPaths := #["/r/b.lean"], pendingOpen := #[bBuf] }
  let st1 := Search.addBatch st0 #[a, a5] "/r/a.lean" 1 3
  check "addBatch: the first batch, the open file's hits still pending"
    (st1.hits == #[a, a5] && st1.pendingOpen == #[bBuf] && st1.filesDone == 1 &&
      st1.filesTotal == 3) s!"{repr st1.hits}"
  let st2 := Search.addBatch st1 #[bDisk, c] "/r/c.lean" 3 3
  check "addBatch: the buffer's hit replaces the disk hit, in path order"
    (st2.hits == #[a, a5, bBuf, c] && st2.pendingOpen.isEmpty && !st2.truncated)
    s!"{repr st2.hits}"
  let st3 := Search.addBatch st1 #[bDisk, c] "/r/c.lean" 3 3 (cap := 3)
  check "addBatch: the cap cuts and says so" (st3.hits.size == 3 && st3.truncated)
    s!"{st3.hits.size}"
  check "mergeSorted keeps hitLt order"
    (Search.mergeSorted #[a, c] #[a5, bBuf] == #[a, a5, bBuf, c]) ""
  check "the tab's count while running"
    (Search.label st0 == "Search" && Search.label st2 == "Search (4)" &&
      Search.label { st2 with truncated := true } == "Search (4+)") (Search.label st2)

/-- The id of the search job in `cs`. -/
def jobId? (cs : Array Cmd) : Option Nat :=
  cs.findSome? fun | .io (.searchFiles id _ _) => some id | _ => none

/-- The reducer's checks: batches grow the list and the count, the list is drawn while running,
stale batches are dropped, the end merges the rest. -/
def reducerChecks (check : Check) : IO Unit := do
  for (ui, gui) in [("TUI", false), ("GUI", true)] do
    let s0 := base gui
    let (s1, cs) := evs (typed (Command.findInFiles.run s0).1 "theorem") [.key .enter {}]
    let some id := jobId? cs | check s!"a search job ({ui})" false s!"{repr cs}"; continue
    let b1 := hit "/w/B.lean" 0 0
    let both := #[hit "/w/A.lean" 0 0, b1]
    let (s2, _) := evs s1 [.app (.searchBatch id both "/w/B.lean" 1 10)]
    -- the job sends the open A.lean before B.lean
    check s!"a batch while running: A.lean (open) and B.lean listed ({ui})"
      (s2.search.running == some id &&
        s2.search.hits.map (·.path.toString) == #["/w/A.lean", "/w/B.lean"] &&
        Search.label s2.search == "Search (2)") s!"{repr (s2.search.hits.map (·.path))}"
    if gui then
      check s!"the list is drawn while the search runs ({ui})" (PxPanelList.isList s2) ""
    else
      let scr := frame s2
      check s!"the list is drawn while the search runs ({ui})"
        ((List.range s2.rows).any fun r => (scr.rowText r).contains "B.lean:1:1") ""
    let (s3, _) := evs s2 [.app (.searchBatch (id + 7) #[hit "/w/Z.lean" 0 0] "/w/Z.lean" 2 10)]
    check s!"a stale batch is dropped ({ui})" (s3.search.hits.size == 2) ""
    let (s4, _) := evs s3 [.app (.searchDone id #[hit "/w/C.lean" 0 0] { count := 3 })]
    check s!"the end adds the rest ({ui})"
      (s4.search.running.isNone &&
        s4.search.hits.map (·.path.toString) == #["/w/A.lean", "/w/B.lean", "/w/C.lean"])
      s!"{repr (s4.search.hits.map (·.path))}"
    -- a cut search ends with the row that says so
    let (s5, _) := evs s1 [.app (.searchDone id #[b1] { count := 20001 })]
    if !gui then
      let scr := frame s5
      check s!"the cut row ({ui})"
        ((List.range s5.rows).any fun r => (scr.rowText r).contains "Showing 1 of 20,001") ""

/-- Preview limits affect storage only. The VM budget also affects coverage. -/
def countChecks (check : Check) : IO Unit := do
  let regexPattern := Find.prepareCount { text := "a+", regex := true }
  check "regex search prepares only the compiled pattern"
    (match regexPattern with | .regex _ => true | _ => false) ""
  let literal := Find.prepareCount { text := "σ", wholeWord := true }
  let left := Search.countPrepared "/left" #["Σ σx"] literal 1
  let right := Search.countPrepared "/right" #["ς σ"] literal 0
  check "reuse a folded whole-word literal across files with different preview limits"
    (left.count == 1 && left.hits.size == 1 && right.count == 2 && right.hits.isEmpty) ""
  let long := String.ofList (List.replicate 100001 'a')
  for regex in [false, true] do
    let q : SearchQuery := { text := "a", regex }
    let got := Search.countInLines "/a" #[long, "a"] q 1
    check s!"count past a dense line with one preview row (regex {regex})"
      (got.count == 100002 && got.hits.size == 1 && got.cutLines == 0) s!"{got.count}"
    for cap in [0, 2, 3, 4] do
      let found := Search.countInLines "/a" #["αaa", "a"] q cap
      check s!"preview boundary {cap} (regex {regex})"
        (found.count == 3 && found.hits.size == min 3 cap && found.cutLines == 0 &&
          (cap == 0 || found.hits[0]?.any (·.pos.col == 1))) s!"{found.count}"
  let cut := Search.countInLines "/a" #["a", long, "a"] { text := "a*x|a", regex := true } 0
  check "a later line exhausts its budget after preview fills and scanning continues"
    (cut.hits.isEmpty && cut.cutLines == 1 && cut.count ≥ 2) s!"{cut.count}"
  let empty := Search.countInLines "/a" #["αx"] { text := "a*", regex := true } 1
  check "empty matches advance to and include the end" (empty.count == 3) s!"{empty.count}"

/-- The search counts beyond the preview. Exclusions, cancellation and failures are distinct. -/
def coverageChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let root ← IO.FS.realPath root
  let first := root / "a.txt"
  let next := root / "b.txt"
  let last := root / "c.txt"
  Ideil.Rt.IO.writeFile first "aaaa"
  Ideil.Rt.IO.writeFile next "aa"
  Ideil.Rt.IO.writeFile last "a"
  let sent ← IO.mkRef (#[] : Array SearchHit)
  let r ← Ideil.Project.Search.searchReport root "a" 2 (masked := (· == first))
    (emit := some fun p => sent.modify (· ++ p.hits)) (everyMs := 0)
  let rows := (← sent.get) ++ r.hits
  check "a masked file cannot use up the preview or the count"
    (r.coverage.complete && r.coverage.masked == 1 && r.count == 3 && rows.size == 2 &&
      rows.all (·.path == next) && r.counts == #[(next, 2), (last, 1)]) s!"{repr r.coverage}"
  for cap in [6, 7, 8] do
    let got ← Ideil.Project.Search.searchReport root "a" cap
    check s!"disk preview limit {cap} is independent of coverage"
      (got.coverage.complete && got.count == 7 && got.hits.size == min 7 cap) s!"{got.count}"
  let live ← IO.mkRef true
  let stopped ← Ideil.Project.Search.searchReport root "a" 1 (live := live.get)
    (emit := some fun _ => live.set false)
  check "cancellation after the first batch leaves an incomplete count"
    (stopped.count == 4 && stopped.coverage.cancelled && !stopped.coverage.complete)
    s!"{repr stopped.coverage}"
  Ideil.Rt.IO.writeBytes (root / "binary") ⟨#[0]⟩
  Ideil.Rt.IO.writeBytes (root / "invalid") ⟨#[255]⟩
  let excluded ← Ideil.Project.Search.searchReport root "a" 1 2
  let c := excluded.coverage
  check "the size limit includes equality and excludes large, binary and invalid text"
    (c.complete && excluded.count == 3 && c.oversized == 1 && c.binary == 1 &&
      c.invalidText == 1) s!"{repr c}"
  let failed ← Ideil.Project.Search.searchReport root "a" 1
    (emit := some fun _ => Ideil.Rt.IO.remove last)
  check "a vanished file after preview overflow prevents a complete result"
    (!failed.coverage.complete && failed.coverage.unreadable == 1 && failed.count == 6)
    s!"{repr failed.coverage}"
  let missing ← Ideil.Project.Search.searchReport (root / "absent") "a"
  check "an incomplete tree walk is not an empty result"
    (missing.coverage.treeGap && !missing.coverage.complete) s!"{repr missing.coverage}"
  Ideil.Rt.IO.writeFile last (String.ofList (List.replicate 10000 'a'))
  let short ← Ideil.Project.Search.searchReport root { text := "a*x|a", regex := true } 1
  check "the report includes regex budget failures beyond the preview"
    (!short.coverage.complete && short.coverage.cutLines == 1 && short.hits.size == 1)
    s!"{repr short.coverage}"

/-- The reducer and the job share one ordered preview, even across a group focus change. -/
def sourceChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let root ← IO.FS.realPath root
  let a := root / "a.lean"
  let b := root / "b.lean"
  let c := root / "c.lean"
  Ideil.Rt.IO.writeFile a (String.ofList (List.replicate 20001 'x'))
  Ideil.Rt.IO.writeFile c "x"
  let left : EditorDoc := { uid := 1, buf := Buffer.ofString "x", doc := { path := a } }
  let right : EditorDoc := { uid := 2, buf := Buffer.ofString "xx", doc := { path := b } }
  let base : State :=
    { docs := #[left], other? := some { docs := #[right] }, cols := 120, rows := 32,
      tree := FileTree.ofRoot root.toString "/" }
  let (started, _) := base.startSearch "x"
  let id := started.search.running.getD 0
  let running ← IO.mkRef started.swapped
  let emit (p : Ideil.Project.Search.Progress) : IO Unit := do
    running.modify fun s =>
      ((s.searchMsg (.searchBatch id p.hits p.upTo p.done p.total)).getD (s, #[])).1
  let r ← Ideil.Project.Search.searchReport root "x" (buffers := started.search.buffers)
    (emit := some emit) (everyMs := 0)
  let s ← running.get
  let reply := AppMsg.searchDone id r.hits r.summary
  let done := ((s.searchMsg reply).getD (s, #[])).1
  check "both groups mask disk before streaming even after focus changes"
    (Search.label done.search == "Search (4)" && done.search.hits.map (·.path) == #[a, b, b, c])
    (Search.label done.search)
  let jump := (done.searchJump 0).1
  check "a buffer row selects its physical group" (jump.activeGroup == 0 && jump.cur.uid == 1) ""
  let stale := s.modifyDoc fun d => { d with editGen := d.editGen + 1 }
  let after := ((stale.searchMsg reply).getD (stale, #[])).1
  check "an edit while streaming drops the old count and prevents replacement"
    (after.search.hits.isEmpty && after.replaceConfirmText.toOption.isNone) ""
  let shorter ← Ideil.Project.Search.searchReport root "x" 1 (buffers := started.search.buffers)
  let msg := AppMsg.searchDone id shorter.hits shorter.summary
  let limited := ((started.searchMsg msg).getD (started, #[])).1
  check "a bounded preview shows the full count but cannot authorize partial writes"
    (limited.search.hits.size == 1 && Search.label limited.search == "Search (4)" &&
      limited.replaceConfirmText.toOption.isNone && limited.panelListSize == 2) ""
  let conflict := { left with uid := 3, buf := Buffer.ofString "nothing" }
  let split := { base with other? := some { docs := #[conflict] } }
  let started := (split.startSearch "x").1
  let report ← Ideil.Project.Search.searchReport root "x" (buffers := started.search.buffers)
  let reply := AppMsg.searchDone id report.hits report.summary
  let done := ((started.searchMsg reply).getD (started, #[])).1
  let (body, n) := done.replaceConfirmText.toOption.getD (#[], 0)
  check "a zero-hit copy still blocks the conflicting file and names both versions"
    (n == 1 && done.search.notices.size == 2 && done.replacePlan.1.isEmpty &&
      body.any (fun text => text.contains "Left a.lean (1)" && text.contains "Right a.lean (0)"))
    s!"{body}"
  let same := { split with other? := some { docs := #[{ left with uid := 3 }] } }
  let sameReport ← Ideil.Project.Search.searchReport root "x" (buffers := same.searchBuffers root)
  check "agreeing copies have one count and two tab identities"
    (sameReport.count == 2 && sameReport.hits[0]!.tabs.size == 2 &&
      sameReport.conflicts.isEmpty) ""
  let temp := { right with untitled := true, doc := { path := c } }
  let tempState := { base with docs := #[temp], other? := none }
  let tempReport ← Ideil.Project.Search.searchReport root "x"
    (buffers := tempState.searchBuffers root)
  check "an untitled display name never masks a disk file"
    (tempReport.count == 20004 && tempReport.hits.size == Search.cap) ""

  let ro := { left with uid := 3, readOnly := true }
  let protectedState := ({ base with other? := some { docs := #[ro] } } : State)
  let protectedSearch := (protectedState.startSearch "x").1
  let protect ← Ideil.Project.Search.searchReport root "x"
    (buffers := protectedSearch.search.buffers)
  let answer := AppMsg.searchDone id protect.hits protect.summary
  let result := ((protectedSearch.searchMsg answer).getD (protectedSearch, #[])).1
  check "a read-only copy protects an agreeing writable tab"
    (result.readOnlyPlan.size == 1 && result.replacePlan.1.isEmpty &&
      (result.replaceConfirmText.toOption.map (·.2)) == some 1) ""
  let incomplete := AppMsg.searchDone id protect.hits
    { protect.summary with gaps := #["Unreadable file"] }
  let result := ((protectedSearch.searchMsg incomplete).getD (protectedSearch, #[])).1
  check "a coverage gap blocks confirmation and direct application"
    (result.replaceConfirmText.toOption.isNone && result.doReplace.2.isEmpty &&
      (Search.label result.search).contains "incomplete") ""

/-- Exercise the reducer, the job and confirmation with aliases of the same file. -/
def identityChecks (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let root := tmp / "workspace"
  IO.FS.createDirAll root
  let a := root / "a"
  let b := root / "b"
  let external := tmp / "external"
  IO.FS.writeFile a "x"
  for path in [b, external] do
    let rc ← IO.Process.output { cmd := "/bin/ln", args := #[a.toString, path.toString] }
    unless rc.exitCode == 0 do throw (IO.userError rc.stderr)
  let doc (path : System.FilePath) (uid : Nat) (text : String := "x") : EditorDoc :=
    { uid, doc := { path, existed := true }, buf := Buffer.ofString text }
  let base (docs : Array EditorDoc) : State :=
    { docs, cols := 120, rows := 32, tree := FileTree.ofRoot root.toString "/" }
  let finish (s : State) : IO State := do
    let r ← Ideil.Project.Search.searchReport root "x" (buffers := s.search.buffers)
    let reply := AppMsg.searchDone (s.search.running.getD 0) r.hits r.summary
    return ((s.searchMsg reply).getD (s, #[])).1
  let search (s : State) := finish (s.startSearch "x").1
  let accept (s : State) (text : String) :=
    ({ s with pickAccepted? := some text, overlay := none } : State).replaceInFilesCmd
  let confirm (s : State) := (accept (accept (s.openSearchQuery true) "x").1 "z").1
  let selected (s : State) := (s.dialog?.map (·.selected)).getD .cancel
  let press (s : State) (action : DialogAction) := s.dialogRun (fun _ t => (t, #[])) action
  let same ← search (base #[doc a 1, doc b 2])
  let (body, count) := same.replaceConfirmText.toOption.getD (#[], 0)
  let asked := confirm same
  let replaced := (press asked (selected asked)).1
  check "agreeing aliases in one group count once and both tabs change"
    (Search.label same.search == "Search (1)" && count == 1 &&
      body.any (·.contains "1 match in 1 file") &&
      replaced.message == "Replaced 1 match in 1 file" &&
      replaced.docs.all (·.buf.getLine 0 == "z")) s!"{body} {replaced.message}"
  let ext := { doc external 3 "none" with readOnly := true }
  let conflict ← search { base #[doc a 1] with other? := some { docs := #[ext] } }
  check "an outside read-only alias with no matches blocks the inside tab"
    (conflict.replaceConfirmText.toOption.isNone && conflict.conflictText.contains "Right" &&
      conflict.conflictText.contains "external" && conflict.replacePlan.1.isEmpty) ""
  let only ← search (base #[ext, doc (tmp / "unrelated") 4])
  check "an outside alias masks disk but an unrelated tab stays outside the search"
    (only.search.hits.isEmpty && Search.label only.search == "Search (0)") ""
  let disk ← search (base #[doc (tmp / "unrelated") 4])
  check "disk aliases remain visible without authorizing duplicate writes"
    (disk.search.hits.size == 2 && disk.replacePlan.2.isEmpty &&
      disk.conflictText.contains "same file" && disk.replaceConfirmText.toOption.isNone) ""
  let empty := (accept (same.openSearchQuery true) "").1
  let (later, cmds) := accept empty "z"
  check "empty find text cannot confirm a prior search"
    (empty.overlay.isNone && later.search.phase == .idle && cmds.isEmpty &&
      later.replaceConfirmText.toOption.isNone && later.doReplace.2.isEmpty) ""
  let erase := (accept (accept (same.openSearchQuery true) "x").1 "").1
  check "empty replacement text remains valid" (erase.search.phase == .confirm) ""
  IO.FS.removeFile b
  IO.FS.writeFile b "x"
  IO.FS.writeFile (root / "c") "x"
  let current ← search (base #[doc a 1])
  let jumped := (current.searchJump 1).1
  let (refresh, cmds) := (jumped.openDoc (doc b 2)).searchTypeTick
  check "opening a result keeps the preview but blocks replacement until the refresh ends"
    (refresh.search.hits.size == 3 && refresh.panel.searchSel == 1 &&
      refresh.replaceConfirmText.toOption.isNone &&
      cmds.any (fun | .io (.searchFiles ..) => true | _ => false)) ""
  let fresh ← finish refresh
  check "a refresh preserves selection and allows navigation to the next row"
    (fresh.panel.searchSel == 1 && fresh.search.hits[1]!.tabs.size == 1 &&
      (fresh.searchJump 2).2.contains (.openFile (root / "c") false (some ⟨0, 0⟩))) ""
  let edited := fresh.modifyDoc fun d => { d with editGen := d.editGen + 1 }
  check "an edit invalidates the refreshed replacement" edited.replaceConfirmText.toOption.isNone ""

  let blank : EditorDoc := { uid := 3, untitled := true }
  let first ← search (base #[blank])
  let prompt := confirm first
  let action := selected prompt
  let nested := prompt.openDialog { title := "Other", buttons := #[("Cancel", .cancel)] }
  let (still, cmds) := press nested action
  check "a late replacement cannot close another dialog"
    (cmds.isEmpty && still.search.request?.isNone &&
      still.dialog?.map (·.title) == some "Other") ""
  let st := prompt.search
  for stale in [{ st with replacement := "w" }, { st with wholeWord := !st.wholeWord },
      { st with hits := st.hits.reverse }, { st with nextId := st.nextId + 1 }] do
    let (rejected, cmds) := press { prompt with panel := { prompt.panel with search := stale } }
      action
    check "confirmation rejects changed inputs or rows under the original dialog"
      (cmds.isEmpty && rejected.dialog?.isNone && rejected.search.request?.isNone) ""
  let cancelled := (press prompt .cancel).1
  let repeatAsk := confirm cancelled
  check "cancelled actions cannot accept another question about the same search"
    (action != selected repeatAsk && (press repeatAsk action).2.isEmpty &&
      (press repeatAsk action).1.dialog?.isSome) ""
  for text in ["xxxx", "x"] do
    let opened := (prompt.openPath a).1.openDoc (doc a 5 text)
    let active := opened.searchTypeTick.1
    let refreshed ← finish active
    check "refreshing closes the dialog even when the count stays the same"
      (active.search.running.isSome && active.dialog?.isNone && refreshed.dialog?.isNone &&
        refreshed.replaceConfirmText.toOption.map (·.2) == some (text.length + 2)) text
    for candidate in [opened, active, refreshed] do
      let (after, cmds) := press candidate action
      check "a stale confirmation cannot replace before, during or after a refresh"
        (cmds.isEmpty && after.buf.getLine 0 == text && after.dialog?.isNone) text
    let again := confirm refreshed
    let (kept, cmds) := press again action
    let (applied, writes) := press kept (selected again)
    check "only the new question can authorize a refreshed replacement"
      (cmds.isEmpty && kept.dialog?.isSome && kept.buf.getLine 0 == text &&
        applied.buf.getLine 0 == text.replace "x" "z" && !writes.isEmpty &&
        (press applied (selected again)).2.isEmpty) text
  let split ← search { base #[blank] with other? := some { docs := #[doc b 2] } }
  let opened := (split.searchJump 0).1.openDoc (doc a 4)
  let refreshing := opened.searchTypeTick.1
  let done ← finish refreshing
  check "opening a result in a blank split keeps both groups navigable"
    (refreshing.search.running.isSome && refreshing.search.hits.size == 3 &&
      done.search.hits.size == 3 && done.panel.searchSel == 0 &&
      (done.searchJump 1).1.activeGroup == 1 && (done.searchJump 0).1.doc.path == a) ""
  let protectedTab := done.modifyDoc fun d => { d with readOnly := true }
  let removed := { done with other? := none }
  for changed in [protectedTab, removed] do
    check "a permission change or removed tab invalidates search"
      (changed.searchTypeTick.1.search.hits.isEmpty &&
        changed.replaceConfirmText.toOption.isNone) ""

/-- The job's checks on a temporary tree: batches in order, the first after the first file with a
hit, batches and answer together equal the whole search; 20,000 hits at most. -/
def jobChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let root ← IO.FS.realPath root
  for i in [0:12] do
    let body := if i % 3 == 1 then "a needle\nneedle b\n" else "nothing here\n"
    Ideil.Rt.IO.writeFile (root / s!"f{if i < 10 then "0" else ""}{i}.txt") body
  let (all, cutAll) ← Ideil.Project.Search.searchFiles root "needle"
  let got ← IO.mkRef (#[] : Array Ideil.Project.Search.Progress)
  let (rest, cut) ← Ideil.Project.Search.searchFiles root "needle"
    (emit := some fun p => got.modify (·.push p)) (everyMs := 0)
  let ps ← got.get
  let streamed := ps.foldl (· ++ ·.hits) #[] ++ rest
  check "job: batches plus the answer are the whole search"
    (streamed == all && !cut && !cutAll && all.size == 8) s!"{all.size} {streamed.size}"
  check "job: the first batch right after the first file with a hit"
    (ps[0]?.any fun p => p.upTo == root / "f01.txt" && p.done == 2 && p.total == 12 &&
      p.hits.size == 2) s!"{repr (ps.map (·.done))}"
  check "job: batches go in path order"
    (ps.map (·.upTo) == #[root / "f01.txt", root / "f04.txt", root / "f07.txt", root / "f10.txt"])
    s!"{repr (ps.map (·.upTo))}"
  -- the cap: one file with 25,000 matches
  Ideil.Rt.IO.writeFile (root / "many.txt") (String.join (List.replicate 25000 "needle\n"))
  let (capped, cutC) ← Ideil.Project.Search.searchFiles root "needle"
  check "job: 20,000 hits at most, the cut said" (capped.size == 20000 && cutC)
    s!"{capped.size}"

/-- The shell delivers what a running job handed on before the job's own answer. -/
def drainChecks (check : Check) : IO Unit := do
  let sh : Shell := { st := base false }
  pushStreamed (.app (.searchBatch 9 #[] "/w/a" 1 2))
  let sh := pushEvent sh (.app (.searchDone 9 #[] { count := 0 }))
  let (sh, evs1) ← drainJobs sh
  let name (e : Event) : String := match e with
    | .app (.searchBatch ..) => "batch"
    | .app (.searchDone ..) => "done"
    | _ => "other"
  let names := evs1.map name
  check "drainJobs: the batch before the answer" (names == #["batch", "done"]) s!"{names}"
  let (sh, evs2) ← drainJobs sh
  check "search: drainJobs delivers nothing a second time" evs2.isEmpty ""
  -- the first batch waits until the loop has drawn the frame after it: two more drains
  let t ← IO.asTask (pushStreamedShown (.app (.searchBatch 9 #[] "/w/a" 1 2)) (maxMs := 20000))
  waitUntil (return !(← streamed.get).isEmpty) 10000 (stepMs := 1)
  let (sh, es1) ← drainJobs sh
  let (_, es2) ← drainJobs sh
  let got := es1.size + es2.size
  let waited ← IO.wait t
  -- the wait says how it ended: after the two drains, not at its time limit (20 s)
  check "first batch: the job goes on after two drains, not at the time limit"
    (waited matches .ok true && got == 1)
    s!"{got} {match waited with | .ok b => toString b | .error e => toString e}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  typedChecks check
  goToFileChecks check
  pureChecks check
  reducerChecks check
  countChecks check
  identityChecks check
  sourceChecks check
  coverageChecks check
  jobChecks check
  drainChecks check

end SearchScaleTests
