/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input
import Ideil.UI.AppMsg

/-!
# Events

`Event` is what the reducer gets (`State.update : State → Event → State × Array Cmd`). It is one
of these:

* the input that the decoder of the terminal or the GUI backend makes (keys, mouse, focus, as
  `Ideil.Term.InputEvent` has them);
* the own events of the shells: a resize, the close button of the window, the clock tick, and the
  answer of an asynchronous job (`AppMsg`).

It is defined here, in the layer of the user interface, because `app` carries the message type of
the user interface. The terminal layer below knows only `InputEvent`, and `Event.ofInput` embeds
one in the other. The name is in the `Ideil.Term` namespace, next to `InputEvent`, where the
shells and the tests refer to it.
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
  /-- The DECSET 1004 focus report: `CSI I` or `CSI O` (GUI: never). -/
  | focus (gained : Bool)
  /-- The close button of the GUI window. The reducer asks for a confirmation, as for Ctrl-Q. -/
  | closeRequest
  /-- The shell clock, one time for each tick or frame, before the input events. -/
  | tick (nowMs : Nat)
  /-- The answers of the asynchronous shell. -/
  | app (m : Ideil.UI.AppMsg)
deriving Repr, BEq, Inhabited

/-- The event of the decoder as a reducer event (same constructor, same arguments). -/
def Event.ofInput : InputEvent → Event
  | .key k mods => .key k mods
  | .mouse m => .mouse m
  | .focus gained => .focus gained

/-- The key-only view of an event (`InputEvent.toKey?`). It removes the modifiers, but Ctrl+Home and
Ctrl+End become the legacy `ctrlHome` and `ctrlEnd` keys. Events that are not keys give `none`. -/
def Event.toKey? : Event → Option Key
  | .key k m => (InputEvent.key k m).toKey?
  | _ => none

end Ideil.Term
