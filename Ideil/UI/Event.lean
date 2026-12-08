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
  answer of an asynchronous job (`AppMsg`);
* in the GUI, the text that an input method composes (`Composition`), the replacement of the
  text before the caret by the text that it commits, and a line break or tab typed outside a key
  event.

It is defined here, in the layer of the user interface, because `app` carries the message type of
the user interface. The terminal layer below knows only `InputEvent`, and `Event.ofInput` embeds
one in the other. The name is in the `Ideil.Term` namespace, next to `InputEvent`, where the
shells and the tests refer to it.
-/

namespace Ideil.Term

/-- The text that an input method composes (macOS marked text), before the user commits it. The
GUI shows it at the editor's caret, underlined (`Ideil.UI.Composition`). The empty text is no
composition. -/
structure Composition where
  /-- The composed text. -/
  text : String := ""
  /-- The first code point of the part that the input method selected. -/
  start : Nat := 0
  /-- The number of code points in the selected part. -/
  len : Nat := 0
  /-- The number of code points before the caret that the composition takes the place of (macOS
  press-and-hold marks the held letter, a reconversion marks committed text). They stay in the
  document until the commit replaces them, and the GUI shows the composition over them; when the
  composition ends without a commit, they show again. -/
  replaces : Nat := 0
deriving Repr, BEq, Inhabited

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
  /-- GUI only: the input method's composition is now `c`. The empty text ends it. -/
  | compose (c : Composition)
  /-- GUI only: the text that the input method commits next replaces the `n` code points before the
  caret (macOS press-and-hold: `e` held, then `é` chosen). -/
  | replace (n : Nat)
  /-- GUI only: a line break in text that came outside a key event (dictation's "new line", an
  input method). It is typed text, not the Return key: the editor breaks the line with its indent
  rule, an open completion popup closes without its suggestion, a single-line input ignores it, and
  the terminal gets Return (`State.typedBreak`). -/
  | typedBreak
  /-- GUI only: a tab in text that came outside a key event (dictation's "tab"). It is typed text,
  not the Tab key: the editor inserts its tab, an open completion popup closes without its
  suggestion, a single-line input ignores it, and the terminal gets Tab (`State.typedBreak`). -/
  | typedTab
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
