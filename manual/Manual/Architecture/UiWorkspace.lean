/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.App

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Around the Editor" =>
%%%
tag := "arch-ui-workspace"
htmlSplit := .never
%%%

The features around the editor: the bottom panel and its tabs, the file tree, git, the project
search and the sorry tracker, the terminal panel, the special tabs (diffs and the audit, images,
Markdown previews, the Welcome page, web pages), the workspace switch, and the blueprint. Almost
every one of them needs the file system or a process, so the pattern of this chapter is the job:
the reducer asks with a {name}`Ideil.UI.Cmd`, the shell does the work
({ref "arch-ui-shell-jobs"}[Jobs]), and the answer comes back as an
{name}`Ideil.UI.AppMsg` that carries enough to recognise a stale one.

# The Panel
%%%
tag := "arch-ui-workspace-panel"
%%%

The pane under the editor has tabs ({name}`Ideil.UI.PanelTab`): Build, Problems, References,
Terminal, and, once used, Search, Audit, Sorries and Scratchpad. {name}`Ideil.UI.PanelState`
keeps the active tab and each list tab's own selection and scroll; the header names the tabs with
the active one in brackets, and a tab may show a row of buttons. The Build tab's data
({name}`Ideil.UI.BuildPanel`) is owned by the engine bridge, which runs `lake build` and parses its
output; only its visibility and selection belong to the reducer. The pane takes a third of the
rows, at most ten, and in the terminal is not drawn at all below twelve rows, so the editor always
keeps most of a small terminal. The Problems rows are computed from the state on demand (every
open document's diagnostics, then the build's entries for files that are not open), never stored,
so they cannot go stale.

# The File Tree
%%%
tag := "arch-ui-workspace-tree"
%%%

{name}`Ideil.UI.FileTree` is the side bar's tree, and it is lazy: a folder's children are not
known until the shell has listed it. Expanding a folder emits
{name Ideil.UI.AppJob.listDir}`AppJob.listDir`; the answer,
{name Ideil.UI.AppMsg.dirLoaded}`AppMsg.dirLoaded`, is applied by
{name}`Ideil.UI.FileTree.setChildren`, which keeps the expansion
of the folders that are still there. The rows are a pre-order flattening of the expanded nodes.
Folders sort before files, case-insensitively; `.lake`, `.git`, `node_modules` and `.DS_Store` are
never shown, nor are recovery copies and build outputs. Quick open draws its candidates from a
separate scan of the workspace ({name Ideil.UI.AppJob.scanWorkspace}`AppJob.scanWorkspace`), capped
so that a huge folder cannot stall
it.

New File, New Folder, Rename and Delete ask for a name in an input prompt (or a confirmation
dialog), then send the shell a job; its answer lists the folder again, reveals the new entry, opens
a created file, re-points the tabs of a renamed file or of the files under a renamed folder, and
closes the tabs of a deleted one.

# Git
%%%
tag := "arch-ui-workspace-git"
%%%

{name}`Ideil.UI.GitState` is the reducer's view of the repository: the branch, a mark per changed
path, and the active file's hunks. An update hook (`gitKick`) asks for `git status` when one is
wanted — the first frame, a save, the window regaining the focus, Refresh, a commit — and none is in
flight; a status wanted while one runs is asked once more when it answers, so bursts coalesce, and
typing never asks. Once the status is known, the hook asks for the active file's `git diff -U0`
when the file is changed and its hunks are not cached. The parsing is pure:
{name}`Ideil.UI.Git.parseStatus` reads `git status --porcelain=v1 -z -b`,
{name}`Ideil.UI.Git.parseHunks` the `@@ -a,b +c,d @@` headers, and
{name}`Ideil.UI.Git.gutterMark` says what the gutter shows on a line.

```lean (name := uiGitEx)
open Ideil.UI in
#eval do
  let (branch, marks) := Git.parseStatus
    "## main...origin/main\x00 M A.lean\x00?? new.txt\x00"
  IO.println s!"branch {branch.getD "?"}"
  for (p, m) in marks do IO.println s!"{p}: {reprStr m}"
  let hs := Git.parseHunks
    "@@ -2,0 +3,2 @@\n+x\n+y\n@@ -7 +9,0 @@\n"
  let mark (l : Nat) := match Git.gutterMark hs l with
    | some .deleted => "▔" | some _ => "▎" | none => "·"
  IO.println (String.join ((List.range 11).map mark))
```

```leanOutput uiGitEx
branch main
A.lean: Ideil.UI.GitMark.modified
new.txt: Ideil.UI.GitMark.untracked
··▎▎·····▔·
```

A press on a gutter mark opens the hunk's menu: show the diff, revert the hunk (applied once the
file's text at `HEAD` has arrived), or diff the whole file with `HEAD`. Commit commits the active
file only.

# Search and the Sorry Tracker
%%%
tag := "arch-ui-workspace-search"
%%%

Find in Files asks for the query in an input prompt and searches as you type: the reducer
({name}`Ideil.UI.State.searchTypeTick`, run on every tick and after every key) keeps the box's text
and the time it last changed in {name Ideil.UI.State.searchTyped?}`State.searchTyped?` (the rule of
{name}`Ideil.UI.Debounce.decide`,
the reducer's clock {name Ideil.UI.State.nowMs}`State.nowMs`) and,
{name Ideil.UI.Search.typeDelayMs}`Search.typeDelayMs` (300 ms) after the last key, starts the
search; a newer search stops the older ({name Ideil.Project.Search.latest}`Search.latest`), an empty
box stops it
({name Ideil.UI.AppJob.searchCancel}`AppJob.searchCancel`) and clears the list, Enter searches at
once. Go to Symbol in Workspace
asks its request the same way, {name Ideil.UI.QuickPick.wsDelayMs}`QuickPick.wsDelayMs` (200 ms)
after the last key
({name Ideil.UI.QuickPickState.wsPending}`QuickPickState.wsPending`). The search emits
{name Ideil.UI.AppJob.searchFiles}`AppJob.searchFiles` with a fresh
id and shows the Search tab; {ref "arch-ui-state-cmds"}[Commands and Jobs] runs the whole exchange
as an example. The shell searches the files on disk; the reducer takes only the answer of the
running id and merges the open buffers in ({name}`Ideil.UI.Search.merge`): an open file's unsaved
text wins over its copy on disk, so the results always describe what the user sees. Replace in
Files changes the open documents through the editor (one undo step each) and sends the shell the
hits in files that are not open; afterwards the search runs again.

The sorry tracker works the same way with a scanner of its own
({name}`Ideil.UI.Sorries.scanLines`): a hit is the whole word `sorry` outside comments and string
literals, so `sorry_lemma` and `sorryAx` are not hits, while `(sorry)` is. The disk half runs on a
job; the open buffers are merged at once, and the list follows every save while the tab is open.

```lean (name := uiSorryEx)
open Ideil.UI in
#eval
  Sorries.scanLines
    #["theorem t : P := sorry -- sorry", "x := sorryAx",
      "/- sorry -/ (sorry)", "s := \"sorry\""]
```

```leanOutput uiSorryEx
#[(0, 17), (2, 13)]
```

# The Terminal Panel
%%%
tag := "arch-ui-workspace-terminal"
%%%

The terminal tab shows a shell running on a pseudo-terminal. Its state
({name}`Ideil.UI.TerminalState`) is the pure emulator of {ref "arch-term-vt"}[The Terminal
Emulator], fed by {name Ideil.UI.AppMsg.ptyOutput}`AppMsg.ptyOutput`, with the scrollback offset and
the shell's life cycle; the pty
itself lives in the shell, so the reducer only sends `ptyInput`, `ptyResize` and `ptyKill` jobs.
While the tab has the focus the keys go to the shell, encoded as an xterm would send them, except a
pass-through set (Cmd chords in the GUI, F6, Ctrl-Q, the toggle, zoom); the emulator's replies to
the program go straight back as input. An update hook resizes the pty whenever the body's size
changes (a window resize, a header drag, zoom, the side bar). The terminal's id is threaded through
every job and answer, so a second terminal would need no new messages.

# Special Tabs
%%%
tag := "arch-ui-workspace-tabs"
%%%

A tab's {name}`Ideil.UI.DocKind` decides how it is drawn and which keys and presses it takes
before the editor does; its buffer holds one line per selectable row, so the usual movement works.

: Diffs and the audit

  A side-by-side diff ({name}`Ideil.UI.DiffData`) holds the two columns' rows and their kinds; its
  buffer is the right-hand side, so the caret, `Ln N` and scrolling work as in a text tab. *Diff
  with HEAD* asks the shell for the file at `HEAD`; *Compare Active File with…* takes a second file
  from quick open. The Comparator audit opens a challenge and a solution, asks the engine for each
  file's declarations, and checks ({name}`Ideil.UI.Comparator.compare`) that every challenge
  declaration is in the solution under the same name with the same type, that no solution
  declaration uses `sorry`, and that none uses an axiom beyond `propext`, `Classical.choice` and
  `Quot.sound`.

: Images

  {name}`Ideil.UI.Image.probe?` reads the width, height and format from the first bytes of a PNG,
  GIF, BMP or JPEG file, without decoding it; an unknown header opens nothing. The tab has a
  toolbar row, fit and fixed zoom steps from 25 % to 400 %, and an information row. The GUI draws
  the picture as a texture in the image rectangle; the terminal draws a box naming it.

: Markdown previews

  {name}`Ideil.UI.Markdown.parse` turns the source into blocks (headings, paragraphs, fenced and
  indented code, nested lists, quotes, rules, tables, images), and
  {name}`Ideil.UI.Markdown.render` lays them out in the infoview's line model, so wrapping,
  folding headings and link spans come for free. The preview follows its source 300 ms after an
  edit, and when the width changes; Lean code blocks are highlighted by the Lean lexer; formulas
  are rendered as in the editor ({ref "arch-ui-math"}[Math Preview]).

: The Welcome page

  Shown at start without a file, after Close Folder and on demand: the actions, the recent projects
  and the recent files, each recent row with a cell that forgets it.

: Web pages

  A {name}`Ideil.UI.WebTab` is a page as data: an id that is never reused, its URL and title,
  whether it is docked in an editor group or detached into its own window, a load sequence number
  the reducer bumps to ask for a load, whether it failed, and its history flags. The reducer keeps
  only this data and says, per frame, which rectangle each visible page covers
  ({name Ideil.Term.Screen.webs}`Screen.webs`) — no
  rectangle while an overlay is open, so a native view never covers a menu. The GUI shell makes the
  native views follow ({ref "arch-gui-web"}[Web Tabs]); the terminal opens pages in the browser.

```lean (name := uiMarkdownEx)
open Ideil.UI in
#eval
  Markdown.renderPlain
    "# Title\n\nSome *text* with `code`.\n\n- one\n- two" 30
```

```leanOutput uiMarkdownEx
#["▾ Title", "", "Some text with code.", "", "  • one", "  • two"]
```

# The Workspace
%%%
tag := "arch-ui-workspace-root"
%%%

Open Folder, a project row of the Welcome page or Open Recent, and the tree's *Open as Workspace*
all end in one function, {name}`Ideil.UI.State.setWorkspace`. It re-roots the tree, resets the
quick-open scan, marks clean text tabs outside the new root read-only (they become writable again
when a later root contains them; a modified tab stays writable until it is saved), resets the
git state, records the project in the recent list, saves the old root's session and asks for the
new root's ({ref "arch-ui-state-files"}[Settings and Sessions]).

The folder or file comes from a native dialog when the shell has one: the reducer asks with
{name Ideil.UI.AppJob.pickPath}`AppJob.pickPath`, and a shell without dialogs — the terminal —
answers `unsupported`, upon which
the reducer opens a *path prompt*, a quick-pick input that lists a directory's entries and descends
into them, so the same command works in both front ends.

# The Blueprint
%%%
tag := "arch-ui-workspace-blueprint"
%%%

The project services build and serve a Verso blueprint and fingerprint its sources
({ref "arch-sites"}[Blueprints and Sites]); the user interface decides when. The build and the
`vbp` server run in the engine bridge ({name Ideil.UI.Cmd.blueprint}`Cmd.blueprint`), which reports
through
{name}`Ideil.UI.BlueprintState`, a mirror of the build and the server; the site is shown in a web
tab served by the in-process server ({name Ideil.UI.AppJob.serveSite}`AppJob.serveSite`).

*Blueprint: Open* shows the existing site at once and asks for a freshness check: `fresh` does
nothing else, `stale` marks the status item, shows a banner on the page and starts a background
rebuild, `missing` builds first and opens when the build ends. When a build ends, every blueprint
tab whose page changed reloads keeping its scroll position, and unchanged pages are left alone. A
save of a Lean or Lake file while the site is served schedules a check two seconds later (the delay
restarts with every save); saves during a build queue one check for its end, so builds never
overlap. The rules are pure ({name}`Ideil.UI.BpAuto`, time injected), and the tests drive them
with ticks.

Links in the pages lead back into the editor. A `lean:decl/<name>` link asks the shell to find
the declaration's file; a `lean:source/<path>:<line>:<col>` link resolves a module-relative path,
with the rules of {ref "arch-sites-links"}[Between the Code and the Site] deciding what may be
opened; the toolbar's *Lean* button lists the declarations the page documents. *Reveal in
Blueprint* goes the other way, from the declaration at the caret to its node's page.

# Testing
%%%
tag := "arch-ui-workspace-tests"
%%%

Each pure part has unit checks: the tree's ordering, hiding and expansion across listings; the git
parsers on recorded output; the search merge; the sorry scanner; the image header probe on real
files; the Markdown blocks and their layout; the audit's verdicts; the blueprint's debounce and
queue. The reducer side is driven through `update` with hand-made answers, including stale ids
and answers for paths that are gone; the pty scenarios and the GUI scripts run the same features
against real files, git and shells.

# Modules
%%%
tag := "arch-ui-workspace-modules"
%%%

: {api}`Ideil.UI.Panel`, {api}`Ideil.UI.BuildPanel`

  The panel's tabs and their lists; the Build tab's data and the height rule.

: {api}`Ideil.UI.FileTree`, {api}`Ideil.UI.RunTree`, {api}`Ideil.UI.RunTreeOps`

  The lazy tree; its keys, mouse and quick open's candidates; New File, Rename, Delete.

: {api}`Ideil.UI.Git`, {api}`Ideil.UI.RunGit`

  Status and hunk parsing, gutter marks; the requests and commands.

: {api}`Ideil.UI.Search`, {api}`Ideil.UI.RunSearch`, {api}`Ideil.UI.Sorries`,
  {api}`Ideil.UI.RunSorries`

  The project search's merge and the declaration finder; Find and Replace in Files; the sorry
  scanner; the tracker.

: {api}`Ideil.UI.Terminal`, {api}`Ideil.UI.RunTerminal`

  The terminal panel's state and drawing; its keys, output and resizing.

: {api}`Ideil.UI.Diff`, {api}`Ideil.UI.RunDiff`

  Tab kinds, diff data and the audit's check; the diff tabs and the audit.

: {api}`Ideil.UI.Image`, {api}`Ideil.UI.RunImage`

  Header probing and zoom; image tabs.

: {api}`Ideil.UI.Markdown`, {api}`Ideil.UI.MarkdownState`, {api}`Ideil.UI.RunMarkdown`

  Markdown parsing and layout; a preview's state; the preview tabs.

: {api}`Ideil.UI.Welcome`, {api}`Ideil.UI.RunWorkspace`, {api}`Ideil.UI.RunHelp`

  The Welcome tab; Open Folder, Open File, Open Recent and the workspace switch; the Help menu's
  commands.

: {api}`Ideil.UI.RunWeb`, {api}`Ideil.UI.RunWebTab`, {api}`Ideil.UI.RunWebJump`

  Open URL; web tabs as data; links into the editor, the blueprint's tab, Reveal in Blueprint.

: {api}`Ideil.UI.BlueprintFresh`, {api}`Ideil.UI.RunBlueprint`, {api}`Ideil.UI.RunBlueprintFresh`

  The freshness rules; build, serve and cancel; freshness in the reducer.
