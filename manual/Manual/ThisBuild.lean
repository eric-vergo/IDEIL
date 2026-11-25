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

`Contents/Resources/BUILD-OUTPUTS.json` records the hash of every file of the app (the programs
with their signature and identity left out, so a rebuild from the same inputs gives the same
hashes). The app checks itself against it: {ref "verify-this-build"}[Verify This Build].

The *Source* links of this manual point at the commit named above, in the source repository, when
the app was built from a clean checkout; a build with uncommitted changes links the `main` branch,
as a manual built outside the app does.

# Verify This Build
%%%
tag := "verify-this-build"
%%%

{menu}[Help ▸ Verify This Build] ({cmd}[Help: Verify This Build], in the app and in the terminal
editor) checks the app you are running against the two records written into it when it was put
together, and shows the result in a dialog. It reads only the app (and the terminal editor beside
it): it needs no network and no settings folder. The check runs beside the editor: the dialog shows
how many files and megabytes it has read, and {kbd}[Esc] or *Cancel* stops it. An app with the
Language Reference and the manual (about 2,200 files and 900 MB with the terminal editor) takes
one or two seconds.

The report has one line per group of files, each saying *matches*, *differs* or *absent*, and,
under a group that differs, the first file that does and what is wrong with it (*changed*,
*missing from the app*, *not in BUILD-OUTPUTS.json*, *a symbolic link (not followed)*):

* *Source*: the source the app ships (`Contents/Resources/src`). Its list, `src/MANIFEST`, hashes
  to what `BUILD-INPUTS.json` records and to the identity's *source*, and every file it lists has
  its recorded hash and size;
* *Build record*: `BUILD-INPUTS.json` hashes to what `BUILD-OUTPUTS.json` records and to the
  identity's *inputs*; the line says whether it is the product or the test build and its commit;
* *Programs*: the app's programs and libraries, each hashed with its signature cut off and its
  identity reset, so a re-signed or restamped program still matches;
* *Other files*: everything else in the app (the fonts, the icons, the licences, the Lean Language
  Reference);
* *Manual*: this manual's pages, recorded as one hash of all of them (so a changed page is
  reported, but not by name);
* *Terminal editor*: `ideil` beside the app, when it is there (*absent* is not a difference: an
  app copied without it is still whole). It is hashed like the programs, and three things the
  normalisation leaves out are checked as well: its identity slot holds exactly the app's identity,
  nothing follows its code signature, and `codesign --verify --strict` accepts it; the line then
  reads `ideil beside the app, its signature valid`;
* *Signature*: `codesign --verify --deep --strict` accepts the app.

The Lean toolchain is not part of the app: the engine's worker runs on the toolchain's own runtime
libraries, and the engine checks them against the hashes recorded when IDEiL was built each time it
starts ({ref "arch-engine-shared-runtime"}[The Shared-Runtime Worker]). The report says so in its
last lines.

What a match proves, in the report's own words: "It finds damage and any change made without
signing again; the signature is ad hoc, so someone who can change the app and sign it again can
make it match." A match says that the app is the one the records describe and that nothing was
damaged or changed without signing again; it does not say who built it, since an ad-hoc signature
names no signer. When a group could not be checked on this Mac (no `codesign`), the verdict says
"matches in
what was checked; not checked here:" with the group's name, and the message line "1 not checked,
the rest matches": a plain "matches" is only said when every group was checked.

In the app the dialog keeps the groups' table in columns and scrolls when the report is longer than
the window. `ideil --verify-build` prints the same report (the terminal editor checks the app beside
it, or the app you name: `ideil --verify-build /Applications/IDEiL.app`) and exits with 0 when the
app matches, 1 otherwise. The path may be `IDEiL.app/`, `IDEiL.app/.`, `.` inside the app, or a
symbolic link to the app: the app checked is its real path, named on the report's `App:` line, and
the terminal editor is looked for beside it. Every character of the report is printed as the
terminal editor shows it (control characters as their pictures), so a file name in the app cannot
move the cursor or retitle the terminal. A failure while reading (a folder that cannot be listed)
is reported as "This build could not be verified: <reason>" with exit status 1, in the dialog the
same way. The records are read as untrusted input: a damaged record is reported as such, with the
rule it breaks; a path in it that would leave the app is refused; and no symbolic link in the app
is followed.

From a checkout, `python3 -I scripts/build-manifest.py check IDEiL.app` (the script that writes
the records) checks an app the same way, the terminal editor's three checks included, and `bash
scripts/identity.sh verify IDEiL.app/Contents/Resources/src` checks the shipped source alone. `bash
tests/build/rebuild-compare.sh` builds every shipped program from the same commit in a second
folder, under a scratch home, the generator's library `libideil_vbp.dylib` included
(`--no-generator` leaves it out), and compares them with the checkout's own build after the same
normalisation: the builds do not depend on the folder or the account they were made in.
