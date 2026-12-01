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

`Command.changeLanguage` (palette, View menu, a click on the status bar's language item) opens
a quick pick over `Lang.all` with the tab's language marked `current`; a row's action is
`Command.setLanguage name`, which sets `EditorDoc.lang`, starts the highlight cache over and
sends `.docSwitched` so the engine bridge attaches (Lean) or detaches (anything else).
-/

namespace Ideil.UI

open Ideil.Lang

namespace RunLang

/-- The pick's rows: every language, the active tab's marked `current`. -/
def items (s : State) : Array PickItem :=
  Lang.all.map fun l =>
    { label := l.name, detail := if l == s.cur.lang then "current" else "",
      action := .command (.setLanguage l.name) }

/-- `s` with the language pick open, its selection on the tab's current language. -/
def openPick (s : State) : State :=
  let q := ({ mode := .symbols, symbols := items s, gui := s.isGui,
              titleOverride? := some "Select Language Mode (Enter applies, Esc closes)" } :
              QuickPickState).refresh
  let q := { q with sel := (q.filtered.findIdx? fun (i, _) =>
    (q.items[i]?.map (·.detail)) == some "current").getD 0 }
  { s with overlay := some (.quickPick q) }

/-- Set the active tab's language: the highlighting, the semantic tokens, the outline and the
diagnostics start over, what an engine said of the tab is dropped (its engine is let go once the
tab is no Lean tab, and a tab made a Lean tab again is checked afresh), and the engine bridge
attaches or detaches (`.docSwitched`). Refused on a tab that is not a text tab. -/
def setLang (s : State) (l : Lang) : State × Array Cmd :=
  if !(s.cur.kind matches .text) then s.say "Not a text tab" else
  if s.cur.lang == l then s.say s!"Language: {l.name}" else
  let s := s.modifyDoc fun d =>
    { d with lang := l, hl := d.hl.reset l, semTokens := none, abbrev? := none,
             symbols := #[], symbolsAsk := none, symbolsGot := none, diagnostics := #[],
             symbolsSyn := false, symbolsSynAt := none, symbolsSynJob := none,
             declStatus := none, declFresh := none, progressLine := none, heard := false }
  (s.withMessage s!"Language: {l.name}", #[.docSwitched])

/-- Change Language Mode and the pick's `setLanguage` rows; `none` for the other commands. -/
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
