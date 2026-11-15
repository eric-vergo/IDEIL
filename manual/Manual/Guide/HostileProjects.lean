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
{file}`lakefile.lean` to learn how to build it, and Lean runs every `#eval`, `run_cmd`,
`initialize` and elaborator of a file while it checks the file. On macOS nothing confines that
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
- no Lean engine: no file of the folder is checked, so no `#eval`, `run_cmd`, `initialize`, macro
  or plugin of the project runs, and the tabs say "Restricted mode: not checked until the folder
  is trusted";
- no program of the toolchain the folder's {file}`lean-toolchain` names, and elan is not asked
  about it;
- no git: the repository's own settings (programs it names for file monitoring, filters, text
  conversion, hooks) never come into play, because git does not run at all;
- no blueprint: the site is not built, generated, served or shown, and {cmd}[Blueprint: Create from
  Code] asks to trust the folder first;
- the project's TeX macros are not read: formulas use only the built-in ones.

You can still read, edit, save and search the folder's files, see its outline and Markdown, and
look at its images. The terminal panel opens your own shell in the folder, with IDEiL's own `lean`
and `lake` on its `PATH`, never the project's.

Restricted mode also keeps IDEiL's reading inside the folder. Its walks (the Explorer's lists for
Quick Open, Find in Files, Replace in Files, the outline of the workspace) do not follow a link that
leads out of the folder; Go to Symbol's index skips a package folder or library folder that links
out; the `.gitignore` is not followed when it is a link; an image's source record is checked
against a `manifest.json` inside the folder only; and a TeX file of a trusted blueprint is read
only from inside its blueprint folder. Files that would stall or exhaust the editor (a FIFO, a
device, a huge file, deeply nested JSON) are refused with a reason.

# What It Does Not Stop
%%%
tag := "hostile-limits"
%%%

- *Trusting a folder lets its code run as you.* IDEiL is not a sandbox: once you choose
  {menu}[Trust], Lake, Lean and git run the project's code with your permissions, as they do on
  the command line. Trusting a folder also trusts every folder inside it.
- *What you open yourself.* A file you open by name, or a link you click in the Explorer, is read,
  wherever it points. A program you type in the terminal panel runs, and your shell's own start-up
  files (and tools they load that react to a folder) apply there as anywhere else.
- *Your own commands.* git commands you run yourself in the folder use the repository's settings;
  IDEiL's own git calls, once trusted, switch off its file monitor, its filters and its text
  conversion, but that does not protect a command you type.
- *Mistakes in IDEiL.* Restricted mode is IDEiL's own rule, checked at every place where IDEiL
  starts a program and at every reader of the folder's files, and tested against a deliberately
  hostile project (below). It is not a guarantee from the operating system.

# Before You Trust a Folder
%%%
tag := "hostile-checklist"
%%%

Open it, choose {menu}[Stay restricted], and look at:

1. {file}`lakefile.lean` (or `lakefile.toml`): anything besides `package`, `lean_lib`, `lean_exe`
   and `require` lines, such as `#eval`, `script`, `post_update` or `run_io`, runs when Lake reads
   it; and the packages it `require`s, which are their own code;
2. the Lean files: `#eval`, `run_cmd`, `initialize`, `@[extern]`, `@[implemented_by]`, and any
   precompiled library in {file}`.lake`;
3. {file}`lean-toolchain`: the Lean version it names (IDEiL never installs one);
4. the repository's {file}`.git/config` and hooks, if the folder came as an archive or a copy
   rather than a fresh clone;
5. the blueprint folder's scripts and TeX files, if it has one.

Then trust it with {menu}[Trust…] in the banner or {cmd}[Workspace: Manage Trust…], or keep it
restricted: IDEiL remembers {menu}[Stay restricted] for that folder.

# How It Is Checked
%%%
tag := "hostile-tests"
%%%

Two checks keep restricted mode honest. A static gate, {file}`scripts/spawn-check.py`, names every
place in IDEiL's code that starts a process with why it may, and for each one that could run a
folder's code the trust check on its path; a new place, or a check that is removed, fails it. And a
GUI flow opens a hostile project whose lakefile, Lean file, git settings and hooks write marker
files when they run, whose blueprint and figure reach outside through inputs, links and FIFOs, and
whose files are named like command-line options: in restricted mode, on every path above and across
a restart, no marker appears, nothing outside the folder is opened or read, and none of git, Lake,
Lean or elan is called; trusted, the lakefile and the file run and nothing else does
({ref "arch-testing"}[Testing]).
