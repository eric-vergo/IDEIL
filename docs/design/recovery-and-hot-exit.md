# Recovery copies, hot exit and safe files

IDEiL keeps a durable copy of every unsaved buffer, restores the copies automatically at the next
start, and quits without a save question when every unsaved buffer has a copy (*hot exit*, as VS
Code's `files.hotExit` default `onExit` does). Around that: unsaved work is never lost without a
word, a project's open tabs and layout come back per project (the session), saving refuses to
overwrite a file that changed on disk, and IDEiL's log files and its readers of other programs'
output are bounded. Where it lives: `Ideil/Project/Recovery.lean` (where copies live and how they are
named, and the marker of discarded copies), `Ideil/UI/BackupText.lean` (the copy's format),
`Ideil/UI/QuitRule.lean` (the quit rule's pure decision), `Ideil/UI/App/Files.lean` (the shell's
writes, `syncRecovery`, `quitChecked`), `Ideil/UI/RunBackup.lean` and `Ideil/UI/RunCore.lean`
(restore and quit in the reducer), `Ideil/Rt/IO.lean` (`writeDurable`, `LineReader`), `c/ideil_flush.c`,
`c/ideil_errlog.c`, `c/ideil_term.c` (the terminal's crash handler), `Ideil/Project/Session.lean`,
`Ideil/UI/SessionText.lean`, `Ideil/UI/Session.lean`, `Ideil/Project/Document.lean` and
`Ideil/Core/Document.lean`. The `docs/SECURITY.md` rows are S-8 and S-11.

## The problem

1. Text typed and not saved must survive a crash of IDEiL, a kill, a crash of the machine and a
   power cut, up to a bounded delay before the event.
2. After such an event the next start reopens every unsaved buffer, with its text, where it was:
   files, File ▸ New File tabs never saved, and the Scratchpad's input line.
3. A quit keeps unsaved buffers instead of asking, as VS Code does, but only when each of them is
   in fact kept; otherwise the user is asked. Closing one tab with unsaved changes still asks.
4. A copy is read back as untrusted input: a crash can damage it, and anything can be planted in the
   folder. A copy is never written into the project, never through a link, and never where another
   user can read or plant it.
5. A save never overwrites a file that changed on disk without asking, and never writes a buffer
   that failed to load over its file.

## The design

### Where copies live and how they are named

Copies live in the settings folder: `<settings folder>/recover/` (the settings folder is
`IDEIL_HOME`, else `IDEIL_CONFIG`'s folder, else `~/.config/ideil`), created with mode 0700, each
copy written with mode 0600 and never through a symbolic link. So a copy cannot be committed, synced
or read by another user with the project, and `.gitignore` plays no part.

A copy is found again by its name alone (`Recovery.fileName`): 16 hex digits of the 64-bit FNV-1a
hash of the file's canonical path (absolute, normalised, then its real path), `-`, and the file's own
name with every character outside `A–Z a–z 0–9 . _ -` replaced by `_`, at most 64 of them. The hash
keeps two files of the same name apart; the readable part is there for a person looking in the
folder. FNV-1a is used rather than Lean's `String.hash` because its value is fixed by its
definition, so a later IDEiL on another toolchain finds the copies of an earlier one, and the test
harness computes the same name in Python. A File ▸ New File tab's copy is named after the workspace
root and the tab's name, the Scratchpad's after the root. Names are never built from the text. The
name is the index: there is no index file a crash could leave out of step.

**Without a settings folder** (`IDEIL_HOME=off`, or `HOME` not set, empty or relative) the copies go to
`<per-user temporary folder>/ideil-recover/` (`Recovery.tempDir`). The folder is `$TMPDIR` when its
real path is a directory of this user that neither its group nor others may write, else the
per-user folder `confstr(_CS_DARWIN_USER_TEMP_DIR)` names (`userTempDir`, in `c/ideil_errlog.c`);
never a folder others may write. The directory itself must be private (`privateDir`: opened with
`O_NOFOLLOW | O_DIRECTORY`, owned by this user, set to 0700 through the descriptor); when something
else is at its name (a link, a file, another user's directory) no copy is written and none is
offered. Such copies survive a crash, not a restart of the machine, and the restore notice says
"in the temporary folder until a restart".

### Durable writes off the main thread

`Rt.IO.writeDurable` writes a temporary file of its own beside the copy (`<copy>.<clock>-<n>.tmp`,
`durableTemp`: created exclusively with mode 0600, so never an existing file, never through a link,
and never shared by two writes of one copy), flushes it to the disk itself (`Rt.IO.Fd.flushToDisk`,
`c/ideil_flush.c`), renames it over the copy and flushes the folder's entry. On macOS `fsync(2)` is
documented to hand the data to the drive, whose cache may still lose it, so the flush uses
`fcntl(F_FULLFSYNC)`, falling back to `fsync` on a file system that does not support it. A power cut
therefore leaves either the old copy or the whole new one. A failure before the rename removes the
temporary file and is thrown; a failure of the folder's flush after the rename is not an error (the
copy is already the new one) and is the result `false` ("written, not flushed"). A crash between the
write and the rename leaves a `.tmp` file that is never read; a start removes such a file once it is
older than ten minutes (`Recovery.dropStaleTemp`; a younger one may be another instance's write). A
link planted at a copy's name is replaced by the rename, never followed.

The copies are written `recoveryMs` (1 s) after the last change of an unsaved buffer, and at most
`recoveryMaxMs` (3 s) after the first change not copied yet while changes keep coming, so continuous
typing is copied too; a copy is written again only when what it is written from changed
(`WantedCopy.sig`: the tab's text version and place, or the Scratchpad's input). The main thread only
notes which buffers changed and hands them to a task: every write is a task of one chain
(`recoveryWrites`), each starting when the one before it ended, so copies land in order; every
removal of a copy and the read of File ▸ Restore from Recovery Copy wait for the chain, so a write
never lands after the removal of its copy.

Every write reads its copy back and decodes it (`Recovery.writeChecked`) and records how it ended
(`copyOutcomes`). `State.backupsOn` means "copies can be written now": it starts from a probe of the
folder (`Recovery.probe`: created if missing, a file created and removed in it) and follows each
write; a failed write turns it off, the next success turns it on again. The first failure says
`Recovery copies cannot be written (why); a quit asks before discarding unsaved changes`; a tab that
can have no copy (a name or path that cannot name one, a text over 128 MiB, a file that could not be
read) is named once with why. Restoring does not depend on it (`State.recoveryOn`): copies in a
folder that cannot be written now are still read.

What gets a copy: a file's tab, a File ▸ New File tab with text, and the Scratchpad's input line. Not
read-only tabs, tabs that failed to load, diffs, previews, images, web tabs, an empty new tab, or
code a web page put into the Scratchpad (`workspace-trust.md`).

**The terminal's crash handler** (`c/ideil_term.c`) writes its own copy on a fatal signal:
`<copy>.crash.tmp` (0600, not through a link), flushed, renamed over the copy, so a crash during that
write leaves the old copy whole; its own temporary name never meets the chain's.

### The copy's format, read as untrusted

A copy (`Ideil.UI.Backup`) is a header, a blank line, and the text exactly as a save writes it. The
header is `key = value` lines after the fixed first line `IDEiL recovery copy 1`: `kind` (`file`,
`untitled`, `scratch`), `path`, `root`, `time` (when written), `mtime` (the file's modification time
when its tab last loaded or saved it), `tab` (group and index), `cursor`, `bytes` (the text's
length). `Backup.decode` refuses, with one reason, a missing first line, a header over
`maxHeaderBytes` or not UTF-8, an unknown kind, a key twice, a number that is not one, a path that is
not absolute and normalised or holds a control character, a text of another length than stated,
over `maxTextBytes` (128 MiB) or not UTF-8; unknown keys are skipped, for a later IDEiL. The contract:
`decode (encode b) = .ok b` for every `b` that `valid` accepts and whose numbers `fits` (at most
`maxDigits`, 20, digits each), and a copy with a longer number is refused. A copy whose header reads
but whose text is damaged is set aside as `<name>.bad` when its own workspace opens and named once
on the message line (`1 recovery copy could not be read and was set aside as .bad (name: reason)`),
so the user can look at it; the tab comes from disk.

At a start only each copy's header is read first (`Backup.headerRoot`); only the copies of the
opened root are read in full.

### Restore

At the start (`initialState`) and on Open Folder (`AppJob.loadBackups`), the copies whose root is the
folder's are restored (`State.applyBackups`). The session reopens file tabs as before; a copy then
becomes its tab's text as one undoable edit (Undo shows the file on disk), the tab modified. A tab not
reopened by the session is opened at the copy's place (group, index): the file as it is on disk, or
an empty tab of that path when it is gone; an untitled copy opens an untitled tab of its name; the
Scratchpad's copy fills its input line when that is empty. A tab that already shows the file with
unsaved changes of this session keeps them.

Each restored tab shows `↺` after its name while the restored change is unsaved, and the message
line, at the start and on a switch to the tab, says `Restored unsaved changes from 14:32`
(`restoreNotice`; `12 Nov 14:32` on another day), adding what happened to the file since: changed on
disk (the tab keeps the copy's text and the modification time the copy was made against, so a save
asks before overwriting the newer file), no longer on disk (a save writes it again), or no longer
readable as text (a save asks before overwriting it). A tab that already failed to load its file is
never given the copy, because its text would sit in a tab that cannot be saved; the copy is kept and
the start's message names it. The restored copies are handed to the shell, which owns them from then
on: a save, a revert, closing the tab without saving or a quit that discards removes them.

A copy of a folder that is gone is restored in a window without a folder, as VS Code restores the
backups of a missing folder in an empty window: nothing is aged out, because the copy may be the
only place that text exists.

### Quitting

**The rule: unsaved text is never lost without a word.** At every quit route, each piece of
unsaved text (an unsaved tab, the Scratchpad's input) ends in one of three places before IDEiL
ends: a saved file, a current recovery copy that the next start restores, or a quit dialog that
named it and that the user answered. The pure part is `Ideil/UI/QuitRule.lean`; the shell applies it
in `quitChecked` (`Ideil/UI/App/Files.lean`), which every quit but a signal's passes.

**What a dialog names is recorded when it opens** (`State.quitNamed`, a `QuitRule.Named`: the tabs by
their paths, and whether it named the input). Discard and Save All act on that record, never on
what is true when the button is pressed: a copy write that fails while the dialog is open does not
make the dialog name something it did not show.

`State.quitAsks` (`Ideil/UI/RunCore.lean`): a quit asks first when a command runs in the terminal
panel; when there are unsaved buffers and either copies cannot be written now (`backupsOn` off) or
the setting `askToSaveOnQuit` is on (off by default); or when no recovery copy keeps the
Scratchpad's input (`scratchUnkept`: copies are off, there is no recovery folder, or copies cannot be
written now). Otherwise the quit keeps the copies and records nothing (the empty record).

**The check of every quit** (`quitChecked`, from `Cmd.quit` and from the Save All of a quit
dialog):

1. Each unsaved item that the record does not name gets its copy written when its text changed
   since its last copy; the writes are waited for and each is read back (`writeWanted`,
   `waitRecoveryWrites`, `copyOutcomes`).
2. Each such item without a current copy (`QuitRule.mustName` of `quitEntries`: its copy holds an
   older text, its last write failed, it can have no copy, or copies are off) stops the quit. The
   no-recovery-copy dialog (`State.uncopiedQuit`) names it, and the record then names it too. When
   the only such item is the Scratchpad's input, which Save All cannot save, the dialog says so and
   offers Quit and Cancel (`State.inputOnlyDialog`); else it offers Save All, Discard and Cancel.
3. The copies of what the record names are removed (the user chose to discard that text), and so
   is every copy of this shell that nothing keeps (`clearRecovery`). No other copy is removed.
4. A copy that cannot be removed (below) is told about before the quit ends.

**The routes.** Each ends in the check above:

- *Hot exit* (`askToSaveOnQuit = off`, copies writable): the quit records nothing, so every unsaved
  item needs a current copy; one that has none is asked about by name.
- *The quit dialog's Discard* (Ctrl-Q again in the terminal UI, the button in the GUI): the record
  names the unsaved tabs, and the Scratchpad's input when no copy keeps it; every other item needs
  a current copy (step 2 names the input when its copy failed while the dialog was open).
- *Save All* (of the quit dialog or of the no-recovery-copy dialog): saves each unsaved tab, as VS
  Code's does (`Cmd.saveAll`, then `Cmd.quitIfSaved`); when a save fails IDEiL stays open and the
  message names what was not saved (`State.notSavedQuitText`). When every tab is saved, the quit is
  checked again with nothing named: the input keeps a current copy, or a dialog asks about the
  input alone.
- *Copies off* (`IDEIL_RECOVERY=off`, no recovery folder): the quit asks about every unsaved tab and
  about the input, which the dialog names beside the tabs ("Unsaved changes in a.lean, the
  Scratchpad's input."); a quit with only the input asks too ("The Scratchpad's input has no
  recovery copy (recovery copies are off)." / "It cannot be saved to a file. Quitting loses it.",
  `[Quit] [Cancel]` with Cancel selected).
- *The window's close button and a quit request of the system*: below. *The menu's Quit, Cmd-Q and
  the terminal UI's Ctrl-Q* are the quit command.
- *A signal* (SIGTERM, SIGHUP) never waits: the copies are written at once (`keepCopies`); with
  copies off or a folder that cannot be written, a signal loses what no copy keeps.

**A copy that cannot be removed.** A quit removes the copies of the changes the user discarded,
and a save removes the copy of the saved file (`dropRecoveryOf`). When such a removal fails (a
folder that cannot be changed, a disk error), the copy stays, and the next start would restore it:
text the user discarded, or an older text over the saved file (with a "changed on disk" notice).
Each failed removal is recorded (`removeFailures`) and tried again at the quit. When a copy is
still there, the quit records it in the marker beside the recovery folder
(`<recovery folder>.discarded`, `Recovery.markDiscarded`; beside it, so that it can be written when
the folder itself cannot be changed) and tells the user before it ends (`State.removeFailedQuit`:
"IDEiL could not remove the recovery copies of a.lean." and "The next start does not restore
them.", or, when the marker could not be written either, "The next start restores them, because
IDEiL could not record this.", `[Quit] [Cancel]`). The marker names a copy by its file name, its
`time` and the FNV-1a hash of its text, so a later copy at the same name is restored as usual. The
next start (`Recovery.loadFor`) neither restores a copy the marker names nor keeps it when it can
remove it, and keeps in the marker only the lines of copies that are still there.

**The close button** cannot be told from a quit request of the system (log-out, restart): both arrive
as one close request. Since a system quit should not wait on a dialog, the close request quits at
once with copies kept (`closeRequestQuit`, which records nothing), without the setting's question
and even when a command runs in the terminal panel; the check above still applies, because losing
text without a word is the worse outcome. Without copies a close request is the quit command. A dialog open at that moment closes without an answer, except the quit
question itself (`closeRequestDialog`). A quit on a signal (SIGTERM, SIGHUP) never waits.

### Sessions

One file per workspace root in the settings folder's `sessions/` (`IDEIL_SESSION=<dir>` overrides,
`off` reads and writes nothing), named by the hex of the canonical root's hash
(`Session.fileName`; `Session.canonical` resolves links, so two spellings of one folder name one
session). Its text
(`Ideil/UI/SessionText.lean`) is `UIConfig`'s grammar: the open text tabs with path, cursor, scroll
and group, the active tab, and the layout (side bar and infoview with their widths in points, the
panel's height, visibility and tab, the groups' proportions). A file of another `version`, or without
a `root`, reads as nothing, so the editor opens with no tabs rather than with another project's.

Only text tabs with a path inside the root are saved: not untitled tabs, tabs that failed to load,
tabs outside the root, previews, web tabs. A session is saved 2 s after a change (`sessionKick`,
`sessionDebounceMs`), at once on quit, before a workspace switch and on Close Folder; it is loaded at
a launch with a folder or a file (session tabs first, then the given files not among them, the first
given file active; missing files skipped with a count) and on every workspace switch. View: Reopen
Session Tabs re-applies the session as restored at load, only the tabs not open, without touching
the layout. The file is read by the bounded reader (`ConfigDir.sessionCap`); one that is unreadable
or of another version is moved aside to `<file>.bad`, so the next save does not overwrite it and the
message comes once.

### Saving and loading safely

`Document.load` reads through `Rt.IO.readUser` (`workspace-trust.md`): a directory, a FIFO, a device,
a link loop or a file over 256 MiB, and a file that is not UTF-8, load as an empty buffer with a load
error, and `Document.save` refuses to write such a buffer. `save` also refuses a path that names no
file (`isFilePath`: a special tab's `<…>` name, a web tab's `web:<n>`).

**What a tab records.** At load and after each save a document records what was at its path
(`Document.recorded`): the file, by its modification time, device, inode and size (`Stamp`, read
from the descriptor that read or wrote the bytes), or no file at all (a tab opened on a missing
path, a Save As target that was free, a file the tab saw go). A tab restored from a recovery copy
knows the time only.

**The decision.** Every save of a user's file (Save, Save All, the save of a close or a quit, Save As,
Replace in Files) goes through `Rt.IO.writeChecked`, which looks at the path (`observe`: absent, a
regular file and its identity, or something else) and follows `Core.SaveStep.decide`: nothing there
→ create; the recorded file there → replace; another regular file → conflict, nothing written;
anything else (a folder, a dangling link) → refused. A conflict opens "File Changed on Disk" with
`[Overwrite] [Revert] [Cancel]`, Cancel selected (Ctrl-S overwrites); a Save As onto a taken name opens
macOS's question "“made.lean” already exists. Do you want to replace it?" with `[Replace] [Cancel]`,
Cancel selected, and the tab keeps its untitled name until a write succeeds. The answer records the
file the conflict found (`Recorded.ofFound`, `EditorDoc.conflictFound`), so it replaces exactly that
file and a file changed once more is asked about again. A tool that rewrites the file with identical
content still triggers the question; that is the safe direction.

**The write.** A create opens with `O_CREAT | O_EXCL` (`c/ideil_save.c`): a file another program made
between the look and the create fails it, and the save is a conflict with what is there. A replace
writes the text to a fresh file beside the file (a symbolic link is followed to its file; the
permission bits, the ACL and the extended attributes are copied, not the times or the ownership),
flushes it, and swaps the two names in one step (`renamex_np(RENAME_SWAP)`); the file the swap moved
aside is compared with the identity of the look, and when it is another one (a program wrote in
between) the names are swapped back, the new text removed and the save is a conflict. A volume that
cannot swap gets a second look immediately before a plain rename. A file with more than one name, or
in a folder where IDEiL may not create a file, is written in place through a descriptor checked
against the identity first (then a failure in the middle of the write can leave it partly
written); a file IDEiL may not write (`access(W_OK)`) is refused. The identity of the new file, read
from its own descriptor, is what the tab records next.

**The disk check** (`RunDisk.decide`, every two seconds and on focus) compares the same record with
`observe`: a file found where the tab recorded none (a tab opened on a missing path) is a change like
any other, and so is a file of the same time with another inode or size. A read of a changed file
that fails (not UTF-8, too large, a folder in its place) keeps the tab's text, which then counts as
modified (`RunDisk.failedDoc`), says why once, and records `EditorDoc.reloadFailed`; the tab keeps
its record of the old file, so its next save asks.

**The other writers** of a user's file make or move it in one step: the Explorer's New File creates
exclusively (`Rt.IO.createExclusive`), its Rename and the Library's Get move with
`renameExclusive`, the theme export onto a free path renames exclusively (`writeDurable` with
`exclusive`). IDEiL's own files (settings, sessions, recovery copies, the scratch history) are
written with `writeDurable`; a damaged copy is set aside under the first free `.bad` name by an
exclusive rename, and a copy that cannot be renamed stays (never deleted).

Line endings: the first line ending decides. If it is `\r\n`, the file is loaded with every `\r\n`
turned into `\n` and every `\n` is written back as `\r\n`, so the file stays CRLF throughout; a file
whose first ending is LF is kept byte for byte. An existing file without a final newline is saved
without one (an empty file stays 0 bytes); a new file gets one.

### Logs and input caps

**Standard-error logs** (`c/ideil_errlog.c`): a Finder launch of the GUI and the terminal UI's raw
screen write their standard error to a fresh `<name>-<pid>.log` (`<name>-<pid>-<k>.log` when taken)
in the per-user temporary folder (the same rule as the copies' fallback; never a shared folder),
created with `O_EXCL`, `O_NOFOLLOW` and mode 0600: never through a link and never an existing file.

**Readers of other programs' output.** `Rt.IO.LineReader` returns a line of more than `maxLine` bytes
(`maxLineBytes`, 16 MiB) as its first 16 MiB followed by ` [line truncated at 16 MiB]`, and drops
the rest of that line; the next line is whole. A reader thus holds at most 16 MiB and one read, and
what was lost is said rather than hidden or turned into an error that would stop a build. The append
is linear (the buffer is taken out of its reference, the consumed prefix dropped only when it is at
least half the buffer). The language-server client refuses a `Content-Length` over 256 MiB before
reading the body, and its reader treats that as the end of the stream. The engine worker cuts each
message's text to `msgMaxBytes` (256 KiB) and a whole push or answer to `pushMaxBytes` (2 MiB) of
message text, with a line that says how many bytes are not shown (`Ideil/Engine/Worker.lean`), so a
diagnostics push always reaches the editor.

## Alternatives considered

- **Where copies live.** Beside the file with a `.gitignore` entry (still inside the repository, and
  a write where the user may not want one); the platform cache folder (the system may empty it, and
  unsaved work is not a cache); the per-user temporary folder (emptied by a restart, which is when a
  copy is needed) except as the fallback when there is no settings folder. For the fallback,
  `$TMPDIR` as the logs once took it (a `$TMPDIR` naming a shared folder would put copies there), only
  `confstr`'s folder (a user's private `$TMPDIR` would be ignored), or a per-user name in any
  temporary folder (unnecessary once the base is checked to be this user's alone).
- **Durability.** `fsync` alone (not durable on macOS); writing in place after `ftruncate` (a power cut
  can leave the copy empty); one journal file for all copies (a single point of damage and a format of
  its own; one file per buffer is what VS Code does).
- **The delay.** A shorter delay would spend the drive's flushes on every pause in typing; VS Code's
  one second after the last change, with a three-second bound while typing that VS Code does not
  have.
- **Deciding at the quit in the reducer** from a per-tab "has a current copy" flag: the copy of the
  last keystrokes is written at the quit, so the flag is always one step behind and would ask on most
  quits. Asking only when copies are off: a failure for one buffer (its name, its size) leaves the
  folder writable.
- **VS Code's second form** (an error dialog, OK / Quit Anyway, when the backup throws). One form,
  the quit dialog's, serves both cases.
- **Acting on the state when a button is pressed** (what the dialog would name at that moment), not
  on the record taken when it opened: a copy write that fails while the dialog is open then made the
  dialog's Discard drop the Scratchpad's newest input, which the dialog on screen had not named.
- **Naming the Scratchpad's input in every asking dialog**: with copies writable the input keeps a
  current copy, so naming it would ask about text that is not at risk, and Save All could not save
  it. It is named when no copy keeps it (copies off, or copies that cannot be written).
- **Removing a copy and saying nothing when the removal fails**: the next start then restored text
  the user discarded, or an older text over a saved file. Skipping, at the start, every copy older
  than its file was rejected too: after a crash the user's unsaved text in a copy is older than a
  file another program changed, and it must still come back.
- **Ageing out copies of a folder that is gone.** It deletes text that may exist nowhere else.
- **Reading other workspaces' copies in a task after the first frame.** The opened root's copies are
  needed before it, and the others need only their headers.
- **On an external change:** writing a conflict copy beside the file instead of asking. Asking keeps
  one file of truth.
- **How a save replaces a file.** In place (open, truncate, write), as many editors
  do: a failed or interrupted write leaves the file cut short, and another program's write between
  the check and the open is lost. A plain rename after a second look: the moment between the look and
  the rename remains. The swap (`RENAME_SWAP`) checks the file it moved aside, so a write in that
  moment is put back; it costs a second rename only when it finds one. The swap gives the file a new
  inode, so a file with several names is written in place instead, and a file whose folder IDEiL
  cannot write too.
- **What a tab records.** The modification time alone (one replaced by a file of the same time went
  unnoticed); the content's hash (a read of the whole file on every check). Device, inode, size and
  time are one `stat`.
- **A read-only file.** VS Code offers to overwrite it; IDEiL refuses, and the user changes the
  permission.
- **Long lines:** dropping a line silently, or ending the stream with an error. The first hides that
  output was lost, the second stops a build for one long line.

## Measurements

Where a figure below names no machine or no date, it was not recorded.

**A durable write of a copy** (November 2026, with no other timed run at once, one-minute load 47 to
50; machine not recorded): 20 to 30 ms on the writing task for 1 KB and for 7 MB alike, the flush
dominating. So the bound on what a crash loses is the last completed copy: about one second after
the last change (three while typing without a pause) plus that write.

**The keystroke cost of moving the copies to a task** (same session; `IDEIL_LARGE_FILE_BENCH`, the
code without and with the task chain interleaved three times, best medians for a file of 500,001
lines): typing at the end 3557 / 3152 µs, at the start 4357 / 4165 µs, in the middle 3509 /
3591 µs.

**Reading only the headers of other workspaces' copies** (November 2026, interleaved runs, load 23 to
25; machine not recorded): 200 copies of 1 MiB of another workspace, start to first frame 839 to
908 ms when every copy was read in full, 298 to 401 ms when only headers are read.

## What is tested and what is proved

Tested:

- copies, restore and hot exit: `LeanTests/HotExit.lean` (the format both ways, damaged and hostile
  copies, durability through a stand-in that fails at each step, `TestHooks.durableStandIn`),
  `LeanTests/UnsavedWork.lean` (the uncopied-tab quit, `backupsOn`, restoring a file that cannot be
  read as text, which copies each quit route removes, a full disk and a read-only folder while the
  quit dialog is open, copies off, a copy that cannot be removed and the marker),
  `LeanTests/QuitRule.lean` (the quit rule over every combination of a tab unsaved or not, the input
  or not, copies on or off, a current, stale or failed copy, a removal that works or fails, and the
  route), `tests/pty/test_unsaved_work.py` (the Scratchpad's input after the quit dialog's Save All
  and Discard), `tests/pty/test_quit_names_unsaved.py` (each case ends with a start on the same
  settings folder: Discard after the input's copy failed while the dialog was open, copies off, a
  copy that cannot be removed after Discard, after Save All and after the no-recovery-copy dialog,
  and nothing writable), `tests/pty/test_hot_exit.py` (twenty files and a SIGKILL among its cases),
  `tests/pty/test_crash.py` (the crash handler and the standard-error log), `tests/gui/app-flows.sh` flows
  `hotexit`, `hotexit-quit` and `recover` (`tests/gui/hotexit_edit.txt`,
  `hotexit_restore.txt`, `hotexit_quit.txt`, `hotexit_nocopy.txt`,
  `hotexit_noname.txt`, `recover_edit.txt`, `recover_offer.txt`,
  `recover_offer_nohome.txt`), the flow `quit-save-all` (`tests/gui/quit_save_all.txt` and
  `tests/gui/quit_save_all_restore.txt`: the input's copy is the one left after Save All),
  `tests/parity/vscode/hotexit.mjs` with `tests/parity/vscode/run.sh`
  (VS Code's behaviour observed in its pinned test copy, for the comparison);
- the fuzz targets `recovery-copy` and `settings-session` (`LeanTests/Fuzz/Project.lean`, run by
  `LeanTests/Fuzz/Runner.lean`): structured generators
  mixed with byte mutations; each must reach its oracle on at least 35 % of its inputs (at seed 7 and
  2,000 inputs, 49 % and 52 %), and the self-test plants a writer bug in each round trip;
- the folders: `LeanTests/LocalHardening.lean` (the recovery folder's modes, a shared temporary
  folder refused),
  `LeanTests/NoSettingsFolder.lean`, `tests/pty/test_nohome.py`;
- sessions: `LeanTests/SessionRestore.lean`, `LeanTests/SessionFolderRegressions.lean`,
  `tests/scenarios/84_session_restore.txt`, `tests/gui/session_mouse_1.txt` and
  `tests/gui/session_mouse_2.txt` through `scripts/gui-session-check.sh`;
- saving and loading: `tests/scenarios/crlf_edit_end_of_line.txt`,
  `external_change_not_overwritten.txt`, `open_invalid_utf8_or_dir.txt`,
  `empty_file_roundtrip.txt`, `save_appeared_file.txt`, `save_as_existing_file.txt`,
  `LeanTests/UserFileOpen.lean`, `LeanTests/SafeSave.lean` (the writer on real files: a file that
  appeared, the races through a stand-in for another program between the look and the write,
  `TestHooks.saveStandIn`, links, hard links, modes, read-only files, folders, the answers, and sixty
  cases of the writer against the decision), `LeanTests/EditorFileRegressions.lean` (the disk
  check), `tests/pty/test_unsaved_work.py` (a reload that fails), `tests/gui/app-flows.sh` flow
  `saveconflict` (`tests/gui/save_conflict.txt`: both questions by mouse).

Proved: `proofs/IdeilProofs/Project/Recovery.lean`: `fileName_one_component` (a copy's name is a
single path component, never `.` or `..`), `dirFrom_eq_some_iff`, `dir_some`;
`proofs/IdeilProofs/UI/BackupText.lean`: `decode_valid` (whatever `decode` accepts is `valid`). The
round trip `decode (encode b) = .ok b` is checked by the fuzz target, not proved.
`proofs/IdeilProofs/Core/SaveCheck.lean`: `decide_writes_iff` (a save writes exactly where nothing
is or the recorded file is), `decide_replace`, `decide_absent_file`, `decide_ofFound` (the answer
replaces that file and asks again about another), `disk_keep_file` (the disk check is quiet about a
regular file only when it recorded it or already said its notice). That the create is exclusive and
the swap checks what it moved aside is the system's part, tested, not proved.

## Known limits

- A real power cut and a real log-out or restart of macOS were not staged; the write path is tested
  with a stand-in that fails at each step, and the system's quit request is the same close request
  the GUI tests send.
- What a crash loses is bounded by the delay above, not zero.
- The terminal's crash handler serializes a tab of more than 10,000 lines in a task, so for a few
  hundred milliseconds after an edit its text may be older than the chain's last durable copy; a
  fatal signal in that window replaces the newer copy with the older text, whole.
- Two IDEiL instances on the same folder: the second start restores the first one's live copies too.
- A quit on a signal never waits: with copies off, or a recovery folder that cannot be written, it
  loses what no copy keeps, without a word.
- A copy that the marker names is not restored at a start, but a file's open message still names a
  leftover copy and File ▸ Restore from Recovery Copy still reads it, until a start removes it.
- When nothing can be written (the recovery folder and its parent), the quit says so and the next
  start restores the discarded copies, as the quit said.
- Revert on a restored tab whose file cannot be read does nothing; Overwrite and Cancel work.
- A save replaces the file by a new one (a new inode): a program that holds the old file open and
  writes to it after the swap writes into the file set aside, which is removed. A file with several
  names keeps them by a write in place, which a failure can leave partly written. The buffer's
  recovery copy is removed after the save returned (`Ideil/UI/App/Commands.lean`), so a crash during
  the write still leaves the copy.
- Between the swap and the check of what it moved aside, a reader of the path may see the new text
  for an instant before it is put back.
- A file replaced by another with the same modification time, size and inode is not noticed; a tab
  restored from a recovery copy records the modification time only, so for it a file of the same
  time is not noticed either.
- On a volume that cannot swap two names in one step, the replace is a second look and a plain
  rename: a write by another program between the two is lost.
- A crash between the write of the new text and the swap leaves the new text beside the file
  (`.<name>.<clock>-<n>.save`); nothing removes it.
- The ACL and the extended attributes are copied where the system allows; a failure there is not
  reported. The file's flags and its creation date are not kept.
- A file of another user that IDEiL may write becomes the file of IDEiL's user when it is replaced
  (a rename cannot keep another user's ownership).
- A session file is named by Lean's `String.hash` of the root, which IDEiL does not define (the
  copies use FNV-1a for that reason); a toolchain whose `String.hash` differed would not find an
  earlier session.
