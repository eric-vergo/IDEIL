/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Reduce
import Ideil.UI.RunPanel

/-!
# Code actions in the UI

The reducer side of the engine's code actions:

* `State.codeActionsKick` (one hook line in `State.update`): every `Cmd.docChanged` bumps the
  document's `editGen`; on each tick, once the cursor's (line, generation) has rested for
  `debounceMs`, an automatic `NavKind.codeActions line` request goes into `State.navReq?` (only
  when the slot is free: the latest request was answered, is itself a code-action request, or
  is older than `slotTimeoutMs`; never while a completion is pending).
* `State.codeActionsAnswer` (from `RunNav.handleAnswer`): the answer is stored as
  `EditorDoc.codeActions (line, generation, actions)` for the request's line and generation;
  `currentCodeActions` only shows it while both are still the cursor's.
* The lightbulb (`View`), the status part `N fixes (Alt-Enter)` (`fixesStatus`), the "Quick
  Fix…" command (Alt-Enter; GUI Ctrl-. / Cmd-.), its quick pick (preferred first, unavailable
  ones carry their reason) and `applyCodeAction` (one undo group, cursor at the end of the first
  edit in the document).
* `Try exact? here` (`CodeActions.tryExactTitle`): an action without edits that asks again at
  the `sorry` (`UICodeAction.runAt?`), where the engine runs `exact?`; its answer goes first and
  opens the pick.

## References

* `docs/plan3/engine.md` §4 "UI contract" and `docs/decisions/WP3-E3-code-actions.md`: code
  actions.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace CodeActions

/-- The cursor must rest on a (line, generation) this long before it is asked about. -/
def debounceMs : Nat := 300
/-- A navigation request with no answer stops holding the slot after this long. -/
def slotTimeoutMs : Nat := 5000
/-- Shown while a Quick Fix request waits for its answer. -/
def lookingMessage : String := "Looking for code actions…"
/-- Shown when the engine is off (`engine: off`). -/
def engineOffMessage : String := "No code actions (engine off)"
/-- Shown when the tab has no engine (`engine: -`). -/
def noEngineTabMessage : String := "No code actions (no engine for this tab)"
/-- Shown when the answer has no actions for the line. -/
def noneMessage : String := "No code actions here"
/-- The Quick Fix pick's title. -/
def pickTitle : String := "Quick Fix (Enter applies, Esc closes)"
/-- The engine's `Try exact? here` action (`Ideil.Engine.Embedded.tryExactTitle`). -/
def tryExactTitle : String := "Try exact? here"
/-- Shown while `Try exact? here` runs. -/
def exactRunningMessage : String := "Running exact?… (the pick opens with its suggestion)"

/-- Where the text of `es` (applied together) ends for the edit that comes first in the
document: its start plus the extent of its new text. -/
def endOfFirstEdit? (es : Array UITextEdit) : Option Pos :=
  let first? := es.foldl (fun acc e => match acc with
    | some a => if e.start < a.start then some e else some a
    | none => some e) none
  first?.map fun e =>
    let parts := e.newText.splitOn "\n"
    if parts.length ≤ 1 then ⟨e.start.line, e.start.col + e.newText.length⟩
    else ⟨e.start.line + parts.length - 1, (parts.getLastD "").length⟩

/-- Preferred first, otherwise the engine's order; with their indices in `cas`. -/
def ordered (cas : Array UICodeAction) : Array (Nat × UICodeAction) :=
  let ix := cas.zipIdx.map fun (c, i) => (i, c)
  ix.filter (·.2.isPreferred) ++ ix.filter (!·.2.isPreferred)

/-- Quick-pick rows: the title; the detail is the unavailable reason (dimmed) or the kind. -/
def pickItems (cas : Array UICodeAction) : Array PickItem :=
  (ordered cas).map fun (i, c) =>
    match c.unavailable? with
    | some why => { label := c.title, detail := s!"unavailable: {why}", action := .codeAction i }
    | none => { label := c.title, detail := c.kind?.getD "", action := .codeAction i }

end CodeActions

/-- The id of an answer. -/
def NavAnswer.id : NavAnswer → Nat
  | .hover i _ | .definitions i _ | .completions i _ | .renameEdits i _
  | .symbols i _ | .goalHover i _ | .codeActions i _ => i
  | .references i _ _ => i
  | .docs i _ _ => i
  | .scratch i _ => i

namespace State

/-- The code actions of the cursor line, when the stored answer is for this line and this
version of the text; `#[]` otherwise. -/
def currentCodeActions (s : State) : Array UICodeAction :=
  match s.cur.codeActions with
  | some (l, g, cas) => if l == s.buf.cur.line && g == s.cur.editGen then cas else #[]
  | none => #[]

/-- Whether the cursor line has current code actions. -/
def hasCodeActions (s : State) : Bool := !s.currentCodeActions.isEmpty

/-- The lightbulb's buffer line (the cursor's) when it has code actions. -/
def lightbulbLine? (s : State) : Option Nat :=
  if s.hasCodeActions then some s.buf.cur.line else none

/-- Status-bar part: `1 fix (Alt-Enter)`, `3 fixes (Alt-Enter)` (GUI: `Cmd-.`); `""` when none. -/
def fixesStatus (s : State) : String :=
  let n := s.currentCodeActions.size
  if n == 0 then "" else
  let key := KeyMap.keyName s.isGui .quickFix
  s!"{n} {if n == 1 then "fix" else "fixes"} ({key})"

/-- Put a code-action request for `line` into the navigation slot (`auto`: from the debounce, not
a command; `point?`: ask at that position, for `Try exact? here`). -/
def requestCodeActions (s : State) (line : Nat) (auto : Bool) (point? : Option Pos := none) :
    State :=
  let id := s.navNextId
  let pos : Pos := point?.getD ⟨line, (s.buf.getLine line).length⟩
  let s := { s with navReq? := some { id, kind := .codeActions line, pos, path := s.doc.path, auto,
                                      point := point?.isSome },
                    navNextId := id + 1 }
  let g := s.cur.editGen
  s.modifyDoc fun d =>
    let t := { d.caTrack with req? := some (id, line, g), asked? := some (line, g), due? := none,
                              point? }
    { d with caTrack := t }

/-- The quick pick of the cursor line's code actions. -/
def openQuickFixPick (s : State) : State :=
  let cas := s.currentCodeActions
  if cas.isEmpty then s.withMessage CodeActions.noneMessage else
  let q := ({ mode := .symbols, symbols := CodeActions.pickItems cas, gui := s.isGui,
              titleOverride? := some CodeActions.pickTitle } : QuickPickState).refresh
  { s with overlay := some (.quickPick q), hover? := none, completion? := none }

/-- "Quick Fix…": the pick when the answer for this line and text is in, else ask now (the pick
opens when the answer comes). -/
def quickFixCmd (s : State) : State × Array Cmd :=
  let c := s.buf.cur
  let fresh := match s.cur.codeActions with
    | some (l, g, _) => l == c.line && g == s.cur.editGen
    | none => false
  if fresh then (s.openQuickFixPick, #[]) else
  -- no engine will answer: say so now instead of `Looking…` for ever
  if s.readOnly || s.cur.kind != .text || !s.cur.lang.hasEngine || s.doc.loadError.isSome then
    s.say CodeActions.noEngineTabMessage else
  if s.engineLabel.startsWith "engine:" then s.say CodeActions.engineOffMessage else
  let s := s.requestCodeActions c.line (auto := false)
  let s := s.modifyDoc fun d => { d with caTrack := { d.caTrack with openOnAnswer := true } }
  s.say CodeActions.lookingMessage

/-- An engine answer (request `id`): kept for the request's line and generation. -/
def codeActionsAnswer (s : State) (id : Nat) (cas : Array UICodeAction) : State :=
  match s.cur.caTrack.req? with
  | some (rid, l, g) =>
    if rid != id then s else
    let openIt := s.cur.caTrack.openOnAnswer
    let point? := s.cur.caTrack.point?
    -- a point answer (`exact?` ran) goes first; the line's other actions stay
    -- (not the `Try exact? here` placeholders)
    let stored := match point?, s.cur.codeActions with
      | some _, some (l', g', old) =>
        if l' == l && g' == g then
          cas ++ old.filter (fun c => c.runAt?.isNone && !cas.contains c)
        else cas
      | _, _ => cas
    let s := s.modifyDoc fun d =>
      let t := { d.caTrack with req? := none, openOnAnswer := false, point? := none }
      { d with codeActions := some (l, g, stored), caTrack := t }
    let here := l == s.buf.cur.line && g == s.cur.editGen
    if point?.isSome then
      -- `exact?` found nothing (or timed out, or the text changed): the reason, no pick
      match cas.find? (fun c => c.title == CodeActions.tryExactTitle && c.unavailable?.isSome) with
      | some c => s.withMessage (c.unavailable?.getD "")
      | none =>
        if here && !stored.isEmpty && s.overlay.isNone then
          { s.openQuickFixPick with message := "" }
        else s.clearMessage
    else
    if !openIt then s else
    if here && !cas.isEmpty && s.overlay.isNone then s.openQuickFixPick
    else if s.message.isEmpty || s.message == CodeActions.lookingMessage then
      s.withMessage CodeActions.noneMessage
    else s
  | none => s

/-- Apply code action `i` of the cursor line: one undo group, the cursor at the end of the
first edit in the document. -/
def applyCodeAction (s : State) (i : Nat) : State × Array Cmd :=
  match s.currentCodeActions[i]? with
  | none => s.say "The code action is no longer current"
  | some ca =>
    match ca.unavailable? with
    | some why => s.say s!"Cannot apply \"{ca.title}\": {why}"
    | none =>
      -- `Try exact? here` asks at the `sorry`, where the engine runs `exact?`
      if let some p := ca.runAt? then
        let s := s.requestCodeActions p.line (auto := false) (point? := some p)
        let s := s.modifyDoc fun d => { d with caTrack := { d.caTrack with openOnAnswer := true } }
        s.say CodeActions.exactRunningMessage else
      if ca.edits.isEmpty then s.say CodeActions.noneMessage else
      let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
      let stop := CodeActions.endOfFirstEdit? ca.edits
      let (s, cs) := s.edit (fun b =>
        let b' := applyTextEdits b ca.edits
        b'.setCursor (b'.clamp (stop.getD b'.cur))) .other
      let s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup, codeActions := none }
      (s.withMessage s!"Applied: {ca.title}", cs)

/-- Hook in `State.update` (after the reducer): bump `editGen` on `Cmd.docChanged`, remember
when the latest navigation request was first seen, and on ticks ask for the cursor line's
code actions once it rested for `debounceMs` and the slot is free. -/
def codeActionsKick (s : State) (e : Event) (cmds : Array Cmd) : State :=
  let s :=
    if cmds.contains .docChanged then s.modifyDoc fun d => { d with editGen := d.editGen + 1 }
    else s
  let rid := (s.navReq?.map (·.id)).getD 0
  let s := if rid != s.navSeenAt.1 then { s with navSeenAt := (rid, s.nowMs) } else s
  match e with
  | .tick _ => Id.run do
    if s.readOnly || s.mode != .normal then return s
    let key := (s.buf.cur.line, s.cur.editGen)
    let t := s.cur.caTrack
    if t.asked? == some key then return s
    match t.due? with
    | some (l, g, due) =>
      if (l, g) != key then
        return s.modifyDoc fun d =>
          { d with caTrack :=
              { d.caTrack with due? := some (key.1, key.2, s.nowMs + CodeActions.debounceMs) } }
      if s.nowMs < due then return s
      let free := s.completionPending?.isNone && s.navReq?.all fun r =>
        r.id ≤ s.navAnswered || (r.kind matches .codeActions _) ||
          s.nowMs ≥ s.navSeenAt.2 + CodeActions.slotTimeoutMs
      if !free then return s
      return s.requestCodeActions key.1 (auto := true)
    | none =>
      return s.modifyDoc fun d =>
        { d with caTrack :=
            { d.caTrack with due? := some (key.1, key.2, s.nowMs + CodeActions.debounceMs) } }
  | _ => s

end State

namespace CodeActions

/-- The Quick Fix command; `none` for every other command. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .quickFix =>
    -- with the find bar's replace row open, Alt-Enter is the find bar's Replace All
    if s.find?.any (·.showReplace) then some s.replaceAllMatches else some s.quickFixCmd
  | _ => none

end CodeActions

end Ideil.UI
