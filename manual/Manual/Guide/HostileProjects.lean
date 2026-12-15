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

A Lean project is a program. When Lean and Lake check a project, they run its code:

* Lake runs the {file}`lakefile.lean` of the project to learn how to build it.
* While Lean checks a file, it runs each `#eval`, `run_cmd` and elaborator of that file.
* Lean also runs the `initialize` blocks of the modules that the file imports, and the native
  libraries and plugins that the project was built with.

On macOS, nothing confines that code. It runs as you, with access to your files and to the
network. Thus, open these projects in *restricted mode* first:

* a project that you download
* a project that someone sends to you
* a project that you check out from the repository of another person.

Trust such a project only after you examined it. IDEiL asks you the first time that you open such a
folder ({ref "workspace-trust"}[Workspace Trust]). This page tells you what each answer means.

# What Restricted Mode Stops
%%%
tag := "hostile-restricted"
%%%

While a folder is restricted, IDEiL runs nothing that the folder selects:

- No Lake. IDEiL does not elaborate the lakefile and builds nothing ({menu}[Lean ▸ Build Project]
  says "Lake builds are off"). No build starts automatically.
- No Lean engine. IDEiL checks no file of the folder. Thus no `#eval`, `run_cmd`, macro or
  elaborator of the project runs, and no `initialize` block of a module that it imports runs.
  IDEiL loads none of its precompiled libraries or plugins, into a worker or into IDEiL itself.
  The tabs say "Restricted mode: not checked until the folder is trusted".
- No program of the toolchain that the {file}`lean-toolchain` of the folder names. IDEiL does not
  ask elan about this toolchain.
- No git. The settings of the repository itself have no effect, because git does not run at all.
  These settings include programs for file monitoring, filters, text conversion and hooks.
- No blueprint. IDEiL does not build, generate, serve or show the site.
  {cmd}[Blueprint: Create from Code] asks you to trust the folder first.
- IDEiL does not read the TeX macros of the project. Formulas use only the built-in macros.

You can still read, edit, save and search the files of the folder. You can see its outline, its
Markdown and its images. The terminal panel opens your own shell, but not in the folder. The shell
starts in your home folder.

A line above the prompt gives the reason and the `cd` command to the folder. A control character in
the name of the folder shows as its picture, for example `␛`. A character that changes the direction
of the text, or that you cannot see, shows as its marker. Thus the name of a folder cannot clear the
screen, write a line of its own or send keys to the shell. The `PATH` of the shell has the `lean`
and `lake` of IDEiL, never those of the project. (A shell prompt that shows the git branch runs
`git` in its start folder, with the settings of that repository, before you type. Thus IDEiL lets
you decide when to go into a restricted folder.)

Restricted mode also keeps the reads of IDEiL in the folder:

- The walks of IDEiL do not follow a link that goes out of the folder. These walks make the
  Explorer lists for Quick Open, Find in Files, Replace in Files and the outline of the workspace.
- The index of Go to Symbol skips a package folder or a library folder that links out.
- IDEiL does not follow the `.gitignore` if it is a link.
- IDEiL checks the source record of an image only against a `manifest.json` in the folder. It
  finds the manifest by the real path of the image. Thus a link that goes out of the folder does
  not cause a lookup out of the folder. The tab then says that IDEiL did not read the manifest.
- On an image tab, "matches its manifest" means only this. The manifest next to the image lists
  the image with the hash of the bytes shown, and with the same source record. The supplier of the
  image also supplies the manifest.
- IDEiL reads a TeX file of a trusted blueprint only from its blueprint folder.

IDEiL refuses files that can stall or exhaust the editor, and it gives a reason. Examples are a
FIFO, a device, a very large file or deeply nested JSON.

# What It Does Not Stop
%%%
tag := "hostile-limits"
%%%

- *When you trust a folder, its code runs as you.* IDEiL is not a sandbox. After you select
  {menu}[Trust], Lake, Lean and git run the code of the project with your permissions, as they do
  on the command line. When you trust a folder, you also trust each folder in it. The prompt gives
  a short form of this list of what then runs:
  - Lake elaborates the lakefile each time that IDEiL does a lookup of a file or builds. If the
    dependencies of the project were never downloaded, IDEiL runs no Lake lookup and tells you
    ("dependencies not downloaded …: Build (F7) fetches them"). Build then lets Lake resolve the
    dependencies. This runs the `post_update` hooks of the project and its packages. It can also
    download packages from the network. IDEiL never asks Lake to update. The `script`s of a
    lakefile run only when you run them.
  - When Lean checks a file, it runs the `#eval`s, `run_cmd`s, macros and elaborators of the file.
    It also runs the `initialize` blocks of the modules that the file imports.

    A file's own `initialize` runs where another file imports it, not while Lean checks it.
    IDEiL loads the precompiled libraries and plugins of the project into the worker of the engine.
    It loads them into IDEiL itself only with the embedded engine, which refuses a project that has
    such libraries or plugins.
  - The git calls of IDEiL itself (the status, the diff in the gutter) set some settings of the
    repository to off. These are the file monitor, the filters and the text conversion. They run no
    hooks. A commit, stash, add or unstage that you do from IDEiL is your own git command. It runs
    the hooks of the repository, as `git` in a terminal does.

     Some repositories define a filter driver in their own
    settings (for example, a large-file extension that is set for each repository). In such a
    repository, IDEiL refuses these four commands with a message that names the drivers. Use git in
    a terminal there.
- *What you open yourself.* IDEiL reads a file that you open by name, or a link that you click in
  the Explorer, wherever it points. A program that you type in the terminal panel runs. After you
  `cd` into the folder, the startup files of your shell apply, as in all other folders. This
  includes the tools that they load that react to a folder.
- *Your own commands.* The git commands that you type in a terminal in the folder use the
  settings of the repository. The git calls of IDEiL set these settings to off only for themselves.
- *Mistakes in IDEiL.* Restricted mode is a rule of IDEiL itself. The compiler holds it at each
  place where IDEiL starts a program that runs the code of a folder or loads its code. A check
  examines each reader of the files of the folder. A deliberately hostile project tests it (see
  below). It is not a guarantee from the operating system.

# Before You Trust a Folder
%%%
tag := "hostile-checklist"
%%%

Open the folder and select {menu}[Stay restricted]. Then examine these items:

1. {file}`lakefile.lean` (or `lakefile.toml`). Anything other than `package`, `lean_lib`,
   `lean_exe` and `require` lines runs when Lake reads it. Examples are `#eval`, `script`,
   `post_update` and `run_io`. Also examine the packages that it `require`s, which are their own
   code.
2. The Lean files: `#eval`, `run_cmd`, `initialize`, `@[extern]`, `@[implemented_by]`, and all
   precompiled libraries in `.lake`.
3. {file}`lean-toolchain`: the Lean version that it names (IDEiL never installs one).
4. The `.git/config` and the hooks of the repository. Examine them if the folder came as an
   archive or a copy and not as a fresh clone.
5. The scripts and TeX files of the blueprint folder, if there is one.

Then trust the folder with {menu}[Trust…] in the banner or with {cmd}[Workspace: Manage Trust…].
Or keep it restricted. IDEiL keeps your {menu}[Stay restricted] choice for that folder.

# How It Is Checked
%%%
tag := "hostile-tests"
%%%

Three things make sure that restricted mode does what it says.

*The compiler.* Some programs run the code of a folder. These programs are the worker of the engine,
the server of Lean, Lake, and git with the settings of the folder. The site generator and the
extraction are also such programs. Some code loads into IDEiL: the libraries and plugins of a
project.

These programs and this code start only through functions that take a *permit*. In ordinary Lean
code, only the trust decision can make a permit. If someone removes the trust check at a place that
calls one of these functions, that place has no permit to give. IDEiL then does not compile
({api}`Ideil.Rt.Permit`).

*A check of the built program.* The type stops a start that has no permit. But it does not stop
code that starts a program in a different way. Thus, after each build, a check reads what the
compiler made, not the source text ({file}`LeanTests/Reach.lean`, `lake exe ideil-reach check`).
The check examines each chain of calls from a declaration of IDEiL to one of these effects:

* the start of a process
* a load of native code
* an import of compiled modules
* an elaboration or an evaluation.

On each such chain, there must be a function that takes a permit, or a function in a list with its
reason. The list names the tools of IDEiL itself by full path, your shell, the browser and the
bin. The same rule applies to these effects:

* the code that makes a permit
* a file open outside the bounded readers
* a folder listing outside the one tree walk.

For the C layer, the check compares the symbols that each compiled file imports with a record.
Thus a new call out of the C layer fails until a person reads it and records it.

The self-test of the check plants each bypass that it knows. For each, the self-test must get a
report from the check. These are the bypasses:

* a start under a different name
* a start behind an `open`
* a start through the symbols of the runtime
* a start kept in a table
* `forkpty`
* a class found by name
* a raw system call.

The check cannot see these things:

* what a function that holds a permit does with it
* if a function on its list is safe for each argument
* an effect that the program reaches through something on none of its lists
* a name that the program makes while it runs
* code that IDEiL does not build itself (the runtime of Lean, the libraries of the system).

{file}`docs/SECURITY.md` (row S-33) lists these limits.

*A hostile project.* A GUI flow opens a test project with these properties:

* Its lakefile, Lean files, git settings and hooks write marker files when they run.
* Its blueprint and figure try to reach outside through inputs, links and FIFOs.
* Its files have names like command-line options.
* One of its folders names a different toolchain.

In restricted mode, on each path above and also after a restart, these results must be true:

* No marker comes into view.
* IDEiL opens or reads nothing outside the folder.
* The record of IDEiL of each program that it starts (by the path that it started) names no git,
  Lake, Lean, elan or engine worker.
* The shell of the terminal is outside the folder.

When the folder is trusted, the lakefile and the file run, and nothing else runs.

The flow then checks its own detectors. It opens the project in restricted mode again, with one
gate left open by a switch that exists only in the test build. The gates are the engine and the
lookup of Lake, the build, git, the image manifest and the symbol index. For each gate, the
detector of that gate must fire. For the three gates that let a program run, the
flow waits for the marker that the program writes. Thus a slow machine cannot end the run first.

Unit checks open the two other gates in the same way, because the flow cannot reach them:

* the TeX macros (in a restricted folder, nothing asks for them)
* the site generator with the extraction (the hostile project has no build for them to read).

The compiler also holds the gate of the site generator and the extraction
({ref "arch-testing"}[Testing]).
