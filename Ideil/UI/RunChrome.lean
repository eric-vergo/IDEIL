import Ideil.UI.RunMenu
import Ideil.UI.RunInfoview
import Ideil.UI.RunNav
import Ideil.UI.CodeActions
import Ideil.UI.Chrome
import Ideil.UI.View
import Ideil.UI.Outline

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

/-- Ask for the symbols when they are shown and older than the text. -/
def kick (s : State) : State :=
  let c := s.prefs.chrome
  let l := layout s
  let shown := c.breadcrumbs && !l.breadcrumbs.isEmpty || c.outlineSection && !l.sidebar.isEmpty
  if !shown || s.readOnly || s.mode != .normal || !(s.cur.kind matches .text) then s else
  let g := s.cur.editGen
  if s.cur.symbolsGot == some g then s else
  -- round 4 C1: a language without an engine gets its outline here, purely
  if !s.cur.lang.hasEngine then
    s.modifyDoc fun d => { d with symbols := Outline.symbols d.lang d.buf.lines, symbolsGot := some g }
  else
  if s.engineLabel.startsWith "external" then s else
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
  let item := if s.prefs.chrome.statusItems then Chrome.blueprintItem s.blueprint else " | " ++ Chrome.blueprintPlain s.blueprint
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
  if !s.prefs.chrome.statusItems then return none
  let within (pat : String) (len : Nat) : Bool :=
    (findSub t pat).any fun i => i ≤ col && col < i + len
  let ln := s!"Ln {s.buf.cur.line + 1}, Col {s.buf.cur.col + 1}"
  if within ln ln.length then return some .gotoLine
  let (e, w) := Chrome.problemCounts s
  let pr := s!"⊗ {e} ⚠ {w}"
  if within pr pr.length then return some .problems
  if !s.git.branch.isEmpty then
    let br := s!"⑂ {s.git.branch}"
    if within br br.length then return some .gitRefresh
  return none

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
    match statusHit s m.col with
    | some .gotoLine => some (run .gotoLine s)
    | some .problems => some (run .problems s)
    | some .gitRefresh => some (run .gitRefresh s)
    | some .lang => some (run .changeLanguage s)  -- round 4 C1
    | some .blueprint => some (run .blueprintOpen s)  -- round 4 B1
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
