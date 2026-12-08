/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.LargeFileKeys
import LeanTests.DocumentPool

/-!
# The engine bridge's rows of many hidden tabs

`EngineBridge.publish` makes one row for each tab that is not the followed one. For each tab it
asks whether a row of that path is made already, whether workspace trust refuses the tab's folder
(`EngineBridge.hiddenTabs`), and which kept engine holds the tab's file
(`EngineBridge.memberIndex`). Each question is one look-up in a hash table, so the work of one
publish is linear in the number of tabs.

`timing` (a timing unit):

* the cost: `hiddenTabs` over 40,000 tab paths (a tenth of them refused, every eighth a second tab
  of a path before it) and over 5,000 such paths, interleaved; the large list's median at most
  12 × the small one's (the paths are 8 × as many) plus a fixed allowance. A scan of the paths
  before each path makes the large list about 64 × as slow;
* the cost of the index of the kept engines: `memberIndex` of a pool of 16,000 members (each with
  its key and two documents, one of them a document of an earlier member too) and of 2,000,
  interleaved; the large pool's median at most 12 × the small one's (the members are 8 × as
  many) plus a fixed allowance. A search of the members for each key makes the large pool about
  64 × as slow;
* the states of the index: for each key and document of the first 300 members and of the last
  300, the index gives the first member, in the pool's order, that has it as its key or among its
  documents;
* the states: `hiddenTabs` keeps the first tab of each path in order with its refusal; one publish
  of a window of 300 Lean tabs in a folder that trust refuses, with a second tab of one file, gives
  one `restricted` row for each file and none for the second tab.
-/

namespace HiddenTabsPublish

open Ideil.Core Ideil.UI
open LeanTests.Support (Check Span)

/-- A window of `n` saved Lean tabs in folder `dir` (each its own file `tab <i>.lean`), a second tab
of the first file, and the active tab `Active.lean` last. -/
def window (dir : System.FilePath) (n : Nat) : State :=
  let tab (name : String) : EditorDoc := ({ doc := { path := dir / name } } : EditorDoc).withLang
  let docs := (Array.range n).map (fun i => tab s!"tab {i}.lean")
  let docs := docs ++ #[tab "tab 0.lean", tab "Active.lean"]
  { docs, active := docs.size - 1, cols := 200, rows := 40 }

/-- One publish of `s` from a new bridge whose followed tab is `s`'s active one, trust due: the
rows of the hidden tabs. -/
def rowsOf (s : State) : IO (Array Board.Row) := do
  let br ← EngineBridge.new { kind := .supervised, checker := .off } s.doc.path
  let loc ← br.loc.get
  let (loc, _) ← EngineBridge.publish br s loc 0 none
  return loc.hiddenRows

/-- The path of tab file `j`. -/
def pathOf (j : Nat) : String := s!"/w/projects/workspace/src/Module/Part{j}.lean"

/-- `n` tab paths: every eighth names the path four before it again; the rest are distinct. -/
def paths (n : Nat) : Array String :=
  (Array.range n).map fun i => pathOf (if i % 8 == 7 then i - 4 else i)

/-- The paths of the files `j < n` with `j % 10 = 0`: the refused ones. -/
def refusedOf (n : Nat) : Std.HashSet String :=
  (Array.range n).foldl (init := {}) fun r j => if j % 10 == 0 then r.insert (pathOf j) else r

/-- The work that `hiddenTabs` must do on `paths n`: the first tab of each path, in order. -/
def expected (n : Nat) : Array (Nat × Bool) := Id.run do
  let ps := paths n
  let r := refusedOf n
  let mut out := #[]
  for i in [0:n] do
    if i % 8 != 7 then out := out.push (i, r.contains ps[i]!)
  return out

/-- The median time of `hiddenTabs` on `paths n` over 9 measurements, and whether each gave
`expected n`. -/
def cost (n : Nat) : IO (Span × Bool) := do
  let (ps, r, want) := (paths n, refusedOf n, expected n)
  let ok ← IO.mkRef true
  let t ← LargeFileKeys.medianTime 9 do
    let got ← IO.lazyPure fun _ => EngineBridge.hiddenTabs ps r
    if got != want then ok.set false
  return (t, ← ok.get)

/-- The rows of a refused window of 300 tabs: one `restricted` row for each of the 300 files (the
second tab of the first file gives none). -/
def windowRows (check : Check) : IO Unit := LeanTests.Support.withRtTempDir fun dir => do
  let before ← Ideil.Project.Trust.override.get
  -- trust on with no record: every folder is restricted
  Ideil.Project.Trust.override.set (some (.store none))
  try
    let rows ← rowsOf (window dir 300)
    check "hidden tabs: a publish gives one restricted row for each hidden file, none for the \
      second tab of a file"
      (rows.size == 300 && rows.all (·.verdict.engine.any (·.1 == .restricted)) &&
        (rows.map (·.path)).toList.eraseDups.length == 300) s!"{rows.size}"
  finally
    Ideil.Project.Trust.override.set before

/-- A pool of `n` members on one stand-in engine: member `i` has the key `key i` and holds the
documents `doc i` and `doc (i - 3)`, so each document from the fourth member on is also one of an
earlier member. -/
def poolOf (n : Nat) : IO (Ideil.Engine.Pool EngineBridge.DocMember) := do
  let rev ← IO.mkRef 0
  let (engine, guard) ← EngineBridge.Guard.wrap true rev 0 LeanTests.DocumentPool.nullEngine
  let members := (Array.range n).map fun i =>
    ({ key := s!"/w/keys/Key{i}.lean", engine,
       state := { kind := .supervised, root := none, guard,
                  docs := #[s!"/w/docs/Doc{i}.lean", s!"/w/docs/Doc{i - 3}.lean"] } } :
      Ideil.Engine.Pool.Member EngineBridge.DocMember)
  return { members }

/-- Whether the index of `pool` gives, for each key and document of the members `from_ ≤ i < to`,
the first member that has it as its key or among its documents. -/
def indexAgrees (pool : Ideil.Engine.Pool EngineBridge.DocMember) (from_ to : Nat) : Bool :=
  let idx := EngineBridge.memberIndex pool
  (pool.members.extract from_ to).all fun m =>
    (#[m.key] ++ m.state.docs).all fun k =>
      (idx[k]?.map (·.key)) ==
        (pool.members.find? fun x => x.key == k || x.state.docs.contains k).map (·.key)

/-- The median time of `memberIndex` on a pool of `n` members over 9 measurements, and whether
the index agrees with a search of the members at both ends of the pool (`indexAgrees`). -/
def indexCost (n : Nat) : IO (Span × Bool) := do
  let pool ← poolOf n
  let sizes ← IO.mkRef true
  let t ← LargeFileKeys.medianTime 9 do
    let k ← IO.lazyPure fun _ => (EngineBridge.memberIndex pool).size
    -- (every key, and every document but the three that only the first members hold twice)
    if k != 2 * n then sizes.set false
  return (t, (← sizes.get) && indexAgrees pool 0 (min n 300) &&
    indexAgrees pool (n - min n 300) n)

/-- The timing unit: `hiddenTabs` over 40,000 paths against 5,000, `memberIndex` over 16,000
members against 2,000, and a publish of 300 tabs (see the module doc). -/
def timing (check : Check) : IO Unit := do
  windowRows check
  let m ← LeanTests.Support.measureTwice do
    let (a, okA) ← cost 5000
    let (b, okB) ← cost 40000
    return { bounds := #[("hidden tabs: the rows of 40,000 tabs at most 12 × the work of 5,000",
               b, 12 * a + .ofMs 1)]
             states := #[("hidden tabs: the first tab of each path, in order, with its refusal",
               okA && okB)]
             detail := note!"{a.msFloatText} ms for 5,000 tabs, {b.msFloatText} ms for 40,000" }
  LeanTests.Support.say note!"timing hidden tabs: {m.detail}"
  m.report check
  let m ← LeanTests.Support.measureTwice do
    let (a, okA) ← indexCost 2000
    let (b, okB) ← indexCost 16000
    return { bounds := #[("hidden tabs: the index of 16,000 kept engines at most 12 × the work \
               of 2,000", b, 12 * a + .ofMs 1)]
             states := #[("hidden tabs: the index gives the first member that has a key or a \
               document, as a search of the members does", okA && okB)]
             detail := note!"{a.msFloatText} ms for 2,000 members, {b.msFloatText} ms for 16,000" }
  LeanTests.Support.say note!"timing the index of the kept engines: {m.detail}"
  m.report check

end HiddenTabsPublish
