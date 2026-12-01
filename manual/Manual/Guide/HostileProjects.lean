/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Opening Projects You Did Not Write" =>
%%%
tag := "guide-hostile-projects"
file := "Opening-Projects-You-Did-Not-Write"
htmlSplit := .never
%%%

A Lean project is a program. Checking it runs its code: Lake runs the project's
{file}`lakefile.lean` to learn how to build it, and Lean runs every `#eval`, `run_cmd` and
elaborator of a file while it checks the file, the `initialize` blocks of the modules the file
imports, and the native libraries and plugins the project was built with. On macOS nothing
confines that
code: it runs as you, with access to your files and the network. So a project you download, are
sent, or check out from someone else's repository should be opened in *restricted mode* first,
and trusted only once you have looked at it. IDEiL asks the first time you open such a folder
({ref "workspace-trust"}[Workspace Trust]); this page says what each answer means.

# What Restricted Mode Stops
%%%
tag := "hostile-restricted"
%%%

While a folder is restricted, IDEiL runs nothing the folder chooses:

- no Lake: the lakefile is not elaborated, nothing is built ({menu}[Lean ▸ Build Project] says
  "Lake builds are off"), and no build starts by itself;
- no Lean engine: no file of the folder is checked, so no `#eval`, `run_cmd`, macro or elaborator
  of the project runs, no `initialize` block of a module it imports, and none of its precompiled
  libraries or plugins is loaded, neither into a worker nor into IDEiL itself; the tabs say
  "Restricted mode: not checked until the folder is trusted";
- no program of the toolchain the folder's {file}`lean-toolchain` names, and elan is not asked
  about it;
- no git: the repository's own settings (programs it names for file monitoring, filters, text
  conversion, hooks) never come into play, because git does not run at all;
- no blueprint: the site is not built, generated, served or shown, and {cmd}[Blueprint: Create from
  Code] asks to trust the folder first;
- the project's TeX macros are not read: formulas use only the built-in ones.

You can still read, edit, save and search the folder's files, see its outline and Markdown, and
look at its images. The terminal panel opens your own shell, but not in the folder: it starts in
your home folder, with a line above the prompt that says why and gives the `cd` that takes you
there, and with IDEiL's own `lean` and `lake` on its `PATH`, never the project's. (A shell prompt
that shows the git branch runs `git` in the folder it starts in, with that repository's settings,
before you type anything; so entering a restricted folder is left to you.)

Restricted mode also keeps IDEiL's reading inside the folder. Its walks (the Explorer's lists for
Quick Open, Find in Files, Replace in Files, the outline of the workspace) do not follow a link that
leads out of the folder; Go to Symbol's index skips a package folder or library folder that links
out; the `.gitignore` is not followed when it is a link; an image's source record is checked
against a `manifest.json` inside the folder only, found by the image's real path, so a link that
leads out of the folder leads no lookup out (the tab then says the manifest was not read); and
"matches its manifest" on an image tab means just that: the manifest shipped beside the image
lists it with the hash of the bytes shown and with the same source record; whoever ships the image
ships the manifest too; and a TeX file of a trusted blueprint is read
only from inside its blueprint folder. Files that would stall or exhaust the editor (a FIFO, a
device, a huge file, deeply nested JSON) are refused with a reason.

# What It Does Not Stop
%%%
tag := "hostile-limits"
%%%

- *Trusting a folder lets its code run as you.* IDEiL is not a sandbox: once you choose
  {menu}[Trust], Lake, Lean and git run the project's code with your permissions, as they do on
  the command line. Trusting a folder also trusts every folder inside it. What then runs, as the
  prompt says in short:
  - Lake elaborates the lakefile whenever IDEiL looks a file up or builds. When the project's
    dependencies were never downloaded, IDEiL runs no Lake lookup and says so ("dependencies not
    downloaded …: Build (F7) fetches them"); Build then lets Lake resolve them, which runs the
    `post_update` hooks of the project and its packages and may fetch packages from the network.
    IDEiL never asks Lake to update. A lakefile's `script`s run only when you run them.
  - Checking a file runs its `#eval`s, `run_cmd`s, macros and elaborators, and the `initialize`
    blocks of the modules it imports (a file's own `initialize` runs where the file is imported,
    not while it is checked); the project's precompiled libraries and plugins are loaded into the
    engine's worker, and into IDEiL itself only with the embedded engine, which refuses a project
    that has any.
  - IDEiL's own git calls (the status, the gutter's diff) run with the repository's file monitor,
    filters and text conversion switched off, and run no hooks. A commit, stash, add or unstage
    that you make from IDEiL is your own git command: it runs the repository's hooks, as `git` in
    a terminal does. In a repository whose own settings define a filter driver (as a large-file
    extension set up per repository does) IDEiL refuses these four with a message that names the
    drivers, and you use git in a terminal there.
- *What you open yourself.* A file you open by name, or a link you click in the Explorer, is read,
  wherever it points. A program you type in the terminal panel runs, and your shell's own start-up
  files (and tools they load that react to a folder) apply once you `cd` into the folder, as
  anywhere else.
- *Your own commands.* git commands you type in a terminal in the folder use the repository's
  settings, whatever IDEiL's own calls switch off.
- *Mistakes in IDEiL.* Restricted mode is IDEiL's own rule, held by the compiler at every place
  where IDEiL starts a program that runs a folder's code or loads its code, checked at every
  reader of the folder's files, and tested against a deliberately hostile project (below). It is
  not a guarantee from the operating system.

# Before You Trust a Folder
%%%
tag := "hostile-checklist"
%%%

Open it, choose {menu}[Stay restricted], and look at:

1. {file}`lakefile.lean` (or `lakefile.toml`): anything besides `package`, `lean_lib`, `lean_exe`
   and `require` lines, such as `#eval`, `script`, `post_update` or `run_io`, runs when Lake reads
   it; and the packages it `require`s, which are their own code;
2. the Lean files: `#eval`, `run_cmd`, `initialize`, `@[extern]`, `@[implemented_by]`, and any
   precompiled library in `.lake`;
3. {file}`lean-toolchain`: the Lean version it names (IDEiL never installs one);
4. the repository's `.git/config` and hooks, if the folder came as an archive or a copy
   rather than a fresh clone;
5. the blueprint folder's scripts and TeX files, if it has one.

Then trust it with {menu}[Trust…] in the banner or {cmd}[Workspace: Manage Trust…], or keep it
restricted: IDEiL remembers {menu}[Stay restricted] for that folder.

# How It Is Checked
%%%
tag := "hostile-tests"
%%%

Three things keep restricted mode honest.

*The compiler.* A program that runs a folder's code (the engine's worker, Lean's server, Lake, git
with the folder's settings, the site generator, the extraction) and code loaded into IDEiL (a
project's libraries and plugins) start only through functions that take a *permit*: a value that
only the trust decision can make in ordinary Lean code. A place that calls one of these functions
and whose trust check was removed has no permit to pass, and IDEiL does not compile
({api}`Ideil.Rt.Permit`).

*A check of the built program.* The type stops a start that forgot its permit; it does not stop
code that starts a program some other way. So after every build a check
({file}`LeanTests/Reach.lean`, `lake exe ideil-reach check`) reads what the compiler produced, not
the source text: on every chain of calls from a declaration of IDEiL to a process start, a load
of native code, an import of compiled modules, an elaboration or an evaluation there must be a
function that takes a permit, or one named in a list with its reason (IDEiL's own tools by full
path, your shell, the browser, the bin); the same holds for whatever makes a permit, opens a
file outside the bounded readers or lists a folder outside the one tree walk. For the C layer it
compares the symbols
every compiled file imports with a record, so a new call out of it fails until it is read and
recorded. Its self-test plants each way around it knows (a start under another name, behind an
`open`, through the runtime's own symbols, kept in a table; `forkpty`, a class looked up by name,
a raw system call) and requires each to be reported. It cannot see what a function that holds a
permit does with it, whether a function on its list is safe for every argument, an effect
reached through something on none of its lists, a name put together while the program runs, or
code IDEiL does not build itself (Lean's runtime, the system's libraries);
{file}`docs/SECURITY.md` (row S-33) lists these
limits.

*A hostile project.* A GUI flow opens a project whose lakefile, Lean files, git settings and
hooks write marker files when they run, whose blueprint and figure reach outside through inputs,
links and FIFOs, whose files are named like command-line options, and one of whose folders names
another toolchain. In restricted mode, on every path above and across a restart, no marker
appears, nothing outside the folder is opened or read, IDEiL's own record of every program it
starts (by the path it started) names no git, Lake, Lean, elan or engine worker, and the terminal's
shell is outside the folder; trusted, the lakefile and the file run and nothing else does. The
flow then checks its own detectors: it opens the project restricted again with one gate left open
by a switch that exists in the test build only (the engine and Lake's lookup, the build, git, the
image manifest, the symbol index), and requires the detector of that gate to fire; for the three
gates that let a program run, the flow waits for the marker that program writes, so a slow
machine cannot end the run first. The two remaining gates are opened the same way by unit
checks, because the flow cannot reach them: the TeX macros (nothing asks for them in a restricted
folder) and the site generator with the extraction (the hostile project has no build for them to
read), which the compiler holds as well ({ref "arch-testing"}[Testing]).
