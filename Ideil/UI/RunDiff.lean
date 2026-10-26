import Ideil.UI.RunNav
import Ideil.UI.RunTree
import Ideil.UI.RunGit

/-!
# Diff tabs and the Comparator audit: the reducer (WP3-U7)

* `openDiffDoc` opens (or refreshes) a read-only `DocKind.diff` tab whose buffer is the
  right-hand line of every row, so the cursor, `Ln N` and scrolling work as in a text tab.
  Esc closes it without a prompt (`Update.baseKey`); the engine never sees it (read-only tabs
  have none).
* "Git: Diff with HEAD" (`gitDiffHead`): `AppJob.gitShow` → `AppMsg.gitShown` (`diffMsg`) → a
  diff tab, left = HEAD, right = the buffer, titled `A.lean ⇄ HEAD`.
* "Compare: Active File with…" (`compareWith`): `compareFrom?` + quick open (files); an open tab
  is compared at once, a file from the scan through `AppJob.readFile` → `AppMsg.fileRead`.
* "Comparator: Audit Challenge vs Solution" (`comparatorAudit`): `comparatorKick` (after every
  event) opens both files, makes each one active in turn and asks for its `NavKind.audit`
  (answers cached per path and text version), then fills the Audit tab with
  `Comparator.compare` and opens the diff (left = Challenge).

See docs/decisions/WP3-U7-diff-audit.md.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- The lines of a file's text as the editor splits them. -/
def textLines (t : String) : Array String :=
  (Document.parse (Document.toLf (Document.detectCrlf t) t)).1.lines

/-- The (pseudo) path of a diff tab: unique per right-hand file and left title. -/
def diffDocPath (base : System.FilePath) (other : String) : System.FilePath :=
  ⟨s!"{base} ⇄ {other}"⟩

/-- Open diff `d` in a tab titled `title` (`A.lean ⇄ HEAD`), or refresh the diff tab with the
same `path`; it becomes active. -/
def openDiffDoc (s : State) (d : DiffData) (path : System.FilePath) (title : String)
    (msg? : Option String := none) : State × Array Cmd :=
  let n := d.changedRows
  let message := msg?.getD <|
    if d.truncated then s!"{title}: too large to align, compared line by line ({n} rows differ)"
    else if n == 0 then s!"{title}: no differences"
    else s!"{title}: {n} row{if n == 1 then "" else "s"} differ (Esc closes)"
  let doc : EditorDoc := { buf := Buffer.ofLines d.bufferLines, doc := { path, displayName := title },
                           readOnly := true, kind := .diff d, gitHunks := some #[] }
  let s := s.modifyDoc fun x => { x with undo := x.undo.breakGroup }
  let s := match s.docs.findIdx? (·.doc.path == path) with
    | some i => { s with docs := s.docs.set! i doc, active := i }
    | none => { s with docs := s.docs.push doc, active := s.docs.size }
  ({ s with focus := .editor, message }, #[.docSwitched])

/-! ## Git: Diff with HEAD -/

def gitDiffHead (s : State) : State × Array Cmd :=
  if s.cur.kind.isDiff then ({ s with message := "This tab is a diff already" }, #[]) else
  match s.gitRoot? with
  | .error e => ({ s with message := if e.startsWith "Git is off" then e else "Not in a git repository" }, #[])
  | .ok root => ({ s with message := "Reading HEAD…" }, #[.io (.gitShow root (s.absPath s.doc.path))])

/-! ## Compare: Active File with… -/

def compareTitle (name : String) : String := s!"Compare {name} with… (Enter picks, Esc cancels)"

def compareWith (s : State) : State × Array Cmd :=
  if s.cur.kind.isDiff then ({ s with message := "This tab is a diff already" }, #[]) else
  let name := s.cur.tabName
  let (s, cs) := { s with compareFrom? := some (s.absPath s.doc.path) }.openQuickOpen
  let s := match s.overlay with
    | some (.quickPick q) => { s with overlay := some (.quickPick { q with titleOverride? := some (compareTitle name) }) }
    | _ => s
  (s, cs)

/-- Diff the open file `fromPath` (left) against `right` (`rightName`, from `rightPath`). -/
def compareDiff (s : State) (fromPath : System.FilePath) (right : Array String) (rightName : String)
    (rightPath : System.FilePath) : State × Array Cmd :=
  let s := { s with compareFrom? := none }
  match s.docs.find? (fun d => s.absPath d.doc.path == fromPath) with
  | none => ({ s with message := "Compare: the first file is no longer open" }, #[])
  | some a =>
    let title := s!"{a.tabName} ⇄ {rightName}"
    s.openDiffDoc (DiffData.make a.tabName rightName a.buf.lines right) (diffDocPath fromPath rightPath.toString) title

/-- Enter in quick open while comparing: an open tab is compared at once, another file is read
first (`AppJob.readFile`); `none` when no compare is pending. -/
def compareAccept? (s0 : State) (q : QuickPickState) : Option (State × Array Cmd) :=
  match s0.compareFrom? with
  | none => none
  | some fromPath =>
    match (q.selected?.map (·.action) : Option PickAction) with
    | some (.openPath p) =>
      let p := s0.absPath p
      some ({ s0 with message := s!"Reading {p.fileName.getD p.toString}…" }, #[.io (.readFile p)])
    | some (.tab i) =>
      match s0.docs[i]? with
      | some d => some (s0.compareDiff fromPath d.buf.lines d.tabName (s0.absPath d.doc.path))
      | none => some ({ s0 with compareFrom? := none }, #[])
    | _ => some ({ s0 with compareFrom? := none }, #[])

/-! ## Comparator audit -/

/-- The Challenge / Solution pair: the active file's sibling, else the first `Challenge.lean`
of the workspace scan with a `Solution.lean` next to it. -/
def comparatorPair? (s : State) : Option (System.FilePath × System.FilePath) :=
  let p := s.absPath s.doc.path
  let name := p.fileName.getD ""
  let dir := p.parent.getD "."
  if name == "Challenge.lean" || name == "Solution.lean" then
    some (dir / "Challenge.lean", dir / "Solution.lean")
  else
    let scan := s.scan.getD #[]
    scan.findSome? fun rel =>
      let r := System.FilePath.mk rel
      if r.fileName != some "Challenge.lean" then none else
      let sib := match r.parent with
        | some d => (d / "Solution.lean").toString
        | none => "Solution.lean"
      if scan.contains sib then some (s.tree.root / rel, s.tree.root / sib) else none

/-- The engine cannot list declarations (`none`: it can). -/
def auditUnavailable? (s : State) : Option String :=
  if s.engineLabel.startsWith "external" then some Comparator.needsEngine
  else if s.engineLabel.startsWith "engine: off" then
    some "Comparator: Audit needs the embedded or supervised engine (the engine is off)"
  else none

def comparatorAudit (s : State) : State × Array Cmd :=
  match s.comparatorPair? with
  | none =>
    if s.scan.isNone && !s.tree.root.toString.isEmpty then
      let (s, cs) := s.requestScan
      ({ s with message := "Comparator: scanning the workspace for Challenge.lean / Solution.lean; run it again" }, cs)
    else ({ s with message := "Comparator: no Challenge.lean with a Solution.lean next to it" }, #[])
  | some (c, so) =>
    let r : ComparatorRun := { challenge := c, solution := so, returnTo := s.absPath s.doc.path,
                               diffOnly? := s.auditUnavailable? }
    ({ s with comparator? := some r, message := "Comparator: collecting the declarations of Challenge.lean and Solution.lean…" }, #[])

/-- The text version an audit answer is cached under. -/
def auditVersion (d : EditorDoc) : UInt64 := hash d.buf.lines

/-- Both answers are in (or no engine can give them): the Audit tab and the diff. -/
def comparatorFinish (s : State) (r : ComparatorRun)
    (res : Option (Array UIAuditDecl × Array UIAuditDecl)) : State × Array Cmd :=
  let s := { s with comparator? := none }
  let doc? (p : System.FilePath) := s.docs.find? fun d => s.absPath d.doc.path == p
  let lines (p : System.FilePath) := ((doc? p).map (·.buf.lines)).getD #[]
  let (s, msg) := match res with
    | some (a, b) =>
      let rep := Comparator.compare a b r.solution
      ({ s with panel := s.panel.setList .audit rep.rows, build := { s.build with visible := true } },
       rep.verdict)
    | none => (s, r.diffOnly?.getD "")
  -- back to the tab the audit started from, then the diff (left = Challenge) on top
  let s := match s.docs.findIdx? (fun d => s.absPath d.doc.path == r.returnTo) with
    | some i => { s with active := i }
    | none => s
  let d := DiffData.make "Challenge.lean" "Solution.lean" (lines r.challenge) (lines r.solution)
  s.openDiffDoc d (diffDocPath r.solution "Challenge.lean") "Challenge.lean ⇄ Solution.lean" (some msg)

/-- Drive a Comparator audit (after every event): open the files, make each one active in turn
and ask for its declarations, cache the answers, finish when both are in. -/
def comparatorKick (s : State) : State × Array Cmd := Id.run do
  let some r := s.comparator? | return (s, #[])
  let idx (p : System.FilePath) := s.docs.findIdx? fun d => s.absPath d.doc.path == p
  let missing := #[r.challenge, r.solution].filter fun p => (idx p).isNone
  if !missing.isEmpty then
    if r.openAsked then
      let names := ", ".intercalate (missing.map fun p => p.fileName.getD p.toString).toList
      return ({ s with comparator? := none, message := s!"Comparator: could not open {names}" }, #[])
    return ({ s with comparator? := some { r with openAsked := true } }, missing.map fun p => .openFile p)
  let ci := (idx r.challenge).getD 0
  let si := (idx r.solution).getD 0
  if r.diffOnly?.isSome then return s.comparatorFinish r none
  let cached (p : System.FilePath) (i : Nat) : Option (Array UIAuditDecl) :=
    let v := auditVersion (s.docs.getD i default)
    (s.auditCache.find? fun e => e.path == p && e.version == v).map (·.decls)
  match cached r.challenge ci, cached r.solution si with
  | some a, some b => return s.comparatorFinish r (some (a, b))
  | ca, _ =>
    let (t, ti) := if ca.isNone then (r.challenge, ci) else (r.solution, si)
    let ask (s : State) : State :=
      let s := s.navRequest .audit (auto := true)
      { s with comparator? := some { r with req? := some (t, s.navReqId) } }
    if ti != s.active then
      -- the bridge follows the switch before its next poll, so the request can go with it
      let (s', cs) := s.switchTab ti
      return (ask s', cs)
    if s.readOnly then
      return s.comparatorFinish { r with diffOnly? := some s!"Comparator: {s.cur.tabName} is read-only (no engine)" } none
    match r.req? with
    | some (p, id) =>
      if p != t then return (ask s, #[])
      match s.cur.audit with
      | some (aid, ds) =>
        if aid == id then
          if ds.isEmpty then
            if let some m := s.auditUnavailable? then
              return s.comparatorFinish { r with diffOnly? := some m } none
          let e : AuditCacheEntry := { path := t, version := auditVersion s.cur, decls := ds }
          let cache := (s.auditCache.filter (·.path != t)).push e
          return ({ s with auditCache := cache, comparator? := some { r with req? := none } }, #[])
      | none => pure ()
      -- another request took the slot (a hover, a completion): ask again
      if s.navReqId != id then return (ask s, #[])
      return (s, #[])
    | none => return (ask s, #[])

/-- The shell's answers for diff tabs; `none` for other messages. -/
def diffMsg (s : State) (m : AppMsg) : Option (State × Array Cmd) :=
  match m with
  | .gitShown p text? =>
    match s.docs.find? (fun d => s.absPath d.doc.path == p) with
    | none => some (s, #[])
    | some d =>
      match text? with
      | none => some ({ s with message := "No HEAD version of this file" }, #[])
      | some t =>
        let name := d.tabName
        some (s.openDiffDoc (DiffData.make "HEAD" name (textLines t) d.buf.lines) (diffDocPath p "HEAD")
          s!"{name} ⇄ HEAD")
  | .fileRead p text? =>
    match s.compareFrom? with
    | none => some (s, #[])
    | some fromPath =>
      match text? with
      | none => some ({ s with compareFrom? := none, message := s!"Could not read {p.fileName.getD p.toString}" }, #[])
      | some t => some (s.compareDiff fromPath (textLines t) (p.fileName.getD p.toString) p)
  | _ => none

end State

namespace RunDiff

/-- WP3-U7's commands; `none` for the rest. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .gitDiffHead => some s.gitDiffHead
  | .compareWith => some s.compareWith
  | .comparatorAudit => some s.comparatorAudit
  | _ => none

end RunDiff

end Ideil.UI
