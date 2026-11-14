# WP7-FX-TR2a: unsaved work is never lost without a word

2026-11-13, FX-TR2a. The confirmed findings of the review RV-TR2 about recovery copies, quitting and
deleting (A2, A3, B3, B4; the minor A12, A13, B5). The owner's decisions this builds on: 53 (recovery
like VS Code), 80 (quit without a prompt, as VS Code), 90 (the destructive button is never
pre-selected).

## What VS Code does

Read from the pinned copy (1.145.3, `/tmp/ideil-vscode`, `nativeWorkingCopyBackupTracker` in
`workbench.desktop.main.js` and its `nls.messages.json`; not run): at shutdown with hot exit on, it
backs up every modified working copy. When the backup throws it shows an error dialog, "The
following editors with unsaved changes could not be saved to the backup location." with the names
and "Try saving or reverting the editors with unsaved changes first and then try again.", buttons OK
(stay) and Quit Anyway. When some working copies were simply not backed up, it asks the save
question for those only ("Do you want to save the changes to the following N files?", Save All /
Don't Save / Cancel); Don't Save reverts those and discards their backups, the others' backups stay.
Deleting a file with unsaved changes in the Explorer asks "You are deleting {0} with unsaved changes.
Do you want to continue?" (folder: "... a folder {0} with unsaved changes in N files ..."), detail
"Your changes will be lost if you don't save them.", primary button Move to Trash or Delete; it is
the only question (the usual delete question is skipped).

## Choices

**A quit checks the copies after writing them.** The reducer cannot know whether a copy will be
written: the last copy is written at the quit itself. So the shell does it where the quit command
runs (`Files.quitKeeping`, called from `Cmd.quit`): it writes every copy that is not current, waits
for the chain, and compares each unsaved tab with the outcome of its copy's last write
(`copyOutcomes`: written durably and read back the same, by `Recovery.writeChecked`, which reads the
file back and decodes it). Any unsaved tab whose current text is in no such copy stops the quit and
opens the quit dialog naming those tabs (`State.uncopiedQuit`). The same path serves Cmd-Q, the
menu, the terminal UI's Ctrl-Q, the close button and macOS's quit request, which all end in
`Cmd.quit`. A quit on a signal (SIGTERM, SIGHUP) still never waits.

Alternatives: deciding in the reducer from a per-tab "has a current copy" flag the shell keeps
(rejected: the copy of the last keystrokes is written at the quit, so the flag is always one step
behind and would ask on most quits); asking only when `backupsOn` is off (rejected: a failure of one
buffer, a name or a size, leaves the folder writable).

**`backupsOn` is "copies can be written now".** It starts from a probe of the folder (`Recovery.probe`:
created if missing, a file created and removed in it) and then follows each write: a failed write
turns it off, the next one that succeeds turns it on again. While it is off the quit asks as in the
copies-off mode (every unsaved tab named; Discard removes the copies). Restoring copies no longer
depends on it (`State.recoveryOn`): copies in a folder that cannot be written now are still read.

**Said once while working.** The first failed write says `Recovery copies cannot be written (why); a
quit asks before discarding unsaved changes` (again only after a write succeeded in between); a tab
that can have no copy (a name or path that cannot name one, a text over 128 MiB, a file that could not
be read) is named once with why.

**Restore of a file that no longer reads as text.** The fresh tab knows the file exists and has no
modification time of it, so `Document.save` always reports it changed on disk and the save asks
Overwrite / Revert / Cancel; its notice says the file can no longer be read as text. A tab that
already failed to load the file (a start on that file) is never given the copy: its text would sit
in a tab that cannot be saved. The copy is kept (the shell does not own it, so nothing removes it)
and the start's message names it; File ▸ Restore from Recovery Copy refuses such a tab.

**Deleting with unsaved changes.** VS Code's question and detail, word for word, with Move to Trash
or Delete and Cancel selected; it replaces the usual question as in VS Code. Confirming closes the
tabs and removes their copies, as the question says.

**Fuzz targets that reach their oracle.** Structured generators (`copyGen`: a copy with random fields
encoded; `sessionGen`: a session file with random keys and tabs), each mixed with byte mutations of
the encoding (`Gen.mutate`) and the old token stream. Every target may count the inputs that reach
its oracle (`Target.reaches`); these two fail a run below 35 %. At seed 7, 2,000 inputs: 998 (49 %)
and 1052 (52 %), against 0 before. The self-test plants a writer bug in each round trip and requires
the target's own generator to find it.

**`Backup`'s contract (B5).** `valid` stays as it is (the proved theorem `decode_valid` rests on it);
a new `Backup.fits` (every number at most `maxDigits` digits) completes the statement:
`decode (encode b) = ok b` for `b` valid and fitting, and a copy with a longer number is refused. The
fuzz oracle checks both halves; the shell's read-back makes sure a refused copy is never counted.

**Start (A12).** A copy's header is read first (`Backup.headerRoot`); only a copy of the opened root is
read in full. 200 copies of 1 MiB of another workspace: start to first frame 839-908 ms before,
298-401 ms after (interleaved runs under the timing lock, load 23-25). Alternative: read in a task
after the first frame (rejected for now: the copies of the opened root are needed before it, and the
others need only their headers).

**The crash handler (A13).** It writes `<copy>.crash.tmp` (0600, not through a link), flushes it
(`F_FULLFSYNC`, else `fsync`) and renames it over the copy, so a crash during that write leaves the
old copy whole. A distinct temporary name, so it never meets the chain's own `<copy>.tmp`.

## Defaults taken, pending the owner's review

1. The dialog for tabs without a copy is the quit dialog's form, Save All / Discard / Cancel with Save
   All selected (VS Code's save question for the buffers not backed up), body `No recovery copy could
   be written for a.lean.`, the first tab's reason, and `Your changes will be lost if you don't save
   them.` VS Code's other form (an error dialog, OK / Quit Anyway, when the backup throws) is not
   built: one form serves both cases.
2. Its Discard quits keeping the other tabs' copies and removes the older copies of the tabs named
   (VS Code discards their backups).
3. The close button and macOS's quit request ask too when a tab has no copy, so a log-out can be held
   up by IDEiL in that case (TR15's default 1 said a system quit never waits; losing the text without
   a word is the worse outcome).
4. The scratchpad's input line is not among the tabs a quit asks about (it was never part of a quit
   question; its copy is still written).
5. While copies cannot be written (`backupsOn` off) the quit asks about every unsaved tab, and its
   Discard removes every copy, as the copies-off mode always did.
6. The messages' words: `Recovery copies cannot be written (why); a quit asks before discarding unsaved
   changes`, `No recovery copy of a.lean: why; a quit asks before discarding its changes`, the restore
   notice `the file on disk can no longer be read as text (a save asks before overwriting it)`, the
   start's `the recovery copy of a.lean is kept, not restored: the file cannot be read as text now (it
   comes back when the file reads again or is gone)`.
7. A copy of another workspace whose header reads but whose text is damaged is no longer set aside as
   `.bad` at every start; it is set aside when its own workspace opens.
8. The fuzz targets' floor: 35 % of the inputs must reach the oracle.

## Not done, noted

- Revert on a restored tab whose file cannot be read does nothing (the file still cannot be loaded);
  Overwrite and Cancel work.
- The crash handler's text for a tab over 10,000 lines is serialized by a task and may be older than
  the chain's last durable copy for a few hundred milliseconds after an edit; a fatal signal in that
  window replaces the newer copy with the older text (as before this package; now whole, never cut).
- VS Code's behaviour was read from its code, not observed running with a folder that cannot be
  written.
