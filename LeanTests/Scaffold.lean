/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.TrustPrompt
import Ideil.Project.Scaffold

/-!
# Blueprint: Create from Code

The checks of `Ideil.Project.Scaffold` and `Ideil/UI/RunScaffold.lean`:

1. **Untrusted text cannot leave its place in the generated source** (a property check over many
   generated strings, seeded, with the hostile pieces mixed in: quotes, backslashes, `:::`,
   backtick fences, braces, `%%%`, comment brackets, dollars, control characters, guillemets,
   non-ASCII): `litOf` is a Lean string literal Lean reads back as the same string; `textOf`
   holds no newline and no unescaped character that Verso's inline syntax gives a meaning, and
   reads back (Verso's `\c` → `c`) as the input with its white space folded; `mathOf`,
   `codeOf` and `paragraphOf` hold no newline and no backtick outside a span they opened; labels
   use letters, digits and `_` only and are unique; an `import` line takes guillemet-quoted
   components or nothing.
2. **The plan** of a project with hostile names and docstrings: a module whose name cannot be
   imported is left out and named in the README; private declarations are left out; nodes link
   their Lean declarations, theorems get proofs, statement uses become labels; the lakefile
   quotes its strings; the manifest takes the project by path, its packages from the project's
   folder and the generator's pins for the rest; the compiled-in pins equal
   `generator/lake-manifest.json`.
3. **The folder** (`create`, on a scratch project with site data in a scratch cache): written into
   `blueprint/`; a second run writes nothing and asks with `blueprint-2`; with that name it writes
   there; a folder that exists is refused as such; the project's own files and the first folder
   are unchanged (their bytes before and after); no data: refused, nothing written.
4. **The command**: in a trusted folder it sends `AppJob.scaffold root none`; restricted, it sends
   nothing and opens the trust prompt; the ask opens `[Create in blueprint-2] [Cancel]` with
   Cancel selected, whose Create sends the job with that name; done, it opens the new folder's
   `BlueprintMain.lean`; the job is a `blueprint` effect refused with an answer.
-/

namespace LeanTests.Scaffold

open LeanTests.Support (Check withTempDir evs cmd hasJob)
open LeanTests.TrustPrompt (base answered pressButton)
open Ideil.UI Ideil.Project.Scaffold
open Lean

/-! ## 1. Untrusted text -/

/-- Pieces that mean something in Lean or Verso source, mixed into the generated strings. -/
def hostile : Array String :=
  #["\"", "\\", ":::", "::::::", "```", "`", "{x}", "{include 0 A}", "%%%", "-/", "/-", "--",
    "$", "$$", "$`x`", "#doc (Manual) \"t\" =>", "\n", "\n\n", "\r", "\t", "\x00", "\x07",
    "\x1b[2J", "\x7f", "\u0085", "«", "»", "*", "_", "[", "]", "!", "#", "> ", "1. ", "- ",
    "é", "∀", "𝔸", ":::proof \"x\"\n", "\\$", "\\`", "end", " "]

/-- A pseudo-random generator (a linear congruential step). -/
def next (seed : Nat) : Nat := (seed * 6364136223846793005 + 1442695040888963407) % 2 ^ 64

/-- The `n`-th generated string from `seed`: up to eight hostile pieces and printable ASCII. -/
def sample (seed : Nat) : String := Id.run do
  let mut s := ""
  let mut r := next seed
  for _ in [0:(r % 9) + 1] do
    r := next r
    if r % 3 == 0 then s := s ++ hostile[(r / 3) % hostile.size]!
    else s := s.push (Char.ofNat (32 + (r / 7) % 95))
  return s

/-- Verso's reading of inline text: `\c` is `c` (`Verso.Parser.unescapeStr`). -/
def unescape (s : String) : String := Id.run do
  let mut out := ""
  let mut esc := false
  for c in s.toList do
    if esc then out := out.push c; esc := false
    else if c == '\\' then esc := true
    else out := out.push c
  return out

/-- Whether every character of `s` that Verso's inline syntax gives a meaning is escaped. -/
def escapedAll (s : String) : Bool := Id.run do
  let mut esc := false
  for c in s.toList do
    if esc then esc := false
    else if c == '\\' then esc := true
    else if "*_[]{}`$!:#%".contains c then return false
  return !esc

/-- Whether every code span of `s` that opens closes: outside a span `\c` is an escape, inside one
every character but a backtick is literal (Verso's code spans have no escapes). -/
def ticksPaired (s : String) : Bool := Id.run do
  let mut esc := false
  let mut inSpan := false
  for c in s.toList do
    if inSpan then
      if c == '`' then inSpan := false
    else if esc then esc := false
    else if c == '\\' then esc := true
    else if c == '`' then inSpan := true
  return !inSpan && !esc

/-- Section 1: generated strings, seeded, with the hostile pieces mixed in, cannot leave their
place in the generated source (literals, text, spans, labels, imports read back). -/
def textChecks (check : Check) : IO Unit := do
  let samples := (List.range 2000).toArray.map sample ++ hostile
  let lit := samples.filter fun s => Syntax.decodeStrLit (litOf s) != some s
  check "create from code: a Lean string literal of any text reads back as that text"
    lit.isEmpty s!"{lit.extract 0 3}"
  let text := samples.filter fun s =>
    let t := textOf s
    t.contains '\n' || t.contains '\r' || !escapedAll t || unescape t != folded s
  check "create from code: text is one line, every Verso-active character escaped, read back as \
    the input folded" text.isEmpty s!"{text.extract 0 3}"
  let spans := samples.filter fun s =>
    let ms := [mathOf s false, mathOf s true, codeOf s, paragraphOf s] ++ (paragraphsOf s).toList
    ms.any fun m => m.contains '\n' || m.contains '\r' || !ticksPaired m ||
      m.any (fun c => dropped c)
  check "create from code: formulas, code and paragraphs hold no line break, no control \
    character and no backtick outside their spans" spans.isEmpty s!"{spans.extract 0 3}"
  let (_, labels) := samples.foldl (init := (({} : Std.HashSet String), #[]))
    fun (used, out) s => let l := labelOf used s; (used.insert l, out.push l)
  let bad := labels.filter fun l => !l.all labelChar || !(l.toList.head?.any Char.isAlpha)
  check "create from code: labels are letters, digits and `_`, start with a letter, all unique"
    (bad.isEmpty && (labels.toList.eraseDups).length == labels.size) s!"{bad.extract 0 3}"
  let imports := samples.filterMap importOf?
  check "create from code: an import takes guillemet-quoted components, or nothing"
    (imports.all fun i => (i.splitOn ".").all fun c =>
      c.startsWith "«" && c.endsWith "»" && ((c.drop 1).dropEnd 1).toString.all
        (fun ch => ch != '«' && ch != '»' && !dropped ch && ch != ' ' && ch != '\n') &&
      c.length > 2)
    s!"{imports.extract 0 3}"
  check "create from code: examples"
    (textOf "a *b* {c}\n\nd" == "a \\*b\\* \\{c\\} d" &&
      mathOf "x^2\n+ 1" false == "$`x^2 + 1`" && mathOf "a`b" true == "\\$\\$a\\`b\\$\\$" &&
      paragraphOf "Let $x$ be `n` and $$y$$, \\* kept" ==
        "Let $`x` be `n` and $$`y`\\, \\* kept" &&
      importOf? "A.end" == some "«A».«end»" && importOf? "A.«b»" == none &&
      importOf? "A..B" == none && labelOf {} "Foo.bar'" == "Foo_bar_" &&
      labelOf (({} : Std.HashSet String).insert "Foo") "Foo" == "Foo_2" &&
      labelOf {} "1x" == "d_1x")
    s!"{paragraphOf "Let $x$ be `n` and $$y$$, \\* kept"}"

/-- Spans that touch: Verso reads a run of backticks as one delimiter and refuses `$`a``b``, so
two spans are never left touching (checked against the real Verso build by
`tests/build/scaffold_build.sh`). -/
def touchingChecks (check : Check) : IO Unit := do
  let j := spanJoiner
  check "create from code: touching spans are kept apart by a word joiner"
    (paragraphOf "$p$`q` and `r``s` and `t`$u$" ==
      s!"$`p`{j}`q` and `r`{j}`s` and `t`{j}$`u`") (paragraphOf "$p$`q` and `r``s` and `t`$u$")
  let samples := (List.range 2000).toArray.map sample ++ hostile ++
    #["$a$$b$`c``d`$e$", "``x``", "`$`$`", "$$a$$`b`"]
  let bad := samples.filter fun s => ((paragraphOf s).splitOn "``").length > 1
  check "create from code: no paragraph holds a run of two backticks" bad.isEmpty
    s!"{(bad.extract 0 3).map paragraphOf}"

/-- The folder goes into place in one step that never replaces anything
(`Ideil.Rt.IO.renameExclusive`): an empty folder or a dangling link made at its name meanwhile
stays, and the move fails. -/
def exclusiveChecks (check : Check) : IO Unit := withTempDir fun d => do
  let src := d / "src"
  Ideil.Rt.IO.mkdir src
  IO.FS.writeFile (src / "f") "x"
  Ideil.Rt.IO.mkdir (d / "empty")
  discard <| Ideil.Rt.IO.runUngated
    { cmd := "/bin/ln", args := #["-s", (d / "nowhere").toString,
    (d / "dangling").toString] }
  let tryMove (dst : System.FilePath) : IO Bool := do
    try Ideil.Rt.IO.renameExclusive src dst; return true catch _ => return false
  let ontoEmpty ← tryMove (d / "empty")
  let ontoLink ← tryMove (d / "dangling")
  let fresh ← tryMove (d / "new")
  check ("create from code: the move into place fails on an empty folder and a dangling " ++
      "link, and works onto nothing")
    (!ontoEmpty && !ontoLink && fresh &&
      (← Ideil.Rt.IO.isLink (d / "dangling")) && (← Ideil.Rt.IO.fileExists (d / "new" / "f")))
    s!"{ontoEmpty} {ontoLink} {fresh}"

/-! ## 2. The plan -/

/-- Site data with a hostile module name, a module that cannot be imported, a private
declaration and hostile docstrings. -/
def siteData : Json :=
  let decl (n kind : String) (doc? : Option String) (priv := false)
      (uses : Array (String × String) := #[])
      (stmt? : Option (String × Option String) := none) : Json :=
    Json.mkObj ([("name", Json.str n), ("kind", Json.str kind), ("isPrivate", Json.bool priv),
      ("uses", Json.arr (uses.map fun (u, k) => Json.mkObj [("name", u), ("kind", k)]))] ++
      (doc?.map fun d => [("doc", Json.str d)]).getD [] ++
      (stmt?.map fun (t, p) => [("statement", Json.mkObj ([("text", Json.str t)] ++
        (p.map fun p => [("proof", Json.str p)]).getD []))]).getD [])
  Json.mkObj [("format", "verso-blueprint-code-1"), ("modules", Json.arr #[
    Json.mkObj [("module", "Proj.Basic"), ("declarations", Json.arr #[
      decl "Proj.double" "def" (some "The *double*\n:::\n```\n{x} %%% -/ $2n$"),
      decl "Proj.double_eq" "theorem" none (uses := #[("Proj.double", "statement"),
        ("Other.thing", "proof")]) (stmt? := some ("Doubling $2n = n + n$.", some "By `rfl`.")),
      decl "Proj.secret" "def" none (priv := true)])],
    Json.mkObj [("module", "Proj.«bad»"), ("declarations", Json.arr #[decl "Proj.x" "def" none])],
    Json.mkObj [("module", "Proj.Empty"), ("declarations", Json.arr #[])]])]

/-- The project of these tests. -/
def project (manifest : Json := Json.mkObj [("name", "proj-x"), ("packagesDir", ".lake/packages"),
    ("packages", Json.arr #[Json.mkObj [("type", "git"), ("name", "mathlib"),
      ("configFile", "lakefile.lean")], Json.mkObj [("type", "path"), ("name", "«Local»"),
      ("dir", "lib/local"), ("configFile", "lakefile.toml")]])]) : Project :=
  { package := "proj-x", manifest, toolchain := "leanprover/lean4:v4.36.0\n",
    title := "Proj \"x\" {y}" }

/-- Section 2: the plan of a project with hostile names and docstrings (modules left out and
named, private declarations dropped, links, labels, the lakefile, the manifest and its pins). -/
def planChecks (check : Check) : IO Unit := do
  let .ok (mods, privates) := modulesOf siteData | check "create from code: data read" false ""
  let .ok (files, skipped) := plan project mods privates
    | check "create from code: the plan" false ""
  let file (p : String) := (files.find? (·.1 == p)).map (·.2) |>.getD ""
  let ch := file "ProjXBlueprint/Chapter1.lean"
  check "create from code: one chapter per module with declarations; an unimportable module and \
    private declarations left out and named"
    (privates == 1 && files.any (·.1 == "ProjXBlueprint/Chapter1.lean") &&
      !files.any (·.1 == "ProjXBlueprint/Chapter2.lean") &&
      skipped.size == 1 && (file "README.md").contains "Proj.«bad»" &&
      (file "README.md").contains "1 private declarations" && !ch.contains "secret")
    s!"{files.map (·.1)} {skipped}"
  check "create from code: nodes link their declarations, theorems get proofs, uses are labels"
    (ch.contains ":::definition \"Proj_double\" (lean := \"Proj.double\")" &&
      ch.contains (":::theorem \"Proj_double_eq\" (lean := \"Proj.double_eq\") " ++
        "(uses := \"Proj_double\")") &&
      ch.contains ":::proof \"Proj_double_eq\"\nBy `rfl`\\." &&
      ch.contains "Doubling $`2n = n + n`\\." && ch.contains "import «Proj».«Basic»" &&
      -- the docstring's hostile lines stay text on one line
      ch.contains "The \\*double\\* \\:\\:\\: \\`\\`\\` \\{x\\} \\%\\%\\% \\-\\/ $`2n`")
    ch
  let root := file "ProjXBlueprint.lean"
  check "create from code: the root document's title and includes, the graph and summary"
    (root.contains s!"#doc (Manual) {litOf (textOf "Proj \"x\" {y}")} =>" &&
      litOf (textOf "Proj \"x\" {y}") == "\"Proj \\\\\\\"x\\\\\\\" \\\\{y\\\\}\"" &&
      root.contains "{include 0 ProjXBlueprint.Chapter1}" && root.contains "{blueprint_graph}" &&
      root.contains "{blueprint_summary}" && (file "BlueprintMain.lean").contains
        "(%doc ProjXBlueprint)") root
  let lf := file "lakefile.toml"
  check "create from code: the lakefile requires the project by path and the three forks"
    (lf.contains "name = \"proj-x\"\npath = \"..\"" &&
      lf.contains "git = \"https://github.com/eric-vergo/verso-blueprint.git\"" &&
      lf.contains "name = \"ProjXBlueprint\"") lf
  let .ok m := Json.parse (file "lake-manifest.json") | check "create from code: manifest" false ""
  let pk := (m.getObjValAs? (Array Json) "packages").toOption.getD #[]
  let nameIs (n : String) (e : Json) := (e.getObjValAs? String "name").toOption == some n
  let dirOf (n : String) :=
    (pk.find? (nameIs n)).bind fun e => (e.getObjValAs? String "dir").toOption
  let gen := ((Json.parse generatorManifest).toOption.bind fun g =>
    (g.getObjValAs? (Array Json) "packages").toOption).getD #[]
  check "create from code: the manifest takes the project by path, its packages where it keeps \
    them, the generator's pins for the rest"
    (dirOf "proj-x" == some ".." && dirOf "mathlib" == some "../.lake/packages/mathlib" &&
      dirOf "«Local»" == some "../lib/local" &&
      pk.any (nameIs "VersoBlueprint") &&
      pk.size == 3 + gen.size) (file "lake-manifest.json")
  let disk ← IO.FS.readFile "generator/lake-manifest.json"
  check "create from code: the compiled-in pins are generator/lake-manifest.json's"
    (disk == generatorManifest) ""

/-! ## 3. The folder -/

/-- Every file under `d` with its bytes, the folders in `skip` left out. -/
partial def snapshot (d : System.FilePath) (skip : List String := []) :
    IO (Array (String × ByteArray)) := do
  let mut out := #[]
  for e in ← d.readDir do
    if skip.contains e.fileName then continue
    if ← e.path.isDir then out := out ++ (← snapshot e.path)
    else out := out.push (e.path.toString, ← IO.FS.readBinFile e.path)
  return out.qsort (·.1 < ·.1)

/-- Section 3: `create` on a scratch project writes `blueprint/`, refuses an existing folder or
missing site data, and leaves the project's own files byte for byte unchanged. -/
def folderChecks (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let proj := tmp / "proj"
  IO.FS.createDirAll (proj / "Proj")
  IO.FS.writeFile (proj / "lakefile.toml") "name = \"proj-x\"\n"
  IO.FS.writeFile (proj / "lean-toolchain") "leanprover/lean4:v4.36.0\n"
  IO.FS.writeFile (proj / "lake-manifest.json") (project.manifest.pretty ++ "\n")
  IO.FS.writeFile (proj / "Proj" / "Basic.lean") "def double (n : Nat) := n + n\n"
  let folder := tmp / "cache" / "site"
  -- no data yet: refused, nothing written
  let r0 ← create proj (site? := some folder)
  let none0 := !(← (proj / "blueprint").pathExists)
  IO.FS.createDirAll folder
  IO.FS.writeFile (folder / "code-site.json") siteData.compress
  let before ← snapshot proj
  let r1 ← create proj (site? := some folder)
  let mid ← snapshot proj ["blueprint"]
  let first ← snapshot (proj / "blueprint")
  let r2 ← create proj (site? := some folder)
  let r3 ← create proj (some "blueprint-2") (site? := some folder)
  let r4 ← create proj (some "blueprint-2") (site? := some folder)
  let r5 ← create proj (some "../outside") (site? := some folder)
  let after ← snapshot proj ["blueprint", "blueprint-2"]
  check "create from code: refused without the generated site's data, nothing written"
    (r0 matches .refused _ && none0) s!"{repr r0}"
  check "create from code: written into blueprint/, the project's files unchanged"
    (r1 matches .created _ _ && (first.any (·.1.endsWith "BlueprintMain.lean")) &&
      before == mid && before == after) s!"{repr r1}"
  check "create from code: a second run asks with blueprint-2; with that name it writes there; \
    a folder that exists or another name is refused; the first folder is unchanged"
    (r2 == .ask (proj / "blueprint") "blueprint-2" && r3 matches .created _ _ &&
      r4 matches .refused _ && r5 matches .refused _ &&
      (← snapshot (proj / "blueprint")) == first &&
      !(← (tmp / "outside").pathExists))
    s!"{repr r2} {repr r3} {repr r4} {repr r5}"

/-! ## 4. The command -/

/-- Section 4: the command sends the scaffold job when trusted, opens the trust prompt when
restricted, asks before a second folder and opens the new `BlueprintMain.lean` when done. -/
def commandChecks (check : Check) : IO Unit := do
  let plain := base false
  let (_, c1) := cmd plain .blueprintScaffold
  check "create from code: the command sends the job for the folder"
    (hasJob c1 (· == .scaffold "/w/proj" none)) s!"{repr c1}"
  let (r, _) := answered (evs (base) [.focus false]).1
  let (r, _) := LeanTests.Support.keys r [.esc]  -- Stay restricted
  let (r, cr) := cmd r .blueprintScaffold
  check "create from code, restricted: nothing sent, the trust prompt opens"
    (!hasJob cr (· matches .scaffold ..) &&
      r.dialog?.any (·.body.extract 0 2 == State.scaffoldWhy)) s!"{repr cr}"
  let (a, _) := evs plain [.app (.scaffoldAsk "/w/proj" "/w/proj/blueprint" "blueprint-2")]
  let d := a.dialog?
  check "create from code: an existing folder asks, Cancel selected"
    (d.any fun d => d.buttons.map (·.1) == #["Create in blueprint-2", "Cancel"] && d.sel == 1)
    s!"{repr d}"
  let (_, cc) := pressButton a "Create in blueprint-2"
  check "create from code: Create sends the job with the free name"
    (hasJob cc (· == .scaffold "/w/proj" (some "blueprint-2"))) s!"{repr cc}"
  let (_, cd) := evs plain [.app (.scaffoldDone "/w/proj" (some "/w/proj/blueprint") "done")]
  check "create from code: when written, the new folder's BlueprintMain.lean opens"
    (cd.any fun | .openFile p .. => p == "/w/proj/blueprint/BlueprintMain.lean" | _ => false)
    s!"{repr cd}"
  let j : AppJob := .scaffold "/w/proj" none
  check "create from code: a blueprint effect, refused with an answer"
    (j.effect == .blueprint && !allowed .restricted (.io j) &&
      j.refusedAnswer == some (.scaffoldDone "/w/proj" none (Trust.refusal .blueprint))) ""

/-- The checks (see the module docstring). -/
def run (check : Check) : IO Unit := do
  textChecks check
  touchingChecks check
  exclusiveChecks check
  planChecks check
  folderChecks check
  commandChecks check

end LeanTests.Scaffold
