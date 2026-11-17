# Git marks and the git commands IDEiL runs

When the open folder is a git repository, IDEiL shows what changed since the last commit: marks in the
editor's gutter, letters in the file tree, the branch in the status bar, and a side-by-side diff with
`HEAD`. It also offers a few commands of the user's own (commit the active file, stash). It runs the
user's `git` in the background, never while the user types, and never on the UI thread.

Where it lives: `Ideil/Project/Git.lean` (the process side: every git call), `Ideil/UI/Git.lean` (the pure
side: parsing, gutter marks, the reducer's view `GitState`), `Ideil/UI/RunGit.lean` (when to ask, the
commands), `Ideil/UI/RunDiff.lean` (Diff with HEAD), `Ideil/UI/RunMenu.lean` and
`Ideil/UI/ContextMenu.lean` (the gutter's hunk menu and the status bar's branch menu). The Library's
fetches use the same guarded arguments (`library-and-books.md`). Which git calls workspace trust allows
in a folder, and what it refuses, is in `workspace-trust.md`; this note does not restate it. The
user-facing description is the manual's chapter on git (`manual/Manual/Guide/Git.lean`).

## The problem

1. Show the working tree's state against `HEAD` without slowing typing, without blocking the user's own
   `git` in the terminal panel, and without a storm of processes on bursts of saves.
2. A folder can arrive with its own `.git/config` (an archive, a shared drive, a copied folder), and that
   file can name programs for git to run. What IDEiL starts on its own, with no user action, must run
   none of them.
3. A file name is untrusted text: a name that looks like a pathspec pattern must name that file alone.
4. Without git, or outside a repository, everything else works and nothing complains repeatedly.

## The design

### What IDEiL runs

Every call is `git` through `Ideil.Rt.IO.run`, in the tree root (`cwd := root`), with a 5 s timeout, on a
job thread (`App.runCmd`). Each call needs a permit for the `git` effect (`Ideil.Rt.Permit .git`), which
workspace trust grants or refuses. The environment of every call (`Git.callEnv`):

- `GIT_LITERAL_PATHSPECS=1`: a path is a literal pathspec, so a file named `*.lean`, `a?.lean` or
  `:(glob)x` names that file alone (the gutter, and the user's commit of one file);
- `GIT_OPTIONAL_LOCKS=0`: `status` never takes the index lock, so the user's own `git` is not blocked;
- `LC_ALL=C` (git's own words, which the parsers read) and `GIT_TERMINAL_PROMPT=0` (no prompt);
- the variables of IDEiL's own environment that would point a call at another repository, work tree,
  index, object store, namespace or configuration, or start another program, are removed
  (`Git.envCleared`: `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_CONFIG_PARAMETERS`,
  `GIT_EXTERNAL_DIFF`, `GIT_EXEC_PATH`, …): the repository is the folder's own. The user's global and
  system configuration stays, so a commit keeps the user's name.

Paths are passed relative to the root.

**Calls IDEiL makes on its own** (the tree marks, the gutter, Diff with HEAD, the hunk menu):

| Call | For |
|---|---|
| `git config -z --show-scope --name-only --get-regexp ^filter\.` | the repository's filter driver names (configuration only), before every call |
| `git status --porcelain=v1 -z -b` | the branch and one mark per changed path |
| `git rev-parse --show-prefix` | where the root lies in the repository (porcelain paths are relative to the top level) |
| `git rev-parse --short HEAD` | the name of a detached `HEAD` (`HEAD@<abbrev>`) |
| `git diff -U0 --no-color --no-ext-diff HEAD -- <rel>` | the gutter's hunks of the active file |
| `git show HEAD:./<rel>` | the `HEAD` text for Diff with HEAD and Revert hunk |

Each of these goes through `Git.git`, which first reads the filter drivers and then calls `guardedArgs`:

- every call starts with `-c core.fsmonitor=false` (`Git.baseArgs`): no file-system monitor program or
  daemon;
- every filter driver that the repository's configuration defines in scope `local` or `worktree`
  (`localFilters`) is switched off for the call: `-c filter.<name>.clean=`, the same for `smudge` and
  `process`, and `-c filter.<name>.required=false`. A name that `-c` cannot carry (one with `=`, a control
  character, or bytes that were not UTF-8, `filterNameOk`) means the call is not made at all; so does a
  failed read of the configuration (`filtersOf?`);
- `diff` and `show` get `--no-textconv` (and `diff` keeps `--no-ext-diff`): no diff driver program;
- `status` gets `--ignore-submodules=dirty`, so git looks at no submodule's own configuration, except in a
  folder the user trusted (`fullSubmodules`), where a submodule's own changes are marked too.

Filter drivers from the user's own global or system configuration (a large-file extension's, for example)
are left alone.

**The user's own commands** (`Git.run`): Git: Commit…, Git: Stash, and the steps of a commit. They get
`-c core.fsmonitor=false`, run the repository's hooks as the user's own `git` would, and are refused in a
repository whose own configuration defines a filter driver (`filtersRefusal`: "use git in a terminal for
this repository"), because `add`, `commit` and `stash` would pipe file contents through it.

| Command | Calls |
|---|---|
| Git: Commit… on a tracked file | `git commit --only -m <message> -- <file>`: the active file as it is on disk; the index is not touched, also when the commit fails |
| Git: Commit… on an untracked file | `git add -- <file>`, then `git commit -m <message> -- <file>`; if that commit fails, `git reset -q -- <file>` unstages it again |
| Git: Stash | `git stash` |

Git: Commit… commits **the active file only**, so other modified or staged files stay out. It asks for
the message in the quick pick ("Commit message for <name> (Enter commits this file only, Esc cancels)");
an empty message cancels; the message line adds "(unsaved changes are not included)" when the tab is
dirty, and answers "Committed: <summary>" or "Git commit failed: <reason>". These commands are in the Git
menu and the status bar's branch menu (Commit…, Stash, Diff with HEAD, Refresh).

### When IDEiL asks

`RunGit.gitKick` runs after every event, next to the file tree's kick. A status is *wanted* on the first
frame, after Save and Save All, when the window regains the focus, on F5 / Sidebar: Refresh, on Git:
Refresh, and after every git command of the user's. A wanted status is sent when none is in flight;
otherwise it is remembered and sent once when the answer arrives, so a burst coalesces into at most one
follow-up. Typing wants none, so typing never runs git. Once the status is known, the active document gets
a diff job if its mark is diffable (modified, added, renamed) and its hunks are not cached; other files get
empty hunks without a job, so a tab switch diffs the new tab once. A status answer resets the cached hunks,
so a save diffs again. Status and diff jobs carry ids, and stale answers are dropped.

A missing `git` (the spawn fails or exits 127) sets `Git.missing`, and the reducer turns git off for the
session, quietly. A folder that is not a repository clears the marks and the branch but keeps git enabled,
so a `git init` in the terminal is picked up by F5. `IDEIL_GIT=off` turns git off (the test harnesses
default to it).

### What is shown

- **Status** (`parseStatus` over the NUL-separated porcelain): the branch from the header
  (`## main...origin/main [ahead 1]`, `## No commits yet on main`; detached → `HEAD@<abbrev>`), and per
  path a `GitMark` (`GitMark.ofXY`): `??` untracked, `!!` ignored (dropped), `U` on either side or `AA` / `DD` conflict, `R` /
  `C` renamed, `A` added, `D` deleted, else modified. A rename's second field is skipped; an untracked
  directory loses its trailing slash; entries outside the root are dropped.
- **The file tree** shows the mark's letter in its colour before the dirty dot; a directory with marks
  below it gets a dim dot (`dirsOf`, `dirMarksOf`).
- **The gutter** (`gutterMark`, from `git diff -U0`'s `@@ -a,b +c,d @@` headers, `parseHunks`): a bar on
  added lines (a hunk with no old lines) and on modified lines; a top-edge mark on the line below a pure
  deletion, and on the last line for a deletion at the end of the file. A diagnostic or a progress mark on
  the same line takes precedence. The marks describe the file **as last saved**: while the user types, lines
  shift until the next save.
- **The status bar** ends with `⑂ <branch>` when the whole status fits with it; it is dropped first when the
  bar is narrow. The colours are the theme's `gitAdded`, `gitModified`, `gitDeleted` slots (`docs/THEMES.md`).
- **The hunk menu** (a right press on a gutter mark): Show diff (`hunkSummary` on the message line), Revert
  hunk, Diff with HEAD. Revert hunk reads the `HEAD` text with `git show` and replaces the hunk's lines in the
  buffer with the old ones (`revertHunk`), as an edit the user can undo and must save; a dirty tab is refused,
  since the marks are for the saved text. Nothing is written to the repository.
- **Diff with HEAD** reads `git show HEAD:./<rel>` and opens a read-only side-by-side diff tab
  (`RunDiff.gitDiffHead`).

## Alternatives considered

- **A status on every edit or on a timer**: it would run git while the user types. The wanted / in-flight
  coalescing gives at most one follow-up per burst.
- **Taking the index lock** (`status` without `GIT_OPTIONAL_LOCKS=0`): the user's own `git` in the terminal
  could fail on the lock.
- **Trusting a repository's own configuration for IDEiL's background calls**: a copied or downloaded folder
  could make a background status start a program. Switching off its monitor and filter drivers, and diff
  drivers for `diff` and `show`, costs one configuration read per call.
- **Commit all tracked changes** (`commit -a`): it would commit files the user did not look at; the active
  file is what the user is working on.
- **Writing the hunk revert to disk or through git**: an edit in the buffer can be undone and reviewed before
  saving.

## What is tested and what is proved

Tested: `LeanTests/Unit.lean` (parsing, gutter marks, the status bar, the tree marks, when a status is asked,
the commit flow, a real temporary repository), `LeanTests/RepoHardening.lean` (`guardedArgs`,
`localFilters`, the refusals), `LeanTests/WorkspaceTrust.lean`, `LeanTests/ScrollbarsTabsMouse.lean` (the hunk
menu), `LeanTests/Fuzz/Project.lean` (the parsers on random input), `tests/scenarios/68_git_marks.txt`,
`tests/scenarios/T1_git_stash_refresh.txt`, and `tests/gui/tr_hostile_hole_git.txt` (the trust audit's control
for the git gate: with that one gate opened by a test-build switch, the audit must see git run in a hostile
folder).

Proved: `proofs/IdeilProofs/Project/Git.lean`: `guardedArgs_fsmonitor` (every call starts with
`-c core.fsmonitor=false`), `guardedArgs_filters` (every driver's switch-off options come before the
subcommand), `guardedArgs_textconv` (`diff` and `show` get `--no-textconv` right after the subcommand),
`guardedArgs_bad_filter` (a driver name `-c` cannot carry means no call). Not proved: that every call goes
through `guardedArgs` (`Git.git` runs in `IO`), and `localFilters`, the reading of the driver names from
git's output, on which the switch-off rests.

## Known limits

- The gutter shows the diff of the saved file; unsaved edits shift the marks until the next save.
- The macOS app sends no window-focus event, so returning to its window does not refresh the marks (a
  terminal's focus report does); a save, F5 or Git: Refresh does.
- A repository whose own configuration defines a filter driver gets marks but none of the user's commands.
- Filter drivers in the user's global or system configuration run during the user's commands, as they would
  for the user's own `git`; the repository's hooks run too.
- A call that does not finish in 5 s gives no answer for that refresh.
