/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "This Build" =>
%%%
tag := "this-build"
htmlSplit := .never
%%%

The build of IDEiL this manual belongs to:

{buildIdentity}

One line names the build, and the same line is in every place that belongs to it, so that the
app, its manual and its source can always be matched to each other:

* `IDEiL --version` (the app's executable, `IDEiL.app/Contents/MacOS/IDEiL`), `ideil-engine
  --version` beside it, and `ideil --version` of the terminal editor built with the app;
* the About panel ({menu}[IDEiL ▸ About IDEiL]) and the key `IDEiLBuildIdentity` of the app's
  `Info.plist`;
* the foot of every page of this manual;
* the first line of `Contents/Resources/src/MANIFEST`, the list of the source files the app
  ships ({ref "own-source"}[Reading IDEiL's Own Source]).

The line reads `<version> (commit <c>, source <s>, inputs <i>, Lean <l>, <date>)`:

* *version*: IDEiL's version number;
* *commit*: the first twelve digits of the git commit the app was built from, followed by
  `-dirty` when files of that commit had been changed;
* *source*: the first twelve digits of the SHA-256 hash of the source manifest, so two builds with
  the same *source* were made from exactly the same files, committed or not;
* *inputs*: the first twelve digits of the SHA-256 hash of `Contents/Resources/BUILD-INPUTS.json`,
  the record of everything that went into the build besides the source: whether it is the product
  or the test build, the Lean toolchain, the vendored libraries, raylib, the compilers, the SDK
  and the build settings;
* *Lean*: the Lean toolchain the app was built with (and needs in `~/.elan`);
* *date*: the day the app was put together (UTC).

A build that was not made into an app (a binary run from a checkout) says *development build, not
stamped* instead: the identity is written into the app's copies of the programs when the app is
assembled, never into the build itself, so building from the same sources always gives the same
programs.

To check an app against its own source, run `bash scripts/identity.sh verify
IDEiL.app/Contents/Resources/src` in a checkout: it recomputes every file's hash and prints the
identity when they all match. `Contents/Resources/BUILD-OUTPUTS.json` records the hash of every
file of the app (the programs with their signature and identity left out, so a rebuild from the
same inputs gives the same hashes); `python3 -I scripts/build-manifest.py check IDEiL.app` checks an
app against it.

The *Source* links of this manual point at the commit named above, in the source repository, when
the app was built from a clean checkout; a build with uncommitted changes links the `main` branch,
as a manual built outside the app does.
