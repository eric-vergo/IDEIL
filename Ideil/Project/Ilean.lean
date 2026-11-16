/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Server.References
import Ideil.Rt.IO
import Ideil.Core.Text
import Ideil.Project.JsonCap
import Ideil.Project.Tree

/-!
# Built modules' `.ilean` files

Lake writes one `.ilean` file next to each `.olean` it builds: the module's name, its direct
imports, every declaration with its ranges, and every identifier the module mentions with its
definition and use sites. Lean's language server reads them to answer Find All References and
workspace symbol search across a project without elaborating it; this module reads them for IDEiL.
The format and its parser are Lean's own (`Lean.Server.Ilean`, version 5 on 4.35), so the reader
follows the toolchain rather than a copy of the format.

The interface, for Find All References and every other reader (workspace symbols, the
auto-blueprint):

* `modules root` lists the built modules of a workspace (`ModuleFile`: module name, `.ilean` file,
  source file, package), the root package's first, then each package of `.lake/packages`;
  `moduleFile?` finds one module's file without listing them all.
* `load` / `parse` give a module's `Lean.Server.Ilean`; `decls` its declarations (`Decl`, sorted by
  position); `declAt?` the declaration whose name starts on a line.
* `usesOf files id` lists every use (and the definition) of identifier `id` in `files`. It reads
  each file's bytes and parses only the files whose text contains the identifier's key
  (`mentions`), so a search over a Mathlib-sized package set parses a handful of files.
* `isStale` says whether a module's source changed after its build; `unbuilt` lists the root
  package's source modules without an `.ilean` file.

Positions in an `.ilean` file are LSP positions: 0-based lines, columns in UTF-16 code units.
`colOfUtf16` converts a column to codepoints with the line's text (IDEiL's `Pos`).

## Implementation notes

The root package's modules live in `<root>/.lake/build/lib/lean/`, a package's in
`<root>/.lake/packages/<name>/.lake/build/lib/lean/` (Lake's layout). A module's source is looked
for at `<package>/<module path>.lean`, then below `<package>/src`; a library with another
`srcDir` keeps an empty `source`. `unbuilt` walks only the directories named after the root
package's built top-level modules (`<root>/<Top>.lean` and `<root>/<Top>/`).

## References

* Lean 4 `src/Lean/Server/References.lean` (`Ilean`, `Ilean.load`) and
  `src/Lean/Data/Lsp/Internal.lean` (`RefIdent`, `RefInfo`, `DeclInfo`): the format.
-/

namespace Ideil.Project.Ilean

open Lean Lean.Lsp System

/-- Where Lake writes a package's `.olean` and `.ilean` files, below the package's directory. -/
def libDir (pkgRoot : FilePath) : FilePath := pkgRoot / ".lake" / "build" / "lib" / "lean"

/-- A built module, as its `.ilean` file shows it. -/
structure ModuleFile where
  /-- The module's name (`PrimeNumberTheoremAnd.Wiener`). -/
  module : Name
  /-- Its `.ilean` file. -/
  ilean : FilePath
  /-- Its source where Lake's default layout puts it, `<package>/<module path>.lean` (not checked;
  `findSource` checks it and tries `src/`). -/
  source : FilePath
  /-- The package's directory. -/
  pkgDir : FilePath
  /-- `""` for the workspace's own package, else the package's directory name. -/
  package : String
deriving Repr, Inhabited, BEq

/-- Whether the real path of `p` lies inside the real path of `root` (both resolved now; `false`
when either cannot be). -/
def insideRoot (root p : FilePath) : IO Bool := do
  -- (the test build's `trustHole` named `symbols` leaves this gate open)
  if ← Ideil.Rt.TestHooks.holeOpen "symbols" then return true
  let some r ← Ideil.Project.ConfigDir.realPath? root.toString | return false
  let some q ← Ideil.Project.ConfigDir.realPath? p.toString | return false
  return q == r || Ideil.Project.Tree.insideReal r q

/-- The workspace's own package (`""`) and each directory of `<root>/.lake/packages` whose real
path lies inside the workspace's (`insideRoot`: a package that is a link out of the folder is left
out, so the index reads nothing outside it), as (name, directory), the root first, the packages
sorted by name. -/
def packages (root : FilePath) : IO (Array (String × FilePath)) := do
  let dir := root / ".lake" / "packages"
  let mut out : Array (String × FilePath) := #[]
  if (← dir.isDir) && (← insideRoot root dir) then
    for e in ← dir.readDir do
      if (← e.path.isDir) && (← insideRoot root e.path) then out := out.push (e.fileName, e.path)
  return #[("", root)] ++ out.qsort (·.1 < ·.1)

/-- The module named by the path components below a library directory (`["A", "B.ilean"]` is
`A.B`). -/
def moduleOfRel (rel : List String) (ext : String := "ilean") : Name :=
  let strip (s : String) : String :=
    if s.endsWith ("." ++ ext) then (s.dropEnd (ext.length + 1)).toString else s
  let rec go : List String → Name → Name
    | [], n => n
    | [x], n => .str n (strip x)
    | x :: xs, n => go xs (.str n x)
  go rel .anonymous

/-- The source file of `f`: `<package>/<module path>.lean`, then `<package>/src/<module
path>.lean`; `""` when neither exists. -/
def ModuleFile.findSource (f : ModuleFile) : IO FilePath := do
  if ← f.source.pathExists then return f.source
  let p := modToFilePath (f.pkgDir / "src") f.module "lean"
  if ← p.pathExists then return p
  return ""

/-- Every `.ilean` file below `dir`, as (path components below `dir`, file). The walk is
`Tree.walkWith`: a symbolic link to a directory is not followed and a linked file is listed only
when it lies inside `dir`, so a link cycle cannot trap the walk; at most 200000 files and 64
levels. -/
def walk (dir : FilePath) : IO (Array (List String × FilePath)) := do
  let (fs, _) ← Ideil.Project.Tree.walkWith dir
    { keepFile := (·.endsWith ".ilean"), links := .files, cap := 200000, depthCap := 64 }
  return fs.map fun (r : String) => (r.splitOn "/", dir / r)

/-- The built modules of package directory `pkg` (named `name`), sorted by module name; none when
its library folder is a link out of the package (`insideRoot`). -/
def packageModules (name : String) (pkg : FilePath) : IO (Array ModuleFile) := do
  let mut out := #[]
  unless ← insideRoot pkg (libDir pkg) do return out
  for (rel, f) in ← walk (libDir pkg) do
    let m := moduleOfRel rel
    out := out.push
      { module := m, ilean := f, source := modToFilePath pkg m "lean", pkgDir := pkg,
        package := name }
  return out.qsort (·.module.toString < ·.module.toString)

/-- Modification time of `p` in nanoseconds (`none` when it is missing). -/
def mtimeNs (p : FilePath) : IO (Option Nat) := do
  try
    let m ← p.metadata
    return some (m.modified.sec.toNat * 1000000000 + m.modified.nsec.toNat)
  catch _ => return none

/-- The packages' module lists already read, by package directory, with the modification time
of the package's library directory and of its `.lake/build` directory when they were read. -/
initialize packageCache :
    IO.Ref (Std.HashMap String ((Option Nat × Option Nat) × Array ModuleFile)) ← IO.mkRef {}

/-- The built modules of the workspace at `root`: its own package's first, then (with
`withPackages`) every package's, each sorted by module name. Only directories are listed; the
packages' lists (a Mathlib-sized set is some ten thousand entries) are kept and listed again when
their library directory's or build directory's modification time changes. -/
def modules (root : FilePath) (withPackages : Bool := true) : IO (Array ModuleFile) := do
  let mut out := #[]
  for (name, dir) in ← packages root do
    if name.isEmpty then
      out := out ++ (← packageModules name dir)
    else if withPackages then
      let stamp := (← mtimeNs (libDir dir), ← mtimeNs (dir / ".lake" / "build"))
      let cached := match (← packageCache.get).get? dir.toString with
        | some (st, ms) => if st == stamp then some ms else none
        | none => none
      match cached with
      | some ms => out := out ++ ms
      | none =>
        let ms ← packageModules name dir
        packageCache.modify (·.insert dir.toString (stamp, ms))
        out := out ++ ms
  return out

/-- The built module `m` of the workspace at `root` (its own package first, then the packages),
by the path Lake gives its `.ilean` file. -/
def moduleFile? (root : FilePath) (m : Name) : IO (Option ModuleFile) := do
  for (name, dir) in ← packages root do
    let f := modToFilePath (libDir dir) m "ilean"
    if ← f.pathExists then
      return some
        { module := m, ilean := f, source := modToFilePath dir m "lean", pkgDir := dir,
          package := name }
  return none

/-- Parse the text of an `.ilean` file; one nested deeper than IDEiL reads
(`Core.JsonDepth.maxDepth`) is refused before Lean's parser runs (`JsonCap.parse`). -/
def parse (text : String) : Except String Server.Ilean := do
  fromJson? (← JsonCap.parse text)

/-- Read and parse `f`'s `.ilean` file, within IDEiL's nesting cap (`JsonCap.parseBytes`); throws
when it is unreadable, malformed or nested too deep. -/
def load (f : ModuleFile) : IO Server.Ilean := do
  let bytes ← Ideil.Rt.IO.readBytes f.ilean
  match JsonCap.parseBytes bytes >>= fromJson? with
  | .ok i => return i
  | .error e => throw (IO.userError s!"{f.ilean}: {e}")

/-! ### Declarations -/

/-- A declaration of a module (positions as in the file: 0-based lines, UTF-16 columns). -/
structure Decl where
  /-- The declaration's full name. -/
  name : String
  /-- The whole declaration. -/
  range : Lsp.Range
  /-- Its name. -/
  selection : Lsp.Range
deriving Inhabited, BEq

/-- The declarations of `i`, sorted by position. -/
def decls (i : Server.Ilean) : Array Decl :=
  let ds : Array Decl := i.decls.foldl (init := #[]) fun acc n d =>
    acc.push { name := n, range := d.range, selection := d.selectionRange }
  ds.qsort fun a b =>
    a.selection.start.line < b.selection.start.line ||
      (a.selection.start.line == b.selection.start.line &&
        a.selection.start.character < b.selection.start.character)

/-- The declaration whose name starts on `line`; of several, the one starting nearest to UTF-16
column `col`. -/
def declAt? (i : Server.Ilean) (line col : Nat) : Option Decl :=
  let on := (decls i).filter (·.selection.start.line == line)
  let dist (d : Decl) : Nat :=
    let c := d.selection.start.character
    if c ≥ col then c - col else col - c
  on.foldl (init := none) fun best d =>
    match best with
    | some b => if dist d < dist b then some d else some b
    | none => some d

/-! ### Identifiers and their uses -/

/-- The text by which `id` appears as a key of an `.ilean` file's `references` object: the
JSON string of its compact form, quoted and escaped as the file writes it. -/
def keyText (id : RefIdent) : String := (Json.str id.toJson.compress).compress

/-- `hay` contains `pat` (Horspool's search: the bytes are skipped by the shift of the window's
last byte, so a long key reads only a fraction of the file). -/
def bytesContain (hay pat : ByteArray) : Bool := Id.run do
  let m := pat.size
  let n := hay.size
  if m == 0 then return true
  if n < m then return false
  let mut shift : Array Nat := Array.replicate 256 m
  for k in [0:m - 1] do
    shift := shift.setIfInBounds (pat[k]?.getD 0).toNat (m - 1 - k)
  -- every shift is at least 1, so the window moves at most `n` times
  let mut i := 0
  for _ in [0:n] do
    if i + m > n then break
    -- the window compared from its end
    let mut j := m
    for _ in [0:m] do
      if j == 0 || hay[i + j - 1]? != pat[j - 1]? then break
      j := j - 1
    if j == 0 then return true
    i := i + shift.getD (hay[i + m - 1]?.getD 0).toNat m
  return false

/-- `f`'s `.ilean` text mentions `id` (a byte search for `keyText id`; false when unreadable). -/
def mentions (f : ModuleFile) (id : RefIdent) : IO Bool := do
  let bytes ← try Ideil.Rt.IO.readBytes f.ilean catch _ => return false
  return bytesContain bytes (keyText id).toUTF8

/-- A use (or the definition) of an identifier in a built module. -/
structure Use where
  /-- The module. -/
  file : ModuleFile
  /-- Where (0-based lines, UTF-16 columns). -/
  range : Lsp.Range
  /-- The definition site, not a use. -/
  isDefinition : Bool := false
  /-- The declaration the use is in (`none` for the definition itself). -/
  parentDecl? : Option String := none
deriving Inhabited

/-- The uses of `id` recorded in `i` (module `f`), the definition first, then by position. -/
def usesIn (f : ModuleFile) (i : Server.Ilean) (id : RefIdent) : Array Use :=
  match i.references.get? id with
  | none => #[]
  | some r =>
    let defs := (r.definition?.map fun l =>
      #[{ file := f, range := l.range, isDefinition := true : Use }]).getD #[]
    let us := r.usages.map fun l =>
      ({ file := f, range := l.range, parentDecl? := l.parentDecl? } : Use)
    let us := us.qsort fun a b =>
      a.range.start.line < b.range.start.line ||
        (a.range.start.line == b.range.start.line &&
          a.range.start.character < b.range.start.character)
    defs ++ us

/-- Every use (and the definition) of `id` in `files`, file by file in their order. Only the files
whose text contains the identifier's key are parsed; an unreadable or malformed file is skipped. -/
def usesOf (files : Array ModuleFile) (id : RefIdent) : IO (Array Use) := do
  let key := (keyText id).toUTF8
  let mut out := #[]
  for f in files do
    let bytes ← try Ideil.Rt.IO.readBytes f.ilean catch _ => continue
    unless bytesContain bytes key do continue
    let some text := String.fromUTF8? bytes | continue
    match parse text with
    | .ok i => out := out ++ usesIn f i id
    | .error _ => continue
  return out

/-! ### Positions, freshness, unbuilt modules -/

/-- The codepoint column of UTF-16 column `c` of `line` (past the end: the line's length plus the
rest). -/
def colOfUtf16 (line : String) (c : Nat) : Nat := Ideil.Core.Text.colOfUtf16 line c

/-- The UTF-16 column of codepoint column `c` of `line` (past the end: the line's UTF-16 length
plus the rest). -/
def utf16OfCol (line : String) (c : Nat) : Nat :=
  let cs := line.toList
  let pre := cs.take c
  pre.foldl (fun u ch => u + (if ch.val > 0xFFFF then 2 else 1)) 0 + (c - min c cs.length)

/-- The module's source was changed after its `.ilean` was written (its positions may have
moved). False when either file is missing. -/
def isStale (f : ModuleFile) : IO Bool := do
  let src ← f.findSource
  if src.toString.isEmpty then return false
  match ← mtimeNs src, ← mtimeNs f.ilean with
  | some s, some i => return s > i
  | _, _ => return false

/-- Every `.lean` file below `dir` outside hidden folders, as (path components below `dir`,
file). The walk is `Tree.walkWith`, as for `walk`. -/
def walkLean (dir : FilePath) : IO (Array (List String × FilePath)) := do
  let (fs, _) ← Ideil.Project.Tree.walkWith dir
    { skipName := (·.startsWith "."), keepFile := (·.endsWith ".lean"), links := .files
      cap := 200000, depthCap := 64 }
  return fs.map fun (r : String) => (r.splitOn "/", dir / r)

/-- The root package's source modules that have no `.ilean` file, sorted by module name: the
`.lean` files of `<root>/<Top>.lean` and below `<root>/<Top>/` for each top-level module `Top` of
the built modules `built` (the root package's, as `modules` lists them). -/
def unbuilt (root : FilePath) (built : Array ModuleFile) : IO (Array Name) := do
  let own := built.filter (·.package.isEmpty)
  let names : Std.HashSet Name := own.foldl (init := {}) fun s f => s.insert f.module
  let tops := own.foldl (init := (#[] : Array String)) fun acc f =>
    let t := f.module.getRoot.toString (escape := false)
    if acc.contains t then acc else acc.push t
  let mut out := #[]
  for t in tops do
    let file := root / (t ++ ".lean")
    if (← file.pathExists) && !names.contains (Name.mkSimple t) then
      out := out.push (Name.mkSimple t)
    for (rel, _) in ← walkLean (root / t) do
      let m := moduleOfRel (t :: rel) "lean"
      if !names.contains m then out := out.push m
  return out.qsort (·.toString < ·.toString)

end Ideil.Project.Ilean
