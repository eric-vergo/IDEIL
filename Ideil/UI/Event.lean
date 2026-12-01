/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input
import Ideil.UI.AppMsg

/-!
# Events

`Event` is what the reducer is fed (`State.update : State → Event → State × Array Cmd`): the
input the terminal's decoder or the GUI backend produces (keys, mouse, focus, as
`Ideil.Term.InputEvent` has them), and the shells' own events — a resize, the window's close
button, the clock tick and the answer of an asynchronous job (`AppMsg`).

It is defined here, in the user interface's layer, because `app` carries the user interface's
message type; the terminal layer below knows only `InputEvent`, and `Event.ofInput` embeds one in
the other. The name is in the `Ideil.Term` namespace, beside `InputEvent`, where the shells and
the tests refer to it.
-/

namespace Ideil.Term

/-- One event for the reducer. -/
inductive Event where
  /-- A key with its modifiers. -/
  | key (k : Key) (mods : Mods := {})
  /-- A mouse report. -/
  | mouse (m : Mouse)
  /-- The screen is now `cols × rows` cells. -/
  | resize (cols rows : Nat)
  /-- DECSET 1004 focus report: `CSI I` / `CSI O` (GUI: never). -/
  | focus (gained : Bool)
  /-- GUI window close button; confirmed by the reducer like Ctrl-Q. -/
  | closeRequest
  /-- Shell clock, once per tick/frame before the input events. -/
  | tick (nowMs : Nat)
  /-- Async shell answers. -/
  | app (m : Ideil.UI.AppMsg)
deriving Repr, BEq, Inhabited

/-- The decoder's event as a reducer event (same constructor, same arguments). -/
def Event.ofInput : InputEvent → Event
  | .key k mods => .key k mods
  | .mouse m => .mouse m
  | .focus gained => .focus gained

/-- The key-only view of an event (`InputEvent.toKey?`): modifiers are dropped, except that
Ctrl+Home/End fold into the legacy `ctrlHome`/`ctrlEnd` keys. Non-key events give `none`. -/
def Event.toKey? : Event → Option Key
  | .key k m => (InputEvent.key k m).toKey?
  | _ => none

end Ideil.Term
