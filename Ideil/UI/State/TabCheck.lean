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

A tab never shows a positive mark for something the status bar would have qualified, nor for a
version of its text or a set of imports the engine has not reported on. There is one positive
state, and one state that only reports the absence of bad news; they are different shapes, and
**only the followed tab** (the active tab of the focused editor group, `State.follows`) can have
either, or the ring: its engine is the one the bridge reads on every poll.

* `passed route` (the double tick): the engine that runs stated that it finished this document's
  current text (its `EditorDoc.editGen`) without errors or warnings, against build products it
  confirmed are the ones on disk, the buffer is saved, and an independent check of that same text
  accepted every declaration with everything it uses (`route`: the verified re-check's checker).
  It holds also when Lean's own kernel is switched off: what counts is what was checked.
* `replayed n weak` (`K+`, a ring, never a tick): the same statement of the engine, and
  lean4lean replayed the file's own declarations and accepted them. The replay takes the
  constants of imported modules as given, so it is not `passed`, and its words say so.
* `elaborated why` (a dash, never a tick): the same statement of the engine, and no independent
  check of this text (`why`: unsaved changes, the re-check switched off, no checker on this
  route, not run yet, the text changed since the re-check). It claims that Lean's elaborator
  reported no errors or warnings, and nothing else: no kernel verdict, since a
  `set_option debug.skipKernelTC` in the file keeps a declaration from the kernel and IDEiL does
  not know, per declaration, whether the kernel saw it. Its words never say kernel, accepted,
  verified or proved.

* `seen` (a dim dot, never a tick): a tab that is not the followed one, whose engine finished its
  text without errors or warnings while it was last followed. It claims nothing of the present:
  such a tab is checked again when it is shown.

`State.tabCheck?` derives every tab's state, each time it is drawn, from what the engines say
now: the board's row for the tab's path and identity (`State.verdictOf`: the engine, kernel and
re-check items as data, never the labels' text, each with the text generation it was said of),
compared with the tab's own text generation and saved state, and its diagnostics, its progress
line and its declarations' kernel verdicts (`UIDeclStatus.kernel`). No tab keeps a verdict: a
tab given another path, a tab opened again, and a second tab of one file have no row of their
own and so no positive state. A tab whose text changed since the engine's statement is `checking`
while it is the active one (its engine has the new text) and `outdated` otherwise; one behind
which no running engine's statement stands (a build product it imported changed, its project's
toolchain or lakefile changed, its engine is gone or began another run, its second check had not
ended when it was hidden) is `unconfirmed`; a tab no engine ever reported on shows only the errors
or warnings its diagnostics name, else nothing. The engine-wide items (`State.engineRun`,
`kernelRun`, `checkRun`) are the status bar's, never a tab's. `TabCheck.mark` is the terminal's
text for it, `State.tabChecksShown` whether tabs show it.

## What is and is not detected

A changed import is noticed by its build product: the engine lists the `.olean` files its header
imported (outside the toolchain's own library) and the bridge asks the followed tab's engine
every few seconds, and every engine at once when a build IDEiL started ends, whether they are still the same files
(`Engine.InputsState`). An imported source file that was edited but not rebuilt changes nothing:
Lean itself would still import the old `.olean`, so the mark keeps saying what Lean would say; it
changes when the import is built. The external engine (a project on another toolchain) does not
list its imports: its documents are checked again when a build IDEiL started ends, and a build
made outside IDEiL is not noticed there.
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
  /-- Being checked now (`line?`: the 1-based line the check has reached, when known). -/
  | checking (line? : Option Nat)
  /-- Changed since its last check (another tab, edited by Replace in Files or reloaded from
  disk): not checked in this version until its tab is shown. -/
  | outdated
  /-- Elaborated with errors: `errors` of them (`errors > 0`), and `warnings` warnings. -/
  | errors (errors warnings : Nat)
  /-- Elaborated without errors, but a kernel rejected it (`why`: the replay, the re-check). -/
  | kernelRejected (why : String)
  /-- Elaborated with warnings and no errors: `warnings` of them (`warnings > 0`). -/
  | warnings (warnings : Nat)
  /-- The second check is still running: elaborated without errors or warnings, and the verdict
  of a lean4lean replay or of the verified re-check is still to come. -/
  | kernelPending
  /-- No errors or warnings, and no check by any kernel: Lean's own kernel is switched off and no
  second checker has accepted this text, or the re-check did not give its verdict (`why`). -/
  | kernelNone (why : String)
  /-- No errors or warnings reported by Lean's elaborator, and no second checker has checked this
  version (`why`). It reports the absence of bad news: not a positive state, and not a tick. -/
  | elaborated (why : String)
  /-- Accepted by a second checker: no errors or warnings, saved, and this version re-checked
  and accepted by an independent check of the file with everything it uses (`route`: the
  re-check's checker). -/
  | passed (route : String)
  /-- No errors or warnings, and lean4lean replayed the file's own declarations and accepted
  them (`checked` of them). The constants the file takes from imported modules were taken as
  given, so this is not the acceptance `passed` states, and not a tick (`weak`: why there is no
  re-check of the saved file). -/
  | replayed (checked : Nat) (weak : String)
  /-- Not confirmed (`why`): no running engine's statement stands behind what the tab showed;
  the file is checked again when its tab is shown. -/
  | unconfirmed (why : String)
  /-- Elaborated without the project's settings (`why`: Lake gave no answer for the file), with no
  error found that way: not the project's verdict, and never a positive state. -/
  | noProject (why : String)
  /-- A tab that is not the followed one, whose engine finished this text without errors or
  warnings while the tab was last the followed one (`EngineRun.seen`). Nothing confirms it now:
  not a positive state, never a tick and never the success colour, whatever a second checker
  said then. -/
  | seen
deriving Repr, BEq, Inhabited

namespace TabCheck

/-- A count as a tab shows it: up to 99, then `99+`. -/
def countText (n : Nat) : String := if n > 99 then "99+" else toString n

/-- The terminal's mark after the tab's name: `⊘` restricted, `✗` stopped, `⟳` checking, `Δ`
changed since its last check, `?` its check no longer confirmed, `L?` checked without the
project's settings (Lake gave no answer for the file), `⊗N` errors, `K✗` rejected by a
kernel, `⚠N` warnings, `K⟳` the kernel's verdict pending, `K-` not checked by any kernel, `–`
no errors or warnings reported and no second checker (a dash: not a tick), `K+` its own
declarations replayed by lean4lean, imported constants taken as given (not a tick), `✓✓`
re-checked and accepted (the only tick, and only on the followed tab), `·` a tab that is not in
front and had no errors or warnings when it last was, `RO` read-only. -/
def mark : TabCheck → String
  | .readOnly _ => "RO"
  | .restricted => "⊘"
  | .stopped => "✗"
  | .checking _ => "⟳"
  | .outdated => "Δ"
  | .errors e _ => "⊗" ++ countText e
  | .kernelRejected _ => "K✗"
  | .warnings w => "⚠" ++ countText w
  | .kernelPending => "K⟳"
  | .kernelNone _ => "K-"
  | .elaborated _ => "–"
  | .replayed .. => "K+"
  | .passed _ => "✓✓"
  | .unconfirmed _ => "?"
  | .noProject _ => "L?"
  | .seen => "·"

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

/-- What a tab that is not in front says where it had no errors or warnings when it was last in
front (`TabCheck.seen`). -/
def seenText : String :=
  "No errors or warnings when this tab was last in front. A tab that is not in front is not \
    confirmed: it is checked again when it is shown"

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
  | .kernelPending => "No errors or warnings; the second check is still running"
  | .kernelNone why =>
    s!"No errors or warnings from Lean's elaborator, but not checked by any kernel: {why}"
  | .elaborated why =>
    s!"Lean's elaborator reported no errors or warnings for this text; not checked by a second \
      checker: {why}"
  | .replayed n weak =>
    s!"No errors or warnings; lean4lean replayed this file's own declarations and accepted \
      them ({n}). Constants taken from imported modules were not replayed: they are taken as \
      given. Not re-checked with everything it uses: {weak}"
  | .passed route =>
    s!"No errors or warnings; this saved version was re-checked by {route}"
  | .unconfirmed why =>
    s!"Not confirmed: {why} (it is checked again when its tab is shown)"
  | .noProject why =>
    s!"Not checked with the project's settings: {why} (Lean: Restart Engine asks Lake again)"
  | .seen => seenText

/-- The terminal's style of a tab's check mark (`TabCheck.mark`): errors, a kernel's rejection and
a stopped worker in the error colour; warnings, restricted mode and no kernel verdict in the
warning colour; re-checked and accepted in the success colour; everything else stays dim (`none`),
also the dash of a text no second checker has checked, which is never drawn in the success
colour. -/
def style? (th : Theme) : TabCheck → Option Style
  | .errors .. | .stopped | .kernelRejected _ => some { fg := (th.diag .error).fg }
  | .warnings _ | .restricted | .kernelNone _ => some { fg := (th.diag .warning).fg }
  | .passed _ => some th.success
  | .checking _ | .readOnly _ | .kernelPending | .outdated | .elaborated _ | .unconfirmed _
  | .noProject _ | .replayed .. | .seen => none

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
to come, the reason it gave no verdict, an independent acceptance, or why there is none. -/
structure KernelSays where
  /-- Why a kernel rejected the file, when it did. -/
  rejected? : Option String := none
  /-- Whether a verdict is still to come. -/
  pending : Bool := false
  /-- Why no kernel verdict qualifies a clean file (switched off, the re-check declined). -/
  none? : Option String := none
  /-- The independent check that accepted this version of the text (the verified re-check's
  checker, the lean4lean replay), when one did and the buffer is saved. -/
  accepted? : Option String := none
  /-- Whether the kernel item names a route on which Lean's own kernel runs while the file is
  elaborated (`inline`, or a replay's mode): the route, not a verdict on any declaration. Without
  it and without `accepted?` nothing is shown. -/
  inline : Bool := false
  /-- Why this version has no independent acceptance (with `inline`). -/
  weak : String := ""
  /-- How many of the file's own declarations lean4lean's replay of this version accepted, when
  it did: not an acceptance of what the file imports. -/
  replayed? : Option Nat := none

/-- The check state from the diagnostics `ds` and what the kernel says (`k`), once the engine
stated the version finished: errors, else a kernel's rejection, else warnings, else the kernel's
verdict pending, else not checked by any kernel (`KernelSays.none?`, which a switched-off inline
kernel sets only while no second checker accepted this version: the mark follows what was
checked), else `passed` on an independent acceptance of this version, else `elaborated` (no
errors or warnings reported, nothing more); `none` when nothing is
known. -/
def checkOf (ds : Array Diag) (k : KernelSays) : Option TabCheck :=
  let (e, w) := diagCounts ds
  if e > 0 then some (.errors e w)
  else if let some why := k.rejected? then some (.kernelRejected why)
  else if w > 0 then some (.warnings w)
  else if k.pending then some .kernelPending
  else if let some why := k.none? then some (.kernelNone why)
  else if let some route := k.accepted? then some (.passed route)
  else if let some n := k.replayed? then some (.replayed n k.weak)
  else if k.inline then some (.elaborated k.weak) else none

/-- What the kernel says of a document whose text is at generation `gen` (`dirty`: it has unsaved
changes): its kernel item `k?` and its re-check item `c?` as kept with it (each with the
generation its report named) and its declarations' verdicts (`decl?`). A replay's verdict
(`KernelRun.isVerdict`) counts only for the generation it was reported for; a re-check's verdict of
another generation is never an acceptance, and its rejection, refusal or failure says it was of
an earlier version. An unsaved buffer has no acceptance: the re-check is of the saved file. -/
def kernelOf (gen : Nat) (dirty : Bool) (k? : Option (KernelRun × Nat))
    (c? : Option (CheckRun × Nat)) (decl? : Option UIDeclStatuses) : KernelSays :=
  let (failed, declPending) := declKernel decl?
  -- a replay's verdict of another version is no verdict: the replay of this one is to come
  let k : KernelRun := match k? with
    | some (k, g) => if k.isVerdict && g != gen then .replayRunning else k
    | none => .unknown
  let (c, cur) : CheckRun × Bool := match c? with
    | some (c, g) => (c, g == gen || !c.isVerdict)
    | none => (.none, true)
  let earlier := if cur then "" else s!" (of an earlier version; {CheckRun.recheckAgain})"
  let rejected? :=
    match k, c with
    | .replayRejected n, _ =>
      some s!"lean4lean rejected {n} declaration{if n == 1 then "" else "s"}"
    | _, .rejected why => some s!"the verified re-check: {why}{earlier}"
    | _, _ =>
      if failed > 0 then some s!"{failed} declaration{if failed == 1 then "" else "s"} failed"
      else none
  let weak :=
    if dirty then "it has unsaved changes (the re-check is of the saved file: it runs after a save)"
    else if c == .accepted then s!"the text changed since the re-check ({CheckRun.recheckAgain})"
    else c.notRun?.getD "not re-checked yet"
  -- what was skipped (Lean's kernel inside the elaborating process) and what did not run either
  -- (the rule of the tick, `DocVerdict.checkAccepts`: the caller has the engine's half of it)
  let recheckAccepted := DocVerdict.checkAccepts c? gen dirty
  let none? := if k == .skipped && !recheckAccepted then
      some s!"Lean's own kernel is switched off (kernel: NONE), and no second checker has \
        checked this text: {(c.qualifier?.map (· ++ earlier)).getD weak}"
    else c.qualifier?.map (· ++ earlier)
  let kernelOff := if k == .skipped then
      "; Lean's own kernel was switched off while it was elaborated (kernel: NONE)" else ""
  let accepted? :=
    if recheckAccepted then
      some s!"a second checker (the verified re-check of the saved file), which accepted \
        it{kernelOff}"
    else none
  -- lean4lean's replay covers the declarations of this file alone: it is said as that
  let replayed? := match k with
    | .replayPassed n => some n
    | _ => none
  { rejected?, none?, accepted?, weak, replayed?,
    pending := k.isPending || c.isPending || declPending,
    inline := match k with
      | .inline | .replayPassed _ => true
      | _ => false }

/-- Why a tab an engine reported on says nothing is confirmed when the board has no statement
for it: no engine is kept for its file under the name the tab has now (the engine followed
another tab, was stopped or closed, or the file was renamed or its path leads elsewhere). -/
def notKeptWhy : String := "no engine is kept for it under its present name"

/-- The check state of the tab of document `i` (`none`: not a Lean file the engine checks, or
nothing known yet, when its diagnostics name no problem; a read-only text file of any language is
`readOnly`), derived now from what the engines say of that tab (`State.verdictOf`: the board's
row for its path and identity): its engine item (none, restricted, stopped, busy, ready, not
confirmed, finished without the project's settings), its progress line, its diagnostics and what
the kernel says (`kernelOf`). The engine's `ready` counts only for the text generation it names:
a changed text is `checking` on the active tab, whose engine has it, and `outdated` on another. A
tab of which the board says nothing shows the problems its diagnostics name, and `unconfirmed`
(`notKeptWhy`) in place of nothing once an engine has reported on it (`EditorDoc.heard`). A tab
that is not the active one says `checking` without a line: the line is the active document's.
A tab that is not the followed one reads `seen` where its engine says `ready` (`verdictOf`): it
shows the problems its diagnostics and the kernels name, and `TabCheck.seen` otherwise, never a
positive state. -/
def tabCheck? (s : State) (i : Nat) : Option TabCheck := do
  let d ← s.docs[i]?
  if d.kind != .text then none
  if d.readOnly then
    return .readOnly (!s.ownSourceRoot.isEmpty && d.doc.path.toString.startsWith s.ownSourceRoot)
  if !d.lang.hasEngine then none
  -- the other group's tab drawn as its own (`inactiveLook`) is not the engine's active document
  let active := i == s.active && !s.drawingOther
  let gen := d.editGen
  let v := s.verdictOf d
  let line? := if active then d.progressLine.map (· + 1) else none
  -- nothing said of it: only the problems its diagnostics name (never a positive state), and
  -- that no engine stands behind what it showed
  let some (eng, eg) := v.engine |
    let (e, w) := diagCounts d.diagnostics
    if e > 0 then some (.errors e w) else if w > 0 then some (.warnings w)
    else if d.heard then some (.unconfirmed notKeptWhy) else none
  match eng with
  | .restricted => return .restricted
  | .none => none
  | .stopped => return .stopped
  | .unconfirmed why => return .unconfirmed why
  | .unread => return .outdated
  | .noProject why =>
    -- what was found without the project's settings: its errors are shown as errors; anything
    -- else (warnings only, nothing at all, a second checker's acceptance) is no verdict
    if d.progressLine.isSome then return .checking line?
    if eg != gen then return (if active then .checking none else .outdated)
    let (e, w) := diagCounts d.diagnostics
    return (if e > 0 then .errors e w else .noProject why)
  | .busy => return .checking line?
  | .seen =>
    -- not the followed tab: the problems its diagnostics name are shown (they err on the safe
    -- side); anything else its engine found when it was last in front is one neutral state
    if d.progressLine.isSome then return .checking none
    if eg != gen then return .outdated
    match checkOf d.diagnostics (kernelOf gen d.doc.dirty v.kernel v.check d.declStatus) with
    | some c => return (if c.isProblem then c else .seen)
    | none => return .seen
  | .ready =>
    -- the engine's half of the rule of the tick (`EditorDoc.checked`); `kernelOf` has the
    -- re-check's half (`DocVerdict.checkAccepts`)
    if !d.checked v then
      if d.progressLine.isSome then return .checking line?
      return (if active then .checking none else .outdated)
    checkOf d.diagnostics (kernelOf gen d.doc.dirty v.kernel v.check d.declStatus)

/-- How many open Lean files (both editor groups) have no statement of a finished check of their
current text: the engine item of their verdict (`verdictOf`) is not `ready` at their
`EditorDoc.editGen` (restricted,
stopped, checking, the engine off, changed since, or never reported), or they are still being
checked. Linear in the number of tabs. -/
def uncheckedOpen (s : State) : Nat :=
  s.allDocs.foldl (init := 0) fun n d =>
    if d.kind != .text || d.readOnly || !d.lang.hasEngine then n
    else match (s.verdictOf d).engine with
      | some (.ready, g) => if g == d.editGen && d.progressLine.isNone then n else n + 1
      -- (finished when its tab was last in front: not counted as never checked)
      | some (.seen, g) => if g == d.editGen then n else n + 1
      | _ => n + 1

/-- What the Problems tab says while it has no row: none were found, and, when some open Lean
files have no finished check of their current text (`uncheckedOpen`), how many, so an empty list
is never read as "checked and clean". -/
def problemsEmptyText (s : State) : String :=
  let n := s.uncheckedOpen
  if n == 0 then "No problems in the open files or the last build"
  else s!"No problems found in the open files or the last build; {n} open Lean \
    file{if n == 1 then " is" else "s are"} not checked"

/-- The check state the tab of document `i` shows: `tabCheck?` while `tabChecksShown`. -/
def tabCheckShown? (s : State) (i : Nat) : Option TabCheck :=
  if s.tabChecksShown then s.tabCheck? i else none

end State

end Ideil.UI
