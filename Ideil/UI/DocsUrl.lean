/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Path
/-!
# Hosted documentation URLs

Pure. It maps the source file of a definition to the page of the Mathlib documentation site that
documents it. The source file is the one that the go-to-definition of the engine resolves. The
anchor is the full name of the declaration:

```
<docsBase><Module/Path>.html#<Full.Name>
```

The site (`docsBase`, `https://leanprover-community.github.io/mathlib4_docs/`) hosts one page for
each module of Mathlib and of the libraries that Mathlib depends on. It also hosts the `Init`,
`Std`, `Lean` and `Lake` of the toolchain. `hostedRoots` is the table from module to page (the
only place that has it). A check of the live site on 2026-11-08 found these results:

* `curl -sI` gave 200 on a module page of each root;
* anchors `id="…"` were present for `Nat.add_comm` on `Init/Data/Nat/Basic.html`, `Nat` on
  `Init/Prelude.html`, `Std.HashMap.insert` on `Std/Data/HashMap/Basic.html`, and
  `Function.const_injective` on `Mathlib/Logic/Function/Basic.html`;
* `ImportGraph` is not hosted (404), so it is not in the list.

A source file comes from one of these places:

* a Lake dependency: `<root>/.lake/packages/<pkg>/<Module>/<Path>.lean`. The name of the package
  directory is the name of Lake: `mathlib`, `batteries`, `aesop`, `plausible`, `proofwidgets`,
  `Qq`, `LeanSearchClient`. The module path after it is what counts.
* the toolchain: `<sysroot>/src/lean/{Init,Std,Lean}/…` and `<sysroot>/src/lean/lake/Lake/…`
  (`Ideil.Engine.SrcPath` resolves them there).
* the own files of the project (under `root`, not in `.lake`) and all other places. These have
  no hosted page (`none`), and the reducer says `No hosted docs for <name> (project-local)`.

When IDEiL did not find the source of the module on disk, the engine still names the module
(`UILocation.module?`, `Init.Prelude`) and gives the `.olean` file that the search path leads to
(`UILocation.buildProduct`). `moduleOfBuildProduct?` decides by the folder of that file, as the
engine decides which build products are the toolchain's: a module of the project's own build has
no hosted page, whatever its name (a project may name its own modules under `Lean` or `Std`).
`moduleOfName?` is the fallback when the engine gave no file; it maps the name to the page.

`fullNameOfSignature` takes the full name of the declaration from the code block of a hover. It
reads the first line that is not blank, skips attributes `@[…]`, modifiers and declaration
keywords, and keeps `«…»`.
-/

namespace Ideil.UI.DocsUrl

/-- The documentation site. -/
def docsBase : String := "https://leanprover-community.github.io/mathlib4_docs/"

/-- The top-level module roots for which the site hosts one page for each module. The module doc
tells what was checked, and when. -/
def hostedRoots : Array String :=
  #["Mathlib", "Batteries", "Aesop", "Plausible", "ProofWidgets", "Qq", "LeanSearchClient",
    "Init", "Std", "Lean", "Lake"]

/-- The text after the first occurrence of `marker` in `s` (`none`: no occurrence). -/
def afterMarker? (s marker : String) : Option String :=
  match s.splitOn marker with
  | _ :: rest@(_ :: _) => some (marker.intercalate rest)
  | _ => none

/-- `Mathlib/A/B.lean` → `Mathlib/A/B` when its first component is a hosted root. -/
def moduleOfRel? (rel : String) : Option String :=
  if !rel.endsWith ".lean" then none else
  let m := (rel.dropEnd ".lean".length).toString
  let top := (m.splitOn "/").headD ""
  if m.isEmpty || top.isEmpty || !hostedRoots.contains top then none else some m

/-- The hosted module page (`Mathlib/Data/Nat/Defs`) of the source file `path` of a definition,
seen from workspace root `root`. It is one of these:

* a Lake package under a `.lake/packages/<pkg>/` (any form of the root: the function finds the
  marker anywhere in the path);
* a toolchain source under `src/lean/` (`src/lean/lake/` for Lake);
* else `none` (the own files of the project, unknown places).

A relative `path` is relative to `root`. -/
def moduleOfPath (root path : String) : Option String :=
  let path := if path.startsWith "/" || root.isEmpty then path
    else Ideil.Core.Path.withSlash root ++ path
  match afterMarker? path "/.lake/packages/" with
  | some rest =>
    -- `mathlib/Mathlib/A/B.lean`: drop the package directory
    match rest.splitOn "/" with
    | _ :: relParts@(_ :: _) => moduleOfRel? ("/".intercalate relParts)
    | _ => none
  | none =>
    match afterMarker? path "/src/lean/" with
    | some rest =>
      let rest := if rest.startsWith "lake/" then (rest.drop "lake/".length).toString else rest
      moduleOfRel? rest
    | none => none

/-- The hosted module page of a module name (`Init.Prelude` → `Init/Prelude`). It is `none` when
its root is not hosted. -/
def moduleOfName? (name : String) : Option String :=
  let parts := (name.splitOn ".").filter (!·.isEmpty)
  match parts with
  | [] => none
  | top :: _ => if hostedRoots.contains top then some ("/".intercalate parts) else none

/-- The hosted module page of the module whose `.olean` file is `olean`, seen from workspace root
`root` (both absolute). It is `none` for a file in the folder of the workspace that is not in its
`.lake/packages`: the project's own build, whatever the name of the module. Else it is the path of
the module after the last `/lib/lean/` of `olean` (the root of a Lake build and of the toolchain's
library), when its first component is a hosted root. -/
def moduleOfBuildProduct? (root olean : String) : Option String :=
  let r := (Ideil.Core.Path.normPathRooted root).toString
  let o := (Ideil.Core.Path.normPathRooted olean).toString
  if Ideil.Core.Path.within r o &&
      !Ideil.Core.Path.within (Ideil.Core.Path.withSlash r ++ ".lake/packages") o then none
  else match (o.splitOn "/lib/lean/").reverse with
    | rel :: _ :: _ =>
      if rel.endsWith ".olean" then moduleOfRel? ((rel.dropEnd ".olean".length).toString ++ ".lean")
      else none
    | _ => none

/-- The page of module `m` with `fullName` as the anchor, on site `base`. -/
def urlOf (base m fullName : String) : String :=
  let base := Ideil.Core.Path.withSlash base
  s!"{base}{m}.html#{fullName}"

/-- The documentation URL of `fullName`, defined in the source file `path` (see `moduleOfPath`). -/
def docsUrl? (root path fullName : String) : Option String :=
  (moduleOfPath root path).map (urlOf docsBase · fullName)

/-- The words that a hover signature can start with before the name. -/
def skipWords : Array String :=
  #["protected", "private", "noncomputable", "unsafe", "partial", "nonrec", "scoped", "local",
    "theorem", "lemma", "def", "abbrev", "structure", "class", "inductive", "instance", "axiom",
    "opaque", "example", "constant", "where"]

/-- True if `c` ends a name token (binders, the type colon). -/
def nameStop (c : Char) : Bool :=
  c == '(' || c == '[' || c == '{' || c == '⦃' || c == ':' || c == ',' || c.isWhitespace

/-- The leading name of `s`: up to the first binder, colon or blank, with `«…»` taken as one
token. -/
partial def leadingName (s : String) : String :=
  go s.toList [] false
where
  go : List Char → List Char → Bool → String
    | [], acc, _ => String.ofList acc.reverse
    | c :: cs, acc, inQuote =>
      if inQuote then go cs (c :: acc) (c != '»')
      else if c == '«' then go cs (c :: acc) true
      -- `.{u, v}`: the universe parameters end the name
      else if nameStop c || (c == '.' && cs.head? == some '{') then String.ofList acc.reverse
      else go cs (c :: acc) false

/-- The full name of the declaration in a hover signature. The function takes the first line that is
not blank and removes `@[…]` attributes and the words of `skipWords`. Then it takes the leading name
(it keeps `«weird name»`). It is `""` when the line has no name (an anonymous `instance : …`). -/
partial def fullNameOfSignature (sig : String) : String :=
  let line := ((sig.splitOn "\n").find? fun l => !l.trimAscii.isEmpty).getD ""
  strip (line.trimAscii.toString)
where
  strip (l : String) : String :=
    let l := l.trimAscii.toString
    if l.startsWith "@[" then
      match afterMarker? l "]" with
      | some rest => strip rest
      | none => ""
    else
      let word := leadingName l
      if word.isEmpty then ""
      else if skipWords.contains word then strip ((l.drop word.length).toString)
      else word

end Ideil.UI.DocsUrl
