/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebJump
import Ideil.UI.RunAutoBlueprint
import Ideil.UI.RunScaffold
import Ideil.UI.RunCodeSite

/-!
# Workspace trust: the checks, the prompt's answers, the banner's mouse

The reducer side of the trust prompt and banner (`Ideil/UI/TrustPrompt.lean`). With trust on
(`TrustView.enabled`, set by the shell at start from the trust mode, `Ideil.Project.Trust.mode`):

* **The checks** (`trustKick`, an update hook): every new workspace root (an opened folder, Open
  Recent, the folder IDEiL started in) and every new active Lean file asks the shell for its
  subjects (`AppJob.checkTrust`); the answers (`trustCheckedMsg`) fill `TrustView.root?` /
  `doc?`. There is no migration: a project of the recent list has no trust record until the user
  answers, so it is asked about on its next open like any new folder.
* **The prompt** opens from the hook as soon as a restricted subject has not been put to the
  user in this session and no other dialog or overlay is up (`State.openTrustPrompt?`).
* **Trust** (`Command.trustGrant`): the shell records the subjects (`AppJob.grantTrust`); the
  answer (`trustGrantedMsg`) checks the root and the file again, sends `Cmd.docSwitched` (the
  engine bridge's start path runs again for the active tab and opens the engine) and a git status
  (`gitKick` asks for one after a `docSwitched`), and runs a blueprint open or an extraction the
  refusal kept (`SiteState.afterTrust?`, `SiteState.extractAfterTrust`).
* **Stay restricted** (`AppJob.rememberRestricted`) remembers the choice for the subjects named;
  the answer (`restrictedRememberedMsg`) marks them remembered, so the prompt does not open for
  them by itself again (`TrustView.toAsk`); the banner stays. Esc only closes the prompt.
* **Forget Choice** (`AppJob.forgetRestricted`), in the prompt that `Workspace: Manage Trust…` or
  the banner opens for a remembered folder: the answer (`restrictedForgottenMsg`) clears the mark,
  and the next session asks again.
* `Workspace: Manage Trust…` (`trustManage`) opens the prompt for the restricted subjects; when
  everything here is trusted it shows the folder's state and the trusted folders that cover it
  (`TrustPrompt.manageDialog`), with **Stop Trusting**, as VS Code's Manage Workspace Trust can
  take trust back.
* **Stop Trusting** (`AppJob.revokeTrust`): the shell removes the records; the answer
  (`trustRevokedMsg`) puts the subjects in restricted mode at once (the banner shows, the prompt is
  not opened again by itself), stops the served site and a running build, restarts the engine
  (whose start path now refuses: the tab's engine and the folder's kept engines stop) and checks
  the root and the file again.
* **The banner's mouse** (`trustBannerMouse`): **Trust…** opens the prompt, `×` closes the banner.

With trust off nothing here runs: no check is sent, no prompt or banner is shown.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- The active tab's file when it is a Lean file the engine would elaborate (absolute; `""`
otherwise): the file a trust check is about. -/
def trustDocKey (s : State) : String :=
  if s.cur.kind != .text || !s.cur.lang.hasEngine || s.cur.isUntitled ||
    s.doc.path.toString.isEmpty then "" else (s.absPath s.doc.path).toString

/-- Update hook: a check for a new root or active Lean file; the prompt once nothing else is up. -/
def trustKick (s : State) : State × Array Cmd := Id.run do
  if !s.trust.enabled then return (s, #[])
  let mut v := s.trust
  let mut out : Array Cmd := #[]
  let root := s.tree.root.toString
  if root != v.rootAsked then
    v := { v with rootAsked := root, root? := none }
    unless root.isEmpty do out := out.push (.io (.checkTrust root false))
  let doc := s.trustDocKey
  if doc != v.docAsked then
    v := { v with docAsked := doc, doc? := none }
    unless doc.isEmpty do out := out.push (.io (.checkTrust doc true))
  let s := { s with trust := v }
  -- the prompt waits for a free screen (no dialog, menu, pick or other mode)
  if v.toAsk.isEmpty || s.overlay.isSome || s.mode != .normal then return (s, out)
  match s.openTrustPrompt? with
  | some s => return (s, out)
  | none => return (s, out)

/-- `AppMsg.trustChecked`: the answer for the root or the active file (an answer for a path no
longer asked about is dropped). -/
def trustCheckedMsg (s : State) (i : TrustInfo) : State × Array Cmd :=
  let v := s.trust
  let v := if i.path == v.rootAsked then { v with root? := some i } else v
  let v := if i.path == v.docAsked then { v with doc? := some i } else v
  ({ s with trust := v }, #[])

/-- The prompt's **Trust**: record the subjects the prompt named (`TrustView.prompting`), else the
restricted subjects of the root and the active file. -/
def trustGrant (s : State) : State × Array Cmd :=
  let ts := if s.trust.prompting.isEmpty then s.trust.restricted else s.trust.prompting
  let s := { s with trust := { s.trust with prompting := #[] } }
  let ps := ts.map (·.path)
  if ps.isEmpty then s.say "Nothing here is in restricted mode" else
  (s.withMessage s!"Trusting {TrustPrompt.names ts}…", #[.io (.grantTrust ps)])

/-- `AppMsg.trustGranted`: check again, start the engine and git, run a kept blueprint open. -/
def trustGrantedMsg (s : State) (ps : Array String) (ok : Bool) : State × Array Cmd :=
  if !ok then
    s.say "Could not record the trust: no trust file is set, it cannot be written, or the \
      folder's name holds a line break, a control character or a blank at its end"
  else
  let names := ", ".intercalate (ps.map fun p => (System.FilePath.mk p).fileName.getD p).toList
  -- the answers are asked for again (`trustKick`); until they come the subjects count as trusted
  let up (i : TrustInfo) : TrustInfo :=
    { i with subjects := i.subjects.map fun t =>
               if ps.contains t.path then { t with level := .trusted } else t }
  let v := s.trust
  let s := { s with trust := { v with root? := v.root?.map up, doc? := v.doc?.map up,
                                      rootAsked := "", docAsked := "" } }
  let msg := s!"Trusted {names}: Lean, Lake, Git and the blueprint site are on"
  -- with no settings folder the trust is this run's (`Project.Trust.sessionGrants`), said once
  let s := match s.noSettingsNote "Trust is" with
    | some (note, s) => s.withMessage s!"{msg}. {note}"
    | none => s.withMessage msg
  let cs : Array Cmd := #[.docSwitched, .redraw]
  -- Blueprint: Extract from Code, kept by its refusal
  let (s, cs) := if s.site.extractAfterTrust && !s.tree.root.toString.isEmpty then
      ({ s with site := { s.site with extractAfterTrust := false } },
        cs.push (.io (.autoBlueprint s.tree.root)))
    else (s, cs)
  -- an open of the generated site, kept by its refusal
  let (s, c) := s.codeSiteAfterTrust
  let cs := cs ++ c
  match s.site.afterTrust? with
  | some o =>
    let (s, c) := { s with site := { s.site with afterTrust? := none } }.openSite o
    (s, cs ++ c)
  | none => (s, cs)

/-- `Workspace: Manage Trust…`: the prompt for the restricted subjects. -/
def trustManage (s : State) : State × Array Cmd :=
  if !s.trust.enabled then s.say "Workspace trust is off (a test run): everything runs" else
  match s.openTrustPrompt? with
  | some s => (s, #[])
  | none =>
    let ts := s.trust.subjects
    if ts.isEmpty then s.say "Nothing here runs code of its own: there is nothing to trust" else
    if (TrustPrompt.records ts).isEmpty then s.say s!"Trusted: {TrustPrompt.names ts}" else
    ({ s.openDialog (TrustPrompt.manageDialog ts) with
       message := s!"Trusted: {TrustPrompt.names ts}" }, #[])

/-- `AppMsg.trustRevoked`: **Stop Trusting** was recorded. The subjects the records covered are in
restricted mode at once and count as asked (the banner shows; the prompt does not open by itself,
as VS Code's window after Don't Trust); the served site stops, a running build is cancelled, the
engine restarts (its start path refuses now, so the tab's engine and the folder's kept engines
stop) and the root and the file are checked again. -/
def trustRevokedMsg (s : State) (rs : Array String) (ok : Bool) : State × Array Cmd :=
  if !ok then
    s.say "Could not remove the trust: no trust file is set, or it cannot be written"
  else
  let covered (t : TrustSubject) : Bool := t.records.any rs.contains
  let down (i : TrustInfo) : TrustInfo :=
    { i with subjects := i.subjects.map fun t =>
               if covered t then { t with level := .restricted, records := #[] } else t }
  let v := s.trust
  let gone := v.subjects.filter covered |>.map (·.path)
  let s := { s with trust := { v with root? := v.root?.map down, doc? := v.doc?.map down,
                                      asked := v.asked ++ gone.filter (!v.asked.contains ·),
                                      hidden := v.hidden.filter (!gone.contains ·) } }
  let names := ", ".intercalate (gone.map fun p => (System.FilePath.mk p).fileName.getD p).toList
  let (s, site) := s.stopSite
  let build : Array Cmd := if s.build.data.running then #[.blueprint .cancelBuild] else #[]
  let again : Array Cmd :=
    (if v.rootAsked.isEmpty then #[] else #[.io (.checkTrust v.rootAsked false)]) ++
    (if v.docAsked.isEmpty then #[] else #[.io (.checkTrust v.docAsked true)])
  (s.withMessage s!"Stopped trusting {names}: restricted mode",
    site ++ build ++ #[.restartEngine] ++ again ++ #[.redraw])

/-- Mark the subjects at `ps` of the root's and the file's answers remembered (`b`) or not. -/
def markRemembered (s : State) (ps : Array String) (b : Bool) : State :=
  let up (i : TrustInfo) : TrustInfo :=
    { i with subjects := i.subjects.map fun t =>
               if ps.contains t.path && t.level == .restricted then { t with remembered := b }
               else t }
  { s with trust := { s.trust with root? := s.trust.root?.map up, doc? := s.trust.doc?.map up } }

/-- `AppMsg.restrictedRemembered`: **Stay restricted** was remembered for `ps`; on failure the
choice holds for this session only, and the message says why. -/
def restrictedRememberedMsg (s : State) (ps : Array String) (ok : Bool) : State × Array Cmd :=
  let names := ", ".intercalate (ps.map fun p => (System.FilePath.mk p).fileName.getD p).toList
  if !ok then
    s.say s!"Restricted mode stays on for {names} in this session; the choice could not be \
      remembered (no settings folder, the file cannot be written, or the folder's name holds a \
      line break, a control character or a blank at its end)"
  else
  ((s.markRemembered ps true).withMessage
    s!"Restricted mode stays on for {names}; IDEiL will not ask again \
      (Workspace: Manage Trust… changes it)", #[.redraw])

/-- `AppMsg.restrictedForgotten`: the remembered choice of `ps` was forgotten. -/
def restrictedForgottenMsg (s : State) (ps : Array String) (ok : Bool) : State × Array Cmd :=
  let names := ", ".intercalate (ps.map fun p => (System.FilePath.mk p).fileName.getD p).toList
  if !ok then s.say s!"Could not forget the choice for {names}: the file cannot be written" else
  ((s.markRemembered ps false).withMessage
    s!"Forgot Stay restricted for {names}: IDEiL asks again when the folder is opened", #[.redraw])

/-- The mouse on the banner: a left press on **Trust…** opens the prompt, on `×` closes the banner
for its subjects (this session); elsewhere on the row nothing. `none`: not on the banner. -/
def trustBannerMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  let l := layout s
  if l.banner.isEmpty || !l.banner.contains m.col m.row then none else
  if m.kind != .press || m.button != .left then some (s, #[]) else
  match Banner.hitAt l m.col m.row with
  | some .trust => some s.trustManage
  | some .close =>
    let ps := s.trust.bannerSubjects.map (·.path)
    some ({ s with trust := { s.trust with hidden := s.trust.hidden ++ ps } }.withMessage
      "Restricted mode stays on; Workspace: Manage Trust… asks again", #[.redraw])
  | none => some (s, #[])

end State

namespace RunTrust

/-- The trust commands; `none`: not ours. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .trustManage => some s.trustManage
  | .trustGrant => some s.trustGrant
  | _ => none

end RunTrust

end Ideil.UI
