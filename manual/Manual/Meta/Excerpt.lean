/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
module
public import VersoManual
public meta import VersoManual
public meta import SubVerso.Module.Decl
public import Manual.Meta.Checks
public meta import Manual.Meta.Checks
public import Manual.Meta.Roles
public meta import Manual.Meta.Roles

/-!
# Excerpts of IDEiL's code

This module has two elements that show a declaration of IDEiL as it is in the source. The
declaration is highlighted, with the hovers that the editor shows (types, docstrings). The
elements take it from the code that the docs build compiles:

* `{declSource Ideil.Core.Pos}` on its own line: the whole command that defines the declaration
  (its docstring, attributes and body). Options:
  - `-docstring` leaves out the docstring at the start.
  - `(fields := "line col")` keeps the header of a structure or an inductive type and only the
    named fields or constructors. Each omitted run shows as `…`. An unknown name makes the build
    fail.
* `{declSig Ideil.Core.Pos}` on its own line, or `{declSig}` with the name in backticks in a
  sentence: only the signature, up to the `:=`, `where` or `|` that starts the body, without the
  docstring and attributes.

The element resolves the name like `{name}`. It must be a declaration that the page imports, from
a module of IDEiL (`Ideil…`, `IdeilGui…`).

## Where the code comes from

The `highlighted` module facet of SubVerso elaborates a module again. It writes the commands of the
module to `manual/.lake/build/highlighted/<Module>.json`, with their source ranges, the names that
each defines and the highlighted code. `scripts/docs-build.sh` builds the facet for the modules
that the manual quotes before it builds the manual. An element finds the command of the declaration
with `SubVerso.Module.Module.findDecl?`. It looks first by name, then by the position that Lean
records, then by the enclosing name (a field or a constructor of a structure gives the structure).

## Why an excerpt cannot go stale

* When the page is built, the element checks that the text of the command is the text of the
  source file at the range of the declaration, as the environment records it now. The range comes
  from `Lean.findDeclarationRanges?` of the name or of a name that its command defines. The command
  also has the blank lines and line comments before it. A JSON older than the source is different
  there, also when the declaration only became longer at its end. The build then fails with a
  message to run the docs build. A declaration whose range Lean does not record also makes the
  build fail.
* The docs build first builds the facet of each quoted module again. When a JSON changed, it makes
  Lake build again the pages that quote code, so that their excerpts are taken again.
* If the JSON of a module does not exist yet, the page fails with that message. The element leaves
  the name of the module in `manual/.lake/build/highlighted-wanted/`. The docs build reads this
  folder, builds the facets, and builds the manual again (one time).
-/

open Verso Genre Manual Doc Elab ArgParse
open Lean (Json quote Name)
open SubVerso.Highlighting
open SubVerso.Module (Module DeclSource)
open Verso.Code.External (CodeConfig)

public section

namespace IdeilManual

/-- The highlighted commands of module `mod`, read from the JSON of the facet. If the JSON is
missing, the function writes the name of the module in `wantedDir`. Then it fails with an error
that tells what to run. -/
meta def loadHighlighted (mod : Name) : DocElabM Module := do
  let root ← repoRoot
  let f := highlightedFile root mod
  unless ← f.pathExists do
    IO.FS.createDirAll (wantedDir root)
    IO.FS.writeFile (wantedDir root / mod.toString) ""
    throwError "no highlighted source of {mod} yet: run `bash scripts/docs-build.sh`, which \
      builds it (`lake build +{mod}:highlighted` in manual/) and the manual again"
  let json ← match Json.parse (← IO.FS.readFile f) with
    | .ok j => pure j
    | .error e => throwError "the highlighted source of {mod} ({f}) is not JSON: {e}"
  match Module.fromJson? json with
  | .ok m => pure m
  | .error e => throwError "the highlighted source of {mod} ({f}) cannot be read: {e}"

/-- The command that defines `n`, from the highlighted source of its module. The function makes
sure that the command is the same as the text of the source file (see the module docstring). -/
meta def declCommand (n : Name) : DocElabM DeclSource := do
  let env ← Lean.getEnv
  let some idx := env.getModuleIdxFor? n
    | throwError "{n} is not declared in a module this page imports"
  let some mod := env.allImportedModuleNames[idx.toNat]?
    | throwError "{n}: no module name for its module index"
  unless ideilModule mod do
    throwError "{n} is declared in {mod}, not in IDEiL's code; an excerpt quotes IDEiL only"
  let pos? := (← Lean.findDeclarationRanges? n).map (·.range.pos)
  let some d := (← loadHighlighted mod).findDecl? n pos?
    | throwError "{n}: no command of {mod}'s highlighted source defines it"
  -- the ranges the environment knows now, of `n` and of the names its command defines (a field's
  -- range is its own; the structure's is the whole command's), never the JSON's own range
  let names := #[n] ++ d.owner?.toArray ++ d.defines
  let mut ranges : Array (Lean.Position × Lean.Position) := #[]
  for m in names do
    if let some r ← Lean.findDeclarationRanges? m then
      ranges := ranges.push (r.range.pos, r.range.endPos)
  if ranges.isEmpty then
    throwError "{n}: Lean records no source range for it or for the names its command defines, \
      so its excerpt cannot be checked against {moduleSourcePath mod}"
  let src ← IO.FS.readFile ((← repoRoot) / moduleSourcePath mod)
  unless ranges.any fun (s, e) => commandMatches d.code.toString src s e do
    throwError "the highlighted source of {mod} is older than {moduleSourcePath mod} (the \
      command of {n} is not the file's text at its range): run `bash scripts/docs-build.sh`"
  return d

/-- The arguments of `declSource`. They are the declaration, `-docstring` to remove its docstring,
and `(fields := "a b")` to keep only those fields or constructors. -/
structure DeclSourceArgs where
  name : Lean.Ident × Name
  docstring : Bool
  fields : Option String

meta instance : FromArgs DeclSourceArgs DocElabM where
  fromArgs := DeclSourceArgs.mk <$> .positional `name .documentableName <*>
    .flag `docstring true <*> .named `fields .string true

/-- A declaration's source as a code block: `{declSource Ideil.Core.Pos}` (see the module
docstring for `-docstring` and `(fields := …)`). -/
@[block_command]
meta def declSource : BlockCommandOf DeclSourceArgs
  | ⟨(x, n), docstring, fields⟩ => do
    let d ← declCommand n
    let mut hl := d.code
    unless docstring do hl := withoutDocstring hl
    if let some fs := fields then
      let keep := (fs.splitOn " ").filter (!·.isEmpty) |>.toArray
      match keepFields hl keep with
      | .ok h => hl := h
      | .error e => throwErrorAt x "{n}: {e}"
    else
      hl := trimLines hl.lines
    ``(Block.other (Verso.Genre.Manual.Block.lean $(quote hl) $(quote excerptConfig)) #[])

/-- The argument of the block form of `declSig`: the declaration. -/
structure DeclSigArgs where
  name : Lean.Ident × Name

meta instance : FromArgs DeclSigArgs DocElabM where
  fromArgs := DeclSigArgs.mk <$> .positional `name .documentableName

/-- A declaration's signature as a code block: `{declSig Ideil.Core.Pos}`. -/
@[block_command]
meta def declSig : BlockCommandOf DeclSigArgs
  | ⟨(_, n)⟩ => do
    let hl := signatureOf (← declCommand n).code
    ``(Block.other (Verso.Genre.Manual.Block.lean $(quote hl) $(quote excerptConfig)) #[])

/-- A declaration's signature in a sentence, on one line: `{declSig}` with the name in backticks. -/
@[role declSig]
meta def declSigRole : RoleExpanderOf Unit
  | (), args => do
    let txt ← roleArg args
    let n ← Lean.Elab.realizeGlobalConstNoOverloadWithInfo (Lean.mkIdent txt.toName)
    let hl := oneLine (signatureOf (← declCommand n).code)
    ``(Inline.other (Verso.Genre.Manual.Inline.lean $(quote hl) $(quote excerptConfig)) #[])

end IdeilManual
