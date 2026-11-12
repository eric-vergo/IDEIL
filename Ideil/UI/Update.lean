import Ideil.UI.Run

/-!
# Reducer

`update` is pure: it maps an event to a new state plus commands for the IO shell
(`Ideil.UI.App`). It can be tested without a terminal. `updateKey` is the key-only entry (and
what the older tests drive); both go through `keyEvent`.

Key dispatch (WP2-P1), in order:
1. the modes that capture keys (`confirmQuit`, `confirmClose`, the key reference `help`);
2. an open overlay (quick pick, prompt, popup, context menu);
3. a pending `Ctrl-K` chord, then `KeyMap.lookup` for the focused pane → `Command.run`;
4. `modKey` (Shift-selection, Alt-1..9);
5. the text-editing keys (`normalKey`, or `paneKey` when a pane has the focus). An unbound
   Alt+char is replayed as Esc then the char (WP2-A rule).
The building blocks live in `Ideil/UI/Reduce.lean`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- Text-editing keys for the focused pane. -/
def baseKey (s : State) (k : Key) : State × Array Cmd :=
  -- WP3-U7: Esc closes a diff tab (read-only, never dirty: no prompt)
  if s.focus == .editor then (if k == .esc && s.cur.kind.isDiff then s.closeTabNow s.active else normalKey s k) else
  -- P4: the panel's tabs and list rows
  match s.panelKey k with
  | some r => r
  | none =>
  -- P6: the file tree
  match s.treeKey k with
  | some r => r
  | none =>
  match RunChrome.infoKey Command.run s k with  -- WP3-U8: Enter on `[ Restart File ]`
  | some r => r
  | none =>
  -- U11: Enter on a message row, Left/Right on a toggle row of the infoview
  match RunInfoview.key s k with
  | some r => r
  | none => paneKey normalKey s k

/-- Undo a go-to-line preview: the cursor goes back to where the quick pick opened. -/
def restorePreview (s : State) (q : QuickPickState) : State :=
  match q.previewOrigin? with
  | some o => if s.buf.cur == o then s else (s.setBuf (s.buf.setCursor o)).setAnchor none
  | none => s

/-- Show the go-to-line target while typing (`:` in quick open, or Ctrl-G). -/
def previewLine (s : State) (q : QuickPickState) : State :=
  if q.previewOrigin?.isNone then s else
  match q.effMode, q.lineTarget? with
  | .line, some p => { (s.setBuf (s.buf.setCursor p)).setAnchor none with centerJump := true }  -- F1b (QA5-08)
  | _, _ => s.restorePreview q

/-- Enter in a quick pick: run the selected command, switch to the tab, jump to the line. -/
def quickPickAccept (s : State) (q : QuickPickState) : State × Array Cmd :=
  let s0 := { s with overlay := none }
  match s0.compareAccept? q with  -- WP3-U7: "Compare: Active File with…" picked the other file
  | some r => r
  | none =>
  match s0.workspacePickAccept? q with  -- WP4-W1: path prompt rows, recent projects, forget
  | some r => r
  | none =>
  match q.effMode with
  | .input _ onAccept =>
    -- QA9-104: the Find / Replace in Files query remembers how it was typed
    let s0 := if s0.search.phase matches .askQuery _ then s0.setSearch fun st => { st with typed? := q.typed? }
      else s0
    match onAccept q.query with
    | some c => c.run { s0 with pickAccepted? := some q.query }  -- P7: rename's new name
    | none => (s0, #[])
  | _ =>
    match (q.selected?.map (·.action) : Option PickAction) with
    | some (.command c) => s0.recordThen c (q.effMode == .commands) fun s => c.run (s.restorePreview q)  -- round 4 W3: MRU
    | some (.forgetMru k) => s0.forgetMruInPick q k  -- round 4 W3: an MRU row's ×
    | some (.tab i) => (s0.restorePreview q).switchTab i
    | some (.openPath p) => (s0.restorePreview q).openPath p  -- P6
    | some (.codeAction i) => (s0.restorePreview q).applyCodeAction i  -- E3
    | some (.leanDecl root n) =>  -- F-2: a web page's declarations
      (s0.withMessage s!"Looking for {n} in the project…", #[.io (.findDecl root n)])
    | some (.openAt p pos ro) =>  -- P7: a definition target
      s0.gotoLocation { path := p, selection := (pos, pos), readOnly := ro }
    | some (.jump p) =>
      -- P4: go to line (and other quick-pick jumps) can be undone with Go Back
      let s0 := { s0 with nav := s0.nav.push ⟨s0.doc.path, q.previewOrigin?.getD s0.buf.cur⟩,
                          centerJump := true }  -- F1b (QA5-08)
      ((s0.setBuf (s0.buf.setCursor p)).modifyDoc fun d => { d with anchor := none, undo := d.undo.breakGroup },
       #[])
    | _ => (s0.restorePreview q, #[])

/-- Keys while a quick pick is open: typing filters (and switches mode on Ctrl-P's `>`, `@`,
`:` prefixes), Up/Down/PgUp/PgDn select, Enter accepts, Esc closes (restoring a go-to-line
preview), F1 toggles the palette, Ctrl-Q still quits. Other keys are ignored. -/
def quickPickKeyPlain (s : State) (q : QuickPickState) (k : Key) (m : Mods) : State × Array Cmd :=
  let rows := q.itemRows s.rows
  let put (q : QuickPickState) : State × Array Cmd := ({ s with overlay := some (.quickPick q) }, #[])
  let edit (query : String) : State × Array Cmd :=
    let q := { q with query, selectAll := false }.refresh
    ({ s.previewLine q with overlay := some (.quickPick q) }, #[])
  -- F1b (QA5-06): with the query selected, typing / pasting replaces it and Backspace clears it
  let base := if q.selectAll then "" else q.query
  match s.pathPickKey? q k with  -- WP4-W1: Tab / Right complete in the path prompt
  | some r => r
  | none =>
  match k with
  | .esc => ({ (s.restorePreview q).clearCloseAfterSave with overlay := none, compareFrom? := none }, #[])  -- WP3-U7; F-3 (QA7-305)
  | .enter => s.quickPickAccept q
  | .char c => if m.alt || m.ctrl then (s, #[]) else edit (base.push c)
  | .paste t =>
    edit (base ++ String.ofList (t.toList.map fun c => if c == '\n' || c == '\r' || c == '\t' then ' ' else c))
  | .backspace => if q.query.isEmpty then (s, #[]) else edit (if q.selectAll then "" else String.ofList q.query.toList.dropLast)
  | .ctrl 'a' => put { q with selectAll := !q.query.isEmpty }  -- F1b (QA5-06)
  | .left | .right => put { q with selectAll := false }  -- F1b (QA5-06): keep the text
  | .up => put (q.moveSel (-1) rows)
  | .down => put (q.moveSel 1 rows)
  | .pageUp => put (q.moveSel (-(Int.ofNat rows)) rows)
  | .pageDown => put (q.moveSel (Int.ofNat rows) rows)
  | .home => put ({ q with selectAll := false }.moveSel (-(Int.ofNat q.filtered.size)) rows)
  | .endKey => put ({ q with selectAll := false }.moveSel (Int.ofNat q.filtered.size) rows)

  | .fn 1 =>
    let s := { s.restorePreview q with overlay := none }
    if q.effMode == .commands && !q.quickOpen then (s, #[]) else (s.openQuickPick .commands, #[])
  | .ctrl 'q' => Command.quit.run { s.restorePreview q with overlay := none }
  | .fn 5 => s.quickOpenRescan q  -- P6
  -- F-3 (QA6-304): Ctrl-V / Cmd-V pastes the platform clipboard (it comes back as `.paste`)
  | .ctrl 'v' => (s, #[.requestPaste])
  | _ => (s, #[])

/-- `quickPickKeyPlain` plus F-3 (QA6-304): Lean abbreviations in the query with the editor's
rules (`Ideil.Edit.Abbrev.step`: `\R` then Space / Tab / Enter → `ℝ`, eager `\alpha` → `α`,
Backspace shrinks, Esc drops the pending `\`). -/
def quickPickKeyAbbrev (s : State) (q : QuickPickState) (k : Key) (m : Mods) : State × Array Cmd :=
  let put (q : QuickPickState) : State × Array Cmd :=
    ({ s.previewLine q with overlay := some (.quickPick q) }, #[])
  let setQuery (query : String) (at? : Option Nat) : QuickPickState :=
    { q with query, selectAll := false, abbrevAt? := at? }.refresh
  let plain (k : Key) :=
    let q0 := { q with abbrevAt? := none }
    { s with overlay := some (.quickPick q0) }.quickPickKeyPlain q0 k m
  let cs := q.query.toList
  -- A3: no abbreviations in the Find in Files query while the Search tab's `.*` is on (`\d`)
  let abbrevOn := s.abbrevEnabled && !(s.panel.search.regex && s.panel.search.phase matches .askQuery _)
  match (if abbrevOn && !m.alt && !m.ctrl then q.abbrevAt? else none) with
  | none =>
    if abbrevOn && !m.alt && !m.ctrl && k == .char '\\' then
      let base := if q.selectAll then "" else q.query
      put (setQuery (base.push '\\') (some base.length))
    else
      let (s', c) := s.quickPickKeyPlain q k m
      -- a plain edit ends any pending abbreviation
      let s' := match s'.overlay with
        | some (.quickPick q') => { s' with overlay := some (.quickPick { q' with abbrevAt? := none }) }
        | _ => s'
      (s', c)
  | some i =>
    if i ≥ cs.length || cs[i]! != '\\' then plain k else
    let p : Ideil.Edit.Abbrev.Pending := { start := ⟨0, i⟩, len := cs.length - i }
    match Ideil.Edit.Abbrev.step p (String.ofList (cs.drop (i + 1))) k with
    | .keep _ =>
      match k with
      | .char c => put (setQuery (q.query.push c) (some i))
      | .backspace => put (setQuery (String.ofList cs.dropLast) (some i))
      | _ => plain k
    | .replace v _ thenInsert =>
      let q' := setQuery (String.ofList (cs.take i) ++ v) none
      match thenInsert with
      | some k' => s.quickPickKeyPlain q' k' m
      | none => put q'
    | .cancel k' => plain k'

/-- `quickPickKeyAbbrev`, keeping `QuickPickState.typed?`: the query as typed, where an
abbreviation that expanded is still its `\` sequence (QA9-104). Backspace after an expansion
forgets it (the two texts no longer line up). -/
def quickPickKey (s : State) (q : QuickPickState) (k : Key) (m : Mods) : State × Array Cmd :=
  -- Enter may expand a pending abbreviation and accept at once: the accepted state carries the text
  let q := if k == .enter && q.abbrevAt?.isSome then { q with typed? := some (q.typed?.getD q.query) } else q
  let (s', cs) := s.quickPickKeyAbbrev q k m
  match s'.overlay with
  | some (.quickPick q') =>
    let raw := if q.selectAll then "" else q.typed?.getD q.query
    let raw' : Option String := match k with
      | .char c => if m.alt || m.ctrl then some raw else some (raw.push c)
      | .paste t => some (raw ++ String.ofList (t.toList.map fun c =>
          if c == '\n' || c == '\r' || c == '\t' then ' ' else c))
      | .backspace => none
      | _ => some (q.typed?.getD q.query)
    let typed? := raw'.bind fun r => if r == q'.query then none else some r
    ({ s' with overlay := some (.quickPick { q' with typed? }) }, cs)
  | _ => (s', cs)

/-- Name of a key for messages (`Ctrl-K x is not bound`). -/
def keyName : Key → String
  | .char c => c.toString
  | .ctrl c => s!"Ctrl-{c.toUpper}"
  | .fn n => s!"F{n}"
  | .tab => "Ctrl-I"
  | k => (repr k).pretty

/-- Round 5 F-3 (QA8-312): the macOS text-navigation keys in the GUI editor, as VS Code's defaults on
macOS (they come before the key map, whose `Ctrl-` rows are Cmd keys there): Cmd-Left / Right line
start (first non-blank, toggling, `cursorHome`) / end, Cmd-Up / Down the file's top / bottom, each
with Shift selecting, and Option-Shift-Left / Right selecting by word; Cmd-Backspace / Cmd-Delete
delete to the line's start / end (`deleteAllLeft` / `deleteAllRight`). Round 6 F-2: the macOS GUI
only (`KeyMap.macGui`); keys that are commands (Option-Left / Right word moves, Control-minus Go
Back) are `KeyMap.table` rows of the macOS GUI now, so the menus and the palette show what runs;
Control-1..9 switch to tab n from any pane (VS Code's `openEditorAtIndex`; Option-<digit> types a
character on macOS), Cmd-3..9 do nothing (no third group). `none`: not one of them. -/
def macTextKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if !KeyMap.macGui s.isGui || s.mode != .normal || s.overlay.isSome then none else
  -- F-2: Control-<digit> (Cmd-1 / Cmd-2 are the editor groups' keys in the key map)
  let digit := match k with | .char c => if '1' ≤ c && c ≤ '9' then some (c.toNat - '1'.toNat) else none | _ => none
  if let some i := digit then
    if m.ctrl && !m.cmd && !m.alt && !m.shift then
      some (if i < s.docs.size then s.switchTab i else s.say s!"No tab {i + 1}")
    else if m.cmd && i ≥ 2 then some (s, #[])
    else none
  else
  if s.focus != .editor then none else
  let sh := m.shift
  if m.cmd && !m.alt then
    match k with
    | .left => some (s.moveSel sh Ideil.Edit.LineOps.homeToggle)
    | .right => some (s.moveSel sh (·.moveEnd))
    | .up => some (s.moveSel sh (·.moveDocStart))
    | .down => some (s.moveSel sh (·.moveDocEnd))
    | .backspace => if sh then none else some (s.deleteWord (·.moveHome))
    | .delete => if sh then none else some (s.deleteWord (·.moveEnd))
    | _ => none
  else if m.alt && !m.ctrl && sh then
    match k with
    | .left => some (s.moveSel true (·.wordLeft))
    | .right => some (s.moveSel true (·.wordRight))
    | _ => none
  else none

/-- Steps 3-5 of the dispatch (no overlay open). -/
def commandKey (s : State) (k : Key) (m : Mods) : State × Array Cmd :=
  let e := Event.key k m
  match s.chord? with
  | some _ =>
    let s := { s with chord? := none }
    if k == .esc then (s, #[]) else
    match KeyMap.lookupChord s.focus e (KeyMap.macGui s.isGui) with
    | some c => c.run s
    | none => s.say s!"Ctrl-K {keyName k} is not bound"
  | none =>
    if KeyMap.isChordPrefix e then
      ({ s with chord? := some k, message := "Ctrl-K was pressed; waiting for the second key" }, #[])
    else
    match s.themeEditorKey k m <|> s.imageKey k m <|> s.mdKey k m with  -- WP3-U10b: the theme editor tab and its picker; C3: image tab; C2: preview
    | some r => r
    | none =>
    match s.welcomeKey Command.run k m with  -- WP4-W1: Enter / Esc on the Welcome tab
    | some r => r
    | none =>
    match s.macTextKey k m with  -- F-3 (QA8-312)
    | some r => r
    | none =>
    match KeyMap.lookup s.focus e (KeyMap.macGui s.isGui) with  -- F-2: the macOS GUI's own rows
    | some c => c.run s
    | none =>
      match s.modKey k m with
      | some r => r
      | none =>
        match k with
        | .char c =>
          if m.alt then
            let (s1, c1) := s.baseKey .esc
            let (s2, c2) := s1.baseKey (.char c)
            (s2, c1 ++ c2)
          else s.baseKey k
        | _ => s.baseKey ((Event.key k m).toKey?.getD k)

/-- A key with no capturing mode: an open overlay takes it, else `commandKey`. -/
def dispatchKey (s : State) (k : Key) (m : Mods := {}) : State × Array Cmd :=
  match s.overlay with
  | some (.quickPick q) =>
    let (s', c) := s.quickPickKey q k m
    let (s', c2) := s'.kickSymbols.pathKick  -- P7: `@`; WP4-W1: a typed directory is listed
    (s', c ++ c2)
  | some (.prompt d) => s.dialogKey Command.run d k m  -- M1 (normally taken in `keyEvent` first)
  -- WP3-U2: the context menu; a key it does not take closes it and acts as usual
  | some (.contextMenu cm) =>
    match s.menuKey Command.run cm k m with
    | some r => r
    | none => { s with overlay := none }.commandKey k m
  | some (.popup p) =>
    match k, p.sel with
    | .esc, _ => ({ s with overlay := none }, #[])
    | .up, some i => ({ s with overlay := some (.popup { p with sel := some (i - 1) }) }, #[])
    | .down, some i =>
      ({ s with overlay := some (.popup { p with sel := some (min (i + 1) (p.lines.size - 1)) }) }, #[])
    -- any other key closes the popup and acts as usual
    | _, _ => { s with overlay := none }.commandKey k m
  | none =>
    -- WP3-T3: the focused terminal takes the keys (except its pass-through set)
    match s.termKey k m with
    | some r => r
    | none =>
    match s.scratchKey k m with  -- round 4 B6: the focused scratchpad's input
    | some r => r
    | none =>
    -- P7: the completion popup and the hover box come first in the Esc stack
    match s.navPopupKey k m with
    | some r => r
    | none =>
    -- P4: the find bar takes the keys while focused; Esc closes it first otherwise
    match s.find? with
    | some f =>
      if f.focused then s.findKey (fun s k m => s.commandKey k m) f k m
      else if k == .esc && s.focus == .editor then (s.findClose, #[])
      else s.commandKey k m
    | none => s.commandKey k m

/-- Keys in the key reference (`Mode.help`): Esc / F1 close it, the movement keys scroll it,
Ctrl-Q still quits; other keys are swallowed. -/
def helpKey (s : State) (k : Key) : State × Array Cmd :=
  let page := max 1 (s.rows / 2)
  let scrollTo (n : Nat) : State × Array Cmd :=
    ({ s with helpScroll := min n (KeyMap.helpMaxScroll s.rows s.isGui) }, #[])
  match k with
  | .esc | .fn 1 => ({ s with mode := .normal, helpScroll := 0 }, #[])
  | .ctrl 'q' => Command.quit.run { s with mode := .normal }
  | .down => scrollTo (s.helpScroll + 1)
  | .up => scrollTo (s.helpScroll - 1)
  | .pageDown => scrollTo (s.helpScroll + page)
  | .pageUp => scrollTo (s.helpScroll - page)
  | .home | .ctrlHome => scrollTo 0
  | _ => (s, #[])

/-- After a key, the editor scrolls to its caret (`ensureVisible`), except when the key was for
another pane (the Explorer, the panel, the infoview: focus there before and after) and left the
editor's tab, group, caret and text as they were: then the editor keeps the scroll the user gave
it (QA9-105; VS Code). -/
def revealAfterKey (s before : State) : State :=
  if s.focus != .editor && before.focus != .editor && s.active == before.active &&
      s.activeGroup == before.activeGroup && s.buf.cur == before.buf.cur &&
      s.buf.lineCount == before.buf.lineCount && s.docs.size == before.docs.size then s
  else s.ensureVisible

/-- The key reducer with modifiers. Clears the transient message on every key, then
dispatches on mode. -/
def keyEvent (s : State) (k : Key) (m : Mods := {}) : State × Array Cmd :=
  -- M1: an open dialog takes every key (its own keys, Enter / Esc / arrows), before the modes
  match s.dialog? with
  | some d =>
    let (s', cmds) := { s with centerJump := false }.dialogKey Command.run d k m
    (s'.normalizeFocus.findRefresh.ensureVisible.dropStaleAbbrev, cmds)
  | none =>
  -- a pending "overwrite?" only survives an immediate second Ctrl-S
  let s := if k == .ctrl 's' then s else s.setOverwriteArmed false
  let s := { s with centerJump := false }  -- F1b (QA5-08): only the jump's own key centres
  let (s', cmds) := match s.mode with
    | .confirmClose i =>
      match k with
      | .ctrl 'w' => let (s, c) := s.closeTabNow i; (s.clearMessage, c)
      | .esc => ({ s with mode := .normal, message := "" }, #[])
      | _ => dispatchKey { s with mode := .normal, message := "" } k m
    | .confirmQuit =>
      match k with
      | .ctrl 'q' => (s, #[Cmd.quit])
      -- F-A (QA6-A14): Save All from the prompt (the app stays open; quit again when clean)
      | .ctrl 's' => ({ s with mode := .normal, message := "" }, #[Cmd.saveAll])
      | .esc => ({ s with mode := .normal, message := "" }, #[])
      | _ => dispatchKey { s with mode := .normal, message := "" } k m
    | .help => s.helpKey k
    | .normal => dispatchKey s.clearMessage k m
  let s' := s.navAfterKey s' k m cmds  -- P7: popups follow the key; auto completion
  let s' := s'.normalizeFocus.findRefresh
  (s'.revealAfterKey s |>.dropStaleAbbrev, cmds)  -- P4 findRefresh, P2b dropStaleAbbrev


/-- WP3-U3: a menu-bar command. Any open mode (key reference, close/quit prompt), overlay
(palette, quick pick, prompt, popup), pending chord and the hover/completion popups close
first; then `c` runs as its key would, with the same clean-up as `keyEvent`. The find bar
stays (Find from the menu refocuses it). -/
def menuCommand (s : State) (c : Command) : State × Array Cmd :=
  s.recordThen c true fun s =>  -- round 4 W3: the menu bar records the command (MRU)
  -- F-1 (QA6-101): Quit chosen again while the quit prompt is up quits, as `Ctrl-Q` does there;
  -- Close Tab again while the close prompt is up closes
  match s.mode, c with
  | .confirmQuit, .quit => (s, #[Cmd.quit])
  | .confirmClose i, .closeTab => let (s, c) := s.closeTabNow i; (s.clearMessage, c)
  -- F-3 (QA6-304): Edit ▸ Paste (Cmd-V's menu item) pastes into an open quick pick's query
  | .normal, .paste =>
    match s.overlay with
    | some (.quickPick _) => (s, #[.requestPaste])
    | _ => let s := { s with mode := .normal, overlay := none, chord? := none, hover? := none,
                             completion? := none, message := "", centerJump := false }
           let (s', cmds) := c.run s
           (s'.normalizeFocus.findRefresh.ensureVisible.dropStaleAbbrev, cmds)
  | _, _ =>
  let s := { s with mode := .normal, overlay := none, chord? := none, hover? := none,
                    completion? := none, message := "", centerJump := false }
  let (s', cmds) := c.run s
  (s'.normalizeFocus.findRefresh.ensureVisible.dropStaleAbbrev, cmds)

/-- The key reducer without modifiers (older tests and callers). -/
def updateKey (s : State) (k : Key) : State × Array Cmd := s.keyEvent k {}

/-- The event reducer without the title bookkeeping (see `update`). Keys go to `keyEvent`
(Shift-Tab does nothing); `.closeRequest` is Ctrl-Q (confirm when dirty); `.resize` is
`State.resize`; `.tick` only records the clock; mouse events go to `mouseEvent`. Focus and
app messages have no handler yet. -/
def updateCore (s : State) (e : Event) (fuel : Nat := 1) : State × Array Cmd :=
  match e with
  | .key .tab m => if m.shift && !s.termCaptures then (s, #[]) else s.keyEvent .tab m  -- WP3-T3: CSI Z
  | .key k m => s.keyEvent k m
  | .closeRequest => s.updateKey (.ctrl 'q')
  | .resize cols rows => (s.closeMenu.resize cols rows, #[.redraw])  -- WP3-U2: the menu closes
  | .tick now =>
    let s := s.dragAutoScroll  -- M1: a selection drag held past the text's edge keeps scrolling
    let (s, cs) := { s with nowMs := now }.navTick  -- P7: engine answers, mouse-rest hover
    -- round 4 B1: a `Blueprint: Open…` waiting for its build / serve fires once the mirror landed
    if RunBlueprint.pendingReady s then let (s', cs') := RunBlueprint.firePending s; (s', cs ++ cs') else (s, cs)
  | .mouse m =>
    -- M1: a dialog takes the mouse (buttons), the key reference ([×], wheel, outside closes), the
    -- completion popup / hover box (rows, wheel, link) before everything else
    match s.dialogMouse Command.run m <|> s.helpMouse m <|> s.popupMouse m with
    | some r => r
    | none =>
    -- WP3-U2: an open context menu takes the mouse; a press outside closes it and goes on
    match s.menuMouse Command.run m with
    | some r => r
    | none =>
    -- round 5 V7: the Explorer's inline name input: a press elsewhere commits (or cancels) it first
    match s.treeInlineMouse? m with
    | some (_, .inside) => (s, #[])
    | some (q, .blur commit m') =>
      let (s1, c1) := if commit then quickPickAccept s q else (s.pickClosed restorePreview q, #[])
      match fuel with
      | n + 1 => let (s2, c2) := s1.updateCore (.mouse m') n; (s2, c1 ++ c2)
      | 0 => (s1, c1)
    | none =>
    match s.quickPickMouse quickPickAccept restorePreview m with  -- WP4-P1: rows, ×, wheel; a press outside closes it and goes on
    | some r => r
    | none =>
    let s := s.quickPickOutside restorePreview m
    let s := if m.kind == .press then s.closeMenu else s
    -- P7: a press closes the popups; Ctrl-click goes to the definition; motion (GUI) rests
    let s := { s.navMouseClose m with centerJump := false }  -- F1b (QA5-08)
    -- round 4 M2: scrollbars, the gutter's marks, the tab strip's wheel / middle press / ‹ ›, the
    -- breadcrumbs' file menu, the panel header's buttons and Build rows, the outline's wheel
    match s.m2Mouse Command.run m with
    | some r => r
    | none =>
    -- round 4 C4: the split editor (border, tab drag); a press / wheel in the other group focuses it and goes again (once)
    match s.splitMouse m (match fuel with | n + 1 => some fun s' => s'.updateCore (.mouse m) n | 0 => none) with
    | some r => r
    | none =>
    -- WP3-U2: a right press opens the context menu of the region under it
    if m.kind == .press && m.button == .right && !m.mods.ctrl && s.mode == .normal && s.overlay.isNone then
      ((s.findBlur m).openContextMenu m.col m.row, #[])
    else
    match RunCore.commandBarMouse Command.run s m <|> RunChrome.mouse Command.run s m <|> s.boundaryMouse m with  -- WP3-U9, U8
    | some r => r
    | none =>
    match s.themeEditorMouse m <|> s.imageMouse m <|> s.mdMouse m <|> s.webMouse m with  -- B8: web tab toolbar  -- WP3-U10b; round 4 C3: image tab; C2: preview
    | some r => r
    | none =>
    match s.welcomeMouse Command.run m with  -- WP4-W1
    | some r => r
    | none =>
    match s.navMouse m with
    | some r => r
    | none =>
    -- P4: the find bar and the panel's tabs / rows first; P2b: drop a stale pending abbreviation
    let s := s.findBlur m
    match s.termMouse m with  -- WP3-T3: wheel and press on the terminal body
    | some r => r
    | none =>
    match s.scratchMouse m with  -- round 4 B6: wheel, input row, output rows of the scratchpad
    | some r => r
    | none =>
    match s.p4Mouse m with
    | some (s', c) => (s'.dropStaleAbbrev, c)
    | none =>
    match s.treeMouse m with  -- P6: rows and wheel of the file tree
    | some (s', c) => (s'.dropStaleAbbrev, c)
    | none =>
    match RunInfoview.press s m with  -- U11: toggles and message rows of the infoview
    | some (s', c) => (s'.findRefresh.dropStaleAbbrev, c)
    | none => let (s', c) := s.mouseEvent m; (s'.findRefresh.dropStaleAbbrev, c)
  | .app (.command c) => s.menuCommand c  -- WP3-U3: the macOS menu bar
  | .app (.themeSaved ok f) => s.themeSavedMsg ok f  -- WP3-U10a; F-4 (QA6-407): the path
  | .app (.configSaved ok f) => s.configSavedMsg ok f  -- WP3-U9
  | .app (.sessionLoaded r ss n) => s.sessionLoadedMsg r ss n  -- round 4 W2
  | .app (.sessionIgnored why) => s.say s!"session file ignored: {why}"  -- F-1 (QA7-106)
  | .app (.sessionSaved ok f) => s.sessionSavedMsg ok f  -- round 4 W2
  | .app (.webEvent k i u) =>  -- round 5 B8: web tabs (id > 0) and the terminal's viewer
    if i > 0 || k.startsWith "viewer" || k == "jump" then s.webTabEvent k i u else s.webMsg k u  -- round 5 B7: a `jump` with no tab is a page jump too
  | .app (.siteServed d u e) => s.siteServedMsg d u e  -- round 5 B8: the in-process site server
  | .app (.revealFound n l) => s.revealFoundMsg n l  -- round 5 B8: Reveal in Blueprint  -- round 4 B3: the web window; B2: `jump` → the Lean declaration
  | .app (.readyPageFound p) => s.readyPageFoundMsg p  -- round 5 B7: Blueprint: Ready to Prove
  | .app (.webDecls id page ds) => s.webDeclsMsg id page ds  -- round 6 F-2: the web toolbar's Lean
  | .app (.blueprintChecked why v) => s.bpCheckedMsg why v  -- round 5 B9: the site against its sources
  | .app (.docsServed u e) => s.docsServedMsg u e  -- D1: Help: Documentation
  | .app (.ownSourceFound rel root loc?) => s.ownSourceFoundMsg rel root loc?
  | .app (.themeRead sp? p) => s.themeReadMsg sp? p  -- round 5 F-12 (QA8-110): Custom Theme re-reads the file
  | .app (.sorriesScanned root hits) => s.sorriesMsg root hits  -- round 4 B5: the sorry scan's answer
  | .app (.declFound n l) => s.declFoundMsg n l  -- round 4 B2 / round 5 B8: a jump's declaration
  | .app m =>
    match s.m2Msg m with  -- round 4 M2: a pending Revert hunk's HEAD text, the tree operations' answers
    | some r => r
    | none =>
    match s.searchMsg m with  -- WP3-U5: search / replace answers (stale ids dropped)
    | some r => r
    | none =>
    match s.diffMsg m with  -- WP3-U7: HEAD text and file text for diff tabs
    | some r => r
    | none =>
    match s.gitMsg m with  -- WP3-U6: git status / diff / commit answers (stale ids dropped)
    | some r => r
    | none =>
    match s.termMsg m with  -- WP3-T3: shell output, spawn and exit
    | some r => r
    | none =>
    match s.scratchMsg m with  -- round 4 B6: the scratchpad history file
    | some r => r
    | none =>
    match s.workspaceMsg m with  -- WP4-W1: dialog answers, the path prompt's listings
    | some r => r
    | none => s.appMsg m  -- P6: directory listings, workspace scan
  | .focus _ => (s, #[])

/-- The reducer on events (`updateCore`), plus `Cmd.setTitle` whenever the title
(`IDEiL - name*`: active tab, dirty mark) changed. -/
def update (s : State) (e : Event) : State × Array Cmd :=
  let (s', cmds) := s.updateCore e
  -- P6: a visible sidebar lists its root
  let (s', cmds) := let (s'', c) := s'.treeKick; (s'', cmds ++ c)
  let (s', cmds) := let (s'', c) := s'.gitKick e cmds; (s'', cmds ++ c)  -- WP3-U6
  let (s', cmds) := let (s'', c) := s'.comparatorKick; (s'', cmds ++ c)  -- WP3-U7
  let (s', cmds) := let (s'', c) := s'.b5Kick e cmds; (s'', cmds ++ c)  -- round 4 B5: re-scan on save / F5
  let s' := s'.codeActionsKick e cmds  -- E3: edit generation, debounced code-action requests
  let s' := RunChrome.kick s'  -- WP3-U8: the outline's symbols, once per text version
  let s' := s'.refreshPreviews  -- round 4 C2: Markdown previews follow their source (300 ms) and the width
  let (s', cmds) := let (s'', c) := s'.termSync; (s'', cmds ++ c)  -- WP3-T3: pty follows the panel
  let s' := s'.pruneWebTabs  -- round 5 B8: closed web tabs leave `webTabs` (the GUI closes their views)
  let (s', cmds) := let (s'', c) := s'.siteKick; (s'', cmds ++ c)  -- round 5 B8: a blueprint open after its build
  let (s', cmds) := let (s'', c) := s'.bpKick e cmds; (s'', cmds ++ c)  -- round 5 B9: build end, rebuild on save, page loads
  let (s', cmds) := let (s'', c) := s'.configKick (cmds.any (· matches .quit)); (s'', c ++ cmds)  -- WP3-U9
  let (s', cmds) := let (s'', c) := s'.sessionKick (cmds.any (· matches .quit)); (s'', c ++ cmds)  -- round 4 W2
  if s'.title != s.title then (s', cmds.push (.setTitle s'.title)) else (s', cmds)

end State

export State (update updateKey)

end Ideil.UI
