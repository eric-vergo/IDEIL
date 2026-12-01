/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.KeyValue
import Ideil.UI.TrustState

/-!
# The Library: its catalog, what is downloaded, and the view of the reducer

The types and pure rules of the Library page (`Ideil/UI/Library.lean`,
`Ideil/UI/RunLibrary.lean`). They are at the bottom of the UI core, so that `AppMsg`, `AppJob` and
`State` can all name them. The side of the shell (the cache folder, the fetch, Remove) is
`Ideil.Project.Library`.

**The catalog** (`LibraryItem`, `Catalogue.parse`). This is a text file that IDEiL supplies
(`mac/library/catalogue.txt`). It has one `[id]` header for each item, then `key = value` lines
(`Ideil.Core.KeyValue`), and `#` comments. Each item records its title, its authors and its web
page. An item that IDEiL downloads or bundles also records these:

* its license as its files state it;
* its source and the revision that IDEiL uses;
* its toolchain;
* its size.

The catalog is data: a change of an item is a change of a row, not of code. The kinds
(`LibraryKind`) are these:

* `get`: IDEiL can download it into the folder of the Library (**Get**, then **Update** and
  **Remove**). Only an item whose license is stated can be one. `Catalogue.parse` turns a `get`
  row without a license into a link, and reports it.
* `included`: bundled with IDEiL (built by its own Verso pipeline), with nothing to download.
* `link`: opened in the browser only. The page shows its title, its authors and the link.

Only `get` offers **Get** (`Library.actions`), for any value of the other fields.

**What is downloaded** (`LibraryInstalled`). It records these:

* the folder, the commit and the ref that IDEiL fetched;
* the own toolchain of the item (its `lean-toolchain`);
* the size on disk;
* the workspace trust of the folder when last read.

**The progress of git** (`Progress.parse`). It is the last `<phase>: <n>%` of a chunk of
`git fetch --progress` output, whose lines end in `\r` while they update.

## References

* `docs/design/library-and-books.md`.
-/

namespace Ideil.UI

open Ideil.Core

/-- What the Library can do with an item. -/
inductive LibraryKind where
  /-- Downloaded on **Get** into the folder of the Library (its license is stated and permits it).
-/
  | get
  /-- Bundled with IDEiL: there is nothing to download. -/
  | included
  /-- A link only: it opens in the browser. -/
  | link
deriving Repr, BEq, DecidableEq, Inhabited

namespace LibraryKind

/-- The kind of a `kind = …` value of the catalog. -/
def ofString? : String → Option LibraryKind
  | "get" => some .get
  | "included" => some .included
  | "link" => some .link
  | _ => none

end LibraryKind

/-- One item of the catalog (see the module docstring). -/
structure LibraryItem where
  /-- The key of the item: lower-case letters, digits and `-` (the name of the folder in the
Library). -/
  id : String
  /-- The title, as its authors give it. -/
  title : String := ""
  /-- The authors, as they name themselves. -/
  authors : String := ""
  /-- The heading under which the page lists it (`Books`, `Games`). -/
  group : String := "Books"
  /-- What the Library can do with it. -/
  kind : LibraryKind := .link
  /-- The short name of the license, as the files of the item state it (`Apache-2.0`). -/
  licence : String := ""
  /-- One line about the license (what it covers, what is not stated). -/
  licenceNote : String := ""
  /-- Where the license text is. -/
  licenceUrl : String := ""
  /-- The git repository from which IDEiL fetches a `get` item (`https://…` or, in tests,
`file://…`). -/
  source : String := ""
  /-- The web page of the item (what a link opens). -/
  page : String := ""
  /-- The revision that **Get** fetches: a tag, a branch or a commit. Empty means the default
branch. -/
  ref : String := ""
  /-- The commit at which **Get** must arrive (empty: not checked). -/
  commit : String := ""
  /-- The own toolchain of the item, as recorded in the catalog. -/
  toolchain : String := ""
  /-- The tag that **Update** fetches, with `{lean}` for the Lean version of IDEiL (`v{lean}`).
  Empty means that the item is not updated. -/
  updateTag : String := ""
  /-- The size of the download as the catalog states it (`about 70 MB`). -/
  size : String := ""
  /-- What the Lean files of the item need that **Get** does not download, with its size (`Mathlib
  v4.34.0 and its dependencies, about 8 GB on disk`). Empty means nothing. IDEiL shows it before
  Get and on the row of the item. -/
  needs : String := ""
deriving Repr, BEq, Inhabited

/-- A downloaded item, as the folder of the Library holds it. -/
structure LibraryInstalled where
  /-- The id of the item. -/
  id : String
  /-- Its folder. -/
  path : String
  /-- The commit checked out. -/
  commit : String := ""
  /-- The ref that IDEiL fetched (empty: the default branch). -/
  ref : String := ""
  /-- The toolchain that the folder names (`lean-toolchain`). It is empty when there is none. -/
  toolchain : String := ""
  /-- The size of the folder on disk, in bytes. -/
  bytes : Nat := 0
  /-- The workspace trust of the folder when it was read. -/
  trust : Trust := .unchecked
deriving Repr, BEq, Inhabited

/-- What the shell found when the page asked (`AppJob.libraryScan`). -/
structure LibraryScan where
  /-- The items of the catalog. -/
  items : Array LibraryItem := #[]
  /-- What was wrong with the catalog (the line of a row and why, or why IDEiL cannot read it).
    -/
  errors : Array String := #[]
  /-- What IDEiL cannot read in the folder of the Library: the record of a download (its folder
and why). -/
  folderErrors : Array String := #[]
  /-- The downloaded items. -/
  installed : Array LibraryInstalled := #[]
  /-- The folder of the Library (`""`: downloads are off, `IDEIL_LIBRARY=off`). -/
  dir : String := ""
  /-- Why downloads are off when `dir` is `""`: `IDEIL_LIBRARY=off`, or no settings folder
  (`Project.Library.offWhy`). -/
  offWhy : String := "IDEIL_LIBRARY=off"
  /-- The Lean version of IDEiL (`4.36.0`), for the tag of **Update**. -/
  lean : String := ""
  /-- Where IDEiL read the catalog from (`""`: IDEiL found none). -/
  catalogue : String := ""
  /-- The ids of the bundled books that this build serves in Help: Documentation
  (`Ideil.Project.Docs.servedBooks`). The **Open** of an `included` item shows its page there. -/
  books : Array String := #[]
deriving Repr, BEq, Inhabited

/-- A Library operation. -/
inductive LibraryOp where
  /-- **Get**: fetches the revision that the catalog names into a new folder. -/
  | get
  /-- **Update**: fetches the tag of the toolchain into a new folder that replaces the old one. -/
  | update
  /-- **Remove**: moves the folder to the Trash. -/
  | remove
deriving Repr, BEq, DecidableEq, Inhabited

namespace LibraryOp

/-- The verb of the operation, in messages (`Getting`, …). -/
def doing : LibraryOp → String
  | .get => "Getting"
  | .update => "Updating"
  | .remove => "Removing"

end LibraryOp

/-- A fetch that runs: the item, the operation, the phase of git and its percentage. -/
structure LibraryBusy where
  /-- The id of the item. -/
  id : String
  /-- What runs. -/
  op : LibraryOp
  /-- The phase of git (`Receiving objects`). It is `""` before the first progress line. -/
  phase : String := ""
  /-- The percentage of the phase. -/
  pct : Nat := 0
deriving Repr, BEq, Inhabited

/-- The view of the Library that the reducer has. -/
structure LibraryView where
  /-- True if the answer of the shell arrived (`AppJob.libraryScan`). -/
  loaded : Bool := false
  /-- What the shell found. -/
  scan : LibraryScan := {}
  /-- The fetch that runs (at most one). -/
  busy? : Option LibraryBusy := none
  /-- The item and operation that the open Library dialog (the license, Update, Remove) is about. -/
  pending? : Option (String × LibraryOp) := none
  /-- The folder of a finished **Get** whose trust IDEiL asked for (`AppJob.checkTrust`). `""`
  means none. Its answer opens the trust prompt for it. -/
  trustAsk : String := ""
  /-- The focused button: the item that it belongs to and its index in the `Library.actions` of the
  item. When a different item is selected, it is the first button of that item. -/
  focusBtn? : Option (Nat × Nat) := none
  /-- The first row shown, where the wheel left it, with the item selected then (`none`: follow the
  selection). -/
  top? : Option (Nat × Nat) := none
  /-- (GUI) The points of the first row shown that the wheel scrolled out above the page. It applies
  while `top?` is the first row of the page (`Library.subShown`). The value is less than the height
  of the row. -/
  sub : Nat := 0
deriving Repr, BEq, Inhabited

namespace LibraryView

/-- The downloaded copy of item `id`. -/
def installed? (v : LibraryView) (id : String) : Option LibraryInstalled :=
  v.scan.installed.find? (·.id == id)

/-- The item `id` of the catalog. -/
def item? (v : LibraryView) (id : String) : Option LibraryItem :=
  v.scan.items.find? (·.id == id)

/-- True if downloads are possible: a Library folder is set (`IDEIL_LIBRARY` is not `off`). -/
def canFetch (v : LibraryView) : Bool := !v.scan.dir.isEmpty

end LibraryView

namespace Catalogue

/-- True if `s` is an id that the Library accepts. Such an id is not empty, has lower-case ASCII
letters, digits and `-`, and does not start with `-` or `.` (it names a folder). -/
def idOk (s : String) : Bool :=
  !s.isEmpty && !s.startsWith "-" &&
    s.all fun c => (c ≥ 'a' && c ≤ 'z') || (c ≥ '0' && c ≤ '9') || c == '-'

/-- True if `s` is a ref that IDEiL can give to git as an argument. Such a ref is empty, or has
ASCII letters, digits, `.`, `_`, `/` and `-`. It does not start with `-` (an option), and has no
`..`. -/
def refOk (s : String) : Bool :=
  !s.startsWith "-" && (s.splitOn "..").length == 1 &&
    s.all fun (c : Char) =>
      c.isAlphanum && c.toNat < 128 || c == '.' || c == '_' || c == '/' || c == '-'

/-- True if `s` is a source from which the Library fetches, without spaces or control characters.
Such a source is an `https://` URL, or a `file://` URL (the local repositories of the tests). -/
def sourceOk (s : String) : Bool :=
  (s.startsWith "https://" || s.startsWith "file:///") && s.all fun (c : Char) => c.toNat > 0x20 &&
    c.toNat != 0x7f

/-- True if `s` is a web page that a link opens: `http://` or `https://`. -/
def pageOk (s : String) : Bool :=
  (s.startsWith "https://" || s.startsWith "http://") && s.all fun (c : Char) => c.toNat > 0x20

/-- Item `it` with `key = value` read (`none`: an unknown key). -/
def setField (it : LibraryItem) (key value : String) : Option LibraryItem :=
  match key with
  | "title" => some { it with title := value }
  | "authors" => some { it with authors := value }
  | "group" => some { it with group := value }
  | "kind" => (LibraryKind.ofString? value).map fun k => { it with kind := k }
  | "licence" => some { it with licence := value }
  | "licence-note" => some { it with licenceNote := value }
  | "licence-url" => some { it with licenceUrl := value }
  | "source" => some { it with source := value }
  | "page" => some { it with page := value }
  | "ref" => some { it with ref := value }
  | "commit" => some { it with commit := value }
  | "toolchain" => some { it with toolchain := value }
  | "update-tag" => some { it with updateTag := value }
  | "size" => some { it with size := value }
  | "needs" => some { it with needs := value }
  | _ => none

/-- An item as the Library uses it, with what was wrong with it. A `get` item needs a stated
license, a source and refs that git accepts, else it is a link. A link needs a web page. -/
def check (it : LibraryItem) : LibraryItem × Array String := Id.run do
  let mut errs : Array String := #[]
  let mut it := it
  if it.title.isEmpty then
    errs := errs.push s!"[{it.id}]: no title"
    it := { it with title := it.id }
  if it.kind == .get then
    let why :=
      if it.licence.isEmpty then some "no licence is stated"
      else if !sourceOk it.source then some s!"its source is not an https:// URL: {it.source}"
      else if !refOk it.ref || !refOk it.commit ||
          !refOk ("0".intercalate (it.updateTag.splitOn "{lean}")) then
        some "a ref git would not take as one"
      else none
    if let some w := why then
      errs := errs.push s!"[{it.id}]: {w}; offered as a link only"
      it := { it with kind := .link }
  if !it.page.isEmpty && !pageOk it.page then
    errs := errs.push s!"[{it.id}]: its page is not a web address"
    it := { it with page := "" }
  return (it, errs)

/-- The items of the text of a catalog, in order, and what was wrong (with line numbers). IDEiL
removes an item without a valid or unique id. It reports and ignores an unknown key or value. -/
def parse (text : String) : Array LibraryItem × Array String := Id.run do
  let ls := KeyValue.dropBom (KeyValue.lines text)
  let mut items : Array LibraryItem := #[]
  let mut errs : Array String := #[]
  let mut cur : Option LibraryItem := none
  let mut skip := false
  for h : i in [0:ls.size] do
    let l := ls[i].trimAscii.toString
    if KeyValue.isSkipped l then continue
    if l.startsWith "[" && l.endsWith "]" then
      if let some it := cur then items := items.push it
      let id := ((l.drop 1).dropEnd 1).trimAscii.toString
      if !idOk id then
        errs := errs.push s!"line {i + 1}: [{id}] is not an id (a-z, 0-9, -)"
        cur := none; skip := true
      else if items.any (·.id == id) then
        errs := errs.push s!"line {i + 1}: [{id}] is listed twice"
        cur := none; skip := true
      else cur := some { id }; skip := false
      continue
    if skip then continue
    match cur, KeyValue.splitKV? l with
    | none, _ => errs := errs.push s!"line {i + 1}: a setting before the first [id]"
    | some _, none => errs := errs.push s!"line {i + 1}: not a `key = value` line"
    | some it, some (k, v) =>
      match setField it k v with
      | some it' => cur := some it'
      | none => errs := errs.push s!"line {i + 1}: unknown setting or value `{k} = {v}`"
  if let some it := cur then items := items.push it
  let mut out : Array LibraryItem := #[]
  for it in items do
    let (it, e) := check it
    out := out.push it
    errs := errs ++ e
  return (out, errs)

/-- The tag of **Update** for item `it` for the Lean version `lean` of IDEiL (`{lean}` replaced).
It is `none` when the item has no update tag, or the result is not a ref that git takes. -/
def updateRef? (it : LibraryItem) (lean : String) : Option String :=
  if it.updateTag.isEmpty then none else
  let r := "".intercalate ((it.updateTag.splitOn "{lean}").intersperse lean)
  if refOk r && !r.isEmpty then some r else none

end Catalogue

namespace Progress

/-- The percentage of git in `s` (`45% (450/1000)` → 45), the digits before the first `%`. -/
def pctOf? (s : String) : Option Nat :=
  match s.splitOn "%" with
  | a :: _ :: _ =>
    let ds := (a.toList.reverse.takeWhile Char.isDigit).reverse
    if ds.isEmpty then none else (String.ofList ds).toNat?
  | _ => none

/-- The last `<Phase>: <n>% (` line of a chunk of `git … --progress` output. Lines end in `\r` or
`\n`, and a `remote: ` prefix is removed. It gives its phase (words of letters, which start with a
capital) and its percentage. -/
def parse (chunk : String) : Option (String × Nat) := Id.run do
  let lines := (chunk.splitOn "\n").flatMap (·.splitOn "\r")
  let mut out := none
  for l in lines do
    let l := (if l.startsWith "remote: " then (l.drop 8).toString else l).trimAscii.toString
    match l.splitOn ": " with
    | ph :: rest@(_ :: _) =>
      if ph.isEmpty || !ph.all (fun c => c.isAlpha || c == ' ') ||
        !(ph.front.isUpper) then continue
      let r := (": ".intercalate rest).trimAscii.toString
      let ds := String.ofList (r.toList.takeWhile Char.isDigit)
      if ds.isEmpty || !r.startsWith (ds ++ "% (") then continue
      if let some p := pctOf? r then out := some (ph, min p 100)
    | _ => pure ()
  return out

end Progress

/-- A size in bytes as the page shows it (`64 MB`, `512 KB`, `900 bytes`). It uses decimal units, as
Finder does. -/
def Library.sizeText (b : Nat) : String :=
  if b ≥ 1000000000 then s!"{b / 1000000000}.{b / 100000000 % 10} GB"
  else if b ≥ 1000000 then s!"{b / 1000000} MB"
  else if b ≥ 1000 then s!"{b / 1000} KB"
  else s!"{b} bytes"

end Ideil.UI
