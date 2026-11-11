import Ideil.UI.State

/-!
# Project-wide sorry tracker: the pure side (round 4 B5)

The panel's Sorries tab lists every `sorry` of the workspace. The disk half runs on a job
(`Ideil.Project.Search.sorryHits`, `AppJob.scanSorries` → `AppMsg.sorriesScanned`) over the
`.lean` files under the root; this module holds what both sides share and what the reducer
(`Ideil/UI/RunSorries.lean`) computes from the state:

* `scanLines`: the scanner. A hit is the whole word `sorry` (the identifier characters of
  `Ideil.Core.isIdentChar` on both sides, so `sorry_lemma`, `sorryAx` and `sorry'` are not hits,
  while `.sorry` and `(sorry)` are) outside a `--` line comment, a `"…"` string literal and a
  `/- -/` block comment (nested, doc comments included; the comment state carries over lines).
* `declBefore`: the enclosing declaration's name for a hit (the nearest declaration keyword
  line at or above it), for the row text.
* `mergeSorries`: the disk hits with every open buffer's own hits in place of its file's
  (unsaved text wins; a tab just saved shows its new count at once), plus the engine's
  `UIDeclStatuses` sorry declarations that no textual hit covers (an `(engine)` row), as the
  panel's `AuditRow`s sorted by path, line and column. `sorryCount` is their number.

Rows read `? <rel>:<line>:<col>  <decl>` (1-based like the status bar); the `?` is the gutter's
sorry glyph. The jump goes to `AuditRow.pos`. See `docs/status/WP4-B5.md`.
-/

namespace Ideil.UI

open Ideil.Core

namespace Sorries

/-- The hits (`(line, col)`, 0-based) of `lines`: see the module doc for what counts. -/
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
        -- a string literal: to its closing quote (escapes skipped); an unterminated one ends the line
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
          (i == 0 || !Ideil.Core.isIdentChar cs[i - 1]!) && (i + 5 == n || !Ideil.Core.isIdentChar cs[i + 5]!) then
        out := out.push (li, i)
        i := i + 5
      else i := i + 1
  return out

/-- The declaration keywords a line may start with (after attributes and modifiers). -/
def declKeywords : List String :=
  ["theorem", "lemma", "def", "abbrev", "instance", "structure", "inductive", "class", "opaque", "axiom",
   "example", "irreducible_def"]

/-- The name a line declares (`theorem foo.bar (x : Nat)` → `foo.bar`; an anonymous `instance :
C` → `instance`, an `example` → `example`), or none when it declares nothing. -/
def declName? (line : String) : Option String := Id.run do
  let mut ws := (line.trimAscii.toString.splitOn " ").filter (!·.isEmpty)
  -- attributes `@[…]` (possibly several words) and modifiers
  let mut fuel := 20
  while fuel > 0 do
    fuel := fuel - 1
    match ws with
    | w :: rest =>
      if w.startsWith "@[" then
        let mut r := rest
        if !w.endsWith "]" then
          let mut f2 := 20
          while f2 > 0 do
            f2 := f2 - 1
            match r with
            | x :: xs => r := xs; if x.endsWith "]" then break
            | [] => break
        ws := r
      else if ["private", "protected", "noncomputable", "partial", "unsafe", "scoped", "nonrec", "public", "local"].contains w then ws := rest
      else break
    | [] => break
  match ws with
  | kw :: rest =>
    if !declKeywords.contains kw then return none
    match rest with
    | [] => return some kw
    | name :: _ =>
      let cut (s : String) (sep : String) : String := (s.splitOn sep).headD s
      let name := cut (cut (cut (cut (cut name ".{") "(") "{") "[") ":"
      let name := name.trimAscii.toString
      if name.isEmpty then return some kw
      return some name
  | [] => return none

/-- The name of the declaration a hit on `line` belongs to: the nearest declaring line at or
above it (`""` when there is none). -/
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

/-- A row: `? <rel>:<line>:<col>  <decl>` (`note` appended when given). -/
def rowText (rel : String) (line col : Nat) (decl : String) (note : String := "") : String :=
  let d := if decl.isEmpty then "" else s!"  {decl}"
  let n := if note.isEmpty then "" else s!"  {note}"
  s!"? {rel}:{line + 1}:{col + 1}{d}{n}"

/-- The row of a hit in `path` (absolute) whose text is `lines`. -/
def rowOf (root : System.FilePath) (path : System.FilePath) (lines : Array String) (line col : Nat) : AuditRow :=
  { text := rowText (FileTree.relTo root path) line col (declBefore lines line), ok := false, path,
    pos := some ⟨line, col⟩ }

/-- Rows ordered by path, then position. -/
def sortRows (rows : Array AuditRow) : Array AuditRow :=
  rows.qsort fun a b =>
    a.path.toString < b.path.toString ||
    (a.path == b.path && decide ((a.pos.getD ⟨0, 0⟩) < (b.pos.getD ⟨0, 0⟩)))

/-- The rows of the disk hits (their declaration names were computed by the scan). -/
def diskRows (root : System.FilePath) (hits : Array SorryHit) : Array AuditRow :=
  hits.map fun h =>
    { text := rowText (FileTree.relTo root h.path) h.line h.col h.decl, ok := false,
      path := h.path, pos := some ⟨h.line, h.col⟩ }

/-- An open text tab inside `root`: its absolute path and buffer. -/
def openLeanDocs (root cwd : System.FilePath) (docs : Array EditorDoc) : Array (System.FilePath × EditorDoc) :=
  docs.filterMap fun d =>
    if d.kind != .text || !d.doc.path.toString.endsWith ".lean" || d.doc.path.toString.startsWith "<" then none else
    let abs := FileTree.absOf cwd d.doc.path
    if FileTree.isAncestor root abs then some (abs, d) else none

/-- The disk hits with every open buffer's own hits in place of its file's, plus the engine's
sorry declarations with no textual hit (see the module doc); sorted. -/
def mergeSorries (root cwd : System.FilePath) (disk : Array SorryHit) (docs : Array EditorDoc) : Array AuditRow := Id.run do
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
        out := out.push { text := rowText (FileTree.relTo root abs) x.sel.line x.sel.col x.name "(engine)", ok := false,
                          path := abs, pos := some x.sel }
  return sortRows out

/-- The number of rows. -/
def sorryCount (rows : Array AuditRow) : Nat := rows.size

/-- `? 4 sorries` / `? 1 sorry`; `""` when nothing was found and no scan ran yet. -/
def statusItem (rows : Array AuditRow) (scanned : Bool) : String :=
  let n := rows.size
  if n == 0 && !scanned then "" else s!"? {n} {if n == 1 then "sorry" else "sorries"}"

end Sorries

end Ideil.UI
