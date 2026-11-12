/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Access

/-!
# Editor groups and tab names

The split editor's two groups (the focused one in `State.docs` and `State.active`, the other in
`State.other?`): `isSplit`, `allDocs`, `swapped`, `focusGroup`, `mapAllDocs`, `toGroupWith`,
`dropFocusedGroup`, `inactiveLook`; and what names a tab: `EditorDoc.tabName`,
`EditorDoc.withLang`, `EditorDoc.isBlank`, `anyDirty` and the window `title`.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-! ### Editor groups -/

/-- Two editor groups are open. -/
def isSplit (s : State) : Bool := s.other?.isSome

/-- Every open tab: the focused group's, then the other group's. -/
def allDocs (s : State) : Array EditorDoc := s.docs ++ ((s.other?.map (·.docs)).getD #[])

/-- The other group focused, everything else the same (the identity without a split). -/
def swapped (s : State) : State :=
  match s.other? with
  | none => s
  | some g => { s with docs := g.docs, active := g.active,
                       other? := some { docs := s.docs, active := s.active,
                                        tabScrollPx? := s.tabScrollPx? },
                       activeGroup := 1 - s.activeGroup, tabScrollPx? := g.tabScrollPx? }

/-- The other group's active tab. -/
def otherCur? (s : State) : Option EditorDoc := s.other?.map fun g => g.docs.getD g.active default

/-- Focus group `g` (0 left, 1 right): the groups swap, the engine follows (`.docSwitched`). -/
def focusGroup (s : State) (g : Nat) : State × Array Cmd :=
  if !s.isSplit || g == s.activeGroup then ({ s with focus := .editor }, #[]) else
  let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
  ({ s.swapped with focus := .editor, hover? := none, completion? := none,
                     completionPending? := none },
   #[.docSwitched])

/-- `f` on every open tab of both groups. -/
def mapAllDocs (s : State) (f : EditorDoc → EditorDoc) : State :=
  { s with docs := s.docs.map f, other? := s.other?.map fun g => { g with docs := g.docs.map f } }

/-- When no tab of the focused group satisfies `p` and one of the other group does, focus that
group with that tab active (the same file is never open in both groups). -/
def toGroupWith (s : State) (p : EditorDoc → Bool) : State × Array Cmd :=
  if s.docs.any p then (s, #[]) else
  match s.other? with
  | none => (s, #[])
  | some g =>
    match g.docs.findIdx? p with
    | none => (s, #[])
    | some i =>
      let (s, c) := s.focusGroup (1 - s.activeGroup)
      ({ s with active := i }, c)

/-- The other group becomes the only one (the focused group's last tab closed). -/
def dropFocusedGroup (s : State) : State :=
  match s.other? with
  | none => s
  | some g => { s with docs := g.docs, active := min g.active (g.docs.size - 1), other? := none,
                       activeGroup := 0, splitDropHover := false }

/-- How the inactive group is drawn: through the real draw functions on the swapped state,
with nothing that looks focused (no current-line background, no popups, no drag). -/
def inactiveLook (s : State) : State :=
  let s := s.swapped
  { s with theme := { s.theme with currentLineBg := .default }, focus := .sidebar, hover? := none,
           completion? := none, drag := none, drawingOther := true }

/-- A blank untitled tab (a new split group's placeholder; a file opened there replaces it). -/
def _root_.Ideil.UI.EditorDoc.isBlank (d : EditorDoc) : Bool :=
  d.untitled && !d.doc.dirty && d.buf.lineCount == 1 && d.buf.getLine 0 == ""

/-- Any open document has unsaved changes. -/
def anyDirty (s : State) : Bool := s.allDocs.any (·.doc.dirty)

/-- The tab's language from its path (`Lang.ofPath`). -/
def _root_.Ideil.UI.EditorDoc.withLang (d : EditorDoc) : EditorDoc :=
  { d with lang := Ideil.Lang.Lang.ofPath d.doc.path }

/-- Short name of a document for tabs and the title: the file name. -/
def _root_.Ideil.UI.EditorDoc.tabName (d : EditorDoc) : String :=
  (System.FilePath.mk d.doc.displayName).fileName.getD d.doc.displayName

/-- The terminal's title: `IDEiL - name*` (the macOS app's window title is `IdeilGui.guiTitle`,
`name • — IDEiL`). -/
def title (s : State) : String :=
  let star := if s.doc.dirty then "*" else ""
  "IDEiL - " ++ s.cur.tabName ++ star

end State

end Ideil.UI
