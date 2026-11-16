/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.TrustPrompt
import Ideil.UI.EngineBridge
import Ideil.Project.Build
import LeanTests.Support.Permits
import Ideil.Engine.Pool
import Ideil.UI.Panel

/-!
# Verso and LaTeX blueprint folders, and honest build messages

Run from `LeanTests/CodeSiteUi.lean`'s `run` (`ideil-gui-test`):

1. **Detection** (`detect`): a Verso blueprint is a generator file at the root or `VersoBlueprint`
   in the manifest, never a `blueprint/` folder alone; leanblueprint's layout (each marker file,
   a `\lean{…}` macro in a chapter, no `src/`) is a LaTeX blueprint; a folder of other TeX is
   neither; a workspace can have both; the TeX files are listed for the LaTeX column.
2. **The shell** (`bridge`): the blueprint mirror says LaTeX and not Verso; Blueprint: Build and
   Build and Serve sent to the bridge run no `lake` and say why.
3. **The reducer** (`reducer`): on a LaTeX blueprint, Build, Rebuild (force), Open and Build and
   Serve take the generated site and say first that IDEiL does not build the LaTeX blueprint;
   nothing asks for `lake exe vbp`; in a restricted folder the trust prompt comes first and names
   the LaTeX blueprint, and **Trust** runs the kept command.
4. **The status line** (`summary`): a failing run with no parsed error quotes its last error line
   instead of `0 errors`, from a real `lake build` of a fixture that fails without a Lean error.
-/

namespace LeanTests.BlueprintFolders

open LeanTests.Support (Check withTempDir evs cmd hasJob keys)
open LeanTests.TrustPrompt (base answered pressButton)
open Ideil.UI Ideil.Project

/-- A workspace at `root` with a TOML lakefile and IDEiL's toolchain. -/
def mkWs (root : System.FilePath) : IO Workspace := do
  IO.FS.createDirAll root
  IO.FS.writeFile (root / "lakefile.toml") "name = \"p\"\n"
  IO.FS.writeFile (root / "lean-toolchain") s!"{ideilToolchain}\n"
  return { root, lakefile := root / "lakefile.toml", name := "p",
           toolchain? := some ideilToolchain }

/-- `root/blueprint/<rel>` with `text`. -/
def bp (root : System.FilePath) (rel : String) (text : String := "") : IO Unit := do
  let p := root / "blueprint" / rel
  if let some d := p.parent then IO.FS.createDirAll d
  IO.FS.writeFile p text

/-! ## 1. Detection -/

/-- The detections on temporary folders. -/
def detect (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  -- a bare blueprint/ folder is neither
  let bare ← mkWs (tmp / "bare")
  IO.FS.createDirAll (bare.root / "blueprint")
  check "BP7 detect: a blueprint/ folder alone is no Verso blueprint and no LaTeX one"
    ((← bare.blueprint?).isNone && (← bare.latexBlueprint?).isNone) ""
  -- each leanblueprint marker
  let mut ok := true
  for m in latexMarkers do
    let w ← mkWs (tmp / s!"m-{m}")
    bp w.root s!"src/{m}"
    let l? ← w.latexBlueprint?
    ok := ok && (← w.blueprint?).isNone &&
      l?.any (fun l => l.marker == w.root / "blueprint" / "src" / m &&
        l.srcDir == w.root / "blueprint" / "src" && l.dir == w.root / "blueprint")
  check "BP7 detect: web.tex, plastex.cfg or content.tex in blueprint/src: a LaTeX blueprint" ok ""
  -- a \lean{…} macro in a chapter, no marker file
  let mac ← mkWs (tmp / "macro")
  bp mac.root "src/chapters/primes.tex" "\\begin{theorem}\\lean{Nat.Prime}\\end{theorem}\n"
  bp mac.root "src/macros.tex" "\\newcommand{\\R}{\\mathbb{R}}\n"
  check "BP7 detect: a \\lean{…} macro in a chapter one folder down: a LaTeX blueprint"
    ((← mac.latexBlueprint?).any (·.marker == mac.root / "blueprint/src/chapters/primes.tex")) ""
  -- no src/: the folder itself
  let flat ← mkWs (tmp / "flat")
  bp flat.root "content.tex"
  check "BP7 detect: leanblueprint's files in blueprint/ itself (no src/)"
    ((← flat.latexBlueprint?).any (·.srcDir == flat.root / "blueprint")) ""
  -- other TeX: not leanblueprint
  let other ← mkWs (tmp / "other")
  bp other.root "src/notes.tex" "\\section{Notes}\n"
  check "BP7 detect: TeX without leanblueprint's files or macros is not a LaTeX blueprint"
    ((← other.latexBlueprint?).isNone) ""
  -- both: the Verso one is built, the LaTeX one is still recognised
  let both ← mkWs (tmp / "both")
  IO.FS.writeFile (both.root / "lake-manifest.json")
    "{\"packages\": [{\"name\": \"VersoBlueprint\", \"url\": \"x\"}]}\n"
  bp both.root "src/web.tex"
  check "BP7 detect: a Verso manifest and a leanblueprint folder: both recognised"
    ((← both.blueprint?).any (·.mainFile == both.manifest) &&
     (← both.latexBlueprint?).isSome) ""
  -- Rokicki's form: BlueprintMain.lean at the root and the Verso chapters in blueprint/
  let rok ← mkWs (tmp / "rok")
  IO.FS.writeFile (rok.root / "BlueprintMain.lean") "def main : IO Unit := pure ()\n"
  bp rok.root "RokickiBlueprint.lean" "import VersoBlueprint\n"
  check "BP7 detect: BlueprintMain.lean with Verso chapters in blueprint/: Verso, not LaTeX"
    ((← rok.blueprint?).any (·.mainFile == rok.root / "BlueprintMain.lean") &&
     (← rok.latexBlueprint?).isNone &&
     (← Ideil.Project.CodeSite.versoBlueprint rok.root)) ""
  -- the TeX files for the LaTeX column
  let files ← match ← mac.latexBlueprint? with
    | some l => l.texFiles
    | none => pure #[]
  check "BP7 texFiles: the TeX files of blueprint/src and one level below, sorted"
    (files == #[mac.root / "blueprint/src/macros.tex",
      mac.root / "blueprint/src/chapters/primes.tex"]) s!"{files}"

/-! ## 2. The shell -/

/-- The bridge on a LaTeX blueprint: the mirror, and no `lake` for Build or Build and Serve. -/
def bridge (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let w ← mkWs (tmp / "pnt")
  bp w.root "src/web.tex" "\\lean{A}\n"
  IO.FS.writeFile (w.root / "A.lean") "def a := 1\n"
  let f := tmp / "trust"
  IO.FS.writeFile f s!"{w.root}\n"
  let old ← Trust.override.get
  Trust.override.set (some (.store (some f)))
  try
    let file := w.root / "A.lean"
    let (doc, buf) ← Ideil.Core.Document.load file
    let s : State := { docs := #[({ doc, buf } : EditorDoc).withLang], cols := 120, rows := 30,
                       tree := { root := w.root } }
    let br ← EngineBridge.new { kind := .supervised, checker := .off } file
    let (_, u?) ← EngineBridge.pollBlueprint br s {}
    check "BP7 mirror: a LaTeX blueprint, no Verso one"
      (u?.any fun u => u.detected? == some false && u.latex? == some true) s!"{repr u?}"
    let mut ok := true
    let mut seen := #[]
    for op in [BlueprintOp.build, .buildForce, .serve] do
      br.sh.build.set none
      EngineBridge.onBlueprint br s op
      match ← br.sh.build.get with
      | some r =>
        let snap ← r.snapshot
        seen := seen.push snap.lines
        ok := ok && r.child?.isNone && snap.lines == #[BlueprintState.latexMsg] &&
          (← br.sh.serve.get).isNone
      | none => ok := false
    check "BP7 bridge: Build, Rebuild (force), Build and Serve start no lake and say why" ok
      s!"{seen}"
  finally
    Trust.override.set old

/-! ## 3. The reducer -/

/-- `s` with a LaTeX blueprint mirrored. -/
def withLatex (s : State) : State := { s with blueprint := { s.blueprint with latex := true } }

/-- No command of `cs` builds or serves a Verso blueprint. -/
def noVbp (cs : Array Cmd) : Bool :=
  !cs.any fun | .blueprint _ => true | .io (.serveSite _) => true | _ => false

/-- The Blueprint commands on a LaTeX blueprint, trusted and restricted. -/
def reducer (check : Check) : IO Unit := do
  let latex := withLatex (base false)
  let lead := BlueprintState.latexMsg
  let (b, cb) := cmd latex .blueprintBuild
  check "BP7 Build, LaTeX blueprint: the leanblueprint message, the generated site, no vbp"
    (b.message.startsWith lead && hasJob cb (· == .codeSite "/w/proj" false) && noVbp cb)
    b.message
  let (f, cf) := cmd latex .blueprintRebuildForce
  check "BP7 Rebuild (force), LaTeX blueprint: the message, every module, no vbp"
    (f.message.startsWith lead && hasJob cf (· == .codeSite "/w/proj" true) && noVbp cf) f.message
  let (o, co) := cmd latex .blueprintOpen
  let (o2, co2) := evs o [.app (.codeSiteChecked "/w/proj" false none none)]
  check "BP7 Open, LaTeX blueprint: the message while it looks for and generates the site"
    (o.message.startsWith lead && hasJob co (· == .codeSiteCheck "/w/proj") &&
     o2.message.startsWith lead && hasJob co2 (· == .codeSite "/w/proj" false) &&
     noVbp (co ++ co2)) s!"{o.message} | {o2.message}"
  let (_, cs) := cmd latex .blueprintServe
  let (_, cp) := cmd (base false) .blueprintServe
  check "BP7 Build and Serve without a Verso blueprint: the generated site, no lake exe vbp"
    (hasJob cs (· == .codeSiteCheck "/w/proj") && noVbp cs && noVbp cp) s!"{repr cs}"
  let (p, _) := cmd (base false) .blueprintBuild
  check "BP7 Build, no blueprint at all: no leanblueprint message"
    (!p.message.startsWith lead) p.message
  -- restricted: the prompt first, naming the LaTeX blueprint; Trust runs the kept command
  let (r, _) := answered (evs (withLatex (base)) [.focus false]).1
  let (r, _) := keys r [.esc]  -- Stay restricted
  let (r, cr) := cmd r .blueprintBuild
  check "BP7 Build, LaTeX blueprint, restricted: nothing runs; the prompt names the blueprint"
    (!hasJob cr (· matches .codeSite .. | .codeSiteCheck .. | .serveCodeSite ..) && noVbp cr &&
     r.dialog?.any (fun d => d.body.extract 0 2 == BlueprintState.latexWhy &&
       d.body.extract 2 5 == State.codeSiteWhy)) s!"{repr (r.dialog?.map (·.body))}"
  let (r2, cs1) := pressButton r "Trust"
  let (_, cs2) := evs r2 [.app (.trustGranted #["/w/proj"] true)]
  check "BP7 Build, restricted, Trust: the kept command runs on the generated site"
    (hasJob cs1 (· matches .grantTrust ..) && hasJob cs2 (· == .codeSiteCheck "/w/proj") &&
     noVbp cs2) s!"{repr cs2}"

/-! ## 4. The status line -/

/-- The summary of failing runs without a parsed error, pure and from a real `lake build`. -/
def summary (check : Check) : IO Unit := withTempDir fun tmp => do
  check "BP7 summary: a failure without a parsed error quotes its last error line"
    (finishedSummary 1 "0.4 s" 0 #["$ lake exe vbp build --verbose",
      "error: unknown executable vbp"] == "exit 1 in 0.4 s: error: unknown executable vbp" &&
     finishedSummary 1 "1.0 s" 0 #["error: package 'p' has no target 'Missing'",
       "error: build failed"] == "exit 1 in 1.0 s: error: package 'p' has no target 'Missing'" &&
     finishedSummary 2 "0.1 s" 0 #["something broke", ""] == "exit 2 in 0.1 s: something broke")
    ""
  check "BP7 summary: success and parsed errors keep their counts"
    (finishedSummary 0 "2.1 s" 0 #["Build completed successfully"] == "exit 0 in 2.1 s, 0 errors" &&
     finishedSummary 1 "3.0 s" 1 #["error: A.lean:1:0: unknown"] == "exit 1 in 3.0 s, 1 error" &&
     finishedSummary 1 "0.0 s" 0 #[] == "exit 1 in 0.0 s, 0 errors") ""
  let long := "error: " ++ String.ofList (List.replicate 300 'x')
  check "BP7 summary: a long error line is cut"
    ((lastErrorLine? #[long]).any (·.length == summaryLineMax)) ""
  -- the Build panel's header and the message line, as the bridge makes them
  let vbp ← Ideil.Project.Run.message tmp #["$ lake exe vbp build --verbose",
    "error: unknown executable vbp"] .blueprint 1
  let d ← EngineBridge.buildData {} vbp (← vbp.snapshot)
  check "BP7 summary: the bridge's Build summary quotes the error line, not 0 errors"
    (d.summary.startsWith "vbp build: exit 1 in " &&
     d.summary.endsWith ": error: unknown executable vbp" && !d.summary.contains "0 errors")
    d.summary
  -- a real lake build that fails without a Lean error
  let tmp ← IO.FS.realPath tmp
  let w ← mkWs (tmp / "fail")
  IO.FS.writeFile w.lakefile "name = \"p\"\ndefaultTargets = [\"Missing\"]\n"
  let r ← Ideil.Project.start (← LeanTests.Support.permit .lake) w
  let deadline := (← IO.monoMsNow) + 60000
  while (← r.running) && (← IO.monoMsNow) < deadline do IO.sleep 50
  let snap ← r.snapshot
  let n := (parseOutputFor r.kind snap.lines).filter (·.isError) |>.size
  let line := finishedSummary ((snap.exitCode?).getD 0) "0 s" n snap.lines
  check "BP7 summary: lake build of a fixture without a Lean error shows Lake's error line"
    (snap.exitCode? == some 1 && n == 0 &&
     line == "exit 1 in 0 s: error: package 'p' has no target 'Missing'") s!"{line} {snap.lines}"

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  detect check
  bridge check
  reducer check
  summary check

end LeanTests.BlueprintFolders
