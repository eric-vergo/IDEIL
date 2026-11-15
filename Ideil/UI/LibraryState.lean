/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.KeyValue
import Ideil.UI.TrustState

/-!
# The Library: its catalogue, what is downloaded, and the reducer's view of them

The types and pure rules of the Library page (`Ideil/UI/Library.lean`, `Ideil/UI/RunLibrary.lean`),
at the bottom of the UI core so that `AppMsg`, `AppJob` and `State` can all name them. The shell's
side (the cache folder, the fetch, Remove) is `Ideil.Project.Library`.

**The catalogue** (`LibraryItem`, `Catalogue.parse`). A text file shipped with IDEiL
(`mac/library/catalogue.txt`): one `[id]` header per item, then `key = value` lines
(`Ideil.Core.KeyValue`), `#` comments. Each item records its title and authors, its licence as
its files state it, its source and pinned revision, its toolchain and its size, so that a later
answer from an author changes a row of data, not code. The kinds (`LibraryKind`):

* `get`: IDEiL may download it into the Library's folder (**Get**, then **Update** and
  **Remove**); only an item whose licence is stated may be one (`Catalogue.parse` turns a `get`
  row without a licence into a link and reports it);
* `included`: bundled with IDEiL (built by its own Verso pipeline), nothing to download;
* `link`: opened in the browser only (no licence that allows more, or not chosen this time);
* `waiting`: a link, with the note that IDEiL waits for its author's licence answer.

Every kind but `get` offers no **Get** (`Library.actions`), whatever its other fields say.

**What is downloaded** (`LibraryInstalled`): the folder, the commit and the ref that were fetched,
the item's own toolchain (its `lean-toolchain`), the size on disk and the folder's workspace trust
when last read.

**Git's progress** (`Progress.parse`): the last `<phase>: <n>%` of a chunk of `git fetch
--progress` output, whose lines end in `\r` while they update.

## References

* `docs/PLAN-7.md` §3.6 (the licence table), `docs/decisions/WP7-LB3-library.md`.
-/

namespace Ideil.UI

open Ideil.Core

/-- What the Library may do with an item. -/
inductive LibraryKind where
  /-- Downloaded on **Get** into the Library's folder (its licence is stated and allows it). -/
  | get
  /-- Bundled with IDEiL: nothing to download. -/
  | included
  /-- A link only: it opens in the browser. -/
  | link
  /-- A link only, until its author answers about its licence. -/
  | waiting
deriving Repr, BEq, DecidableEq, Inhabited

namespace LibraryKind

/-- The kind of a catalogue `kind = …` value. -/
def ofString? : String → Option LibraryKind
  | "get" => some .get
  | "included" => some .included
  | "link" => some .link
  | "waiting" => some .waiting
  | _ => none

end LibraryKind

/-- One item of the catalogue (see the module docstring). -/
structure LibraryItem where
  /-- The item's key: lower-case letters, digits and `-` (the folder's name in the Library). -/
  id : String
  /-- The title, as its authors give it. -/
  title : String := ""
  /-- The authors, as they name themselves. -/
  authors : String := ""
  /-- The heading the page lists it under (`Books`, `Games`). -/
  group : String := "Books"
  /-- What the Library may do with it. -/
  kind : LibraryKind := .link
  /-- The licence's short name, as the item's files state it (`Apache-2.0`). -/
  licence : String := ""
  /-- One line about the licence (what it covers, what is not stated). -/
  licenceNote : String := ""
  /-- Where the licence text is. -/
  licenceUrl : String := ""
  /-- The git repository a `get` item is fetched from (`https://…` or, in tests, `file://…`). -/
  source : String := ""
  /-- The item's web page (what a link opens). -/
  page : String := ""
  /-- The revision **Get** fetches: a tag, a branch or a commit; empty: the default branch. -/
  ref : String := ""
  /-- The commit **Get** must arrive at (empty: not checked). -/
  commit : String := ""
  /-- The item's own toolchain, as recorded in the catalogue. -/
  toolchain : String := ""
  /-- The tag **Update** fetches, `{lean}` standing for IDEiL's Lean version (`v{lean}`); empty:
  the item is not updated. -/
  updateTag : String := ""
  /-- The size of the download as the catalogue states it (`about 70 MB`). -/
  size : String := ""
  /-- What the item's Lean files need that **Get** does not download, with its size (`Mathlib
  v4.34.0 and its dependencies, about 8 GB on disk`); empty: nothing. Shown before Get and on the
  item's row. -/
  needs : String := ""
  /-- A status line shown under the item (a `waiting` item's reason). -/
  note : String := ""
deriving Repr, BEq, Inhabited

/-- A downloaded item, as the Library's folder holds it. -/
structure LibraryInstalled where
  /-- The item's id. -/
  id : String
  /-- Its folder. -/
  path : String
  /-- The commit checked out. -/
  commit : String := ""
  /-- The ref that was fetched (empty: the default branch). -/
  ref : String := ""
  /-- The toolchain the folder names (`lean-toolchain`; empty: none). -/
  toolchain : String := ""
  /-- The size of the folder on disk, in bytes. -/
  bytes : Nat := 0
  /-- The folder's workspace trust when it was read. -/
  trust : Trust := .unchecked
deriving Repr, BEq, Inhabited

/-- What the shell found when the page asked (`AppJob.libraryScan`). -/
structure LibraryScan where
  /-- The catalogue's items. -/
  items : Array LibraryItem := #[]
  /-- What was wrong with the catalogue (a row's line and why, or why it could not be read). -/
  errors : Array String := #[]
  /-- What could not be read in the Library's folder: a download's record (its folder and why). -/
  folderErrors : Array String := #[]
  /-- The downloaded items. -/
  installed : Array LibraryInstalled := #[]
  /-- The Library's folder (`""`: downloads are off, `IDEIL_LIBRARY=off`). -/
  dir : String := ""
  /-- Why downloads are off when `dir` is `""`: `IDEIL_LIBRARY=off`, or no settings folder
  (`Project.Library.offWhy`). -/
  offWhy : String := "IDEIL_LIBRARY=off"
  /-- IDEiL's Lean version (`4.35.0`), for **Update**'s tag. -/
  lean : String := ""
  /-- Where the catalogue was read from (`""`: none was found). -/
  catalogue : String := ""
  /-- The ids of the bundled books this build serves in Help: Documentation
  (`Ideil.Project.Docs.servedBooks`): an `included` item's **Open** shows its page there. -/
  books : Array String := #[]
deriving Repr, BEq, Inhabited

/-- A Library operation. -/
inductive LibraryOp where
  /-- **Get**: the pinned revision into a new folder. -/
  | get
  /-- **Update**: the toolchain's tag into a fresh folder that replaces the old one. -/
  | update
  /-- **Remove**: the folder to the Trash. -/
  | remove
deriving Repr, BEq, DecidableEq, Inhabited

namespace LibraryOp

/-- The verb of the operation, in messages (`Getting`, …). -/
def doing : LibraryOp → String
  | .get => "Getting"
  | .update => "Updating"
  | .remove => "Removing"

end LibraryOp

/-- A running fetch: the item, the operation, git's phase and its percentage. -/
structure LibraryBusy where
  /-- The item's id. -/
  id : String
  /-- What runs. -/
  op : LibraryOp
  /-- Git's phase (`Receiving objects`; `""` before the first progress line). -/
  phase : String := ""
  /-- The phase's percentage. -/
  pct : Nat := 0
deriving Repr, BEq, Inhabited

/-- The reducer's view of the Library. -/
structure LibraryView where
  /-- The shell's answer arrived (`AppJob.libraryScan`). -/
  loaded : Bool := false
  /-- What the shell found. -/
  scan : LibraryScan := {}
  /-- The fetch that runs (at most one). -/
  busy? : Option LibraryBusy := none
  /-- The item and operation the open Library dialog (the licence, Update, Remove) is about. -/
  pending? : Option (String × LibraryOp) := none
  /-- The folder of a finished **Get** whose trust was asked for (`AppJob.checkTrust`); `""`:
  none. Its answer opens the trust prompt for it. -/
  trustAsk : String := ""
  /-- The focused button: the item it belongs to and its index in the item's `Library.actions`
  (another item selected: its first button). -/
  focusBtn? : Option (Nat × Nat) := none
  /-- The first row shown, where the wheel left it, with the item selected then (`none`: follow
  the selection). -/
  top? : Option (Nat × Nat) := none
  /-- (GUI) The points of the first row shown that the wheel scrolled out above the page (below
  the row's height), while `top?` is the page's first row (`Library.subShown`). -/
  sub : Nat := 0
deriving Repr, BEq, Inhabited

namespace LibraryView

/-- The downloaded copy of item `id`. -/
def installed? (v : LibraryView) (id : String) : Option LibraryInstalled :=
  v.scan.installed.find? (·.id == id)

/-- The catalogue's item `id`. -/
def item? (v : LibraryView) (id : String) : Option LibraryItem :=
  v.scan.items.find? (·.id == id)

/-- Downloads are possible: a Library folder is set (`IDEIL_LIBRARY` is not `off`). -/
def canFetch (v : LibraryView) : Bool := !v.scan.dir.isEmpty

end LibraryView

namespace Catalogue

/-- An id the Library accepts: non-empty, lower-case ASCII letters, digits and `-`, not starting
with `-` or `.` (it names a folder). -/
def idOk (s : String) : Bool :=
  !s.isEmpty && !s.startsWith "-" &&
    s.all fun c => (c ≥ 'a' && c ≤ 'z') || (c ≥ '0' && c ≤ '9') || c == '-'

/-- A ref git can be given as an argument: empty, or ASCII letters, digits, `.`, `_`, `/` and
`-`, not starting with `-` (an option) and without `..`. -/
def refOk (s : String) : Bool :=
  !s.startsWith "-" && (s.splitOn "..").length == 1 &&
    s.all fun (c : Char) =>
      c.isAlphanum && c.toNat < 128 || c == '.' || c == '_' || c == '/' || c == '-'

/-- A source the Library fetches from: an `https://` URL, or a `file://` one (the tests' local
repositories), without spaces or control characters. -/
def sourceOk (s : String) : Bool :=
  (s.startsWith "https://" || s.startsWith "file:///") && s.all fun (c : Char) => c.toNat > 0x20 &&
    c.toNat != 0x7f

/-- A web page a link opens: `http://` or `https://`. -/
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
  | "note" => some { it with note := value }
  | _ => none

/-- An item as the Library uses it, with what was wrong with it: a `get` item needs a stated
licence, a source and refs git accepts, else it is a link; a link needs a web page. -/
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

/-- The items of a catalogue's text, in order, and what was wrong (with line numbers): an item
without a valid or unique id is dropped, an unknown key or value is reported and ignored. -/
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

/-- **Update**'s tag of item `it` for IDEiL's Lean version `lean` (`{lean}` replaced); `none`
when the item has no update tag or the result is not a ref git takes. -/
def updateRef? (it : LibraryItem) (lean : String) : Option String :=
  if it.updateTag.isEmpty then none else
  let r := "".intercalate ((it.updateTag.splitOn "{lean}").intersperse lean)
  if refOk r && !r.isEmpty then some r else none

end Catalogue

namespace Progress

/-- Git's percentage in `s` (`45% (450/1000)` → 45), the digits before the first `%`. -/
def pctOf? (s : String) : Option Nat :=
  match s.splitOn "%" with
  | a :: _ :: _ =>
    let ds := (a.toList.reverse.takeWhile Char.isDigit).reverse
    if ds.isEmpty then none else (String.ofList ds).toNat?
  | _ => none

/-- The last `<Phase>: <n>% (` line of a chunk of `git … --progress` output (lines end in `\r` or
`\n`; a `remote: ` prefix is dropped): its phase (words of letters, starting with a capital) and
percentage. -/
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

/-- A size in bytes as the page shows it (`64 MB`, `512 KB`, `900 bytes`; decimal units, as
Finder). -/
def Library.sizeText (b : Nat) : String :=
  if b ≥ 1000000000 then s!"{b / 1000000000}.{b / 100000000 % 10} GB"
  else if b ≥ 1000000 then s!"{b / 1000000} MB"
  else if b ≥ 1000 then s!"{b / 1000} KB"
  else s!"{b} bytes"

end Ideil.UI
