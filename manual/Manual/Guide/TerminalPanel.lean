/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "The Terminal Panel" =>
%%%
tag := "terminal-panel"
htmlSplit := .never
%%%

The *Terminal* tab of the panel is a shell in the folder of the project. In this shell, you can run
`lake exe cache get`, `git` or a script. You stay in IDEiL. The tab is a full terminal emulator.
Thus programs that draw on the screen work in it, for example `less`, `top` or an editor.

Press {kbd}[Ctrl-\`] to show the tab. The other ways are {cmd}[View: Toggle Terminal],
{kbd}[Option-\`] and {menu}[Terminal ▸ Toggle Terminal]. The first press also starts the shell.
The terminal then gets the keys. If you press the key again while the terminal has the keys,
IDEiL hides the panel.

The shell is your login shell. IDEiL runs `$SHELL` with `-l`, so the shell reads your profile.
{env}`IDEIL_SHELL` and {env}`IDEIL_SHELL_ARGS` choose another shell (see
{ref "environment"}[Environment Variables]). The environment of the shell has `IDEIL=1`. Thus a
profile can detect that it runs inside IDEiL.

When the terminal has the focus, the keys go to the shell. This includes {kbd}[Esc] and
{kbd}[Ctrl-C]. These keys still go to IDEiL:

* every {kbd}[Cmd] key of the app, so {kbd}[Cmd-C] and {kbd}[Cmd-V] copy and paste, and
  {kbd}[Cmd-W] and {kbd}[Cmd-Q] work
* {kbd}[F6] and {kbd}[Shift-F6], which move the focus away
* the toggle key itself
* the zoom keys.

A paste goes to the shell as text. If the shell asked for bracketed paste, IDEiL puts the text
between the two markers. IDEiL shows each `ESC` character of the text as `␛` and removes each C1
control character (U+0080 to U+009F). This occurs with and without bracketed paste. In bracketed
paste, IDEiL also shows each other control character as its picture, for example Ctrl-C as `␃`.
Only a tab and the line breaks stay. Thus text that you copy, for example from a web page, cannot
end the paste early, stop the shell or send a control sequence to the shell. This is true for the
usual signal keys of the terminal, `Ctrl-C`, `Ctrl-\` and `Ctrl-Z`. If you made a
different character a signal key with `stty`, for example `stty intr %`, that character still
stops the shell in a paste. If the shell did not ask for bracketed paste, the text goes to the
shell as typed keys.

Without bracketed paste, each line break of a paste is {kbd}[Enter], and the shell runs the line
before it. Thus, as VS Code does, IDEiL asks before it pastes more than one line:
"Are you sure you want to paste 3 lines of text into the terminal?". Below the question, IDEiL shows
the first three lines of the text. IDEiL cuts each line after 30 characters, and it shows each
control character as its picture. These are the answers:

* {menu}[Paste] sends the text.
* {menu}[Paste as one line] sends the text without its line breaks.
* {menu}[Cancel] or {kbd}[Esc] sends nothing.

If you tick {menu}[Do not ask me again] and paste, IDEiL does not ask again. The setting
`enableMultiLinePasteWarning` (see {ref "config-file"}[The Settings File]) is then `never`.

IDEiL also asks before it pastes a text that holds a control character, other than a tab and the
line breaks. An example is {kbd}[Ctrl-O], which runs the line in zsh and in bash. Then the question
is "Are you sure you want to paste control characters into the terminal?", and a line below it
gives the reason: "The shell reads each control character as a key, which can run a command." For
a text of more lines, the question names the lines, and the same line gives the reason. The
preview shows each control character as its picture. For a text of one line, the answers are
{menu}[Paste] and {menu}[Cancel].

IDEiL does not ask in these cases:

* The text has one line and no control character.
* The shell asked for bracketed paste. The shell then gets the line breaks as text, and you can
  examine the lines before you push {kbd}[Enter].
* The text has two lines, the second line is blank, and the text has no other control character.
  This is a command that you copied with its line break. IDEiL then sends the first line without
  the line break, so the command does not run until you push {kbd}[Enter].

IDEiL counts a carriage return alone as a line break too, because the shell reads it as
{kbd}[Enter].

The wheel scrolls back through the output. The terminal keeps the last 2000 rows of output above
the screen. When there are more, it removes the oldest row for each new row. Thus a program that
prints without end does not increase the memory of IDEiL. The terminal follows the size of the
panel.

{menu}[Terminal ▸ New Shell] ends the running shell and starts a new one. The alternatives are
{cmd}[Terminal: New Shell] and the {menu}[+] button in the header of the panel.
{menu}[Terminal ▸ Kill Shell] ({cmd}[Terminal: Kill Shell]) ends the shell. If you quit IDEiL
while a command runs in the terminal, IDEiL asks you first.
