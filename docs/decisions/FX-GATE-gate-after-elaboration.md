# FX-GATE: the trust gate is checked on the built program

An independent review showed that the static gate behind "nothing starts a process or loads code around
the permit" could be passed with starts it did not see: it read source text, and a second binding of a C
symbol, a name in guillemets, a bare name inside the primitive's namespace, an `open` on another line, the
runtime's symbols bound directly, an import with initializers on, and in C `forkpty`, `execvP`, `wordexp`,
a class found by name and a raw `syscall` all went through. This record gives what replaced it and the
other choices of the batch. It extends `WP8-FX-V-verdicts-and-permits.md` §2 and
`FX-ACC8-permits-and-project-settings.md` §1.

## 1. One gate, after elaboration (`lake exe ideil-reach`)

**What it reads.** The environment `lake build` wrote for every module under `Ideil/` and `IdeilGui/` and
for each program root (imported without running an initializer), and the objects built from `c/`. In the
environment a reference is a reference whatever its spelling.

**What "through a permit" means.** For each class of effect a set of *primitives* is fixed: constants of
the toolchain or of IDEiL through which the effect happens (by name, or by the C symbol an `@[extern]`
binds, so a second binding of the same symbol is a primitive too). A declaration *reaches* a primitive
when a chain of references leads from it to one; the references are those of a constant's value and type,
the function an `@[implemented_by]` names, a `@[csimp]` replacement and the unsafe twin the compiler takes
for a `partial def`. Every declaration outside the toolchain's library that reaches a primitive must be

- a **gate**: a declaration with a parameter of type `Ideil.Rt.Permit` (nothing is followed beyond it:
  its caller must hand it a permit, and the makers of a permit are a class of their own, `mint`), or
- **listed** in `LeanTests/Reach/Allow.lean` with a kind and a reason: *sealed* kinds (IDEiL's own tool
  by full path, the user's own action, a bounded reader, the one walk, a build-time step, a test hook)
  stop the search there; *open* kinds (`primitive`, `inner`) only allow the declaration itself, and
  whatever refers to it is checked in turn.

So on every chain from a declaration of IDEiL to a primitive there is a gate or a sealed declaration, or
every declaration on the chain is listed. A declaration is the outermost one whose source range holds the
constant, so a `where` helper belongs to its parent, and a declaration written under the name of a listed
one's helper does not.

**The classes.** `start` (Lean's process start, IDEiL's two C starts), `load` (dynamic libraries and
plugins), `import` (compiled modules, initializers), `elab` (the entry points of elaboration, named one by
one), `eval` (the evaluator), `read` (file opens: the bounded readers are sealed, the toolchain's writers
are cut), `list` (folder listings: the one walk is sealed, a listing named as flat may not be recursive),
`mint` (the two other makers of a permit, the constructor, `unsafeCast`, `sorryAx`; direct references
only), `hole` (the test build's gate switch). Beside them: every `@[extern]` must bind a symbol an object
of `c/` defines, every `@[export]` and every axiom is listed.

**C and Objective-C.** The symbols each object imports and defines are recorded in
`scripts/c-symbols.txt` and compared at every run; an Objective-C message is sent through a stub named
after its selector, so the selectors are in the record too. An import that starts a process, looks code up
by name, opens a file or lists a folder needs a reason; string constants are scanned for the names a
lookup would be given; a system-call instruction in an object fails.

**What a non-author re-check added.** A permit could be made in unsafe code from the compiler's
erased-proof constant, or returned by a C function bound under a permit's type: the `mint` class now lists
`lcProof`, `lcAny`, `lcUnreachable` and the trust mode's override, and any declaration that returns a
permit and is unsafe, opaque, bound to C or replaced when compiled is reported. Three declarations that
take the program or the folder from their caller were listed as sealed; they are open now, and the
callers that fix the argument are the sealed ones. An object's code must lie in its text section alone,
so the scan for system-call instructions reads all of it.

**What it does not establish** (said where the gate is described: `Ideil/Rt/Permit.lean`,
`LeanTests/Reach/Rules.lean`, `LeanTests/Reach/CObjects.lean`, `docs/SECURITY.md` S-33, the manual):
that a function which takes a permit uses it, and for the folder and effect it was asked for; that a
declaration listed as sealed is safe for every argument (the reviewer's reading, recorded as its reason);
an effect reached through a constant on none of the lists of primitives; what happens to
a function value after it is handed on (the mention is checked, not the later call); calls the toolchain
makes through tables (which is why elaboration's entry points are primitives by name, a list that can
miss one); in C, which function of an object uses an import, a name built at run time and passed to an
import the object is already allowed, instruction bytes kept as data, and code not built from `c/`.

**Alternatives weighed.**

- *Keeping the text scripts and adding spellings.* Each addition closes one spelling; the review's list
  shows there is always another.
- *A linter that runs while each module is elaborated.* It would see the same references, but only in
  modules that import it, and a module that does not import it is exactly the case to catch.
- *Requiring the trust decision inside each primitive* (no listing at all). The start of IDEiL's own
  tools would then need a second, ungated primitive, and the question returns for it.
- *Reading the compiled objects of the Lean modules too.* The compiler turns an `@[extern]` into a call of
  its symbol, so the environment's list of bindings says the same; not built.
- *One list of harmless C symbols and a short list of sensitive ones.* Shorter, but a file's whole import
  list is what a reviewer wants to see change, so the record is per object.

**The text scripts are removed** (`spawn-check.py`, `open-check.py`, `walk-check.py`): their Lean halves
are subsumed, their plants are in the self-test (which reports every one of them, and the review's), the
compiler-refusal plants are `ideil-reach plants`, and the manual's process picture reads the lists. What
they had and the gate has not: a count of names per C function, which the per-object record replaces
(every file of `c/` is under 100 lines).

## 2. The engine program has a test build

The fault variables (`IDEIL_FAULT`, `IDEIL_FAULT_HANG_MS`, `IDEIL_WORKER_RSS_FAKE`) were read by the
shipped engine. They are test hooks now, and the engine program has two roots over one module
(`EngineMain.lean`, `engineMain`): `EngineProductMain.lean` (`ideil-engine`, shipped, and the worker every
build starts) and `EngineTestMain.lean` (`ideil-engine-hooks`, never bundled). The suites run the second
only where the engine itself must honour a hook. Alternative: stand-in worker scripts in place of the
faults; the supervisor in those tests is the engine's own command line, which as the product reads no
hook that could name a stand-in.

`scripts/product-check.sh` derives what a product may name from the manual's environment page: every
`IDEIL_` name in the product's sources (`names`) and binaries (`static`) must be documented there and must
not be a hook's.

## 3. The trust store moves with the settings folder

The sentence "no setting of the environment can name a file that trusts every folder" was false:
`IDEIL_HOME`, `IDEIL_CONFIG` and `HOME` move the whole settings folder and its `trust` file with it.
**Chosen: say exactly what holds** (no variable names a trust file by itself, none switches trust off;
the store is the settings folder's), in the module, the theorem's docstring, the environment page and
`docs/SECURITY.md`.

The stricter behaviour (a trust store at a fixed place whatever the environment says) was weighed and
not taken: `IDEIL_HOME` is a documented way to keep IDEiL's settings elsewhere, and the trust records are
settings; a store that ignored it would have to ignore `HOME` as well to mean anything, that is, take the
account's home from the system; and every isolated run of the product (the acceptance's launch of the
bundle under a scratch home) would then read, and on **Trust** write, the owner's real trust file. A
process that sets the environment of a launch is the same user, which is no boundary.

## 4. A second checker's verdict comes from the build's checker only

`LEAN_SYSROOT` decides which folder is IDEiL's toolchain, and with it which `con-leche` and `leanchecker`
run. **Chosen:** the build records the size and SHA-256 of both programs (`Ideil.Kernel.checkerPins`, as
the runtime libraries are pinned), and no verdict is taken from a program that differs: the outcome is
`unavailable` with the reason, which the editor shows as "no second checker" and never as a tick.
Alternatives: naming the checker's path in the hover (the tick would still be given by an unknown
program); comparing version strings (a string the folder's owner writes). A toolchain of the same release
installed elsewhere has the same programs and passes.

## 5. Smaller choices

- **The hostile flow's detectors wait for their evidence.** The engine, build and git gates have flows of
  their own that wait for the marker file or the logged call instead of a fixed time; a loaded machine
  ended the run before Lake had elaborated the lakefile. The TeX and blueprint gates are opened by unit
  checks, and the manual says so.
- **`ideil-engine`'s folder commands** report a failure as a query does: one `engine failure:` line, exit
  status 2.

## Defaults taken, pending the owner's review

1. The text gates are removed, not kept as a fast first look.
2. The trust store keeps moving with `IDEIL_HOME` (§3); the stricter variant is described above.
3. A toolchain whose checker programs differ from the build's gives no second-checker verdict at all (§4),
   also for a self-built Lean of the same version.
4. The test build of the engine is named `ideil-engine-hooks`.
5. The reach gate also covers the packages linked into the programs (LeAnTeX, PILean, lean4lean): their
   file readers and lean4lean's replay entries are listed as unused by IDEiL, and two axioms of lean4lean
   are listed.
