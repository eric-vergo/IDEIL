/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Source Control" =>
%%%
tag := "git"
htmlSplit := .never
%%%

When the folder is a git repository, IDEiL shows what changed since the last commit: in the
Explorer, in the editor's gutter and in the status bar when it is shown, and it offers the everyday git commands
and side-by-side diffs. It runs your `git` in the background, never while you type, and without
taking git's index lock, so a `git` command of your own in the terminal is never blocked. Without
git, or outside a repository, these features stay out of the way.

A repository's own settings (its `.git/config`) cannot make these background checks run a program:
IDEiL turns off git's file system monitor, diff converters and the filters the repository itself
defines for them, and does not look inside submodules for uncommitted changes (a submodule is
marked when it is at another commit). Filters from your own git settings, such as a large-file
extension's, still apply. The commands you choose (commit, stash) run with the repository's
settings, as `git` in the terminal does. Before IDEiL runs one of its own calls it reads the
repository's filter settings, and when they cannot be read the call is not made. Every git call
takes a path as a path, never as a pattern (`GIT_LITERAL_PATHSPECS`), and ignores the git
variables in IDEiL's environment that would point it at another repository, index or work tree.

# Change Marks
%%%
tag := "git-marks"
%%%

: In the Explorer

  A changed file has a letter at the right of its row: `M` modified, `A` added, `?` untracked,
  `D` deleted, `R` renamed, in git's colours.

: In the gutter

  A bar `▎` beside lines that were added or modified, a mark `▔` where lines were deleted,
  against the version in the last commit. A click on a bar opens a menu: {menu}[Show diff],
  {menu}[Revert hunk] (put that block back as it was in the last commit, as one undo step) and
  {menu}[Diff with HEAD].

: In the status bar and the activity bar

  The branch (`⑂ main`) in the status bar, or with the bar hidden in the Source Control button's
  hover, and the number of changed files as that button's badge.

The marks are refreshed when you save, when the window comes back to the front, on {cmd}[Sidebar:
Refresh], on
{cmd}[Git: Refresh], and after a commit or a stash.

# Git Commands
%%%
tag := "git-commands"
%%%

The {menu}[Git] menu, the Source Control button and a click on the branch in the status bar (when
it is shown) offer:

: {menu}[Commit…] — {cmd}[Git: Commit…]

  Asks for a message and commits the active file (only that file, also when it is new). The
  notification shows the commit's summary line, or git's error.

: {menu}[Stash] — {cmd}[Git: Stash]

  Runs `git stash`; the open tabs then show the files as they are on disk.

: {menu}[Refresh] — {cmd}[Git: Refresh]

  Reads the repository's status again.

For anything else — branches, pushes, rebases — use git in the {ref "terminal-panel"}[Terminal
panel].

# Diffs
%%%
tag := "diff-view"
%%%

{cmd}[Git: Diff with HEAD] ({menu}[Git ▸ Diff with HEAD]) opens a tab, `Basic.lean ⇄ HEAD`, with
the last committed version on the left and the editor's text (with unsaved changes) on the right,
aligned line by line: removed lines in red on the left, added lines in green on the right, changed
lines paired; a ruler at the right edge marks where the changes are. The diff tab is read-only;
the cursor and the scrolling keys work as in any tab, and {kbd}[Esc] closes it.

{cmd}[Compare: Active File with…] ({menu}[Lean ▸ Compare With…], also in the tab's menu) asks for
another file of the folder and shows the same kind of diff between it and the active file.
