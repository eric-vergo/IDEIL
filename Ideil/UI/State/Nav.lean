/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Completion
import Ideil.UI.Hover

/-!
# Navigation requests

The vocabulary of engine-backed navigation: `NavKind` (hover, definition, completion, references,
symbols, rename, goal hover, code actions, ...), `NavRequest` (what the reducer asks for, held in
`State.navReq?`), `NavAnswer` (an answer queued by `State.applyEngineUpdate` and handled on the
next tick) and the records they carry (`UIGoalTermHover`, `UICodeAction`, `CodeActionTrack`).
`Ideil.UI.RunNav` issues and handles them; the engine bridge answers them.
-/

namespace Ideil.UI

open Ideil.Core

-- P7 begin: engine-backed navigation requests (docs/decisions/WP2-P7-navigation.md)

/-- What a navigation request asks the engine. -/
inductive NavKind where
  | hover | definition | completion | references | symbols
  | rename (newName : String)
  /-- E1b: the file's constants for the Comparator audit (`EngineUpdate.audit`). -/
  | audit
  /-- E2b: hover for the span starting at `(line, col)` of `part` of goal `goalIdx` of the
  infoview's goals (`NavRequest.pos` is their position); `jump`: Enter on a `const` span (go to
  its definition instead of showing the box). -/
  | goalHover (goalIdx : Nat) (part : UIGoalPart) (line col : Nat) (jump : Bool := false)
  /-- E3: the code actions of buffer line `line` (`EngineUpdate.codeActions`). -/
  | codeActions (line : Nat)
  -- B4 begin
  /-- Round 4 B4: the definition location and full name of the identifier at the position, for
  its hosted documentation page (`EngineUpdate.docs`, `Ideil/UI/RunDocs.lean`); tag 9. -/
  | docs
  -- B4 end
  -- B6 begin
  /-- Round 4 B6: evaluate `text` (`#eval`, `#check`, …) after the file's last command
  (`EngineUpdate.scratch`, `Ideil/UI/RunScratch.lean`); tag 10. -/
  | scratch (text : String)
  -- B6 end
deriving Repr, BEq, Inhabited

-- E2b begin
/-- Answer to `NavKind.goalHover` (`Ideil.Engine.GoalTermHover` without `Lean.*`). -/
structure UIGoalTermHover where
  kind : String
  name? : Option String := none
  typeText : String
  doc? : Option String := none
  defOf? : Option UILocation := none
deriving Repr, BEq, Inhabited
-- E2b end

-- E3 begin (code actions; docs/decisions/WP3-E3-code-actions.md)
/-- `Ideil.Engine.CodeAction` without `Lean.*`: edits on this document, sorted descending;
`unavailable?` says why it cannot be applied (the quick pick greys it). -/
structure UICodeAction where
  title : String
  kind? : Option String := none
  isPreferred : Bool := false
  edits : Array UITextEdit := #[]
  unavailable? : Option String := none
  /-- F-V (QA6-522): `Try exact? here`: choosing it asks the engine at this position (where it
  runs `exact?`) instead of applying an edit. -/
  runAt? : Option Pos := none
deriving Repr, BEq, Inhabited

/-- The reducer's bookkeeping for the automatic code-action requests of one document. -/
structure CodeActionTrack where
  /-- The (line, edit generation) the cursor rests on and when it is due (300 ms debounce). -/
  due? : Option (Nat × Nat × Nat) := none
  /-- The last (line, generation) asked for. -/
  asked? : Option (Nat × Nat) := none
  /-- The request in flight: id, line, generation. -/
  req? : Option (Nat × Nat × Nat) := none
  /-- Alt-Enter was pressed before the answer came: open the quick pick when it does. -/
  openOnAnswer : Bool := false
  /-- F-V (QA6-522): the request in flight runs `exact?` at this position (`Try exact? here`). -/
  point? : Option Pos := none
deriving Repr, BEq, Inhabited
-- E3 end

/-- The reducer's latest navigation request. The bridge sees it in `Hooks.poll` (it gets the
`State`) and starts it once (its `id` is new) when the engine holds the current text;
completion waits 150 ms after the request first appeared. -/
structure NavRequest where
  id : Nat
  kind : NavKind
  pos : Pos
  path : System.FilePath
  /-- Not asked for by a key (auto completion, mouse hover): no "not available" message. -/
  auto : Bool := false
  /-- F-V (QA6-522): a code-action request for the empty range at `pos` (not the whole line):
  the engine runs `exact?` on a `sorry` there. -/
  point : Bool := false
deriving Repr, BEq, Inhabited

/-- An answer, queued by `applyEngineUpdate` and handled on the next `.tick` (the reducer
needs to emit commands, e.g. `Cmd.openFile`, which `applyEngineUpdate` cannot). -/
inductive NavAnswer where
  | hover (id : Nat) (h : Option UIHover)
  | definitions (id : Nat) (ls : Array UILocation)
  | completions (id : Nat) (items : Array UICompletionItem)
  | references (id : Nat) (rs : Array (Pos × Pos))
  | renameEdits (id : Nat) (es : Option (Array UITextEdit))
  | symbols (id : Nat) (ss : Array UISymbol)
  | goalHover (id : Nat) (h : Option UIGoalTermHover)  -- E2b
  | codeActions (id : Nat) (cas : Array UICodeAction)  -- E3
  -- B4 begin
  /-- Round 4 B4: where the identifier is defined (`none`: no definition) and its full name
  (`""`: no hover signature). -/
  | docs (id : Nat) (loc? : Option UILocation) (name : String)
  -- B4 end
  -- B6 begin
  /-- Round 4 B6: the messages of the scratch commands (positions in the scratch text). -/
  | scratch (id : Nat) (diags : Array Diag)
  -- B6 end
deriving Repr, BEq, Inhabited
-- P7 end

end Ideil.UI
