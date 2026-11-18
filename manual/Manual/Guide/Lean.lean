/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Legend
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Working with Lean" =>
%%%
tag := "lean"
htmlSplit := .never
%%%

Open a `.lean` file and IDEiL starts checking it: Lean elaborates the file from the top, the
errors and warnings appear as it goes, and from then on every edit is checked again a moment
after you stop typing (200 ms). This chapter covers what IDEiL shows you while Lean works, the
tools that use Lean's answers (hovers, go to definition, completion, rename, code actions, the
outline), building the project with Lake, and the project-wide tools: the sorry tracker, the
scratchpad and the Comparator audit. The goal view has a chapter of its own,
{ref "infoview"}[The Infoview].

# Elaboration and the Engine
%%%
tag := "engine-status"
%%%

The status bar shows the file's engine and its state, for example `supervised idle`. The bar is
hidden until you show it ({menu}[View ▸ Status Bar]); while it is hidden, the file's tab shows the
state as a mark after its name, and resting the pointer on the tab shows the engine, kernel and
check items in words ({ref "status-bar"}[The Status Bar]):

: `idle`

  The engine states that it has finished checking the version of the file it holds.

: `⟳`

  Lean is working; on a long file the status shows how far it got, and the errors found so far
  appear while the rest is still being checked.

: `✗`

  The engine failed (it could not start, or its process ended); the notification says why.

: `○`

  The engine does not answer. The status says why: "worker not responding: it has used no CPU
  since it started, as when a macOS permission prompt is waiting for an answer", or "worker not
  responding yet: it is still starting (the machine is busy)".

The item always describes the tab in front: after a switch it shows that tab's state from the first
frame (`⟳` while a file's worker starts, `engine: -` for a tab without an engine), never the
state of the tab you left.

While Lake works out how to check a file (`lake setup-file`, the first time a project's file is
opened), the status shows `(waiting for Lake's lookup)`; after 10 s the message line says "Engine:
still starting: Lake's lookup of this file (lake setup-file) has taken more than 10 s". A lookup
that runs past its 30 s limit says so ("Lake's lookup of this file (lake setup-file) took longer
than its 30 s limit") and names {cmd}[Lean: Restart Engine], which creates the engine again with a
new lookup.

The goals show while the file is still being checked, as soon as Lean has checked past the
cursor's line. While Lean has not reached the line you are looking at, the infoview says
`Waiting for Lean…` instead of showing goals of an older text, and the goals follow when the check
passes the line; they are asked for once more when the check ends. Right after an edit, before
Lean has the new text, the last goals stay with `(updating…)` in the title.

{kbd}[Cmd-R] ({cmd}[Lean: Restart Engine], also a click on the engine's status item, or the
infoview's {menu}[Restart File] button) starts the engine again and checks the file from
scratch. You need this after you rebuilt a dependency outside IDEiL, so that Lean imports the new
version; after a build that IDEiL ran itself it restarts on its own when the file needed it (its
imports had failed: an error on its first line, or the project's import warning), also for a file
whose tab is not shown: that one restarts when its tab is shown again.

When you change a file's `import` lines, Lean has to load the imports again, which takes a
moment (and, for Mathlib, a few seconds).

## A Worker per Open File
%%%
tag := "engine-workers"
%%%

Each open Lean file has its own engine process (a *worker*), as with Lean's server in VS Code. It
is started the first time the tab is shown and kept until you close the tab. Coming back to a
file — another tab, the other editor group, {menu}[Go ▸ Back] after Go to Definition into another
file of the project — shows it as it was, checked, without checking it again, the kernel marks of
its declarations included. A worker whose file
is not shown runs at a lower priority, so it never slows down the one you are working in.

There is no limit on the number of workers or on their memory together: each worker keeps its
file's imports in memory (several gigabytes for a
file that imports Mathlib), so memory grows with the open tabs, and closing a tab frees its
worker's. With more than one worker the engine's status item shows how many there are and their
memory together, for example `supervised idle (pid 4711, 3 workers) rss=9312M`. Resting the
pointer on it shows `3 engine workers, 9312 MB resident in total` and then each worker's file and
size (a project's own Lean server as `Lean server: <folder>`); with two or more workers it adds
that the
pages the workers share, the imported `.olean` files, count in each worker's size, so the total is
more than the memory they use together. {cmd}[Lean: Show Engine Workers] shows the same list on the
message line (in both the window and the terminal).

A file deleted, moved or renamed outside IDEiL keeps its worker while its tab is open. A tab that
is not shown and whose file is reloaded from the disk sends the new text to its worker at once, so
it is checked when you come back to it. When a project's toolchain changes, the old workers of its
tabs stop the next time each tab is shown, and a worker of the new version starts.

When a worker stops (it crashed, or it was killed from outside), a new one takes its place for
that file at once, with your unsaved changes. Until it has checked the file again, the errors and
warnings shown are the ones from before, the status item says `stale` (`supervised ⟳ stale`) and
the message line says that the worker was restarted.

# Diagnostics
%%%
tag := "diagnostics"
%%%

Errors, warnings and information messages are shown in four places:

* underlined in the text (a wavy line in the message's colour);
* as an icon in the gutter, left of the line; a click on it shows the message and, when Lean
  offers fixes for the line, the list of fixes;
* by the *error lens*: the first line of the message at the end of the line it belongs to, dimmed;
  {cmd}[View: Toggle Error Lens] ({menu}[View ▸ Error Lens]) turns it off and on;
* in the panel's *Problems* tab ({kbd}[Cmd-Shift-M]), with every message of every open file and
  the errors of the last build for files that are not open. {kbd}[Enter] or a click jumps to
  one.

{kbd}[F8] (in the terminal also {kbd}[Ctrl-E]) moves the cursor to the next problem after it,
{kbd}[Shift-F8] to the
previous one; both wrap around the file. The infoview's *Messages* section shows the full text of
the messages at the cursor; see {ref "infoview"}[The Infoview].

The status bar counts the errors and warnings of the open files (`⊗ 1 ⚠ 2`). With the bar hidden,
each file's tab shows its own count, and {menu}[View ▸ Problems] lists them all.

# Hovers
%%%
tag := "hovers"
%%%

Rest the mouse on a name and its hover appears: the signature (with Lean's colours), a rule, and
the docstring rendered as Markdown, with a {menu}[Go to Definition] link at the bottom.
{kbd}[Cmd-K Cmd-I] (in the terminal also {kbd}[F4]) shows the hover of the name at the cursor. A
long hover
scrolls with the wheel; any key, edit or click closes it.

:::annotated IdeilManual.Figures.Shots.hover
The hover of a definition: its signature, its docstring, and a link to its definition.
:::

# Navigating Code
%%%
tag := "navigation"
%%%

: Go to Definition

  {kbd}[F12] (or {kbd}[Cmd-\]], or a {kbd}[Cmd] click on the name) opens the place where the name
  under the cursor is defined: in the same file, in another file of the project, or in a library
  — Mathlib, Batteries, Lean's own sources. Library files open read-only. A file of Lean's own
  sources (the `src/` folder of an installed toolchain, found by its real path) asks no
  workspace-trust question, and {cmd}[Go Back] returns from it at once.

: Back and Forward

  Every jump — Go to Definition, Go to Line, a jump from the Problems or References tab, the
  outline — remembers where you were. {cmd}[Go Back] returns there and {cmd}[Go Forward] goes
  forward again. In the app use {kbd}[Ctrl--] and {kbd}[Ctrl-Shift--] (as in VS Code on macOS)
  or the arrows in the title row; in the terminal {kbd}[Alt-Left] and
  {kbd}[Alt-Right], or {kbd}[Ctrl-O].

: Find All References

  {kbd}[Shift-F12] lists every use of the name at the cursor in the panel's *References* tab,
  grouped by file; a click jumps to one. The open file's uses come first, then the uses in every
  other built module of the project and its packages, as Lean's server finds them in the build's
  `.ilean` files. A file changed since the last build is marked *edited since its build* (its
  lines may have moved), and the message says how many of the project's modules are not built:
  their uses are not known until you build. Asked while the file is still being checked, the
  request waits — *Finding references when the file is checked…* — and then lists them all.

# Rename
%%%
tag := "rename"
%%%

{kbd}[F2] ({cmd}[Rename Symbol]) asks for a new name for the name at the cursor, starting with the
current one, and renames it with Lean's own rename: the declaration and every reference Lean
knows of, as one undo step.

# Completion
%%%
tag := "completion"
%%%

The completion list opens by itself after a `.` and once you have typed two characters of a name
(not in comments and strings), and on {kbd}[Ctrl-Space]. Lean ranks the candidates; as you keep
typing, IDEiL filters them, first the names that start with what you typed, then the other close
matches. Each row shows the kind of the name; the selected one shows its type beside the list.

{kbd}[Up] and {kbd}[Down] select, {kbd}[Tab] or {kbd}[Enter] inserts the selected name, a click
inserts the one clicked, {kbd}[Esc] closes the list. {kbd}[Ctrl-Space] stays {kbd}[Ctrl] on a
Mac, as in VS Code, because {kbd}[Cmd-Space] belongs to Spotlight.

:::annotated IdeilManual.Figures.Shots.completion
Completion after `Nat.su`: Lean's candidates, the selected one's type at the right.
:::

# Code Actions
%%%
tag := "code-actions"
%%%

Lean offers *code actions* for some messages: the replacement a `Try this:` suggestion proposes
(from `exact?`, `simp?`, `decide`, …), a missing case, and others. When the cursor's line has any,
a light bulb appears in the gutter and the status bar, when it is shown, says `2 fixes`.

{kbd}[Cmd-.] (or {kbd}[Option-Enter], or a click on the light bulb or on the status item) opens
{cmd}[Quick Fix…]: the actions, the preferred one first; those that cannot be applied say why.
{kbd}[Enter] applies the selected one as one undo step.

# The Outline and Breadcrumbs
%%%
tag := "outline"
%%%

The *Outline* section under the Explorer lists the active file's namespaces, sections and
declarations, indented by nesting, each with an icon for its kind. A click jumps to a
declaration; the wheel scrolls the list. The section does not follow the cursor (as VS Code's
Outline view with *Follow Cursor* off, its default): it starts at the first symbol and stays where
the wheel leaves it, while the symbol the cursor is in stays highlighted.
{kbd}[Cmd-Shift-O] ({cmd}[Go to Symbol in File…];
{kbd}[Ctrl-T] in the terminal) shows the same list in a quick pick, filtered as you type.
In the GUI, until its sash is dragged, the section takes a row per symbol and at most half the side
bar, measured in points: while the window is resized its header moves with the window by points,
and a row that no longer fits is cut off at the bottom rather than the section jumping a row.

The outline is there as soon as the file opens: IDEiL reads the declarations from the text itself,
and replaces that list with Lean's own once the file is checked. Markdown files list their
headings, TOML files their tables, Python and shell files their functions, YAML files their keys.

# Go to Symbol in Workspace
%%%
tag := "workspace-symbols"
%%%

{kbd}[Cmd-T] ({cmd}[Go to Symbol in Workspace…], or `#` typed in {cmd}[Go to File…]) searches the
declarations of the whole workspace: the project's own, its packages' (Mathlib, Batteries, …) and
the Lean toolchain's, as VS Code's workspace symbol search does with Lean's language server. Type
part of a name; the search starts 200 ms after the last key (as in VS Code), one search at a time,
and the best matches come first, ordered by a port of VS Code's fuzzy scorer, each with its file.
Enter opens the declaration at its name (a package's or the toolchain's file read-only); Esc closes
the list and leaves the cursor where it was; {cmd}[Back] returns.

The declarations come from the `.ilean` files Lake writes next to each built module, read in the
background when the list first opens (a few seconds for a project on Mathlib; every search after
that answers at once). A module that is not built has no `.ilean` file: a row above the results
says how many of the project's modules are missing, for example `104 modules not built: their
symbols are missing`; {cmd}[Build Project] adds them. An open Lean file's own outline takes the
place of its built module's declarations, so a declaration added since the last build is found.
A row from a file edited since its build (saved after it, or with unsaved changes in its tab) ends
with `(edited since its build)`: its line may have moved. An open file reached through a symbolic
link is listed once.

For a project on another Lean version the list comes from that version's language server
(`workspace/symbol`); a server too old to answer says so once and the search stays off.

# Breadcrumbs
%%%
tag := "breadcrumbs"
%%%

The bar above the text shows where the cursor is: the folders, the file, then the namespace and
declaration it is in. A click on a folder opens {cmd}[Go to File…] on that folder, a click on the
file opens a menu (Reveal in Sidebar, Copy Path, the files next to it), and a click on a
declaration opens the outline.

# Declaration Marks
%%%
tag := "decl-status"
%%%

Left of a declaration's first line the gutter shows how that declaration stands:

:::table +header
* * Mark
  * Meaning
* * `–` (a dim dash)
  * Lean's elaborator finished the proof without errors or `sorry`; no second checker has
    checked this version. It is not a tick: it reports that nothing bad was reported
* * `○` (a dim ring)
  * lean4lean replayed the declaration and accepted it (`IDEIL_KERNEL=lean4lean`); what it uses
    from imported modules was taken as given. Not a tick
* * `✓✓` (green; a single tick where the gutter is narrow)
  * a second checker (below) accepted it, in this version: a theorem or a definition. It is the
    only tick, and it is shown only while the engine says it has finished this text: not while
    the file is checked again (after a restart, or when an import was built again), and never
    for a file checked without the project's settings
* * `?`
  * uses `sorry`
* * `!`
  * has warnings
* * `✗`
  * has errors, or the kernel rejected it
* * `⟳`
  * still being checked
:::

A click on a mark says the same in a notification; for `✗`, `?` and `!` it also opens the
Problems tab on that declaration. An edit inside a declaration clears its mark until Lean has
checked it again.

The status bar's *kernel* and *check* labels say who checks the finished declarations; with the
bar hidden they are in the hover of the file's tab, and the tab's mark says the verdict. The kernel
is Lean's own (`kernel: cpp`), or the Lean-written kernel lean4lean, which replays the file's
declarations in the background (`IDEIL_KERNEL=lean4lean`). After each save, and whenever a
file's check ends without errors after the file was opened or its engine started again
({cmd}[Lean: Restart Engine], an import that was built again, a worker IDEiL replaced), a second
checker (con-leche by default) checks the file's declarations
and everything they use again in the background; its verdict is the *check* label
(`check: pending`, then `check: con-leche ✓` with the number of declarations it accepted; for a
file with a `sorry`, `check: skipped: the file uses sorry`). See
{ref "environment"}[Environment Variables] for the choices, and
{ref "marks"}[What IDEiL's Marks Mean and Do Not Mean] for what each mark establishes.

# Building the Project
%%%
tag := "lake-build"
%%%

{kbd}[Cmd-Shift-B] ({cmd}[Lean: Build Project (lake build)]; {kbd}[F7] in the terminal) runs `lake
build` in
the project's folder with the project's own toolchain. The output streams into the panel's
*Build* tab, with a summary in its header (`exit 1 in 0.9 s, 1 error`; a failure that names no
file quotes its last error line instead, `exit 1 in 0.4 s: error: package 'p' has no target 'X'`);
the errors also go to the
Problems tab, and {kbd}[F8] steps through them. A `file:line:col` in the output is a link: a click
opens the place (the pointer shows it under the mouse). {menu}[Cancel] in the Build tab (or
{cmd}[Build: Cancel], {menu}[Lean ▸ Cancel Build]) stops the build and everything it started; the
{menu}[⟳] button runs it again. Quitting IDEiL, or IDEiL ending in any other way (a crash, a
kill), ends a running build at once, Lake and the `lean` processes it started; nothing they were
writing is finished afterwards.

A project whose dependencies were never built cannot be checked file by file yet: the file's
message names the first import that is not built and how to build it, `imports not built:
A.B; run build (F7)` when a plain `lake build` builds it, or `imports not built: A.C is outside
the default target; run lake build A.C` when it does not (a module that nothing in the project's
default target imports). The same message comes when a built import was edited and not built
again. In that state Lake gives no options for the file, so what the engine finds is found
without the project's settings (`autoImplicit`, the linters, any option of the lakefile): the
engine's name is followed by `[no project settings]`, errors are shown, and neither the tab nor a
declaration nor the kernel and check items show a dash or a tick, whatever a second checker said
({ref "marks-editor"}[What the Marks Mean]). When a build finishes and the open file had that
problem, IDEiL restarts its engine so that Lean picks up the new build; {cmd}[Lean: Restart
Engine] asks Lake again too.

Lake's lookup of a file has a limit of 30 seconds. A lookup that took longer says so, and one
that was stopped because the folder's trust was taken back while it ran says that instead; the
file is in the same state in both cases.

:::callout "tip"
For a project that depends on Mathlib, download Mathlib's build instead of compiling it: run
`lake exe cache get` once in the project (in the Terminal panel, for instance) before the first
build.
:::

# Opening Documentation
%%%
tag := "open-docs"
%%%

{cmd}[Go: Open Documentation] ({menu}[Go ▸ Open Documentation], also {menu}[Open Documentation]
in the text's context menu) opens the documentation of the name at the cursor on the Mathlib
documentation
site, `leanprover-community.github.io/mathlib4_docs`, which documents Mathlib, the libraries it
uses and Lean's own `Init`, `Std`, `Lean` and `Lake`. The page opens in a web tab in the app (in
your browser in the terminal editor), at the declaration. A name defined in your own project has
no page there, and IDEiL says so. This needs a network connection.

# The Library
%%%
tag := "library"
%%%

{cmd}[Help: Library] ({menu}[Help ▸ Library]) opens the *Library* tab: Lean books and games from
their authors ("Lean books (community)"), each with its authors. A book IDEiL downloads or
bundles is shown with its licence as its own files state it, where it comes from, its size and
what IDEiL has of it; every other item is a link, shown with its address. Nothing is downloaded
until you ask.

:::annotated IdeilManual.Figures.Shots.library
The Library page.
:::

- *Mathematics in Lean* can be downloaded: *Get* shows its licence, the source and revision, the
  size and the folder it goes into, and downloads only after *Accept and Get* (*Cancel* is selected,
  so {kbd}[Enter] alone accepts nothing). The download is one pinned revision of the book's own
  repository (the newest; the book is on Lean v4.34.0), fetched with `git` into IDEiL's Library
  folder and checked on arrival; the row shows git's progress and a *Cancel* button while it runs.
  The dialog and the row also say what the book needs that *Get* does not download: Lean v4.34.0,
  Mathlib and its dependencies (about 8 GB on disk once built). Building in the book's folder
  ({cmd}[Lean: Build Project (lake build)], {kbd}[F7]) downloads them once you trust it; opening the
  folder downloads nothing, and IDEiL says that the folder's dependencies are not downloaded. Cancel
  ends git and every process git started, also one starting while the cancel runs; a cancelled or
  failed download leaves nothing behind.
- The downloaded folder is someone else's code. When the download ends, the trust prompt
  ({ref "workspace-trust"}[Workspace Trust]) asks about it: *Trust* lets Lean, Lake and Git run
  there, *Stay restricted* keeps it in restricted mode until you trust it.
- A downloaded item has *Open Folder* (the folder becomes your workspace), *Update* (the tag for
  IDEiL's Lean version, which the book does not publish yet, goes into a fresh folder, and the
  prompt asks about the new one) and *Remove*. Both ask first, with *Cancel* selected, and say what
  happens to the copy you have:

  - With a Trash (the default), Update says "The current copy goes to the Trash; you can restore
    it from there, with any changes you made in it." Remove asks, in VS Code's words for a folder,
    "Are you sure you want to delete '<id>' and its contents?", adds "You can restore this folder
    from the Trash, with any changes you made in it." and has the button *Move to Trash*.
  - Without one (`IDEIL_TRASH=off`), Update says the current copy "is then permanently deleted.
    This action is irreversible!"; Remove asks "Are you sure you want to permanently delete '<id>'
    and its contents?" and has the button *Delete*.

  Both end "IDEiL also forgets that you trusted it."; the trust record is dropped only after the
  old copy has gone. When tabs of the book hold unsaved changes, Update names them ("Unsaved
  changes in a, b, c and 2 more: the tabs keep them, and Save asks before it writes over the new
  copy."), and so does Remove: the tabs stay open and keep their changes, while their files go with
  the folder.
- A download interrupted by a quit or a crash leaves no hidden folder behind: quitting cancels a
  running download (git and every process it started end), and the next scan of the Library, or
  the next *Get*, removes a partial folder (`.<id>.partial-<digits>`) that no running download
  owns.
- When the catalogue cannot be read, the tab says so ("Catalogue: The Library catalogue could not
  be read: <file>: <why>"); a downloaded item whose record cannot be read is listed with "Library
  folder: the record of <id> could not be read: <why>". A record is read as untrusted text, when
  it is written and when it is read: its commit must be 40 lowercase hexadecimal digits, and a
  value longer than 256 characters or with a control, bidirectional or invisible character is
  left empty.
- *The Lean Language Reference* comes with IDEiL: *Open* shows it in
  {menu}[Help ▸ Documentation], where it reads offline.
- The other books and the games are links: the row shows the title, the authors and the address,
  and *Open in Browser* opens the page. IDEiL downloads and runs no game.

{kbd}[Up] and {kbd}[Down] choose an item, {kbd}[Left] and {kbd}[Right] one of its buttons,
{kbd}[Enter] presses it, {kbd}[Esc] closes the tab; in the app the pointer is a hand over the
buttons, as on the Welcome page. The Library folder is
`~/Library/Caches/ideil/library/` ({ref "caches"}[Caches]); {env}`IDEIL_LIBRARY` moves it, and `off`
turns downloads off (the links still open).

# The Sorry Tracker
%%%
tag := "sorries"
%%%

{cmd}[Lean: Sorry Tracker] ({menu}[Blueprint ▸ Sorry Tracker]) lists every `sorry` of the
project in the panel's *Sorries* tab: the declaration it is in and its place. It counts the word
`sorry` in the project's `.lean` files outside comments and strings, and uses the text of the
open tabs, including unsaved changes. {kbd}[Enter] or a click jumps to one. The list follows every
save, {menu}[Refresh] (or {kbd}[F5] in the tab, in the terminal) scans again, and the status bar,
when it is shown, gives the count (`? 3 sorries`), which opens the tracker when clicked. Until the
first scan has answered the tab says it is scanning, never that there is no `sorry`.

# The Scratchpad
%%%
tag := "scratchpad"
%%%

The *Scratchpad* tab of the panel ({cmd}[Lean: Scratchpad], {menu}[Lean ▸ Scratchpad]) runs
commands such as `#eval`, `#check` or `#reduce` in the context of the active Lean file, as if
they were written at its end, without changing the file. Type a command after `λ>` and press
{kbd}[Enter] (or {menu}[Run]); the command and its answer appear above, `✓` before results and
`✗` before errors.

: History

  {kbd}[Up] and {kbd}[Down] go through the commands you ran; {menu}[History] lists them, newest
  first. A click on an earlier command runs it again. The last 200 commands are kept between
  runs.

: Keys

  {kbd}[Ctrl-L] (or {menu}[Clear]) clears the output, {kbd}[Page Up] and {kbd}[Page Down] scroll
  it, {kbd}[Esc] gives the keys back to the editor.

The file must be checked first, and the scratchpad needs the supervised or the embedded engine.
A command that runs away is stopped by {kbd}[Cmd-R].

: From a book

  In the Lean books that come with IDEiL ({menu}[Help ▸ Documentation], or *Open* in the
  Library), each Lean code block has an *Open in Scratchpad* link under it. A click puts the
  block's code into the Scratchpad and nothing runs yet: the message line says "The code is in the
  Scratchpad: press its Run button to run it in the active Lean file", the focus stays where it
  was and no window is raised. The Scratchpad shows "Code from a page: press Run to run it (Enter
  does not; once edited it is yours)" above the code's lines. {kbd}[Enter] on it answers "This
  code came from a page: press Run in the Scratchpad to run it (or edit it first)"; once you edit
  it, it is your own input and {kbd}[Enter] runs it. {menu}[Run] beside a book runs the code after
  the last command of the Lean file in the other editor group and makes that file active. Code put
  there by a page gets no recovery copy. Typed and pasted text stays on one line (a line break
  shows as `⏎`).

  Only the bundled books can do this; a link of the same kind on any other page is ignored with
  "Only the books that come with IDEiL can put code into the Scratchpad: this page's link was
  ignored".

# The Comparator Audit
%%%
tag := "comparator"
%%%

For challenge-style projects, where `Challenge.lean` states theorems with `sorry` and
`Solution.lean` proves them, {cmd}[Comparator: Audit Challenge vs Solution]
({menu}[Lean ▸ Comparator: Audit]) checks the solution against the challenge: every declaration
of the challenge must be in the solution, with the same name and the same printed type; no
declaration of the solution may use `sorry`; and none may use an axiom beyond `propext`,
`Classical.choice` and `Quot.sound`. It uses the pair next to the active file, or the first pair
in the project.

The verdict and one row per declaration appear in the panel's *Audit* tab, and a diff of the two
files opens. Both files are read from disk first, so the audit never compares stale text, and
neither file may have errors: the verdict then says "Audit incomplete" with the reason. The answers
of a file are reused only until another file is saved. A pass reads "✓ Printed statements match: …":
the audit compares the types as Lean prints them, and two different terms can print alike, so it is
an aid while you write, not a judgement. The judgement is `lake comparator`'s, which compares the
terms and replays the proofs in a kernel ({ref "marks"}[What IDEiL's Marks Mean and Do Not Mean]).

# Engines and Toolchains
%%%
tag := "engines"
%%%

IDEiL has three ways to run Lean, the *engines*:

: Supervised (the default)

  Lean's elaborator in a worker process, `ideil-engine`. Lean never frees the memory of imported
  modules within a process, so IDEiL starts a fresh worker when the imports change, on
  {kbd}[Cmd-R], and when an idle worker has grown too large; a worker that crashes is replaced
  and the editor keeps running.

: Embedded

  Lean's elaborator inside the editor itself: the quickest start, but its memory is the editor's,
  so after a few import changes IDEiL switches the file to the external engine. It checks one file
  at a time (a tab that is not shown says `?` and is checked again when shown), its Scratchpad runs
  no `#eval`, and a crash in a file's code ends the editor. IDEiL uses it by itself, and says so
  with these differences on the message line, when it cannot start a worker: the terminal editor
  that `bundle-app.sh` writes beside the app has none beside it.

: External

  The project toolchain's own Lean language server (`lean --server`, with lean-beam's plugin on
  Lean 4.36 and newer), spoken to over the language server protocol as VS Code does. It gives
  diagnostics, goals, the outline, hovers, go to definition, references across the project's
  built files, rename in the file, completion, the server's code actions and semantic
  highlighting; with lean-beam also `Try exact? here` and the scratchpad. When the project's
  server does not answer one of these (an old Lean version), IDEiL says so once on the message
  line and leaves that feature off for the project. The declaration marks, the kernel check, the
  lean4lean replay, the Comparator audit and the hovers inside the goals need IDEiL's own engines
  (a project on Lean 4.35.0).

What each engine provides:

:::table +header
* * Feature
  * Supervised
  * Embedded
  * External
* * Diagnostics, goals, the outline
  * yes
  * yes
  * yes
* * Hovers, go to definition, references, rename, completion
  * yes
  * yes
  * yes
* * Code actions (`Try this:`, `Try exact? here`, unused variables, Lean's providers)
  * yes
  * yes
  * Lean's providers; `Try exact? here` with lean-beam
* * Lean's fix for an unknown identifier (add the missing import)
  * no
  * no
  * no
* * Declaration marks, the kernel check, the lean4lean replay
  * yes
  * yes
  * no
* * The scratchpad
  * yes
  * yes, without `#eval` (it would run inside the editor)
  * with lean-beam (each command on its own)
* * The Comparator audit
  * yes
  * yes
  * no
* * A crash or a large import leaves the editor running
  * yes
  * no
  * yes
:::

Lean's fix for an unknown identifier needs the index of the project's modules that Lean's
language server keeps for its editors; the supervised and embedded engines run the elaborator
without that server, so they do not offer it; the external engine passes on the code actions the
project's server offers.

Choose the engine with `IDEIL_ENGINE=supervised|embedded|external|off` in the environment, or
`--engine` on the command line (see {ref "environment"}[Environment Variables]); `off` opens files
without Lean.

Each project uses its own Lean version, the one its {file}`lean-toolchain` file names, through elan,
and Lake supplies the paths of the file's imports. The supervised and embedded engines run the
Lean version IDEiL is built with (4.35.0); a project on another version is opened with the
external engine running the project's `lean`, and IDEiL says so once ({ref "toolchains"}[Toolchains
and Engines]). Two more rules choose the
external engine for a file: a file longer than 10,000 lines, and (if you ask for it with
`IDEIL_EVAL_GUARD=external`) a file with `#eval`. A {file}`lean-toolchain` that does not name a
toolchain (more than one line, odd characters, or a name starting with `.` such as `..`) is
reported, and IDEiL neither builds nor asks Lake anything in that project until it is fixed.

A file outside any Lake project is checked with Lean's own library only.

## Which Engine a Project Gets
%%%
tag := "toolchains"
%%%

Which engine checks a project depends on the Lean version the project uses:

: Lean 4.35.0, IDEiL's own version

  IDEiL's own engines (supervised by default): everything in this guide.

  The engines and builds are found by their full paths in elan's toolchain folder: IDEiL never
  runs a `lean`, `lake` or `elan` it finds on `PATH` for a project, and Lake never runs under
  another toolchain than the project's. When IDEiL's own toolchain is not installed, the external
  engine does not start and the message names what to install.

: Lean 4.36 or newer

  The project's own Lean language server with lean-beam's plugin, the way VS Code runs Lean's
  server.

: Any older Lean version (4.34.1, 4.8.0, 4.3.0 were tried)

  The project's own Lean language server, plain `lean --server`.

On the last two, the status bar's engine item (with the bar hidden, the hover of the file's tab)
names the version and the server
(`external idle [v4.34.1 · Lean server]`, `external idle [v4.36.0 · lean-beam]`), the kernel and
check items name the version (`kernel: cpp (Lean v4.34.1)`: the project's Lean checks the
declarations itself), and the first time a project opens IDEiL says once what works and what does
not. What
works where:

:::table +header
* * Feature
  * Lean 4.35.0
  * Lean 4.36+ (lean-beam)
  * Older Lean
* * Diagnostics, goals, the outline, the sorry tracker
  * yes
  * yes
  * yes
* * Hovers, go to definition, references across built files, completion, code actions, semantic
    highlighting
  * yes
  * yes
  * yes
* * Rename in the file
  * yes
  * yes
  * when the server has it (Lean 4.3 does not)
* * Goals with hypotheses and targets apart, marks of removed goals
  * yes
  * yes
  * plain goal text
* * `Try exact? here`, the scratchpad
  * yes
  * yes
  * no
* * Hovers inside the goals
  * yes
  * no
  * no
* * Declaration marks, the kernel check and the lean4lean replay, Verify
  * yes
  * no
  * no
* * The Comparator audit
  * yes
  * no
  * no
:::

A feature a project's server does not answer is switched off for that project with one message
naming the Lean version and the request, never an error; asking again (a key, a menu entry) shows
the same message at once. A feature that needs IDEiL's own engine or lean-beam says so and names
the project's version, for example `The scratchpad needs lean-beam (a project on Lean 4.36 or
newer) or a project on Lean 4.35.0; this project uses Lean v4.34.1`.

The project's server runs a worker per file. A worker that is killed or crashes is started again
by itself, once per text within a minute, and the file is checked again. A worker that crashes
again right after that, or one that stopped because the file's imports could not be built, stays
stopped: the engine item says `external ✗ stopped [v4.34.1 · Lean server]`, the infoview says "The
worker for this file stopped: no goals until the file is edited or the engine restarts", and one
note says why, also for a file that stopped while its tab was hidden, when the tab is shown:

- "The Lean v4.34.1 worker for this file stopped with a fatal error (see the file's first error);
  a build or Restart Engine starts it again";
- "The Lean v4.34.1 worker for this file crashed again after it was started again (likely a stack
  overflow or a fault in the worker); an edit or Restart Engine starts it again".

A stopped file is never shown as checked, and the rest of the editor keeps working. A request that
crashes the worker twice for the same text switches its feature off for that file only, until the
file is edited or the engine restarts: "Hover is off for this file until it is edited or the
engine restarts: it crashed the Lean v4.34.1 worker for this file". A server that stops reading
what IDEiL sends it for 10 s is stopped and reported.

A project whose {file}`lean-toolchain` names a toolchain that is not installed is checked by IDEiL's
own
Lean 4.35.0 *outside the project*: imports from the project are not found and nothing of the
project is built. The warning says so and how to install it: "toolchain v4.20.0 is not installed
(install it with `elan toolchain install v4.20.0`; IDEiL does not install toolchains): IDEiL checks
this file with its own Lean 4.35.0 outside the project, so imports from the project are not found
and nothing of the project is built". An empty, malformed or unreadable {file}`lean-toolchain` gets
the
same warning with its reason first. elan's short forms (`v4.34.1`) and channels (`stable`: the
newest installed release) in a project's own {file}`lean-toolchain` work as in a terminal.

A Lake project without a {file}`lean-toolchain` file uses the Lean version elan picks for its
folder, as
`lake build` in a terminal and VS Code do: an override set with `elan override`, a
{file}`lean-toolchain` in a folder above it, else elan's default toolchain (the newest installed
release
for `stable`). IDEiL only reads elan's settings; it never changes them and never downloads a
toolchain. When that version is not 4.35.0 the project runs on its own Lean server as above, and the
first message says the version came from elan; builds use the same version. When elan has no
default, or names a version that is not installed, IDEiL starts no engine and no build for the
project and says why (`engine: - (no toolchain)`).
