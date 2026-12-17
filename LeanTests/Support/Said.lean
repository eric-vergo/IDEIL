/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build
import Ideil.UI.State.Engine

/-!
# What an engine says of a tab, for tests of the tabs' marks

The tabs derive their marks from the board of the engines' statements (`State.board`), which only
the engine bridge makes. A test of the derivation alone, with no bridge, states what an engine
says of a tab with `said`, and applies a report as the bridge would have recorded it with
`report`.
-/

namespace LeanTests.Support

open Ideil.UI

/-- `s` with every tab given its identity and the board saying `v` of the tab that names its file
`path` (in place of what it said of that path): `Scene.Build.said`, the product's own way to
state a sample tab's verdict. -/
def said (s : State) (path : System.FilePath) (v : DocVerdict) : State :=
  Ideil.UI.Scene.Build.said s path v

/-- `s` with the board saying `f d v` of tab `i` of the focused group, where `d` is that tab and
`v` what the board said of it. -/
def saidAt (s : State) (i : Nat) (f : EditorDoc → DocVerdict → DocVerdict) : State :=
  let s := s.withUids
  match s.docs[i]? with
  | some d =>
    let rows := s.board.toRows.filter (·.path != d.doc.path.toString)
    let row : Board.Row :=
      { path := d.doc.path.toString, uid := d.uid, verdict := f d (s.verdictOf d) }
    { s with board := Board.ofRows (rows.push row) }
  | none => s

/-- `s` with the board saying `f d v` of the active tab (`saidAt`). -/
def saidActive (s : State) (f : EditorDoc → DocVerdict → DocVerdict) : State :=
  saidAt s s.active f

/-- `s` with the text of each tab of the focused group read from its file. A second checker's
acceptance shows only for a tab whose text is an acknowledged read or save of its file
(`EditorDoc.checkSource?`). -/
def acknowledged (s : State) : State :=
  { s with docs := s.docs.map fun d => d.readText d.buf.toString }

/-- `s` after the report `u`: the engine and re-check items it carries are recorded for
the tab it names (the active one without a path) as the engine bridge records them
(`DocVerdict.record`, at the generation the report names), then the report is applied
(`State.applyEngineUpdate`). -/
def report (s : State) (u : EngineUpdate) : State :=
  let s := s.withUids
  let about := u.path.getD s.doc.path
  let s := if u.engineRun.isNone && u.checkRun.isNone then s else
    match s.allDocs.find? (fun d => d.doc.path == about && d.kind == .text) with
    | some d =>
      said s about ((s.verdictOf d).record u.gen d.editGen u.engineRun u.checkRun u.run)
    | none => s
  s.applyEngineUpdate u

end LeanTests.Support

/-- `s` after the report `u`, recorded as the engine bridge records it
(`LeanTests.Support.report`). -/
def Ideil.UI.State.reported (s : Ideil.UI.State) (u : Ideil.UI.EngineUpdate) : Ideil.UI.State :=
  LeanTests.Support.report s u
