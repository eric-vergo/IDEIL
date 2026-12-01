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

If the folder is a git repository, IDEiL shows what changed since the last commit. It shows the
changes in the Explorer, in the gutter of the editor and, when the status bar is shown, in the
status bar. IDEiL also gives you the everyday git commands and side-by-side diffs.

IDEiL runs your `git` in the background, but never while you type. It does not take the index
lock of git. Thus a `git` command of your own in the terminal is never blocked. Without git, or
outside a repository, these features are not active.

The own settings of a repository (its `.git/config`) cannot make these background checks run a
program. For this, IDEiL does these things:

* It does not use git's file system monitor, the diff converters, or the filters that the
  repository itself defines for them.
* It does not look inside submodules for uncommitted changes. It marks a submodule that is at
  another commit.

Filters from your own git settings still apply, for example the filters of a large-file
extension. The commands that you choose (commit, stash) run with the settings of the repository,
as `git` in the terminal does. Before IDEiL runs one of its own calls, it reads the filter
settings of the repository. If it cannot read them, it does not make the call. Every git call
takes a path as a path and never as a pattern (`GIT_LITERAL_PATHSPECS`). It also ignores the git
variables in the environment of IDEiL that point to another repository, index or work tree.

# Change Marks
%%%
tag := "git-marks"
%%%

: In the Explorer

  A changed file has a letter at the right of its row, in the colors of git. The letters are `M`
  for modified, `A` for added, `?` for untracked, `D` for deleted and `R` for renamed.

: In the gutter

  A bar `▎` is beside lines that were added or modified. A mark `▔` shows where lines were
  deleted. Both compare with the version in the last commit. Click a bar to open a menu. The menu
  has these items:

  * {menu}[Show diff]
  * {menu}[Revert hunk], which puts that block back as it was in the last commit, as one undo step
  * {menu}[Diff with HEAD].

: In the status bar and the activity bar

  The status bar shows the branch (`⑂ main`). If the status bar is hidden, the hover of the Source
  Control button shows the branch. The badge of that button shows the number of changed files.

IDEiL refreshes the marks in these cases:

* when you save
* when the window comes to the front again
* on {cmd}[Sidebar: Refresh]
* on {cmd}[Git: Refresh]
* after a commit or a stash.

# Git Commands
%%%
tag := "git-commands"
%%%

The {menu}[Git] menu, the Source Control button and a click on the branch in the status bar (when
it is shown) give you these commands:

: {menu}[Commit…] — {cmd}[Git: Commit…]

  IDEiL asks for a message and commits the active file. It commits only that file, also when the
  file is new. The notification shows the summary line of the commit, or the error of git.

: {menu}[Stash] — {cmd}[Git: Stash]

  IDEiL runs `git stash`. The open tabs then show the files as they are on disk.

: {menu}[Refresh] — {cmd}[Git: Refresh]

  IDEiL reads the status of the repository again.

For anything else, for example branches, pushes and rebases, use git in the
{ref "terminal-panel"}[Terminal panel].

# Diffs
%%%
tag := "diff-view"
%%%

{cmd}[Git: Diff with HEAD] ({menu}[Git ▸ Diff with HEAD]) opens a tab, `Basic.lean ⇄ HEAD`. The
tab shows the last committed version on the left. It shows the text of the editor, with unsaved
changes, on the right. The two sides are aligned line by line:

* Removed lines are red, on the left.
* Added lines are green, on the right.
* Changed lines are paired.
* A ruler at the right edge marks where the changes are.

The diff tab is read-only. The cursor and the scrolling keys work as in any tab. Press {kbd}[Esc]
to close the tab.

{cmd}[Compare: Active File with…] ({menu}[Lean ▸ Compare With…], also in the menu of the tab)
asks for another file of the folder. It then shows the same kind of diff between that file and the
active file.
