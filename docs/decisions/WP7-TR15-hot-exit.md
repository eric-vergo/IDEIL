# WP7-TR15: recovery like VS Code (durable copies, automatic restore, quit without a save prompt)

2026-11-13, TR15. The owner's decisions 53 ("Recovery like VS Code: copies flushed to disk as written (power-cut
safe) + automatic restore on start after a crash or restart - unsaved files reopen with their content and a notice
on each tab, including never-saved scratch buffers") and 80 ("As VS Code: no prompt", for quitting). Before this
package a recovery copy was written by truncate-then-write beside the settings (`WP7-TR4-logs-recovery-caps.md`,
`WP7-TR4b-recovery-temp-folder.md`), only for a file's tab, and offered by hand after a crash; a quit asked to save.

## VS Code's behaviour beside IDEiL's

Observed in the pinned VS Code test copy (1.145.3, `tests/parity/vscode/run.sh hotexit`, session
`tests/parity/vscode/hotexit.mjs`, a scratch profile; results `/tmp/tr15-vscode/hotexit.json`, load 12-26; the
guard clean) with VS Code's defaults `files.hotExit: onExit`, `window.restoreWindows: all`, and dialogs drawn in
the page so they could be read. IDEiL's column is what `tests/pty/test_hot_exit.py`, `tests/gui/t1b.sh hotexit`,
`hotexit-quit` and `LeanTests/HotExit.lean` check.

| Case | VS Code (observed) | IDEiL | Deviation |
|---|---|---|---|
| Typed into three saved files and a new file, killed with SIGKILL 2.5 s after the last key | backups in `Backups/<workspace>/file/` and `untitled/`; the next start reopens all four, modified | copies in `recover/`; the next start reopens all three kinds (file, new file, scratchpad input), modified | VS Code reopened them in another order (the new file first, then the files last to first); IDEiL keeps each tab's place |
| A notice on a restored tab | none: the tabs are simply modified | `↺` on the tab while the restored change is unsaved; the message line and a switch to the tab say `Restored unsaved changes from 14:32` | the owner's decision 53 asks for the notice |
| Killed right after a keystroke | (not separated in the run: VS Code backs up about 1 s after the last change) | what was typed up to the last completed copy: a copy 1 s after the last change, at most 3 s while typing | IDEiL bounds continuous typing at 3 s; VS Code's delay restarts on each change |
| Quit (Cmd-Q) with unsaved buffers | quits in 0.4 s, no dialog; backups kept; the next start reopens all | quits at once, no dialog; every copy written durably first; the next start reopens all | none |
| A quit request from macOS (log-out, restart) | the same as Cmd-Q (`onExit`) | the window's close request: quits at once, never waits on a dialog, copies kept | see "The close button" |
| Closing one unsaved tab | asks: `Do you want to save the changes you made to a.lean?` Save / Don't Save / Cancel | asks: Save / Discard / Cancel | none |
| The file changed on disk after the backup | reopened with the unsaved text; Save fails with `The content of the file is newer`, Compare / Overwrite | reopened with the unsaved text; the notice says the file changed on disk since; Save asks Overwrite / Revert / Cancel | IDEiL says so at the start, VS Code only at the save; IDEiL has no Compare (Revert instead) |
| The file deleted after the backup | reopened, modified, with its path | reopened, modified, with its path; the notice says it is no longer on disk; Save writes it again | none |
| A damaged backup (cut to 20 bytes) | the tab reopened unmodified from disk; the backup's text dropped without a word | refused with one message (`1 recovery copy could not be read and was set aside as .bad (name: reason)`), the copy kept as `<name>.bad`, the tab from disk | IDEiL tells the user and keeps the damaged copy for them to look at |
| Twenty (twenty-three) unsaved buffers, SIGKILL | all reopened | all reopened (twenty files in the pty test) | none |
| A folder not trusted | not observed (the harness starts the copy with workspace trust off); VS Code restores backups in restricted mode too | restored like any open: restricted mode, no engine, Lake or git started | not observed in VS Code |
| No settings folder | (VS Code always has its user-data folder) | copies in the per-user temporary folder, which macOS empties at a restart: crashes only (decision 54) | VS Code has no such case |

## Choices

**Durable copies.** Written to `<copy>.tmp` (created 0600, never through a link), flushed with
`fcntl(F_FULLFSYNC)` (on macOS `fsync` alone leaves the data in the drive's cache; a file system without it gets
`fsync`), renamed over the copy, and the folder's entry flushed. A power cut therefore leaves either the old copy
or the whole new one, and a crash between the write and the rename leaves a `.tmp` file that is never read and is
overwritten by the next write. The flush is the new plain C file `c/ideil_flush.c` behind `Rt.IO.Fd.flushToDisk`;
`Rt.IO.writeDurable` is Lean. A planted link at a copy's name is replaced by the rename, never followed (TR4's test
of it changed from "the write fails" to "the link is gone and its target was not created").

Alternatives: `fsync` only (rejected: not durable on macOS, Apple's own `fsync(2)` page says so); writing in
place after `ftruncate` (the old way; a power cut can leave it empty); one journal file for all copies (a single
point of damage and a format of its own; one file per buffer is what VS Code does and what TR4 had).

**The delay.** One second after the last change, as VS Code; at most three seconds after the first change not
copied yet, so that continuous typing is copied too. Measured with the timing lock (load 47-50): a durable write of
a copy costs 20-30 ms on the writing task for 1 KB and 7 MB alike (the flush dominates), so writing once a second
at most is cheap, and much shorter delays would spend the drive's flushes on every pause in typing. The bound: what
was typed before the last completed copy comes back; that copy is at most about one second (three while typing
without a pause) plus the write's 20-30 ms behind the moment of the crash.

**Off the main thread.** Every copy is serialized and written by a task of one chain (`recoveryWrites`, FX2's chain
for large tabs, now for all), so they land in order and a removal waits for a write in flight. The main thread
only notes which buffers changed (`unsavedKey`, one pass over the tabs' modified flags per tick) and hands the
buffers to the task. A copy is written again only when its source changed (the tab's text version and place, or
the scratchpad's input). FX2's keystroke check is unchanged: `IDEIL_LARGE_FILE_BENCH`, parent and branch
interleaved three times, best medians for 500,001 lines end 3557 / 3152 µs, start 4357 / 4165 µs, middle
3509 / 3591 µs (load 47-50); the stub suite's large-file checks pass.

**What is copied.** A file's tab (named by its canonical path, as TR4), a File ▸ New File tab with text (named after
the workspace root and the tab's name; an empty new tab is not copied), and the scratchpad's input line (named
after the root). Names are never built from the text. Read-only tabs, tabs that failed to load, diffs, previews,
images and web tabs get no copy.

**The format.** A header (`IDEiL recovery copy 1`, kind, path, workspace root, time, the file's modification time
the buffer was based on, the tab's group and index, the cursor, the text's length), a blank line, the text as a
save writes it. Read back it is untrusted: `Backup.decode` refuses, with one reason, a missing first line, a header
over 16 KiB or not UTF-8, an unknown kind, a key twice, a bad number, a path that is not absolute and normalised
or holds a control character, a text of another length than stated, over 128 MiB or not UTF-8; unknown keys are
skipped for a later IDEiL. The fuzz target `recovery-copy` checks that it is total and that what it reads writes
and reads back the same. TR4's plain copies (no header) are refused like any damaged copy (set aside as `.bad`):
they existed only in this round's unreleased builds.

**Restore.** At the start (`initialState`) and on Open Folder (`AppJob.loadBackups`): the copies whose root is the
folder's. The session reopens file tabs as before; a copy then becomes its tab's text as one undoable edit (Undo
shows the file on disk), the tab modified, with its notice; a tab not reopened by the session is opened at the
copy's place (group, index). A tab that already shows the file with unsaved changes of this session keeps them.
The restored tab keeps the modification time the copy was made against, so a save of a file changed on disk asks
first, and the disk check's own notice is not repeated. The session file is unchanged (`version = 1`, no new key):
an older IDEiL reads it as before.

**Quitting.** With copies kept (a recovery folder and `IDEIL_RECOVERY` not `off`) the quit key and menu quit at
once, keeping the copies (`State.quitKeeps`; the shell writes every copy that is not current and waits for the
chain before the process ends). Closing one tab with unsaved changes still asks. The setting `askToSaveOnQuit = on`
brings back the old question on quit (off by default; the guide's Quitting); its Discard removes the copies.
Without copies kept (`IDEIL_RECOVERY=off`) the quit asks as before, so unsaved text is never lost without a word;
this also keeps the test suites' quit dialogs, which run with recovery off.

**The close button.** The GUI cannot tell the window's close button from a quit request of macOS: GLFW turns
`applicationShouldTerminate:` into the same close request, and telling them apart needs Objective-C, which this
round does not add. Since a system quit may never wait on a dialog, the close request quits at once with copies
kept, even with `askToSaveOnQuit = on` and even when a command runs in the terminal panel (VS Code's
`terminal.integrated.confirmOnExit` is `never` by default too). On macOS VS Code's own window close (not the app's
quit) asks when `files.hotExit` is `onExit`; IDEiL is one window whose close quits the app, which is VS Code's
`onExit` case on Windows and Linux (closing the last window quits, no prompt).

## Defaults taken, pending the owner's review

1. The close button quits without a dialog whenever copies are kept, also with `askToSaveOnQuit = on` and with a
   command running in the terminal panel (it cannot be told from macOS's quit request; see above).
2. The quit key still asks when a command runs in the terminal panel (only that question; the unsaved buffers are
   kept), as before this package; VS Code does not ask by default.
3. The delay: 1 s after the last change (VS Code's), at most 3 s while typing (VS Code has no such bound).
4. The setting's name `askToSaveOnQuit` (`on` / `off`, off by default), in the settings file only (no command).
5. The notice: `↺` after the tab's name while the restored change is unsaved, and the message `Restored unsaved
   changes from 14:32` (`12 Nov 14:32` on another day) at the start and on a switch to the tab; a changed or gone
   file adds what happened; a copy from the temporary folder says so.
6. A damaged copy is set aside as `<name>.bad` and named once in the message line (VS Code drops it silently).
7. TR4's header-less copies are refused like damaged ones.
8. An empty File ▸ New File tab gets no copy and does not come back.
9. Two IDEiL instances on the same folder: the second start restores the first one's live copies too (VS Code
   prevents a second window on one folder); not handled.

## Not verified

A real power cut, and a real log-out or restart of macOS (never staged on this machine): the write path is tested
with a stand-in that fails at each step (`TestHooks.durableStandIn`), and the system's quit request is the same
close request the GUI tests send. GLFW answers macOS's quit request with "cancel" and then closes the window, so a
log-out may be reported as cancelled by IDEiL once; noted for a later package (it needs Objective-C).
