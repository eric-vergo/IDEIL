/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Groups

/-!
# A Lean tab's check state

What a Lean tab says about its file's check while the status bar is hidden (`LayoutPrefs.statusBar`
off): the status bar's engine, kernel and check items and the problem counts are then not on
screen, so each tab of a Lean file carries them (and a read-only file a lock, where the bar said
`[read-only]`) (VS Code's problem decorations on tabs: the label in the error or warning colour and
the count after it, `workbench.editor.decorations.colors` and `.badges`), with the states VS Code
has no item for (checking, the kernel's verdict pending, rejected or not given, checked, stopped,
restricted) as one codicon in the same place.

A tab never shows "all good" for something the status bar would have qualified: `passed` means
elaborated without errors or warnings and every declaration accepted by a kernel (Lean's own,
inline, or a lean4lean replay that passed), and no re-check that declined or failed.

`State.tabCheck?` reads the active tab's state from what the engine reports as data
(`State.engineRun`, `kernelRun`, `checkRun`; never the labels' text), its diagnostics and its
declarations' kernel verdicts (`UIDeclStatus.kernel`); another tab's from what it kept: its
diagnostics, its progress line and its declaration statuses with their kernel verdicts.
`TabCheck.mark` is the terminal's text for it, `State.tabChecksShown` whether tabs show it.
-/

namespace Ideil.UI

open Ideil.Term

/-- A Lean tab's check state, most urgent first in `State.tabCheck?`'s order. -/
inductive TabCheck where
  /-- The file is read-only (a toolchain or package source, or IDEiL's own source: `ownSource`);
  no engine checks it (VS Code's read-only indicator, a lock). -/
  | readOnly (ownSource : Bool)
  /-- The folder is in restricted mode: the file is not checked until it is trusted. -/
  | restricted
  /-- The file's worker stopped (or failed): it is not checked until the engine restarts. -/
  | stopped
  /-- The check is running (`line?`: the 1-based line it has reached, when known). -/
  | checking (line? : Option Nat)
  /-- Checked, with `errors` errors and `warnings` warnings (`errors > 0`). -/
  | errors (errors warnings : Nat)
  /-- Elaborated without errors, but a kernel rejected it (`why`: the replay, the re-check). -/
  | kernelRejected (why : String)
  /-- Checked without errors, with `warnings` warnings (`warnings > 0`). -/
  | warnings (warnings : Nat)
  /-- Elaborated without errors or warnings; the kernel's verdict (a lean4lean replay, the
  verified re-check) is still to come. -/
  | kernelPending
  /-- Elaborated without errors or warnings, but not checked by a kernel or the re-check did not
  give its verdict (`why`: the kernel check switched off, the re-check declined or failed). -/
  | kernelNone (why : String)
  /-- Elaborated without errors or warnings and accepted by the kernel. -/
  | passed
deriving Repr, BEq, Inhabited

namespace TabCheck

/-- A count as a tab shows it: up to 99, then `99+`. -/
def countText (n : Nat) : String := if n > 99 then "99+" else toString n

/-- The terminal's mark after the tab's name: `⊘` restricted, `✗` stopped, `⟳` checking, `⊗N`
errors, `K✗` rejected by a kernel, `⚠N` warnings, `K⟳` the kernel's verdict pending, `K-` not
checked by a kernel, `✓` passed, `RO` read-only. -/
def mark : TabCheck → String
  | .readOnly _ => "RO"
  | .restricted => "⊘"
  | .stopped => "✗"
  | .checking _ => "⟳"
  | .errors e _ => "⊗" ++ countText e
  | .kernelRejected _ => "K✗"
  | .warnings w => "⚠" ++ countText w
  | .kernelPending => "K⟳"
  | .kernelNone _ => "K-"
  | .passed => "✓"

/-- Whether the state reports problems (errors, warnings or a kernel's rejection): the label
takes its colour. -/
def isProblem : TabCheck → Bool
  | .errors .. | .warnings _ | .kernelRejected _ => true
  | _ => false

/-- Whether the state is an error (errors, a kernel's rejection, a stopped worker): the error
colour. -/
def isError : TabCheck → Bool
  | .errors .. | .kernelRejected _ | .stopped => true
  | _ => false

/-- What the tab's hover and the toast of a press say about it. -/
def describe : TabCheck → String
  | .readOnly true => "Read-only: IDEiL source"
  | .readOnly false => "Read-only"
  | .restricted => "Restricted mode: not checked until the folder is trusted"
  | .stopped => "Not checked: its engine stopped (Lean: Restart Engine)"
  | .checking (some l) => s!"Checking… (line {l})"
  | .checking none => "Checking…"
  | .errors e w =>
    s!"{e} error{if e == 1 then "" else "s"}, {w} warning{if w == 1 then "" else "s"}"
  | .kernelRejected why => s!"Rejected by the kernel: {why}"
  | .warnings w => s!"No errors, {w} warning{if w == 1 then "" else "s"}"
  | .kernelPending => "No errors or warnings; the kernel's check is still running"
  | .kernelNone why => s!"No errors or warnings, but not checked by the kernel: {why}"
  | .passed => "Checked: no errors or warnings, accepted by the kernel"

/-- The terminal's style of a tab's check mark (`TabCheck.mark`): errors, a kernel's rejection and
a stopped worker in the error colour; warnings, restricted mode and no kernel verdict in the
warning colour; checked in the success colour; checking and a pending kernel stay dim (`none`). -/
def style? (th : Theme) : TabCheck → Option Style
  | .errors .. | .stopped | .kernelRejected _ => some { fg := (th.diag .error).fg }
  | .warnings _ | .restricted | .kernelNone _ => some { fg := (th.diag .warning).fg }
  | .passed => some th.success
  | .checking _ | .readOnly _ | .kernelPending => none

end TabCheck

namespace State

/-- Whether tabs show their file's check state (`TabCheck`): while the status bar is hidden. -/
def tabChecksShown (s : State) : Bool := !s.prefs.statusBar

/-- Error and warning counts of diagnostics `ds`. -/
def diagCounts (ds : Array Diag) : Nat × Nat :=
  ds.foldl (init := (0, 0)) fun (e, w) d =>
    match d.severity with
    | .error => (e + 1, w)
    | .warning => (e, w + 1)
    | .info => (e, w)

/-- What a document's declarations say of the kernel: how many it rejected, and whether a verdict
is still to come (`UIDeclStatus.kernel`). -/
def declKernel (d? : Option UIDeclStatuses) : Nat × Bool :=
  match d? with
  | none => (0, false)
  | some d => d.decls.foldl (init := (0, false)) fun (n, p) x =>
    match x.kernel with
    | .failed => (n + 1, p)
    | .pending => (n, true)
    | _ => (n, p)

/-- What the kernel said of the current version, as known to the tab: rejected (with why), still
to come, or the reason it gave no verdict. -/
structure KernelSays where
  /-- Why a kernel rejected the file, when it did. -/
  rejected? : Option String := none
  /-- Whether a verdict is still to come. -/
  pending : Bool := false
  /-- Why no kernel verdict qualifies a clean file (switched off, the re-check declined). -/
  none? : Option String := none
  /-- Whether the declarations are known to be kernel-checked (inline or a passed replay). -/
  checked : Bool := false

/-- The check state from the diagnostics `ds` and what the kernel says (`k`), once elaborated:
errors, else a kernel's rejection, else warnings, else the kernel's verdict pending, else not
checked by a kernel, else passed (`k.checked`); `none` when not known to be checked. -/
def checkOf (ds : Array Diag) (k : KernelSays) : Option TabCheck :=
  let (e, w) := diagCounts ds
  if e > 0 then some (.errors e w)
  else if let some why := k.rejected? then some (.kernelRejected why)
  else if w > 0 then some (.warnings w)
  else if k.pending then some .kernelPending
  else if let some why := k.none? then some (.kernelNone why)
  else if k.checked then some .passed else none

/-- What the kernel says of the active document: its kernel item (`kernelRun`), its re-check
(`checkRun`) and its declarations' verdicts (`decl?`). -/
def activeKernel (s : State) (decl? : Option UIDeclStatuses) : KernelSays :=
  let (failed, declPending) := declKernel decl?
  let rejected? :=
    match s.kernelRun, s.checkRun with
    | .replayRejected n, _ =>
      some s!"lean4lean rejected {n} declaration{if n == 1 then "" else "s"}"
    | _, .rejected why => some s!"the verified re-check: {why}"
    | _, _ =>
      if failed > 0 then some s!"{failed} declaration{if failed == 1 then "" else "s"} failed"
      else none
  let none? := if s.kernelRun == .skipped then some "the kernel check is switched off"
    else s.checkRun.qualifier?
  { rejected?, none?,
    pending := s.kernelRun.isPending || s.checkRun.isPending || declPending,
    checked := match s.kernelRun with
      | .inline | .replayPassed _ => true
      | _ => false }

/-- What the kernel says of another tab's document, from its declarations' verdicts; the kernel
mode is the engine's (`kernelRun` switched off applies to every tab). -/
def otherKernel (s : State) (decl? : Option UIDeclStatuses) : KernelSays :=
  let (failed, pending) := declKernel decl?
  { rejected? := if failed > 0 then
      some s!"{failed} declaration{if failed == 1 then "" else "s"} failed" else none,
    pending, checked := decl?.isSome,
    none? := if s.kernelRun == .skipped then some "the kernel check is switched off" else none }

/-- The check state of the tab of document `i` (`none`: not a Lean file the engine checks, or
nothing known yet; a read-only text file of any language is `readOnly`). The active tab's comes from
the engine's report as data (`engineRun`: none, restricted, stopped, busy, ready), its diagnostics
and what the kernel says (`activeKernel`); another tab's from its progress line, its diagnostics
and its declarations' kernel verdicts (`otherKernel`). -/
def tabCheck? (s : State) (i : Nat) : Option TabCheck := do
  let d ← s.docs[i]?
  if d.kind != .text then none
  if d.readOnly then
    return .readOnly (!s.ownSourceRoot.isEmpty && d.doc.path.toString.startsWith s.ownSourceRoot)
  if !d.lang.hasEngine then none
  -- the other group's tab drawn as its own (`inactiveLook`) does not have the engine's report
  if i == s.active && !s.drawingOther then
    match s.engineRun with
    | .restricted => return .restricted
    | .none => none
    | .stopped => return .stopped
    | .busy => return .checking (d.progressLine.map (· + 1))
    | .ready =>
      if d.progressLine.isSome then return .checking (d.progressLine.map (· + 1))
      checkOf d.diagnostics (s.activeKernel d.declStatus)
  else
    if d.progressLine.isSome then return .checking (d.progressLine.map (· + 1))
    checkOf d.diagnostics (s.otherKernel d.declStatus)

/-- The check state the tab of document `i` shows: `tabCheck?` while `tabChecksShown`. -/
def tabCheckShown? (s : State) (i : Nat) : Option TabCheck :=
  if s.tabChecksShown then s.tabCheck? i else none

end State

end Ideil.UI
