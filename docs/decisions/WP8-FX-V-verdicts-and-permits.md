# WP8-FX-V: what "checked" may mean, and a trust gate held by a type

The independent review of the code that decides when a file is shown as checked, and of the trust
gate, found that both rested on the absence of bad news: a file read as checked while its worker
was dead, after an import was rebuilt, or with an unsaved forgery in it; the trust gate was a
script that matched words and passed with checks removed. Two rules replace that.

## 1. A positive mark is a statement, never an inference

**"Checked" is a positive statement from a running engine about a named version of the text and a
named set of inputs.**

- **The engine says "finished".** `Engine.EngineStatus.finished : Option Nat` is the version the
  engine states as finished. The embedded engine sets it at the end of a reporter that walked the
  whole tree of that version; the supervised engine keeps what its live worker pushed for the
  version it was last given and clears it on every mutation, start, kill and end of the worker; the
  external engine derives it from the server's progress or answer for the current version. The
  bridge reports a document ready only on it. A silent engine (a worker whose output ended and
  whose exit is not reported yet, a worker just started) is busy, not idle; the automatic restart
  is armed again only by a stated finish, so a worker that dies every time is restarted once and
  then shown stopped.
- **The report names the text.** `EngineUpdate.gen` is the text generation the bridge last handed
  to the engine; the reducer records `ready`, a replay's verdict and a re-check's verdict only
  with it (`DocVerdict.record`), never stamped with whatever the text is when the report arrives.
  The generation moves inside the one function that changes a tab's lines
  (`EditorDoc.withText`), so no caller can forget it.
- **The inputs are confirmed.** The engine lists the `.olean` files its header imported outside the
  toolchain's own library, with modification time and size (`Engine.inputs`, one `stat` per file in
  the engine's process). The bridge asks once before it reports ready, then every two seconds for
  the shown document, one kept engine of a hidden tab per round, and every engine when a build
  ends. A changed file restarts the shown document's engine and marks a hidden one as no longer
  confirmed, with a restart for when its tab is shown. A file written while or after the import
  ran counts as changed. Every restart forgets the kernel and re-check verdicts of the run before.

Alternatives weighed for the inputs: a counter bumped when IDEiL's own build ends (cheap, but
blind to a build in a terminal, which is what the reviewer did); a hash of the import closure's
contents (exact, but reads gigabytes for a Mathlib file); a file-system watcher on the build
folders (events can be lost, and Lake writes thousands of files per build). Modification time and
size of exactly the files Lean loaded is what Lake's own traces rest on.

**Not detected, on purpose:** an imported source file edited but not rebuilt. Lean itself would
still import the old `.olean`, so the mark keeps saying what Lean would say. **Not detected, a
limit:** on the external engine (a project on another toolchain) the imports are not listed; its
documents are checked again when a build IDEiL started ends, and a build made outside IDEiL is not
noticed there. The toolchain's own library is assumed not to change under a running IDEiL.

### The positive mark, and the mark that is not one

| State | Tab | Meaning |
|---|---|---|
| `passed route` | `✓✓`, success colour (`check-all`): the only tick | finished for this text and confirmed inputs, no errors or warnings, the buffer saved, and this same text re-checked and accepted by an independent check of the file with everything it uses (the verified re-check) |
| `replayed n` | `K+`, a ring, dimmed: not a tick | the same statement of the engine, and lean4lean replayed the file's own `n` declarations and accepted them; constants taken from imported modules are taken as given (`FX-ACC8-permits-and-project-settings.md` §4) |
| `elaborated why` | `–`, dimmed (`dash`): not a tick | the same statement of the engine: Lean's elaborator reported no errors or warnings, and no independent check of this text: unsaved changes, the re-check switched off, no checker on this route, not run yet, the text changed since |

Lean's inline kernel is what `set_option debug.skipKernelTC` in a file turns off, so `elaborated`
claims no kernel verdict, and none of its words say kernel, accepted, verified or proved. It
reports the absence of bad news from the elaborator, which the rule above gives no positive
mark: it is a dash (`WP8-FX-V2-replay-and-marks.md` §2 has the argument). The gutter follows:
`✓✓` in the success colour only for a declaration an independent check accepted in this version
(a single tick where the gutter is narrow), a dimmed dash for one that only elaborated, and no
positive mark at all on any declaration of a file the re-check rejected (which declaration
depends on the rejected constant is not known). `unconfirmed why` (`?`) is a check that is no
longer confirmed: an import rebuilt, a hidden tab's worker silent, no engine kept for a hidden
tab; a text changed since its check on a hidden tab is `Δ`. With Lean's own kernel switched off
(`IDEIL_KERNEL=skip`) the mark follows what was checked: `✓✓` once the re-check accepted the
saved text, `K-` until then.

A finished check of a file Lake gave no answer for (so that its engine ran without the project's
options) is neither: `L?`, no dash and no tick anywhere
(`FX-ACC8-permits-and-project-settings.md` §2). The gutter's tick is shown only while the engine
item is `ready` for the text's current generation.

Default taken, pending the owner's review: the engine item's idle mark is the word `idle`.

## 2. The trust gate is a type

A process that runs a folder's code, and code loaded into a process of IDEiL, start only through
`Ideil.Rt.Permit` (`Permit.spawn`, `Permit.run`, `Permit.loadDynlib`, `Permit.loadPlugin`). Each
takes a `Permit e`, a value whose constructor is private to that module and that only
`Permit.ask` makes, by asking the process's one trust decision (`Ideil.Project.Trust.decide`,
installed once as the program starts; a second installation throws). A start site whose trust
check was removed has no permit to pass and does not compile.

By type: the engine's worker and `lean --server` (`gate : IO (Permit .engine)`, asked before
every start), the built-in engine (`Embedded.create` takes the permit; a project's libraries and
plugins load through it), Lake's lookups (`lake setup-file`, `lake env`), `lake build` and the
blueprint builds, git with the folder's configuration (every function of `Ideil.Project.Git`), the
site generator and the extraction worker.

By listing (`scripts/spawn-check.py`): the ungated primitives, renamed so that their names are
their own (`spawnUngated`, `runUngated`) and found in any spelling, each use held to a named
declaration (IDEiL's own tools by full path, the user's shell, URL opener and bin); Lean's own
`IO.Process` starts; raw code loading; the two other makers of a permit (the trust decision's
installation, and `Permit.ofInvocation` for the engine program itself: a worker started by a
supervisor that held the permit, and a file named on `ideil-engine`'s command line); the test
build's one-gate-open switch; and in C every occurrence of a start or load function's name,
counted per function, so a function pointer is seen. `--selftest` plants what is caught as text,
`--plants` what the compiler refuses.

Alternatives weighed: keeping the word list and adding words (it stays forgeable by a local
variable of the right name); asking the trust decision inside each primitive start with no
parameter (unforgeable too, but the caller's check then decides nothing and its removal shows
nowhere); a permit that is consumed by one start (linearity is not expressible, and a start site
asks for a new one before every start anyway).

## 3. Smaller decisions

- **A restricted folder's terminal starts in the user's home folder**, with one line above the
  prompt that says why and gives the `cd`. A prompt that shows the git branch runs `git` with the
  repository's settings before the user types anything. The alternative (start in the folder and
  say so) leaves the common case open. Default taken, pending the owner's review.
- **The user's own commit, stash, add and reset from IDEiL** run the repository's hooks, as `git`
  in a terminal does, in a trusted folder only. In a repository whose own configuration defines a
  filter driver (git-lfs style) they are refused with a message that names the drivers: running
  them with the drivers off would store other contents than the repository means, and running
  the drivers would run a program the repository's configuration names on every file. Default
  taken, pending the owner's review (the alternative: run the drivers in a trusted folder and say
  so in the prompt).
- **The worker is found beside IDEiL**; the `PATH` fallback is the test build's only.
- **A Lake lookup ends when trust is taken back**: every quarter of a second it asks its permit
  whether it still stands (`Permit.stillHeld`: a permit of the trust decision asks the decision
  again; one of the engine program's own invocation stands while the process runs) and kills its
  process tree on a refusal, which it reports as that and never as a timeout
  (`FX-ACC8-permits-and-project-settings.md` §1).
