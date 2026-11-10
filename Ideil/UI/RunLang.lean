import Ideil.UI.State

/-!
# Change Language Mode (round 4 C1)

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

def openPick (s : State) : State :=
  let q := ({ mode := .symbols, symbols := items s, gui := s.isGui,
              titleOverride? := some "Select Language Mode (Enter applies, Esc closes)" } :
              QuickPickState).refresh
  let q := { q with sel := (q.filtered.findIdx? fun (i, _) =>
    (q.items[i]?.map (·.detail)) == some "current").getD 0 }
  { s with overlay := some (.quickPick q) }

/-- Set the active tab's language. -/
def setLang (s : State) (l : Lang) : State × Array Cmd :=
  if !(s.cur.kind matches .text) then ({ s with message := "Not a text tab" }, #[]) else
  if s.cur.lang == l then ({ s with message := s!"Language: {l.name}" }, #[]) else
  let s := s.modifyDoc fun d =>
    { d with lang := l, hl := HighlightCache.forLang l, semTokens := none, abbrev? := none,
             symbols := #[], symbolsAsk := none, symbolsGot := none, diagnostics := #[],
             symbolsSyn := false, symbolsSynAt := none,  -- WP5-O1
             declStatus := none, progressLine := none }
  ({ s with message := s!"Language: {l.name}" }, #[.docSwitched])

def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .changeLanguage => some (openPick s, #[])
  | .setLanguage n =>
    match Lang.ofName? n with
    | some l => some (setLang s l)
    | none => some ({ s with message := s!"Unknown language: {n}" }, #[])
  | _ => none

end RunLang

end Ideil.UI
