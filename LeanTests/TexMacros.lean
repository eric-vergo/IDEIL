/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import Ideil.Project.TexMacros
import Ideil.UI.MathView
import LeanTests.PixelChromeBase
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# A project's TeX macros in the editor's formulas

Checks for `Ideil.Project.TexMacros` and `Ideil.UI.RunTexMacros`: the `tex_prelude` literals of a
Lean source (ordinary and raw strings, indented, not in the middle of a line), the definitions of
TeX texts as LeAnTeX's macros (`\newcommand` with arguments, `\DeclareMathOperator`, `\def`, `\let`,
a later definition replacing an earlier one, the caps on names, bodies and the count), the reading
of a project (the fixture `tests/fixtures/texmacros`: a Verso prelude and a leanblueprint folder;
an unchanged stamp reads nothing; a changed file is read again; a link out of the project, a FIFO
and an oversized file are not read and do not stall the read), and the reducer as a user meets it:
a formula that uses a project macro is drawn once the macros arrive and shows its source as
rejected before; a save and the window's focus ask again; a folder in restricted mode asks for
nothing; a macro whose expansion explodes is rejected, not laid out.
-/

namespace TexMacrosTest

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open Ideil.Project.TexMacros (preludeChunks defOf? macrosOf load)
open LeanTests.Support (Check evs hasJob withRtTempDir)

/-- The macros of `tests/fixtures/texmacros`, as `load` reads them. -/
def fixtureDefs : Array (String × String) :=
  #[("\\Q", "\\mathbb{Q}"), ("\\hull", "\\mathsf{Co}(#1)"), ("\\tr", "\\mathrm{tr}"),
    ("\\RR", "\\mathbb{R}"), ("\\Span", "\\operatorname{span}")]

/-- Whether formula `tex` (inline) lays out with `defs`. -/
def laysOut (tex : String) (defs : Array (String × String)) : Bool :=
  match TexMath.layout tex false {} defs with
  | .ok _ => true
  | .error _ => false

/-- The pure readers. -/
def pureChecks (check : Check) : IO Unit := do
  let src := "import Verso\n\ntex_prelude r#\"\\newcommand{\\A}{a}\"#\n" ++
    "  tex_prelude \"\\\\def\\\\B{b}\"\n" ++
    "def x := 1 -- tex_prelude \"\\\\def\\\\C{c}\"\ntex_prelude r##\"\\def\\D{\"#}\"##\n"
  let cs := preludeChunks src
  check "tex macros: tex_prelude literals, raw and ordinary, indented; none mid-line"
    (cs == #["\\newcommand{\\A}{a}", "\\def\\B{b}", "\\def\\D{\"#}"]) s!"{cs}"
  check "tex macros: a source without tex_prelude gives nothing"
    (preludeChunks "def x := \"\\\\def\"\n").isEmpty ""
  let ms := macrosOf #["\\newcommand{\\hull}[1]{\\mathsf{Co}(#1)}\n" ++
    "\\DeclareMathOperator{\\Span}{span}\n\\def\\pair#1#2{(#1,#2)}\n\\let\\phi\\varphi\n" ++
    "\\newcommand{\\R}{\\mathbf{R}}",
    "\\renewcommand{\\R}{\\mathbb{R}}\n\\newcommand{\\opt}[1][x]{#1}"]
  check "tex macros: newcommand, DeclareMathOperator, def, let; a later definition replaces one"
    (ms == #[("\\hull", "\\mathsf{Co}(#1)"), ("\\Span", "\\operatorname{span}"),
      ("\\pair", "(#1,#2)"), ("\\phi", "\\varphi"), ("\\R", "\\mathbb{R}")]) s!"{ms}"
  check "tex macros: a name that is not one, a body over the limit are left out"
    ((defOf? "\\def\\a b{c}").isNone && (defOf? "\\def\\x y{z}").isNone &&
      (defOf? s!"\\def\\big\{{String.ofList (List.replicate 5000 'x')}}").isNone &&
      (defOf? "\\def\\ok{x}") == some (.define "\\ok" "x" 0)) ""
  let many := String.intercalate "\n"
    ((List.range 2500).map fun i => s!"\\newcommand\{\\m{String.ofList ((toString i).toList.map
      fun c => Char.ofNat (c.toNat - '0'.toNat + 'a'.toNat))}}\{{i}}")
  check "tex macros: at most maxMacros definitions"
    ((macrosOf #[many]).size == Ideil.Project.TexMacros.maxMacros) s!"{(macrosOf #[many]).size}"
  -- what a user sees: a formula with the project's macro draws only with the macros
  check "tex macros: a formula using a project macro is rejected without the macros, drawn with"
    (!laysOut "\\RR \\times \\hull{A}" #[] && laysOut "\\RR \\times \\hull{A}" fixtureDefs &&
      !laysOut "\\nosuchmacro" fixtureDefs) ""
  -- a macro whose expansion doubles at each level is bounded by LeAnTeX's token limit
  let name (k : Nat) : String := s!"\\b{String.ofList (List.replicate k 'a')}"
  let bomb := (List.range 40).toArray.map fun i => (name (i + 1), name (i + 2) ++ name (i + 2))
  let (e, cpu, _) ← LeanTests.Support.timedPure fun _ => TexMath.layout "\\ba" false {} bomb
  check "tex macros: an exploding macro is rejected"
    (match e with | .error _ => true | .ok _ => false)
    (match e with | .error m => m | .ok _ => "laid out")
  -- the work done, as CPU time where `ps` reads it, which a loaded machine does not lengthen much:
  -- a bound of its own (`boundCheck`), far above the time measured
  LeanTests.Support.boundCheck check
    "tex macros: an exploding macro is rejected, in bounded work" cpu
    (LeanTests.Support.Span.ofMs 5000) (strict := true)

/-- The text of formula `tex` (inline) as drawn with `defs`: the characters of its glyphs, in
order; `none` when it is rejected. -/
def glyphs (tex : String) (defs : Array (String × String)) : Option String :=
  match TexMath.layout tex false {} defs with
  | .ok l => some (String.ofList (l.dl.items.toList.filterMap fun
      | .glyph _ c .. => some c
      | _ => none))
  | .error _ => none

/-- The (font, character) pairs of formula `tex` as drawn with `defs`; `none` when rejected. -/
def faced (tex : String) (defs : Array (String × String)) : Option (List (String × Char)) :=
  match TexMath.layout tex false {} defs with
  | .ok l => some (l.dl.items.toList.filterMap fun
      | .glyph f c .. => some (f.name, c)
      | _ => none)
  | .error _ => none

/-- `\let` copies a meaning at the point it is read; a definition that is its own name is
dropped; a macro takes the arguments it declares. -/
def letChecks (check : Check) : IO Unit := do
  -- the leanblueprint template's pair (`print.tex`), then a macro built on `\mathbb`
  let tpl := "\\let\\oldmathbb\\mathbb\n\\let\\mathbb\\oldmathbb\n" ++
    "\\newcommand{\\R}{\\mathbb{R}}\n"
  let ms := macrosOf #[tpl]
  check "tex macros: let: the template's \\let pair leaves \\mathbb its own meaning"
    (ms == #[("\\oldmathbb", "\\mathbb"), ("\\R", "\\mathbb{R}")]) s!"{ms}"
  check "tex macros: let: with the pair, $\\R$, $\\mathbb{Z}$, $\\oldmathbb{Q}$ and $x^2$ draw"
    (laysOut "\\R" ms && laysOut "\\mathbb{Z}" ms && laysOut "\\oldmathbb{Q}" ms &&
      laysOut "x^2" ms &&
      faced "\\mathbb{Z}" ms == faced "\\mathbb{Z}" #[] &&
      faced "\\oldmathbb{Z}" ms == faced "\\mathbb{Z}" #[] &&
      faced "\\mathbb{Z}" #[] != faced "Z" #[]) ""
  -- a copy of the project's own body at that point: a later change of the target does not follow
  let ms := macrosOf #["\\def\\A{a}\n\\let\\B\\A\n\\def\\A{z}\n"]
  check "tex macros: let: \\let copies the project's body as it is then"
    (ms == #[("\\A", "z"), ("\\B", "a")]) s!"{ms}"
  -- a built-in redefined after the \let: the alias cannot name the built-in and is left out
  let ms := macrosOf #["\\let\\oldbb\\mathbb\n\\renewcommand{\\mathbb}[1]{\\oldbb{#1}}\n"]
  check "tex macros: let: an alias of a built-in the project then redefines is left out (no loop)"
    (ms == #[("\\mathbb", "\\oldbb{#1}")]) s!"{ms}"
  -- an alias of a built-in string macro takes a copy of its body
  let b? := LeAnTeX.Tables.builtinStringMacros["\\neq"]?
  let ms := macrosOf #["\\let\\ne\\neq\n"]
  check "tex macros: let: an alias of a built-in string macro is a copy of its body"
    (b?.isSome && ms == #[("\\ne", b?.getD "")]) s!"{ms} {b?}"
  -- a definition that is its own name
  let ms := macrosOf #["\\def\\X{\\X}\n\\newcommand{\\Y}{ \\Y }\n\\def\\Z{z}\n"]
  check "tex macros: let: a definition whose body is its own name is dropped"
    (ms == #[("\\Z", "z")]) s!"{ms}"
  -- unused arguments: the declared count, as on the site
  let ms := macrosOf #["\\newcommand{\\first}[2]{#1}\n\\newcommand{\\second}[2]{#2}\n" ++
    "\\newcommand{\\none}[1]{n}\n"]
  check "tex macros: args: \\first{a}{b} draws a, \\second{a}{b} b, \\none{a}c nc"
    (glyphs "\\first{a}{b}" ms == some "a" && glyphs "\\second{a}{b}" ms == some "b" &&
      glyphs "\\none{a}c" ms == some "nc") s!"{ms} {glyphs "\\first{a}{b}" ms}"

/-- With `IDEIL_TEXMACROS_PROJECT=<folder>` (an APFS copy of a real blueprint project, such as
PrimeNumberTheoremAnd): every formula of the folder's Lean files (at most 400 files) is laid out
without the project's macros, as in restricted mode, and with them, as in a trusted folder; with
them no more are rejected. Nothing when the variable is unset. -/
def projectChecks (check : Check) : IO Unit := do
  let some root ← IO.getEnv "IDEIL_TEXMACROS_PROJECT" | return
  let some f ← load root | check "tex macros: project: its macros are read" false root
  let (files, _) ← Ideil.Project.Tree.walkWith root
    { skipName := fun n => n == ".lake" || n.startsWith ".", keepFile := (·.endsWith ".lean"),
      cap := 400 }
  let mut total := 0
  let mut without := 0
  let mut withM := 0
  for rel in files do
    let text ← IO.FS.readFile (System.FilePath.mk root / rel)
    let lines := (text.splitOn "\n").toArray
    for sps in Ideil.Lang.MathScan.scanLines .lean lines do
      for sp in sps do
        total := total + 1
        if !laysOut sp.tex #[] then without := without + 1
        if !laysOut sp.tex f.macros then withM := withM + 1
  check s!"tex macros: project: with its macros no more formulas are rejected than without \
      ({total} formulas, {f.macros.size} macros)" (total > 0 && withM ≤ without)
    s!"rejected: {withM} with the macros, {without} without"
  IO.println s!"  tex macros: project {root}: {total} formulas, {f.macros.size} macros, \
    rejected {withM} with them, {without} without"

/-- `load` on the fixture and on a project with what must not be read. -/
def loadChecks (check : Check) : IO Unit := do
  let some f ← load "tests/fixtures/texmacros" | check "tex macros: the fixture is read" false ""
  check "tex macros: the fixture's Verso prelude and leanblueprint macros"
    (f.macros == fixtureDefs && f.files == 3) s!"{f.macros} {f.files}"
  check "tex macros: an unchanged project is not read again"
    ((← load "tests/fixtures/texmacros" f.stamp).isNone) ""
  withRtTempDir fun dir => do
    let outside := dir / "outside"
    let proj := dir / "proj"
    IO.FS.createDirAll outside
    IO.FS.createDirAll (proj / "blueprint" / "src")
    IO.FS.writeFile (outside / "secret.tex") "\\newcommand{\\Secret}{s}\n"
    IO.FS.writeFile (outside / "Secret.lean") "tex_prelude \"\\\\def\\\\LeanSecret{s}\"\n"
    IO.FS.writeFile (proj / "BlueprintMain.lean") "-- marker\n"
    IO.FS.writeFile (proj / "Pre.lean") "tex_prelude r#\"\\newcommand{\\Own}{o}\"#\n"
    IO.FS.writeFile (proj / "blueprint" / "src" / "content.tex") "\\newcommand{\\Mine}{m}\n"
    -- a file over the size limit, a FIFO with no writer and links out of the project
    IO.FS.writeFile (proj / "Big.lean")
      ("tex_prelude \"\\\\def\\\\Big{b}\"\n" ++ String.ofList (List.replicate 1100000 '-'))
    discard <| IO.Process.output
      { cmd := "mkfifo", args := #[(proj / "blueprint" / "src" / "fifo.tex").toString] }
    discard <| IO.Process.output { cmd := "ln", args := #["-s", (outside / "secret.tex").toString,
      (proj / "blueprint" / "src" / "link.tex").toString] }
    discard <| IO.Process.output { cmd := "ln", args := #["-s", (outside / "Secret.lean").toString,
      (proj / "Link.lean").toString] }
    let some g ← load proj | check "tex macros: the project is read" false ""
    check "tex macros: only the project's own files; no link out, no FIFO, no oversized file"
      (g.macros == #[("\\Own", "o"), ("\\Mine", "m")]) s!"{g.macros}"
    -- a macro file changed on disk is read again
    IO.sleep 20
    IO.FS.writeFile (proj / "blueprint" / "src" / "content.tex")
      "\\newcommand{\\Mine}{m}\n\\newcommand{\\More}{x}\n"
    let h? ← load proj g.stamp
    let ok := match h? with
      | some h => h.macros.contains ("\\More", "x") && h.stamp != g.stamp
      | none => false
    check "tex macros: a changed macro file is read again" ok s!"{h?.map (·.macros)}"

/-- A GUI state on a Markdown file with the project's macros in a formula, at root `/w`. -/
def gui : State :=
  let s := PixelChromeBase.guiPx 1200 800
  let d : EditorDoc :=
    ({ buf := Buffer.ofString "Reals $\\RR$ here.\n", doc := { path := "/w/Notes.md" } } :
      EditorDoc).withLang
  { s with docs := #[d], active := 0, mathPreview := true, tree := FileTree.ofRoot "/w" "/" }

/-- Whether `cs` asks for the macros of `/w`. -/
def asks (cs : Array Cmd) : Bool := hasJob cs fun | .readTexMacros r _ => r == "/w" | _ => false

/-- The formula `\RR` as the state's frame lays it out. -/
def drawn (s : State) : Bool :=
  match s.prepareFrame.texCache[TexMath.key "\\RR" false]? with
  | some (.ok _) => true
  | _ => false

/-- The reducer: asking, the answer, saves and the focus, restricted mode. -/
def reducerChecks (check : Check) : IO Unit := do
  let (s1, c1) := evs gui [.focus false]
  check "tex macros: the GUI asks for the root's macros" (asks c1 && s1.texMacros.pending)
    s!"{c1.size}"
  check "tex macros: before they arrive the formula shows its source as rejected" (!drawn s1) ""
  let gen := s1.prepareFrame.mathGen
  let (s2, c2) := evs s1.prepareFrame [.app (.texMacrosRead "/w" 9 (some fixtureDefs))]
  check "tex macros: the answer sets them, the formulas are laid out again, the formula draws"
    (s2.texMacros.defs == fixtureDefs && s2.texMacros.stamp == 9 && !s2.texMacros.pending &&
      s2.mathGen == gen + 1 && drawn s2 && !asks c2) ""
  let (s3, _) := evs s2 [.app (.texMacrosRead "/other" 3 (some #[]))]
  check "tex macros: an answer for another root is dropped" (s3.texMacros.defs == fixtureDefs) ""
  let (_, c4) := evs s2 [.focus true]
  check "tex macros: the window's focus asks again with the stamp"
    (hasJob c4 fun | .readTexMacros "/w" 9 => true | _ => false) ""
  let (s5, c5) := evs s2 [.app (.command .save)]
  check "tex macros: a save asks again" (asks c5 && s5.texMacros.pending) ""
  let (s6, c6) := evs s5 [.focus true]
  check "tex macros: one read at a time; the next follows the answer"
    (!asks c6 && s6.texMacros.again) ""
  let (s7, c7) := evs s6 [.app (.texMacrosRead "/w" 9 none)]
  check "tex macros: an unchanged answer keeps them and starts the read asked for"
    (asks c7 && s7.texMacros.defs == fixtureDefs && !s7.texMacros.again) ""
  -- restricted mode: nothing is asked; trusting the folder asks
  let sub : TrustSubject := { path := "/w", kind := .lakeRoot, level := .restricted }
  let r := { gui with trust := { enabled := true, rootAsked := "/w",
                                 root? := some { path := "/w", subjects := #[sub] } } }
  let (r1, rc1) := evs r [.focus true, .app (.command .save)]
  check "tex macros: a folder in restricted mode asks for nothing"
    (!asks rc1 && r1.texMacros.defs.isEmpty && !drawn r1) ""
  let t := { r1 with trust := { r1.trust with
    root? := some { path := "/w", subjects := #[{ sub with level := .trusted }] } } }
  let (_, tc) := evs t [.focus false]
  check "tex macros: once it is trusted the macros are asked for" (asks tc) ""
  -- the terminal UI draws no formula with LeAnTeX: it asks for nothing
  let (_, tc2) := evs { gui with pxGeom := none } [.focus true]
  check "tex macros: the terminal UI asks for nothing" (!asks tc2) ""

/-- All of the above. -/
def run (check : Check) : IO Unit := do
  pureChecks check
  letChecks check
  projectChecks check
  loadChecks check
  reducerChecks check

end TexMacrosTest
