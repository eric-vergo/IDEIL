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

The panel's *Terminal* tab is a shell in the project's folder: run `lake exe cache get`, `git`, a
script, without leaving IDEiL. It is a full terminal emulator, so programs that draw on the
screen (`less`, `top`, an editor) work in it.

{kbd}[Ctrl-\`] ({cmd}[View: Toggle Terminal], also {kbd}[Option-\`] and
{menu}[Terminal ▸ Toggle Terminal])
shows the tab, starts the shell the first time, and gives it the keys; pressed again while the
terminal has the keys, it hides the panel. The shell is your login shell (`$SHELL`, run with
`-l`, so your profile is read); {env}`IDEIL_SHELL` and {env}`IDEIL_SHELL_ARGS` choose another one
(see
{ref "environment"}[Environment Variables]). The shell's environment has `IDEIL=1`, so a profile
can tell it runs inside IDEiL.

While the terminal has the focus, the keys go to the shell, {kbd}[Esc] and {kbd}[Ctrl-C]
included. A few keys still reach IDEiL: every {kbd}[Cmd] key in the app (so {kbd}[Cmd-C] and
{kbd}[Cmd-V] copy and paste, {kbd}[Cmd-W] and {kbd}[Cmd-Q] work), {kbd}[F6] and {kbd}[Shift-F6]
to move the focus away, the toggle key itself and the zoom keys. The wheel scrolls back through the
output; the terminal follows the panel's size.

{menu}[Terminal ▸ New Shell] ({cmd}[Terminal: New Shell], or the {menu}[+] button in the panel's
header) ends the running shell and starts a fresh one; {menu}[Terminal ▸ Kill Shell]
({cmd}[Terminal: Kill Shell]) ends it. Quitting IDEiL while a command runs in the terminal asks
first.
