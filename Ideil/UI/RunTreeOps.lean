/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.RunTree
import Ideil.UI.Chrome

/-!
# Explorer: New File…, New Folder…, Rename… and Delete…

The rows of the context menu of the tree (`ContextMenu.treeOps`), and the commands
`Explorer: New File…`, `New Folder…`, `Rename…` and `Delete…`. They act on the selected tree row, or
otherwise on the active file.

* The name comes from a quick-pick input prompt with a clickable accept row (`[Create]` or
  `[Rename]`). The path prompt and the URL prompt have the same rows. Its Enter is the hidden
  command `treeOpAccept`. `State.treeOp?` keeps what the prompt is for.
* Delete asks with the dialog of VS Code: `[Move to Trash] [Cancel]`, or without a Trash,
  `[Delete] [Cancel]` (`DialogAction.deletePath`, connected in `RunDialog.dialogRun`).
* A failed move to the Trash asks if IDEiL must delete permanently instead. A failed permanent
  delete offers `[Retry]`.
* Each of these dialogs starts on Cancel, so Enter and Esc delete nothing.

The shell does the file system work (`AppJob.createFile`, `createDir`, `renamePath`, `deletePath`,
`Ideil/UI/App.lean`, through `Ideil.Rt.IO`). The answers (`AppMsg.pathCreated`, `pathRenamed`,
`pathDeleted`, `treeMsg`) do these steps:

* they list the directory again, and reveal the new entry;
* they open a created file;
* they point the tabs of a renamed file (or of files under a renamed folder) to the new path;
* they close the tabs of a deleted entry.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-- What the Explorer commands act on: the selected tree row (when the tree has rows), or otherwise
the active file. The value is `none` for an untitled tab with no tree. -/
def treeTarget? (s : State) : Option (System.FilePath × Bool) :=
  match (if s.tree.root.toString.isEmpty then none else s.tree.rows[s.tree.sel]?) with
  | some r => some (r.path, r.node.isDir)
  | none =>
    if s.cur.kind != .text || s.cur.untitled || !s.doc.existed || s.doc.path.toString.isEmpty then
      none
    else some (s.absPath s.doc.path, false)

/-- The directory into which a new entry goes for target `(p, isDir)`. -/
def treeDirOf (p : System.FilePath) (isDir : Bool) : System.FilePath :=
  if isDir then p else p.parent.getD p

/-- A name typed in the prompt: `none` with its reason when it is empty or has a `/`. -/
def treeNameCheck (name : String) : Except String String :=
  let n := name.trimAscii.toString
  if n.isEmpty then .error "No name given"
  else if n.contains '/' then .error "A name cannot contain `/`"
  else if n == "." || n == ".." then .error "Not a valid name"
  else .ok n

/-!
### The inline name input (the explorer edit box of VS Code)

With pixel chrome and the side bar shown, the name prompt is drawn in the tree (`PxSide`), instead
of the centered quick input. It is on the renamed row, or on a row inserted in the folder. A new
folder goes immediately under the row of the folder, and a new file after its sub-folders. That is
where the empty placeholder of VS Code sorts.

The prompt stays the quick-pick input of the reducer (its keys, Enter, Esc). Only the presentation
and the mouse are different (`treeInlineMouse?`). The terminal and `IDEIL_PX_CHROME=off` keep the
quick input.
-/

/-- Where the inline input is. `row` is the side bar row (0 is the `sidebar.y` of the reducer).
`inserted` is a row added under the folder (the rows of the tree below it move down one). `depth` is
its tree depth. -/
structure TreeInline where
  /-- The tree operation the name is for. -/
  op : TreeOp
  /-- The side bar row of the input (0 is the `sidebar.y` of the reducer). -/
  row : Nat
  /-- True if the row is added under the folder (the rows below move down one). -/
  inserted : Bool
  /-- The tree depth of the input (its indentation). -/
  depth : Nat
  /-- True if the entry is (or will be) a folder. -/
  isDir : Bool
deriving Repr, BEq, Inhabited

/-- The place of the inline input for `op`, if the tree shows its row. Otherwise, the quick input
stays. -/
def treeInlineAt? (s : State) (op : TreeOp) : Option TreeInline := do
  let l := layout s
  if l.px.isNone || l.sidebar.isEmpty || s.tree.root.toString.isEmpty then none
  let treeH := l.sidebar.h - min l.sidebar.h (Chrome.outlineRect s l).h
  let rs := s.tree.rows
  let p := Path.normPath op.path
  let i ← rs.findIdx? fun r => Path.normPath r.path == p
  let sc := s.tree.scroll
  if i < sc then none
  match op.kind with
  | .rename =>
    if i - sc ≥ treeH then none
    let r := rs[i]!
    return { op, row := i - sc, inserted := false, depth := r.depth, isDir := r.node.isDir }
  | k =>
    let d := rs[i]!.depth
    -- a new file goes after the folder's sub-folders (and their open contents)
    let rec skip (j fuel : Nat) : Nat :=
      match fuel with
      | 0 => j
      | f + 1 =>
        match rs[j]? with
        | some r =>
          if r.depth > d + 1 || (r.depth == d + 1 && r.node.isDir) then skip (j + 1) f else j
        | none => j
    let j := if k == .newFolder then i + 1 else skip (i + 1) rs.size
    if j - sc ≥ treeH then none
    return { op, row := j - sc, inserted := true, depth := d + 1, isDir := k == .newFolder }

/-- The open inline input (the name prompt is open, and the tree shows its place). -/
def treeInline? (s : State) : Option TreeInline :=
  match s.overlay, s.treeOp? with
  | some (.quickPick q), some op =>
    match q.effMode with
    | .input _ _ => if q.inputRow?.isSome then s.treeInlineAt? op else none
    | _ => none
  | _, _ => none

/-- The `validateFileName` of VS Code for a typed name (its messages): `(message, isError)`. A
warning does not stop Enter. IDEiL also refuses a `/` inside the name (VS Code creates the folders
on the way). -/
def treeInlineMessage? (s : State) (op : TreeOp) (text : String) : Option (String × Bool) :=
  let n := (text.dropWhile (· == '\t')).toString
  if n.trimAscii.isEmpty then some ("A file or folder name must be provided.", true)
  else if n.startsWith "/" then some ("A file or folder name cannot start with a slash.", true)
  else if n.contains '/' then some ("A name cannot contain `/`.", true)
  else
    let t := n.trimAscii.toString
    let dir := if op.kind == .rename then op.path.parent.getD op.path else op.path
    let siblings := ((s.tree.node? (Path.normPath dir)).bind (·.children)).getD #[]
    let same := op.kind == .rename && some t == op.path.fileName
    if t == "." || t == ".." then
      some
        (s!"The name **{t}** is not valid as a file or folder name. \
          Please choose a different name.", true)
    else if !same && siblings.any (·.name == t) then
      some
        (s!"A file or folder **{t}** already exists at this location. \
          Please choose a different name.", true)
    else if n.trimAscii.toString != n then
      some ("Leading or trailing whitespace detected in file or folder name.", false)
    else none

/-- The message of the inline input for its current text. -/
def treeInlineMsg? (s : State) : Option (String × Bool) := do
  let ti ← s.treeInline?
  let some (.quickPick q) := s.overlay | none
  s.treeInlineMessage? ti.op q.query

/-- A press when the inline input is open. On the input, the input keeps it. In other places, this
is the blur of VS Code: commit when the name is valid, and otherwise cancel. Then the press acts,
with as its row the row of the tree that it shows. -/
inductive InlinePress where
  /-- On the input: the input keeps the press. -/
  | inside
  /-- In other places: commit (a valid name) or cancel, then the press `m` acts. -/
  | blur (commit : Bool) (m : Ideil.Term.Mouse)

/-- The open inline input, and what press `m` means for it. The value is `none` without an inline
input. -/
def treeInlineMouse? (s : State) (m : Ideil.Term.Mouse) :
    Option (QuickPickState × InlinePress) := do
  let ti ← s.treeInline?
  let some (.quickPick q) := s.overlay | none
  if m.kind != .press then none
  let sb := (layout s).sidebar
  let inSide := sb.x ≤ m.col && m.col < sb.x + sb.w && sb.y ≤ m.row && m.row < sb.y + sb.h
  if inSide && m.row == sb.y + ti.row then return (q, .inside)
  let commit := !(s.treeInlineMessage? ti.op q.query).any (·.2)
  let row := if ti.inserted && inSide && m.row > sb.y + ti.row then m.row - 1 else m.row
  return (q, .blur commit { m with row })

/-- The label of the accept row of a prompt. -/
def treeOpLabel : TreeOpKind → String
  | .newFile => "[Create]" | .newFolder => "[Create]" | .rename => "[Rename]"

/-- Opens the name prompt for `op`: a quick-pick input with the accept row. The query starts as
`query`. When it is not empty, it is selected, so typed text replaces it. -/
def treeOpPrompt (s : State) (op : TreeOp) (query : String := "") : State :=
  -- a fixed title (the box's rows must not depend on the path's length: the GUI script pins the
  -- accept row's cell); the place goes to the message line
  let title := match op.kind with
    | .newFile => "New file (Enter creates, Esc cancels)"
    | .newFolder => "New folder (Enter creates, Esc cancels)"
    | .rename => "Rename (Enter renames, Esc cancels)"
  let rel := Path.relToOr op.path s.tree.root
  let place := if rel.isEmpty then op.path.toString else rel
  let message := match op.kind with
    | .newFile => s!"New file in {place}/"
    | .newFolder => s!"New folder in {place}/"
    | .rename => s!"Rename {place}"
  -- no message for the inline input (the tree shows where)
  let message := if (s.treeInlineAt? op).isSome then s.message else message
  let s :=
    { s.openQuickPick (.input title fun _ => some .treeOpAccept) (query := query) with treeOp? :=
                                                                                         some op,
                                                                                         message }
  match s.overlay with
  | some (.quickPick q) =>
    { s with overlay := some
               (.quickPick { q with inputRow? := some (treeOpLabel op.kind) }.refresh) }
  | _ => s

/-- The name with which a New File… or New Folder… prompt starts. It is selected, so typed text
replaces it. The accept row with it is the path for the mouse only. -/
def treeNewDefault (isDir : Bool) : String := if isDir then "new-folder" else "new-file.lean"

/-- `New File…` / `New Folder…` in `dir`. -/
def treeNewPrompt (s : State) (dir : System.FilePath) (isDir : Bool) : State :=
  s.treeOpPrompt
    { kind := if isDir then .newFolder else .newFile, path := dir } (treeNewDefault isDir)

/-- `Rename…` of `p` (the prompt starts with its name). -/
def treeRenamePrompt (s : State) (p : System.FilePath) : State :=
  s.treeOpPrompt { kind := .rename, path := p } (p.fileName.getD "")

/-- True if `p` is `under`, or is below it. -/
def pathUnder (under p : System.FilePath) : Bool :=
  p == under || p.toString.startsWith (under.toString ++ "/")

/-- The names of the tabs of both editor groups that a delete of `p` closes, and that hold unsaved
changes. These are tabs of files at or below `p`. -/
def dirtyUnder (s : State) (p : System.FilePath) : Array String :=
  (s.allDocs.filter fun d =>
    d.doc.dirty && d.doc.existed && pathUnder p (Path.absOf d.doc.path s.tree.cwd)).map (·.tabName)

/-- The question of VS Code for a delete of `p` when `n` tabs under it hold unsaved changes, and its
detail. This is the form for a file, or the form for a folder with the count. -/
def dirtyDeleteText (name : String) (isDir : Bool) (n : Nat) : Array String :=
  #[if !isDir then s!"You are deleting {name} with unsaved changes. Do you want to continue?"
    else if n == 1 then
      s!"You are deleting a folder {name} with unsaved changes in 1 file. Do you want to continue?"
    else
      s!"You are deleting a folder {name} with unsaved changes in {n} files. \
        Do you want to continue?",
    "Your changes will be lost if you don't save them."]

/-- `Delete…` of `p`: the question of VS Code, `[Move to Trash] [Cancel]` with a Trash, or otherwise
the `[Delete] [Cancel]` of the permanent delete. Cancel is selected (VS Code selects the delete).

* The detail of the permanent delete is always "This action is irreversible!". This is the detail of
  VS Code for a folder. For a file, VS Code offers its Undo, which IDEiL does not have.
* A tab that the delete will close can hold unsaved changes (`dirtyUnder`). Then the question of VS
  Code about them takes the place of both (`dirtyDeleteText`), with the same buttons. As in VS Code,
  it is the only question. -/
def treeDeleteDialog (s : State) (p : System.FilePath) (isDir : Bool) : State :=
  let name := p.fileName.getD p.toString
  -- tabs under it with unsaved changes: VS Code's question about them instead (the delete closes
  -- those tabs, and their changes are lost); Cancel selected
  let dirty := s.dirtyUnder p
  if !dirty.isEmpty then
    let (label, toTrash) := if s.trashOn then ("Move to Trash", true) else ("Delete", false)
    s.openDialog
      { title := "Delete", body := dirtyDeleteText name isDir dirty.size,
        buttons := #[(label, .deletePath p toTrash), ("Cancel", .cancel)], sel := 1 }
  else
  -- with a Trash (`trashOn`), VS Code's wording and the item goes there
  -- (`Project.Tree.trash`); without one, it is deleted for good
  if s.trashOn then
    s.openDialog
      { title := "Delete",
        body :=
          #[s!"Are you sure you want to delete '{name}'\
            {if isDir then " and its contents" else ""}?",
                     s!"You can restore this {if isDir then "folder" else "file"} from the Trash."],
                   buttons := #[("Move to Trash", .deletePath p true), ("Cancel", .cancel)],
                   sel := 1 }
  else
  s.openDialog
    { title := "Delete",
      body :=
        #[s!"Are you sure you want to permanently delete '{name}'\
            {if isDir then " and its contents" else ""}?",
          "This action is irreversible!"],
      buttons := #[("Delete", .deletePath p false), ("Cancel", .cancel)], sel := 1 }

/-- The move of `p` to the Trash failed (`err`). This is the question of VS Code, if IDEiL must
delete it permanently instead: `[Delete Permanently] [Cancel]`, with Cancel selected. Nothing is
deleted without the yes. -/
def treeTrashFailedDialog (s : State) (p : System.FilePath) (err : String) : State :=
  let name := p.fileName.getD p.toString
  (s.withMessage s!"Could not move {name} to the Trash: {err}").openDialog
    { title := "Delete",
      body := #["Failed to delete using the Trash. Do you want to permanently delete instead?",
                "This action is irreversible!"],
      buttons := #[("Delete Permanently", .deletePath p false), ("Cancel", .cancel)], sel := 1 }

/-- The permanent delete of `p` failed (`err`). This is the answer of VS Code: the error and
`[Retry] [Cancel]`, with Cancel selected. Retry runs the permanent delete again. -/
def treeDeleteFailedDialog (s : State) (p : System.FilePath) (err : String) : State :=
  let name := p.fileName.getD p.toString
  (s.withMessage s!"Could not delete {name}: {err}").openDialog
    { title := "Delete", body := #[s!"Could not delete '{name}': {err}"],
      buttons := #[("Retry", .deletePath p false), ("Cancel", .cancel)], sel := 1 }

/-- Enter (or the accept row) in the name prompt: the job for the shell. -/
def treeOpAccept (s : State) : State × Array Cmd :=
  match s.treeOp?, s.pickAccepted? with
  | some op, some text =>
    -- in the inline input an invalid name keeps the input open (VS Code's Enter
    -- validates first); its message shows under it
    let invalid := (s.treeInlineAt? op).isSome && (s.treeInlineMessage? op text).any (·.2)
    if invalid then
      let s := s.treeOpPrompt op text
      match s.overlay with
      | some (.quickPick q) =>
        ({ s with overlay := some (.quickPick { q with selectAll := false }),
                  pickAccepted? := none }, #[])
      | _ => (s, #[])
    else
    let s := { s with treeOp? := none, pickAccepted? := none }
    match treeNameCheck text with
    | .error e => s.say e
    | .ok name =>
      match op.kind with
      | .newFile => (s.withMessage s!"Creating {name}…", #[.io (.createFile (op.path / name))])
      | .newFolder => (s.withMessage s!"Creating {name}/…", #[.io (.createDir (op.path / name))])
      | .rename =>
        if some name == op.path.fileName then s.say "Same name: nothing renamed" else
        let dst := (op.path.parent.getD "/") / name
        (s.withMessage s!"Renaming to {name}…", #[.io (.renamePath op.path dst)])
  | _, _ => ({ s with treeOp? := none, pickAccepted? := none }, #[])

/-- Lists `dir` again (and its parent, so that a new sibling shows), and reveals `reveal?` after the
listing arrives. -/
def treeRelist (s : State) (dir : System.FilePath) (reveal? : Option System.FilePath) :
    State × Array Cmd :=
  if s.tree.root.toString.isEmpty then (s, #[]) else
  let dir := Path.normPath dir
  let (t, ls) := s.tree.request dir
  let (t, ls) := if (t.node? dir).isSome then (t, ls) else
    -- not listed yet (a folder never expanded): its parent is
    match dir.parent with
    | some pd => let (t2, l2) := t.request (Path.normPath pd); (t2, ls ++ l2)
    | none => (t, ls)
  let t := { t with revealing := reveal? <|> t.revealing }
  let (s, c) := { s with tree := t }.withTree (t, ls)
  -- quick open's list follows (a file created / gone)
  let (s, c2) := if s.scan.isSome then s.requestScan (force := true) else (s, #[])
  (s, c ++ c2)

/-- The answers of the shell:

* a created entry: it is listed and revealed, and a file opens;
* a renamed entry: its tabs get the new path with `EditorDoc.withPath`, so no tab keeps what an
  engine said of the old name;
* a deleted entry: its tabs close. -/
def treeMsg (s : State) (m : AppMsg) : Option (State × Array Cmd) :=
  match m with
  | .pathCreated p isDir ok err =>
    if !ok then some (s.say s!"Could not create {p.fileName.getD p.toString}: {err}") else
    let (s, c) := s.treeRelist (p.parent.getD p) (some p)
    let name := p.fileName.getD p.toString
    if isDir then some (s.withMessage s!"Created folder {name}", c)
    else some (s.withMessage s!"Created {name}", c.push (.openFile p))
  | .pathRenamed src dst ok err =>
    if !ok then some (s.say s!"Could not rename {src.fileName.getD src.toString}: {err}") else
    let cwd := s.tree.cwd
    -- every tab of the file, or under the folder, in both groups
    let s := s.mapAllDocs fun d =>
      let a := Path.absOf d.doc.path cwd
      if !pathUnder src a then d else
      let np : System.FilePath := if a == src then
        dst else dst / ((a.toString.drop (src.toString.length + 1)).toString)
      let moved := d.withPath np (Document.relativeName cwd np)
      match d.savedTab with
      | none => moved
      | some t => moved.installTab (t.renamed moved.fileKey)
    let (s, c) := s.treeRelist (src.parent.getD src) none
    let (s, c2) := if dst.parent == src.parent then
      (s, #[]) else s.treeRelist (dst.parent.getD dst) none
    let s := { s with tree := { s.tree with revealing := some dst } }
    some (s.withMessage s!"Renamed to {dst.fileName.getD dst.toString}", c ++ c2 ++ #[.docSwitched])
  | .pathTrashFailed p err => some (s.treeTrashFailedDialog p err, #[])
  | .pathDeleted p ok err =>
    if !ok then some (s.treeDeleteFailedDialog p err, #[]) else
    let cwd := s.tree.cwd
    -- the focused group's tabs of the path (one by one; the last tab leaves an untitled one)
    let rec closeAll (s : State) (cs : Array Cmd) (fuel : Nat) : State × Array Cmd :=
      match fuel with
      | 0 => (s, cs)
      | n + 1 =>
        match s.docs.findIdx? fun d => d.doc.existed && pathUnder p (Path.absOf d.doc.path cwd) with
        | some i => let (s', c) := s.closeTabNow i; closeAll s' (cs ++ c) n
        | none => (s, cs)
    let (s, c0) := closeAll s #[] (s.docs.size + 1)
    -- the other group's tabs too (a group left empty keeps an untitled tab)
    let s := match s.other? with
      | some g =>
        let kept := g.docs.filter fun (d : EditorDoc) =>
          !(d.doc.existed && pathUnder p (Path.absOf d.doc.path cwd))
        let kept := if kept.isEmpty then #[({} : EditorDoc)] else kept
        { s with other? := some { docs := kept, active := min g.active (kept.size - 1) } }
      | none => s
    let (s, c) := s.treeRelist (p.parent.getD p) none
    let name := p.fileName.getD p.toString
    some
      (s.withMessage
        (if err == "trash" then s!"Moved {name} to the Trash" else s!"Deleted {name}"), c0 ++ c)
  | _ => none

end State

namespace RunTreeOps

/-- The Explorer commands, or `none` for the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  let target := s.treeTarget?
  let noTarget : State × Array Cmd := s.say "No file or folder selected (open a folder, or a file)"
  match c with
  | .treeNewFile => some (match target with
      | some (p, d) => (s.treeNewPrompt (State.treeDirOf p d) false, #[])
      | none =>
        if s.tree.root.toString.isEmpty then noTarget else (s.treeNewPrompt s.tree.root false, #[]))
  | .treeNewFolder => some (match target with
      | some (p, d) => (s.treeNewPrompt (State.treeDirOf p d) true, #[])
      | none =>
        if s.tree.root.toString.isEmpty then noTarget else (s.treeNewPrompt s.tree.root true, #[]))
  | .treeRename => some (match target with
      | some (p, _) =>
        if p == s.tree.root then
          s.say "The workspace folder cannot be renamed here" else (s.treeRenamePrompt p, #[])
      | none => noTarget)
  | .treeDelete => some (match target with
      | some (p, d) =>
        if p == s.tree.root then
          s.say "The workspace folder cannot be deleted here" else (s.treeDeleteDialog p d, #[])
      | none => noTarget)
  | .treeOpAccept => some s.treeOpAccept
  | _ => none

end RunTreeOps

end Ideil.UI
