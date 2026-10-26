# WP3-U6: git marks

## Decision

- **IO** `Ideil/Project/Git.lean`: every call is `git <args>` through `Ideil.Rt.IO.run` with
  `cwd := root` (the tree root), `timeoutMs? := some 5000`, `GIT_OPTIONAL_LOCKS=0` (status never
  takes the index lock), `LC_ALL=C`, `GIT_TERMINAL_PROMPT=0`. `status root` = `git status
  --porcelain=v1 -z -b` + `git rev-parse --show-prefix` (porcelain paths are relative to the
  top level; entries outside the root are dropped, the rest become `root / rel`), detached HEAD →
  `HEAD@<git rev-parse --short HEAD>`; `diffU0 root path` = `git diff -U0 --no-color
  --no-ext-diff HEAD -- rel`; `«show» root path` = `git show HEAD:./rel` (for U7; `show` is a
  keyword, so the name is guillemeted: `Ideil.Project.Git.«show»`); `run root args` = (exit code,
  stdout ++ stderr). Paths are always passed relative to the root, so macOS's `/tmp` vs
  `/private/tmp` never matters. A spawn failure or exit 127 sets the module-level
  `Git.missing : IO.Ref Bool`; not a repository / any failure → `none`.
- **Pure** `Ideil/UI/Git.lean`: `GitMark` (`M A ? D R !`, `style th`: added/untracked
  `gitAdded`, modified/renamed `gitModified`, deleted/conflict `gitDeleted`; `diffable` for
  modified/added/renamed), `GitMark.ofXY` (`??` untracked, `!!` skipped, `U*`/`*U`/`AA`/`DD`
  conflict, `R`/`C` renamed, `A.` added, `D` deleted, else modified), `Git.branchOf`
  (`## main...origin/main [ahead 1]`, `## master`, `## No commits yet on main`, detached → none),
  `Git.parseStatus` (a rename's `-z` second field is skipped; `?? dir/` loses its slash),
  `Git.parseHunks`, `Hunk {newStart newCount oldCount}`, `GutterMark`, `Git.gutterMark hunks line
  (lines := 0)` (0-based line; inside a hunk's new lines `added` when `oldCount = 0` else
  `modified`; a pure deletion (`newCount = 0`) marks 0-based line `newStart`, i.e. the line below
  the gap, whose top edge `▔` draws; a deletion at the end of the file marks the last line when
  `lines` is given), `Git.relTo`, `Git.dirsOf`, `GitAnswer {ok missing branch entries}`,
  `GitState {enabled root? branch marks dirs pending nextId want again diffPending}`.
- **Jobs / messages** (all `IO.asTask (prio := .dedicated)`): `AppJob.gitStatus id root |
  gitDiff id root path | gitShow root path | gitRun root args what`; `AppMsg.gitStatus id ans |
  gitDiff id path hunks | gitShown path text? | gitDone what code output`. `gitShown` is not
  handled by U6 (it falls to `appMsg`'s default); U7 adds the arm.
- **Reducer** `Ideil/UI/RunGit.lean`. `gitKick e cmds` runs after every event in `State.update`,
  right after `treeKick`. It wants a status when a `.save`/`.saveAll` command was emitted, on
  `Event.focus true`, and (via `gitWant`) on the first frame (`GitState.want := true` initially),
  F5 / "Sidebar: Refresh" (`RunGit.handle` wraps `refreshTree`, before `RunTree.handle`),
  "Git: Refresh" and every `gitDone`. A wanted status is sent when none is in flight, else
  remembered (`again`) and sent when the answer arrives, so bursts coalesce into at most one
  follow-up: that is the debounce. Typing emits none of these, so it never runs git (unit
  checked). When no status is in flight and the root is a repository, an active document whose
  `gitHunks` is `none` gets a diff job if its mark is diffable, else `some #[]` without a job; so a
  tab switch diffs the new tab once. A status answer resets `gitHunks` (`none` for diffable files,
  `some #[]` for the rest), so a save re-diffs. Stale status / diff ids are dropped.
  `missing` → `enabled := false` for the session, no message; not a repository → `root? := none`,
  marks and branch cleared, still enabled (a `git init` in the terminal is picked up by F5).
- **Enablement**: `initialState` sets `git.enabled := IDEIL_GIT != off`; the `State` default is
  disabled (unit tests and the GUI stub build states directly). The harness (`harness_py.py`)
  and `scripts/gui-drive.sh` default `IDEIL_GIT=off`.
- **Rendering**: gutter marker cell priority diagnostic `E/W/I` > progress `▎` > git (`▎` in
  `gitAdded` / `gitModified`, `▔` in `gitDeleted`); the leading gutter cell stays free (U8).
  The tree (`FileTree.draw` gained two defaulted arguments `git` and `gitDir`) shows ` M` etc. in
  the mark's style (background / reverse / bold of the row) before the dirty `●`; a directory with
  marks below it shows a dim ` •`. The status bar ends in ` | ⑂ branch` only when the whole status
  fits with it (full file name, full engine label, uncut check label); otherwise it is dropped
  first. ` | F1 help` comes after it when there is still room.
- **Commands** (palette only): `gitCommit` "Git: Commit…" (QuickPick input `Commit message (Enter
  commits all tracked changes, Esc cancels)`, then `git commit -q -am <msg>`; empty message
  cancels; `(unsaved changes are not included)` when a buffer is dirty; answer `Committed: <first
  line>` or `Git commit failed: <first line>`), `gitStash` "Git: Stash" (`git stash`), `gitRefresh`
  "Git: Refresh". Off / not a repository → a message saying so.
- **Theme**: `Theme.gitAdded/gitModified/gitDeleted` fields (Dark+ defaults equal `darkExtras`,
  `dark16` equal `extras16`), mapped in `Theme.ofSpec` (U9's pattern: `themeSlot?` still falls
  back to the extras, which hold the same values); `themeDiff` compares them.
- **Hunks of a dirty buffer are stale**: the gutter shows the diff of the file as last saved
  (lines shift while typing until the next save).

## Deviations

- `AppJob.gitStatus` / `gitDiff` and `AppMsg.gitStatus` / `gitDiff` carry a job id first (U5's
  pattern; stale answers are dropped by id).
- `gutterMark` has an extra defaulted `lines` argument (deletion at the end of a file).
- Scenario `68_git_marks` (plan said 54; first free number ≥ 68). It shows the sidebar with Ctrl-B
  (hidden by default in the pty harness).
- `Git.show` is `Git.«show»` (keyword).
- The GUI never sends `Event.focus`, so window activation does not refresh there (F5 / save do).

## Tests

Unit `GitT` in `LeanTests/Unit.lean` (parseStatus incl. the `-z` rename pair, untracked dir,
conflict, ignored, no upstream, detached, `No commits yet`; parseHunks; gutterMark added /
modified / deleted / end-of-file; relTo; dirsOf; the status bar at 80 cols with and without room;
tree suffix and `•`; gutter priority with a diagnostic and a progress line; theme colours; first
frame asks once, typing never, stale status and diff ids dropped, diff asked once, focus / F5 /
commit ask again, commit prompt + `commit -am` job, palette titles; git missing → disabled
quietly; `IDEIL_GIT=off` → no jobs; a real temp repository: status, diffU0, show; a non-repo →
none). Pty scenario `tests/scenarios/68_git_marks.txt`.
