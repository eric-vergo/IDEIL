/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Access
import Ideil.UI.State.Cmd
import Ideil.UI.State.Doc
import Ideil.UI.State.Record

/-!
# Change Language Mode

`Command.changeLanguage` (the palette, the View menu, a click on the language item of the status
bar) opens a quick pick over `Lang.all`. The language of the tab is marked `current`. The action of
a row is `Command.setLanguage name`, which does these steps:

* it sets `EditorDoc.lang`;
* it starts the highlight cache again;
* it sends `.docSwitched`, so the engine bridge attaches (Lean) or detaches (any other language).
-/

namespace Ideil.UI

open Ideil.Lang

namespace RunLang

/-- The rows of the pick: each language, with the language of the active tab marked `current`. -/
def items (s : State) : Array PickItem :=
  Lang.all.map fun l =>
    { label := l.name, detail := if l == s.cur.lang then "current" else "",
      action := .command (.setLanguage l.name) }

/-- `s` with the language pick open, and its selection on the current language of the tab. -/
def openPick (s : State) : State :=
  let q := ({ mode := .symbols, symbols := items s, gui := s.isGui,
              titleOverride? := some "Select Language Mode (Enter applies, Esc closes)" } :
              QuickPickState).refresh
  let q := { q with sel := (q.filtered.findIdx? fun (i, _) =>
    (q.items[i]?.map (·.detail)) == some "current").getD 0 }
  { s with overlay := some (.quickPick q) }

/-- Sets the language of the active tab:

* the highlight, the semantic tokens, the outline and the diagnostics start again;
* what an engine said of the tab is removed. Its engine is released when the tab is no longer a Lean
  tab, and a tab made a Lean tab again is checked from the start.
* the engine bridge attaches or detaches (`.docSwitched`).

IDEiL refuses this on a tab that is not a text tab. -/
def setLang (s : State) (l : Lang) : State × Array Cmd :=
  if !(s.cur.kind matches .text) then s.say "Not a text tab" else
  if s.cur.lang == l then s.say s!"Language: {l.name}" else
  let s := s.modifyDoc fun d =>
    { d with lang := l, hl := d.hl.reset l, semTokens := none, abbrev? := none,
             symbols := #[], symbolsAsk := none, symbolsGot := none, diagnostics := #[],
             symbolsSyn := false, symbolsSynAt := none, symbolsSynJob := none,
             declStatus := none, declFresh := none, progressLine := none, heard := false }
  (s.withMessage s!"Language: {l.name}", #[.docSwitched])

/-- Change Language Mode and the `setLanguage` rows of the pick. The value is `none` for the other
commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .changeLanguage => some (openPick s, #[])
  | .setLanguage n =>
    match Lang.ofName? n with
    | some l => some (setLang s l)
    | none => some (s.say s!"Unknown language: {n}")
  | _ => none

end RunLang

end Ideil.UI
