/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunTree
import Ideil.UI.LibraryState

/-!
# The Library tab

**Help: Library** opens a read-only tab of kind `DocKind.library` with the label `Library`. It
shows the Lean books and games of the catalog (`Ideil.UI.LibraryState`), grouped under their
headings. Each item has these parts:

* its title and its authors;
* for an item that IDEiL downloads or bundles: its license and size, where it comes from, and what
  IDEiL has of it. A link-only item has its link alone (`facts`, `status`);
* its buttons (`actions`).

The buttons are these:

* an item that IDEiL can download (`LibraryKind.get`). It shows **Get** while it is not in the
  Library, then **Open Folder**, **Update** and **Remove**. It shows **Cancel** while a download
  runs;
* a bundled book (`included`): **Open** (Help: Documentation);
* each item with a web page: **Website**, or **Open in Browser** for a link-only item.

Only a `get` item has **Get**, for any value of the other fields of the catalog (`actions`).

The buffer of the tab holds one line for each item, so Up, Down, PgUp and PgDn move the selection
(as on the Welcome tab). Left and Right move between the buttons of the selected item. Enter
presses the focused button, and Esc closes the tab.

The cell drawing (`draw`) is the full editor area. Each item is a title row (selectable, with its
buttons at the right) and three dim rows under it. The pixel page of the GUI is
`Ideil/UI/PxLibrary.lean`. The reducer side (open, keys, mouse, the dialogs, the answers) is
`Ideil/UI/RunLibrary.lean`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace Library

/-- A button of an item. -/
inductive Action where
  /-- **Get**: the license dialog, then the download. -/
  | get
  /-- **Update**: to the tag of the toolchain of IDEiL. -/
  | update
  /-- **Remove**: moves the folder to the Trash. -/
  | remove
  /-- **Cancel**: stops the download that runs. -/
  | cancel
  /-- **Open Folder**: opens the downloaded folder as the workspace. -/
  | openFolder
  /-- **Open**: opens a bundled book (Help: Documentation). -/
  | openBook
  /-- Opens the web page of the item in the browser (**Website**, or **Open in Browser** for a
link). -/
  | openPage
deriving Repr, BEq, DecidableEq, Inhabited

/-- The label of button `a` of an item of kind `k`. -/
def Action.label (k : LibraryKind) : Action → String
  | .get => "Get"
  | .update => "Update"
  | .remove => "Remove"
  | .cancel => "Cancel"
  | .openFolder => "Open Folder"
  | .openBook => "Open"
  | .openPage => if k == .get || k == .included then "Website" else "Open in Browser"

/-- The buttons of item `it` in view `v`, from left to right. The first is what Enter presses. A
`get` item has **Get** only while it is not downloaded and nothing else runs on it. All other kinds
never have it. -/
def actions (v : LibraryView) (it : LibraryItem) : Array Action :=
  let page : Array Action := if it.page.isEmpty then #[] else #[.openPage]
  match it.kind with
  | .get =>
    if (v.busy?.map (·.id)) == some it.id then #[.cancel]
    else match v.installed? it.id with
      | some _ =>
        #[.openFolder] ++ (if v.canFetch && !it.updateTag.isEmpty then #[.update] else #[]) ++
          (if v.canFetch then #[.remove] else #[]) ++ page
      | none => (if v.canFetch then #[.get] else #[]) ++ page
  | .included => (if v.scan.books.contains it.id then #[.openBook] else #[]) ++ page
  | .link => page

/-- One drawn row of the page. -/
inductive Row where
  /-- The title of the page. -/
  | title
  /-- A dimmed note (the subtitle, where downloads go, a problem of the catalog, the hint). -/
  | note (t : String)
  /-- An empty row. -/
  | blank
  /-- A group heading (`Books`, `Games`). -/
  | header (t : String)
  /-- Item `i` of the catalog (selectable): its title and buttons. -/
  | item (i : Nat)
  /-- A dim row under item `i`. -/
  | detail (i : Nat) (t : String)
deriving Repr, BEq, Inhabited

/-- The row height of the pixel page in points (`Ideil.UI.PxLibrary`), the unit of the wheel on it.
-/
def rowPt : Nat := 22

/-- The title of the page. -/
def heading : String := "Lean books (community)"

/-- The subtitle of the page. -/
def subtitle : String :=
  "Books and games from their authors. IDEiL downloads nothing until you press Get."

/-- The host and path of a URL, for the page (`github.com/leanprover/…`). -/
def shortUrl (u : String) : String :=
  let u := if u.startsWith "https://" then (u.drop 8).toString
    else if u.startsWith "http://" then (u.drop 7).toString else u
  let u := if u.endsWith ".git" then (u.dropEnd 4).toString else u
  if u.endsWith "/" then (u.dropEnd 1).toString else u

/-- What IDEiL has of item `it` in view `v`, for its third row. -/
def status (v : LibraryView) (it : LibraryItem) : String :=
  match it.kind with
  | .get =>
    match v.busy? with
    | some b =>
      if b.id != it.id then statusOf else
      if b.op == .remove then "Removing…" else
      if b.phase.isEmpty then s!"{b.op.doing}: connecting…" else
      s!"{b.op.doing}: {b.phase} {b.pct}%"
    | none => statusOf
  | .included =>
    if v.scan.books.contains it.id then "Included with IDEiL: Open shows it in Help ▸ Documentation"
    else "Included with IDEiL, but not in this build"
  | .link => "A link: it opens in your browser"
where
  /-- The state of a `get` item when nothing runs on it. -/
  statusOf : String :=
    match v.installed? it.id with
    | some i =>
      let tc := if i.toolchain.isEmpty then "" else s!" · {i.toolchain}"
      let tr := match i.trust with
        | .trusted => " · trusted" | .restricted => " · restricted mode" | .unchecked => ""
      s!"In the Library: {i.commit.take 7} · {Library.sizeText i.bytes}{tc}{tr}"
    | none =>
      if v.canFetch then "Not downloaded" else
        s!"Not downloaded; downloads are off ({v.scan.offWhy})"

/-- The second row of item `it`: license, size and source. For a link-only item, it is its link
alone, for any value of the other fields of the catalog. -/
def facts (it : LibraryItem) : String :=
  if it.kind == .link then shortUrl (if it.page.isEmpty then it.source else it.page) else
  let parts := #[if it.licence.isEmpty then "" else s!"Licence: {it.licence}", it.size,
    shortUrl (if it.source.isEmpty then it.page else it.source)]
  " · ".intercalate (parts.filter (!·.isEmpty)).toList

/-- The row about what item `it` needs that **Get** does not download (`LibraryItem.needs`). -/
def needsRow (it : LibraryItem) : Option String :=
  if it.needs.isEmpty || it.kind != .get then none else
    some s!"Needs {it.needs}: not part of Get; Build (F7) in its folder downloads it"

/-- Each row, from top to bottom. -/
def rows (v : LibraryView) : Array Row := Id.run do
  let mut out : Array Row := #[.title, .note subtitle]
  if !v.loaded then return out ++ #[.blank, .note "Reading the catalogue…"]
  out := out.push (.note (if v.canFetch then s!"Downloads go to {v.scan.dir}" else
    s!"Downloads are off ({v.scan.offWhy}): the links still open"))
  for e in v.scan.errors do out := out.push (.note s!"Catalogue: {e}")
  for e in v.scan.folderErrors do out := out.push (.note s!"Library folder: {e}")
  let items := v.scan.items
  let mut groups : Array String := #[]
  for it in items do if !groups.contains it.group then groups := groups.push it.group
  for g in groups do
    out := out ++ #[.blank, .header g]
    for h : i in [0:items.size] do
      let it := items[i]
      if it.group != g then continue
      out := out ++ #[.item i, .detail i (if it.authors.isEmpty then "—" else it.authors),
        .detail i (facts it)] ++ (needsRow it).toArray.map (.detail i) ++
        #[.detail i (status v it)]
  return out ++
    #[.blank, .note "Up/Down select, Left/Right choose a button, Enter presses it, Esc closes"]

/-- True if the row is the title row of an item (selectable). -/
def Row.isItem : Row → Bool
  | .item _ => true
  | _ => false

/-- The item that a row belongs to. -/
def Row.item? : Row → Option Nat
  | .item i | .detail i _ => some i
  | _ => none

/-- The document of the tab: one buffer line for each item. -/
def doc (v : LibraryView) : EditorDoc :=
  let ls := v.scan.items.map (·.title)
  { buf := Buffer.ofLines (if ls.isEmpty then #[""] else ls),
    doc := { path := "<Library>", displayName := "Library" },
    readOnly := true, kind := .library, gitHunks := some #[] }

/-- The selected item of state `s` (the cursor line, clamped). It is `none` without items. -/
def selected? (s : State) : Option Nat :=
  let n := s.library.scan.items.size
  if n == 0 || s.cur.kind != .library then none else some (min s.buf.cur.line (n - 1))

/-- The focused button of the selected item (an index into its `actions`). -/
def focusedBtn (s : State) : Nat :=
  match selected? s, s.library.focusBtn? with
  | some i, some (j, b) => if i == j then b else 0
  | _, _ => 0

/-- The area of the page: the gutter and text of the editor. -/
def area (l : Layout) : Rect := ⟨l.gutter.x, l.text.y, l.gutter.w + l.text.w, l.text.h⟩

/-- The first column of the rows, and their width (at most 100 cells). -/
def cols (a : Rect) : Nat × Nat := (a.x + min a.w 2, min 100 (a.w - min a.w 4))

/-- The row index of item `i`. -/
def rowOf (rs : Array Row) (i : Nat) : Nat := (rs.findIdx? (· == .item i)).getD 0

/-- The first row shown. It is where the wheel left it (`LibraryView.top?`) while the item selected
then stays selected. It is also there while the rows of the selected item are in that view. Else it
is 0 while the selected item and its rows fit. -/
def top (s : State) (h : Nat) : Nat :=
  let rs := rows s.library
  let r := match selected? s with | some i => rowOf rs i | none => 0
  let mx := rs.size - min rs.size h
  let follow := min (if r + 5 > h then r + 5 - h else 0) mx
  match s.library.top? with
  | some (t, i) =>
    -- with pixel chrome the wheel keeps the first row within the page's points (`RowScroll`)
    let t := if s.pxGeom.isSome then min t (rs.size - min rs.size 1) else min t mx
    if some i == selected? s || (t ≤ r && r + 4 ≤ t + h) then t else follow
  | none => follow

/-- The points by which the first row of the pixel page is scrolled out (`LibraryView.sub`). This
applies while the first row of the wheel is that of the page (`top`). Else it is 0. -/
def subShown (s : State) (h : Nat) : Nat :=
  match s.library.top? with
  | some (t, _) => if s.pxGeom.isSome && top s h == t then s.library.sub else 0
  | none => 0

/-- The buttons of item `it` on its title row: `(action, first column, width)`. They are
right-aligned to the right edge of the rows, each ` Label `, one cell apart. -/
def buttonCells (v : LibraryView) (it : LibraryItem) (a : Rect) : Array (Action × Nat × Nat) :=
  Id.run do
  let (x0, w) := cols a
  let acts := actions v it
  let widths := acts.map fun b => listWidth (b.label it.kind).toList + 2
  let total := widths.foldl (· + ·) 0 + (acts.size - min acts.size 1)
  let mut x := x0 + w - min (x0 + w) total
  let mut out := #[]
  for h : k in [0:acts.size] do
    let bw := widths.getD k 0
    out := out.push (acts[k], x, bw)
    x := x + bw + 1
  return out

/-- The row (index into `rows`) on screen row `row`. -/
def rowAt (s : State) (l : Layout) (row : Nat) : Option Row :=
  let a := area l
  if row < a.y || row ≥ a.y + a.h then none else (rows s.library)[top s a.h + (row - a.y)]?

/-- The button under cell `(col, row)`: its item, and its index in the actions of the item. -/
def buttonAt (s : State) (l : Layout) (col row : Nat) : Option (Nat × Nat) := do
  let .item i ← rowAt s l row | none
  let it ← s.library.scan.items[i]?
  let cs := buttonCells s.library it (area l)
  let k ← cs.findIdx? fun (_, x, w) => x ≤ col && col < x + w
  return (i, k)

/-- True if the cell is a click target (the pointing hand of the GUI): a button. -/
def clickable (s : State) (col row : Nat) : Bool :=
  s.cur.kind == .library && s.overlay.isNone && (buttonAt s (layout s) col row).isSome

/-- Draws the page into the area of the editor. -/
def draw (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let th := s.theme
  let a := area l
  if a.w == 0 || a.h == 0 then return scr
  let bg : Style := th.editor
  let on (st : Style) : Style := { st with bg := bg.bg }
  let mut scr := scr
  for r in [0:a.h] do scr := scr.fill (a.y + r) a.x a.w { ch := ' ', style := bg }
  let (x0, w) := cols a
  if w < 8 then return scr
  let v := s.library
  let rs := rows v
  let t0 := top s a.h
  let sel := selected? s
  let fb := focusedBtn s
  for r in [0:a.h] do
    let y := a.y + r
    let some row := rs[t0 + r]? | break
    match row with
    | .title => scr := scr.putStr y x0 heading { on th.accent with bold := true } w
    | .note t => scr := scr.putStr y x0 t (on th.dim) w
    | .blank => pure ()
    | .header t => scr := scr.putStr y x0 t (on th.header) w
    | .item i =>
      let some it := v.scan.items[i]? | continue
      let isSel := sel == some i
      let base := if isSel then th.popupSel else bg
      if isSel then scr := scr.fill y x0 w { ch := ' ', style := base }
      let cs := buttonCells v it a
      let room := match cs[0]? with | some (_, x, _) => x - min x (x0 + 3) | none => w - 2
      scr := scr.putStr y (x0 + 1) (ellipsize it.title room) { base with bold := true } room
      for h : k in [0:cs.size] do
        let (b, x, bw) := cs[k]
        let st : Style := if isSel && k == fb then { th.accent with reverse := true }
          else { base with underline := true }
        scr := scr.putStr y x s!" {b.label it.kind} " st bw
    | .detail _ t => scr := scr.putStr y (x0 + 3) (ellipsize t (w - 3)) (on th.dim) (w - 3)
  return scr

end Library

namespace State

/-- Builds the buffer of each Library tab again from the catalog (the selection is kept, clamped).
-/
def refreshLibrary (s : State) : State :=
  let d := Library.doc s.library
  { s with docs := s.docs.map fun x =>
      if x.kind != .library then x else
      let n := d.buf.lineCount
      let line := min x.buf.cur.line (n - 1)
      { x with buf := d.buf.setCursor ⟨line, 0⟩, anchor := none } }

end State

end Ideil.UI
