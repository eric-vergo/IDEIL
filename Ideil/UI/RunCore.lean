import Ideil.UI.Reduce
import Ideil.UI.KeyMap

/-!
# Core command handlers (WP2-P1)

`RunCore.handle c s` runs the commands whose behaviour exists today (save, quit, undo, tabs,
clipboard, build, the goals pane, the quick-pick boxes, ...) and returns `none` for the rest,
which `Command.run` (`Ideil/UI/Run.lean`) then offers to the later packages' handlers before
answering "Not available yet".
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- Quick-open items: the open documents (P6 adds the workspace scan). -/
def openFileItems (s : State) : Array PickItem :=
  s.docs.zipIdx.map fun (d, i) =>
    { label := d.tabName ++ (if d.doc.dirty then "*" else ""), detail := d.doc.displayName,
      action := .tab i }

/-- Open a quick pick in `mode` (`quickOpen`: Ctrl-P's prefix switching) with `query`. -/
def openQuickPick (s : State) (mode : QuickPick.Mode) (quickOpen : Bool := false)
    (query : String := "") : State :=
  let preview := match mode with | .line => true | _ => quickOpen
  let q : QuickPickState := {
    -- F1b: a pre-filled input prompt (rename) starts with its text selected (QA5-06); the
    -- palette follows the shell (QA5-10)
    selectAll := (match mode with | .input _ _ => !query.isEmpty | _ => false), gui := s.isGui,
    mode, quickOpen, query, files := s.openFileItems, lineCount := s.buf.lineCount,
    curLine := s.buf.cur.line, previewOrigin? := if preview then some s.buf.cur else none,
    mru := s.commandMru }  -- round 4 W3
  { s with overlay := some (.quickPick q.refresh), mode := .normal, chord? := none }

/-- F-3 (QA7-304): give the open `.input` prompt its clickable accept row (`[Search]`,
`[Replace]`, `[Rename]`, `[Commit]`, `[Save]`: a press on it accepts the query as Enter does,
`QuickPickState.inputRow?`), as the Explorer prompts' `[Create]` / `[Rename]` rows. -/
def withInputRow (s : State) (label : String) : State :=
  match s.overlay with
  | some (.quickPick q) => { s with overlay := some (.quickPick { q with inputRow? := some label }.refresh) }
  | _ => s

/-- Today's goals pane toggle (F9; Ctrl-G before WP2-P1). -/
def toggleInfoview (s : State) : State × Array Cmd :=
  let s' := s.setShowGoals !s.showGoals
  let message := if s'.showGoals && s.cur.kind == .themeEditor then
    "The infoview is hidden on the Color Theme tab (it shows again on file tabs)"
    else if s'.showGoals && s.cur.kind == .welcome then
    "The infoview is hidden on the Welcome tab (it shows again on file tabs)"  -- WP4-W1
    else if s'.showGoals && s.cur.kind.isDiff then
    "The infoview is hidden on diff tabs (it shows again on file tabs)"  -- F (QA6-511)
    else if s'.showGoals && !s'.goalsVisible && s'.isSplit && Layout.infoFits s'.prefs s.cols then
    -- F-12 (QA8-103): the infoview yields to the split; it shows once both fit
    s!"The infoview does not fit beside the split (needs {Layout.splitMinCols + s'.prefs.infoWidth} editor columns); Join Editors or widen the window"
    else if s'.showGoals && !s'.goalsVisible then
    s!"Goals pane needs a window at least {s'.goalsMinCols} columns wide (now {s.cols})"
    else ""
  ({ s' with message, infoAuto := false }, #[.redraw])  -- F-4 (QA6-408): a user choice

/-- Change the sidebar width by `d` columns; with the sidebar hidden, Ctrl-Shift-Left/Right
keep WP2-C's word selection instead. -/
def sidebarWidthBy (s : State) (d : Int) (word : Buffer → Buffer) : State × Array Cmd :=
  if (layout s).sidebar.w == 0 then
    if s.focus == .editor then s.moveSel true word else (s, #[])
  else
    -- F-3 (FINDINGS-3 V-7): the GUI keeps VS Code's 170 points
    let lo := match s.pxGeom with | some g => Layout.minSidebarCellsFor g.cellW | none => Layout.minSidebarWidth
    let w := max lo (Int.toNat (Int.ofNat s.prefs.sidebarWidth + d))
    ({ s with prefs := { s.prefs with sidebarWidth := w } }, #[.redraw])

/-- Delete from the cursor to the word boundary `f` gives (Alt-Backspace / Alt-D), or the
selection. -/
def deleteWord (s : State) (f : Buffer → Buffer) : State × Array Cmd :=
  s.editDelete fun b => b.deleteRange (f b).cur b.cur

end State

namespace RunCore

/-- The core handlers; `none`: not implemented here. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .save => some (if s.readOnly then ({ s with message := State.readOnlyMessage }, #[]) else (s, #[.save]))
  | .saveAll => some (s, #[.saveAll])
  | .quit =>
    some (if s.anyDirty || (s.term.busy && s.term.alive) then
      ({ s with mode := .confirmQuit, message := s.quitPromptFor }.openDialog s.quitDialog, #[])  -- M1: with the dialog
    else (s, #[.quit]))
  | .undo => some s.doUndo
  | .redo => some s.doRedo
  | .redraw => some (s, #[.redraw])
  | .restartEngine => some ({ s with message := "Restarting engine" }, #[.restartEngine])
  | .build => some ({ s with message := "Building (lake build)" }, #[.build])
  | .cut => some (s.copySel true)
  | .copy => some (s.copySel false)
  | .paste =>
    some (if s.readOnly then ({ s with message := State.readOnlyMessage }, #[]) else (s, #[.requestPaste]))
  | .selectAll => some (s.selectAll, #[])
  | .gotoLine => some (s.openQuickPick .line, #[])
  | .palette => some (s.openQuickPick .commands, #[])
  | .quickOpen => some (s.openQuickPick .files true, #[])
  | .outline => some (s.openQuickPick .files true "@", #[])
  | .help => some ({ s with mode := .help, helpScroll := 0, overlay := none }, #[])
  | .wordLeft => some (s.move (·.wordLeft))
  | .wordRight => some (s.move (·.wordRight))
  | .deleteWordLeft => some (s.deleteWord (·.wordLeft))
  | .deleteWordRight => some (s.deleteWord (·.wordRight))
  -- P4 replaces this with diagnostics by position; today: the next build error
  | .nextDiag => some s.nextBuildError
  | .toggleSidebar => some s.toggleSidebar
  | .focusNext | .focusPrev =>  -- round 4 C4: a group change tells the engine
    let s' := s.cycleFocus (c == .focusNext)
    some (s', if s'.activeGroup != s.activeGroup then #[.docSwitched] else #[])
  | .toggleInfoview => some s.toggleInfoview
  | .closeTab => some (s.closeTab s.active)
  | .nextTab => some s.nextTab
  | .prevTab => some s.prevTab
  | .sidebarNarrower => some (s.sidebarWidthBy (-2) (·.wordLeft))
  | .sidebarWider => some (s.sidebarWidthBy 2 (·.wordRight))
  -- F1b: the shell reads `<file>.ideil-recover` and answers `AppMsg.recoveryLoaded`
  | .restoreRecovery =>
    some (if s.readOnly || s.doc.path.toString.isEmpty then
        ({ s with message := "No recovery copy for this tab" }, #[])
      else ({ s with message := "Reading the recovery copy…" }, #[.io (.readRecovery s.doc.path)]))
  | .toggleErrorLens =>  -- WP3-U4
    let msg := if s.errorLens then "Error lens off" else "Error lens on"
    some ({ s with errorLens := !s.errorLens, message := msg }, #[.redraw])
  | .toggleMathPreview =>
    let on := !s.mathPreview
    let msg := if on then "Math preview on: TeX in comments, Markdown and Verso text is shown rendered while the caret is outside it"
      else "Math preview off"
    some ({ s with mathPreview := on, mathOverride := false, message := msg }, #[.redraw])  -- M2: the user's choice
  | _ => none


end RunCore

end Ideil.UI
