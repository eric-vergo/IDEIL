# WP3-U6 status: git marks

**Done.** With `IDEIL_GIT` not `off` and the tree root in a git repository, the sidebar shows
` M` / ` A` / ` ?` / ` D` / ` R` / ` !` after files (in the git theme colours, before the dirty `●`)
and a dim ` •` on folders with changes below; the gutter's marker cell shows `▎` on added /
modified lines and `▔` where lines were deleted (after diagnostics and the progress bar); the
status bar ends in `⑂ branch` (`HEAD@abc1234` when detached) when it fits. Status runs on the
first frame, after save / save all, on terminal focus-in, F5, "Git: Refresh" and after commit /
stash, as a job with a 5 s timeout (bursts coalesce; typing never runs git); the active tab's
`git diff -U0 HEAD` is fetched once per status for changed files. "Git: Commit…" prompts for a
message and runs `git commit -am`; "Git: Stash" runs `git stash`. No `git` → off for the
session, quietly. `Git.«show»` + `AppJob.gitShow` / `AppMsg.gitShown` are ready for U7.

Files: `Ideil/UI/Git.lean`, `Ideil/Project/Git.lean`, `Ideil/UI/RunGit.lean` (new);
`Ideil/UI/{State,AppMsg,App,Commands,Run,Update,View,FileTree,Theme,ThemeSpec}.lean` (hooks);
`LeanTests/Unit.lean` (`GitT`, `themeDiff`), `tests/pty/harness_py.py` (`IDEIL_GIT=off`, `run`
step), `scripts/gui-drive.sh` (`IDEIL_GIT=off`), `tests/scenarios/68_git_marks.txt`,
`tests/scenarios/README.md`, `docs/THEMES.md`, `docs/MAC-APP.md`.
Decision: `docs/decisions/WP3-U6-git.md`.

Deviations: ids on the status / diff jobs and messages; `gutterMark`'s `lines` argument;
scenario 68 (not 54); `Git.«show»`; the GUI has no focus-in refresh.

Open: after "Git: Stash" (or a commit hook / checkout in the terminal) the open buffers are not
reloaded from disk; hunks of a dirty buffer are stale until save; the GUI has no focus event.
