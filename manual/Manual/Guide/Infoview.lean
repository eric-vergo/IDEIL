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

The infoview is at the right of the window. It shows what Lean knows at the cursor. These are the
goals of the proof that you are in, the expected type of a term and the messages of the line. It is
the IDEiL version of the infoview of the Lean 4 extension in VS Code. It has the same sections and
the same colors. It follows the cursor as you move and type.

# What It Shows
%%%
tag := "infoview-goals"
%%%

The title strip names the position that the infoview shows (`Basic.lean:12:5`). It says
`(updating…)` while Lean does not have the text that you typed yet. Before the check reaches that
line, the infoview says `Waiting for Lean…` instead of the goals. Below the strip are these
sections:

: Tactic state

  The section has one block for each open goal, as Lean prints it. A block has the hypotheses,
  then the target after `⊢`. The heading of the section counts the goals. It says `No goals` when
  the proof is done. You can fold each goal.

: Expected type

  In term mode, this section shows the type that the term at the cursor must have.

: Messages

  This section shows the full text of the messages that cover the line of the cursor.

: All Messages

  This section shows every message of the file. The messages are folded at first.

IDEiL draws the names and types in the colors of Lean. In the terminal editor, press {kbd}[F6] and
the arrow keys to move into a goal. Press {kbd}[F4] to show the hover of the name under the
cursor. In the app, put the mouse pointer on a name in a goal to show its hover.

# Working in the Infoview
%%%
tag := "infoview-use"
%%%

Click the heading of a section or a goal to fold or unfold it. Click a message to go to its place
in the text. {cmd}[Go Back] returns.

To use the keyboard, give the infoview the focus with {kbd}[F6] or a click. Then these keys work:

* {kbd}[Up] and {kbd}[Down] move between the rows.
* {kbd}[Enter] folds a heading or follows a message.
* {kbd}[Left] and {kbd}[Right] fold and unfold.
* {kbd}[Esc] returns to the editor.

The wheel scrolls the infoview. The {menu}[Restart File] button at the bottom restarts the engine
and checks the file again, as {kbd}[Cmd-R] does.

# Pinning and Pausing
%%%
tag := "infoview-pin"
%%%

: Pin

  {cmd}[Infoview: Pin/Unpin] keeps the infoview at the current position. To run it, use one of
  these:

  * the pin button in the title strip
  * {menu}[Pin / Unpin] in the context menu of the infoview
  * {kbd}[Ctrl-K Ctrl-P] in the terminal.

  In the app, the {kbd}[Cmd-K Cmd-P] key of VS Code does nothing. After you pin, you can move
  elsewhere, for example to find a lemma. The infoview still shows the goals that you pinned. The
  same key unpins the infoview.

: Pause

  The pause button (`‖`) next to the pin stops the requests of the infoview to Lean for new goals.
  The goals that the infoview shows stay the same until you press the button again.

# Showing, Hiding and Sizing
%%%
tag := "infoview-layout"
%%%

Press {kbd}[Cmd-Shift-Enter] to show or hide the infoview. This is the key of the Lean extension
in VS Code. The other ways are {cmd}[Lean: Toggle Infoview], the right-hand layout button of the
title row, and {kbd}[F9] in the terminal.

The infoview opens by itself the first time a file has goals to show, if the window leaves enough
room for the editor. If you hide the infoview by hand, it stays hidden for that file. It is hidden
on the Welcome tab.

Drag the left edge of the infoview to resize it. A double click returns it to 40 columns.
{cmd}[Infoview: Wider] and {cmd}[Infoview: Narrower] change the width by two columns at a time. In
the terminal, the keys are {kbd}[Ctrl-Alt-Left] and {kbd}[Ctrl-Alt-Right]. In the app, these keys
go to the next and previous tab, as in VS Code. IDEiL remembers the width and if the infoview is
shown.
