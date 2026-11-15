/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Groups

/-!
# A Lean tab's check state

What a Lean tab says about its file's check while the status bar is hidden (`LayoutPrefs.statusBar`
off): the status bar's engine item and problem counts are then not on screen, so each tab of a Lean
file carries them (and a read-only file a lock, where the bar said `[read-only]`) (VS Code's problem decorations on tabs: the label in the error or warning colour
and the count after it, `workbench.editor.decorations.colors` and `.badges`), with the states VS Code
has no item for (checking, checked, stopped, restricted) as one codicon in the same place.

`State.tabCheck?` reads the active tab's state from the engine item (`State.engineLabel`, which
speaks for the active document) and its diagnostics; another tab's from what it kept: its
diagnostics, its progress line and whether it has declaration statuses (it was checked).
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
  /-- Checked without errors, with `warnings` warnings (`warnings > 0`). -/
  | warnings (warnings : Nat)
  /-- Checked without errors or warnings. -/
  | passed
deriving Repr, BEq, Inhabited

namespace TabCheck

/-- A count as a tab shows it: up to 99, then `99+`. -/
def countText (n : Nat) : String := if n > 99 then "99+" else toString n

/-- The terminal's mark after the tab's name: `⊘` restricted, `✗` stopped, `⟳` checking, `⊗N`
errors, `⚠N` warnings, `✓` passed, `RO` read-only. -/
def mark : TabCheck → String
  | .readOnly _ => "RO"
  | .restricted => "⊘"
  | .stopped => "✗"
  | .checking _ => "⟳"
  | .errors e _ => "⊗" ++ countText e
  | .warnings w => "⚠" ++ countText w
  | .passed => "✓"

/-- Whether the state reports problems (errors or warnings): the label takes its colour. -/
def isProblem : TabCheck → Bool
  | .errors .. | .warnings _ => true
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
  | .warnings w => s!"No errors, {w} warning{if w == 1 then "" else "s"}"
  | .passed => "Checked: no errors or warnings"

/-- The terminal's style of a tab's check mark (`TabCheck.mark`): errors and a stopped worker in
the error colour, warnings and restricted mode in the warning colour, checked in the success
colour; checking stays dim (`none`). -/
def style? (th : Theme) : TabCheck → Option Style
  | .errors .. | .stopped => some { fg := (th.diag .error).fg }
  | .warnings _ | .restricted => some { fg := (th.diag .warning).fg }
  | .passed => some th.success
  | .checking _ | .readOnly _ => none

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

/-- The check state of `d` from its diagnostics once known to be checked (`checked`): errors, else
warnings, else passed; `none` when not known to be checked and without problems. -/
def checkOfDiags (ds : Array Diag) (checked : Bool) : Option TabCheck :=
  let (e, w) := diagCounts ds
  if e > 0 then some (.errors e w) else if w > 0 then some (.warnings w)
  else if checked then some .passed else none

/-- The check state of the tab of document `i` (`none`: not a Lean file the engine checks, or
nothing known yet; a read-only text file of any language is `readOnly`). The active tab's comes from the engine item (`engineLabel`: `engine: -
(restricted)`, a `✗` or ` stopped`, a `⟳`, a `✓`) and its diagnostics; another tab's from its
progress line, its diagnostics and its declaration statuses. -/
def tabCheck? (s : State) (i : Nat) : Option TabCheck := do
  let d ← s.docs[i]?
  if d.kind != .text then none
  if d.readOnly then
    return .readOnly (!s.ownSourceRoot.isEmpty && d.doc.path.toString.startsWith s.ownSourceRoot)
  if !d.lang.hasEngine then none
  -- the other group's tab drawn as its own (`inactiveLook`) does not have the engine item
  if i == s.active && !s.drawingOther then
    let l := s.engineLabel
    if l.startsWith "engine: - (restricted" then return .restricted
    if l.startsWith "engine: off" || l.startsWith "engine: -" || l.startsWith "engine off" then
      none
    if (l.splitOn "✗").length > 1 || (l.splitOn " stopped").length > 1 then return .stopped
    if (l.splitOn "⟳").length > 1 || d.progressLine.isSome then
      return .checking (d.progressLine.map (· + 1))
    checkOfDiags d.diagnostics ((l.splitOn "✓").length > 1)
  else
    if d.progressLine.isSome then return .checking (d.progressLine.map (· + 1))
    checkOfDiags d.diagnostics d.declStatus.isSome

/-- The check state the tab of document `i` shows: `tabCheck?` while `tabChecksShown`. -/
def tabCheckShown? (s : State) (i : Nat) : Option TabCheck :=
  if s.tabChecksShown then s.tabCheck? i else none

end State

end Ideil.UI
