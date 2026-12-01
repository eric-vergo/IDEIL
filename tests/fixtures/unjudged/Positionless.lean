import Lean
open Lean Parser Elab Command PrettyPrinter
/-- An atom without a position, as a document genre's parser makes for the opening of a list. -/
def unplaced : Parser where
  fn := fun _ s => s.pushSyntax (mkAtom "")
/-- It prints nothing. -/
@[combinator_formatter unplaced] def unplaced.formatter : Formatter := pure ()
/-- It needs no parentheses. -/
@[combinator_parenthesizer unplaced] def unplaced.parenthesizer : Parenthesizer := pure ()
syntax (name := placedLater) unplaced "placed_later " ident : command
/-- A theorem named by the command's identifier. -/
@[command_elab placedLater] def elabPlacedLater : CommandElab := fun stx => do
  elabCommand (← `(theorem $(⟨stx[2]⟩) : 1 = 1 := rfl))
syntax (name := infoOffLater) unplaced "info_off_later" : command
/-- Switches the information trees off for the rest of the file. -/
@[command_elab infoOffLater] def elabInfoOffLater : CommandElab := fun _ =>
  modifyInfoState fun s => { s with enabled := false }
theorem before : 1 + 1 = 2 := rfl
placed_later t1
info_off_later
theorem after : 2 = 2 := rfl
