/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
module
public import VersoManual
public meta import VersoManual
public import Manual.Meta
public meta import Manual.Meta

/-!
# The API reference's markup

The generated pages of the API reference (`manual/Manual/Api/`, written by
`scripts/api-coverage.sh --update`) use these block commands:

* `{apiModule Ideil.Core.Buffer}`: the start of a module page. It gives the file of the module as a
  source location, then its module docstring.
* `{apiDecl Ideil.Core.Buffer.insert}`: one declaration. It gives its source location (file and
  line, read from the position of the declaration when the page is built), then the `{docstring}`
  block of Verso.
* `{apiSource "Main.lean" 12}` and an `apiMarkdown` code block: a source location and a piece of
  Markdown in full. The pages of the roots of the executables use them, because the manual cannot
  import these roots (each defines `main`, as the `Main.lean` of the manual itself does).

## Source locations

A location is a link `ideil:source/<path>:<line>:1`. When the user clicks an `ideil:` link, the web
tabs of IDEiL give it to the editor. The editor opens the file read-only at that line, from the
source that the app includes (`Contents/Resources/src`), or from the checkout when IDEiL runs from
a checkout. Outside IDEiL, the stylesheet hides the link and shows the location as text. A small
script makes that text a link into the repository. The address of the repository is
`IDEIL_MANUAL_SOURCE_URL` when the manual is generated (`Main.lean`). By default, it is the `main`
branch of the repository.

## Undocumented declarations

`apiDecl` makes the build fail on a missing docstring, exactly as `{docstring}` does. This applies
to the docstring of the declaration, of a field of a structure itself, or of a constructor of an
inductive type. The pages never set `verso.docstring.allowMissing`. A declaration of a module whose
directory is still on the allow-list (`manual/api-allow.txt`) is written
`{apiDecl … +pending}`. Its block shows what it has, followed by a warning that names what is
missing. When you delete the allow-list line and generate the pages again, `pending` goes away.
From then on, a gap makes the build fail.
-/

open Verso Genre Manual Doc Elab ArgParse
open Lean (ToJson FromJson Json quote)

public section

namespace IdeilManual

/-- The HTML of a source location `path:line`, in two forms. The first form is a link
(`ideil:source/<path>:<line>:1`) that the web tabs of IDEiL open as a read-only editor tab. IDEiL
marks each page that it shows with `<html data-lean-links>`. The second form is the same location
as text. In an ordinary browser, the stylesheet shows the text instead of the link. -/
def sourceHtml (path : String) (line : Nat) : Verso.Output.Html :=
  open Verso.Output.Html in
  let loc := s!"{path}:{line}"
  let href := s!"ideil:source/{path}:{line}:1"
  html%{<div class="ideil-src">{"source "}<a class="ideil-src-app" href={href}
      title="Open the source in IDEiL (read-only)">{.text loc}</a><span
      class="ideil-src-text" data-path={path} data-line={toString line}>{.text loc}</span></div>}

/-- The line in the data of a source location (`0` if the data is malformed). -/
def lineOf (j : Json) : Nat := ((Lean.fromJson? j : Except String Nat).toOption).getD 0

block_extension Block.apiSource (path : String) (line : Nat) where
  data := Json.arr #[Json.str path, Lean.toJson line]
  traverse _ _ _ := pure none
  toTeX := some fun _ _ _ data _ => do
    match data with
    | .arr #[.str p, l] => return .text s!"{p}:{lineOf l}"
    | _ => return .seq #[]
  toHtml := some fun _ _ _ data _ => do
    match data with
    | .arr #[.str p, l] => return sourceHtml p (lineOf l)
    | _ => return .empty

/-- The repository path of the file of module `mod`, for example `Ideil.Core.Buffer` →
`Ideil/Core/Buffer.lean`. -/
meta def modulePath (mod : Lean.Name) : String :=
  "/".intercalate (mod.components.map (·.toString)) ++ ".lean"

/-- The file and the line of declaration `n`: the file of its module and the line of its name. -/
meta def declSource? (n : Lean.Name) : DocElabM (Option (String × Nat)) := do
  let env ← Lean.getEnv
  let some idx := env.getModuleIdxFor? n | return none
  let some mod := env.allImportedModuleNames[idx.toNat]? | return none
  let some r ← Lean.findDeclarationRanges? n | return none
  return some (modulePath mod, r.selectionRange.pos.line)

/-- The parts of `n` that its docstring block shows and that have no docstring. These parts can be
`n` itself, the fields that a structure declares (not the inherited fields) and the constructors
of an inductive type. -/
meta def undocumentedParts (n : Lean.Name) : DocElabM (Array Lean.Name) := do
  let env ← Lean.getEnv
  let has (m : Lean.Name) : DocElabM Bool := return (← Lean.findDocString? env m).isSome
  let mut out := #[]
  unless ← has n do out := out.push n
  if Lean.isStructure env n then
    for f in Lean.getStructureFields env n do
      if (Lean.isSubobjectField? env n f).isSome then continue
      if let some p := Lean.getProjFnForField? env n f then
        unless Lean.isPrivateName p || (← has p) do out := out.push p
  else if let some (.inductInfo ii) := env.find? n then
    for c in ii.ctors do
      unless Lean.isPrivateName c || (← has c) do out := out.push c
  return out

/-- The raw HTML tags in Markdown text `s` outside code. A raw tag is a `<` followed by a letter,
`/` or `!`, outside backtick spans and fenced blocks. A Markdown renderer reads `<language>` as an
HTML tag and removes it, and the hover of an editor does the same. Thus a placeholder must be in
backticks. The API blocks escape such tags in module docstrings, and refuse them in declaration
docstrings. -/
meta def rawTags (s : String) : Array String := Id.run do
  let mut out := #[]
  let mut fenced := false
  for l in s.splitOn "\n" do
    if l.trimAscii.toString.startsWith "```" then fenced := !fenced; continue
    if fenced then continue
    let cs := l.toList.toArray
    let mut code := false
    for i in [0:cs.size] do
      if cs[i]! == '`' then code := !code
      else if !code && cs[i]! == '<' then
        if let some c := cs[i+1]? then
          if c.isAlpha || c == '/' || c == '!' then
            let tag := String.ofList ((cs.extract i cs.size).toList.takeWhile (· != '>'))
            out := out.push (tag ++ ">")
  return out

/-- `s` with the `<` of each raw HTML tag escaped (`\\<`), so that the tag is read as text. -/
meta def escapeRawTags (s : String) : String := Id.run do
  let mut out := ""
  let mut fenced := false
  let mut first := true
  for l in s.splitOn "\n" do
    if !first then out := out.push '\n'
    first := false
    if l.trimAscii.toString.startsWith "```" then fenced := !fenced; out := out ++ l; continue
    if fenced then out := out ++ l; continue
    let cs := l.toList.toArray
    let mut code := false
    for i in [0:cs.size] do
      let c := cs[i]!
      if c == '`' then code := !code
      let next := cs[i+1]?.getD ' '
      if !code && c == '<' && (next.isAlpha || next == '/' || next == '!') then out := out.push '\\'
      out := out.push c
  return out

/-- The raw HTML tags in the docstrings that the block of `n` shows. These are the docstrings of
`n`, of its fields and of its constructors. -/
meta def rawTagsOf (n : Lean.Name) : DocElabM (Array String) := do
  let env ← Lean.getEnv
  let mut names := #[n]
  if Lean.isStructure env n then
    names := names ++ (Lean.getStructureFields env n).filterMap (Lean.getProjFnForField? env n)
  else if let some (.inductInfo ii) := env.find? n then
    names := names ++ ii.ctors.toArray
  let mut out := #[]
  for m in names do
    if let some d ← Lean.findDocString? env m then out := out ++ rawTags d
  return out

/-- A warning callout with one paragraph of text. -/
meta def warningBlock (text : String) : DocElabM Lean.Term :=
  ``(Block.other (Block.callout "warning") #[Block.para #[Inline.text $(quote text)]])

/-- The arguments of `apiDecl`. They are the declaration, and `pending` for a module whose
directory can still have declarations without docstrings (`manual/api-allow.txt`). -/
structure ApiDeclArgs where
  name : Lean.Ident × Lean.Name
  pending : Bool

meta instance : FromArgs ApiDeclArgs DocElabM where
  fromArgs := ApiDeclArgs.mk <$> .positional `name .documentableName <*> .flag `pending false

/-- One declaration of the API reference (see the module docstring). -/
@[block_command]
meta def apiDecl : BlockCommandOf ApiDeclArgs
  | ⟨(x, name), pending⟩ => do
    let src ← match ← declSource? name with
      | some (p, l) => ``(Block.other (Block.apiSource $(quote p) $(quote l)) #[])
      | none => ``(Block.concat #[])
    let tags ← rawTagsOf name
    unless tags.isEmpty do
      let what := ", ".intercalate tags.toList
      unless pending do
        throwErrorAt x "the docstring of {name} contains raw HTML ({what}), which Markdown \
          renderers drop: write it in backticks"
      let note ← warningBlock s!"The docstring of {name} contains raw HTML ({what}), which \
        Markdown renderers drop; it is left out until the text is written in backticks."
      return ← ``(Block.concat #[$src, $note])
    let missing ← undocumentedParts name
    if missing.isEmpty || !pending then
      let doc ← Verso.Genre.Manual.docstring { name := (x, name), allowMissing := false }
      return ← ``(Block.concat #[$src, $doc])
    -- pending: the block with missing docstrings allowed and its warnings dropped; the callout is
    -- the visible record
    let saved := (← getThe Lean.Core.State).messages
    let doc ← Verso.Genre.Manual.docstring { name := (x, name), allowMissing := true }
    modifyThe Lean.Core.State fun s => { s with messages := saved }
    let names := ", ".intercalate (missing.toList.map fun m => s!"{m}")
    let note ← warningBlock s!"Not documented yet: {names}. This module is on the API \
      reference's allow-list (manual/api-allow.txt) until its style pass ends."
    ``(Block.concat #[$src, $doc, $note])

/-- The arguments of `apiModule`: the module, and `pending` as for `apiDecl`. -/
structure ApiModuleArgs where
  name : Lean.Ident
  pending : Bool

meta instance : FromArgs ApiModuleArgs DocElabM where
  fromArgs := ApiModuleArgs.mk <$> .positional `name .ident "the module's name" <*>
    .flag `pending false

/-- True if a module doc comment is only a heading (`/-! ## Requests -/`). Such a comment is a
section title of the source file. Without the code under it, it gives no information on the page
of the module. -/
meta def headingOnly (doc : String) : Bool :=
  match (doc.splitOn "\n").filter (fun l => !l.trimAscii.toString.isEmpty) with
  | [l] => l.trimAscii.toString.startsWith "#"
  | _ => false

/-- The start of a module page. It has these parts, in this order:

* the file of the module as a source location
* the module docstring, as `moduleDoc` renders it
* the later module doc comments that say more than a section title (the build leaves out the
  `headingOnly` comments).

If the module docstring is missing, the build fails, unless the module is `pending`. -/
@[block_command]
meta def apiModule : BlockCommandOf ApiModuleArgs
  | ⟨name, pending⟩ => do
    let mod := name.getId
    let src ← ``(Block.other (Block.apiSource $(quote (modulePath mod)) 1) #[])
    match Lean.getModuleDoc? (← Lean.getEnv) mod with
    | some docs =>
      let mut out : Array Lean.Term := #[src]
      for d in docs.toList.zipIdx.filterMap fun (d, i) =>
          if i > 0 && headingOnly d.doc then none else some d do
        let some ast := MD4Lean.parse (escapeRawTags d.doc)
          | throwErrorAt name "Failed to parse the module docstring of {mod} as Markdown"
        out := out ++ (← ast.blocks.mapM (blockFromMarkdownWithLean []))
      ``(Block.concat #[$out,*])
    | none =>
      unless pending do
        throwErrorAt name
          "No module docstring for {mod}: is the module imported, and does it have one?"
      let note ← warningBlock s!"Not documented yet: the module docstring of {mod}."
      ``(Block.concat #[$src, $note])

/-- Markdown that the generator writes into the page. The Markdown is the module docstring of an
executable root, which the generator takes from its source. The block renders it as `moduleDoc`
renders a docstring. -/
@[code_block]
meta def apiMarkdown : CodeBlockExpanderOf Unit
  | (), str => do
    let some ast := MD4Lean.parse (escapeRawTags str.getVersoCodeBlock)
      | throwErrorAt str "Failed to parse the block as Markdown"
    ``(Block.concat #[$(← ast.blocks.mapM (blockFromMarkdownWithLean [])),*])

/-- The arguments of `apiSource`: a repository path and a line. -/
structure ApiSourceArgs where
  path : String
  line : Nat

meta instance : FromArgs ApiSourceArgs DocElabM where
  fromArgs := ApiSourceArgs.mk <$> .positional `path .string <*> .positional `line .nat

/-- A source location written in the page: `{apiSource "Main.lean" 12}`. -/
@[block_command]
meta def apiSource : BlockCommandOf ApiSourceArgs
  | ⟨path, line⟩ => ``(Block.other (Block.apiSource $(quote path) $(quote line)) #[])

end IdeilManual
