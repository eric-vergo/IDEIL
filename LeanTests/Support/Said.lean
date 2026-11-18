/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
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
`path` (in place of what it said of that path). -/
def said (s : State) (path : System.FilePath) (v : DocVerdict) : State :=
  let s := s.withUids
  match s.allDocs.find? (·.doc.path == path) with
  | none => s
  | some d =>
    let rows := s.board.toRows.filter (·.path != path.toString)
    let row : Board.Row := { path := path.toString, uid := d.uid, verdict := v }
    { s with board := Board.ofRows (rows.push row) }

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

/-- `s` after the report `u`: the engine, kernel and re-check items it carries are recorded for
the tab it names (the active one without a path) as the engine bridge records them
(`DocVerdict.record`, at the generation the report names), then the report is applied
(`State.applyEngineUpdate`). -/
def report (s : State) (u : EngineUpdate) : State :=
  let s := s.withUids
  let about := u.path.getD s.doc.path
  let s := if u.engineRun.isNone && u.kernelRun.isNone && u.checkRun.isNone then s else
    match s.allDocs.find? (fun d => d.doc.path == about && d.kind == .text) with
    | some d =>
      said s about ((s.verdictOf d).record u.gen d.editGen u.engineRun u.kernelRun u.checkRun u.run)
    | none => s
  s.applyEngineUpdate u

end LeanTests.Support

/-- `s` after the report `u`, recorded as the engine bridge records it
(`LeanTests.Support.report`). -/
def Ideil.UI.State.reported (s : Ideil.UI.State) (u : Ideil.UI.EngineUpdate) : Ideil.UI.State :=
  LeanTests.Support.report s u
