/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.CodeSiteStatements
import Ideil.Project.Tree
import LeAnTeX.Parse.Tables

/-!
# A project's own TeX macros, for the editor's formulas

A blueprint defines TeX macros its formulas use: a Verso blueprint in `tex_prelude` commands of
its Lean sources (`tex_prelude r#"\newcommand{\Q}{\mathbb{Q}}"#`), a leanblueprint folder in its
TeX files (`\newcommand`, `\DeclareMathOperator`, `\def` in `blueprint/src/macros/common.tex`
and the files `\input` from there). The generated sites put these definitions before every
formula; the editor hands the same definitions to LeAnTeX (`LeAnTeX.Settings.macros`, through
`Ideil.UI.TexMath.layout`), so that a formula using them draws in the editor, the Markdown
preview, hovers and the infoview as it does on the site.

* `preludeChunks`: the `tex_prelude` string literals of a Lean source.
* `defOf?`, `meaningsOf`, `macrosFor`, `macrosOf`: the definitions of TeX texts
  (`CodeSiteTex.prelude`, the site's own reading), read in order as TeX reads them (`\let` copies
  the meaning a name has at that point), as names and bodies for LeAnTeX, within the limits below;
  a macro takes the arguments it declares, also those its body does not use (`bodyFor`).
* `load`: the project's definitions, read by a background job (`AppJob.readTexMacros`).

Everything read here is the project's text and therefore untrusted. Only files inside the
project are read (`Tree.walkWith` lists nothing outside the root; the TeX files are those the
generated site reads, `CodeSiteStatements.texFilesRead`, only inside the blueprint folder), each
through the bounded reader (`Rt.IO.readFile` with a cap: a FIFO, a device or a link loop never
stalls the job), with caps on the files, their sizes, the text scanned, the number of
definitions and the length of each. A definition's expansion is bounded where it is used:
LeAnTeX counts a formula's expansions as KaTeX does and stops its macros at
`Ideil.UI.TexMath.maxTokens` tokens, rejecting the formula. Nothing is run; the
reducer asks only for a folder that is not in restricted mode, and the job reads nothing in one
(`Ideil.Project.Trust.forWorkspace`).
-/

namespace Ideil.Project.TexMacros

open Ideil.Project.CodeSiteTex (chAt hasAt skipWs)

/-- At most this many definitions are kept (`CodeSiteTex.maxMacros`, the site's limit). -/
def maxMacros : Nat := CodeSiteTex.maxMacros

/-- A macro name longer than this many characters (the backslash included) is left out. -/
def maxName : Nat := 64

/-- A definition whose body is longer than this many characters is left out. -/
def maxBody : Nat := 4096

/-- At most this many Lean files of a Verso blueprint are looked at for `tex_prelude`. -/
def maxLeanFiles : Nat := 4000

/-- A Lean file larger than this is not read for `tex_prelude`. -/
def maxLeanFileBytes : Nat := 1024 * 1024

/-- At most this many bytes of Lean files are read in all. -/
def maxLeanBytes : Nat := 32 * 1024 * 1024

/-- At most this many bytes of macro text (`tex_prelude` literals and TeX files) are scanned for
definitions; the files past it are left out. -/
def maxScanBytes : Nat := 4 * 1024 * 1024

/-- At most this many `tex_prelude` literals of one file are read. -/
def maxChunks : Nat := 256

/-! ### Reading the texts -/

/-- The index after a raw string literal `r#…#"…"#…#` whose `r` is at `i`, and its text; `none`
when there is none at `i`. -/
def rawStringAt (cs : Array Char) (i : Nat) : Option (Nat × String) := Id.run do
  if chAt cs i != 'r' then return none
  let mut j := i + 1
  let mut hashes := 0
  while h : j < cs.size do
    if cs[j] == '#' then hashes := hashes + 1; j := j + 1 else break
  if chAt cs j != '"' then return none
  let start := j + 1
  let close := "\"" ++ String.ofList (List.replicate hashes '#')
  -- a raw string escapes nothing: the first `"` followed by as many `#` ends it
  let mut k := start
  while k < cs.size do
    if hasAt cs k close then return some (k + close.length, CodeSiteTex.slice cs start k)
    k := k + 1
  return none

/-- The `tex_prelude` string literals of Lean source `src`, in order, at most `maxChunks`: the
command at the start of a line (after spaces), followed by an ordinary string literal (its escapes
decoded) or a raw one (`r#"…"#`). A text without `tex_prelude` is not scanned. -/
def preludeChunks (src : String) : Array String := Id.run do
  if !src.contains "tex_prelude" then return #[]
  let cs := src.toList.toArray
  let mut out := #[]
  let mut i := 0
  let mut lineStart := true
  while h : i < cs.size do
    if out.size ≥ maxChunks then break
    let c := cs[i]
    if c == '\n' then lineStart := true; i := i + 1; continue
    if c == ' ' && lineStart then i := i + 1; continue
    if lineStart && hasAt cs i "tex_prelude" && (chAt cs (i + 11)).isWhitespace then
      let j := skipWs cs (i + 11)
      if chAt cs j == '"' then
        let (k, s) := CodeSiteStatements.readString cs j
        out := out.push s
        i := max k (i + 1)
        lineStart := false
        continue
      match rawStringAt cs j with
      | some (k, s) =>
        out := out.push s
        i := max k (i + 1)
        lineStart := false
        continue
      | none => pure ()
    lineStart := false
    i := i + 1
  return out

/-! ### The definitions -/

/-- A macro name LeAnTeX can be given: a backslash and a run of TeX letters, or a backslash and one
other character, at most `maxName` characters. -/
def nameOk (n : String) : Bool :=
  let cs := n.toList
  match cs with
  | '\\' :: [c] => c != ' '
  | '\\' :: rest => !rest.isEmpty && rest.all CodeSiteTex.isLetter && n.length ≤ maxName
  | _ => false

/-- One definition of `CodeSiteTex.prelude`, as read: `\def\X#1…#n{body}` (the name, the body
and the number `n` of arguments it declares) or `\let\A\B` (the two names). -/
inductive Def where
  /-- `\def\X#1…#n{body}`: `\X` takes `args` arguments and expands to `body`. -/
  | define (name body : String) (args : Nat)
  /-- `\let\A\B`: `\A` takes the meaning `\B` has at this point. -/
  | alias (name target : String)
  deriving BEq, Repr, Inhabited

/-- One definition of `CodeSiteTex.prelude` (`\def\X#1…#n{body}` or `\let\A\B`); `none` for
anything else, a name that is not `nameOk` and a body longer than `maxBody`. -/
def defOf? (d : String) : Option Def := Id.run do
  if d.length > maxBody + maxName + 32 then return none
  let cs := d.toList.toArray
  if hasAt cs 0 "\\let\\" then
    let (a, j) := CodeSiteTex.cmdAt cs 4
    let (b, k) := CodeSiteTex.cmdAt cs j
    if chAt cs j != '\\' || k != cs.size then return none
    let n := "\\" ++ a
    return if nameOk n && nameOk ("\\" ++ b) then some (.alias n ("\\" ++ b)) else none
  if !hasAt cs 0 "\\def\\" then return none
  let (a, j) := CodeSiteTex.cmdAt cs 4
  let n := "\\" ++ a
  -- `#1#2…`, then the body's braces, which end the definition
  let mut k := j
  while k + 1 < cs.size && chAt cs k == '#' && (chAt cs (k + 1)).isDigit do k := k + 2
  if chAt cs k != '{' || chAt cs (cs.size - 1) != '}' || k + 1 > cs.size - 1 then return none
  let body := CodeSiteTex.slice cs (k + 1) (cs.size - 1)
  return if nameOk n && body.length ≤ maxBody then some (.define n body ((k - j) / 2)) else none

/-- The number of arguments LeAnTeX gives a macro whose body is `body`
(`LeAnTeX.Settings.macros`; its `countParams`, KaTeX's rule): the largest `n` such that `#1`…`#n`
all occur in `body` once every `##` is removed. -/
def usedArgs (body : String) : Nat := Id.run do
  if !body.contains '#' then return 0
  let stripped := body.replace "##" ""
  let mut n := 0
  while n < 9 && (stripped.splitOn s!"#{n + 1}").length > 1 do
    n := n + 1
  return n

/-- The body LeAnTeX is given for a macro of `args` declared arguments whose body is `body`:
`body` itself when LeAnTeX's count of its arguments (`usedArgs`) is the declared one, else `body`
wrapped so that the count is the declared one and the arguments it does not use are read and
dropped, as TeX does: `\@firstoftwo{body}{#k…#args}` (LeAnTeX's built-in). -/
def bodyFor (body : String) (args : Nat) : String :=
  let used := usedArgs body
  if args ≤ used || args > 9 then body
  else
    let rest := String.join ((List.range (args - used)).map fun a => s!"#{used + a + 1}")
    s!"\\@firstoftwo\{{body}}\{{rest}}"

/-- What a name means after the definitions read so far: a body of the project's (as LeAnTeX is
given it, `bodyFor`) or LeAnTeX's built-in meaning of a name (`\let` to a name the project has not
defined: a reference to the built-in, never its text). -/
inductive Meaning where
  /-- The project's body. -/
  | text (body : String)
  /-- LeAnTeX's own meaning of `name` (a built-in command, symbol or macro, or none). -/
  | builtin (name : String)
  deriving BEq, Repr, Inhabited

/-- The meanings of the definitions `ds`, read in order as TeX reads them: a `\def` gives its name
its body; a `\let\A\B` gives `\A` the meaning `\B` has at that point (a copy of the project's body
when the project defined `\B` before, else a reference to the built-in `\B`; a later definition
of `\B` does not change `\A`). Names in order of first definition, at most `maxMacros`. -/
def meaningsOf (ds : Array Def) : Array (String × Meaning) := Id.run do
  let mut out : Array (String × Meaning) := #[]
  let mut at_ : Std.HashMap String Nat := {}
  for d in ds do
    let (n, m) := match d with
      | .define n b k => (n, Meaning.text (bodyFor b k))
      | .alias n t =>
        (n, match at_[t]? with
          | some i => out[i]!.2
          | none => .builtin t)
    match at_[n]? with
    | some i => out := out.set! i (n, m)
    | none =>
      if out.size ≥ maxMacros then continue
      at_ := at_.insert n out.size
      out := out.push (n, m)
  return out

/-- The user macros LeAnTeX is given for the meanings `ms` (`meaningsOf`):

* a body that is the name itself (`\def\X{\X}`, or the identity a `\let` pair leaves) is dropped,
  so the name keeps LeAnTeX's own meaning;
* a reference to the built-in of the same name is dropped likewise (the template's
  `\let\oldmathbb\mathbb` ... `\let\mathbb\oldmathbb` gives `\mathbb` its own meaning back);
* a reference to a built-in string macro is its body (a copy of the meaning, as `\let` copies a
  macro);
* a reference to any other built-in `\B` is the body `\B`, when the project leaves `\B` its
  built-in meaning; when the project redefines `\B`, LeAnTeX's macros cannot name the built-in, and
  the alias is left out (a formula using it is rejected rather than drawn with the project's
  `\B`). -/
def macrosFor (ms : Array (String × Meaning)) : Array (String × String) := Id.run do
  let own (n : String) (m : Meaning) : Bool := match m with
    | .text b => b.trimAscii.toString == n
    | .builtin t => t == n
  let defined : Std.HashSet String :=
    ms.foldl (init := {}) fun acc (n, m) => if own n m then acc else acc.insert n
  let mut out : Array (String × String) := #[]
  for (n, m) in ms do
    if own n m then continue
    match m with
    | .text b => out := out.push (n, b)
    | .builtin t =>
      match LeAnTeX.Tables.builtinStringMacros[t]? with
      | some b => out := out.push (n, b)
      | none => if !defined.contains t then out := out.push (n, t)
  return out

/-- The definitions of TeX texts `texts` (each read as the site reads it, `CodeSiteTex.prelude`)
as LeAnTeX's user macros (`meaningsOf`, then `macrosFor`), in order of first definition; a later
definition of a name replaces the earlier one, as it does on the site. At most `maxMacros` names. -/
def macrosOf (texts : Array String) : Array (String × String) :=
  macrosFor (meaningsOf (texts.foldl (init := #[]) fun acc t =>
    (CodeSiteTex.prelude t).foldl (init := acc) fun acc d =>
      match defOf? d with
      | some x => acc.push x
      | none => acc))

/-! ### The project's files -/

/-- What `load` found. -/
structure Found where
  /-- The definitions (`macrosOf`). -/
  macros : Array (String × String) := #[]
  /-- The stamp of the files looked at (`stampOf`). -/
  stamp : UInt64 := 0
  /-- How many files gave text. -/
  files : Nat := 0
  deriving Inhabited

/-- The Lean files of the Verso blueprint at `root` (none when `root` holds none,
`versoMarker?`): every `.lean` file under it but in `.lake`, `_out`, `build` and hidden folders, at
most `maxLeanFiles`, by `Tree.walkWith` (nothing outside the root, links inside it followed). -/
def leanSources (root : System.FilePath) : IO (Array System.FilePath) := do
  if (← versoMarker? root).isNone then return #[]
  let (fs, _) ← Tree.walkWith root
    { skipName := fun n => n == ".lake" || n == "_out" || n == "build" || n.startsWith "."
      keepFile := (·.endsWith ".lean"), cap := maxLeanFiles }
  return fs.map fun (f : String) => root / System.FilePath.mk f

/-- A hash of the paths, sizes and modification times of `files` (a missing file counts as
size 0); two looks at unchanged files give the same stamp, never 0. -/
def stampOf (files : Array System.FilePath) : IO UInt64 := do
  let mut h : UInt64 := 7
  for f in files do
    let st ← try some <$> Ideil.Rt.IO.stat f catch _ => pure none
    let (sz, s, ns) := match st with
      | some st => (st.size, st.mtimeSec, st.mtimeNsec)
      | none => (0, 0, 0)
    h := mixHash h (mixHash (hash f.toString) (mixHash (hash sz) (mixHash (hash s) (hash ns))))
  return if h == 0 then 1 else h

/-- The text of `p` when it is a regular file of at most `limit` bytes of UTF-8. -/
def readSmall? (p : System.FilePath) (limit : Nat) : IO (Option String) := do
  try return some (← Ideil.Rt.IO.readFile p limit) catch _ => return none

/-- The TeX macro definitions of the project at `root`: the `tex_prelude` literals of its Verso
blueprint's Lean files (`leanSources`, each of at most `maxLeanFileBytes`, `maxLeanBytes` in all),
then the TeX files of its leanblueprint folder as the generated site reads them
(`CodeSiteStatements.texFilesRead`), at most `maxScanBytes` of text in all. `none` when the
stamp of the files (`stampOf`) is `known`: nothing changed since the last look. -/
def load (root : System.FilePath) (known : UInt64 := 0) : IO (Option Found) := do
  let lean ← leanSources root
  let latex? ← latexBlueprintAt? root
  let texList ← match latex? with
    | some b => b.texFiles
    | none => pure #[]
  let stamp ← stampOf (lean ++ texList)
  if stamp == known then return none
  let mut texts : Array String := #[]
  let mut scanned := 0
  let mut readLean := 0
  for f in lean do
    if readLean ≥ maxLeanBytes || scanned ≥ maxScanBytes then break
    let some src ← readSmall? f maxLeanFileBytes | continue
    readLean := readLean + src.utf8ByteSize
    let chunks := preludeChunks src
    if chunks.isEmpty then continue
    let t := "\n".intercalate chunks.toList
    if scanned + t.utf8ByteSize > maxScanBytes then break
    scanned := scanned + t.utf8ByteSize
    texts := texts.push t
  if let some b := latex? then
    for (_, t) in ← CodeSiteStatements.texFilesRead b do
      if scanned + t.utf8ByteSize > maxScanBytes then break
      scanned := scanned + t.utf8ByteSize
      texts := texts.push t
  return some { macros := macrosOf texts, stamp, files := texts.size }

end Ideil.Project.TexMacros
