/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Environment Variables" =>
%%%
tag := "environment"
htmlSplit := .never
%%%

Environment variables change IDEiL's behaviour for one run, without touching its files: to try
another engine, to keep a test away from your settings, or to tune the engine's worker. They all
start with `IDEIL_`. Set them in the shell before `ideil`, or for the app with `open`'s `--env`:

```
IDEIL_ENGINE=external ideil ~/src/my-project
open -a IDEiL --env IDEIL_THEME=light --env IDEIL_MATH_PREVIEW=off ~/src/my-project
```

Every variable IDEiL reads is listed here (the manual's build checks that none is missing). A
variable marked *App* applies only to IDEiL.app; the others apply to both editors.

# Lean and the Engines
%%%
tag := "env-lean"
%%%

How Lean is run. `--engine`, `--kernel` and `--checker` on the command line win over the variables.

IDEiL's own Lean toolchain (its library, its `lean` for a file no project governs, its checker
programs) is the folder `LEAN_SYSROOT` names when that variable is set, else elan's folder for the
Lean version IDEiL was built with (`ELAN_HOME`, default `~/.elan`). Whatever folder that is, the
second checker's verdict is taken only from the checker program this IDEiL was built with: the
build records the size and SHA-256 of `con-leche` and `leanchecker`, and a program of that name
that differs gives `check: n/a` with the reason (`unavailable:` on the command line), never a
tick. The same holds for the runtime libraries the supervised engine's worker loads from that
folder: they must be the build's, or the worker that carries its own runtime is used.

:::table +header
* * Variable
  * Effect
* * {env}`IDEIL_ENGINE`
  * `supervised` (default), `embedded`, `external` or `off`: the engine that checks Lean files
    ({ref "engines"}[Engines and Toolchains]); `off` opens files without Lean. An unknown name is an
    error. The embedded engine refuses a file whose imports bring precompiled code it cannot load
    inside IDEiL (running it there could stop IDEiL) and says that the supervised engine checks
    it.
* * {env}`IDEIL_KERNEL`
  * `cpp` (default: Lean's kernel), `lean4lean` (the Lean-written kernel replays each file's
    declarations in the background) or `skip`.
* * {env}`IDEIL_CHECKER`
  * `con-leche` (default), `leanchecker` or `off`: the independent checker that re-verifies a file's
    declarations after a save ({ref "decl-status"}[Declaration Marks]).
* * {env}`IDEIL_TOOLCHAIN`
  * Test build only: a toolchain directory whose `bin` holds the checkers. The app as shipped, and
    by default the test build, run IDEiL's own toolchain's checkers.
* * {env}`IDEIL_DEBOUNCE_MS`
  * Milliseconds to wait after the last keystroke before Lean checks the text again (default 200).
* * {env}`IDEIL_EMBEDDED_MAX_LINES`
  * Files longer than this many lines use the external engine (default 10000; `0`: no limit).
* * {env}`IDEIL_EMBEDDED_MAX_IMPORTS`
  * The embedded engine switches to the external engine after loading imports this many times, since
    that memory is never freed (default 4; `0`: no limit).
* * {env}`IDEIL_EVAL_GUARD`
  * What to do with a file containing `#eval` under the embedded engine: `warn` (default) says once
    that a runaway `#eval` affects the editor, `external` checks such files with the external
    engine, `off` does nothing.
* * {env}`IDEIL_ELAB_ASYNC`
  * `0` turns off Lean's asynchronous elaboration in the embedded and supervised engines (on by
    default, as in Lean's language server and `lean`): one thread per file, slower on large files.
* * {env}`IDEIL_INTERP`
  * `off` turns off IDEiL's display of `#eval` values in the messages of the embedded and supervised
    engines.
* * {env}`IDEIL_INFOVIEW_AUTO`
  * `off`: the infoview does not open by itself when a file first has goals.
:::

# The Supervised Engine's Worker
%%%
tag := "env-worker"
%%%

Tuning for the worker process of the supervised engine; the defaults suit most machines.

:::table +header
* * Variable
  * Effect
* * {env}`IDEIL_WORKER_RUNTIME`
  * `builtin`: the supervised engine runs IDEiL's built-in engine (`ideil-engine`) instead of the
    shared-runtime worker; Lake's plugins are then not loaded, so files that import precompiled
    packages (Verso documents, blueprints) check slower. By default IDEiL uses the shared-runtime
    worker whenever the Lean toolchain's runtime libraries are the ones it was built with, and
    falls back to the built-in engine by itself, with a message, when they are not.
* * {env}`IDEIL_WORKER_EXE`
  * Test build only: the worker program, run with the worker's arguments. The app as shipped, and
    by default the test build, run the shared-runtime worker (`ideil-engine-rt` next to IDEiL),
    else `ideil-engine` next to IDEiL.
* * {env}`IDEIL_WORKER_HELLO_MS`
  * How long to wait for a new worker to answer before saying it is not responding (default 10000
    ms). The status line then says why: a worker that has used no CPU since it started is waiting
    for something, as when a macOS permission prompt waits for an answer; one that is still
    starting says so (the machine is busy).
* * {env}`IDEIL_WORKER_RSS_POLL_MS`
  * How often the memory and CPU watchdog looks at the worker (default 3000 ms; `0` turns the
    watchdog off).
* * {env}`IDEIL_WORKER_GROWTH_MB`
  * An idle worker that grew by more than this since it loaded its imports is replaced (default 2048
    MB).
* * {env}`IDEIL_WORKER_MAX_RSS_MB`
  * An idle worker larger than this is replaced (default 60 % of the machine's memory).
* * {env}`IDEIL_WORKER_GRACE_MS`
  * A new worker is never replaced for its memory within this time after it started (default 5000
    ms).
* * {env}`IDEIL_WORKER_RESPAWN_GAP_MS`
  * At most one replacement for memory per this interval (default 60000 ms).
* * {env}`IDEIL_WORKER_STUCK_MS`
  * A worker that keeps a processor busy this long after an edit while it has nothing to do (an
    endless `#eval`) is replaced (default 5000 ms).
* * {env}`IDEIL_WORKER_RESPAWN_ON_HEADER`
  * `0`: keep the worker when a file's `import` lines change (by default a fresh worker loads the
    new imports).
* * {env}`IDEIL_WORKER_KERNEL_TIMEOUT_MS`
  * Time limit for the lean4lean replay of a file (default 600000 ms).
* * {env}`IDEIL_SCRATCH_RSS_MB`
  * A scratchpad command that makes the worker grow by more than this is stopped by replacing the
    worker (default 8192 MB; `off` or `0`: no limit).
* * {env}`IDEIL_SCRATCH_RSS_POLL_MS`
  * How often that is checked while a scratchpad command runs (default 500 ms).
:::

# The Window and Its Look
%%%
tag := "env-look"
%%%

:::table +header
* * Variable
  * Effect
* * {env}`IDEIL_THEME`
  * The theme at start ({ref "theme-file"}[The Theme File]): unset, the saved theme or the default;
    `light`, `dark`, a path to a theme file, or `off` (the default, no theme file read or written).
* * {env}`IDEIL_MATH_PREVIEW`
  * `on` or `off`: the math preview for this run, without changing the saved choice.
* * {env}`IDEIL_ERROR_LENS`
  * `off`: no error lens.
* * {env}`IDEIL_CHROME`
  * `on` or `off`: the VS Code style chrome (title row, activity bar, breadcrumbs, status items) for
    this run; by default on in the app and off in the terminal, unless the settings file says
    otherwise.
* * {env}`IDEIL_COMMAND_BAR`
  * `on` or `off`: the title row; by default always in the app and from 100 columns in the terminal.
* * {env}`IDEIL_GUI_FONT`
  * App: a `.ttf` or `.ttc` font for the editor text instead of Menlo. A path that is not a file
    keeps Menlo and says so in the status bar (and on the standard error).
* * {env}`IDEIL_GUI_SIZE`
  * App: the first window's size in character cells, `COLSxROWS` (default `140x40`).
* * {env}`IDEIL_TITLEBAR`
  * App: `native` keeps the standard macOS title bar instead of the unified one.
* * {env}`IDEIL_PX_CHROME`
  * App: `off` draws the window's chrome with the character grid, as the terminal does.
* * {env}`IDEIL_CODICONS`
  * App: the icon font (by default the bundled Codicons); `off` shows text glyphs.
* * {env}`IDEIL_LOGO`
  * App: the logo of the Welcome tab (a PNG); `off` shows the title alone.
* * {env}`IDEIL_FILE_ICONS`
  * App: the file of drawn file icons (by default the bundled one); `off` shows the glyphs.
* * {env}`IDEIL_UI_TEXT`
  * App: `stb` draws the interface text with the older font renderer, for comparison.
* * {env}`IDEIL_GUI_LIVE`
  * App: `off` stops redrawing while the window is resized (the old frame is stretched until you let
    go).
:::

# Files, State and Tools
%%%
tag := "env-files"
%%%

Where IDEiL keeps what it remembers ({ref "settings"}[Settings and Files]) and which outside
programs it uses. A path moves the file; `off` neither reads nor writes it.

:::table +header
* * Variable
  * Effect
* * {env}`IDEIL_HOME`
  * The folder of every settings file (default `~/.config/ideil`): config, theme, recent files and
    folders, sessions, command and scratchpad history, the workspace trust records (the file
    `trust`) and the blueprint cache; `off` keeps none. Moving the folder moves the trust records
    with it: IDEiL trusts what the `trust` file of the folder it is given lists, so set this
    variable only to a folder of your own.
    The web views then keep no website data. Each file's own variable below still wins. A `HOME`
    that is unset, empty or not an absolute path also means no settings folder
    ({ref "no-settings-folder"}[Without a Settings Folder]).
* * {env}`IDEIL_CONFIG`
  * The settings file (default `~/.config/ideil/config`). A path also moves the other settings
    files and the blueprint cache next to it (unless {env}`IDEIL_HOME` is set), and with a path or
    `off`
    the app's web views keep no website data.
* * {env}`IDEIL_SESSION`
  * The folder of the per-project sessions (default `~/.config/ideil/sessions`).
* * {env}`IDEIL_RECENT`
  * The recent-files list (default `~/.config/ideil/recent`); the recent folders are the file
    `projects` beside it.
* * {env}`IDEIL_SCRATCH_HISTORY`
  * The scratchpad's history (default `~/.config/ideil/scratch`).
* * {env}`IDEIL_RECOVERY`
  * `off`: no recovery copies of unsaved changes, and none restored at the start; quitting with
    unsaved files then asks (by default the copies are kept in the settings folder's `recover/`, or
    with no settings folder in `ideil-recover/` of the temporary folder).
* * {env}`IDEIL_BLUEPRINT_CACHE`
  * The blueprint freshness records (default `~/Library/Caches/ideil/blueprint` on macOS); `off`
    keeps them in memory.
* * {env}`IDEIL_AUTOBP`
  * The declarations Blueprint: Extract from Code reads (default `~/Library/Caches/ideil/autobp`
    on macOS); `off` keeps them in memory.
* * {env}`IDEIL_AUTOBP_TIMEOUT_MS`
  * How long one extraction may take before its process is ended (default 600000: ten minutes).
* * {env}`IDEIL_BLUEPRINT_GENERATOR`
  * Test build only: the verso-blueprint `vbp` that generates a site from code (it must know
    `code-site`); `off`: none. The app as shipped, and by default the test build, use the generator
    shipped in the app, else the project's own VersoBlueprint build.
* * {env}`IDEIL_SITE_CON_LECHE`, {env}`IDEIL_SITE_CON_RON`
  * Test build only: a program the generated site's kernel replay runs in place of the project
    toolchain's `con-leche` or `con-ron` (the replay flow's stand-in checkers). The app as shipped
    gives the generator no checker of the environment's: it runs the project toolchain's two.
* * {env}`IDEIL_SITE_KERNEL_CHECKER`
  * Test build only: the value of the generator's switch of its kernel replay (`off`; any other
    value, which the generator refuses with a reason). The app as shipped passes none.
* * {env}`IDEIL_CODE_SITE_TIMEOUT_MS`
  * How long one generation of the site may take before it is ended (default 900000: fifteen
    minutes).
* * {env}`IDEIL_LIBRARY`
  * The folder of the Library's downloads (default `~/Library/Caches/ideil/library` on macOS);
    `off` turns downloads off, the links still open.
* * {env}`IDEIL_TRASH`
  * Where the Explorer's Delete (and the Library's Remove and Update) put things: by default the
    macOS Trash (through `/usr/bin/trash`); a folder, where nothing is replaced (a second item of
    the same name gets the next free name: `book 2`, `a 2.lean`); or `off` to delete for good (the
    dialogs then say so, with VS Code's permanent-delete wording).
* * {env}`IDEIL_DOCS`
  * The folder of the built manual that {menu}[Help ▸ Documentation] serves (by default the one in
    the app); `off` turns it off. A manual named here is served without the bundled books.
* * {env}`IDEIL_BOOKS`
  * The folder of the Lean books {menu}[Help ▸ Documentation] serves with the manual, one site per
    book (`reference/index.html`); by default the app's own, `off` leaves them out.
* * {env}`IDEIL_SOURCE`
  * The folder of IDEiL's own source that the manual's source links open, read-only (by default
    the one in the app, else the checkout a binary was built in); `off` turns the links off
    ({ref "own-source"}[Reading IDEiL's Own Source]).
* * {env}`IDEIL_GIT`
  * `off`: no git integration.
* * {env}`IDEIL_TRUST`
  * Workspace trust: the file of trusted folders (one path per line; default `trust` in the
    settings folder), or `off` (the test build only; the app as shipped treats it as unset). In a
    folder no line covers (restricted mode) git, Lake, the Lean
    engine and blueprint builds do not run and no blueprint site built in the folder is served;
    the editor, the tree, search, Markdown, images and the terminal work as always. IDEiL asks
    before it trusts a folder ({ref "workspace-trust"}[Workspace Trust]). Trust is on by default.
    The app as shipped reads only the settings folder's file and ignores a path named here. With
    no settings folder and no file named here, a folder you trust stays trusted until IDEiL
    quits, and IDEiL says so once.
* * {env}`IDEIL_QUICKOPEN_IGNORED`
  * `show`: Go to File lists the files {file}`.gitignore` ignores too.
* * {env}`IDEIL_SHELL`
  * Test build only: the terminal panel's shell (default, and always in the app as shipped:
    `$SHELL`, else `/bin/zsh`).
* * {env}`IDEIL_SHELL_ARGS`
  * Test build only: its arguments, separated by spaces (default `-l`, a login shell; empty for
    none).
* * {env}`IDEIL_OPEN_URL`
  * Test build only: the program that opens a URL in the browser (default, and always in the app
    as shipped: `/usr/bin/open` on macOS, `xdg-open` elsewhere).
* * {env}`IDEIL_VIEWER`
  * Terminal editor: `off` opens web pages in the browser, never in the viewer window; `force` skips
    the check for a window session.
* * {env}`IDEIL_GUI_BIN`
  * Terminal editor, test build only: the `ideil-gui` program used as the viewer window (the
    editor as shipped, and by default the test build, use the one next to `ideil`, else the one in
    `/Applications/IDEiL.app`).
:::

# The Terminal Editor
%%%
tag := "env-terminal"
%%%

:::table +header
* * Variable
  * Effect
* * {env}`IDEIL_COLORS`
  * `16`, `256` or `24`: the terminal's colour depth, instead of detecting it from `COLORTERM` and
    `TERM`.
* * {env}`IDEIL_NO_MOUSE`
  * `1`: leave the mouse to the terminal (its own selection), no mouse in IDEiL.
* * {env}`IDEIL_NO_ALT_SCREEN`
  * `1`: draw on the normal screen instead of the alternate one.
* * {env}`IDEIL_TERM_COLORS`
  * `off`: do not ask the terminal for its colours at start-up (the theme designer then reports
    contrast against the terminal's own colours as not measurable).
:::

# Blueprints
%%%
tag := "env-blueprint"
%%%

:::table +header
* * Variable
  * Effect
* * {env}`IDEIL_BLUEPRINT_RESIDENT`
  * `off`: every rebuild runs `vbp build` on its own instead of using a resident build session.
* * {env}`IDEIL_BLUEPRINT_REPRODUCIBLE`
  * `off`: do not pass `--reproducible` to `vbp build` (by default it is passed when the project's
    VersoBlueprint supports it, so that rebuilds of unchanged pages are byte for byte the same).
* * {env}`IDEIL_BLUEPRINT_RESIDENT_IDLE`
  * Minutes after which an idle resident build session ends (default 20; `off`: it stays until
    IDEiL quits).
* * {env}`IDEIL_BLUEPRINT_TRACE`
  * A file to which IDEiL appends a line for every freshness check and blueprint build.
:::

# Testing and Scripted Runs
%%%
tag := "scripted-runs"
%%%

IDEiL's tests drive the real app from scripts and inspect what it draws; these variables are their
interface. Those that drive the app or run a program in its place — the step script, the demo,
shots, the timed close, the unfocused look, injected input, background instances, the two
sub-point drawing tests ({env}`IDEIL_GUI_TILE_SHIFT`, {env}`IDEIL_GUI_SUBPT_SAMPLE`), the Library's
test
catalogue ({env}`IDEIL_LIBRARY_CATALOGUE`), and from other tables {env}`IDEIL_OPEN_URL`,
{env}`IDEIL_SHELL`,
{env}`IDEIL_SHELL_ARGS`, {env}`IDEIL_WORKER_EXE`, {env}`IDEIL_BLUEPRINT_GENERATOR`,
{env}`IDEIL_SITE_CON_LECHE`, {env}`IDEIL_SITE_CON_RON`, {env}`IDEIL_SITE_KERNEL_CHECKER`,
{env}`IDEIL_GUI_BIN`, {env}`IDEIL_TRUST`,
{env}`IDEIL_TOOLCHAIN`, {env}`IDEIL_GUI_NO_DIALOGS`, {env}`IDEIL_WEB_TEST_URL`,
{env}`IDEIL_WEB_EXTERNAL`,
{env}`IDEIL_DOCS_BASE`, {env}`IDEIL_GOALS_DELAY_MS`, {env}`IDEIL_STATUS_BAR`,
{env}`IDEIL_KEEP_CRASH_PORTS`, {env}`IDEIL_TRUST_HOLE`, {env}`IDEIL_SPAWN_LOG`,
{env}`IDEIL_FAULT`, {env}`IDEIL_FAULT_HANG_MS` and {env}`IDEIL_WORKER_RSS_FAKE` — are
*test hooks*:
only the test build honours them (`lake build ideil ideil-gui ideil-engine-hooks`,
`scripts/bundle-app.sh --flavour
test`), and its window and terminal titles then end with "test mode". The app as shipped (`dist/`,
`lake build ideil-product ideil-gui-product ideil-engine`) ignores them, so a program that can
change your
environment cannot use them to drive IDEiL or to run something whenever it opens a link; the
other variables here are diagnostics and work in both. {env}`IDEIL_GUI_SCRIPT` names a file of
steps, one
per line: `wait <ms>`, `key <name>`, `type <text>`, `mouse press|release|drag|wheel <col> <row>` (or
`@<target>`, a named item of the window such as `@status:gotoLine` or `@web:back`), `move`,
`menu <Menu> <Item>`, `resize`, `shot <file.png>`, `expect <probe> <op> <text>` (wait until the
window's state matches, else fail), `probe`, `web <tab> <action>` and `quit`. The repository's
{file}`docs/QA-GUI.md` describes the format in full.

:::table +header
* * Variable
  * Effect
* * {env}`IDEIL_GUI_SCRIPT`
  * App: run the steps of this script file.
* * {env}`IDEIL_GUI_SHOT_DIR`
  * App: the folder for a script's relative `shot` paths.
* * {env}`IDEIL_GUI_SHOT`
  * App: save one screenshot to this PNG file, after {env}`IDEIL_GUI_SHOT_MS` milliseconds (default
    6000).
* * {env}`IDEIL_GUI_SHOT_MS`
  * The delay of {env}`IDEIL_GUI_SHOT`.
* * {env}`IDEIL_GUI_SHOT_CANVAS`
  * `1`: screenshots hold only the drawn canvas, without the window's native parts.
* * {env}`IDEIL_GUI_QUIT_MS`
  * App: quit after this many milliseconds.
* * {env}`IDEIL_GUI_DEMO`
  * App: `1` plays a built-in demonstration.
* * {env}`IDEIL_GUI_NO_DIALOGS`
  * App, test build only: `1` uses the path prompt instead of the macOS file dialogs.
* * {env}`IDEIL_GUI_UNFOCUSED`
  * App: `1` draws a scripted run's window as inactive (by default it counts as focused, for
    repeatable screenshots).
* * {env}`IDEIL_GUI_SCALE`
  * App: `1` draws at 1× even on a Retina display.
* * {env}`IDEIL_GUI_TILE_SHIFT`
  * App: `dx,dy` in hundredths of a point draws every tile of the cell canvas that far from its
    place (the test of drawing at positions finer than a point).
* * {env}`IDEIL_GUI_SUBPT_SAMPLE`
  * App: `1` draws a fixed sample of rules, glyphs and canvas blocks at half points below the
    editor's text in every frame (the same test).
* * {env}`IDEIL_LIBRARY_CATALOGUE`
  * A Library catalogue file read in place of the one that comes with IDEiL, so a test's book can
    be a local repository (a test hook).
* * {env}`IDEIL_GUI_REFRESH`
  * App: frames that follow each other (scrolling, a drag, a fade) are paced at this many per
    second (24 to 480) instead of the refresh rate of the display the window is on; tests use `60`
    to stand for a 60 Hz display.
* * {env}`IDEIL_GUI_BACKGROUND`
  * App: `1` runs a test instance in the background: it never becomes the active app and its
    window is never on screen (the test scripts set it, so several scripted runs can go at once).
    `watch` is the same test instance shown on screen for watch mode ({file}`scripts/watch.sh`).
* * {env}`IDEIL_WATCH_CAPTION`
  * App: with `IDEIL_GUI_BACKGROUND=watch`, a one-line caption shown below the window (which
    suite and flow is running); set by {file}`scripts/watch.sh`.
* * {env}`IDEIL_WATCH_NORAISE`
  * App: with `IDEIL_GUI_BACKGROUND=watch`, `1` opens the window without bringing it to the
    front; set by {file}`scripts/watch.sh` once another app has been brought to the front.
* * {env}`IDEIL_GUI_INJECT`
  * App: a file of input lines that the app replays as its own events (used by the real-input
    tests); `wheel <x> <y> l|p <ms> <dx>,<dy> …` lines hand scroll events to the windowing
    library's own scroll input (`l` notches, `p` trackpad points; `ms` apart, 0 for one frame).
* * {env}`IDEIL_GUI_STDERR`
  * App: `log` writes the standard error to `ideil-gui-stderr-<pid>.log` in `$TMPDIR`, or in your
    own temporary folder when `TMPDIR` is not set, never the shared `/tmp` (readable by you only;
    removed when empty); unset, the app keeps the standard error it inherited (none for a Finder
    launch).
* * {env}`IDEIL_GUI_TRACE`
  * App: `1` logs the launch's phases and the frame trace: for every drawn frame its timestamps
    (the step's start, its event poll, the end of its work, the swap, the arrival of its first
    input, the pace), the layout as drawn and the wheel events, read by
    {file}`scripts/trace-stats.py`.
* * {env}`IDEIL_GUI_LIVE_LOG`
  * App: `1` logs the frames drawn during a live resize (with the time of each part and the frame
    trace's line for each) and what the title row did with each press on it (a resize left to the
    system, a control, a window drag).
* * {env}`IDEIL_GUI_BATCH`
  * App: the number of vertex buffers the renderer takes in turn (default 16; `1` is raylib's
    own single buffer, which makes the GPU wait at every rounded shape: a comparison setting).
* * {env}`IDEIL_GUI_LIVE_MARK`
  * App: `1` draws a small pattern encoding the canvas size, to check captures for stretching.
* * {env}`IDEIL_WEB_TRACE`
  * App: `1` logs the web views' calls and page events.
* * {env}`IDEIL_WEB_TEST_URL`
  * App, test build only: the address {cmd}[View: Open URL in Web View…] starts with.
* * {env}`IDEIL_WEB_EXTERNAL`
  * App, test build only: `tab` keeps links to other sites in the web tab instead of the browser.
* * {env}`IDEIL_DOCS_BASE`
  * Test build only: the documentation site {cmd}[Go: Open Documentation] opens pages of, instead
    of Mathlib's (tests point it at a local copy).
* * {env}`IDEIL_GOALS_DELAY_MS`
  * Test build only: holds the infoview's goals answer back by that many milliseconds (for timing
    runs; default 0).
* * {env}`IDEIL_STATUS_BAR`
  * Test build only: `on` or `off`, whether the status bar shows when the settings file does not
    say (the app hides it; the test suites set `on`, and this one does not make the title say "test
    mode").
* * {env}`IDEIL_KEEP_CRASH_PORTS`
  * Test build only: `1` lets the programs IDEiL starts (workers, Lean's server, builds) keep a
    crash handler they inherit, instead of having it reset as under a terminal's crash reporter: a
    test
    that makes one of them crash on purpose answers the crash itself, so no crash report is
    written and no dialog shows.
* * {env}`IDEIL_TRUST_HOLE`
  * Test build only: the name of one workspace-trust gate to leave open (`engine`, `lake`, `git`,
    `blueprint`, `tex`, `image`, `symbols`). The trust suites run their checks of a deliberately
    hostile project once per gate with that gate alone open and require the check's detector to
    fire, so a detector that could never fire is found: a GUI flow for the gates it can reach
    (`engine`, `lake`, `git`, `image`, `symbols`), unit checks for `tex` and `blueprint`. The app
    as shipped has no such switch.
* * {env}`IDEIL_SPAWN_LOG`
  * Test build only: a file that gets one line per program IDEiL starts (the program as started,
    a tab, its working folder), whatever `PATH` holds: the trust suites' record of every start.
* * {env}`IDEIL_BUILD_TRACE`
  * Set: log the processes a build cancellation stops.
* * {env}`IDEIL_INTERP_DEBUG`
  * Set: log the `#eval` display's work.
* * {env}`IDEIL_SPANS_CHECK`
  * `1`: check the infoview's coloured goal text against Lean's plain text and log differences.
* * {env}`IDEIL_FAULT`
  * Test build only (the editor's, and the engine program's own test build, `ideil-engine-hooks`):
    a fault to inject. `worker-hang-hello`: the engine worker hangs before it starts;
    `worker-exit-on-goals`: it exits on the first goal request; `blueprint-throws`: the blueprint
    command fails as an unforeseen error would. The app as shipped, its engine included, reads
    none of the three variables.
* * {env}`IDEIL_FAULT_HANG_MS`
  * Test build only: how long `worker-hang-hello` hangs (default 60000 ms).
* * {env}`IDEIL_WORKER_RSS_FAKE`
  * Test build only: a file whose number the watchdog reads as the worker's memory in MB.
* * {env}`IDEIL_WATCH_THEN_LINE`
  * The `ideil-engine` test tool switches to its second file only once the engine elaborates this
    line of the first.
* * {env}`IDEIL_WATCH_THEN_MS`
  * The `ideil-engine` test tool's delay between its two files.
* * {env}`IDEIL_AEGUARD_LOG`
  * The log file of a test-only library that refuses Apple Events (never part of the app).
:::
