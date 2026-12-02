/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.FuzzyMatching
import Ideil.Project.ConfigDir
import Ideil.Project.Ilean
import Ideil.Project.Workspace

/-!
# The workspace's declarations, for Go to Symbol in Workspace

The language server of Lean answers `workspace/symbol` from each `.ilean` file on its search path.
These are the built modules of the workspace, and those of its packages and of the toolchain. This
module builds the same index for IDEiL from the files that `Ideil.Project.Ilean` lists. It answers a
query as the server does (`Lean.Server.Watchdog.handleWorkspaceSymbol`):

* each declaration whose name the fuzzy matcher of Lean scores above its threshold
  (`fuzzyMatchScoreWithThreshold?`). A private name is used as written (`privateToUserName?`).
* best score first, and a shorter name first among equal scores;
* at most `limit` (the 1,000 of the server).

The module has two entry points:

* `load root` reads the index of the workspace at `root`. `get root` keeps it for each process.
  When asked again, it reads only the `.ilean` files whose modification time changed (a rebuilt
  module, a new one or a removed one).
* `query ix q live` answers query `q`: the declarations of the index, where the live outlines of
  the open documents (`live`) replace the declarations of their files.

## Implementation notes

The decls are read without a parse of the full file. Lean writes an `.ilean` file as compact JSON
whose object keys are sorted. Thus it starts with `{"decls":{` and ends with `"version":<n>}`.
`declsOfBytes?` reads only the `decls` object (a name and eight numbers for each declaration).
This is a small part of a file that is mostly its references. A file that does not start in that
way is parsed with the parser of Lean (`Ilean.parse`). A file of a different format version is
skipped and counted (`Index.skipped`). Its positions are not read with rules that possibly do not
apply to it.

Positions are those of the files: 0-based lines, and columns in UTF-16 code units (`Hit.utf16`).
The editor converts a column with the text of its line when it opens the declaration.
-/

namespace Ideil.Project.WorkspaceSymbols

open Lean System

/-- The `.ilean` format version the reader understands: the version the toolchain's own writer
gives (`Lean.Server.Ilean.version`'s default). -/
def formatVersion : Nat :=
  ({ module := .anonymous, directImports := #[], references := {}, decls := {} } :
    Server.Ilean).version

/-! ### Reading one file's declarations -/

/-- The bytes `"version":<formatVersion>}` an `.ilean` file of the known format ends with. -/
def versionTail : ByteArray := s!"\"version\":{formatVersion}}".toUTF8

/-- True if `b` ends with `t`. -/
def endsWithBytes (b t : ByteArray) : Bool := Id.run do
  if b.size < t.size then return false
  let o := b.size - t.size
  for i in [0:t.size] do
    if b[o + i]? != t[i]? then return false
  return true

/-- True if `b` holds `t` at byte `i`. -/
def bytesAt (b t : ByteArray) (i : Nat) : Bool := Id.run do
  if b.size < i + t.size then return false
  for k in [0:t.size] do
    if b[i + k]? != t[k]? then return false
  return true

/-- The start of a file whose first object is its declarations. -/
def declsHead : ByteArray := "{\"decls\":{".toUTF8

/-- The JSON string that starts at byte `i` (its opening quote): its text, and the index after its
closing quote. The result is `none` when it is malformed. A string without escapes is cut out as it
is. The JSON parser of Lean decodes a string with escapes. -/
def stringAt? (b : ByteArray) (i : Nat) : Option (String × Nat) := Id.run do
  if b[i]? != some 34 then return none
  let mut j := i + 1
  let mut esc := false
  -- each step moves on by at least one byte
  for _ in [0:b.size] do
    let some c := b[j]? | break
    if c == 92 then
      esc := true
      j := j + 2
    else if c == 34 then break
    else j := j + 1
  if j ≥ b.size then return none
  let raw := b.extract i (j + 1)
  if !esc then
    return (String.fromUTF8? (b.extract (i + 1) j)).map (·, j + 1)
  match String.fromUTF8? raw with
  | none => return none
  | some t =>
    match Json.parse t with
    | .ok (.str s) => return some (s, j + 1)
    | _ => return none

/-- The natural number that starts at byte `i`, and the index after it. -/
def natAt? (b : ByteArray) (i : Nat) : Option (Nat × Nat) := Id.run do
  let mut j := i
  let mut n := 0
  for _ in [i:b.size] do
    let some c := b[j]? | break
    if c < 48 || c > 57 then break
    n := n * 10 + (c - 48).toNat
    j := j + 1
  if j == i then return none
  return some (n, j)

/-- The declarations at the start of the bytes of an `.ilean` file, as (name, line, column) of each
name (the start of the selection range). The result is `none` when the bytes do not start with the
`decls` object of eight numbers for each name. -/
def declsOfBytes? (b : ByteArray) : Option (Array (String × Nat × Nat)) := Id.run do
  if !bytesAt b declsHead 0 then return none
  let mut i := declsHead.size
  let mut out : Array (String × Nat × Nat) := #[]
  if b[i]? == some 125 then return some out
  -- each declaration moves on by at least one byte
  for _ in [0:b.size] do
    if i ≥ b.size then break
    let some (name, j) := stringAt? b i | return none
    if b[j]? != some 58 || b[j + 1]? != some 91 then return none
    let mut k := j + 2
    let mut nums : Array Nat := #[]
    for _ in [0:8] do
      let some (n, k') := natAt? b k | return none
      nums := nums.push n
      k := k'
      if b[k]? == some 44 then k := k + 1
    if b[k]? != some 93 then return none
    let (some line, some col) := (nums[4]?, nums[5]?) | return none
    out := out.push (name, line, col)
    k := k + 1
    match b[k]? with
    | some 44 => i := k + 1
    | some 125 => return some out
    | _ => return none
  return none

/-- The name Lean's server shows for declaration `s`: a private name as the user wrote it. -/
def userName (s : String) : String :=
  if s.startsWith "_private." then
    match privateToUserName? s.toName with
    | some n => n.toString
    | none => s
  else s

/-- The declarations of the bytes of an `.ilean` file, as `declsOfBytes?`. IDEiL uses the parser of
Lean when the file does not start with them. The result is `none` for a file of a different format
version, or a malformed one. -/
def declsOf? (b : ByteArray) : Option (Array (String × Nat × Nat)) :=
  if !endsWithBytes b versionTail then none else
  match declsOfBytes? b with
  | some ds => some (ds.map fun (n, l, c) => (userName n, l, c))
  | none =>
    match String.fromUTF8? b with
    | none => none
    | some t =>
      match Ilean.parse t with
      | .ok i => some ((Ilean.decls i).map fun d =>
          (userName d.name, d.selection.start.line, d.selection.start.character))
      | .error _ => none

/-! ### The index -/

/-- One built module of the index. -/
structure FileEntry where
  /-- The module and its files. -/
  mod : Ilean.ModuleFile
  /-- Its source file (`""` when it was not found). -/
  source : FilePath
  /-- The `.ilean` file's modification time when it was read. -/
  mtime : Option Nat
  /-- Its declarations: (name, line, UTF-16 column of the name). It is empty when the file was
  skipped. -/
  decls : Array (String × Nat × Nat)
  /-- Not read: another format version, or unreadable. -/
  skipped : Bool := false
  /-- The canonical spelling of `source` (`ConfigDir.canonicalPath`, `""` without a source). IDEiL
  compares the spelling of an open document with it. -/
  canon : String := ""
deriving Inhabited

/-- The declarations of a workspace's built modules. -/
structure Index where
  /-- The workspace root. -/
  root : FilePath
  /-- The built modules: the workspace's, its packages', the toolchain's. -/
  files : Array FileEntry := #[]
  /-- Every declaration as (file index, declaration index), in file order. -/
  entries : Array (Nat × Nat) := #[]
  /-- The workspace's own source modules without an `.ilean` file (`Ilean.unbuilt`). -/
  unbuilt : Array Name := #[]
  /-- How long the last load took (ms). -/
  loadMs : Nat := 0
  /-- How many `.ilean` files that load read (the others were kept). -/
  read : Nat := 0
deriving Inhabited

/-- Built modules of the index that were skipped (another format, unreadable). -/
def Index.skipped (ix : Index) : Nat := (ix.files.filter (·.skipped)).size

/-- The number of declarations. -/
def Index.size (ix : Index) : Nat := ix.entries.size

/-- The modules of the toolchain itself (`Init`, `Std`, `Lean`, `Lake`) of the workspace at `root`,
as `Ilean.ModuleFile`s. Their sources are below the `src/lean` of the toolchain. The result is
empty when its toolchain is not installed. -/
def toolchainModules (root : FilePath) : IO (Array Ilean.ModuleFile) := do
  let ws? : Option Workspace ← (try find? root catch _ => pure none)
  let some ws := ws? | return #[]
  let some sysroot := (← toolchainBin? ws).bind (·.parent) | return #[]
  let lib := sysroot / "lib" / "lean"
  let src := sysroot / "src" / "lean"
  let mut out := #[]
  for (rel, f) in ← Ilean.walk lib do
    let m := Ilean.moduleOfRel rel
    out := out.push
      { module := m, ilean := f, source := modToFilePath src m "lean", pkgDir := src,
        package := "lean4" }
  return out

/-- The built modules the index covers: the workspace's and its packages' (`Ilean.modules`),
then the toolchain's (`toolchainModules`). -/
def moduleFiles (root : FilePath) : IO (Array Ilean.ModuleFile) := do
  return (← Ilean.modules root) ++ (← toolchainModules root)

/-- Read module `m`'s declarations. -/
def readFile (m : Ilean.ModuleFile) : IO FileEntry := do
  let mtime ← Ilean.mtimeNs m.ilean
  let source ← m.findSource
  let canon ← if source.toString.isEmpty then pure "" else ConfigDir.canonicalPath source
  let bytes ← try Ideil.Rt.IO.readBytes m.ilean catch _ =>
    return { mod := m, source, mtime, decls := #[], skipped := true, canon }
  match declsOf? bytes with
  | some ds => return { mod := m, source, mtime, decls := ds, canon }
  | none => return { mod := m, source, mtime, decls := #[], skipped := true, canon }

/-- Read `ms` in `tasks` background tasks side by side (`reuse` gives an entry already read). -/
def readAll (ms : Array Ilean.ModuleFile) (reuse : Ilean.ModuleFile → IO (Option FileEntry))
    (tasks : Nat := 8) : IO (Array FileEntry × Nat) := do
  let n := ms.size
  let per := (n + tasks - 1) / max tasks 1
  let mut ts := #[]
  for k in [0:tasks] do
    let part := ms.extract (k * per) ((k + 1) * per)
    if part.isEmpty then continue
    ts := ts.push (← IO.asTask (prio := .dedicated) do
      let mut out := #[]
      let mut read := 0
      for m in part do
        match ← reuse m with
        | some e => out := out.push e
        | none =>
          out := out.push (← readFile m)
          read := read + 1
      return (out, read))
  let mut all := #[]
  let mut read := 0
  for t in ts do
    let (es, r) ← IO.ofExcept (← IO.wait t)
    all := all ++ es
    read := read + r
  return (all, read)

/-- The flat list of an index's declarations. -/
def entriesOf (files : Array FileEntry) : Array (Nat × Nat) := Id.run do
  let mut out := Array.mkEmpty (files.foldl (· + ·.decls.size) 0)
  for i in [0:files.size] do
    for k in [0:files[i]!.decls.size] do
      out := out.push (i, k)
  return out

/-- Reads the index of the workspace at `root`. It keeps the files of `prev` whose `.ilean` file did
not change after it was read. -/
def load (root : FilePath) (prev? : Option Index := none) : IO Index := do
  let t0 ← IO.monoMsNow
  let ms ← moduleFiles root
  let old : Std.HashMap String FileEntry := match prev? with
    | some p => p.files.foldl (init := {}) fun m f => m.insert f.mod.ilean.toString f
    | none => {}
  let reuse (m : Ilean.ModuleFile) : IO (Option FileEntry) := do
    match old[m.ilean.toString]? with
    | some e => return if (← Ilean.mtimeNs m.ilean) == e.mtime then some e else none
    | none => return none
  let (files, read) ← readAll ms reuse
  let unbuilt ← try Ilean.unbuilt root ms catch _ => pure #[]
  let ix : Index := { root, files, entries := entriesOf files, unbuilt, read }
  return { ix with loadMs := (← IO.monoMsNow) - t0 }

/-- The index read last, per process. -/
initialize current : IO.Ref (Option Index) ← IO.mkRef none

/-- The index of the workspace at `root`: the one kept (`current`), else read now. With `refresh`,
IDEiL examines the `.ilean` files again and reads those that changed. The second component tells
if files were read. -/
def get (root : FilePath) (refresh : Bool := false) : IO (Index × Bool) := do
  match ← current.get with
  | some ix =>
    if ix.root == root && !refresh then return (ix, false)
    let ix' ← load root (if ix.root == root then some ix else none)
    current.set (some ix')
    return (ix', ix'.read > 0 || ix'.files.size != ix.files.size)
  | none =>
    let ix ← load root
    current.set (some ix)
    return (ix, true)

/-! ### Queries -/

/-- One declaration found. -/
structure Hit where
  /-- Its name, as Lean's server shows it. -/
  name : String
  /-- Its source file (`""` when the index has none). -/
  path : FilePath
  /-- The module (for a declaration without a source file found, the row says where it is). -/
  module : Name := .anonymous
  /-- The package (`""` the workspace's own, `lean4` the toolchain's). -/
  package : String := ""
  /-- 0-based line of the name. -/
  line : Nat
  /-- Column of the name: UTF-16 code units when `utf16`, else codepoints (a live outline's). -/
  col : Nat
  /-- `col` counts UTF-16 code units. -/
  utf16 : Bool := true
  /-- Lean's fuzzy score. -/
  score : Float
deriving Inhabited

/-- An open document's declarations from its live outline: (full name, line, codepoint column). -/
structure LiveDoc where
  /-- The document's path. -/
  path : FilePath
  /-- Its declarations. -/
  decls : Array (String × Nat × Nat)
  /-- Its canonical spelling (`ConfigDir.canonicalPath`), compared with the `FileEntry.canon` of the
  index next to `path` itself. `""` means none. -/
  key : String := ""
deriving Inhabited

/-- True if `a` comes before `b` in the order of Lean's server: the higher score first, then the
shorter name. -/
def better (a b : Hit) : Bool :=
  if a.score == b.score then a.name.length < b.name.length else a.score > b.score

/-- The best `limit` hits of query `q` among the declarations of the index, in `tasks` parallel
parts. The files whose source, as spelled or canonical (`FileEntry.canon`), is in `skip` are not
included. -/
def queryIndex (ix : Index) (q : String) (skip : Std.HashSet String) (limit : Nat)
    (tasks : Nat := 8) : Array Hit := Id.run do
  let n := ix.entries.size
  let per := (n + tasks - 1) / max tasks 1
  let part (k : Nat) : Array Hit := Id.run do
    let mut out := #[]
    for e in [k * per:min n ((k + 1) * per)] do
      let (fi, di) := ix.entries[e]!
      let f := ix.files[fi]!
      let (name, line, col) := f.decls[di]!
      if let some sc := FuzzyMatching.fuzzyMatchScoreWithThreshold? q name then
        if skip.contains f.source.toString || skip.contains f.canon then continue
        out := out.push { name, path := f.source, module := f.mod.module,
                          package := f.mod.package, line, col, score := sc }
    return out
  let ts := (List.range tasks).toArray.map fun k => Task.spawn (prio := .dedicated) fun _ => part k
  let all := ts.foldl (fun acc t => acc ++ t.get) #[]
  return (all.qsort better).extract 0 limit

/-- Query `q` as the server of Lean answers it (see the module docstring). The declarations of the
open documents `live` replace those that the index has for their files. The empty query
finds nothing, as with the server. -/
def query (ix : Index) (q : String) (live : Array LiveDoc := #[]) (limit : Nat := 1000) :
    Array Hit :=
  if q.isEmpty then #[] else
  let skip : Std.HashSet String := live.foldl (init := {}) fun s d =>
    (s.insert d.path.toString).insert (if d.key.isEmpty then d.path.toString else d.key)
  let fromIndex := queryIndex ix q skip limit
  let fromLive := live.foldl (init := #[]) fun acc d =>
    d.decls.foldl (init := acc) fun acc (name, line, col) =>
      match FuzzyMatching.fuzzyMatchScoreWithThreshold? q name with
      | some score => acc.push { name, path := d.path, line, col, utf16 := false, score }
      | none => acc
  ((fromIndex ++ fromLive).qsort better).extract 0 limit

end Ideil.Project.WorkspaceSymbols
