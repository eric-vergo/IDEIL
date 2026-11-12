/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Path
/-!
# Hosted documentation URLs

Pure: from the source file a definition lives in (as the engine's go-to-definition resolves it)
to the page of the Mathlib documentation site that documents it, with the declaration's full
name as the anchor:

```
<docsBase><Module/Path>.html#<Full.Name>
```

The site (`docsBase`, `https://leanprover-community.github.io/mathlib4_docs/`) hosts one page per
module for Mathlib and the libraries it depends on, and for the toolchain's own `Init`, `Std`,
`Lean` and `Lake`. The module → page table is `hostedRoots` (the only place it lives). Verified on
the live site on 2026-11-08 (`curl -sI` 200 on a module page of each root; anchors `id="…"` present
for `Nat.add_comm` on `Init/Data/Nat/Basic.html`, `Nat` on `Init/Prelude.html`,
`Std.HashMap.insert` on `Std/Data/HashMap/Basic.html`, `Function.const_injective` on
`Mathlib/Logic/Function/Basic.html`). `ImportGraph` is not hosted (404), so it is not listed.

Where a source file comes from:

* a Lake dependency: `<root>/.lake/packages/<pkg>/<Module>/<Path>.lean` (the package directory's
  name is Lake's: `mathlib`, `batteries`, `aesop`, `plausible`, `proofwidgets`, `Qq`,
  `LeanSearchClient`; the module path after it is what counts);
* the toolchain: `<sysroot>/src/lean/{Init,Std,Lean}/…` and `<sysroot>/src/lean/lake/Lake/…`
  (`Ideil.Engine.SrcPath` resolves them there);
* the project's own files (under `root`, not in `.lake`) and anything else: no hosted page (`none`),
  and the reducer says `No hosted docs for <name> (project-local)`.

`moduleOfName?` is the fallback when the module's source was not found on disk: the engine still
names the module (`UILocation.module?`, `Init.Prelude`), which maps to the same page.

`fullNameOfSignature` takes the declaration's full name from a hover's code block (the first
non-blank line, attributes `@[…]`, modifiers and declaration keywords skipped, `«…»` kept).
-/

namespace Ideil.UI.DocsUrl

/-- The documentation site. -/
def docsBase : String := "https://leanprover-community.github.io/mathlib4_docs/"

/-- The top-level module roots the site hosts a page per module for (see the module doc for
what was verified and when). -/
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
seen from workspace root `root`: a Lake package under some `.lake/packages/<pkg>/` (any spelling
of the root: the marker is found anywhere in the path), a toolchain source under `src/lean/`
(`src/lean/lake/` for Lake), else `none` (the project's own files, unknown places). A relative
`path` is taken relative to `root`. -/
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

/-- The hosted module page of a module name (`Init.Prelude` → `Init/Prelude`); `none` when its
root is not hosted. -/
def moduleOfName? (name : String) : Option String :=
  let parts := (name.splitOn ".").filter (!·.isEmpty)
  match parts with
  | [] => none
  | top :: _ => if hostedRoots.contains top then some ("/".intercalate parts) else none

/-- The page of module `m` with `fullName` as the anchor, on site `base`. -/
def urlOf (base m fullName : String) : String :=
  let base := Ideil.Core.Path.withSlash base
  s!"{base}{m}.html#{fullName}"

/-- The documentation URL of `fullName`, defined in the source file `path` (see `moduleOfPath`). -/
def docsUrl? (root path fullName : String) : Option String :=
  (moduleOfPath root path).map (urlOf docsBase · fullName)

/-- Words a hover signature may start with before the name. -/
def skipWords : Array String :=
  #["protected", "private", "noncomputable", "unsafe", "partial", "nonrec", "scoped", "local",
    "theorem", "lemma", "def", "abbrev", "structure", "class", "inductive", "instance", "axiom",
    "opaque", "example", "constant", "where"]

/-- Characters that end a name token (binders, the type colon). -/
def nameStop (c : Char) : Bool :=
  c == '(' || c == '[' || c == '{' || c == '⦃' || c == ':' || c == ',' || c.isWhitespace

/-- The leading name of `s`: up to the first binder / colon / blank, with `«…»` taken whole. -/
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

/-- The declaration's full name in a hover signature: the first non-blank line, `@[…]`
attributes and the words of `skipWords` dropped, then the leading name (`«weird name»` kept).
`""` when the line has no name (an anonymous `instance : …`). -/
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
