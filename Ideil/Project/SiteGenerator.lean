/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.SharedRuntime

/-!
# The blueprint site generator: which one runs, and how it laid the graph out

The generated blueprint site of a project without a Verso blueprint (`Ideil.Project.CodeSite`) is
written by verso-blueprint's `vbp code-site`. The app ships one: the generator built by the Lake
package `generator/` as a library on the Lean toolchain's shared runtime,
`Contents/Frameworks/libideil_vbp.dylib`, run by the shared-runtime launcher the engine worker uses,

    ideil-engine-rt <toolchain>/lib/lean <bundle>/Contents/Frameworks/libideil_vbp.dylib code-site …

after the runtime libraries passed the same check (`Ideil.Engine.SharedRuntime.check`: the sizes
and sha256 compiled into IDEiL). `locate` chooses, in this order:

1. the test build's `blueprintGenerator` hook (`IDEIL_BLUEPRINT_GENERATOR=<program>`,
   `Ideil.Rt.TestHooks`; the product reads none): that program (`off` or empty: none);
2. the generator in the app: the launcher beside IDEiL's executable with `libideil_vbp.dylib` in
   `../Frameworks` (the bundle) or `../lib`, on IDEiL's own toolchain's runtime when that passes
   the check; else a `vbp` beside the executable;
3. the project's own VersoBlueprint build, `.lake/packages/VersoBlueprint/.lake/build/bin/vbp`.

When none is found the answer says why, naming what kept the app's generator from running (a
runtime that is not the one IDEiL was built with, or no generator in this build).

## The fonts of build-time math

The generator typesets the formulas of statements while it builds the site, with the New Computer
Modern font files it reads at run time. A project's own generator finds them in the project's
packages; the app's has none there, so the bundle carries them
(`Contents/Resources/fonts/newcomputermodern`, `scripts/bundle-app.sh`) and `mathFontsDir?` names
that folder for the generator's environment (`mathFontsVar`). Without them the generator leaves
every formula to KaTeX in the page, with a warning.

## The graph's layout

The generator lays the dependency graph out while it builds the site when Graphviz's `dot` is on
its `PATH` (the one IDEiL passes on), and otherwise leaves the layout to the page, with the
warning `Blueprint graph: no Graphviz …` in its output. `dotOnPath?` finds `dot` as the generator
will; `layoutNote` turns that and the generator's output into the clause the build message ends
with, so the message says once which of the two happened.

## Main definitions

* `Generator`, `locateWith`, `locate`: the generator a generation runs.
* `mathFontsDir?`, `mathFontsVar`: the font folder the app's generator is given.
* `dotOnPath?`, `layoutNote`, `Output`, `drain`: the Graphviz clause of the build message.

## References

* `docs/decisions/WP7-BP4c-bundled-generator.md`: the build, the size, the licences.
* `docs/decisions/WP7-EN9-shared-runtime-worker.md`: the launcher and the check.
-/

namespace Ideil.Project.SiteGenerator

open System Ideil.Rt.IO

/-- Where a generator comes from. -/
inductive Origin where
  /-- `IDEIL_BLUEPRINT_GENERATOR`. -/
  | variable
  /-- The generator shipped with IDEiL. -/
  | app
  /-- The project's own VersoBlueprint build. -/
  | project
  deriving BEq, Repr, Inhabited

/-- A generator to run: `cmd` with `pre` before `code-site` and its options. -/
structure Generator where
  /-- The program. -/
  cmd : FilePath
  /-- Its arguments before the generator's own (the launcher's two paths). -/
  pre : Array String := #[]
  /-- Where it comes from. -/
  origin : Origin
  deriving Repr, Inhabited

/-- The file name of the generator library in the bundle. -/
def libName : String := "libideil_vbp.dylib"

/-- The launcher and the generator library for a program in `dir`: `dir/ideil-engine-rt` with
`libName` in `dir/../Frameworks` (the app bundle) or `dir/../lib`; `none` when either is missing. -/
def findShared (dir : FilePath) : IO (Option (FilePath × FilePath)) := do
  let launcher := dir / "ideil-engine-rt"
  unless ← fileExists launcher do return none
  let up := dir.parent.getD dir
  for p in #[up / "Frameworks" / libName, up / "lib" / libName] do
    if ← fileExists p then return some (launcher, p)
  return none

/-- The environment variable that names the folder of the math fonts to the generator. -/
def mathFontsVar : String := "VERSO_BLUEPRINT_MATH_FONTS"

/-- The folder of the math fonts in the app, relative to the folder above the program's. -/
def mathFontsFolder : FilePath := "Resources" / "fonts" / "newcomputermodern"

/-- The folder of the math fonts for the generator `g`: for the app's generator, the folder the
bundle carries beside it (`mathFontsFolder` above the program's folder) when it has the math
font; `none` for any other generator, which finds the fonts itself, and when the app has none. -/
def mathFontsDir? (g : Generator) : IO (Option FilePath) := do
  unless g.origin == .app do return none
  let some dir := g.cmd.parent | return none
  let fonts := (dir.parent.getD dir) / mathFontsFolder
  return if ← fileExists (fonts / "NewCMMath-Book.otf") then some fonts else none

/-- The project's own generator: VersoBlueprint's `vbp` in the project's Lake packages. -/
def projectGenerator (root : FilePath) : FilePath :=
  root / ".lake" / "packages" / "VersoBlueprint" / ".lake" / "build" / "bin" / "vbp"

/-- The message when no generator is found; `why?` says what kept the app's from running. -/
def missingMessage (why? : Option String) : String :=
  let base := "Blueprint: no site generator (verso-blueprint's vbp with code-site)"
  match why? with
  | some why => s!"{base}: IDEiL's own generator cannot run: {why}"
  | none => base

/-- The generator in the app beside the program in `dir`, on the runtime libraries in `libDir`:
the generator, or why it cannot run (`none`: the app has none). -/
def appGenerator (dir libDir : FilePath) : IO (Option (Except String Generator)) := do
  if let some (launcher, lib) ← findShared dir then
    if !System.Platform.isOSX || Ideil.Engine.SharedRuntime.buildPins.isEmpty then
      return some (.error "this build recorded no runtime to check it against")
    let (v, _) ← Ideil.Engine.SharedRuntime.check libDir
    if let some why := v.why? then
      return some (.error s!"{why} ({Ideil.Rt.ownToolchain} at {libDir})")
    return some (.ok { cmd := launcher, pre := #[libDir.toString, lib.toString], origin := .app })
  let vbp := dir / "vbp"
  if ← fileExists vbp then return some (.ok { cmd := vbp, origin := .app })
  return none

/-- The generator for the project at `root` (the order of the module docstring) when the
`blueprintGenerator` hook is `var?`, or the message saying why there is none. `appDir?` and
`libDir?` replace IDEiL's executable's folder and its toolchain's runtime folder
(`Ideil.Rt.sysroot`'s `lib/lean`; the tests). -/
def locateWith (var? : Option String) (root : FilePath)
    (appDir? libDir? : Option FilePath := none) : IO (Except String Generator) := do
  if let some g := var? then
    if g.isEmpty || g == "off" then return .error (missingMessage none)
    return .ok { cmd := g, origin := .variable }
  let appDir ← match appDir? with
    | some d => pure (some d)
    | none => do
      let app ← try some <$> IO.appPath catch _ => pure none
      pure (app.bind (·.parent))
  let mut why? : Option String := none
  if let some dir := appDir then
    let libDir ← match libDir? with
      | some d => pure (some d)
      | none => try pure (some ((← Ideil.Rt.sysroot) / "lib" / "lean")) catch _ => pure none
    match libDir with
    | none => why? := some s!"{Ideil.Rt.ownToolchain} is not installed"
    | some ld =>
      match ← appGenerator dir ld with
      | some (.ok g) => return .ok g
      | some (.error e) => why? := some e
      | none => pure ()
  let own := projectGenerator root
  if ← fileExists own then return .ok { cmd := own, origin := .project }
  return .error (missingMessage why?)

/-- `locateWith` with the test build's `blueprintGenerator` hook (`IDEIL_BLUEPRINT_GENERATOR`;
none in the product). -/
def locate (root : FilePath) : IO (Except String Generator) := do
  locateWith (← Ideil.Rt.TestHooks.get .blueprintGenerator) root

/-- Graphviz's `dot` on the search path `path` (a `PATH` value), as the generator finds it: the
first `dot` that is a file; `none` when there is none. -/
def dotOnPath? (path : String) : IO (Option FilePath) := do
  for dir in path.splitOn ":" do
    if dir.isEmpty then continue
    let p := FilePath.mk dir / "dot"
    if (← try some <$> stat p catch _ => pure none).any (·.kind == .file) then return some p
  return none

/-- The warning the generator prints when it leaves the layout to the page. -/
def pageLayoutWarning : String := "Blueprint graph: no Graphviz"

/-- What the generator prints before each line about its kernel replay (the replay's start, each
module, its end). -/
def replayPrefix : String := "Kernel replay: "

/-- What the generator printed: the last lines, whether it said it left the graph's layout to the
page (`pageLayoutWarning`), and its last line about the kernel replay (`replayPrefix`). -/
structure Output where
  /-- The last 20 lines. -/
  tail : Array String := #[]
  /-- A line said the page lays the graph out. -/
  pageLayout : Bool := false
  /-- The last line about the kernel replay, without `replayPrefix`. -/
  replay? : Option String := none
  deriving Inhabited, Repr

/-- `o` after the line `l`. -/
def Output.push (o : Output) (l : String) : Output :=
  { tail := (if o.tail.size ≥ 20 then o.tail.extract 1 o.tail.size else o.tail).push l
    pageLayout := o.pageLayout || l.startsWith pageLayoutWarning
    replay? := if l.startsWith replayPrefix then some (l.drop replayPrefix.length).copy
      else o.replay? }

/-- Reads `fd` to its end into `out`, then closes it; `onLine` is told each line as it comes. -/
def drain (fd : Fd) (out : IO.Ref Output) (onLine : String → IO Unit := fun _ => pure ()) :
    IO Unit := do
  let rd ← LineReader.new fd
  repeat
    let some l ← rd.next | break
    out.modify (·.push l)
    onLine l
  fd.close

/-- The build message's clause on the kernel replay: what the generator's last line about it said
(`Output.replay?`), or nothing when it printed none (a generator without the replay, or one that
was switched off before it printed anything). -/
def replayNote (out : Output) : String :=
  match out.replay? with
  | some r => s!"; kernel replay: {r}"
  | none => ""

/-- The build message's clause on the graph's layout: laid out with `dot` (`dot?`, found on the
generator's `PATH`) while the site was built, or left to the page (no `dot`, or the generator
said so in `out`). -/
def layoutNote (dot? : Option FilePath) (out : Output) : String :=
  match dot? with
  | some d =>
    if out.pageLayout then s!"the graph is laid out in the page (Graphviz at {d} did not run)"
    else s!"the graph was laid out with Graphviz ({d})"
  | none => "the graph is laid out in the page (no Graphviz `dot` on the PATH)"

end Ideil.Project.SiteGenerator
