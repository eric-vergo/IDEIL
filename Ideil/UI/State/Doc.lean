/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Document
import Ideil.Core.Invisible
import Ideil.Core.Undo
import Ideil.Edit.Abbrev
import Ideil.UI.ColorPicker
import Ideil.UI.EngineReport
import Ideil.UI.Git
import Ideil.UI.MarkdownState
import Ideil.UI.State.Blueprint
import Ideil.UI.WorkspaceSymbols
import Ideil.UI.State.Nav
import Ideil.UI.Nav

/-!
# Documents and engine updates

`EngineUpdate`, the engine bridge's partial update of the UI (the fields for one document, the
engine and check labels, build and blueprint data, navigation answers); `EditorDoc`, one
open tab (buffer, undo, the document on disk, scroll, diagnostics, goals, infoview and the tab's
engine results); and `EditorGroup`, the tabs of the editor group that is not focused.

## Implementation notes

An `EngineUpdate` field marked doc-level belongs to the document named by `path`:
`State.applyEngineUpdate` applies it to the active tab only when that is the tab's path, and drops
it otherwise, so a late answer for a tab switched away from cannot land on the new one.
-/

namespace Ideil.UI

open Ideil.Core

/-- One engine worker kept for an open document, as the status bar's engine item lists it. -/
structure EngineWorker where
  /-- The document's path (absolute). -/
  file : String
  /-- Its resident memory in MB (`none`: not sampled yet). -/
  mb? : Option Nat
  /-- The document is not shown in an editor group: the worker is parked (lower priority). -/
  parked : Bool
  /-- A project's Lean server (one for all its open files, the external engine), named by the
  project's folder in `file`, not one document's worker. -/
  server : Bool := false
deriving BEq, Repr, Inhabited

/-- Partial update from the engine; `none` fields are left unchanged. -/
structure EngineUpdate where
  /-- The document the doc-level fields (`diagnostics`, `goalsText`) are for; they are dropped
  when it is not the active tab's path (`none`: the active document). -/
  path : Option System.FilePath := none
  /-- The status bar's engine item (`engine: supervised`, …). -/
  engineLabel : Option String := none
  /-- What the engine cannot do, each feature with the message that says so (the external
  engine: the features only IDEiL's own engines have); `State.engineRefusal?` reads it. -/
  engineRefusals : Option (Array (String × String)) := none
  /-- The engine workers kept for the open documents, with their memory (the engine item's
  hover; `Lean: Show Engine Workers`). -/
  workers : Option (Array EngineWorker) := none
  /-- The status bar's item for the on-save verified re-check (`check: pending`, …). -/
  checkLabel : Option String := none
  /-- What `engineLabel` says, as data (sent with it). -/
  engineRun : Option EngineRun := none
  /-- What `checkLabel` says, as data (sent with it). -/
  checkRun : Option CheckRun := none
  /-- The `EditorDoc.editGen` of the text the engine holds, which `engineRun` and `checkRun`
  describe (`none`: not known, so no item that asserts something of a version is
  recorded: `DocVerdict.record`). The bridge names the generation it last handed to the engine
  and records the items with it in the engine's own record (`board` publishes them). -/
  gen : Option Nat := none
  /-- What the engines say of the open documents now (`Board`), when that changed: the reducer
  replaces the board it holds with this one as a whole. The tabs' marks, the gutter's and the
  status bar's check item are derived from it when they are drawn. -/
  board : Option Board := none
  /-- The document's diagnostics (doc-level). -/
  diagnostics : Option (Array Diag) := none
  /-- The goals pane's lines (doc-level). -/
  goalsText : Option (Array String) := none
  /-- Transient message for the message line (engine errors). -/
  message : Option String := none
  /-- Build output (`lake build`); shows the build panel. -/
  build : Option BuildData := none
  /-- Semantic tokens of the finished prefix, with the line texts they describe (doc-level). -/
  semTokens : Option SemLines := none
  /-- Infoview goals (doc-level) and the position they are for. -/
  goals : Option (UIGoals × Pos) := none
  /-- The engine went busy (`true`) since the goals were computed (doc-level). -/
  infoStale : Option Bool := none
  /-- Answer to `NavKind.hover` (request id, hover; doc-level, as are the answers below). -/
  hover : Option (Nat × Option UIHover) := none
  /-- Answer to `NavKind.definition` (request id, definition sites). -/
  definitions : Option (Nat × Array UILocation) := none
  /-- Answer to `NavKind.completion` (request id, items). -/
  completions : Option (Nat × Array UICompletionItem) := none
  /-- Answer to `NavKind.references` (request id, ranges). -/
  references : Option (Nat × Array (Pos × Pos)) := none
  /-- The references in the other built modules, for the `references` answer with the same id. -/
  referencesElsewhere : Option (Nat × UIProjectRefs) := none
  /-- The answer to the workspace symbol request `State.wsSymReq?` (for any tab). -/
  wsSymbols : Option WsAnswer := none
  /-- Answer to `NavKind.rename` (request id, edits; `none`: defined in another file). -/
  renameEdits : Option (Nat × Option (Array UITextEdit)) := none
  /-- Answer to `NavKind.symbols` (request id, symbols). -/
  symbols : Option (Nat × Array UISymbol) := none
  /-- Per-declaration status with the kernel merged in, and the line texts it describes. -/
  declStatus : Option UIDeclStatuses := none
  /-- The engine run this report is of: a number the bridge moves with every operation on the
  document's engine and every replaced worker. Recorded with the engine item (`DocVerdict.run`). -/
  run : Option Nat := none
  /-- The engine's progress line changed: `some none` when it is idle or does not know. -/
  progressLine : Option (Option Nat) := none
  /-- Answer to `NavKind.audit`: request id and the file's constants. -/
  audit : Option (Nat × Array UIAuditDecl) := none
  /-- With `audit`: `false` when the engine had no answer (the file was not fully
  elaborated), so an empty list is not "no declarations". -/
  auditReady : Option Bool := none
  /-- Answer to `NavKind.goalHover` (request id, hover). -/
  goalHover : Option (Nat × Option UIGoalTermHover) := none
  /-- Answer to `NavKind.codeActions` (request id, actions). -/
  codeActions : Option (Nat × Array UICodeAction) := none
  /-- The blueprint's detection / server / build state changed (not doc-level). -/
  blueprint : Option BlueprintUpdate := none
  /-- Answer to `NavKind.docs` (request id, definition location, full name). -/
  docs : Option (Nat × Option UILocation × String) := none
  /-- Answer to `NavKind.scratch` (request id, the messages as diagnostics). -/
  scratch : Option (Nat × Array Diag) := none
deriving Inhabited

/-- One open document (a tab). -/
structure EditorDoc where
  /-- The text and the cursor. -/
  buf : Buffer := {}
  /-- The undo and redo history. -/
  undo : Undo := {}
  /-- The file behind the tab: its path, display name, whether it is dirty, and what was read
  from disk. -/
  doc : Document := { path := "untitled.lean" }
  /-- The render limit is off for this editor (a press on a cut line's `Show more` marker, VS
  Code's `stopRenderingLineAfter` of -1 for that editor): a line longer than
  `Ideil.Core.Text.renderLimit` is drawn whole as the horizontal scroll reaches each part of it
  (`LineMap.identityAll`). For the tab's life. -/
  renderAll : Bool := false
  /-- First buffer line shown in the editor area (0-based). -/
  scrollLine : Nat := 0
  /-- The scroll position's part below `scrollLine`, in hundredths of a point (GUI with pixel
  chrome, text tabs: less than the cell height; the first row is drawn this far above the text
  area's top). Always 0 in the terminal UI, which scrolls by lines. -/
  scrollSub : Nat := 0
  /-- First codepoint column shown in the editor area (0-based). -/
  scrollCol : Nat := 0
  /-- Selection anchor; the selection is `[min anchor cur, max anchor cur)`. -/
  anchor : Option Pos := none
  /-- The engine's diagnostics for this tab, shifted with the edits made since they came. -/
  diagnostics : Array Diag := #[]
  /-- Goals pane lines (a stale snapshot while the tab is inactive). -/
  goalsText : Array String := #[]
  /-- Opened read-only (toolchain / package source): no edits, no engine. -/
  readOnly : Bool := false
  /-- The last Ctrl-S found the file changed on disk; the next Ctrl-S overwrites it. -/
  overwriteArmed : Bool := false
  /-- What the last save of this tab found at its path when it was refused as a conflict (a file
  changed since it was read, or one that appeared where there was none). An armed overwrite
  (`overwriteArmed`) replaces exactly that file (`Recorded.ofFound`), so a file changed once more
  after the question is asked about again. -/
  conflictFound : Option Ideil.Core.Found := none
  /-- Lexer cache and frame spans (`State.prepareFrame`). -/
  hl : HighlightCache := {}
  /-- Last semantic tokens from the engine (lines whose text changed since are ignored). -/
  semTokens : Option SemLines := none
  /-- A pending unicode abbreviation (`\` typed; `Ideil.Edit.Abbrev`). -/
  abbrev? : Option Ideil.Edit.Abbrev.Pending := none
  /-- Infoview state of this document: goals, pin, collapsed sections, scroll. -/
  info : Infoview.InfoviewState := {}
  /-- Last declaration statuses (`UIDeclStatuses.atLine` for a buffer line). -/
  declStatus : Option UIDeclStatuses := none
  /-- 0-based line elaboration is at while the engine is busy; the gutter draws the lines from
  it on as still in progress. -/
  progressLine : Option Nat := none
  /-- The tab's identity for the engine's statements (`Board.Row.uid`): a number no other open tab
  has, given by `State.withUids` once the tab is open (`0`: not yet, and nothing an engine said
  is read as said of this tab). A tab closed and opened again is another tab. -/
  uid : Nat := 0
  /-- An engine has reported on this tab since it was opened or its language set: a tab of which
  the board says nothing then says that no engine stands behind what it shows (`State.tabCheck?`),
  where a tab never checked says nothing. -/
  heard : Bool := false
  /-- The number of leading lines of the text that are as the declaration statuses (`declStatus`)
  describe them (their common prefix when they arrived, lowered by every edit, undo and redo, and
  `none` after a reload): a declaration that ends inside them keeps its mark; one below them waits
  for the next statuses, since an edit above it may change what it means. `none`: no mark is
  current. -/
  declFresh : Option Nat := none
  /-- Last audit answer (request id, constants); the Comparator caches it per tab. -/
  audit : Option (Nat × Array UIAuditDecl) := none
  /-- The last audit answer came from a fully elaborated file. -/
  auditReady : Bool := true
  /-- The buffer lines as last loaded or saved, recorded by the first edit (or
  undo) after a clean state; an edit, undo or redo that comes back to them clears `dirty`. -/
  savedLines : Option (Array String) := none
  /-- `git diff -U0 HEAD` hunks of the file as last saved (`none`: not known yet; stale
  while the buffer is dirty, recomputed after a save). -/
  gitHunks : Option (Array Hunk) := none
  /-- What the tab shows: text, a side-by-side diff (read-only), the theme editor, the Welcome
  tab, an image, a Markdown preview, a web page. -/
  kind : DocKind := .text
  /-- The theme editor tab's picker state (`kind = .themeEditor`). -/
  themeEd : ThemeEditorState := {}
  /-- Code actions of (line, edit generation); shown only while both are the cursor's. -/
  codeActions : Option (Nat × Nat × Array UICodeAction) := none
  /-- The version tag of the text: moved by every change of the tab's lines, inside the
  function that changes them (`EditorDoc.withText`: an edit, undo, redo, a reload from the disk, a
  restored recovery copy, Replace in Files), for the active tab and every other. What an engine
  says is said of one tag (`DocVerdict`), and counts for the tab only while that is its tag. -/
  editGen : Nat := 0
  /-- The automatic code-action requests' bookkeeping (debounce, in flight). -/
  caTrack : CodeActionTrack := {}
  /-- The outline (sidebar section, breadcrumbs) from the last symbol answer for this tab. -/
  symbols : Array UISymbol := #[]
  /-- The automatic symbols request: (request id, `editGen` it was asked for, when, ms). -/
  symbolsAsk : Option (Nat × Nat × Nat) := none
  /-- The `editGen` the cached `symbols` were answered for. -/
  symbolsGot : Option Nat := none
  /-- The disk mtime the "changed on disk" notice was shown for (once each). -/
  diskNoticed : Option (Nat × Nat) := none
  /-- The last read of the tab's file after it changed on disk failed, for this reason (not
  UTF-8, too large, a folder in its place, ...): the tab kept its text, which no longer is the
  file's, so it counts as modified and a save asks before overwriting the file. `none` once the
  tab is reloaded, reverted or saved. A check mark of the saved file is not current while this is
  set. -/
  reloadFailed : Option String := none
  /-- A File > New File buffer (`untitled-N.lean`): Save asks for a path first. -/
  untitled : Bool := false
  /-- Restored from a recovery copy at start: the tab's notice (from when, and what changed on
  disk since); shown on the tab while it has unsaved changes, dropped on save. -/
  restored : Option String := none
  /-- The workspace rule governs this tab's `readOnly` (`State.setWorkspace`): a clean
  tab outside the root became read-only (writable again inside a later root); a modified one
  stays writable until `markSaved` re-applies the rule. -/
  roByWorkspace : Bool := false
  /-- An image tab's zoom (`kind = .image _`). -/
  img : ImageView := {}
  /-- The tab's language (`EditorDoc.withLang` at open / Save As; `Change Language
  Mode`): highlighting, engine, abbreviations, outline. -/
  lang : Ideil.Lang.Lang := .lean
  /-- A Markdown preview tab's source file (`kind = .markdown src`). -/
  previewOf : Option System.FilePath := none
  /-- A Markdown preview tab's rendering (`Ideil/UI/RunMarkdown.lean`). -/
  md : MarkdownView := {}
  /-- The Close Tab dialog's `[Save]`: close this tab once its save completed
  (`State.closeAfterSaved`); cleared when the save is cancelled (`State.clearCloseAfterSave`). -/
  closeAfterSave : Bool := false
  /-- `symbols` is the syntactic outline (`Outline.symbols .lean`, `RunChrome.kick`), shown
  until a non-empty engine answer replaces it (`RunNav`). -/
  symbolsSyn : Bool := false
  /-- The `editGen` the syntactic outline was computed for, and when (ms). -/
  symbolsSynAt : Option (Nat × Nat) := none
  /-- A large file's syntactic outline being computed in a task (`AppJob.leanOutline`): the job's
  number (`State.nextJob`, which its answer names), and when it was asked for (ms). -/
  symbolsSynJob : Option (Nat × Nat) := none
  /-- The lexer's catch-up being computed in a task (`AppJob.lexAhead`): the job's number
  (`State.nextJob`, which its answer names), and when it was asked for (ms). -/
  lexAhead? : Option (Nat × Nat) := none
  /-- A large file's engine outline being merged with the syntactic one in a task
  (`AppJob.outlineMerge`): the job's number (`State.nextJob`, which its answer names). -/
  outlineMerge? : Option Nat := none
  /-- The symbols around the cursor (`enclosingSyms`) and the innermost one's index into `symbols`
  (`currentSymIdx?`), for (cursor, a fingerprint of `symbols`): refreshed once per frame by
  `prepareFrame` instead of a search of the symbols each time the breadcrumbs, the outline section
  and the targets ask. -/
  encCache : Option (Pos × UInt64 × Array UISymbol × Option Nat) := none
  /-- The math spans of the tab (`State.prepareFrame`; the display map's input). -/
  math : Ideil.Lang.MathScan.Cache := {}
  /-- The display column up / down keep with the math preview on, for the caret position the last
  vertical move left (any other caret change makes it stale). -/
  goalDisp : Option (Pos × Nat) := none
  /-- The bidirectional and invisible characters of the text, as of the last
  `State.prepareFrame` (the tab's Problems row, `State.problems`). -/
  invisible : Ideil.Core.Invisible.Scan := {}
deriving Inhabited

/-- `d` with the text `b`: the one way an open tab's lines change. The version tag moves with
them (`editGen`), so nothing said of the text before (a check, code actions, an outline) is read
as said of this one, whichever caller changed it and whether or not the tab is shown. A change of
the cursor alone assigns `buf` directly. -/
def EditorDoc.withText (d : EditorDoc) (b : Buffer) : EditorDoc :=
  { d with buf := b, editGen := d.editGen + 1 }

/-- `d` re-pointed at the file `path` (shown as `displayName`): the one way an open tab comes to
name another file (the Explorer's rename of its file or of a folder above it, the first save of an
untitled tab). What an engine said of the file under its old name is not said of this one: the
board's row is under the old path, so the tab has no verdict (`State.verdictOf`) until an engine
reports on the file under its new name; the declaration statuses go too, so no mark, tick or dash
of the old name's engine stays. The text and its version tag are as they were. -/
def EditorDoc.withPath (d : EditorDoc) (path : System.FilePath) (displayName : String) :
    EditorDoc :=
  { d with doc := { d.doc with path, displayName },
           declStatus := none, declFresh := none, progressLine := none }

/-- Whether verdict `v` (what the board says of this tab, `State.verdictOf`) holds a running
engine's statement that it finished this tab's text as it is now (`DocVerdict.finishedAt` for
`editGen`), with no line of a check in progress. -/
def EditorDoc.checked (d : EditorDoc) (v : DocVerdict) : Bool :=
  d.progressLine.isNone && v.finishedAt d.editGen

/-- Whether a second checker's acceptance may be shown for this tab under verdict `v`: the rule
of the tick (`DocVerdict.recheckAccepted`) for the text as it is now, with no line of a check in
progress. The one predicate behind the tab's double tick (`State.tabCheck?`), the tick beside a
declaration (`EditorDoc.declKernel`), the status bar's check item (`checkShown`) and their
hovers. -/
def EditorDoc.recheckAccepted (d : EditorDoc) (v : DocVerdict) : Bool :=
  d.progressLine.isNone && v.recheckAccepted d.editGen d.doc.dirty

/-- Whether the re-check's acceptance of what it judged may be shown for this tab under verdict
`v`: the rule of the judged part (`DocVerdict.judgedAccepted`) for the text as it is now, with no
line of a check in progress. Behind the tick beside a declaration (`EditorDoc.declKernel`) and the
words and counts of a file the re-check judged in part (`TabCheck.partlyJudged`, the bar's check
item). Implied by `recheckAccepted`. -/
def EditorDoc.judgedAccepted (d : EditorDoc) (v : DocVerdict) : Bool :=
  d.progressLine.isNone && v.judgedAccepted d.editGen d.doc.dirty

/-- Whether the tab's declaration statuses are those of the engine run verdict `v` names
(`UIDeclStatuses.run?` against `DocVerdict.run`, both known) and of the text as it is now
(`UIDeclStatuses.gen?`). -/
def EditorDoc.declCurrent (d : EditorDoc) (v : DocVerdict) : Bool :=
  match d.declStatus, v.run with
  | some ds, some r => ds.gen? == some d.editGen && ds.run? == some r
  | _, _ => false

/-- What a second checker says of declaration `x` of this tab under verdict `v`, as the gutter
and a press on its mark show it. A rejection, and a run still in flight, are shown as the bridge
merged them (`UIDeclStatus.kernel`). An acceptance is decided here, by the document's own rule and
never by the merged state alone. Under the rule of the judged part (`judgedAccepted`) for current
statuses (`declCurrent`): `notJudged` for a declaration holding an item the re-check does not judge
(`UIDeclStatus.unjudged`: an `unsafe` constant, a `partial` body, an `example`), `verified` for one
with constants every one of which went into the export and was accepted; else `notRun`. So a tick
beside a declaration means that everything it introduced was judged and accepted, and the gutter
never shows an acceptance the tab's words do not state. -/
def EditorDoc.declKernel (d : EditorDoc) (v : DocVerdict) (x : UIDeclStatus) : UIKernelState :=
  match x.kernel with
  | .failed => .failed
  | .fileRejected => .fileRejected
  | .pending => .pending
  | _ =>
    if !d.declCurrent v || !d.judgedAccepted v then .notRun
    else if !x.unjudged.isEmpty then .notJudged
    else if !x.constants.isEmpty then .verified
    else .notRun

/-- A tab with no file behind it: File > New File's `untitled-N.lean`
(`untitled`), or the placeholder `untitled.lean` left when the last tab closes (the default
`EditorDoc`, never loaded from disk). Such a tab has no directory: it is not resolved against
the process's cwd (breadcrumbs, the pick start) and the workspace rule leaves it writable. -/
def EditorDoc.isUntitled (d : EditorDoc) : Bool :=
  d.untitled || (d.kind == .text && !d.doc.existed && d.doc.path.toString == "untitled.lean")

/-- An editor group that is not focused: its tabs and its active index
(`State.other?`; `State.docs`/`active` are always the focused group's). -/
structure EditorGroup where
  /-- The group's tabs (never empty). -/
  docs : Array EditorDoc := #[{}]
  /-- The index of its active tab in `docs`. -/
  active : Nat := 0
  /-- The group's pixel tab strip scroll (`State.tabScrollPx?`). -/
  tabScrollPx? : Option (Nat × Nat) := none
deriving Inhabited

end Ideil.UI
