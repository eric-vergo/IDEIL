/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.AutoBlueprint
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-!
# The auto-blueprint extractor

Run from `LeanTests/Engine.lean`'s `main` (`ideil-engine-test`):

1. **Pure** (`pure'`, in every run): the cache directory's rules, the axiom classes and their order
   (the verso-blueprint fork's), the Verso documents, the path packages of a manifest, the
   script route's text.
2. **The fixture** (`fixture`, `ideil-engine-test --auto-blueprint` alone: it builds Lake
   projects): a copy of `tests/fixtures/autobp` built with IDEiL's toolchain;
   - restricted mode refuses the request and starts nothing;
   - a trusted run through the worker: the declarations, kinds, statuses (`sorry` here, depending
     on a `sorry`, an axiom, a compiler-trusted axiom), private declarations, an edge only through
     an auxiliary lemma, a `module` file's bodies, docstrings, positions, the `.ilean` uses, the
     two modules that declare one name;
   - the cache: a second run starts nothing; a rebuilt module is read again, the others not; a
     source module without build output is reported;
   - the script route under the other installed toolchains (4.34.1, 4.36.0-rc2), each skipped,
     named, when it is not installed.
-/

namespace LeanTests.AutoBlueprint

open LeanTests.Support (Check)
open Ideil.Project Ideil.Project.AutoBlueprint
open Ideil.Project.AutoBlueprintCore (Node)

/-- `check` with an empty detail by default. -/
def ck (check : Check) (name : String) (ok : Bool) (detail : String := "") : IO Unit :=
  check name ok detail

/-! ## 1. Pure -/

/-- The pure checks. -/
def pure' (check : Check) : IO Unit := do
  ck check "autobp dirFor: IDEIL_AUTOBP=<dir> / off"
    (dirFor (some "/c") none (some "/h") none true == some "/c" &&
      dirFor (some "off") none (some "/h") none true == none)
  ck check "autobp dirFor: IDEIL_HOME, IDEIL_CONFIG, the macOS cache folder"
    (dirFor none none (some "/h") none true (some "/ih") ==
        some (("/ih" : System.FilePath) / "autobp") &&
      dirFor none (some "/x/config") (some "/h") none true ==
        some (("/x" : System.FilePath) / "autobp") &&
      dirFor none (some "off") (some "/h") none true == none &&
      dirFor none none (some "/h") none true ==
        some (("/h" : System.FilePath) / "Library" / "Caches" / "ideil" / "autobp"))
  ck check "autobp axiom classes: the fork's four, sorry first, the standard three last"
    (AutoBlueprintCore.axiomClass ``sorryAx == "sorry" &&
      AutoBlueprintCore.axiomClass ``propext == "standard" &&
      AutoBlueprintCore.axiomClass `foo._native.native_decide.ax_1_1 == "compiler-trusted" &&
      AutoBlueprintCore.axiomClass `my_axiom == "other" &&
      AutoBlueprintCore.sortAxioms #[``propext, `x._native.d.ax_1, `my_axiom, ``sorryAx,
          ``propext] == #[``sorryAx, `my_axiom, `x._native.d.ax_1, ``propext])
  let mk (n : Lean.Name) (imports : Array Lean.Name) : Mod :=
    { file := { module := n, ilean := "", source := "", pkgDir := "", package := "" }
      package := "", imports, declared := #[], ilean := none }
  let docs := closeOver #[mk `A #[`Mathlib], mk `B #[`VersoBlueprint], mk `C #[`B],
    mk `D #[`A]] fun n => isVersoModule n
  ck check "autobp documents: a module importing Verso, and one importing such a module"
    (docs.contains `B && docs.contains `C && !docs.contains `A && !docs.contains `D &&
      isVersoModule `VersoManual.Doc && !isVersoModule `Mathlib.Data)
  let manifest := "{\"packages\":[{\"type\":\"git\",\"name\":\"mathlib\"},\
    {\"type\":\"path\",\"name\":\"Lib\",\"dir\":\"./Lib\"}]}"
  ck check "autobp path packages: only the manifest's path entries, below the root"
    (pathPackages "/r" manifest == #[{ name := "Lib", dir := ("/r" : System.FilePath) / "Lib" }])
  ck check "autobp script route: the extractor's own text with a main"
    (coreSource.startsWith "/-\nReleased under Apache 2.0" &&
      (scriptText.splitOn "def formatTag").length == 2 &&
      (scriptText.splitOn "unsafe def main").length == 2)

/-! ## 2. The fixture -/

/-- `lake build` in `dir` with toolchain `t`'s own Lake (full path, never elan's default);
`false` when the toolchain is not installed or the build failed. -/
def build (t : String) (dir : System.FilePath) : IO Bool := do
  let lake := (← elanHome) / "toolchains" / elanDirName t / "bin" / "lake"
  unless ← lake.pathExists do return false
  let o ← IO.Process.output { cmd := lake.toString, args := #["build"], cwd := some dir }
  if o.exitCode != 0 then IO.eprintln s!"lake build ({t}) in {dir}:\n{o.stdout}\n{o.stderr}"
  return o.exitCode == 0

/-- A copy of the fixture in `dir` with toolchain `t`. -/
def copyFixture (dir : System.FilePath) (t : String) : IO Unit := do
  let o ← IO.Process.output
    { cmd := "cp", args := #["-R", "tests/fixtures/autobp/.", dir.toString] }
  if o.exitCode != 0 then throw (IO.userError s!"cp: {o.stderr}")
  IO.FS.writeFile (dir / "lean-toolchain") (t ++ "\n")

/-- The node named `n` in `es`. -/
def node? (es : Array Entry) (n : String) : Option Node :=
  es.findSome? fun e => e.data.nodes.find? (·.name.toString == n)

/-- The status of node `n`, `""` when there is none. -/
def statusOf (es : Array Entry) (n : String) : String := ((node? es n).map (·.status)).getD ""

/-- Whether node `n` uses `m` with edge kind `k`. -/
def uses (es : Array Entry) (n m k : String) : Bool :=
  (node? es n).any fun x => x.uses.any fun u => u.name.toString == m && u.kind == k

/-- The checks on a built copy of the fixture (see the module docstring). -/
def fixture (check : Check) : IO Unit := LeanTests.Support.withTempDir fun tmp => do
  let proj := tmp / "proj"
  IO.FS.createDirAll proj
  copyFixture proj ideilToolchain
  let built ← build ideilToolchain proj
  ck check "autobp fixture: built with IDEiL's toolchain" built
  unless built do return
  let cache := tmp / "cache"
  -- restricted mode: nothing runs
  let old ← Trust.override.get
  let empty := tmp / "trust-empty"
  IO.FS.writeFile empty ""
  Trust.override.set (some (.store (some empty)))
  let (r0, e0) ← try run proj {} (some (some cache)) finally Trust.override.set old
  ck check "autobp restricted: refused, no data, nothing written"
    (r0.refused && !r0.ok && e0.isEmpty && r0.route.isEmpty &&
      (r0.message.splitOn "Restricted mode").length == 2 && !(← cache.pathExists))
    s!"{repr r0}"
  -- trusted: through a worker
  let (s, es) ← run proj {} (some (some cache))
  ck check "autobp worker run: ok, every module read by the worker"
    (s.ok && s.route == "worker" && s.extracted == 4 && s.cached == 0 && s.unbuilt.isEmpty)
    s!"{repr s}"
  ck check "autobp counts: 19 declarations, 8 statement and 6 proof edges"
    (s.declarations == 19 && s.statementEdges == 8 && s.proofEdges == 6 && s.sorryHere == 1 &&
      s.dependsOnSorry == 1) s!"{repr s}"
  ck check "autobp skipped: the second module declaring a name, and its importer"
    (s.skipped.map (·.1) == #[`AutoBpFix.Dup2, `AutoBpFix.Dup3] &&
      (s.skipped[0]!.2.splitOn "dupName").length == 2) s!"{repr s.skipped}"
  ck check "autobp status: sorry here, depending on a sorry, an axiom, proved"
    (statusOf es "open_question" == "sorry-here" && statusOf es "uses_open" == "depends-on-sorry" &&
      statusOf es "my_axiom" == "axiom" && statusOf es "uses_axiom" == "proved" &&
      uses es "uses_open" "open_question" "proof")
  ck check "autobp axioms: the project's axiom as other, native_decide's as compiler-trusted"
    ((node? es "uses_axiom").any
        (·.axioms.any fun a => a.name == `my_axiom && a.«class» == "other") &&
      (node? es "by_native").any (·.axioms.any (·.«class» == "compiler-trusted")) &&
      (node? es "open_question").any (·.axioms.any (·.«class» == "sorry")))
  let hidden := (node? es "_private.AutoBpFix.Sorry.0.hidden").any fun n =>
    n.isPrivate && n.display == `hidden && n.signature.startsWith "hidden :"
  ck check "autobp private: a node under its private name, shown and printed as written"
    (hidden && uses es "uses_hidden" "_private.AutoBpFix.Sorry.0.hidden" "proof")
  ck check "autobp helpers: an edge reached only through an auxiliary lemma"
    (uses es "first" "two_ne" "proof" && uses es "first" "safeHead" "proof")
  ck check "autobp kinds: inductive, structure, class, instance; companions are not nodes"
    ((node? es "Tree").any (·.kind == "inductive") &&
      (node? es "Point").any (·.kind == "structure") &&
      (node? es "HasSize").any (·.kind == "class") &&
      (node? es "instHasSizeTree").any (·.kind == "instance") &&
      ["Tree.node", "Tree.rec", "Tree.casesOn", "Point.x", "Point.mk", "HasSize.size"].all
        fun n => (node? es n).isNone)
  ck check "autobp module file: bodies read, statement edges, simp attribute"
    (statusOf es "Tree.size_pos" == "proved" && uses es "Tree.size_pos" "Tree.size" "statement" &&
      (node? es "Point.origin_x").any (·.attrs.contains "simp"))
  ck check "autobp docstring and position (0-based line, UTF-16 column)"
    ((node? es "open_question").any fun n =>
      n.doc.any (·.startsWith "Not proved yet.") &&
        n.selection.any fun r => r.start.line == 3 && r.start.character == 8)
  let sorryE := es.find? (·.module == `AutoBpFix.Sorry)
  ck check "autobp uses from the .ilean file"
    (sorryE.any fun e => e.source == "AutoBpFix/Sorry.lean" &&
      e.refs.any fun r => r.name == "open_question" && r.range.start.line == 5 &&
        r.parent == some "uses_open") s!"{repr (sorryE.map (·.refs))}"
  -- the source excerpts' highlighting: what each declaration's source mentions, and the hovers
  ck check "autobp occurrences: the declaration's own name and the constants its source mentions"
    ((node? es "Tree.size_pos").any fun n =>
      n.occurrences.any (fun o => o.name == `Tree.size_pos && o.isDef) &&
        n.occurrences.any (fun o => o.name == `Tree.size && !o.isDef) &&
        n.occurrences.any (fun o => o.name == `Tree) &&
        n.occurrences.all fun o => n.range.any fun r => r.start.line ≤ o.range.start.line &&
          o.range.start.line ≤ r.end.line)
    s!"{repr ((node? es "Tree.size_pos").map (·.occurrences))}"
  let basicE := es.find? (·.module == `AutoBpFix.Basic)
  ck check "autobp hovers: each mentioned constant once, with its signature and docstring"
    (basicE.any fun e =>
      let hs := e.data.hovers
      hs.any (fun h => h.name == `Tree.size && (h.signature.splitOn "Tree → Nat").length > 1 &&
          h.doc.any (·.startsWith "The number of nodes and leaves.")) &&
        hs.any (fun h => h.name == `Nat) &&
        (hs.map (·.name.toString)).toList.eraseDups.length == hs.size)
    s!"{repr (basicE.map (·.data.hovers.map (·.name)))}"
  let pdir := projectDir cache (← ConfigDir.canonical proj.toString)
  let index ← ConfigDir.readText? (pdir / "index.json")
  ck check "autobp cache: index and module files written"
    (index.any (fun t => (t.splitOn indexTag).length == 2) &&
      (← (pdir / "modules" / "AutoBpFix.Sorry.json").pathExists))
  -- the cache: nothing starts when nothing changed
  let (s2, es2) ← run proj {} (some (some cache))
  ck check "autobp cache: a second run reads no module"
    (s2.ok && s2.route == "cache" && s2.extracted == 0 && s2.cached == 4 &&
      s2.declarations == 19 && statusOf es2 "uses_open" == "depends-on-sorry") s!"{repr s2}"
  -- a changed module is read again, the others are not
  let src := proj / "AutoBpFix" / "Sorry.lean"
  let text ← IO.FS.readFile src
  IO.FS.writeFile src (text.replace "n + 0 = n := by sorry" "n + 0 = n := by simp")
  let rebuilt ← build ideilToolchain proj
  let (s3, es3) ← run proj {} (some (some cache))
  ck check "autobp cache: the rebuilt module read again, the unchanged ones kept"
    (rebuilt && s3.ok && s3.route == "worker" && s3.extracted ≥ 1 && s3.cached ≥ 2 &&
      statusOf es3 "open_question" == "proved" && statusOf es3 "uses_open" == "proved")
    s!"{repr s3}"
  IO.FS.writeFile (proj / "AutoBpFix" / "Later.lean") "theorem later : True := trivial\n"
  let (s4, _) ← run proj {} (some (some cache))
  ck check "autobp unbuilt: a source module without build output is reported"
    (s4.ok && s4.unbuilt == #[`AutoBpFix.Later] && s4.extracted == 0) s!"{repr s4}"
  -- the script route under the other installed toolchains
  let names := (es.foldl (fun acc e => acc ++ e.data.nodes.map (·.name.toString)) #[]).qsort (· < ·)
  for t in ["leanprover/lean4:v4.34.1", "leanprover/lean4:v4.36.0-rc2"] do
    let lake := (← elanHome) / "toolchains" / elanDirName t / "bin" / "lake"
    unless ← lake.pathExists do
      IO.println s!"skipped: autobp script route under {t} (not installed)"
      continue
    let d := tmp / s!"proj-{elanDirName t}"
    IO.FS.createDirAll d
    copyFixture d t
    let ok ← build t d
    let (st, et) ← run d {} (some none)
    let namesT := (et.foldl (fun acc e => acc ++ e.data.nodes.map (·.name.toString)) #[]).qsort
      (· < ·)
    ck check s!"autobp script route under {t}: the same declarations and statuses"
      (ok && st.ok && st.route == s!"lean --run ({t})" && namesT == names &&
        statusOf et "open_question" == "sorry-here" && uses et "first" "two_ne" "proof" &&
        (node? et "Tree.size_pos").any (·.occurrences.any (·.name == `Tree.size)))
      s!"{repr st} {namesT}"

end LeanTests.AutoBlueprint
