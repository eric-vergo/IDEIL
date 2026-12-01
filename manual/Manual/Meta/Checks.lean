/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
module
public import VersoManual
public import SubVerso.Module.Decl

/-!
# What the manual's checked roles and excerpts compute

This module is the pure part of `Manual.Meta.Roles` and `Manual.Meta.Excerpt`. It is separate from
the role expanders, so that the expanders (at elaboration time, through a `meta import`) and the
pages (in `#guard` checks) can both use it. It has these parts:

* The registries that the roles check against. The module reads them from the text of
  `docs/FEATURES.md` (the `IDEIL_*` variables) and `docs/PURITY.md` (the C functions of the
  ledger). It also finds where a C function is defined in its file.
* `Inline.srcLink`, a name linked into the source that IDEiL includes.
* The transformations that the excerpt applies to the highlighted code of SubVerso: the signature,
  the elision of fields, the removal of the docstring, and the check that a command is what the
  source file holds (`commandMatches`).
-/

open Verso Genre Manual Doc
open Lean (Json Name)
open SubVerso.Highlighting
open Verso.Code.External (CodeConfig)

public section

namespace IdeilManual

/-- The file extensions a link into IDEiL's source may open (`Ideil.Project.OwnSource.extensions`;
the chapter "The Manual" checks that the two lists agree). -/
def sourceExtensions : List String := [".lean", ".c", ".m", ".h"]

/-- Whether IDEiL's web tabs can open `path` as a source file: a tracked file whose extension is
in `sourceExtensions`. -/
def opensAsSource (path : String) : Bool :=
  sourceExtensions.any (path.endsWith ·)

/-- The HTML of a name linked to a location in IDEiL's source (`ideil:source/<path>:<line>:1`)
inside IDEiL, and the same name as text in an ordinary browser, as the API reference's source
locations do (`Manual.ApiMeta`): the stylesheet shows one of the two. -/
def srcLinkHtml (path : String) (line : Nat) (label : Verso.Output.Html) : Verso.Output.Html :=
  open Verso.Output.Html in
  let href := s!"ideil:source/{path}:{line}:1"
  html%{<a class="ideil-src-app" href={href}
      title="Open the source in IDEiL (read-only)">{label}</a><span
      class="ideil-src-text" data-path={path} data-line={toString line}>{label}</span>}

inline_extension Inline.srcLink (path : String) (line : Nat) where
  data := Json.arr #[Json.str path, Lean.toJson line]
  traverse _ _ _ := pure none
  toTeX := some fun go _ _ content => content.mapM go
  toHtml := some fun go _ data content => do
    let label := Verso.Output.Html.seq (← content.mapM go)
    match data with
    | .arr #[.str p, l] =>
      let line := ((Lean.fromJson? l : Except String Nat).toOption).getD 1
      pure (srcLinkHtml p line label)
    | _ => pure label

/-- The cells of a Markdown table row (`| a | b |` → `["a", "b"]`), trimmed; `none` for a line
that is not a row. -/
def tableCells (line : String) : Option (List String) :=
  let t := line.trimAscii.toString
  if t.startsWith "|" && t.endsWith "|" && t.length ≥ 2 then
    some (((t.drop 1).dropEnd 1).toString.splitOn "|" |>.map (·.trimAscii.toString))
  else none

/-- The text of a cell without its surrounding backticks (`` `IDEIL_HOME` `` → `IDEIL_HOME`). -/
def unquoteCell (c : String) : String :=
  if c.length ≥ 2 && c.startsWith "`" && c.endsWith "`" then ((c.drop 1).dropEnd 1).toString
  else c

/-- The lines of the Markdown section that starts with the heading line `heading`, up to the next
heading of the same or a higher level (`## …` or `# …`). -/
def sectionLines (text heading : String) : List String :=
  let lines := text.splitOn "\n"
  let after := (lines.dropWhile (· != heading)).drop 1
  after.takeWhile fun l => !(l.startsWith "## " || l.startsWith "# ")

/-- The variables of the registry in the text of `docs/FEATURES.md`: the first cell of each row of
kind `env` in the section "Settings and environment". -/
def envRegistry (features : String) : Array String := Id.run do
  let mut out := #[]
  for l in sectionLines features "## Settings and environment" do
    if let some (name :: kind :: _) := tableCells l then
      if kind == "env" then out := out.push (unquoteCell name)
  return out

/-- The C functions of the purity ledger in the text of `docs/PURITY.md`: each row's file (its
first cell) with the functions of its last cell. -/
def ledgerFunctions (purity : String) : Array (String × String) := Id.run do
  let mut out := #[]
  let mut inLedger := false
  for l in purity.splitOn "\n" do
    if l.startsWith "<!-- ledger:begin" then inLedger := true; continue
    if l.startsWith "<!-- ledger:end" then inLedger := false; continue
    unless inLedger do continue
    if let some cells := tableCells l then
      let path := unquoteCell (cells.headD "")
      if path.isEmpty || path == "Path" || path.startsWith "---" then continue
      for f in ((cells.getLastD "").splitOn ",").map (·.trimAscii.toString) do
        unless f.isEmpty do out := out.push (path, f)
  return out

/-- Whether `path` is a C or Objective-C file (source or header), whose functions `{cfun}` names. -/
def cSource (path : String) : Bool :=
  [".c", ".m", ".h"].any (path.endsWith ·)

/-- Whether `c` may be part of a C identifier. -/
def cIdentChar (c : Char) : Bool := c.isAlphanum || c == '_'

/-- Whether `name` occurs in `line` as a whole word followed (after white space) by `(`. -/
def callsLike (line name : String) : Bool := Id.run do
  let cs := line.toList.toArray
  let ns := name.toList.toArray
  if ns.isEmpty then return false
  for i in [0:cs.size] do
    if i + ns.size ≤ cs.size && (cs.extract i (i + ns.size)) == ns then
      let before := if i == 0 then ' ' else cs[i - 1]!
      let after := (cs.extract (i + ns.size) cs.size).toList.dropWhile (· == ' ')
      if !cIdentChar before && after.head? == some '(' then return true
  return false

/-- The line (from 1) of the definition of C function `name` in `source`: the first line that
starts in column 0 with neither `#`, a comment nor white space, names `name` as a whole word
followed by `(`, and does not end in `;` (a prototype). -/
def cDefinitionLine (source name : String) : Option Nat := Id.run do
  let mut n := 0
  for l in source.splitOn "\n" do
    n := n + 1
    let t := l.trimAsciiEnd.toString
    if t.isEmpty || t.endsWith ";" then continue
    let c := t.front
    if c == '#' || c == '/' || c == '*' || c == ' ' || c == '\t' then continue
    if callsLike t name then return some n
  return none

/-- The repository path of module `mod`'s source file: `Ideil.Core.Buffer` →
`Ideil/Core/Buffer.lean`. -/
def moduleSourcePath (mod : Name) : String :=
  "/".intercalate (mod.components.map (·.toString)) ++ ".lean"

/-- The directory the docs build keeps the highlighted modules in, under the repository root. -/
def highlightedDir (root : System.FilePath) : System.FilePath :=
  root / "manual" / ".lake" / "build" / "highlighted"

/-- The directory in which a page leaves the name of a module it needs and whose highlighted JSON
does not exist yet (one empty file per module), for the docs build to build. -/
def wantedDir (root : System.FilePath) : System.FilePath :=
  root / "manual" / ".lake" / "build" / "highlighted-wanted"

/-- The highlighted JSON of module `mod` (where SubVerso's facet writes it). -/
def highlightedFile (root : System.FilePath) (mod : Name) : System.FilePath :=
  (mod.components.foldl (fun p c => p / c.toString) (highlightedDir root)).addExtension "json"

/-- Whether module `mod` is IDEiL's own (`Ideil…`, `IdeilGui…`, or one of the roots). -/
def ideilModule (mod : Name) : Bool :=
  [`Ideil, `IdeilGui].contains mod.getRoot

/-- The text of `source` between two positions (lines from 1, columns in characters from 0; the
end exclusive), as a declaration's range gives them. -/
def sourceRange (source : String) (s e : Lean.Position) : String :=
  let lines := ((source.splitOn "\n").drop (s.line - 1)).take (e.line + 1 - s.line)
  let lines := match lines.reverse with
    | last :: rest => (String.ofList (last.toList.take e.column) :: rest).reverse
    | [] => []
  String.ofList (("\n".intercalate lines).toList.drop s.column)

/-- Whether `t` is what a command carries before its declaration: blank lines and line comments
(`--`) only. -/
def onlyLeadingTrivia (t : String) : Bool :=
  (t.splitOn "\n").all fun l => let l := l.trimAscii; l.isEmpty || l.startsWith "--"

/-- Whether highlighted code with text `code` is the command whose text `source` holds between
`s` and `e` (the declaration's range as the environment knows it now): the code, without white
space at its end, ends with exactly that text, and what comes before it is blank lines and line
comments only (`onlyLeadingTrivia`). A command older than the file differs somewhere in that
text, also when the declaration only grew at its end. -/
def commandMatches (code source : String) (s e : Lean.Position) : Bool :=
  let want := sourceRange source s e
  let code := code.trimAsciiEnd.toString
  !want.trimAscii.isEmpty && code.endsWith want &&
    onlyLeadingTrivia (code.dropEnd want.length).toString

/-- The leaves of highlighted code in order (tokens, text, points), without the message and
proof-state wrappers around them. -/
partial def leaves : Highlighted → Array Highlighted
  | .seq xs => xs.foldl (fun acc x => acc ++ leaves x) #[]
  | .span _ x | .tactics _ _ _ x => leaves x
  | h => #[h]

/-- The text of a token leaf, or `none` for any other leaf. -/
def tokenText? : Highlighted → Option String
  | .token ⟨_, t⟩ => some t
  | _ => none

/-- Whether a leaf is a doc comment (`/-- … -/`). -/
def isDocComment : Highlighted → Bool
  | .token ⟨.docComment, _⟩ => true
  | _ => false

/-- Whether a leaf is text of white space only. -/
def isBlank : Highlighted → Bool
  | .text s | .unparsed s => s.trimAscii.isEmpty
  | _ => false

/-- The tokens that open a bracket, and those that close one. -/
def opens : List String := ["(", "[", "{", "⦃", "⟨", "@[", "#[", "%["]

/-- The tokens that close a bracket. -/
def closes : List String := [")", "]", "}", "⦄", "⟩"]

/-- The bracket depth after `t`, from `d`. -/
def depthAfter (d : Nat) (t : String) : Nat :=
  if opens.contains t then d + 1 else if closes.contains t then d - 1 else d

/-- Leaves with trailing white space removed. -/
def trimEnd (ls : Array Highlighted) : Array Highlighted := Id.run do
  let mut ls := ls
  repeat
    match ls.back? with
    | some (.text s) =>
      let t := s.trimAsciiEnd.toString
      ls := ls.pop
      unless t.isEmpty do ls := ls.push (.text t); break
    | _ => break
  return ls

/-- Lines of highlighted code (as `Highlighted.lines` splits them, each with its messages and
proof states) joined, without the blank lines at the start and the end and the line break of the
last line. -/
def trimLines (lines : Array Highlighted) : Highlighted := Id.run do
  let mut ls := lines
  while ls[0]?.any (·.toString.trimAscii.isEmpty) do ls := ls.extract 1 ls.size
  while ls.back?.any (·.toString.trimAscii.isEmpty) do ls := ls.pop
  match ls.back? with
  | some l =>
    let s := l.toString
    let k := s.length - s.trimAsciiEnd.toString.length
    return .seq (ls.pop.push (l.dropTextRight k))
  | none => return .empty

/-- Leaves with a leading doc comment, attribute block (`@[…]`) and white space removed. -/
def dropPreamble (ls : Array Highlighted) : Array Highlighted := Id.run do
  let mut i := 0
  repeat
    match ls[i]? with
    | some l =>
      if isBlank l || isDocComment l then i := i + 1
      else if tokenText? l == some "@[" then
        let mut d := 0
        repeat
          match ls[i]? with
          | some x =>
            i := i + 1
            if let some t := tokenText? x then
              d := depthAfter d t
              if d == 0 then break
          | none => break
      else break
    | none => break
  return ls.extract i ls.size

/-- The tokens at bracket depth 0 that end a declaration's signature. -/
def signatureEnds : List String := [":=", "where", "|", "deriving"]

/-- The signature of a declaration's command: its leaves without docstring and attributes, up to
the first `:=`, `where`, `|` or `deriving` outside brackets. -/
def signatureOf (hl : Highlighted) : Highlighted := Id.run do
  let mut out := #[]
  let mut d := 0
  for l in dropPreamble (leaves hl) do
    if let some t := tokenText? l then
      if d == 0 && signatureEnds.contains t then break
      d := depthAfter d t
    out := out.push l
  return .seq (trimEnd out)

/-- Highlighted code on one line: every line break and the indentation after it become one space
(for a signature inside a sentence). -/
def oneLine (hl : Highlighted) : Highlighted :=
  .seq <| (leaves hl).map fun
    | .text s => .text <| match s.splitOn "\n" with
      | first :: rest => " ".intercalate (first :: rest.map (·.trimAsciiStart.toString))
      | [] => s
    | l => l

/-- What the fields elision knows of one line of a declaration: its indentation, whether it is
blank, whether it starts with a doc comment, and the names it declares (the identifiers before the
first other token, after a leading `|` or `(`). -/
structure LineInfo where
  /-- The number of spaces before the first character. -/
  indent : Nat
  /-- Whether the line has nothing but white space. -/
  blank : Bool
  /-- Whether the line starts with a doc comment. -/
  doc : Bool
  /-- The names the line declares, if it starts a field or a constructor. -/
  names : Array String
  /-- Whether the line has `where` outside brackets (the end of a structure's header). -/
  hasWhere : Bool
  /-- Whether the first token is `|` (a constructor of an inductive type). -/
  bar : Bool
deriving Inhabited

/-- Whether `s` looks like an identifier (a field's or constructor's name). -/
def identLike (s : String) : Bool :=
  match s.toList with
  | c :: cs => (c.isAlpha || c == '_' || c.toNat > 127) &&
      cs.all (fun c => c.isAlphanum || c == '_' || c == '\'' || c == '!' || c == '?' ||
        c.toNat > 127)
  | [] => false

/-- The `LineInfo` of one line of highlighted code. -/
def lineInfo (line : Highlighted) : LineInfo := Id.run do
  let ls := leaves line
  let text := line.toString
  let indent := (text.toList.takeWhile (· == ' ')).length
  let toks := ls.filterMap tokenText?
  let doc := (ls.find? (!isBlank ·)).any isDocComment
  let bar := toks[0]? == some "|"
  let mut names := #[]
  for t in toks.toList.dropWhile (fun t => t == "|" || t == "(") do
    if identLike t && !["where", "deriving", "extends"].contains t then names := names.push t
    else break
  let mut d := 0
  let mut hasWhere := false
  for t in toks do
    if d == 0 && t == "where" then hasWhere := true
    d := depthAfter d t
  return { indent, blank := text.trimAscii.isEmpty, doc, names, hasWhere, bar }

/-- A structure's or inductive type's command with only the fields or constructors in `keep`:
the header (up to the line with `where`, or the lines before the first `|`), each kept item with
its doc comment and continuation lines, a `…` line for each run of omitted items, and the lines
after the items (`deriving …`). An error names what `keep` asks for and the command lacks. -/
def keepFields (hl : Highlighted) (keep : Array String) : Except String Highlighted := do
  let lines := hl.lines
  let infos := lines.map lineInfo
  let headerEnd ← match infos.findIdx? (·.hasWhere) with
    | some i => pure (i + 1)
    | none => match infos.findIdx? (·.bar) with
      | some i => pure i
      | none => throw "not a structure or an inductive type (no `where` and no `|` line)"
  let body := (infos.extract headerEnd infos.size).toList
  let some first := body.find? (!·.blank) | throw "the declaration has no fields"
  let ind := first.indent
  -- group the body lines into items: a doc comment and the field it documents, with the
  -- deeper-indented and blank lines that follow; a line indented less than the items ends them
  let mut groups : Array (Array Nat × Array String) := #[]
  let mut cur : Array Nat := #[]
  let mut curNames : Array String := #[]
  let mut docOpen := false
  let mut trailer := lines.size
  for i in [headerEnd:lines.size] do
    let li := infos[i]!
    if !li.blank && li.indent < ind then
      trailer := i
      break
    if !li.blank && li.indent == ind then
      if li.doc then
        unless cur.isEmpty do groups := groups.push (cur, curNames)
        cur := #[i]; curNames := #[]; docOpen := true
      else if docOpen then
        cur := cur.push i; curNames := li.names; docOpen := false
      else
        unless cur.isEmpty do groups := groups.push (cur, curNames)
        cur := #[i]; curNames := li.names
    else unless cur.isEmpty do
      cur := cur.push i
  unless cur.isEmpty do groups := groups.push (cur, curNames)
  let all := groups.foldl (fun acc g => acc ++ g.2) #[]
  let missing := keep.filter (!all.contains ·)
  unless missing.isEmpty do
    throw s!"no field or constructor {", ".intercalate missing.toList} (it has \
      {", ".intercalate all.toList})"
  let ellipsis : Highlighted := .text (String.ofList (List.replicate ind ' ') ++ "…\n")
  let mut out : Array Highlighted := lines.extract 0 headerEnd
  let mut omitted := false
  for (idxs, names) in groups do
    if names.any keep.contains then
      out := out ++ idxs.map (lines[·]!)
      omitted := false
    else if !omitted then
      out := out.push ellipsis
      omitted := true
  out := out ++ lines.extract trailer lines.size
  return trimLines out

/-- The leading doc comment of a command left out (its first line that is not blank, when it holds
nothing else). -/
def withoutDocstring (hl : Highlighted) : Highlighted :=
  let lines := hl.lines
  let lines := lines.extract (lines.findIdx (!·.toString.trimAscii.isEmpty)) lines.size
  match lines[0]? with
  | some l =>
    let ls := (leaves l).filter (!isBlank ·)
    if ls.size == 1 && ls.all isDocComment then .seq (lines.extract 1 lines.size) else .seq lines
  | none => hl

/-- The configuration excerpts are shown with: proof states in hovers; names are not link targets
(the API reference holds those). -/
def excerptConfig : CodeConfig := { showProofStates := true, defSite := some false }

end IdeilManual
