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

A tab never shows "all good" for something the status bar would have qualified, nor for a version
of its text the engine has not reported on: `passed` means that the engine reported this
document's current text (its `EditorDoc.editGen`) elaborated without errors or warnings, every
declaration accepted by a kernel (Lean's own, inline, or a lean4lean replay of that same text that
passed), and no re-check that declined, failed or rejected.

`State.tabCheck?` reads every tab's state from what the engine reported of that document, kept
with it (`EditorDoc.verdict`: the engine, kernel and re-check items as data, never the labels'
text, each with the text generation it was for), its diagnostics, its progress line and its
declarations' kernel verdicts (`UIDeclStatus.kernel`). A tab whose text changed since the engine's
report is `checking` while it is the active one (its engine has the new text) and `outdated`
otherwise; a tab nothing was reported for shows only the errors or warnings its diagnostics name,
else nothing. The engine-wide items (`State.engineRun`,
`kernelRun`, `checkRun`) are the status bar's, never a tab's. `TabCheck.mark` is the terminal's text
for it, `State.tabChecksShown` whether tabs show it.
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
  /-- The text changed since the engine last reported on it (another tab, edited by Replace in
  Files or reloaded from disk): not checked in this version until its tab is shown. -/
  | outdated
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

/-- The terminal's mark after the tab's name: `⊘` restricted, `✗` stopped, `⟳` checking, `?`
changed since its last check, `⊗N` errors, `K✗` rejected by a kernel, `⚠N` warnings, `K⟳` the
kernel's verdict pending, `K-` not checked by a kernel, `✓` passed, `RO` read-only. -/
def mark : TabCheck → String
  | .readOnly _ => "RO"
  | .restricted => "⊘"
  | .stopped => "✗"
  | .checking _ => "⟳"
  | .outdated => "?"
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
  | .outdated =>
    "Changed since its last check: not checked yet (it is checked when its tab is shown)"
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
  | .checking _ | .readOnly _ | .kernelPending | .outdated => none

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

/-- What the kernel says of a document whose text is at generation `gen`: its kernel item `k?` and
its re-check item `c?` as kept with it (each with the generation it was reported at) and its
declarations' verdicts (`decl?`). A replay's verdict (`KernelRun.isVerdict`) counts only for the
generation it was reported at; a re-check's verdict of an earlier generation is never an
acceptance, and its rejection, refusal or failure says it was of an earlier version. -/
def kernelOf (gen : Nat) (k? : Option (KernelRun × Nat)) (c? : Option (CheckRun × Nat))
    (decl? : Option UIDeclStatuses) : KernelSays :=
  let (failed, declPending) := declKernel decl?
  -- a replay's verdict of another version is no verdict: the replay of this one is to come
  let k : KernelRun := match k? with
    | some (k, g) => if k.isVerdict && g != gen then .replayRunning else k
    | none => .unknown
  let (c, cur) : CheckRun × Bool := match c? with
    | some (c, g) => (c, g == gen || !c.isVerdict)
    | none => (.none, true)
  let earlier := if cur then "" else " (of an earlier version; it runs again on save)"
  let rejected? :=
    match k, c with
    | .replayRejected n, _ =>
      some s!"lean4lean rejected {n} declaration{if n == 1 then "" else "s"}"
    | _, .rejected why => some s!"the verified re-check: {why}{earlier}"
    | _, _ =>
      if failed > 0 then some s!"{failed} declaration{if failed == 1 then "" else "s"} failed"
      else none
  let none? := if k == .skipped then some "the kernel check is switched off"
    else c.qualifier?.map (· ++ earlier)
  { rejected?, none?,
    pending := k.isPending || c.isPending || declPending,
    checked := match k with
      | .inline | .replayPassed _ => true
      | _ => false }

/-- The check state of the tab of document `i` (`none`: not a Lean file the engine checks, or
nothing known yet, when its diagnostics name no problem; a read-only text file of any language is
`readOnly`), from what the engine
reported of that document (`EditorDoc.verdict`): its engine item (none, restricted, stopped, busy,
ready), its progress
line, its diagnostics and what the kernel says (`kernelOf`). The engine's `ready` counts only for
the text generation it was reported at: a changed text is `checking` on the active tab, whose
engine has it, and `outdated` on another. -/
def tabCheck? (s : State) (i : Nat) : Option TabCheck := do
  let d ← s.docs[i]?
  if d.kind != .text then none
  if d.readOnly then
    return .readOnly (!s.ownSourceRoot.isEmpty && d.doc.path.toString.startsWith s.ownSourceRoot)
  if !d.lang.hasEngine then none
  -- the other group's tab drawn as its own (`inactiveLook`) is not the engine's active document
  let active := i == s.active && !s.drawingOther
  let gen := d.editGen
  let v := d.verdict
  -- nothing reported of it: only the problems its diagnostics name (never a positive state)
  let some (eng, eg) := v.engine |
    let (e, w) := diagCounts d.diagnostics
    if e > 0 then some (.errors e w) else if w > 0 then some (.warnings w) else none
  match eng with
  | .restricted => return .restricted
  | .none => none
  | .stopped => return .stopped
  | .busy => return .checking (d.progressLine.map (· + 1))
  | .ready =>
    if d.progressLine.isSome then return .checking (d.progressLine.map (· + 1))
    if eg != gen then return (if active then .checking none else .outdated)
    checkOf d.diagnostics (kernelOf gen v.kernel v.check d.declStatus)

/-- How many open Lean files of the focused group have no current report of a finished check
(`tabCheck?` neither `passed`, `warnings`, `errors` nor a kernel's state): restricted, stopped,
checking, changed since, or never reported. Linear in the number of tabs. -/
def uncheckedOpen (s : State) : Nat :=
  (List.range s.docs.size).foldl (init := 0) fun n i =>
    match s.docs[i]? with
    | some d =>
      if d.kind != .text || d.readOnly || !d.lang.hasEngine then n else
      match s.tabCheck? i with
      | some .passed | some (.warnings _) | some (.errors ..) | some (.kernelRejected _)
      | some .kernelPending | some (.kernelNone _) =>
        -- errors or warnings from diagnostics without a report are no finished check
        if d.verdict.engine.isNone then n + 1 else n
      | _ => n + 1
    | none => n

/-- What the Problems tab says while it has no row: none were found, and, when some open Lean
files have no finished check of their current text (`uncheckedOpen`), how many, so an empty list
is never read as "checked and clean". -/
def problemsEmptyText (s : State) : String :=
  let n := s.uncheckedOpen
  if n == 0 then "No problems in the open files or the last build"
  else s!"No problems found in the open files or the last build; {n} open Lean \
    file{if n == 1 then " is" else "s are"} not checked (yet)"

/-- The check state the tab of document `i` shows: `tabCheck?` while `tabChecksShown`. -/
def tabCheckShown? (s : State) (i : Nat) : Option TabCheck :=
  if s.tabChecksShown then s.tabCheck? i else none

end State

end Ideil.UI
