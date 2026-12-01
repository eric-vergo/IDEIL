# Workspace and files

The *workspace* is the folder IDEiL has open: its root decides the file tree, the scope of quick open
and Find in Files, the session, the recent-projects list and which tabs are writable. This note covers
the file tree and quick open (`Ideil/UI/FileTree.lean`, `Ideil/UI/RunTree.lean`,
`Ideil/Project/Tree.lean`, `Ideil/Project/Ignore.lean`), the Welcome tab and the workspace switch
(`Ideil/UI/Welcome.lean`, `Ideil/UI/PxWelcome.lean`, `Ideil/UI/RunWorkspace.lean`,
`Ideil/UI/Launch.lean`), the Markdown preview (`Ideil/UI/Markdown.lean`, `Ideil/UI/RunMarkdown.lean`),
the Explorer's delete (`Ideil/UI/RunTreeOps.lean`, `Tree.trashWith`), symbolic links in recursive
operations and scans (`Tree.walkWith`, `Rt.IO.removeAll` in `c/ideil_rmtree.c`,
`Search.replaceOnDisk`), and how names IDEiL did not write are shown (`Ideil/Core/Invisible.lean`,
`Ideil/Term/Screen.lean`). VS Code is the reference for behaviour; where IDEiL differs, the reason is
given.

## The problem

1. A tree of the workspace that lists lazily, works the same with keys and mouse in both front ends,
   and never reads outside the workspace on its own.
2. Quick open over every file of the workspace, honouring the project's ignore files, bounded in
   files and depth, and responsive on large projects.
3. A start without a file, and a switch to another folder at run time, that keep every open tab's
   state and make plain which tabs are outside the workspace.
4. A Markdown preview without HTML execution: IDEiL renders Markdown itself.
5. Delete that is recoverable when the system has a Trash, and never deletes for good without saying
   so.
6. Recursive operations that a symbolic link cannot send outside their root: a delete must never
   touch what a link names; a scan must end on a link cycle and must not list, search or rewrite
   files outside the workspace as if they were inside.
7. File names and other texts from a folder that cannot impersonate other text: no invisible or
   direction-changing character, and no control character, reaches the screen as itself (the one exception:
   a C1 control in the GUI's editor cells, below).

## The design

### The file tree

`FileTree` is pure: the shell lists directories (`Tree.listEntries`, the job `AppJob.listDir`) and the
answers come back as `AppMsg.dirLoaded`, which `FileTree.setChildren` applies. Listing is lazy and has
one rule: after every event `treeKick` asks for the root's listing when a visible sidebar's root is
neither listed nor pending, so the initial sidebar, Ctrl-B and a resize past the sidebar's width all
list through it. The first listing also reveals the active file. Each expanded folder is one listing
of one level, per user action.

Rows are a pre-order flatten of the expanded nodes with the root folder as row 0 (bold), so Left on a
top-level entry has a parent. Directories sort first, then files, case-insensitively; `.lake`, `.git`,
`node_modules` and `.DS_Store` are never shown, nor are recovery copies and build outputs
(`hiddenSuffixes`). A link to a folder shows as a folder that can be expanded, as in VS Code. The
selection is drawn while the sidebar has the focus; the active file is always bold; a modified file
has ` ●`. Keys follow VS Code: Right on an expanded folder moves to its first child, on a file opens it
like Enter; opening a file moves the focus to the editor; a letter jumps to the next row whose name
starts with it. A left press on a row selects it, focuses the sidebar and acts like Enter; the wheel
scrolls without moving the selection. The width is `LayoutPrefs.sidebarWidth`, one source for the
layout, the border drag and Ctrl-Shift-Left/Right. The tree and quick open use absolute normalised
paths (`Path.absOf`, no link resolution); tabs may hold relative paths, so opens compare `absOf cwd` of
both.

There is no file watching: Refresh (and F5 in quick open) lists again, and open tabs are compared with
their files on disk by `stat` (`checkDisk`).

### Quick open and the workspace scan

The workspace scan (`Tree.walkCapped`, run as `AppJob.scanWorkspace` on a dedicated task) is the one
tree walk (`walkWith`, `workspace-trust.md`) with links followed inside the workspace, hidden files
left out, at most 20 000 files and 12 levels, and quick open's ignore rules (`quickOpenRules`):
`Ignore.defaults`, then the root's `.gitignore` and `.git/info/exclude`, as VS Code's
`search.useIgnoreFiles` does. Each ignore file is read as a control file (`Rt.IO.readControl`: a
regular file, never through a link, at most 1 MiB), so a `.gitignore` that links out of the folder
reads nothing outside it. `IDEIL_QUICKOPEN_IGNORED=show` lists everything. The glob matcher is linear
in the name for a fixed pattern (`workspace-trust.md`, "Alternatives considered").

Quick open's labels are paths relative to the root, matched fuzzily on the whole path; the open tabs
come first (detail `open`), then the scan, then `(workspace scan truncated at 20000 files)` when the
scan hit its cap. With an empty query the list is the recent files. The scan starts on the first
Ctrl-P; F5 rescans. Find and Replace in Files, the sorry scan, `filesMentioning`
and `findDecl` walk with the same limits, each in a walk of its own, without the ignore files' rules.

**Links in the scan.** A link is followed when its target, with every link along it resolved
(`realpath(3)` at the time of the walk), is the workspace's real path or lies below it
(`Tree.insideReal`) and not in a repository's `.git` there (`underGit`). A link out, a dangling link
and a link cycle are skipped. The walk goes through the real directories first, depth-first in listing
order, with no `realpath` call (a real directory's real path is its parent's plus its name); the links
to directories it meets are queued and followed after, in the order found, and a folder reached
through one may queue more. A set of the real paths walked makes each real directory walked once: a
link to an ancestor (the workspace itself included), a cycle and two links to one folder all end, and
a folder walked for real is not listed again under a link's path. A link to a file inside is listed
under its own path, even when the file is listed under its real path too (as VS Code lists both). A
link into a folder the scan skips by name (`.lake`, `node_modules`) is followed when it is inside the
workspace: the skip applies to the path as reached.

**Replace in Files** (`Search.replaceOnDisk`) takes the workspace root and checks each file's real
path against the root's real path before it loads the file and again immediately before it writes; a
link swapped in between the search and the write is refused, and a real path in a `.git` is never
read or written.

### Recent lists

The recent files (`recent`) and recent projects (`projects`) are lists of at most 20 paths in the
settings folder (`IDEIL_RECENT` names another file for the recent files, with `projects` beside it;
`off` disables both). Paths in temporary folders are left out (`isTempPath`: the system's temporary
folders and `$TMPDIR`), and so are files and folders that do not exist.

### The Welcome tab and the workspace switch

**The Welcome tab** (`DocKind.welcome`, labelled `Welcome`) is what IDEiL shows when it starts with no
file, after File: Close Folder and on View: Welcome. Its buffer holds one line per selectable row
(`Welcome.items`): the actions Open Folder…, Open File…, New File, then the recent projects and the
recent files. So Up/Down, PgUp/PgDn and `Ln N` move the selection for free (the cursor line is the
selected row), Enter activates it, Esc closes the tab when another exists, and every recent row ends
in a ` ×` that forgets the entry. The cell drawing is `Welcome.draw`, the pixel page
`Ideil/UI/PxWelcome.lean`. The active Welcome tab gives its place to the document opened from it.

**Launch arguments** (`Launch.splitArgs`): the first existing directory is the root, the rest are
files. A folder argument roots at that folder's project (`Tree.rootOfDir`: its Lake workspace root,
else the folder). No argument: the Welcome tab, with the working directory as root unless it is `/`.

**Opening a folder** (`openFolderPick`, `openFilePick`): the shell's native dialog (`AppJob.pickPath`,
an `NSOpenPanel` in `c/ideil_gui_open.m`); a shell without dialogs (the terminal) answers
`.unsupported` and the path prompt takes over: a quick-pick input whose rows are `[Open this folder]`,
`..` and the directory's entries; a press or Enter on a directory descends, on `[Open this folder]` or a
file accepts; Tab and Right complete. A folder picked is used as chosen.

**The switch** (`State.setWorkspace root`) is the one function every path that opens a folder goes
through (the dialog's answer, the prompt, a Welcome or Open Recent project row, the tree's Open as
Workspace):

- the tree is re-rooted and the quick-open scan reset (it rescans on demand), the side bar shown;
- clean text tabs outside the new root become read-only (`EditorDoc.roByWorkspace`; `.lake` counts as
  outside); modified ones stay writable until saved (`markSaved` applies the rule again); a tab marked
  so becomes writable again when a later root contains it; read-only definition targets never change;
- git state is reset; the root goes first in the recent projects and is recorded
  (`AppJob.recordProject`);
- the old root's session is saved and the new root's loaded (`recovery-and-hot-exit.md`);
- `Cmd.docSwitched` runs the engine bridge's start path, and the trust check of the new root runs
  (`workspace-trust.md`);
- the message says `Workspace: <name>` with how many tabs became read-only or stay editable until saved.

`closeWorkspace` leaves no root, keeps the tabs' state and brings the Welcome tab back.

### The Markdown preview

`Markdown.parse` turns a Markdown file into blocks: ATX and setext headings, paragraphs, fenced and
indented code, bullet and ordered lists with nesting, task boxes, block quotes, rules, GFM tables with
alignment, a paragraph that is a lone image, HTML comments skipped. Inline Markdown is the
highlighter's tokenizer (`MarkdownLex.inlines`), which also drops backslash escapes. `render` lays the
blocks out as the infoview's collapsible lines (`Infoview.layoutLines`): headings fold, lists and
quotes have their markers, fenced `lean` code is highlighted by IDEiL's own lexer, tables are aligned
with borders, links carry a `link` span, images show as `[image: alt]`, HTML tags are stripped and
entities decoded. Nothing in the file is executed. With the math preview on, formulas are laid out by
IDEiL's math renderer.

Markdown: Open Preview (Cmd-Shift-V in the window; in the terminal UI from the palette or the
menus) and Open Preview to the Side (Ctrl-K V) open a read-only tab (`DocKind.markdown src`, name
`Preview: <file>`, no engine, no git marks); "to the side" uses the other editor group, or this group
when the window is too narrow to split. The preview re-renders `debounceMs` after an edit of its
source, at once when opened, and when the text area's width changes; its rows are the tab's buffer, so the ordinary
movement keys and the wheel work. Row 0 is a toolbar (`[Edit source]`, `[Open to the side]`). Closing
the source keeps the preview with its last text. A preview is never saved in a session.

**Links in the preview** act on a press or Enter (`followLink`): `http(s)` and `mailto:` go to the
system opener; `#anchor` scrolls to the heading with that slug; anything else opens a file in the
editor, relative to the source's folder (an absolute path is kept, `%HH` decoded, the fragment
dropped), through the ordinary open path (`Rt.IO.readUser`; a Lean file is a trust subject like any
other).

### Delete to the Trash

The Explorer's Delete asks first (`treeDeleteDialog`), with VS Code's words, and every delete dialog
starts on Cancel, so Enter and Esc delete nothing (VS Code selects the delete button; IDEiL never
pre-selects a destructive button):

- with a Trash (`trashOn`: macOS's `/usr/bin/trash`, or `IDEIL_TRASH=<dir>` for the tests): "Are you
  sure you want to delete 'x' [and its contents]?" / "You can restore this file (folder) from the
  Trash." with **Move to Trash**. The move (`Tree.trashWith`) never deletes anything for good: without
  a Trash, or when the move fails, it throws and the item stays. A failure opens
  `treeTrashFailedDialog`: "Failed to delete using the Trash. Do you want to permanently delete
  instead?" / "This action is irreversible!" with **Delete Permanently**; only that yes deletes;
- without a Trash (`IDEIL_TRASH=off`, as the test harnesses set, or no `/usr/bin/trash`): "Are you sure
  you want to permanently delete 'x' [and its contents]?" / "This action is irreversible!" with
  **Delete**. The detail is the same for a file as for a folder, because IDEiL has no Undo of a delete;
- when a tab the delete would close holds unsaved changes (`dirtyUnder`), VS Code's question about
  them takes the place of both ("You are deleting x with unsaved changes. Do you want to continue?",
  the folder form with the count, "Your changes will be lost if you don't save them."); confirming
  closes those tabs and removes their recovery copies;
- a failed permanent delete opens `treeDeleteFailedDialog`: "Could not delete 'x': <error>" with
  **Retry**, which runs the permanent delete again.

The dialog's action and the job say which delete the user confirmed (`DialogAction.deletePath p
toTrash`). The "and its contents" form follows the row's folder flag, so a link to a folder gets it.
A Trash folder given by `IDEIL_TRASH` never has an item replaced: the move takes the first free name
(`trashName`: `a.lean`, `a 2.lean`, …), as macOS's Trash keeps two items of one name.

### Symbolic links in recursive operations

"Follows" means a link to a directory is listed or descended into as a directory. The rule for each
operation:

| Operation | Links |
|---|---|
| Permanent delete (`Rt.IO.removeAll`, `c/ideil_rmtree.c`): the Explorer without a Trash, the Library's Remove, IDEiL's own work and export folders | never followed: every step below the root is taken relative to the open descriptor of the folder it is in (`open` with `O_NOFOLLOW`, `fstatat` without following, `openat`, `fdopendir`, `unlinkat`); a link anywhere, the root included, is unlinked and nothing behind it is touched; a folder swapped for a link during the removal is not followed; folders nested deeper than 100 levels are refused, and the error names the root |
| One entry (`Rt.IO.remove`) | a link is unlinked, never what it names |
| Explorer listing (`listEntries`) | one level per expanded folder; a link to a folder is a folder |
| Workspace scan, Find and Replace in Files | inside the workspace only, each real folder once (above) |
| Blueprint pages, the reference index (`walkWith`, links `files`) | a linked file inside is listed, a linked folder is never entered |
| Project Stats inputs (`walkWith`, links `none`) | no link followed, as the page itself reads none |
| Rename and move (`rename(2)`) | the link itself |
| Delete to the Trash | the link itself is moved |
| Private writes (`Rt.IO.writePrivate`) | never through a link (`O_NOFOLLOW`) |
| Settings writes (`ConfigDir.writeText`) | a fresh temporary file beside the target (mode 0600, never through a link), flushed and renamed over it; an existing link at the path is resolved first, so the file it names is rewritten |
| Upward searches (`Workspace.find?`, `engineWorkspace?`, `Trust.canonical`) | followed: a real path is wanted, bounded by the path |
| The site server (`Serve.locate`) | resolved; a real path outside the root is refused (`site-server.md`) |

### Shown names

One set of characters is marked, for names and for editor text alike (`Ideil.Core.Invisible.kind?`,
`isFlagged`): Unicode's `Bidi_Control` characters, U+200B to U+200D, U+2060 to U+2064, U+FEFF, the
soft hyphen, the combining grapheme joiner, the Hangul fillers, the Khmer inherent vowels, the
Mongolian vowel separator and free variation selectors, the line and paragraph separators, U+206A to
U+206F, the variation selectors (U+FE00 to U+FE0F, U+E0100 to U+E01EF) and the tag characters. Each
takes one cell and shows as a marker (`markerOf`). `Screen.safeChar` is what every cell shows (except
the GUI's editor cells, `Screen.guiCellChar`, where a C1 control other than U+0085 is drawn as the font draws
it, as VS Code's editor does): a C0
control or DEL as its control picture (`␇`, `␛`, `␡`; a tab as a blank), a C1 control as U+FFFD, a
marked character as its marker, anything else as itself. For text drawn outside the cells,
`Screen.safeText` (`safeTextChar`) also shows a space other than U+0020 as `␣`, where a hair or thin
space would be a point wide and one name would read as another. It is applied where the GUI draws a
text that is not a cell, rather than in each painter: the draw op of every `ChromeOp.text`
(`IdeilGui/Render.lean`: tab titles, the Explorer, Problems, breadcrumbs, the title and status bars,
lists, dialogs, the web toolbar), the native window title (`IdeilGui/Loop.lean`) and a detached web
window's title (`IdeilGui/WebSync.lean`). The layout measures each character as `safeChar` shows it
(`UiMetrics.advance`, `UiMetrics.width`), so ellipsis and widths follow the markers. A web tab's
path is shown decoded only when the decoded text holds none of these characters (`site-server.md`).
The same set serves `WebPolicy.unsafeChar` and the theme file's hostile-character check (`ThemeFile.hostileChar`).

## Alternatives considered

- **A copy of the sidebar width in the tree.** One source in the layout preferences instead.
- **An inbox of events for the shell's jobs.** Each job is a task that produces exactly one event, fed
  back after the input events; an unreadable directory lists as empty, so a listing always answers.
- **A `.lean`-only file dialog.** It would hide the Markdown, TOML and image files IDEiL opens.
- **Applying the safe-text function at each painter's call site** (well over a hundred text ops).
  Every new painter would have to remember it, and measurement and drawing could disagree; the draw op
  is the one place every chrome text passes.
- **Links in the scan, in listing order** (as ripgrep follows them). A folder reachable both directly
  and through a link would be listed under whichever came first, often the link; the real path is the
  better name, and the two-pass order costs nothing. **Loop detection by ancestors only**: two links
  to one folder would list it twice, and Replace in Files would rewrite one file through two names.
  **(device, inode) pairs** instead of real paths: equivalent for loops, but the real path is needed
  anyway for the inside check, and `Rt.IO.Stat` has no inode field.
- **Following links the way VS Code's search does by default** (ripgrep with `search.followSymlinks`,
  which follows every link with loop detection). IDEiL follows only links that stay inside the
  workspace, so nothing outside is listed, searched or rewritten as if it were inside.
- **A delete by `lstat` and paths from the top.** Between the `lstat` of a folder and its listing,
  another process could replace it with a link; the descriptor-based removal has no such window.
  Resolving each entry's real path and comparing it with the root costs a `realpath` per entry and
  still misreads a root reached through a link.
- **`NSWorkspace recycleURLs:`** for the Trash. The terminal `ideil` links no Objective-C, and
  `/usr/bin/trash` is the same service.
- **Scroll sync between a Markdown source and its preview.** Not built.

## What is tested and what is proved

Tested:

- the tree and quick open: `tests/scenarios/37_sidebar_tree.txt`, `38_sidebar_80x24_hidden.txt`,
  `39_quick_open.txt`, `LeanTests/QuickOpenChromeRegressions.lean`, `LeanTests/TreeWalks.lean` (the
  one walk's rules), `LeanTests/HostileFolder.lean`;
- the Welcome tab and the switch: `LeanTests/WelcomeTab.lean`, `LeanTests/FolderArg.lean`,
  `LeanTests/SessionFolderRegressions.lean`, `tests/scenarios/80_welcome_tui.txt`,
  `tests/gui/welcome_mouse.txt` (run by `scripts/gui-smoke.sh`), `LeanTests/MacMenuBar.lean` (the File
  menu);
- the Markdown preview: `LeanTests/MarkdownPreview.lean` with the fixtures in `tests/fixtures/md/`,
  `tests/scenarios/83_markdown_preview.txt`, `tests/gui/markdown_mouse.txt`;
- delete and links: `LeanTests/SymlinkOperations.lean` (a folder holding links to folders outside and
  above it, files, dangling links, cycles: nothing behind a link is touched),
  `LeanTests/SymlinkScanDeleteDialogs.lean` (the scan's link rules, shown names, the delete dialogs),
  `tests/scenarios/delete_link.txt`, `tests/scenarios/delete_link_trash_failed.txt`;
- shown names: `LeanTests/InvisibleChars.lean`, `LeanTests/VisibleDefects.lean`,
  `LeanTests/TrustFixes.lean`, `tests/scenarios/113_bidi_markers.txt`, `tests/gui/app-flows.sh` flow `bidi`;
  the fuzz oracle for web paths in `LeanTests/Fuzz/Net.lean`.

Proved: `proofs/IdeilProofs/Project/Tree.lean`: `walkEntry_descend` (a walk descends as into a real
directory only into what `lstat` reports as one), `walkEntry_follow` (it follows a link into a
directory only when the link's real path lies inside the workspace's), `walkEntry_list`,
`insideReal_iff`; these are about one entry's decision, not about the whole walk (`walkWith` is
`partial`), so that each real directory is walked once is tested, not proved.
`proofs/IdeilProofs/Project/Ignore.lean`: `globName_eq_ref`, `globStart_length`, `globStep_length`.
`proofs/IdeilProofs/Core/Invisible.lean`: `isFlagged_iff`, `markerOf_not_flagged`,
`controlShown_safe`; `proofs/IdeilProofs/Term/Screen.lean`: `safeChar_safe` (no character `safeChar`
returns is a control or direction-changing), `safeChar_blank`. That every cell and every chrome text
goes through these functions is not proved. The permanent delete is C, so its rule is tested, not
proved.

## Known limits

- No file watching: the tree and the scan see changes on Refresh or F5.
- The scan's link check is made by path when the walk meets the link; what lies below a followed link
  is listed through the link's path later, and a link retargeted between the check and that walk is
  not checked again.
- Replace in Files checks the real path immediately before the write, by path; a link swapped between
  that check and `open(2)` is not caught.
- A file reached both through a link and by its real path is found twice by Find in Files (as in VS
  Code); Replace in Files rewrites it once, because the second hit's line has changed and is skipped.
- A Markdown preview link that names a local file is not confined to the workspace: it opens that
  file in the editor, on the user's press, as File ▸ Open would.
- The preview draws no inline images (a row says `[image: alt]`), colours only `lean` fences, renders
  no HTML beyond `<br>` and `<img alt>`, and does not nest block quotes.
- With no root the side bar is empty; the Welcome tab, the menu and the palette are the controls.
- Retry after a failed permanent delete runs it again as it was; a path that is gone by then fails
  again with its error.
- On a system without `/usr/bin/trash` Delete is permanent, with the words that say so.
