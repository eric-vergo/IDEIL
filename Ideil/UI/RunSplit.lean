import Ideil.UI.RunCore
import Ideil.UI.RunTree

/-!
# Split editor (round 4 C4)

Two editor groups side by side. `State.docs`/`active` are always the focused group's tabs; the
other group waits in `State.other?` and `State.focusGroup` swaps the two (`State.lean`), so every
handler that works on "the tabs" keeps working on the focused group. `activeGroup` says which side
the focused group is on (0 left, 1 right); `Layout.compute` puts the focused group's rectangles in
`gutter/text/tabBar/breadcrumbs` and the other group's in `gutter2/text2/tabBar2/breadcrumbs2`.

* `splitEditor` (`View: Split Editor Right`, Ctrl-\ / Cmd-\): a right group with one blank untitled
  tab, focused; refused below `Layout.splitMinCols` editor columns. A file opened there replaces
  the blank tab (`State.openDoc`).
* `joinEditors` (Ctrl-K J): the other group's tabs after the focused group's.
* `focusGroup g` (Ctrl-1 / Ctrl-2 in the GUI, Ctrl-K 1 / Ctrl-K 2), `focusOtherGroup` (Ctrl-K O).
* `moveTabToOther i` (`View: Move Tab to Other Group`, the tab menu's `Move to Other Group`, a tab
  dragged across): the tab becomes the other group's active tab and the focus follows it; a group
  left without tabs closes (the other one is the only one).
* `openInOtherGroup d`: Markdown's "to the side" and the tab menu's `Open to the Side`.
* `splitMouse` (hook in `Update.updateCore`): a press or the wheel in the other group focuses it
  and the same event is handled again there; the border drags (double click: half); a tab pressed
  and released over the other group moves there.

The same file is never open in both groups: opening it focuses the group that has it
(`docs/decisions/WP4-C4-split.md`).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

def splitHint : String := "Open a file in this group (Ctrl-P) or drag a tab here"

/-- Editor columns now (the window without the sidebar and the infoview). -/
def editorWidth (s : State) : Nat :=
  let l := layout s
  s.cols - l.sidebar.w - l.infoview.w

/-- `some message` when the window has no room for two groups. -/
def splitRefused? (s : State) : Option String :=
  -- F-12 (QA8-103): the infoview yields to a split (`layout`), so only the sidebar counts
  let w := editorWidth (s.setShowGoals false)
  if w ≥ Layout.splitMinCols then none
  else some s!"Split needs at least {Layout.splitMinCols} editor columns (now {w})"

/-- A blank untitled tab named like File > New File's (`untitled-N.lean`, over both groups). -/
def blankTab (s : State) : EditorDoc := Id.run do
  let mut k := 1
  let all := s.allDocs
  for _ in [0:all.size + 1] do
    if all.any (·.doc.path.toString == s!"untitled-{k}.lean") then k := k + 1 else break
  -- F-3 (QA7-308): Lean, like File > New File's untitled tab (the status bar read `Plain Text`)
  return { doc := { path := s!"untitled-{k}.lean" }, untitled := true, lang := .lean }

/-- `View: Split Editor Right`: a right group with a blank tab, focused. -/
def splitEditor (s : State) : State × Array Cmd :=
  if s.isSplit then
    let (s, c) := s.focusGroup 1
    ({ s with message := "The editor is already split (two groups at most)" }, c)
  else if let some m := s.splitRefused? then ({ s with message := m }, #[]) else
  let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
  let blank := s.blankTab
  ({ s with other? := some { docs := s.docs, active := s.active }, docs := #[blank], active := 0,
            activeGroup := 1, focus := .editor, message := s.shellKey splitHint },
   #[.docSwitched])

/-- `View: Join Editors`: the other group's tabs after the focused group's (blank placeholder
tabs dropped). -/
def joinEditors (s : State) : State × Array Cmd :=
  match s.other? with
  | none => ({ s with message := "Join Editors: the editor is not split" }, #[])
  | some g =>
    let mine := s.docs.filter (!·.isBlank)
    let theirs := g.docs.filter (!·.isBlank)
    let cur := s.cur
    let docs := mine ++ theirs
    let docs := if docs.isEmpty then #[cur] else docs
    let active := (docs.findIdx? (·.doc.path == cur.doc.path)).getD 0
    ({ s with docs, active, other? := none, activeGroup := 0, splitDropHover := false, focus := .editor },
     #[.docSwitched])

/-- Focus the other group (a message without a split). -/
def focusOtherGroup (s : State) : State × Array Cmd :=
  if !s.isSplit then ({ s with message := s!"No other editor group ({s.shellKey "Ctrl-\\"} splits)" }, #[])
  else s.focusGroup (1 - s.activeGroup)

/-- Focus the first (`g = 0`) or second group. -/
def focusGroupCmd (s : State) (g : Nat) : State × Array Cmd :=
  if g == 1 && !s.isSplit then
    ({ s with message := s!"No second editor group ({s.shellKey "Ctrl-\\"} splits)" }, #[])
  else s.focusGroup g

/-- `docs` without tab `i`, and the active index after it is gone. -/
private def without (docs : Array EditorDoc) (active i : Nat) : Array EditorDoc × Nat :=
  let rest := docs.extract 0 i ++ docs.extract (i + 1) docs.size
  (rest, if i < active then active - 1 else if i == active then min i (rest.size - min rest.size 1) else active)

/-- Move tab `i` of the focused group to the other group (created when needed): it becomes the
active tab there and the focus follows it. A group left without tabs closes; without a split the
only tab leaves a blank tab behind. -/
def moveTabToOther (s : State) (i : Nat) : State × Array Cmd :=
  if i ≥ s.docs.size then (s, #[]) else
  let d := s.docs[i]!
  let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
  let msg := s!"Moved {d.tabName} to the other group"
  match s.other? with
  | none =>
    if let some m := s.splitRefused? then ({ s with message := m }, #[]) else
    let (rest, act) := without s.docs s.active i
    let rest := if rest.isEmpty then #[s.blankTab] else rest
    ({ s with docs := #[d], active := 0, other? := some { docs := rest, active := act }, activeGroup := 1,
              focus := .editor, message := msg }, #[.docSwitched])
  | some g =>
    let target := (g.docs.filter (!·.isBlank)).push d
    let (rest, act) := without s.docs s.active i
    if rest.isEmpty then
      ({ s with docs := target, active := target.size - 1, other? := none, activeGroup := 0,
                focus := .editor, message := msg }, #[.docSwitched])
    else
      ({ s with docs := target, active := target.size - 1, other? := some { docs := rest, active := act },
                activeGroup := 1 - s.activeGroup, focus := .editor, message := msg }, #[.docSwitched])

/-- Show `d` in the other group (created when needed) and focus it: a tab of the focused group
with its path moves there, one the other group has is focused, else `d` is added there. -/
def openInOtherGroup (s : State) (d : EditorDoc) : State × Array Cmd :=
  match s.docs.findIdx? (·.doc.path == d.doc.path) with
  | some i => s.moveTabToOther i
  | none =>
    match s.other? with
    | none =>
      if let some m := s.splitRefused? then ({ s with message := m }, #[]) else
      let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
      ({ s with other? := some { docs := s.docs, active := s.active }, docs := #[d], active := 0,
                activeGroup := 1, focus := .editor }, #[.docSwitched])
    | some _ =>
      let (s, c) := s.focusGroup (1 - s.activeGroup)
      match s.docs.findIdx? (·.doc.path == d.doc.path) with
      | some i => ({ s with active := i }, c)
      | none =>
        let docs := (s.docs.filter (!·.isBlank)).push d
        ({ s with docs, active := docs.size - 1 }, c ++ #[.docSwitched])

/-- Open file `p` in the other group: moved there when the focused group has it, focused when the
other group has it, else loaded there (`Cmd.openFile` into the focused other group, replacing its
blank tab). -/
def openFileInOther (s : State) (p : System.FilePath) : State × Array Cmd :=
  match s.docs.findIdx? (fun d => s.absPath d.doc.path == s.absPath p) with
  | some i => s.moveTabToOther i
  | none =>
    if s.isSplit then let (s, c) := s.focusGroup (1 - s.activeGroup); (s, c ++ #[.openFile p]) else
    let (s, c) := s.splitEditor
    if s.isSplit then ({ s with message := "" }, c ++ #[.openFile p]) else (s, c)

/-! ## Mouse -/

/-- Round 4 M2: move tab `i` to position `j` in the focused group (the active tab follows). -/
def reorderTabRaw (s : State) (i j : Nat) : State :=
  if i == j || i ≥ s.docs.size || j ≥ s.docs.size then s else
  let d := s.docs[i]!
  let rest := s.docs.extract 0 i ++ s.docs.extract (i + 1) s.docs.size
  let docs := rest.extract 0 j ++ #[d] ++ rest.extract j rest.size
  let active := if s.active == i then j
    else if i < s.active && s.active ≤ j then s.active - 1
    else if j ≤ s.active && s.active < i then s.active + 1
    else s.active
  { s with docs, active, tabFirst? := none, message := s!"Moved {d.tabName} to position {j + 1}" }

/-- The cell is over the other group (or, without a split, the right half of the text area: a tab
dropped there splits the editor). -/
def overDropTarget (s : State) (col row : Nat) : Bool :=
  let l := layout s
  if s.isSplit then
    match l.hit col row with
    | some .text2 | some .gutter2 | some .tabBar2 | some .breadcrumbs2 => true
    | _ => false
  else s.docs.size > 1 && l.text.contains col row && col ≥ l.text.x + l.text.w / 2

private def dropMessage (name : String) : String := s!"Move {name} to the other group (release)"

/-- The split editor's mouse (`again` handles the event once more, after a press or the wheel in
the other group focused it); `none`: not ours. -/
def splitMouse (s : State) (m : Mouse) (again : Option (State → State × Array Cmd)) : Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome then none else
  let l := layout s
  let other : Bool := match l.hit m.col m.row s.isGui with
    | some .text2 | some .gutter2 | some .tabBar2 | some .breadcrumbs2 => true
    | _ => false
  let refocus := fun (_ : Unit) => again.bind fun again =>
    let (s1, c1) := s.focusGroup (1 - s.activeGroup)
    let (s2, c2) := again s1
    some (s2, c1 ++ c2)
  match m.kind with
  | .press =>
    match l.hit m.col m.row s.isGui with
    | some .splitBorder =>
      if m.button != .left then none
      else if m.clicks ≥ 2 then
        some ({ s with prefs := { s.prefs with splitWidth := 0 }, drag := none }.ensureVisible, #[.redraw])
      else some ({ s with drag := some .splitBorder }, #[])
    | some .tabBar =>
      if m.button != .left || m.mods.ctrl || m.mods.shift then none else
      match s.tabAt l.tabBar.x m.col with
      | some (i, false) => let (s1, c1) := s.switchTab i; some ({ s1 with drag := some (.tab i) }, c1)
      | _ => none
    | _ => if other then refocus () else none
  | .wheelUp | .wheelDown | .wheelLeft | .wheelRight => if other then refocus () else none  -- M1: the horizontal wheel too
  | .drag =>
    match s.drag with
    | some .splitBorder =>
      let right := s.cols - l.infoview.w
      let ew := s.editorWidth
      let w := max Layout.splitMinGroup (min (right - min right m.col) (ew - min ew Layout.splitMinGroup))
      some ({ s with prefs := { s.prefs with splitWidth := w } }.ensureVisible, #[])
    | some (.tab i) =>
      let over := s.overDropTarget m.col m.row
      let name := (s.docs[i]?.map (·.tabName)).getD ""
      let message := if over then dropMessage name
        else if s.message == dropMessage name then "" else s.message
      some ({ s with splitDropHover := over, message }, #[])
    | _ => none
  | .release =>
    match s.drag with
    | some .splitBorder => some ({ s with drag := none }, #[])
    | some (.tab i) =>
      let name := (s.docs[i]?.map (·.tabName)).getD ""
      let over := s.overDropTarget m.col m.row
      let s := { s with drag := none, splitDropHover := false,
                        message := if s.message == dropMessage name then "" else s.message }
      if over then some (s.moveTabToOther i) else
      -- round 4 M2: released over another tab of its own strip: reordered there
      match (if l.tabBar.contains m.col m.row then s.tabAt l.tabBar.x m.col else none) with
      | some (j, _) => if j != i then some (s.reorderTabRaw i j, #[]) else some (s, #[])
      | none => some (s, #[])
    | _ => none


end State

namespace RunSplit

/-- The split editor's commands. -/
def handle : Command → State → Option (State × Array Cmd)
  | .splitEditor, s => some s.splitEditor
  | .joinEditors, s => some s.joinEditors
  | .focusGroup1, s => some (s.focusGroupCmd 0)
  | .focusGroup2, s => some (s.focusGroupCmd 1)
  | .focusOtherGroup, s => some s.focusOtherGroup
  | .moveTabToOther, s => some (s.moveTabToOther s.active)
  | .openToSide, s => some (s.openInOtherGroup s.cur)
  | _, _ => none

end RunSplit

end Ideil.UI
