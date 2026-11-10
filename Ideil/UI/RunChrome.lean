import Ideil.UI.RunMenu
import Ideil.UI.RunInfoview
import Ideil.UI.RunNav
import Ideil.UI.CodeActions
import Ideil.UI.Chrome
import Ideil.UI.View
import Ideil.UI.PxChrome  -- round 5 V1
import Ideil.UI.Outline
import Ideil.UI.RunBlueprintFresh  -- round 5 B9

/-!
# VS Code chrome: presses and the symbols request (WP3-U8)

* `kick` (hook in `State.update`): while the outline section or the breadcrumbs are shown, ask
  for the active document's symbols once per text version (`EditorDoc.editGen`), as an
  automatic navigation request that waits for a free slot (E3's rule: never over an unanswered
  request or a pending completion). The answer is cached in `EditorDoc.symbols` (`RunNav`).
* `mouse` (hook in `State.updateCore`, before the panes' own handlers; `run` is `Command.run`):
  left presses on the breadcrumbs, the sidebar's OUTLINE section, the status items, the
  infoview's `⌖ ‖` and `[ Restart File ]`, and the panel's ` ⤢ ×`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunChrome

/-- An unanswered symbols request is repeated after this many milliseconds. -/
def retryMs : Nat := 3000

-- WP5-O1 begin
/-- Above this many lines the syntactic outline is recomputed at most every `synThrottleMs`. -/
def synBigLines : Nat := 10000
def synThrottleMs : Nat := 250

/-- WP5-O1: the syntactic Lean outline for the current text, while no engine answer is shown
(the tab's symbols are empty or syntactic). It does not touch `symbolsGot`/`symbolsAsk`, so the
engine request below still goes out; a non-empty answer replaces it (`RunNav`). -/
def synKick (s : State) (g : Nat) : State :=
  let d := s.cur
  if d.lang != .lean then s else
  -- F-12 (QA8-101): engine rows for an older text follow the current one at once (deleted or
  -- undone declarations go, moved ones re-anchor), until the next answer replaces them
  if !(d.symbols.isEmpty || d.symbolsSyn) then
    if d.symbolsGot.isNone || d.symbolsGot == some g || (d.symbolsSynAt.map (·.1)) == some g then s else
    if d.buf.lines.size > synBigLines && (d.symbolsSynAt.any fun (_, t) => s.nowMs < t + synThrottleMs) then s else
    s.modifyDoc fun d =>
      { d with symbols := Outline.reanchorLean d.symbols (Outline.symbols .lean d.buf.lines) d.buf.lines,
               symbolsSynAt := some (g, s.nowMs) }
  else
  let due := match d.symbolsSynAt with
    | some (sg, t) => sg != g && (d.buf.lines.size ≤ synBigLines || s.nowMs ≥ t + synThrottleMs)
    | none => true
  if !due then s else
  s.modifyDoc fun d =>
    { d with symbols := Outline.symbols .lean d.buf.lines, symbolsSyn := true, symbolsSynAt := some (g, s.nowMs) }
-- WP5-O1 end

/-- Ask for the symbols when they are shown and older than the text. -/
def kick (s : State) : State :=
  let c := s.prefs.chrome
  let l := layout s
  let shown := c.breadcrumbs && !l.breadcrumbs.isEmpty || c.outlineSection && !l.sidebar.isEmpty
  -- WP5-O1: read-only tabs get the pure outlines too (no engine request below)
  if !shown || s.mode != .normal || !(s.cur.kind matches .text) then s else
  let g := s.cur.editGen
  if s.cur.symbolsGot == some g then s else
  -- round 4 C1: a language without an engine gets its outline here, purely
  if !s.cur.lang.hasEngine then
    s.modifyDoc fun d => { d with symbols := Outline.symbols d.lang d.buf.lines, symbolsGot := some g }
  else
  -- WP5-O1: Lean shows its syntactic outline at once; the engine's answer replaces it (also the
  -- external engine's, `textDocument/documentSymbol`: no bail-out for it any more)
  let s := synKick s g
  if s.readOnly then s else
  -- asked for this version less than `retryMs` ago: wait (the bridge drops a request made
  -- before it knows the document, and an engine still elaborating answers no symbols, which
  -- are not cached, so the request is repeated)
  if s.cur.symbolsAsk.any fun (_, ag, t) => ag == g && s.nowMs < t + retryMs then s else
  let mine (id : Nat) := s.cur.symbolsAsk.any (·.1 == id)
  let free := s.completionPending?.isNone && s.navReq?.all fun r => r.id ≤ s.navAnswered || mine r.id
  if !free then s else
  let id := s.navNextId
  let s := s.navRequest .symbols (auto := true)
  s.modifyDoc fun d => { d with symbolsAsk := some (id, g, s.nowMs) }

/-- First codepoint index of `pat` in `t`. -/
def findSub (t pat : String) : Option Nat := Id.run do
  let cs := t.toList.toArray
  let ps := pat.toList.toArray
  if ps.isEmpty then return none
  for i in [0:cs.size + 1 - min cs.size ps.size] do
    if (List.range ps.size).all fun j => cs[i + j]! == ps[j]! then return some i
  return none

/-- What a status item does. -/
inductive StatusHit | gotoLine | problems | gitRefresh
  /-- Round 4 C1: the language item (`{} Markdown`, or the plain bar's `| Markdown`). -/
  | lang
  /-- Round 4 B1: the blueprint item (`▤ blueprint [:port]`, or the plain bar's `| blueprint`). -/
  | blueprint
  -- M2 begin
  /-- Round 4 M2: the engine label (→ Restart Engine), the kernel / check labels (→ their menu),
  `N fixes` (→ Quick Fix…), `F1 help` (→ the key reference), the file name (→ its menu); the
  branch (`gitRefresh`) opens the git menu. Both bars. -/
  | engine | kernel | check | fixes | help | file
  -- M2 end
  /-- Round 4 B5: the sorry tracker's item (`? N sorries`, or the plain bar's `| ? N sorries`). -/
  | sorries
deriving Repr, BEq, Inhabited

/-- Last codepoint index of `pat` in `t`. -/
def findSubLast (t pat : String) : Option Nat := Id.run do
  let cs := t.toList.toArray
  let ps := pat.toList.toArray
  if ps.isEmpty || ps.size > cs.size then return none
  let mut found := none
  for i in [0:cs.size + 1 - ps.size] do
    if (List.range ps.size).all fun j => cs[i + j]! == ps[j]! then found := some i
  return found

/-- Round 4 C1: the cells (first column, width) of the language item in the status text shown
(both chrome modes). -/
def langItemCols (s : State) : Option (Nat × Nat) :=
  let t := statusText s
  let name := s.cur.lang.name
  if s.prefs.chrome.statusItems then
    let item := "{} " ++ name
    (findSubLast t item).map fun i => (i, item.length)
  else
    let lp := statusLangPart s
    if lp.isEmpty then none else
    (findSubLast t lp).map fun i => (i + 3, name.length)

/-- Round 4 B1: the cells (first codepoint index, width) of the blueprint item in the status text
shown (both chrome modes; `none` when the bar has none). -/
def blueprintItemCols (s : State) : Option (Nat × Nat) :=
  let t := statusText s
  let item := if s.prefs.chrome.statusItems then Chrome.blueprintItem (Chrome.bpOf s) else " | " ++ Chrome.blueprintPlain (Chrome.bpOf s)
  if item.trimAscii.isEmpty then none else
  (findSubLast t item).map fun i => if s.prefs.chrome.statusItems then (i, item.length) else (i + 3, item.length - 3)

/-- Round 4 B5: the cells (first codepoint index, width) of the sorry item in the status text
shown (both chrome modes; `none` when the bar has none). -/
def sorryItemCols (s : State) : Option (Nat × Nat) :=
  let t := statusText s
  let item := Chrome.sorryItem s.sorries
  if item.isEmpty then none else
  let pat := if s.prefs.chrome.statusItems then item else " | " ++ item
  (findSubLast t pat).map fun i => if s.prefs.chrome.statusItems then (i, item.length) else (i + 3, item.length)

/-- The status item under column `col` (`prefs.chrome.statusItems`; the language and blueprint
items in both modes). -/
def statusHit (s : State) (col : Nat) : Option StatusHit := Id.run do
  let t := statusText s
  -- round 4 B1: the bar may hold a wide glyph (`▤`): the cell becomes a codepoint index
  let col := Ideil.Term.listColAtWidth t.toList col
  if (langItemCols s).any fun (i, w) => i ≤ col && col < i + w then return some .lang
  -- round 4 B1: `▤ blueprint` (chrome) / `| blueprint` (plain): the item, both modes
  if let some (i, w) := RunChrome.blueprintItemCols s then
    if i ≤ col && col < i + w then return some .blueprint
  -- round 4 B5: `? N sorries` (chrome) / `| ? N sorries` (plain): the item, both modes
  if let some (i, w) := RunChrome.sorryItemCols s then
    if i ≤ col && col < i + w then return some .sorries
  let within (pat : String) (len : Nat) : Bool :=
    (findSub t pat).any fun i => i ≤ col && col < i + len
  -- round 4 M2: the labels both bars carry (`| engine ✓ | kernel: … | check: …`, `N fixes`, `F1 help`)
  if let some h := m2StatusHit s t col then return some h
  if !s.prefs.chrome.statusItems then return none
  let ln := s!"Ln {s.buf.cur.line + 1}, Col {s.buf.cur.col + 1}"
  if within ln ln.length then return some .gotoLine
  let (e, w) := Chrome.problemCounts s
  let pr := s!"⊗ {e} ⚠ {w}"
  if within pr pr.length then return some .problems
  if !s.git.branch.isEmpty then
    let br := s!"⑂ {s.git.branch}"
    if within br br.length then return some .gitRefresh
  return none
where
  /-- Round 4 M2: the engine / kernel / check / fixes / help / file items of the status text `t`
  (codepoint index `col`). -/
  m2StatusHit (s : State) (t : String) (col : Nat) : Option StatusHit := Id.run do
    let within (pat : String) : Bool :=
      !pat.isEmpty && (findSub t pat).any fun i => i ≤ col && col < i + pat.length
    let engShort := match s.engineLabel.splitOn " (pid " with | a :: _ :: _ => a | _ => s.engineLabel
    if within ("| " ++ s.engineLabel ++ " |") || within ("| " ++ engShort ++ " |") then return some .engine
    if within s.kernelLabel then return some .kernel
    if within (checkShown s) || within (compactCheck (checkShown s)) then return some .check
    if within s.fixesStatus then return some .fixes
    if within "F1 help" then return some .help
    -- the file name: the whole shown path (it may be shortened to `…/dir/File.lean`), from the
    -- double-space boundary before its last component to that component's end, before the `Ln` item
    if s.cur.kind == .text && !s.cur.untitled then
      let base := (System.FilePath.mk s.doc.displayName).fileName.getD s.doc.displayName
      let lnAt := (findSub t "Ln ").getD t.length
      if let some i := findSub t base then
        if i < lnAt then
          let cs := t.toList.toArray
          let mut start := i
          while start > 0 && !(start ≥ 2 && cs[start - 1]! == ' ' && cs[start - 2]! == ' ') do start := start - 1
          if start ≤ col && col < i + base.length then return some .file
    return none

/-- Round 5 V1: the status item under a mouse event: with a point and the pixel status bar
(`PxChrome.statusCol?`) the item under the point, else `statusHit` of its column. -/
def statusHitM (s : State) (m : Mouse) : Option StatusHit :=
  match m.pt, s.pxGeom with
  | some (x, y), some _ =>
    if (layout s).px.any (·.status.contains x y) then (PxChrome.statusCol? s x y).bind (statusHit s) else statusHit s m.col
  | _, _ => statusHit s m.col

/-- The panel header's button under column `col`: `⤢` (maximise) or `×` (hide). -/
def panelButtonAt (s : State) (l : Layout) (col : Nat) : Option Bool :=
  if !s.prefs.chrome.panelButtons || l.panel.w < 8 then none else
  let x := l.panel.x + l.panel.w
  if col + 3 == x || col + 4 == x then some true
  else if col + 1 == x || col + 2 == x then some false
  else none

/-- `⤢`: the panel takes all but 5 rows, or back to its previous height. -/
def toggleMaxPanel (s : State) : State :=
  match s.panelRowsPrev with
  | some p => { s with prefs := { s.prefs with panelRows := p }, panelRowsPrev := none }.ensureVisible
  | none => { s with prefs := { s.prefs with panelRows := some (s.rows - min s.rows 5) },
                     panelRowsPrev := some s.prefs.panelRows }.ensureVisible

/-- Jump to `p` in the active document (Go Back returns). -/
def jumpTo (s : State) (p : Pos) : State × Array Cmd :=
  ({ s.pushNav.setCursorAt p with focus := .editor, centerJump := true }.ensureVisible, #[])

/-- `‖`: pause / resume the goal requests. -/
def togglePause (s : State) : State :=
  let paused := !s.cur.info.paused
  let s := s.modifyDoc fun d => { d with info := { d.info with paused } }
  { s with message := if paused then "Infoview paused (‖ resumes)" else "Infoview resumed" }

/-- A left press on a chrome part; `none`: not on one. -/
def mouse (run : Command → State → State × Array Cmd) (s : State) (m : Mouse) :
    Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome || m.kind != .press || m.button != .left ||
      m.mods.ctrl || m.mods.shift then none else
  let l := layout s
  let c := s.prefs.chrome
  match l.hit m.col m.row s.isGui with
  | some .breadcrumbs =>
    match Chrome.crumbAt s (m.col - l.breadcrumbs.x) with
    -- F-2 (QA6-204): quick open with the scan (as Ctrl-P), filtered to that folder
    | some (.dir pfx) => some (s.openQuickOpen pfx)
    | some (.symbol _) =>
      -- F-2 (QA6-222): the cached symbols at once, the current one selected
      let (s', c) := run .outline s
      match s'.overlay, Chrome.currentSymbol? s with
      | some (.quickPick q), some k =>
        if s.cur.symbols.isEmpty then some (s', c) else
        let q := { q with symbols := State.symbolItems s.cur.symbols }.refresh
        some ({ s' with overlay := some (.quickPick (q.moveSel k s.rows)) }, c)
      | _, _ => some (s', c)
    | _ => some (s, #[])
  | some .sidebar =>
    let rc := Chrome.outlineRect s l
    if !rc.contains m.col m.row then none else
    if m.row == rc.y then some ({ s with outlineOpen := !s.outlineOpen, focus := .sidebar }, #[]) else
    let k := Chrome.outlineScroll s (rc.h - 1) + (m.row - rc.y - 1)
    match s.cur.symbols[k]? with
    | some x => some (jumpTo s x.selection.1)
    | none => some (s, #[])
  | some .status =>
    match statusHitM s m with  -- round 5 V1: a point on the pixel status bar
    | some .gotoLine => some (run .gotoLine s)
    | some .problems => some (run .problems s)
    | some .gitRefresh => some (s.showMenu (ContextMenu.forStatusBranch s.isGui) m.col m.row .status, #[])  -- round 4 M2: the git menu
    | some .lang => some (run .changeLanguage s)  -- round 4 C1
    | some .blueprint => some ((s.bpStatusClick? m.col m.row).map (·, #[]) |>.getD (run .blueprintOpen s))  -- round 4 B1; round 5 B9: the stale menu
    -- round 4 M2: every item
    | some .engine => some (run .restartEngine s)
    | some .kernel | some .check =>
      some (s.showMenu (ContextMenu.forStatusKernel s.kernelLabel s.checkLabel s.isGui) m.col m.row .status, #[])
    | some .fixes => some (run .quickFix s)
    | some .help => some (run .help s)
    | some .file =>
      some (s.showMenu (ContextMenu.forStatusFile s.active (s.absPath s.doc.path) s.isGui (!s.readOnly)) m.col m.row .status, #[])
    | some .sorries => some (run .sorryTracker s)  -- round 4 B5
    | none => none
  | some .infoview =>
    if !c.infoButtons then none else
    match RunInfoview.rowUnder s m.col m.row with
    | some 0 =>
      match Infoview.titleButtonAt s.infoState (m.col - l.infoview.x - 1) with
      | some Infoview.Toggle.pin => some (RunInfoview.pin s)
      | some .pause => some (togglePause s, #[])
      | _ => none
    | some i =>
      if (s.infoState.rowToggles s.infoWidth).getD i none == some .restart then
        some (run .restartEngine { s with focus := .infoview })
      else none
    | none => none
  | some .panelHeader =>
    match panelButtonAt s l m.col with
    | some true => some (toggleMaxPanel s, #[.redraw])
    | some false => some (s.hidePanel)
    | none => none
  -- round 4 B1 (B-common): the panel's button row (`[Cancel]` on a running build)
  | some .panel =>
    if m.row == l.panel.y + 1 then
      (Panel.buttonAt s.panel.tab s.build.data.running (m.col - l.panel.x)).map (run · s)
    else none
  | _ => none

/-- Round 4 B1 (B-common): the GUI pointer is a hand over a panel button. -/
def panelRowButton (s : State) (col row : Nat) : Bool :=
  let l := layout s
  !l.panel.isEmpty && row == l.panel.y + 1 && col ≥ l.panel.x &&
    (Panel.buttonAt s.panel.tab s.build.data.running (col - l.panel.x)).isSome

/-- The GUI pointer: a hand over the infoview's `⌖ ‖` and `[ Restart File ]`. -/
def infoClickable (s : State) (col row : Nat) : Bool :=
  s.prefs.chrome.infoButtons &&
  match RunInfoview.rowUnder s col row with
  | some 0 => (Infoview.titleButtonAt s.infoState (col - (layout s).infoview.x - 1)).isSome
  | some i => (s.infoState.rowToggles s.infoWidth).getD i none == some .restart
  | none => false

/-- Enter on the infoview's `[ Restart File ]` row. -/
def infoKey (run : Command → State → State × Array Cmd) (s : State) (k : Key) :
    Option (State × Array Cmd) :=
  if s.focus != .infoview || k != .enter || !s.prefs.chrome.infoButtons then none else
  let st := s.infoState
  if (st.rowToggles s.infoWidth).getD st.sel none == some .restart then some (run .restartEngine s)
  else none

end RunChrome

end Ideil.UI
