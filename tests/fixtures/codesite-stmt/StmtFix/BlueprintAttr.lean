/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# A `blueprint` attribute shaped like LeanArchitect's

`@[blueprint "label" (statement := /-- … -/) (proof := /-- … -/) (title := "…")]`: accepted and
ignored, so that the fixture's sources have the form the auto-blueprint reads.
-/

open Lean

/-- LeanArchitect's attribute form: a label and named docstring or string arguments. -/
syntax (name := blueprintAttr) "blueprint" (ppSpace str)?
  (ppSpace "(" ident " := " (docComment <|> str) ")")* : attr

initialize registerBuiltinAttribute {
    name := `blueprintAttr, descr := "a blueprint node (ignored)", add := fun _ _ _ => pure () }
