# WP3-F: final fix round of round 3 (QA6-501..516, QA6-111, QA6-112)

Tests: `LeanTests/EditorFileRegressions.lean` (run by `ideil-gui-test`), unit checks in `LeanTests/Unit.lean`
(`U6: commit …`, `U7: gitDiffHead …`), engine fixture `tests/engine/fixtures/docdecl.lean`
(`docdecl.status.expected`, embedded and supervised), scenarios `76_reload_on_disk`, `77_new_file`,
`42_references_rename` (extended), `68_git_marks` (comment), `scripts/home-leak-check.sh` (qa.sh
stage `gui-test-home`).

## Decisions

- **QA6-501.** The source was right: `--decl-status` on a docstring + `@[simp]` + `private`
  declaration gives `range` from the docstring and `selection` on the keyword line, in both the
  embedded and the supervised engine (new fixture `docdecl`). The bug was only in
  `Chrome.declAt`: F-2 moved the lookup to the keyword line (`sel`), but the stale-line loop
  still compared the lines below with `d.start.line + k`. It now uses `d.sel.line + k`, and the
  loop length is `stop - sel`.
- **QA6-502, reload rule.** `RunDisk.decide` (pure): a text tab of an existing file whose mtime
  (seconds + nanoseconds, `Document.mtime`) changed is reloaded when unmodified; when modified it
  gets the one-line notice `<name>: file changed on disk (Revert File to reload)` once per disk
  mtime (`EditorDoc.diskNoticed`); deleted files, diff / theme tabs and never-saved buffers are
  left alone. `RunDisk.reloadDoc` keeps the cursor and the first shown line where the new text
  allows, drops the undo history (it describes the old text) and asks for git hunks again. When:
  the shell (`App.checkDisk`) checks every tab when the window regains the focus (TUI focus
  reports) and before F5 / Git: Refresh / Git: Diff with HEAD / Compare with… / Comparator: Audit
  (`Command.run` puts `Cmd.checkDisk true` in front of their commands, so the audit's cache key,
  a hash of the buffer, sees the new text), and the active tab when it changes and every 2 s
  (`RunDisk.pollMs`; the GUI gets no focus events, so the poll covers it). A reloaded active tab
  is sent to the engine at once (`hooks.onDocChanged`). Size is not compared: the mtime has
  nanoseconds on APFS and ext4. New palette command `File: Revert File` (reloads the active tab,
  dropping its changes); not added to the GUI File menu (the menu tests pin the menu layout).
- **QA6-503, minimum fix plus a count.** References and rename stay file-local (the engine's
  answers are per document) but now say so and never claim completeness: `N references in this
  file (Enter jumps); …`, `Renamed N occurrences in this file only; …`, prompt `Rename in this
  file to …`. A job (`AppJob.countMentions`) counts the other `.lean` files under the workspace
  root that mention the name as a whole identifier (`Search.mentionsWord`: `X.name` counts,
  `myname` / `name₂` / `name'` do not), and the message ends `K other files mention <name>: Find
  in Files` or `no other file mentions it`. The preferred project-wide rename (engine-confirmed
  hits, one undo group per file through Replace in Files) did not fit the time box: it is the
  open part of the row.
- **QA6-504.** The command-bar quick pick (U9) draws the title dim on the bar row only when it
  fits next to the query; the input prompts are longer, so nothing was drawn. A title that does
  not fit now gets its own rows under the input (bold, wrapped to the box, at most 3 rows), in
  both shells; the centred box (bar off) already had a title row.
- **QA6-505.** `kernelFacts` treated a declined check (`sorry`, an axiom the checker will not take)
  like a rejection naming the declaration. Only `rejected` is a kernel failure now; a declined
  check leaves the declaration's own status (`?`).
- **QA6-506.** At the source: `Tree.recentDisabled` and `ThemeFile.disabled` (like F-U9's
  `Config.disabled`), set by the `ideil-test` and `ideil-gui-test` mains, so the in-process
  `IdeilGui.run` never reads or writes `~/.config/ideil`. `scripts/home-leak-check.sh` runs a test
  binary with a throwaway HOME and fails if anything appears there (qa.sh stage `gui-test-home`).
- **QA6-507.** File > New File / palette: a new tab `untitled-N.lean` (smallest free N), modified,
  Lean mode (the engine follows it as the active tab like any buffer). Its Save opens the input
  `Save untitled-N.lean as (a path; Enter saves, Esc cancels)`; a relative path is under the
  workspace root (else the start directory), `.lean` is added without an extension, an existing
  file is not overwritten without the usual second Ctrl-S (`changedOnDisk`), a path open in
  another tab is refused. Save All skips untitled tabs (`… (untitled: Save names it)`); no
  recovery file is written for them.
- **QA6-508.** The commit takes the **current file only**: `git add -- <file>`, then on its
  answer `git commit -m <msg> -- <file>` (pathspec commit: other staged or modified files stay
  out). The prompt says `Commit message for <name> (Enter commits this file only, Esc
  cancels)`. Chosen over a confirm list because it needs no new UI and cannot surprise.
- **QA6-509.** `EngineBridge.onQuit` lists the app's descendants (`pgrep -P`, recursive, in
  `Rt.IO.descendants`) before the engine shutdown and SIGKILLs them after it
  (`Rt.IO.killAll`), so `lake env …` / `git remote …` children of a blocked worker die with the
  app. No C change (`ideil_sys.c` is at 99 lines); `pgrep` is on macOS and Linux.
- **QA6-510.** `ƒ` (U+0192) added to the GUI font's fixed glyph ranges.
- **QA6-511.** Diff tabs drop the infoview like the Color Theme tab (F-4); F9 / the bar glyph say
  `The infoview is hidden on diff tabs`.
- **QA6-512.** Not reproduced: TUI, embedded and supervised, right click on a local `n` in
  `nav.lean` lists the symbol items. Real GUI check: see the status file.
- **QA6-513.** The GUI status text starts with one space (the status hit test uses the same text).
- **QA6-514.** Deferred: a tab switch starts a new worker for the active file by design; keeping
  an elaborated snapshot per tab is an engine change.
- **QA6-515.** An undo / redo that changes a buffer while the Search tab lists hits runs the
  search again (`Command.run`), so the list never shows lines that are gone.
- **QA6-516.** A Solution `axiom` is not a helper: its row is `✗ axiom (not in Challenge)` and it is
  reported once, where it is used (`extra axioms: qa_ax (in rho_irrational)`); an unused declared
  axiom still fails the audit (`qa_ax (declared, unused)`).
- **QA6-111.** The GUI Key Reference has blank frame cells and a rounded `.box` decoration over
  the pane lines (clipped), as the palette; the TUI keeps `+--+`.
- **QA6-112.** `ideil_gui_set_appearance` (`c/ideil_gui_idle.m`, now 30 lines) sets
  `NSApp.appearance` to Aqua / DarkAqua; the GUI loop calls it when `themeIsLight` (editor
  background luminance) changes, so Light+ gets a light title bar.

## Deviations

- Commits carry the session's attribution lines (`Co-Authored-By: Claude Opus 5.5`), not the
  `Claude Fable 5.1` line of the dispatch message.
- Tests updated for the new behaviour: `F3Fixes` QA6-303 (the audit command list now starts with
  `checkDisk`), `Unit` `U7: gitDiffHead asks for HEAD`, `U6` commit checks, `rename applied`
  message; scenario `42_references_rename` messages.

## Open issues

- QA6-503: project-wide rename / references (engine-confirmed) not done.
- QA6-514 deferred; QA6-120 stays documented.
- The mention count reads the files on disk (an open, modified tab is counted from its saved
  text).
