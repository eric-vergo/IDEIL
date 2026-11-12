/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import Ideil.UI.App

/-!
# Mouse event helpers for tests

Mouse events on cells: `mouse`, and `press` / `release` / `click` built on it. They live in a
separate namespace: `press` and `click` also name other things in some test files (a key press,
a press+release list, a state step), which keep theirs and do not open this one.
-/

namespace LeanTests.Support.Mouse

open Ideil.Core Ideil.Term Ideil.UI

/-- A mouse event at cell (`c`, `r`). -/
def mouse (k : MouseKind) (c r : Nat) (b : MouseButton := .left) (mods : Mods := {}) : Event :=
  .mouse { kind := k, button := b, col := c, row := r, mods }

/-- A button press at cell (`c`, `r`). -/
def press (c r : Nat) (b : MouseButton := .left) : Event := mouse .press c r b
/-- A button release at cell (`c`, `r`). -/
def release (c r : Nat) (b : MouseButton := .left) : Event := mouse .release c r b

/-- Press and release at one cell. -/
def click (c r : Nat) (b : MouseButton := .left) : List Event :=
  [mouse .press c r b, mouse .release c r b]

end LeanTests.Support.Mouse
