/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Embedded
import Ideil.UI.EngineBridge
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events

/-!
# The inputs an engine lists for its check

Checks of the pure parts of `Ideil.Engine.Embedded.inputs` and of the stamps of native libraries:

1. a file is the toolchain's by whole path components of its folder (`inToolchainLib`): a folder
   whose name only begins with the name of the toolchain's library is not it;
2. the files that an import of a module reads (`importParts`): the `.olean` first, the server and
   private parts of a `module` file, the compiled code; for a file that is not a `module` file the
   `.olean` and the compiled code alone;
3. the interval of the periodic question about the inputs (`EngineBridge.inputsIntervalMs`): the
   poll interval while a round is short, else the share's multiple of its measured duration, so a
   round takes at most that part of one core;
4. the two parts of the inputs (`Engine.InputsScope`): a file is of the part `packages` by the
   `.lake/packages` folder of the workspace that holds the document (`inPackagesOf`); a question
   about one part looks at that part alone, and a change found in either part stays a change for a
   question about the other (`InputsBase.check`);
5. the bridge's schedule (`askInputs`) with answers of injected durations: the first question of an
   epoch asks every input and its time stretches no interval; the part `own` is asked every 2 s and
   the part `packages` on its own interval; a slow round of the part `packages` stretches that
   part's interval only; a round of every input asked for (a focus, a save) is one round, at once,
   and measures nothing; changed settings ask for one; the projects' settings are compared every
   2 s; the terminal's focus event, the GUI's window focus and a save move the counter the bridge
   reads (`State.inputsWanted`);
6. a native library that this process loaded keeps the stamp it had before the load
   (`noteLoaded`): a later record of the same file does not replace it, so a library rebuilt after
   the load stays a change.
-/

namespace LeanTests.EngineInputs

open Ideil.Engine.Embedded
open LeanTests.Support (Check withTempDir)

/-- Item 4 of the module docstring: the part of a file, and the answers about one part. -/
def checkParts (check : Check) : IO Unit := do
  let doc : System.FilePath := "/w/P/B.lean"
  check "engine inputs: a file under the packages folder of the workspace that holds the document \
      is of the part packages; the workspace's own and a path dependency's build products are not"
    (inPackagesOf doc "/w/.lake/packages/mathlib/.lake/build/lib/lean/Mathlib/A.olean" &&
     !inPackagesOf doc "/w/.lake/build/lib/lean/P/A.olean" &&
     !inPackagesOf doc "/dep/.lake/build/lib/lean/D.olean" &&
     !inPackagesOf doc "/other/.lake/packages/x/X.olean" &&
     -- a document inside a package clone: its own package's products are its own
     !inPackagesOf "/w/.lake/packages/m/M/A.lean" "/w/.lake/packages/m/.lake/build/M/B.olean" &&
     inPackagesOf "/w/.lake/packages/m/M/A.lean" "/w/.lake/packages/m/.lake/packages/b/B.olean" &&
     -- a path that is not absolute is read as the more often asked part
     !inPackagesOf "w/P/B.lean" "w/.lake/packages/x/X.olean" &&
     !inPackagesOf doc ".lake/packages/x/X.olean" &&
     -- whole components only
     !inPackagesOf doc "/w/.lake/packagesx/x/X.olean" &&
     !inPackagesOf doc "/w/x.lake/packages/x/X.olean") ""
  withTempDir fun tmp => do
    let own := tmp / "own.olean"
    let pkg := tmp / "pkg.olean"
    IO.FS.writeFile own "own"
    IO.FS.writeFile pkg "pkg"
    let file (m : String) (p : System.FilePath) (inPackages : Bool) : IO InputFile := do
      let some (mtimeNs, size) ← fileStamp p | throw (IO.userError s!"no stamp of {p}")
      return { module := m, path := p, mtimeNs, size, inPackages }
    let base : InputsBase :=
      { importAt := 0, files := #[← file "Own" own false, ← file "Pkg" pkg true] }
    let (_, before) ← base.check .all
    IO.sleep 20
    IO.FS.writeFile pkg "pkg rebuilt"
    let (b1, ownAnswer) ← base.check .own
    let (b2, pkgAnswer) ← b1.check .packages
    let (_, ownAfter) ← b2.check .own
    let (_, allAnswer) ← base.check .all
    check "engine inputs: a question about the part own does not look at the packages; one about \
        the packages finds their change; a later question about the part own then answers the \
        change too"
      (before.isNone && ownAnswer.isNone && pkgAnswer == some "Pkg" && ownAfter == some "Pkg" &&
       allAnswer == some "Pkg") s!"{before} {ownAnswer} {pkgAnswer} {ownAfter} {allAnswer}"
    let tainted : InputsBase := { base with tainted? := some "T" }
    check "engine inputs: a list made while a file was written answers its change for each part"
      ((← tainted.check .own).2 == some "T" && (← tainted.check .packages).2 == some "T") ""

/-- An engine that states nothing but answers every question about its inputs with `unchanged`,
after `delay scope` ms, and records the parts it was asked about in `asked`. -/
def scopeEngine (asked : IO.Ref (Array Ideil.Engine.InputsScope))
    (delay : IO.Ref (Ideil.Engine.InputsScope → Nat)) : Ideil.Engine.Engine :=
  { openDoc := fun _ _ => pure (), update := fun _ _ => pure (), diagnostics := pure #[],
    status := pure { busy := false, label := "embedded", progressLine := none,
                     lastError := none, finished := some 0 },
    goalsAt := fun _ => pure none, waitIdle := fun _ => pure true, restart := pure (),
    shutdown := pure (),
    inputs := fun scope => do
      asked.modify (·.push scope)
      IO.sleep ((← delay.get) scope).toUInt32
      pure (.unchanged 1) }

open Ideil.UI.EngineBridge in
/-- Item 5 of the module docstring: the bridge's schedule of the two parts. -/
def checkSchedule (check : Check) : IO Unit := do
  let br ← new {} "/w/a.lean"
  let asked ← IO.mkRef (#[] : Array Ideil.Engine.InputsScope)
  let delay ← IO.mkRef (fun (_ : Ideil.Engine.InputsScope) => (0 : Nat))
  let eng := scopeEngine asked delay
  let settle : IO Unit := do
    for _ in [0:1000] do
      if !(← br.sh.inputsBusy.get) then break
      IO.sleep 2
  let ask (loc : Local) (now : Nat) : IO Local := do
    let l ← askInputs br loc now (some eng)
    settle
    return l
  -- the first question of an epoch: every input, at once; its 60 ms (a listing) stretch nothing
  delay.set fun s => if s == .all then 60 else 0
  let l0 ← ask (← br.loc.get) 1000
  check "engine inputs: the first question of an epoch asks every input, and its time (the list) \
      stretches neither interval"
    ((← asked.get) == #[.all] && (← br.sh.ownCostMs.get) == 0 && (← br.sh.pkgCostMs.get) == 0 &&
     l0.lastOwnMs == 1000 && l0.lastPkgMs == 1000) s!"{repr (← asked.get)}"
  asked.set #[]
  -- confirmed; the packages' last periodic round took 1 s (interval 100 s)
  br.sh.pkgCostMs.set 1000
  delay.set fun s => if s == .packages then 50 else 0
  let c0 := { l0 with inputsEpoch? := some (← br.sh.opEpoch.get), lastOwnMs := 10000,
                      lastPkgMs := 10000, lastSettingsMs := 10000 }
  let c1 ← ask c0 11000
  let n1 := (← asked.get).size
  let c2 ← ask c1 12000
  let c3 ← ask c2 109000
  let c4 ← ask c3 110000
  check "engine inputs: the part own is asked every 2 s while the packages' interval is 100 s; \
      the packages are asked when it is over, not before"
    (n1 == 0 && (← asked.get) == #[.own, .own, .packages] && c2.lastOwnMs == 12000 &&
     c3.lastPkgMs == 10000 && c4.lastPkgMs == 110000 && c4.lastOwnMs == 109000)
    s!"{n1} {repr (← asked.get)} {c4.lastOwnMs} {c4.lastPkgMs}"
  let ownMs ← br.sh.ownCostMs.get
  let pkgMs ← br.sh.pkgCostMs.get
  check "engine inputs: a slow round of the packages (50 ms, as under load) sets the packages' \
      interval only; the part own keeps its 2 s"
    (pkgMs ≥ 50 && ownMs < 20 &&
     inputsIntervalMs 2000 100 ownMs == 2000 && inputsIntervalMs 2000 100 pkgMs ≥ 5000)
    s!"own {ownMs} packages {pkgMs}"
  asked.set #[]
  -- both parts due at once: the part own first, the packages in the next round
  let d1 ← ask c4 300000
  let _ ← ask d1 300001
  check "engine inputs: with both parts due, the part own goes first and the packages follow"
    ((← asked.get) == #[.own, .packages]) s!"{repr (← asked.get)}"
  asked.set #[]
  -- a round of every input asked for: at once, one round, not measured
  br.sh.ownCostMs.set 7
  br.sh.pkgCostMs.set 70
  let e0 := { c4 with lastOwnMs := 400000, lastPkgMs := 400000, lastSettingsMs := 400000,
                      inputsAllNow := true }
  let e1 ← ask e0 400500
  let e2 ← ask e1 400600
  check "engine inputs: a round of every input asked for comes at once, one round for one \
      request, and changes neither measured time"
    ((← asked.get) == #[.all] && !e1.inputsAllNow && e2.lastOwnMs == 400500 &&
     (← br.sh.ownCostMs.get) == 7 && (← br.sh.pkgCostMs.get) == 70) s!"{repr (← asked.get)}"
  asked.set #[]
  -- asked for while no engine in front states a finished check: dropped (that engine is asked
  -- about every input once it states one)
  let f1 ← askInputs br { e0 with inputsAllNow := true } 400500 none
  settle
  check "engine inputs: a round of every input asked for while no engine in front states a \
      finished check is dropped"
    ((← asked.get).isEmpty && !f1.inputsAllNow) s!"{repr (← asked.get)}"
  -- changed settings ask for a round of every input
  br.sh.settingsChanged.set #[("/w/elsewhere.lean", 1)]
  let st : Ideil.UI.State := {}
  let (g1, _) ← takeInputs br st { e0 with inputsAllNow := false } 400500
  check "engine inputs: changed settings of a project ask for a round of every input"
    g1.inputsAllNow ""
  -- the counter the bridge reads
  let st1 := (Ideil.UI.update st (.focus true)).1
  let st2 := (Ideil.UI.update st1 (.focus false)).1
  check "engine inputs: the terminal's focus event asks for every input once; losing the focus \
      does not"
    (st1.inputsWanted == st.inputsWanted + 1 && st2.inputsWanted == st1.inputsWanted) ""
  check "engine inputs: the GUI window coming back to the front asks for every input; staying in \
      front, the first frame and going to the back do not"
    ((st.noteWindowFocus (some false) true).inputsWanted == st.inputsWanted + 1 &&
     (st.noteWindowFocus (some true) true).inputsWanted == st.inputsWanted &&
     (st.noteWindowFocus none true).inputsWanted == st.inputsWanted &&
     (st.noteWindowFocus (some true) false).inputsWanted == st.inputsWanted) ""
  let (st3, cs) := LeanTests.Support.cmd st .save
  let saves := cs.any fun | .save | .saveAs .. | .saveAll => true | _ => false
  check "engine inputs: a save asks for every input"
    (saves && st3.inputsWanted == st.inputsWanted + 1) s!"{saves} {st3.inputsWanted}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let lib := "/opt/lean/lib/lean"
  check "engine inputs: a file is the toolchain's by whole components of its folder"
    (inToolchainLib lib "/opt/lean/lib/lean/Init/Prelude.olean" &&
     inToolchainLib lib "/opt/lean/lib/lean" &&
     !inToolchainLib lib "/opt/lean/lib/lean-x/Lean/Foo.olean" &&
     !inToolchainLib lib "/opt/lean/lib/leanx/Foo.olean" &&
     !inToolchainLib lib "/w/.lake/build/lib/lean/Lean/Foo.olean") ""
  let parts := importParts "/w/.lake/build/lib/lean/A/B.olean"
  check "engine inputs: an import of a module reads its .olean, its server and private parts and \
      its compiled code, the .olean first"
    (parts.map toString == #["/w/.lake/build/lib/lean/A/B.olean",
      "/w/.lake/build/lib/lean/A/B.olean.server", "/w/.lake/build/lib/lean/A/B.olean.private",
      "/w/.lake/build/lib/lean/A/B.ir.sig", "/w/.lake/build/lib/lean/A/B.ir"])
    s!"{parts}"
  let plain := importParts "/w/.lake/build/lib/lean/A/B.olean" (isModule := false)
  check "engine inputs: an import of a file that is not a module file reads its .olean and its \
      compiled code, not the parts of the other levels"
    (plain.map toString == #["/w/.lake/build/lib/lean/A/B.olean",
      "/w/.lake/build/lib/lean/A/B.ir.sig", "/w/.lake/build/lib/lean/A/B.ir"]) s!"{plain}"
  let iv := Ideil.UI.EngineBridge.inputsIntervalMs
  let cfg : Ideil.UI.EngineBridge.Config := {}
  check "engine inputs: the periodic question comes every 2 s while a round takes at most 20 ms, \
      then 100 times the duration of a round (at most 1 % of one core); share 0 keeps 2 s"
    (cfg.inputsPollMs == 2000 && cfg.inputsCoreShare == 100 &&
     iv 2000 100 0 == 2000 && iv 2000 100 20 == 2000 && iv 2000 100 21 == 2100 &&
     iv 2000 100 150 == 15000 && iv 2000 0 150 == 2000 &&
     -- the share bound: a round of `c` ms in an interval of `iv … c` ms is at most 1 %
     (List.range 400).all fun c => 100 * c ≤ iv 2000 100 c)
    s!"{iv 2000 100 150}"
  checkParts check
  checkSchedule check
  withTempDir fun tmp => do
    let p := tmp / "libprobe.dylib"
    IO.FS.writeFile p "first"
    let before ← fileStamp p
    noteLoaded p before
    IO.sleep 20
    IO.FS.writeFile p "second build"
    noteLoaded p (← fileStamp p)
    let kept := (← loadedLibs.get).find? (·.1 == p) |>.map (·.2)
    check "engine inputs: a library keeps the stamp it had when this process loaded it; a later \
        record does not replace it"
      (before.isSome && kept == some before && (← fileStamp p) != before) s!"{kept} {before}"
    check "engine inputs: the reason of a library changed after its load names the file"
      (libChangedWhy p == "libprobe.dylib changed after its engine loaded it") (libChangedWhy p)

end LeanTests.EngineInputs
