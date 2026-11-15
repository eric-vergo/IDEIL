/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "The Infoview" =>
%%%
tag := "infoview"
htmlSplit := .never
%%%

The infoview, at the right of the window, shows what Lean knows at the cursor: the goals of the
proof you are in, the expected type of a term, and the messages of the line. It is IDEiL's
version of the Lean 4 extension's infoview in VS Code, with the same sections and the same
colours, and it follows the cursor as you move and type.

# What It Shows
%%%
tag := "infoview-goals"
%%%

The title strip names the position the infoview shows (`Basic.lean:12:5`) and says `(updating…)`
while Lean does not have the text you typed yet. While the check has not reached that line, the
infoview says `Waiting for Lean…` in place of the goals. Below it come the sections:

: Tactic state

  One block per open goal, as Lean prints it: the hypotheses, then the target after `⊢`. The
  section's heading counts the goals; `No goals` once the proof is done. Each goal can be folded.

: Expected type

  In term mode, the type the term at the cursor must have.

: Messages

  The full text of the messages that cover the cursor's line.

: All Messages

  Every message of the file, folded at first.

The names and types are drawn in Lean's colours. In the terminal editor, move into a goal with
{kbd}[F6] and the arrow keys and {kbd}[F4] shows the hover of the name under the cursor; in the
app, rest the mouse on a name in a goal.

# Working in the Infoview
%%%
tag := "infoview-use"
%%%

A click on a section's or goal's heading folds or unfolds it; a click on a message jumps to its
place in the text ({cmd}[Go Back] returns). From the keyboard, give the infoview the focus
({kbd}[F6], or a click), then {kbd}[Up] and {kbd}[Down] move between its rows, {kbd}[Enter]
folds a heading or follows a message, {kbd}[Left] and {kbd}[Right] fold and unfold, and
{kbd}[Esc] returns to the editor. The wheel scrolls it. The {menu}[Restart File] button at the
bottom restarts the engine and checks the file again, as {kbd}[Cmd-R] does.

# Pinning and Pausing
%%%
tag := "infoview-pin"
%%%

: Pin

  {cmd}[Infoview: Pin/Unpin] (the pin button in the title strip, {menu}[Pin / Unpin] in the
  infoview's context menu, or {kbd}[Ctrl-K Ctrl-P] in the terminal; the app leaves VS Code's
  {kbd}[Cmd-K Cmd-P] to nothing) keeps the infoview at the current position:
  you can move elsewhere, to look up a lemma for instance, while it keeps showing the goals you
  pinned. The same key unpins it.

: Pause

  The pause button (`‖`) next to the pin stops the infoview from asking Lean for new goals; the
  goals shown stay as they are until you press it again.

# Showing, Hiding and Sizing
%%%
tag := "infoview-layout"
%%%

{kbd}[Cmd-Shift-Enter] (the Lean extension's key in VS Code; {cmd}[Lean: Toggle Infoview], the
right-hand layout button of the title row, or {kbd}[F9] in the terminal) shows or hides the
infoview. It opens by itself the first time a file has
goals to show, if the window leaves the editor enough room; once you hide it by hand it stays
hidden for that file. It is hidden on the Welcome tab.

Drag its left edge to resize it (a double click returns it to 40 columns), or use
{cmd}[Infoview: Wider] and {cmd}[Infoview: Narrower] ({kbd}[Ctrl-Alt-Left] and
{kbd}[Ctrl-Alt-Right] in the terminal; in the app these keys go to the next and previous tab,
as in VS Code), two columns at a time. IDEiL remembers the width and whether the infoview is shown.
