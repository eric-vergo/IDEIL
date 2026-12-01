/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.CodeSite

/-!
# Blueprint: Create from Code

**Blueprint: Create from Code** writes a Verso blueprint for a Lake project into a new folder next
to the library of the project. The folder is `blueprint/`, or `blueprint-2/` … when that is taken
and the user agrees. The source is the data of the site generated from the compiled code of the
project (`CodeSite`, `code-site.json`). The user can then continue the blueprint by hand. The
folder has these parts:

* One chapter for each module of the generated site, with a node for each declaration (private
  ones are not included). Each node has these parts:
  * its Lean side, linked (`(lean := …)`), and its statement uses (`(uses := …)`);
  * the informal statement that the generator found (from a blueprint, a TeX blueprint or a
    docstring), else the docstring, else nothing;
  * a proof block for each theorem, with the proof that the generator found, or a stub.

  A node without a statement stays empty. Thus the new site counts it as a node with no informal
  statement, which is true. It does not count a placeholder sentence as a statement. The folder
  also has the dependency graph and the summary pages.
* Its own Lake package (`lakefile.toml`, `lake-manifest.json`, `lean-toolchain`). It has a `require`
  of the project by path. It has a `require` of the forks of verso-blueprint, verso and subverso.
  Their revisions are those that the generator of IDEiL is built from
  (`generator/lake-manifest.json`, compiled in). It takes the dependencies of the project from where
  the project keeps them (path entries into its `.lake/packages`). Thus its build uses the build of
  the project, and writes nothing into the folders of the project.
* `BlueprintMain.lean`, which `lake exe vbp build` runs. Thus the folder is a Verso blueprint that
  IDEiL builds and opens (`Workspace.blueprint?` in the folder). The lakefile names the root of the
  project (the weak option `verso.blueprint.projectRoot`, `projectRootOption`). Thus the Project
  Stats page of the new site reports on the project, not on the blueprint folder. It reports the
  README, license, sources and Comparator challenge with its headline of the project. A project
  whose VersoBlueprint does not know the option builds as before.

Nothing outside the new folder is written. IDEiL fills the folder under a temporary name and then
renames it into place. Thus a failure leaves nothing, and a deletion of the folder undoes the
command.

Each text that comes from the project (declaration and module names, docstrings, statements, TeX)
is untrusted. It gets into the generated source only through these functions:

* `litOf`: a Lean string literal;
* `textOf` and `mathOf`: Verso inline text, with each ASCII punctuation character escaped, white
  space folded to single spaces, and control characters dropped. A formula becomes an inline code
  span, which can hold anything other than a backtick.

IDEiL makes labels and file names from a fixed alphabet (`labelOf`). Module names go into `import`
lines only as components quoted in guillemets, without guillemets or control characters
(`importOf?`). Anything else is not included, with a reason.
-/

namespace Ideil.Project.Scaffold

open Lean (Json)
open System (FilePath)

/-- The name of the folder that the blueprint goes into. It is `blueprint-2`, `blueprint-3` … when
the name is taken. -/
def folderBase : String := "blueprint"

/-- The packages of the generator of IDEiL, each set to one revision
(`generator/lake-manifest.json`). These are the forks of verso-blueprint, verso and subverso and
their dependencies, at the revisions that the generator included with IDEiL is built from. -/
def generatorManifest : String := include_str "../../generator/lake-manifest.json"

/-- The most bytes of `code-site.json` read. -/
def dataCap : Nat := 64 * 1024 * 1024

/-! ## Text from the project into generated source -/

/-- A Lean string literal of `s`: quotes, backslashes and control characters escaped
(`String.quote`). -/
def litOf (s : String) : String := s.quote

/-- True if `c` is not included in generated text: a C0 or C1 control character or DEL. White space
is folded, but stays. -/
def dropped (c : Char) : Bool := c.toNat < 0x20 || (0x7f ≤ c.toNat && c.toNat < 0xa0)

/-- The ASCII punctuation characters, each escaped in Verso text (Verso reads `\c` as `c`). -/
def punctuation : String := "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~"

/-- `s` as Verso inline text, not trimmed. Each ASCII punctuation character is escaped with a
backslash, each run of white space becomes one space, and other control characters are dropped. -/
def escapeText (s : String) : String := Id.run do
  let mut out := ""
  let mut space := false
  for c in s.toList do
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' then
      space := true
    else if !dropped c then
      if space then out := out.push ' '
      space := false
      if punctuation.contains c then out := out.push '\\'
      out := out.push c
  if space then out := out.push ' '
  return out

/-- `s` with each run of white space as one space, and its control characters dropped. There is no
white space at either end (the text of a formula or a code span). -/
def folded (s : String) : String :=
  let t := String.ofList (s.toList.filterMap fun c =>
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' then some ' '
    else if dropped c then none else some c)
  String.intercalate " " ((t.splitOn " ").filter (!·.isEmpty))

/-- `s` as Verso inline text (`escapeText`), with no white space at either end. -/
def textOf (s : String) : String := (escapeText s).trimAscii.toString

/-- The TeX `tex` as a Verso formula (`$` and an inline code span, or `$$` for a display formula).
Its white space is folded and its control characters are dropped. If it is empty or holds a
backtick, which no code span can hold, the result is text (`escapeText` of the formula with its
dollars). -/
def mathOf (tex : String) (display : Bool) : String :=
  let t := folded tex
  let d := if display then "$$" else "$"
  if t.isEmpty || t.contains '`' then escapeText (d ++ tex ++ d) else d ++ "`" ++ t ++ "`"

/-- Markdown inline code `code` (between single backticks, so it holds none) as a Verso code span.
Its white space is folded and its control characters are dropped. The result is text when that
leaves it empty. -/
def codeOf (code : String) : String :=
  let t := folded code
  if t.isEmpty || t.contains '`' then escapeText ("`" ++ code ++ "`") else "`" ++ t ++ "`"

/-- The position of the first `pat` in `cs` at or after `i` not preceded by a backslash. -/
def findDelim (cs : Array Char) (pat : List Char) (i : Nat) : Option Nat :=
  (List.range' i (cs.size + 1 - min (cs.size + 1) (i + pat.length))).find? fun j =>
    (cs.extract j (j + pat.length)).toList == pat && (j == 0 || cs[j - 1]! != '\\')

/-- The separator put between two spans that touch (a formula or code span immediately after one
that ends with a backtick). Verso reads a run of backticks as one delimiter, so it refuses
`` $`a``b` ``. U+2060 WORD JOINER is text that shows nothing. -/
def spanJoiner : String := "\u2060"

/-- `acc` followed by the formula or code span `piece`, with `spanJoiner` between them when they
touch (`acc` ends with a backtick). -/
def appendSpan (acc piece : String) : String :=
  if acc.endsWith "`" then acc ++ spanJoiner ++ piece else acc ++ piece

/-- One paragraph of Markdown with TeX math (the statement form of the generator) as one line of
Verso inline text. These changes apply:

* `$$…$$` and `$…$` become formulas (`mathOf`);
* inline code becomes a code span (`codeOf`);
* a Markdown backslash escape becomes the character that it escapes;
* all else becomes text (`escapeText`).

Two spans that touch are kept apart (`appendSpan`). -/
def paragraphOf (md : String) : String :=
  let cs := md.toList.toArray
  -- every step moves `i` on by at least one character, so `cs.size + 1` steps reach the end
  let rec go (fuel i : Nat) (acc text : String) : String :=
    let flush := acc ++ escapeText text
    match fuel with
    | 0 => flush
    | fuel + 1 =>
    if h : i < cs.size then
      let c := cs[i]
      if c == '\\' && i + 1 < cs.size && punctuation.contains cs[i + 1]! then
        go fuel (i + 2) acc (text.push cs[i + 1]!)
      else if c == '$' then
        let display := i + 1 < cs.size && cs[i + 1]! == '$'
        let open_ := if display then 2 else 1
        let close := if display then ['$', '$'] else ['$']
        match findDelim cs close (i + open_) with
        | some j =>
          let tex := String.ofList (cs.extract (i + open_) j).toList
          go fuel (j + close.length) (appendSpan flush (mathOf tex display)) ""
        | none => go fuel (i + 1) acc (text.push c)
      else if c == '`' then
        match findDelim cs ['`'] (i + 1) with
        | some j =>
          go fuel (j + 1) (appendSpan flush (codeOf (String.ofList (cs.extract (i + 1) j).toList)))
            ""
        | none => go fuel (i + 1) acc (text.push c)
      else go fuel (i + 1) acc (text.push c)
    else flush
  (go (cs.size + 1) 0 "" "").trimAscii.toString

/-- The paragraphs of Markdown `md` (separated by blank lines), each as one line of Verso text
(`paragraphOf`). Empty paragraphs are not included. -/
def paragraphsOf (md : String) : Array String := Id.run do
  let mut out : Array String := #[]
  let mut cur : Array String := #[]
  for line in (md.splitOn "\n").toArray.push "" do
    if line.trimAscii.isEmpty then
      let p := paragraphOf (String.intercalate "\n" cur.toList)
      if !p.isEmpty then out := out.push p
      cur := #[]
    else cur := cur.push line
  return out

/-- True if `c` can be in a label: ASCII letters, digits and `_`. -/
def labelChar (c : Char) : Bool := c.isAlphanum && c.toNat < 128 || c == '_'

/-- A label for the declaration `name` that is not in `used`. It has these parts:

* the ASCII letters, digits and underscores of the name, with each other run of characters as
  one `_`;
* a `d_` at the start when the name does not start with a letter;
* a `_2`, `_3` … when the label is taken. -/
def labelOf (used : Std.HashSet String) (name : String) : String := Id.run do
  let mut base := ""
  for c in name.toList do
    if labelChar c then base := base.push c
    else if !base.endsWith "_" then base := base.push '_'
  let stem := if base.toList.head?.any Char.isAlpha then base else "d_" ++ base
  if !used.contains stem then return stem
  let mut k := 2
  while used.contains s!"{stem}_{k}" do k := k + 1
  return s!"{stem}_{k}"

/-- The module of the `import` line for the module named `m` (dot-separated). Each component is
quoted in guillemets (`«…»`), so that Lean does not read a component as a keyword. The result is
`none` when a component is empty or holds a guillemet or a control character, which no quoted
component can hold. -/
def importOf? (m : String) : Option String := do
  let comps := m.splitOn "."
  guard (!comps.isEmpty)
  for c in comps do
    guard (!c.isEmpty && !c.any (fun ch => ch == '«' || ch == '»' || dropped ch || ch == ' '))
  return String.intercalate "." (comps.map fun c => "«" ++ c ++ "»")

/-! ## The plan: the files of the blueprint -/

/-- A declaration of the generated site's data, as the blueprint uses it. -/
structure Decl where
  /-- The constant's name, as Lean prints it. -/
  name : String
  /-- `theorem` or another kind (`def`, `structure`, …). -/
  kind : String
  /-- The docstring, if any (Markdown). -/
  doc? : Option String := none
  /-- The informal statement the generator found (Markdown with TeX math). -/
  statement? : Option String := none
  /-- The informal proof the generator found. -/
  proof? : Option String := none
  /-- The project's declarations its statement uses (names). -/
  statementUses : Array String := #[]
  /-- The project's declarations its proof uses (names). -/
  proofUses : Array String := #[]
  deriving Inhabited, Repr

/-- A module of the generated site's data: its name and its declarations, in order. -/
structure Module where
  /-- The module's name. -/
  name : String
  /-- Its declarations that the blueprint shows (private ones are not included). -/
  decls : Array Decl
  deriving Inhabited, Repr

/-- A string field of a JSON object, `none` when absent or not a string. -/
def strField? (j : Json) (k : String) : Option String := (j.getObjValAs? String k).toOption

/-- The modules of the data `data` of the generated site (`verso-blueprint-code-1`), with the number
of private declarations not included. -/
def modulesOf (data : Json) : Except String (Array Module × Nat) := do
  unless strField? data "format" == some CodeSite.formatTag do
    throw s!"the site data is not {CodeSite.formatTag}"
  let mods ← (data.getObjValAs? (Array Json) "modules").mapError
    (fun _ => "the site data has no modules")
  let mut out : Array Module := #[]
  let mut privates := 0
  for m in mods do
    let some name := strField? m "module" | throw "a module of the site data has no name"
    let ds := (m.getObjValAs? (Array Json) "declarations").toOption.getD #[]
    let mut decls : Array Decl := #[]
    for d in ds do
      let some n := strField? d "name" | continue
      if (d.getObjValAs? Bool "isPrivate").toOption.getD false then
        privates := privates + 1
        continue
      let uses := (d.getObjValAs? (Array Json) "uses").toOption.getD #[]
      let usesOf (k : String) := uses.filterMap fun u =>
        if strField? u "kind" == some k then strField? u "name" else none
      let st := (d.getObjVal? "statement").toOption
      decls := decls.push {
        name := n, kind := (strField? d "kind").getD "def", doc? := strField? d "doc"
        statement? := st.bind (strField? · "text"), proof? := st.bind (strField? · "proof")
        statementUses := usesOf "statement", proofUses := usesOf "proof" }
    out := out.push { name, decls }
  return (out, privates)

/-- The project: its Lake package name and its folder's name (the blueprint's title). -/
structure Project where
  /-- The package name in the project's `lake-manifest.json` (`name`). -/
  package : String
  /-- The project's own Lake manifest (`lake-manifest.json`), whose packages the blueprint
  reuses. -/
  manifest : Json
  /-- The project's toolchain line (`lean-toolchain`). -/
  toolchain : String
  /-- The title of the blueprint: the project's folder name. -/
  title : String
  /-- The project's Lake configuration file (`lakefile.toml` or `lakefile.lean`). -/
  config : String := "lakefile.toml"

/-- The Lean name of the library of the blueprint. It is the ASCII letters and digits of the package
name, each word capitalized, then `Blueprint`. It is `CodeBlueprint` when that leaves nothing. -/
def libraryOf (package : String) : String :=
  let words := package.splitToList (fun c => !(c.isAlphanum && c.toNat < 128))
    |>.filter (!·.isEmpty)
  let base := String.join (words.map String.capitalize)
  let base := if base.toList.head?.any Char.isAlpha then base else "Code" ++ base
  base ++ "Blueprint"

/-- The node of declaration `d` labeled `label`, with its proof block for a theorem. `labels` is the
label of each declaration that the blueprint shows. A declaration without a statement or a
docstring gets an empty statement. The author writes it, and until then the site says that the
node has none. -/
def nodeOf (labels : Std.HashMap String String) (label : String) (d : Decl) : Array String :=
  let usesOpt (names : Array String) : String :=
    let ls := names.filterMap labels.get?
    if ls.isEmpty then "" else s!" (uses := {litOf (String.intercalate ", " ls.toList)})"
  let directive := if d.kind == "theorem" then "theorem" else "definition"
  let body := match d.statement?.orElse fun _ => d.doc? with
    | some md => (paragraphsOf md).toList.intersperse "" |>.toArray
    | none => #[]
  let opener := s!":::{directive} {litOf label} (lean := {litOf d.name}){usesOpt d.statementUses}"
  let node := #[opener] ++
    body ++ #[":::"]
  if d.kind != "theorem" then node
  else
    let proof := (d.proof?.map fun p => (paragraphsOf p).toList.intersperse "" |>.toArray).getD #[]
    let proof := if proof.isEmpty then #[textOf "Proof to be written."] else proof
    node ++ #["", s!":::proof {litOf label}{usesOpt d.proofUses}"] ++ proof ++ #[":::"]

/-- The lakefile's lines that name the project the blueprint describes: the folder above, so the
new site's Project Stats page reports on the project. A weak option: a project whose own
VersoBlueprint is older than the option ignores it and builds as before. -/
def projectRootOption : String :=
  "[leanOptions]\nweak.verso.blueprint.projectRoot = \"..\"\n"

/-- The header of a generated document file that imports `imports`. -/
def headerOf (imports : Array String) : String :=
  String.intercalate "\n" ((#["import VersoManual", "import VersoBlueprint"] ++
    imports.map ("import " ++ ·)).toList) ++
  "\n\nopen Verso.Genre Verso.Genre.Manual Informal\n\n"

/-- A generated file: its path relative to the blueprint folder and its text. -/
abbrev File := String × String

/-- The files of the blueprint for project `p`, from the data `mods` of the generated site (see the
module docstring). The result also has the modules that were not included, with the reason. -/
def plan (p : Project) (mods : Array Module) (privates : Nat) :
    Except String (Array File × Array String) := do
  let lib := libraryOf p.package
  -- every declaration's label, unique over the blueprint
  let mut used : Std.HashSet String := {}
  let mut labels : Std.HashMap String String := {}
  let mut skipped : Array String := #[]
  let mut kept : Array (Module × String) := #[]
  for m in mods do
    match importOf? m.name with
    | none => skipped := skipped.push s!"{m.name}: its name cannot be written in an import"
    | some imp =>
      if m.decls.isEmpty then continue
      kept := kept.push (m, imp)
      for d in m.decls do
        let l := labelOf used d.name
        used := used.insert l
        labels := labels.insert d.name l
  if kept.isEmpty then throw "the generated site has no module with declarations to write"
  let mut files : Array File := #[]
  let mut includes : Array String := #[]
  for ((m, imp), k) in kept.zipIdx do
    let chapter := s!"{lib}.Chapter{k + 1}"
    includes := includes.push chapter
    let nodes := m.decls.toList.map fun d =>
      String.intercalate "\n" (nodeOf labels (labels.getD d.name "") d).toList
    let text := headerOf #[imp] ++ s!"#doc (Manual) {litOf (textOf m.name)} =>\n\n" ++
      String.intercalate "\n\n" nodes ++ "\n"
    files := files.push (s!"{lib}/Chapter{k + 1}.lean", text)
  let intro := textOf s!"A blueprint created from the compiled code of {p.title}. Each node \
    links its Lean declaration; write the statements and proofs in your own words."
  let root := headerOf (#["VersoBlueprint.Commands.Graph", "VersoBlueprint.Commands.Summary"] ++
      includes) ++ s!"#doc (Manual) {litOf (textOf p.title)} =>\n\n{intro}\n\n" ++
    String.intercalate "\n\n" (includes.toList.map fun c => s!"\{include 0 {c}}") ++
    "\n\n{blueprint_graph}\n\n{blueprint_summary}\n"
  files := files.push (s!"{lib}.lean", root)
  files := files.push ("BlueprintMain.lean", s!"import VersoManual
import VersoBlueprint.PreviewManifest
import {lib}

open Verso Doc
open Verso.Genre Manual

def main (args : List String) : IO UInt32 :=
  Informal.PreviewManifest.blueprintMainWithPreviewData (%doc {lib}) args
    (extensionImpls := by exact extension_impls%) (sideBySide := true)
")
  files := files.push ("lakefile.toml", ← lakefileOf p lib)
  files := files.push ("lake-manifest.json", ← manifestOf p lib)
  files := files.push ("lean-toolchain", p.toolchain.trimAscii.toString ++ "\n")
  files := files.push (".gitignore", "/.lake\n/_out\n")
  let privateNote := if privates == 0 then "" else
    s!"\n{privates} private declarations are left out.\n"
  let skippedNote := if skipped.isEmpty then "" else
    "\nModules left out:\n\n" ++ String.join (skipped.toList.map fun s => s!"- {s}\n")
  files := files.push ("README.md", s!"# Blueprint created from code

IDEiL wrote this Verso blueprint (Blueprint: Create from Code) from the site it generated from the
project's compiled code: a chapter per module, a node per declaration linked to its Lean code.
Build it with `lake exe vbp build` in this folder (or open this folder in IDEiL and run Blueprint:
Build). Nothing outside this folder was changed; to undo, delete the folder.
{privateNote}{skippedNote}")
  return (files, skipped)
where
  /-- The blueprint package's `lakefile.toml`. -/
  lakefileOf (p : Project) (lib : String) : Except String String := do
    let q (s : String) := (Json.str s).compress
    let gen ← (Lean.Json.parse generatorManifest).mapError (fun e => s!"the generator's pins: {e}")
    let pkgs := (gen.getObjValAs? (Array Json) "packages").toOption.getD #[]
    let req (n : String) : Except String String := do
      let some e := pkgs.find? (strField? · "name" == some n) | throw s!"no pin for {n}"
      return s!"\n[[require]]\nname = {q n}\ngit = {q ((strField? e "url").getD "")}\n\
        rev = {q ((strField? e "inputRev").getD ((strField? e "rev").getD ""))}\n"
    return s!"name = {q lib}\ndefaultTargets = [{q lib}]\n\n{projectRootOption}\n\
      [[require]]\nname = {q p.package}\npath = \"..\"\n" ++
      (← req "subverso") ++ (← req "verso") ++ (← req "VersoBlueprint") ++
      s!"\n[[lean_lib]]\nname = {q lib}\n\n[lean_lib.leanOptions]\nexperimental.module = true\n"
  /-- The blueprint package's `lake-manifest.json`: the project by path, the project's own
  packages where the project keeps them, then the generator's pinned packages it lacks. -/
  manifestOf (p : Project) (lib : String) : Except String String := do
    let gen ← (Lean.Json.parse generatorManifest).mapError (fun e => s!"the generator's pins: {e}")
    let genPkgs := (gen.getObjValAs? (Array Json) "packages").toOption.getD #[]
    let projPkgs := (p.manifest.getObjValAs? (Array Json) "packages").toOption.getD #[]
    let pkgDir := (strField? p.manifest "packagesDir").getD ".lake/packages"
    let nameOf (e : Json) := (strField? e "name").getD ""
    let bare (n : String) := String.ofList (n.toList.filter (fun c => c != '«' && c != '»'))
    let pathEntry (name dir config : String) (inherited : Bool) : Json :=
      Json.mkObj [("type", "path"), ("scope", ""), ("name", name),
        ("manifestFile", "lake-manifest.json"), ("inherited", inherited), ("dir", dir),
        ("configFile", config)]
    let own := pathEntry p.package ".." p.config false
    let reused := projPkgs.map fun e =>
      let dir := if strField? e "type" == some "path" then "../" ++ (strField? e "dir").getD "."
        else s!"../{pkgDir}/{bare (nameOf e)}"
      pathEntry (nameOf e) dir ((strField? e "configFile").getD "lakefile.lean") true
    let present := projPkgs.map nameOf
    let added := genPkgs.filter fun e => !present.contains (nameOf e)
    return (Json.mkObj [("version", "1.3.0"), ("packagesDir", ".lake/packages"),
      ("packages", Json.arr (#[own] ++ reused ++ added)), ("name", lib),
      ("lakeDir", ".lake")]).pretty ++ "\n"

/-! ## Creating the folder -/

/-- What `create` did. -/
inductive Outcome where
  /-- The blueprint was written into `dir`. `message` tells what it holds. -/
  | created (dir : FilePath) (message : String)
  /-- `dir` exists already, and nothing was written. `free` is the first free folder name
  (`blueprint-2`, …), and IDEiL asks the user to accept it. -/
  | ask (dir : FilePath) (free : String)
  /-- Nothing was written, for the reason `message`. -/
  | refused (message : String)
  deriving Repr, BEq, Inhabited

/-- True if `name` is a folder name that `create` can write: `blueprint` or `blueprint-<number>`. -/
def validFolder (name : String) : Bool :=
  let n := (name.drop (folderBase.length + 1)).toString
  name == folderBase || (name.startsWith (folderBase ++ "-") && !n.isEmpty && n.all Char.isDigit)

/-- The first of `blueprint-2`, `blueprint-3` … that is not taken in `root`. -/
def freeFolder (root : FilePath) (k : Nat := 2) : IO String := do
  -- a thousand names tried, then one no folder can have taken (the clock's nanoseconds)
  for j in [k:k + 1000] do
    let n := s!"{folderBase}-{j}"
    unless (← Ideil.Rt.IO.fileExists (root / n)) || (← Ideil.Rt.IO.isLink (root / n)) do return n
  return s!"{folderBase}-{← IO.monoNanosNow}"

/-- The project at `root` (`Project`): `none` with the reason when it has no Lake manifest with a
package name. -/
def projectOf (root : FilePath) : IO (Except String Project) := do
  let some text ← ConfigDir.readText? (root / "lake-manifest.json") ConfigDir.dataCap
    | return .error "the project has no lake-manifest.json (build it once with Lake)"
  let .ok manifest := JsonCap.parse text
    | return .error "the project's lake-manifest.json cannot be read"
  let some package := strField? manifest "name"
    | return .error "the project's lake-manifest.json names no package"
  let toolchain := (← ConfigDir.readText? (root / "lean-toolchain")).getD ""
  if toolchain.trimAscii.isEmpty then return .error "the project has no lean-toolchain"
  let config := if ← Ideil.Rt.IO.fileExists (root / "lakefile.toml") then "lakefile.toml"
    else "lakefile.lean"
  let title := (root.fileName.getD "project")
  return .ok { package, manifest, toolchain, title, config }

/-- Write the blueprint of the project at `root` into `root / folder` (`folderBase` when `none`),
from the data of its generated site (see the module docstring). A folder that exists is never
written to: without `folder` the answer is `ask` with a free name, with it `refused`. The data is
read from `site?`, the generated site's folder (`CodeSite.folder? root` when `none`). -/
def create (root : FilePath) (folder? : Option String := none) (site? : Option FilePath := none) :
    IO Outcome := do
  let name := folder?.getD folderBase
  unless validFolder name do return .refused s!"{name} is not a folder name for a blueprint"
  let dir := root / name
  if ← Ideil.Rt.IO.fileExists dir then
    if folder?.isSome then return .refused s!"{name} exists already: nothing was written"
    return .ask dir (← freeFolder root)
  let some site ← (match site? with | some s => pure (some s) | none => CodeSite.folder? root)
    | return .refused "no site was generated from this project's code yet: run Blueprint: Open \
        Site Generated from Code first"
  let some text ← ConfigDir.readText? (site / "code-site.json") dataCap
    | return .refused "no site was generated from this project's code yet: run Blueprint: Open \
        Site Generated from Code first"
  let .ok data := JsonCap.parse text | return .refused "the generated site's data cannot be read"
  let p ← match ← projectOf root with
    | .ok p => pure p
    | .error e => return .refused e
  let (mods, privates) ← match modulesOf data with
    | .ok r => pure r
    | .error e => return .refused e
  let (files, skipped) ← match plan p mods privates with
    | .ok r => pure r
    | .error e => return .refused e
  -- filled under a temporary name beside it, then renamed into place
  let tmp := root / s!".{name}.creating-{← IO.monoNanosNow}"
  try
    for (rel, body) in files do
      let f := tmp / rel
      if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
      Ideil.Rt.IO.writeFile f body
    -- moved into place only when nothing is at `dir` (not even an empty folder or a dangling link
    -- made meanwhile), in one step
    if (← Ideil.Rt.IO.isLink dir) || (← Ideil.Rt.IO.fileExists dir) then
      Ideil.Rt.IO.removeAll tmp
      return .refused s!"{name} appeared while it was being written: nothing was written"
    let moved ← (do Ideil.Rt.IO.renameExclusive tmp dir; pure true) <|> pure false
    unless moved do
      Ideil.Rt.IO.removeAll tmp
      return .refused s!"{name} appeared while it was being written: nothing was written"
  catch e =>
    try Ideil.Rt.IO.removeAll tmp catch _ => pure ()
    return .refused s!"the blueprint could not be written: {e}"
  let nodes := mods.foldl (· + ·.decls.size) 0
  let chapters := files.size - 7
  let left := if skipped.isEmpty then "" else s!"; {skipped.size} modules left out (README.md)"
  return .created dir s!"Blueprint created in {name}/: {chapters} chapters, {nodes} nodes{left}. \
    Open the folder {name}/ to build it with Blueprint: Build."

end Ideil.Project.Scaffold
