/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Library
import Ideil.UI.PxLibrary
import Ideil.UI.RunHelp
import Ideil.UI.RunTreeOps  -- `State.dirtyUnder`: the tabs with unsaved changes in a folder
import Ideil.UI.RunWorkspace
import Ideil.UI.TrustPrompt
import Ideil.UI.RunTreeOps

/-!
# The Library tab: opening it, its buttons, the dialogs and the shell's answers

The reducer side of the Library page (`Ideil/UI/Library.lean`):

* **Help: Library** (`libraryOpen`) opens the tab (or switches to it) and asks the shell for the
  catalogue and the downloads (`AppJob.libraryScan`; answer `libraryScannedMsg`).
* **Get** opens the licence dialog (`Library.getDialog`): the licence as the item's files state
  it, the source and the revision, the size and where it goes. **Accept and Get**
  (`Command.libraryAccept`) starts the download (`AppJob.libraryFetch`); **Cancel** sends nothing,
  so a refused licence fetches nothing. **Update** and **Remove** ask first too
  (`Library.updateDialog`, `removeDialog`); both name the open tabs of the book with unsaved
  changes (`State.dirtyUnder`), as the Explorer's delete question does. One download runs at a time;
  its progress (`AppMsg.libraryProgress`) is on the item's row, with **Cancel**.
* **The download's trust**: a finished Get asks for the trust of the new folder
  (`AppJob.checkTrust`); when it is restricted the trust prompt opens for exactly its subjects
  (`State.openTrustPromptFor`), so the user's answer records it or leaves it restricted. The
  downloaded code runs only after that answer, like any other folder's.
* **Open Folder** makes the download the workspace (`State.setWorkspace`); a bundled book's
  **Open** is Help: Documentation; **Website** / **Open in Browser** open the item's page in the
  browser (`Cmd.openUrl`).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace Library

/-- The lines of **Get**'s dialog about what item `it` needs that Get does not download (none when
it needs nothing). -/
def needsLines (it : LibraryItem) : Array String :=
  if it.needs.isEmpty then #[] else
    #["", s!"Its Lean files need {it.needs}.",
      "Get does not download that: Build (F7) in the book's folder does, once you trust it."]

/-- The licence dialog of **Get** for item `it` going into the Library's folder `dir`, with what
its Lean files need that Get does not download (`LibraryItem.needs`). The selection starts on
**Cancel**, so Enter alone never accepts. -/
def getDialog (it : LibraryItem) (dir : String) : Dialog :=
  let rev := if it.ref.isEmpty then "its default branch" else it.ref
  let lic := #[s!"Licence: {it.licence}"] ++
    (if it.licenceNote.isEmpty then #[] else #[s!"  {it.licenceNote}"]) ++
    (if it.licenceUrl.isEmpty then #[] else #[s!"  {it.licenceUrl}"])
  { title := s!"Get {it.title}?",
    body := lic ++ #[s!"From: {shortUrl it.source}, {rev}",
      s!"Size: {if it.size.isEmpty then "not stated" else it.size}, into {dir}/{it.id}"] ++
      needsLines it ++ #["",
      "Accepting the licence downloads the authors' files.",
      "IDEiL runs none of their code until you trust the folder."],
    buttons := #[("Accept and Get", .run .libraryAccept), ("Cancel", .cancel)], sel := 1 }

/-- The most tab names `dirtyLine` lists; the others are counted. -/
def dirtyShown : Nat := 3

/-- The line about the open tabs `dirty` of a book that hold unsaved changes (`none` without
any): their names (at most `dirtyShown`, then a count) and that the tabs keep the changes; for
Update, that Save asks before it writes over the new copy, and for Remove (`removing`), that their
files go with the folder (the tabs stay open). -/
def dirtyLine (dirty : Array String) (removing : Bool := false) : Option String :=
  if dirty.isEmpty then none else
  let shown := ", ".intercalate (dirty.extract 0 dirtyShown).toList
  let more := if dirty.size > dirtyShown then s!" and {dirty.size - dirtyShown} more" else ""
  let (tabs, keep, files) := if dirty.size == 1 then ("tab", "keeps", "its file goes")
    else ("tabs", "keep", "their files go")
  if removing then
    some s!"Unsaved changes in {shown}{more}: the {tabs} {keep} them, but {files} with the folder."
  else
    some s!"Unsaved changes in {shown}{more}: the {tabs} {keep} them, and Save asks before it \
      writes over the new copy."

/-- The dialog of **Update** for item `it` to tag `tag`, worded by what happens to the current
copy: with a Trash (`trash`, `State.trashOn`) it goes there and can be restored; without one it is
deleted for good, which the dialog says as the Explorer's permanent delete does. The open tabs of
the book with unsaved changes (`dirty`, their names) are named (`dirtyLine`). Cancel selected. -/
def updateDialog (it : LibraryItem) (tag : String) (trash : Bool := true)
    (dirty : Array String := #[]) : Dialog :=
  { title := s!"Update {it.title}?",
    body := #[s!"IDEiL downloads {tag} from {shortUrl it.source} into a new folder."] ++
      (if trash then
        #["The current copy goes to the Trash; you can restore it from there,",
          "with any changes you made in it."]
      else
        #["The current copy, with any changes you made in it, is then permanently deleted.",
          "This action is irreversible!"]) ++
      ((dirtyLine dirty).map (#[·])).getD #[],
    buttons := #[("Update", .run .libraryAccept), ("Cancel", .cancel)], sel := 1 }

/-- The dialog of **Remove** for item `it`, in VS Code's words for a folder's delete: with a
Trash (`trash`, `State.trashOn`) **Move to Trash**, without one the permanent **Delete** (as the
Explorer's Delete…, `State.treeDeleteDialog`). The open tabs of the book with unsaved changes
(`dirty`, their names) are named as Update names them (`dirtyLine`). Cancel selected. -/
def removeDialog (it : LibraryItem) (trash : Bool := true) (dirty : Array String := #[]) :
    Dialog :=
  { title := s!"Remove {it.title}?",
    body := (if trash then
        #[s!"Are you sure you want to delete '{it.id}' and its contents?",
          "You can restore this folder from the Trash, with any changes you made in it."]
      else
        #[s!"Are you sure you want to permanently delete '{it.id}' and its contents?",
          "This action is irreversible! Any changes you made in it are lost."]) ++
      #["IDEiL also forgets that you trusted it."] ++ ((dirtyLine dirty true).map (#[·])).getD #[],
    buttons := #[(if trash then "Move to Trash" else "Delete", .run .libraryAccept),
      ("Cancel", .cancel)], sel := 1 }

/-- The first lines of the trust prompt for a finished download of `it`. -/
def trustWhy (it : LibraryItem) : Array String :=
  #[s!"{it.title} is in the Library now."]

end Library

namespace State

/-- **Help: Library**: open the Library tab, or switch to it, and read the catalogue again. -/
def openLibrary (s : State) : State × Array Cmd :=
  let s := s.refreshLibrary
  let (s, c0) := s.toGroupWith (·.kind == .library)
  let scan : Array Cmd := #[.io .libraryScan]
  match s.docs.findIdx? (·.kind == .library) with
  | some i => let (s, c) := s.switchTab i; ({ s with focus := .editor }, c0 ++ c ++ scan)
  | none =>
    let s := s.modifyDoc fun x => { x with undo := x.undo.breakGroup }
    ({ s with docs := s.docs.push (Library.doc s.library), active := s.docs.size,
              focus := .editor }, #[.docSwitched] ++ scan)

/-- Select item `i` with button `k` focused. -/
def librarySelect (s : State) (i k : Nat) : State :=
  let s := (s.setBuf (s.buf.setCursor ⟨i, 0⟩)).setAnchor none
  { s with library := { s.library with focusBtn? := some (i, k) } }

/-- Press button `k` of item `i` (`Library.actions`). -/
def libraryPress (i k : Nat) (s : State) : State × Array Cmd :=
  let s := s.librarySelect i k
  let v := s.library
  match v.scan.items[i]? with
  | none => (s, #[])
  | some it =>
  match (Library.actions v it)[k]? with
  | none => (s, #[])
  | some .get =>
    if v.busy?.isSome then s.say "Another download is running: wait for it, or Cancel it" else
    let s := { s with library := { s.library with pending? := some (it.id, .get) } }
    (s.openDialog (Library.getDialog it v.scan.dir), #[])
  | some .update =>
    if v.busy?.isSome then s.say "Another download is running: wait for it, or Cancel it" else
    match Catalogue.updateRef? it v.scan.lean with
    | none => s.say s!"{it.title} has no update for Lean {v.scan.lean}"
    | some tag =>
      let s := { s with library := { s.library with pending? := some (it.id, .update) } }
      let dirty := match v.installed? it.id with
        | some inst => s.dirtyUnder inst.path
        | none => #[]
      (s.openDialog (Library.updateDialog it tag s.trashOn dirty), #[])
  | some .remove =>
    if v.busy?.isSome then s.say "A download is running: wait for it, or Cancel it" else
    let s := { s with library := { s.library with pending? := some (it.id, .remove) } }
    let dirty := match v.installed? it.id with
      | some inst => s.dirtyUnder inst.path
      | none => #[]
    (s.openDialog (Library.removeDialog it s.trashOn dirty), #[])
  | some .cancel => (s.withMessage s!"Cancelling the download of {it.title}…",
    #[.io (.libraryCancel it.id)])
  | some .openFolder =>
    match v.installed? it.id with
    | some inst => s.setWorkspace inst.path
    | none => (s, #[])
  | some .openBook =>
    let (s, cs) := s.helpDocsAt s!"{it.id}/"
    ({ s with message := s!"Opening {it.title} (Help ▸ Documentation)" }, cs)
  | some .openPage => (s.withMessage s!"Opening {it.page} in the browser", #[.openUrl it.page])

/-- The Library dialog's accept (**Accept and Get**, **Update**, **Remove**): start what the
dialog asked about (`LibraryView.pending?`). -/
def libraryAccept (s : State) : State × Array Cmd :=
  let v := s.library
  let s := { s with library := { v with pending? := none } }
  match v.pending? with
  | none => (s, #[])
  | some (id, op) =>
  match v.item? id with
  | none => (s, #[])
  | some it =>
  if v.busy?.isSome then s.say "Another download is running: wait for it, or Cancel it" else
  let busy (s : State) : State :=
    { s with library := { s.library with busy? := some { id, op } } }
  match op with
  | .get => ((busy s).withMessage s!"Getting {it.title}…",
    #[.io (.libraryFetch it it.ref false), .redraw])
  | .update =>
    match Catalogue.updateRef? it v.scan.lean with
    | none => s.say s!"{it.title} has no update for Lean {v.scan.lean}"
    | some tag => ((busy s).withMessage s!"Updating {it.title} to {tag}…",
      #[.io (.libraryFetch it tag true), .redraw])
  | .remove =>
    match v.installed? id with
    | none => s.say s!"{it.title} is not in the Library"
    | some inst => ((busy s).withMessage s!"Removing {it.title}…",
      #[.io (.libraryRemove id inst.path), .redraw])

/-- `AppMsg.libraryScanned`: the page shows what the shell found. -/
def libraryScannedMsg (sc : LibraryScan) (s : State) : State × Array Cmd :=
  let s := { s with library := { s.library with loaded := true, scan := sc } }
  (s.refreshLibrary, #[.redraw])

/-- `AppMsg.libraryProgress`: the running download's phase on its row. -/
def libraryProgressMsg (id phase : String) (pct : Nat) (s : State) : State × Array Cmd :=
  match s.library.busy? with
  | some b =>
    if b.id != id then (s, #[]) else
    ({ s with library := { s.library with busy? := some { b with phase, pct } } }, #[.redraw])
  | none => (s, #[])

/-- `AppMsg.libraryDone`: the row shows the new state; a finished Get or Update asks for the new
folder's trust, whose answer (`libraryTrustChecked`) opens the trust prompt. -/
def libraryDoneMsg (id : String) (op : LibraryOp) (ok : Bool) (message : String)
    (inst? : Option LibraryInstalled) (s : State) : State × Array Cmd :=
  let v : LibraryView := s.library
  let v : LibraryView :=
    { v with busy? := if (v.busy?.map (·.id)) == some id then none else v.busy? }
  let others := v.scan.installed.filter fun (i : LibraryInstalled) => i.id != id
  let installed := match op, ok, inst? with
    | .remove, true, _ => others
    | _, true, some i => others.push i
    | _, _, _ => v.scan.installed
  let v := { v with scan := { v.scan with installed } }
  let title := ((v.item? id).map (·.title)).getD id
  let message := match op, ok with
    | .remove, true => s!"Removed {title} from the Library ({message})"
    | .remove, false => s!"{title} was not removed: {message}"
    | _, _ => message
  let s := { s with library := v }.withMessage message
  match op, ok, inst? with
  | .get, true, some i | .update, true, some i =>
    if i.trust == .restricted then
      ({ s with library := { s.library with trustAsk := i.path } },
        #[.io (.checkTrust i.path false), .redraw])
    else (s, #[.redraw])
  | _, _, _ => (s, #[.redraw])

/-- The answer of the trust check a finished Get asked for (`LibraryView.trustAsk`): the trust
prompt for the new folder's restricted subjects. `none`: the answer is not the Library's. -/
def libraryTrustChecked (i : TrustInfo) (s : State) : Option State :=
  if s.library.trustAsk.isEmpty || i.path != s.library.trustAsk then none else
  let s := { s with library := { s.library with trustAsk := "" } }
  let it? := s.library.scan.installed.find? (·.path == i.path) |>.bind (s.library.item? ·.id)
  let why := (it?.map Library.trustWhy).getD #[]
  let ts := i.restricted
  if ts.isEmpty then some s else some (s.openTrustPromptFor ts why)

/-- After the trust prompt recorded `ps`: the Library reads its downloads' trust again. -/
def libraryAfterGrant (ps : Array String) (r : State × Array Cmd) : State × Array Cmd :=
  let (s, cs) := r
  let lib := s.library.scan.dir
  if !s.library.loaded || lib.isEmpty || !ps.any (·.startsWith (lib ++ "/")) then (s, cs)
  else (s, cs.push (.io .libraryScan))

/-- Keys of the Library tab: Left / Right move between the selected item's buttons, Enter presses
the focused one, Esc closes the tab when another one exists. `none`: the usual handling
(movement keys move the selection). -/
def libraryKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if s.focus != .editor || s.cur.kind != .library || s.overlay.isSome || s.mode != .normal then
    none else
  if m.ctrl || m.alt then none else
  match Library.selected? s with
  | none => if k == .esc && s.docs.size > 1 then some (s.closeTabNow s.active) else none
  | some i =>
  let n := match s.library.scan.items[i]? with
    | some it => (Library.actions s.library it).size
    | none => 0
  let b := Library.focusedBtn s
  match k with
  | .enter => some (s.libraryPress i b)
  | .left => some (s.librarySelect i (b - min b 1), #[.redraw])
  | .right => some (s.librarySelect i (min (b + 1) (n - min n 1)), #[.redraw])
  | .esc => if s.docs.size > 1 then some (s.closeTabNow s.active) else some (s, #[])
  | _ => none

/-- The mouse on the Library tab: a left press on a button selects its item and presses it, on
an item's rows selects it; the wheel scrolls the page and leaves the selection alone. `none`
elsewhere. -/
def libraryMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.cur.kind != .library || s.overlay.isSome || s.mode != .normal then none else
  let l := layout s
  let a := Library.area l
  -- the wheel anywhere on the pixel page (a point between its rows has no cell), as on Welcome
  let onPage := match m.kind, m.pt with
    | .wheelUp, some (x, y) | .wheelDown, some (x, y) => (PxLibrary.area? s l).any (·.contains x y)
    | _, _ => false
  if !onPage && !a.contains m.col m.row then none else
  let s := { s with focus := .editor }
  match m.kind with
  | .press =>
    if m.button != .left then none else
    match Library.buttonAt s l m.col m.row with
    | some (i, k) => some (s.libraryPress i k)
    | none =>
      match (Library.rowAt s l m.row).bind (·.item?) with
      | some i => some (s.librarySelect i 0, #[.redraw])
      | none => some (s, #[])
  | .wheelUp | .wheelDown =>
    let rs := Library.rows s.library
    let mx := rs.size - min rs.size a.h
    let sel := (Library.selected? s).getD 0
    -- with pixel chrome by points over the rows' heights (`PxLibrary.scrollH`: the page scrolls
    -- as one, its top margin with it, down to its last row at the bottom), as the Welcome page
    match PxLibrary.area? s l with
    | some r =>
      let (d, s) := s.wheelRows .library m Wheel.unitsPerPt
      let hs := PxLibrary.scrollH rs
      let (mx, mxSub) := RowScroll.maxOf hs rs.size r.h
      let (t, sub) := RowScroll.move hs mx (Library.top s a.h) (Library.subShown s a.h) d mxSub
      some ({ s with library := { s.library with top? := some (t, sel), sub } }, #[])
    | none =>
    let (d, s) := s.wheelRows .library m (s.wheelUnit (some Library.rowPt))
    let t := wheelTo (Library.top s a.h) d mx
    some ({ s with library := { s.library with top? := some (t, sel), sub := 0 } }, #[])
  | _ => some (s, #[])

end State

namespace RunLibrary

/-- The Library's commands; `none`: not ours. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .libraryOpen => some s.openLibrary
  | .libraryAccept => some s.libraryAccept
  | _ => none

end RunLibrary

end Ideil.UI
