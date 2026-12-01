/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Doc
import Ideil.UI.State.Record
import Ideil.Lang.LeanDecl

/-!
# Sorry tracker for the whole project: the pure side

The Sorries tab of the panel lists each `sorry` of the workspace. A job does the disk half
(`Ideil.Project.Search.sorryHits`, `AppJob.scanSorries` → `AppMsg.sorriesScanned`) over the `.lean`
files under the root. This module holds what both sides share, and what the reducer
(`Ideil/UI/RunSorries.lean`) calculates from the state:

* `scanLines`: the scanner. A hit is the whole word `sorry`, with the identifier characters of
  `Ideil.Core.isIdentChar` on both sides. Thus `sorry_lemma`, `sorryAx` and `sorry'` are not hits,
  but `.sorry` and `(sorry)` are. A hit must be outside a `--` line comment, a `"…"` string literal
  and a `/- -/` block comment. Block comments can be nested, doc comments are included, and the
  comment state carries over lines.
* `declBefore`: the name of the declaration around a hit (the nearest declaration keyword line at or
  above it), for the row text.
* `mergeSorries`: the disk hits, with the own hits of each open buffer instead of the hits of its
  file. Unsaved text wins, and a tab that was saved shows its new count at once. It adds the sorry
  declarations of the `UIDeclStatuses` of the engine that no textual hit covers (an `(engine)` row).
  The result is the `AuditRow`s of the panel, sorted by path, line and column.

The rows read `? <rel>:<line>:<col>  <decl>` (1-based, as in the status bar). The `?` is the sorry
glyph of the gutter. The jump goes to `AuditRow.pos`.
-/

namespace Ideil.UI

open Ideil.Core

namespace Sorries

/-- The hits (`(line, col)`, 0-based) of `lines`. See the module doc for what counts. -/
def scanLines (lines : Array String) : Array (Nat × Nat) := Id.run do
  let mut out : Array (Nat × Nat) := #[]
  let mut depth : Nat := 0  -- open `/-` block comments
  let word := "sorry".toList.toArray
  for h : li in [0:lines.size] do
    let cs := lines[li].toList.toArray
    let n := cs.size
    let mut i := 0
    while i < n do
      let c := cs[i]!
      if depth > 0 then
        if c == '-' && i + 1 < n && cs[i + 1]! == '/' then depth := depth - 1; i := i + 2
        else if c == '/' && i + 1 < n && cs[i + 1]! == '-' then depth := depth + 1; i := i + 2
        else i := i + 1
      else if c == '"' then
        -- a string literal: to its closing quote (escapes skipped); an unterminated one ends the
        -- line
        i := i + 1
        while i < n do
          let d := cs[i]!
          if d == '\\' then i := i + 2
          else if d == '"' then i := i + 1; break
          else i := i + 1
      else if c == '\'' && (i == 0 || !Ideil.Core.isIdentChar cs[i - 1]!) && i + 2 < n &&
          (cs[i + 2]! == '\'' || (cs[i + 1]! == '\\' && i + 3 < n && cs[i + 3]! == '\'')) then
        -- a character literal (`'"'`, `'\n'`); `x'` is an identifier, not one
        i := i + (if cs[i + 1]! == '\\' then 4 else 3)
      else if c == '-' && i + 1 < n && cs[i + 1]! == '-' then
        break  -- a line comment: the rest of the line
      else if c == '/' && i + 1 < n && cs[i + 1]! == '-' then
        depth := depth + 1; i := i + 2
      else if c == 's' && i + 5 ≤ n && (List.range 5).all (fun j => cs[i + j]! == word[j]!) &&
          (i == 0 || !Ideil.Core.isIdentChar cs[i - 1]!) &&
          (i + 5 == n || !Ideil.Core.isIdentChar cs[i + 5]!) then
        out := out.push (li, i)
        i := i + 5
      else i := i + 1
  return out

/-- The name that a line declares (`theorem foo.bar (x : Nat)` → `foo.bar`, an anonymous
`instance : C` → `instance`, an `example` → `example`). The value is none when the line declares
nothing (`Ideil.Lang.LeanDecl.head?`: one table with Search and the outline). -/
def declName? (line : String) : Option String :=
  (Ideil.Lang.LeanDecl.head? line).map fun (kw, n?) => n?.getD kw

/-- The name of the declaration to which a hit on `line` belongs. This is the nearest line that
declares a name, at or above it (`""` when there is none). -/
def declBefore (lines : Array String) (line : Nat) : String := Id.run do
  let mut i := min line (lines.size - 1)
  if lines.isEmpty then return ""
  let mut fuel := lines.size + 1
  while fuel > 0 do
    fuel := fuel - 1
    if let some n := declName? lines[i]! then return n
    if i == 0 then break
    i := i - 1
  return ""

/-- A row: `? <rel>:<line>:<col>  <decl>` (with `note` at the end when it is given). -/
def rowText (rel : String) (line col : Nat) (decl : String) (note : String := "") : String :=
  let d := if decl.isEmpty then "" else s!"  {decl}"
  let n := if note.isEmpty then "" else s!"  {note}"
  s!"? {rel}:{line + 1}:{col + 1}{d}{n}"

/-- The row of a hit in `path` (absolute), whose text is `lines`. -/
def rowOf (root : System.FilePath) (path : System.FilePath) (lines : Array String)
    (line col : Nat) : AuditRow :=
  { text := rowText (Path.relToOr path root) line col (declBefore lines line), ok := false, path,
    pos := some ⟨line, col⟩ }

/-- The rows ordered by path, then by position. -/
def sortRows (rows : Array AuditRow) : Array AuditRow :=
  rows.qsort fun a b =>
    a.path.toString < b.path.toString ||
    (a.path == b.path && decide ((a.pos.getD ⟨0, 0⟩) < (b.pos.getD ⟨0, 0⟩)))

/-- The rows of the disk hits (the scan calculated their declaration names). -/
def diskRows (root : System.FilePath) (hits : Array SorryHit) : Array AuditRow :=
  hits.map fun h =>
    { text := rowText (Path.relToOr h.path root) h.line h.col h.decl, ok := false,
      path := h.path, pos := some ⟨h.line, h.col⟩ }

/-- The open `.lean` text tabs strictly under `root` (paths resolved against `cwd`, `<…>` tabs
skipped): the absolute path and document of each. -/
def openLeanDocs (root cwd : System.FilePath) (docs : Array EditorDoc) :
    Array (System.FilePath × EditorDoc) :=
  docs.filterMap fun d =>
    if d.kind != .text || !d.doc.path.toString.endsWith ".lean" ||
      d.doc.path.toString.startsWith "<" then none else
    let abs := Path.absOf d.doc.path cwd
    if Path.isStrictlyUnder abs root then some (abs, d) else none

/-- The disk hits, with the own hits of each open buffer instead of the hits of its file. It adds
the sorry declarations of the engine with no textual hit (see the module doc). The result is sorted.
-/
def mergeSorries (root cwd : System.FilePath) (disk : Array SorryHit) (docs : Array EditorDoc) :
    Array AuditRow := Id.run do
  let opened := openLeanDocs root cwd docs
  let isOpen (p : System.FilePath) := opened.any (·.1 == p)
  let mut out := diskRows root (disk.filter (!isOpen ·.path))
  for (abs, d) in opened do
    let lines := d.buf.lines
    let hits := scanLines lines
    out := out ++ hits.map fun (l, c) => rowOf root abs lines l c
    -- the engine's `declaration uses sorry` for a declaration no textual hit falls in: the
    -- statuses' line texts must still match the buffer at the declaration's line
    if let some ds := d.declStatus then
      for x in ds.decls do
        if x.status != .sorry then continue
        if ds.text.getD x.sel.line "" != lines.getD x.sel.line "" then continue
        if hits.any fun (l, _) => x.start.line ≤ l && l ≤ x.stop.line then continue
        out := out.push
          { text := rowText (Path.relToOr abs root) x.sel.line x.sel.col x.name "(engine)",
            ok := false, path := abs, pos := some x.sel }
  return sortRows out

/-- What the Sorries tab says when it has no row. It says that the scan is still to come or runs,
or, after a scan answered, that it found none. IDEiL never says "No sorry" before a scan answered.
-/
def emptyText (scanned pending : Bool) : String :=
  if pending || !scanned then "Scanning the project's .lean files for sorry…"
  else "No sorry in the project's .lean files (Refresh or F5 scans again)"

/-- `? 4 sorries` or `? 1 sorry`. The value is `""` when nothing was found and no scan ran yet. -/
def statusItem (rows : Array AuditRow) (scanned : Bool) : String :=
  let n := rows.size
  if n == 0 && !scanned then "" else s!"? {n} {if n == 1 then "sorry" else "sorries"}"

end Sorries

end Ideil.UI
