/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Legend
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Files, Tabs and Editor Groups" =>
%%%
tag := "files"
file := "Files-Tabs-and-Editor-Groups"
htmlSplit := .never
%%%

IDEiL works on a *folder*, usually the root of a Lake project, and on the files you open from
it. This chapter covers opening folders and files, the Explorer, tabs and the two editor groups,
saving, what happens when a file changes on disk, the recovery of unsaved changes, and the
sessions IDEiL keeps
for each project.

# The Welcome Tab
%%%
tag := "welcome"
%%%

When IDEiL starts without a file, and after {menu}[File ▸ Close Folder], it shows the *Welcome*
tab: the IDEiL logo above the title, the actions {menu}[Open Folder…], {menu}[Open File…] and
{menu}[New File] under *Start*, then your recent folders and recent files. Click a row, or move to
it with {kbd}[Up] and {kbd}[Down] and press {kbd}[Enter]. The {kbd}[×] at the end of a recent row
removes it from the list. {menu}[View ▸ Welcome] brings the tab back at any time; {kbd}[Esc]
closes it when another tab is open.

:::shot "welcome" "The Welcome tab: Open Folder, Open File, New File, recent lists"
The Welcome tab.
:::

# Opening Folders and Files
%%%
tag := "opening"
%%%

: {menu}[File ▸ Open Folder…]

  Choose a folder in the macOS dialog. It becomes the *workspace*: the Explorer shows it,
  {cmd}[Go to File…] and the searches look in it, and Lake runs there. Opening another folder
  replaces the workspace (IDEiL has one per window); the tabs you have open stay open.

: {menu}[File ▸ Open File…]

  Open a single file. With no folder open, the file's Lake project (the nearest folder above it
  with a {file}`lakefile.lean` or `lakefile.toml`) is used for Lean, but the Explorer stays empty.

: {menu}[File ▸ Open Recent…]

  The recent folders first, then the recent files, each with a {kbd}[×] to forget it.

: {menu}[File ▸ Close Folder]

  Leave the workspace: the Explorer empties, the Welcome tab comes back, and the open tabs stay.

A file that does not belong to the current folder opens read-only when you switch folders while
it is open, so that you do not change another project by accident; it becomes writable again
once you open a folder that contains it. Unsaved changes are never taken away: a modified file
stays writable until you save it.

In the terminal editor, and in the app when no dialog can be shown, the two Open commands ask for
a path in a prompt instead: it lists the folder's entries, {kbd}[Tab] or {kbd}[Right] completes a
name, {kbd}[Enter] on a folder goes into it, and the first row, {menu}[Open this folder], opens
the folder you are in.

You can also open a folder or files from the command line or the Finder; see
{ref "mac-open"}[Opening Files from the Finder and the Shell] and
{ref "tui-start"}[Starting the Terminal Editor].

# Workspace Trust
%%%
tag := "workspace-trust"
%%%

Opening a Lean project can run its code (what restricted mode stops, and what it does not:
{ref "guide-hostile-projects"}[Opening Projects You Did Not Write]): Lake runs the project's
{file}`lakefile.lean` before it
checks a
file, the file's own `#eval` and `initialize` run when Lean checks it, git reads the repository's
own settings, and a blueprint site built inside the folder runs its pages' scripts. So, when
workspace trust is on, IDEiL asks before any of that happens.

The first time you open a folder (or a Lean file outside any project) that you have not trusted, a
dialog asks *Trust this folder?*. It names the folders whose code would run: the *Lake project*
(the folder with the {file}`lakefile.lean` or `lakefile.toml`, which can be above the folder you
opened)
and the *Git repository* (the folder with `.git`), or the *Lean file* itself; for a folder it adds
"Trusting a folder also trusts every folder inside it." In the terminal editor the message line
asks the same question.

:::annotated IdeilManual.Figures.Shots.trustPrompt
The trust prompt on opening a Lean file of a folder IDEiL has no trust for.
:::

: {menu}[Trust]

  IDEiL records those folders as trusted and starts Lean, Lake and git at once. A trusted folder
  covers every folder and file below it. When the trust cannot be recorded (the trust file cannot
  be written, or the folder's name holds a line break, a control character or a blank at its end)
  nothing is trusted and the message line says "Could not record the trust: …". With no settings
  folder the folder is trusted until IDEiL quits ({ref "no-settings-folder"}[Without a Settings
  Folder]).

: {menu}[Stay restricted]

  No trust is recorded. You can read, search and edit; Lean, Lake, Git and the folder's
  blueprint site stay off, and a banner under the title bar says so. Its {menu}[Trust…] asks
  again, its {kbd}[×] hides it for this session. IDEiL remembers the choice for exactly those
  folders (not for the folders inside them) and does not show the prompt for them again, also
  after a restart; the banner still shows. {kbd}[Esc] instead closes the prompt for this session
  only, and IDEiL asks again the next time you start it.

:::annotated IdeilManual.Figures.Shots.restrictedBanner
Restricted mode: the banner under the title bar.
:::

{cmd}[Workspace: Manage Trust…] on a restricted folder asks again; for a folder whose
{menu}[Stay restricted] was remembered the dialog says so and adds {menu}[Forget Choice], after
which IDEiL asks about the folder again when it is opened. {menu}[Trust] also forgets the choice. On
a trusted one it opens the
*Workspace Trust* dialog: what is on for the folder, the trusted folders that cover it (a parent
folder's record included; each folder once, also when the folder and the active file are in the
same Lake project), and {menu}[Stop Trusting] and {menu}[Close] (Close is selected).
{menu}[Stop Trusting] removes those records and says "Stopped trusting <name>: restricted mode":
at once, whatever tab is shown, every engine worker and Lean server of the folder stops (those of
hidden tabs too), a running build is cancelled, its site stops, and the banner shows (without the
prompt). If the trust file cannot be written the message line says "Could not remove
the trust: no trust file is set, or it cannot be written".

Trust is checked again whenever an engine starts, restarts (by {cmd}[Lean: Restart Engine] or by
itself) and is given a text to check, by the folder's real path at that moment: a trusted folder
that is replaced by a link to an untrusted one is in restricted mode from then on, and the prompt
names the link's target. {menu}[Blueprint ▸ Build] in restricted mode, on a project whose site is
generated from its build, opens the trust prompt. The banner takes VS Code's banner colours (the
list selection's), readable in every theme. In restricted mode IDEiL serves and shows
no blueprint site built inside the folder: {menu}[Blueprint ▸ Open], Reveal in Blueprint and the
other ways to the site lead to the trust dialog, and the site opens once you trust the folder.
IDEiL's own manual is not the folder's and opens in any mode. Deleting to the Trash, opening a link
in the browser and the terminal panel keep working. In a restricted folder `lean` and `lake` typed
in the terminal panel are IDEiL's own toolchain's; a shell opened in a trusted folder finds them
through elan, as an ordinary terminal does, so they follow the project's {file}`lean-toolchain`. A
shell
keeps the toolchain it started with: open a new one ({menu}[Terminal ▸ New Shell]) after trusting
or after {menu}[Stop Trusting].

Folders you opened before trust existed are not trusted automatically: each asks on its next
open. The trusted folders are listed, one per line, in the `trust` file of the settings folder,
and the folders remembered as restricted in `trust.restricted` beside it.
In the test build {env}`IDEIL_TRUST` names another file or switches trust off
({ref "env-files"}[Files, State and Tools]); {cmd}[Workspace: Manage Trust…] then says "Workspace
trust is off (a test run): everything runs". The app as shipped ignores the variable.

# The Explorer
%%%
tag := "explorer"
%%%

The Explorer, at the top of the side bar, is the folder's file tree: folders first, then files,
both in alphabetical order regardless of case. `.lake`, `.git`, `node_modules` and `.DS_Store`
are never shown. A file that git reports as changed has a coloured letter at the right (see
{ref "git-marks"}[Change Marks]).

With the mouse: a click on a folder opens or closes it, a click on a file opens it, and the wheel
scrolls. With the keyboard, once the tree has the focus (a click on it, or {kbd}[F6]):
{kbd}[Up] and {kbd}[Down] move, {kbd}[Right] opens a folder, {kbd}[Left] closes it or goes to
its parent, {kbd}[Enter] opens the file or toggles the folder, {kbd}[Home], {kbd}[End],
{kbd}[Page Up] and {kbd}[Page Down] move further, and typing a letter jumps to the next entry
that starts with it.

{cmd}[Reveal in Sidebar] selects the active file in the tree, opening the folders above it.
{cmd}[File: Copy Path] puts the active file's full path on the clipboard. The tree is listed
again with {cmd}[Sidebar: Refresh] (the refresh button of the Explorer's title; {kbd}[F5] in the
terminal).

# File Icons
%%%
tag := "file-icons"
%%%

Every file and folder in the {ref "explorer"}[Explorer], on a tab, in the breadcrumbs and in the
panel's file lists has a small icon that says what kind it is: a Lean file, a Markdown file, an
image, a configuration file, a folder of tests or sources, and so on. The icons are drawn by IDEiL
itself when it is built, one for each of 35 kinds, chosen by the file's name (its extension, or a
well-known name such as the Lake file) without regard to case; a name of no known kind keeps the
generic file icon. The quick-open list shows no icons. A light theme gets the light variants.

The drawn icons are bitmaps at 100 and 200 % display scale. At any other scale, when the icons file
is missing, or when you ask for them, IDEiL shows its Codicon glyphs in Seti's colours instead. The
setting is `fileIcons` in `~/.config/ideil/config`:

```
fileIcons = glyph
```

`drawn` (the default) shows the drawn icons and `glyph` the glyphs; any other value is ignored.
Setting the environment variable {env}`IDEIL_FILE_ICONS` to `off` has the same effect for one run,
and to a path uses that icons file.

# Creating, Renaming and Deleting Files
%%%
tag := "explorer-files"
%%%

The tree's context menu and the {menu}[File] menu have {menu}[Explorer: New File…],
{menu}[Explorer: New Folder…], {menu}[Explorer: Rename…] and {menu}[Explorer: Delete…]; the side
bar's title shows buttons for the first two and for {menu}[Refresh] while the pointer is over
it. They act on the selected row (a new file goes into the selected folder, or the folder of the
selected file), or on the active file when the tree has no selection.

New and Rename ask for the name (in the app, in a box in the tree itself), with a sensible default
selected; {kbd}[Enter] or the {menu}[Create] / {menu}[Rename] button accepts, {kbd}[Esc] cancels. A
new file opens in a tab at once. Renaming a file keeps its open
tab, which follows the new name (as do the tabs of every file in a renamed folder). In the
Explorer, {kbd}[F2] renames the selected file.

Delete asks first, in a dialog worded as VS Code's. On macOS a deleted file or folder goes to the
Trash, so it can be put back from there; its tab closes. When the move to the Trash fails, IDEiL
asks, as VS Code does, whether to delete it permanently instead, and nothing is deleted for good
unless you choose {menu}[Delete Permanently]. Where there is no Trash, the dialog asks
"Are you sure you want to permanently delete 'x'?" (with "and its contents" for a folder) and says
"This action is irreversible!". When a permanent delete fails (a file the folder holds cannot be
removed, for instance), IDEiL shows the error with {menu}[Retry], as VS Code does; Retry deletes
again once the cause is fixed. A permanent delete refuses a folder nested more than 100 levels
deep, and the error names the folder. In every one of these dialogs {menu}[Cancel] is the selected
button, so {kbd}[Enter] and {kbd}[Esc] delete nothing. This is a deliberate difference from VS
Code, which selects the delete button.

When a tab with unsaved changes shows the file, or a file inside the folder, the dialog asks VS
Code's question instead: "You are deleting a.lean with unsaved changes. Do you want to continue?"
(for a folder: "You are deleting a folder d with unsaved changes in 2 files. Do you want to
continue?"), with "Your changes will be lost if you don't save them.", {menu}[Move to Trash] (or
{menu}[Delete]) and {menu}[Cancel], Cancel selected. It is the only question.

A symbolic link is never followed by a delete: deleting a folder that holds a link removes the link
and leaves what it names alone, even when that is a folder outside the project. Go to File, Find
in Files, Replace in Files and the Sorries list follow a link only when what it names, with every
link along the way resolved, lies inside the folder: a linked folder inside is searched and a
linked file inside is listed, each real folder once. A link to anything outside the folder, a
dangling link, a link loop and a link to a folder above are skipped, so nothing outside the folder
is listed, searched or changed, and a loop cannot stall the search. They never list, search or
change a file in the repository's `.git`, also when a link leads there; links into `.lake` are
followed. VS Code follows every link (`search.followSymlinks`), outside the folder too.

# Going to a File by Name
%%%
tag := "quick-open"
%%%

{kbd}[Cmd-P] ({cmd}[Go to File…]) lists the folder's files and filters them as you type, the same
way the command palette filters commands (`basicl` finds `Mathlib/Basic/Lemmas.lean`). Files that
the project's {file}`.gitignore` (and `.git/info/exclude`) ignores are left out, as are build output
folders such as `.lake`. {kbd}[Enter] opens the selected file; if it is already open in a tab,
that tab comes to the front. The folder's file list is read when the box opens; an {kbd}[Enter]
typed before it is there opens the best match as soon as it arrives. The query is taken as typed:
Unicode abbreviations such as `\alpha` expand in the editor only.

The prefixes `>`, `@` and `:` turn the same box into the command palette, the file's symbols and
Go to Line; see {ref "palette"}[The Command Palette].

# Tabs
%%%
tag := "tabs"
%%%

Each open file has a tab in the strip above the editor; the active tab is joined to the text. A
dot in place of the close button marks unsaved changes (it turns into the close button under the
pointer). Each tab shows the icon of its file type.

: Switching

  Click a tab, or press {kbd}[Cmd-Option-Right] and {kbd}[Cmd-Option-Left] ({cmd}[Next Tab] and
  {cmd}[Previous Tab]; {kbd}[Ctrl-PgDn] and {kbd}[Ctrl-PgUp] in the terminal); {kbd}[Ctrl-1] to
  {kbd}[Ctrl-9] in the app (the Control key, as in VS Code on macOS: {kbd}[Option-1] types a
  character there) and {kbd}[Alt-1] to {kbd}[Alt-9] in the
  terminal editor select the first nine tabs. When the tabs do not fit, the wheel over the strip
  scrolls it.

: Closing

  {kbd}[Cmd-W] closes the active tab, as does a click on its {kbd}[×] or a middle click on any
  tab. {cmd}[Close Other Tabs] keeps only the active one; the tab's context menu also has
  {menu}[Close to the Right], {menu}[Close Saved] and {menu}[Close All]. A tab with unsaved
  changes asks first: {menu}[Save], {menu}[Discard] or {menu}[Cancel] ({kbd}[Cmd-W] again
  discards).

: Moving

  Drag a tab over the other editor group to move it there.

Besides text files, a tab can hold the Welcome page, an image, a Markdown preview, a diff, the
theme editor, or a web page such as a blueprint or this manual; those tabs are read-only and
{kbd}[Esc] closes most of them.

# Two Editor Groups
%%%
tag := "split-editor"
%%%

{kbd}[Cmd-\\] ({cmd}[View: Split Editor Right]) splits the editor into two groups side by side,
each with its own tabs; the new group on the right starts with an empty tab, which the next file
you open there replaces. The group with the focus is the one commands act on.

: Focusing a group

  Click in it, press {kbd}[Cmd-1] or {kbd}[Cmd-2], or {cmd}[View: Focus Other Editor Group]
  ({kbd}[Ctrl-K O] in the terminal) for the other one. The wheel over the other group scrolls it
  without focusing it, as in VS Code: the focus, the caret and the selection stay where they are.

: Moving a tab

  {cmd}[View: Move Tab to Other Group] (or {menu}[Move to Other Group] in the tab's menu, or a
  drag) moves the active tab across; {cmd}[View: Open to the Side] shows it in the other group.
  A group left without tabs closes.

: Joining

  {kbd}[Cmd-K J] ({cmd}[View: Join Editors]) puts the other group's tabs after the focused
  group's.

A file is open in at most one group: opening a file that the other group has switches to it
there. The border between the groups can be dragged; a double click centres it. The split needs
a window wide enough for two editors, and IDEiL has at most two groups.

# Saving
%%%
tag := "saving"
%%%

{kbd}[Cmd-S] saves the active file, {cmd}[File: Save All] every modified one.
{cmd}[File: New File] opens an empty tab, `untitled-1.lean`, `untitled-2.lean` and so on; the
first save asks where to put it (so does {menu}[Save] in the question of closing it). IDEiL keeps a
file's line endings (LF or CRLF, shown in the
status bar when it is shown) and whether it ends with a newline. Lean files are indented with
spaces, two at a
time.

A save never writes over a file IDEiL has not seen. It writes only where the tab's path holds
nothing, or holds the very file the tab read or last saved (the same modification time, size and
place on the disk):

* When the name of a new file's first save is taken, IDEiL asks, as VS Code and the macOS save
  panel do: "“made.lean” already exists. Do you want to replace it?", with {menu}[Replace] and
  {menu}[Cancel], Cancel selected. Cancel writes nothing and the tab stays untitled; Replace writes
  there, and the tab takes the name. IDEiL has no native save panel: this question is its own, in
  the window and in the terminal alike.
* When another file is at a tab's path (one changed since the tab read it, or one another program
  made where there was none: a tab opened on a path with no file, a file deleted and made again),
  the save asks {menu}[Overwrite], {menu}[Revert] or {menu}[Cancel], Cancel selected.
  {menu}[Overwrite] replaces exactly the file the question was about; a file changed once more
  meanwhile is asked about again. {cmd}[File: Save All] skips such a file and names it.
* A folder, a broken symbolic link or a file IDEiL may not write (read-only) at the path is never
  written: the save says why.

The new text is written beside the file, flushed to the disk, and takes the file's name in one
step, so a failed write leaves the old file whole; the file keeps its permissions, and a symbolic
link keeps pointing at it. On a disk that can swap two names in one step (the Mac's own disks), a
file that another program writes in the moment between IDEiL's look and that step is put back, and
the save asks; on other volumes a second look comes just before the new file takes the name. A
file replaced by another with the same modification time, size and place on the disk is taken for
the same file; a tab restored from a recovery copy compares the modification time only. A file
with more than one name (a hard link), or one in a folder where IDEiL may not create a file, is
written in place instead, after a check that it is still the file the tab read.

# Quitting
%%%
tag := "quitting"
%%%

{kbd}[Cmd-Q] (or the window's close button, or {kbd}[Ctrl-Q] in the terminal) quits at once, as
VS Code does: files with unsaved changes are not saved and you are not asked; their changes are
kept as recovery copies and come back, still unsaved, the next time you open IDEiL
({ref "recovery"}[Recovery of Unsaved Changes]). The same happens when macOS asks IDEiL to quit, at
log-out or at a restart. Closing a single tab with unsaved changes still asks whether to
{menu}[Save] or {menu}[Discard] them.

A quit skips the question only for the tabs whose current text is in a recovery copy that was
written and read back. For any other tab with unsaved changes it asks: "No recovery copy could be
written for a.lean.", the reason, and "Your changes will be lost if you don't save them.", with
{menu}[Save All], {menu}[Discard] and {menu}[Cancel] ({kbd}[Cmd-Q] again discards, {kbd}[Cmd-S]
saves them all). Discard keeps the other tabs' copies. When no copy can be written at all (the
folder cannot be written, the disk is full), the quit asks about every unsaved tab.

The Scratchpad's input line is kept in a recovery copy too. When its copy is not current (copies
are on but cannot be written), the question names it after the tabs ("Unsaved changes in a.lean,
the Scratchpad's input."), and the quit asks also when no tab is unsaved. An empty input, a page's
code in it, and recovery copies switched off by choice are not asked about. {menu}[Save All] saves
the tabs (the input cannot be saved) and stays; {menu}[Discard] quits.

{kbd}[Cmd-Q] while a dialog is open closes the dialog unanswered and quits, as VS Code does with
its own dialogs: at once when the recovery copies are current, else through the quit question.

If a command is still running in the terminal panel, {kbd}[Cmd-Q] asks first, since quitting ends
it. Before quitting, IDEiL saves the window's layout and the project's session.

To be asked about every unsaved file on quit instead, set `askToSaveOnQuit = on` in the
settings file ({ref "settings"}[Settings]): {kbd}[Cmd-Q] then shows a dialog that names the files
and offers {menu}[Save All], {menu}[Discard] (which also drops their recovery copies) and
{menu}[Cancel]. When IDEiL keeps no recovery copies (`IDEIL_RECOVERY=off`), quitting with unsaved
files always asks; the window's close button then closes a dialog that is open (the trust prompt, a
delete question) unanswered and quits, asking first only about unsaved files.

# When a File Changes on Disk
%%%
tag := "changed-on-disk"
%%%

IDEiL notices when another program changes an open file — another editor, `git checkout`, a
command in the terminal panel. It looks at every open tab every two seconds, and at once when the
window comes to the front, when you switch tabs, on {cmd}[Sidebar: Refresh] and before a diff or an
audit.

* A tab without unsaved changes is reloaded: the new text appears, the cursor stays where it can,
  and Lean checks the file again. The undo history of the old text is dropped. A tab that is not
  shown is reloaded too; its mark then says `Δ`, changed since its last check, and Lean checks it
  when you show it. A reloaded file gets the double tick again once you save it from IDEiL (the
  re-check runs after a save, and after an open or a restart of the engine) or its engine starts
  again ({cmd}[Lean: Restart Engine]).
* A tab whose file was deleted keeps its text, now as unsaved changes, and IDEiL says `file
  deleted on disk (Save writes it again)` once.
* A tab with unsaved changes keeps them, and IDEiL says `file changed on disk (Revert File to
  reload)` once. {cmd}[File: Revert File] reloads it, dropping your changes; saving instead asks
  whether to {menu}[Overwrite] the new version, {menu}[Revert] to it, or {menu}[Cancel].
* A file that appears where a tab had none (a tab opened on a path with no file, a file deleted
  and made again) is a change like any other: a tab without unsaved changes shows its text, one
  with unsaved changes is told, and its save asks.
* When the changed file cannot be read (it is no longer UTF-8 text, it is too large, a folder took
  its place), the tab keeps its text, which now counts as unsaved changes, and IDEiL says once
  `the file on disk can no longer be read (not valid UTF-8 text); the tab keeps its text`. The
  tab's text is no longer the file's, so no mark says it was checked as saved; saving asks
  {menu}[Overwrite], {menu}[Revert] or {menu}[Cancel] before it writes over the file.

A file replaced by another with the same modification time, size and place on the disk is not
noticed.

# Recovery of Unsaved Changes
%%%
tag := "recovery"
%%%

IDEiL keeps every unsaved change, as VS Code's hot exit does. About a second after you stop typing
(and at least every three seconds while you keep typing), it writes a recovery copy of each tab
with unsaved changes: a file you changed, a new file you never saved ({cmd}[File: New File]), and
the scratchpad's input line. When IDEiL quits, or crashes, or the machine loses power or restarts,
the next start of IDEiL on that folder brings every one of them back: each tab reopens in its
place with its unsaved text, marked as modified, and the tab shows {kbd}[↺] while the restored
changes are unsaved; the message line, and the tab when you switch to it, say when the copy was
written (`Restored unsaved changes from 14:32`). The text comes back as one change, so
{kbd}[Cmd-Z] shows the file as it is on disk and {kbd}[Cmd-S] saves the restored text.

* If the file changed on disk after the copy was written (another editor, `git checkout`), the tab
  keeps your unsaved text and says the file changed on disk; saving then asks whether to
  {menu}[Overwrite] the newer file, as for any file changed on disk.
* If the file is gone, the tab comes back with its old path and your text; saving writes the file
  again.
* A copy that cannot be read (damaged, or not written by IDEiL) is not opened: the message line
  says so once, and the copy is set aside with `.bad` added to its name (`.2.bad`, `.3.bad` when
  that name is taken: a copy set aside before is never replaced). A copy that cannot be renamed
  stays where it is; it is never deleted.
* If the file on disk can no longer be read as text, the tab comes back with your text and the
  notice "the file on disk can no longer be read as text (a save asks before overwriting it)";
  saving asks {menu}[Overwrite], {menu}[Revert] or {menu}[Cancel]. Opened by hand later, the copy of
  such a file is kept and named, not restored, and {cmd}[File: Restore from Recovery Copy] refuses
  that tab.

When the copies cannot be written (the folder is not writable, the disk is full), the message line
says once "Recovery copies cannot be written (…); a quit asks before discarding unsaved changes".
When one tab cannot have a copy (a name or path that cannot name one, a text over 128 MiB, a file
that could not be read), it says "No recovery copy of a.lean: …; a quit asks before discarding its
changes".

A copy is removed when you save the tab, revert it, undo back to the saved text, or close the tab
without saving. What is kept is what was typed up to the last copy: a crash comes at most about a
second after you stop typing (three while you type without a pause) after the last copy. Each copy
is written to the disk itself before IDEiL counts it as written (a temporary file, flushed with the
drive's own cache, then renamed into place), so a power cut never leaves a half-written copy.

*Where the copies are kept.* In your settings folder, in `~/.config/ideil/recover/`, readable by
you only, never in the folder of the file, so they cannot end up in a repository or a synced
folder; they stay until the tab is saved, reverted or closed. When IDEiL runs without a settings
folder (`IDEIL_HOME=off`, or with no home directory), the copies go to your own temporary folder
instead (`ideil-recover/` in `$TMPDIR`, or in the per-user temporary folder macOS gives you; never
the shared `/tmp`): they survive a crash of IDEiL, but macOS empties that folder at a restart, so
they do not survive a restart or a power cut.

*Opening a copy by hand.* A copy written while another folder was open is restored when that folder
is opened. When that folder no longer exists, the copies of its files come back when IDEiL starts
without a folder (from the Dock or the Finder), with the usual notice. Opening its file from
elsewhere says that a recovery copy is there and where it is kept;
{cmd}[File: Restore from Recovery Copy] then puts its text into the tab, as one unsaved change.

*Switching it off.* `IDEIL_RECOVERY=off` keeps no copies (and restores none); quitting with
unsaved files then asks. A file in a folder you have not trusted is restored like any
other, in restricted mode ({ref "workspace-trust"}[Workspace Trust]): nothing of the folder runs.
The terminal editor also writes the copies when it is stopped by a signal.

# Sessions
%%%
tag := "sessions"
%%%

For each folder, IDEiL remembers the open tabs with their cursor and scroll positions, the active
tab, and the layout (which panes are shown and their sizes). Opening the folder again restores
them. The sizes are kept in points, as the app lays its panes out, so a side bar comes back at
the same width on screen whatever the editor's font size, and two editor groups come back in the
proportion they had, in a window of any width. The terminal editor reads the same file and shows
the panes at the columns those points give at the default font; a session saved by an older
IDEiL still opens. A tab with unsaved changes is reopened from the file on disk and then gets its
unsaved text back from its recovery copy ({ref "recovery"}[Recovery of Unsaved Changes]); diffs,
previews, images, web pages and the theme editor are not part of a session.

If you closed tabs and want the session back, {cmd}[View: Reopen Session Tabs] opens the tabs of
the session that was restored (or the last one saved) again.

# Images
%%%
tag := "images"
%%%

PNG, GIF, BMP and JPEG files open as images in the app (the terminal editor shows a box with the
image's size and format). The row above the picture has buttons to fit the image to the tab, show
it at its actual size, and zoom in and out; the keys {kbd}[+] or {kbd}[=], {kbd}[-], {kbd}[1]
(actual size) and {kbd}[f] (fit), the wheel over the image and {kbd}[Cmd-=] / {kbd}[Cmd--] /
{menu}[View ▸ Reset Zoom] do the same. {cmd}[Image: Fit to Window] and {cmd}[Image: Actual Size] are
in the
{menu}[View] menu. The notification when the tab opens gives the picture's size in pixels and the
file's size, and the status bar, when it is shown, the zoom and the same sizes; {kbd}[Esc] closes
the tab.
