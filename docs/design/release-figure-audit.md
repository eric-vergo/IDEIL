# The figure audit in a release

A release is to run PILean's audit program (`pilean-audit`) itself, in its trusted phase, on the compiled
files of the build that it ships, and to compare the audit's result with the commit's records, with the
site's manifest of figures and with the pages of the bundled manual. This note states what of that is in
the tree, what is designed and not built, and why.

Read at: PILean `3a9dc3c03732ea40804145aa5b6160b773f49007` (the revision that IDEiL's manifests pin;
https://github.com/eric-vergo/PILean) and PILean's `main` at `b8351d1fd0737e7b6d6dc3e7dbb820fb1d7489fe`
for the form of the newer audit's first line; Lean 4.36.0; macOS on an M2 Ultra.

## What is built, and what is not

**Built** (and run by the gates, not by a release):

- `scripts/release-data.py figures`: the comparison of an audit's output with the records, the manifest and
  the pages ("The comparison" below).
- `scripts/release-data.py audit-libs`: the folders of compiled files that the audit reads, put together
  from a sealed build and from the take of phase A's copies ("The folders" below).
- Their plants: `release-data.py selftest` (`figures_selftest`) and `tests/build/release_figures.sh` on the
  fixture `tests/fixtures/release-figures`.

**Not built.** A release does not build `pilean-audit`, does not run it, and calls neither command. The
sealed build has no step for the audit, `SEAL` has no line for it, `scripts/trusted-base.txt` and
`scripts/dependency-pins.txt` have no line for it, phase A writes no copies of compiled files, the release
keeps no audit output and `BUILD-INPUTS.json` has no digest of one. Everything under "The design of the
build step" is a design.

**What a release does today**, unchanged: its manual is built in phase A's sandbox, where the audit cannot
start; `scripts/docs-build.sh --audit-record-in-sandbox` compares the site's manifest of figures and the
figure blocks of the pages with the tracked record `manual/figure-audit.txt`, and the release prints

```
   figures: audit not run in this build; compared with manual/figure-audit.txt <SHA-256>
```

A wrong record then gives wrong labels in a release (`docs/proved/FIGURES.md`, "The labels and the audit").

**Why the build step waits.** PILean's document says of the audit at the pinned revision
(`pilean:docs/TRUST.md` at `main`, "The minimum audit"): "An audit whose first line names no layout of
records is older than layout 2. It has known faults: it can print `ok` and `established` for a figure
whose theorem the kernel never checked (two theorems of one recorded name; two figures that are written
alike). An audit by such a PILean establishes nothing." The pinned program's first line names no layout
(measured: `pilean-audit: identity "5a4a…", of 147 source files and the version of Lean`). A release line
that rested on it would say more than PILean does. So the step is built on a PILean whose audit names its
layout, after the pin moves; the parts that do not depend on PILean's revision are built first.

## The pinned state of the comparison

`scripts/release-data.py` holds one value, `AUDIT_LAYOUT`: the layout of figure records that the audit of
the pinned PILean names in its first line. It is `None`: the audit of the pinned PILean names none. While
it is `None`, `figures` reads no file and ends with status 3 and

```
figures: FAIL: this revision pins no layout of the audit's figure records (AUDIT_LAYOUT of scripts/release-data.py): the audit of the pinned PILean names none in its first line, and PILean's document says that such an audit establishes nothing. No output is taken as an audit's result
figures: the audit did not run; this build says nothing about the figures
```

So no caller can get an audit pass at this pin, by any output. `tests/build/release_figures.sh` holds this
on the script as it is (the honest fixture ends with status 3 and these lines), and `figures_selftest`
holds it on the function (`layout=None`).

When the pin moves, that one line becomes `AUDIT_LAYOUT = 2` (the layout that PILean's `main` prints:
`…and the version of Lean; it reads figure records of layout 2`). The comparison then requires that first
line: an output whose first line names no layout, or another one, fails. The build test makes exactly this
change in a scratch copy (it requires that the copy differs from the script in one line) and runs every
other case on the copy, so the comparison is tested as it is after the move. The self-test calls the
functions with the layout 2.

## The comparison (`figures`)

```
/usr/bin/python3 -I -S scripts/release-data.py figures AUDIT-OUT --exit N --stderr FILE --identity ID \
    --record manual/figure-audit.txt --statements manual/figure-statements.txt --site SITE
```

`AUDIT-OUT` is the audit's standard output, `N` the exit status of its program, `FILE` its standard error,
`ID` the audit's identity as the sealed build records it (64 hexadecimal digits), `SITE` the manual's
`html-multi` folder. The command reads no environment variable and starts no process.

**The audit's output is hostile text.** It comes from a process that read phase A's compiled files, and
the audit's own document says that a crafted file can take control of that process. The command reads at
most 64 MiB, requires UTF-8 and a last line feed, and reads every line by the audit's grammar
(`PILean/Trust/AuditOutput.lean`): a tag of the audit's tag list with its indentation, `:`, and a body of
printable ASCII (and the two curly quotation marks of the audit's fixed words) outside quoted fields, with
quoted fields that end and hold only the audit's escapes. A line of another form fails; no line is
skipped. A tag counts only at the start of a line and a name only inside its quotation marks, so the text
of a statement or of a name cannot stand for a line. A figure's or a theorem's name must be a plain Lean
name (letters, digits, `_`, `.`, `'`); a name that the audit writes with an escape fails the comparison.
No pattern that reads this text repeats a repeated part, so the time grows with the length and no faster
(a first draft of the quoted-field pattern did not have this property; the plant "a quoted field that does
not end" found it).

**The audit ran** only when all of this holds (else status 3, "the audit did not run"):

- the standard error is empty; the exit status is 0 or 1;
- the first line, and no other, is the audit's first line, with the sealed identity and the pinned layout;
- the last line, and no other, is a summary; each of its counts is the number of lines of that tag above
  it, `subset` and `self-check` say whether a line `not audited` and a line `self-check` are there, and
  its exit code is the one that its counts give and the program's exit status;
- there is no line `refused` (exit code 2), one line `confined`, one line `probes` (what the sandbox
  denied when the confined process tried it) and no line `unconfined`, no line `trusted`; the run is a self-check (`--self-check`: the PILean is the one that the commit pins, and the
  kept output must say so in PILean's words);
- the audit classified a figure; every line `figure` has a standing of the list `linked`, `partial`,
  `conditional`, `illustration` (another word fails: a later PILean's new standing is added to the list
  with the pin move), no trusted library, and theorems exactly when its standing rests on one; no figure
  has two lines `figure` or two lines `ok`; a line `ok` has the standing of the line `figure` above it;
  a line `established` is that of the line `ok` above it, and a line `axioms` that of a theorem of that
  figure;
- with exit status 0: every figure has its line `ok`, every figure with a theorem its line `established`,
  every theorem its line `axioms`, and the one line `kernel` gives the number of the lines `established`.

**Every figure has its label** only when all of this holds (else status 1, "a figure failed"):

- the audit ended with 0 (with 1, each line `not established`, `difference`, `not registered`, `not
  listed`, `not classified` is a problem), and no line `axioms` names an axiom other than `propext`,
  `Classical.choice`, `Quot.sound`;
- (a) the commit's record: the figures of the `ok` lines are those of `manual/figure-audit.txt`, each with
  the same standing; the figures with a theorem are those of `manual/figure-statements.txt`, each with the
  same theorems (the record's hashes of statements are not read: the audit prints no hash);
- (b) the site's manifest of figures (`-verso-data/pilean-figures/manifest.json`): the same figures, each
  with the same standing and the same theorems;
- (c) the figure blocks on the pages (`<figure class="pilean-figure …">`, to the next `</figure>`): the
  figure that a block's Source item names has a line `ok`, and a block with the key of a theorem
  (`class="pilean-source-key pilean-source-<label>"`) has that figure's standing as its label and, after
  the key, the name of one of that figure's theorems; every block
  of the chapter Figures of Proved Statements is `linked`, no figure has two blocks there, the chapter has
  a block, and its sentence "All N pictures of this chapter" gives the number of its blocks;
- (d) each figure's own page: `Figures/<figure>/index.html` has one element with `data-pilean-page`, whose
  `data-pilean-standing` and `data-pilean-theorems` are the standing and the theorems of the audit's line
  `figure`; every figure of the audit has that page, and no other page has such an element.

A record that is missing, empty or of another form, a manifest that is missing, lists no file or records
two standings for one figure, a page that is not UTF-8, and a site that is not a tree of regular files and
folders with plain names (a symbolic link) end with status 3 and "the audit's result could not be
compared". Nothing is vacuous: zero figures, on any side, is a failure.

**The pages are hostile HTML.** The comparison reads the forms that PILean's renderer writes. To close the
near forms, it reads every file whose name ends in `.html`, `.htm` or `.xhtml` (not only `index.html`), and
a page may hold the class of a label (`pilean-source-linked`, `-partial`, `-conditional`, `-unchecked`) or
an attribute of a figure's own page only inside those forms: in any letter case, also when written with
character references, and not after `.` or `[` (a selector of a style sheet). So a label with other
quotation marks, in capitals, with `&#108;` for a letter, outside a block, or in a block of another form
fails. **The limit:** a page that shows a label without these class names (its own style, a picture of
text, a script that builds the element when the page is opened, a file of another type that a page loads)
is not found. `tests/build/release_figures.sh` has that case as one that passes, so the limit is stated by
a test and not only here. The other side of the rule: a page whose text names one of these class names
(a chapter that describes the renderer) fails the comparison; the manual has no such page.

**The exact words.** Every line starts with `figures: `. No line says "proved", "verified" or "checked" of
a figure (`docs/proved/VOCABULARY.md`: a mark says what was looked at, by what, and nothing more); the
tests refuse those words in every line of every case, but in the chapter's name. A line of the audit that
is quoted keeps PILean's words.

Status 0, three lines; the third is printed on every pass, and the numbers are counted from the audit's
lines:

```
figures: 25 figures: 7 with a theorem, each given the label linked, with Lean's kernel accepting again what the label rests on; 18 illustrations, which have no theorem
figures: the audit's lines are those of manual/figure-audit.txt <SHA-256>, its theorems those of manual/figure-statements.txt <SHA-256>, and both those of the site's manifest of figures and of the pages (25 blocks, 7 in Figures of Proved Statements, 25 figure pages)
figures: not looked at: the pictures, the statements as the pages print them, PILean's rules. A crafted compiled file of phase A can make the audit print a false line
```

Status 1, each problem on its own line (at most 40), then the count of figures:

```
figures: FAIL: "IdeilManual.Figures.Proofs.wheelFigure": the page Figures-of-Proved-Statements/The-Mouse-Wheel shows linked; the audit gives no ok line (not established: …)
figures: the audit does not give 1 figure the label that this build shows
```

Status 3, the reason, then one of two last lines:

```
figures: FAIL: PILean's audit did not run to its summary (exit 2): refused: <the audit's first refusal, as it quoted it>
figures: the audit did not run; this build says nothing about the figures
```

```
figures: FAIL: the record manual/figure-audit.txt records no figure
figures: the audit's result could not be compared; this build says nothing about the figures
```

The command prints only what it read itself. The lines that name the PILean revision, the sealed file of
the audit program, the kept copy of the output and its digest belong to the release script's step, which
is not built ("The words of the release's step").

## The folders (`audit-libs`)

```
/usr/bin/python3 -I -S scripts/release-data.py audit-libs SEALED TAKEN TAKEN-MANIFEST DEST DEST-MANIFEST
```

`SEALED` is a sealed directory (its `SEAL` and `src/`), `TAKEN` the take of phase A's copies of compiled
files with its manifest, `DEST` a new folder. The caller has verified `SEAL` against the digest that it
holds in memory (`sealed-build.sh verify`) and has made `TAKEN` with `release-data.py take`.

- **From the sealed build:** every compiled file (`.olean`, `.olean.server`, `.olean.private`, `.ir`) that
  `SEAL` lists under `lib/lean` of the root's build folder, of the proofs package's and of each package's
  but PILean's own (the audit reads PILean's library from its own build). Each is opened part by part
  without following a link, must be a regular file with one name, and is compared with `SEAL`'s digest as
  it is copied into `DEST/s<i>/lib/lean` (the root, the proofs package, then the packages by name). A
  module that two of these folders hold stays once when its files are the same bytes (the programs' roots
  are all named `Main`); when they differ it is left out of both and printed (`left-out MODULE`), so an
  audit that needs it refuses.
- **From phase A:** `TAKEN` must be exactly what its manifest lists (each file hashed as it is read) and a
  tree of the take's form that holds only `left-out.txt`, `other-lean.txt` and folders `f<i>/lib/lean` of
  compiled files. Every compiled file whose module the sealed build did not compile goes to
  `DEST/a<i>/lib/lean`. A file whose module the sealed build compiled is not used; the command counts
  these, and how many differ in bytes from the sealed file. Refused: a file that is not a compiled file,
  a folder of another name, a module under `Init`, `Std`, `Lean`, `Lake` or `PILean` (the libraries that
  the audit reads from its own folders), a module in two of phase A's folders.
- **Limits:** the take's (100,000 files, 4 GiB) for the folders together. No file from the sealed build,
  or none from phase A, is a refusal.

So IDEiL's own library and the proofs package, which the figures' theorems are about, are the files that
the shipped programs were built from; only the manual's modules and the packages that only the manual uses
come from phase A. The command writes `DEST-MANIFEST` in the take's form (so `release-data.py check DEST
DEST-MANIFEST` compares the folders again later), one line of counts, and a line `lib <folder>` for each
folder that the audit is given, the sealed build's first:

```
figures: the folders for the audit: <n> compiled files, <b> bytes: <n1> of the sealed build (IDEiL's library, the proofs package and their packages), <n2> of phase A (the manual and its packages; manifest <SHA-256>); not used: <u> of phase A's files, which the sealed build also made, <d> of them with other bytes
```

Measured once, on a sealed build of this tree (`bash scripts/proofs-check.sh --keep`) and, standing in for
phase A's copies, the copies that `figure-audit.sh folders` makes of a developer's build folders (so the
root's folder also holds the test modules; no phase A ran): 2,350 compiled files, 2,243,927,472 bytes, 587
of the sealed build and 1,763 of the copies; 583 files of the copies not used, 1 of them with other bytes
than the sealed file (`ProofsCheck.olean`, the root module of the proofs check's program, which no figure
imports); 8.4 s. The pinned audit, built in the checkout's package folder and not in the sealed directory,
accepted those folders (`figures=25 ok=25 established=7 … self-check=yes exit=0`), and its lines `figure`,
`ok`, `established`, `statement` and `axioms` were the same bytes as on the copies alone.

## The design of the build step (not built)

The three phases keep their order and their rules (`docs/design/proofs-package.md`, "The release in three
phases").

**Phase A** (untrusted, in the sandbox). The manual's step stays as it is: an early stop, before the sealed
build, for a label that the record does not have. In the same step, `bash scripts/figure-audit.sh folders
<phase A>/audit-libs` copies the compiled files that the audit reads. That script need not be trusted: a
file that it leaves out or changes can only make the audit refuse or differ, and phase A's code can write
any compiled file anyway. When phase A has ended, the release takes two trees with the trusted walk:
`<phase A>/out` as today, and `<phase A>/audit-libs` into `<phase C>/audit/a` with a manifest of its own.

**Phase B** (the sealed build). After the product's build, `lake build --wfail pilean/pilean-audit` in the
sealed tree, from the PILean revision of the root's manifest; its link inputs checked as the product's are;
`SEAL` gets the program's digest and the output of `pilean-audit --identity`, which must equal a line of
`scripts/dependency-pins.txt`. The program is built there, and not in phase A, because there is nothing to
verify a binary of phase A against (its identity is a value that it prints about itself), because phase C
would then start, outside the sandbox, a program that untrusted code built, and because the program holds
the folder of its PILean build from its compilation.

**Phase C** (trusted scripts, system tools, the sealed build's own programs). After the proofs stage and
`sealed-build.sh verify`, and before anything is assembled: `audit-libs`; the checks before the run (the
root's and the manual's manifests pin PILean at one revision; the module names of the site's manifest are
plain and at most 64, which `figures` also requires of the manifest); the run, under `/usr/bin/env -i`
with `HOME`, `TMPDIR` and `PATH` only, with `--self-check` and a wall-clock bound, its output a new file;
`figures`; the output copied to the logs folder, its digest printed, kept in memory and written into
`BUILD-INPUTS.json`. In the final verification `figures` runs again on the manual inside the bundle and
inside the attached disk image. A product bundle of a checkout (`--bundle`) runs the same step. A build
without the manual prints `figures: none in this build (no manual)`; the test flavour and `--phase-a-only`
have no sealed build and keep today's line with its reason.

**A release whose audit fails or cannot run is not assembled.** There is no option that ships it.

**The words of the release's step.** The step's lines around those of the two commands: the heading `==
release-build: phase C: the figures (PILean's audit, built in the sealed directory, on this build's
compiled files)`; before the lines of `figures`, `figures: the audit ran in this build: pilean-audit
<identity> of PILean <revision> (sealed file <SHA-256>); a self-check with the PILean that this commit
pins: the publisher's check, not a reader's`; after them, `figures: the audit's output:
<logs>/figure-audit.txt <SHA-256>`; and after a failure the release's last line, with the last line of
`figures` in it: `release-build: FAIL (figures: the audit does not give 1 figure the label that this build
shows)` or `release-build: FAIL (figures: the audit did not run; this build says nothing about the
figures)`.

**What a release will claim**, and no more:

> PILean's audit program, compiled in the sealed directory from the PILean revision that the commit pins, by
> the pinned Lean, ran outside phase A's sandbox on two sets of compiled files: IDEiL's own library and the
> proofs package as the sealed build compiled them (the files that the shipped programs were built from),
> and the manual's modules and the packages that only the manual uses as phase A's sandboxed build wrote
> them. For each figure of the chapter Figures of Proved Statements the audit found a theorem that names the
> figure, gave it the class `linked` by PILean's rules, and had Lean's kernel accept again the figure, the
> theorem with its proof, and every declaration that they depend on outside the libraries of Lean and of
> PILean; the theorem uses no axiom but `propext`, `Classical.choice` and `Quot.sound`. For every figure of
> the manual, the label that the audit gave is the label in the commit's record, in the site's manifest of
> figures and on each page of the bundled manual where the release's script found the figure. This holds if
> no code that ran in phase A wrote a compiled file that is not what Lean writes: such a file can take
> control of the confined process that reads it and make it print a false line. The release does not look
> at whether a picture shows what its theorem states, whether a page prints the statement that the kernel
> accepted, or whether PILean's rules for `linked` are right. The run uses the PILean that the commit chose,
> so it is the publisher's check; a reader's own audit with a PILean of the reader's choice stays the
> independent one.

The labels on the manual's pages keep PILean's words.

**What will join the trusted base:** PILean's library at the pinned revision (the audit's logic is in
`PILean/Trust/`), pinned by the revision in the manifests and by the audit's identity; the audit program,
by its digest in `SEAL`; `/usr/bin/sandbox-exec` and `/bin/ps`, which the audit starts and which are on the
tool list already. Not trusted, and why that is enough: `scripts/figure-audit.sh` and
`scripts/docs-build.sh` (phase A); `manual/figure-audit.txt` (a wrong record makes the release fail,
because the audit's lines must equal it); the manual's own PILean checkout (the audit does not use it).

## What phase A can and cannot do

Phase A is hostile repository content: the manual's Lean code, the packages that the manual pins, the
scripts of phase A, and every file that they write. With the build step, it **cannot** change the audit
program, PILean's rules, the Lean that runs them, IDEiL's and the proofs package's compiled files, the
record, the lines that the release prints, or the result for well-formed compiled files. It **can** make a
release fail; write a malformed compiled file that takes control of the audit's confined process, which can
then print any result line (the condition of the claim); write a page that shows a label in a form that the
comparison does not read; put another picture into a file than the figure's value gives; print a statement
on a page through notation that differs from the kernel's term.

The attacks, and what holds each. "Built" names the plant in the tree (`tests/build/release_figures.sh`,
with the same case in `figures_selftest`); the others are plants of the build step, which is not built.

| # | Attack | Refused how | Plant |
|---|---|---|---|
| 1 | A well-formed compiled file with a false theorem, a proof that does not check, an extra axiom, or a made-up link | the audit classifies again and sends the closure to the kernel; `not established` or `difference`, exit 1; `figures` gives status 1, and reads the `axioms` lines itself | built: `figures-not-established`, `figures-extra-axiom`. Not built: a fixture project against the real audit |
| 2 | A malformed compiled file | the audit refuses a cut file and a file of another Lean, and its first process refuses after a crash of the confined one (measured at the pin); `figures` takes a refusal as "did not run". A file crafted to take control without a crash is not refused: the condition of the claim | built: `figures-refused`. Not built: the plants on real compiled files |
| 3 | A swapped audit program | the sealed directory, `SEAL`, the program's own check of its sources, the pinned identity | built: `figures-identity` (an output with another identity). Not built: the rest |
| 4 | Lakefile tricks in the sealed tree | pinned lakefiles; the link inputs | not built |
| 5 | Links and odd paths among the taken files | the take refuses them; `audit-libs` walks the take again with the same rules and against its manifest, and opens the sealed files without following a link | built: `figures-libs-link`, `figures-libs-hardlink`, `figures-libs-changed`, `figures-libs-added`, `figures-libs-name`, `figures-libs-folder`, `figures-libs-base`, `figures-libs-audit-own`, `figures-libs-two-folders`, `figures-libs-sealed-link`, `figures-libs-sealed-hardlink`, `figures-libs-sealed-folder-link`, `figures-libs-sealed-changed`; `figures-site-link` for the site |
| 6 | The audit's record written by phase A | the comparison reads the record of the release checkout, which phase A cannot write | not built (the caller passes the path) |
| 7 | Environment variables | `env -i` for the run; `release-data.py` reads no variable | built: `figures-stderr` (a loader that cannot start prints to the standard error), `figures-exit-signal`. Not built: the run's environment |
| 8 | Resource exhaustion | the take's limits, the audit's own bounds; `figures` reads at most 64 MiB of output, 32 MiB a page and 16 MiB a record, in time that grows with the length | built: the limits of `audit-libs` (self-test). Not built: the run's bound |
| 9 | Stale records and stale results | a record that differs from the audit's lines stops the release | built: `figures-record-label`, `figures-record-missing`, `figures-record-extra`, `figures-record-twice`, `figures-record-empty`, `figures-record-none`, `figures-statements-theorem`, `figures-statements-missing`. Not built: the kept output's digest |
| 10 | A manifest that names fewer modules, so figures are not audited | the manifest's entries then have no figure in the build: `not registered`, exit 1; a page that shows a figure without an `ok` line fails | built: `figures-fewer-modules`, `figures-page-unknown`, `figures-manifest-extra`, `figures-manifest-standing`, `figures-manifest-empty`, `figures-manifest-none` |
| 11 | The manual built with another PILean than the audit | the two manifests must pin one revision | not built; `figures-other-layout` holds the part that an output shows |
| 12 | A forged label on a page | a label in a figure block or on a figure's own page that the audit does not give fails; so does a label of the renderer's class in another form. A label shown without those classes is not found | built: `figures-page-label`, `figures-page-eighth`, `figures-page-twice`, `figures-page-number`, `figures-page-unlabelled`, `figures-page-theorem`, `figures-page-own`, `figures-page-own-theorems`, `figures-page-own-missing`, `figures-page-own-second`, `figures-page-form-quotes`, `figures-page-form-reference`, `figures-page-form-other-file`; the limit: the case "a label drawn without the renderer's classes passes" |
| 13 | Text of the project that reads as a line of the audit | the audit quotes every such text; the comparison takes a tag only at the start of a line and a name only inside its quotation marks | built: `figures-quoted-name`, the case "a quoted field that holds the text of an ok line", `figures-unknown-line`, `figures-bytes-after`, `figures-ok-twice` |
| 14 | A process of phase A that outlives it | the sandbox, the exit check, the final verification | exists (`rl_left_processes`) |

Also built, for an output that is no result: `figures-first-line-missing`, `figures-no-layout`,
`figures-empty-output`, `figures-output-missing`, `figures-no-summary`, `figures-summary-twice`,
`figures-summary-counts`,
`figures-exit-status`, `figures-unconfined`, `figures-no-probes`, `figures-kernel-count`,
`figures-not-self-check`, `figures-zero-figures`, `figures-unknown-standing`.

## Why it is this way: the alternatives

- **The audit in phase A.** It cannot run there: it starts a sandbox of its own, which macOS refuses to a
  process inside one, and it asks `/bin/ps` for its own environment, which phase A's profile denies.
  Opening phase A's profile for it would open it for every untrusted step.
- **Every compiled file from phase A.** Simpler (no `audit-libs`). Then the theorems would be about IDEiL's
  functions as phase A compiled them: from the same sources, but by a process that hostile code controls.
  Taking the sealed build's files costs one copy step and makes the statement about the shipped code.
- **Dropping the record.** The audit alone could decide. The record stays: a change of a label is then a
  difference in a tracked file that a person reads, phase A can stop early on it, and the gates outside a
  release compare the same file.
- **A check written in Lean and built in the sealed directory**, in place of Python in `release-data.py`.
  Phase C runs no repository program but the sealed build's own; a second such program is possible, but
  the comparison is text against text, and the trusted handling of hostile bytes is already in that script
  with its self-test.
- **The layout as an argument of `figures`, or as a line of a pin file.** A caller could then choose the
  layout, and a caller that named none would get a pass from the pinned audit. The value is in the trusted
  script: one line, covered by the trusted-base digest, and tested in both states.
- **Reading only `index.html`**, as the manual's build does. A page of another name with a forged label
  would not be read. Every HTML file is read.
- **A full HTML parser** for the pages. The standard library's parser does not build the tree that a
  browser builds from hostile markup, so it would give a false sense of what is shown. The comparison
  reads the renderer's exact forms and refuses the renderer's class names anywhere else.

## What is tested

1. `/usr/bin/python3 -I -S scripts/release-data.py selftest` (`figures_selftest`): 122 cases on an honest
   output, records, manifest and site that the self-test writes, one changed copy for each rule of
   `figures` and `audit-libs`, each with its status and words; the limits of `audit-libs` with lowered
   values. It runs in `bash scripts/release-build.sh --selftest`, with the tool check of the script.
2. `bash tests/build/release_figures.sh`: 85 cases through the command line as a release runs it, on the
   tracked fixture: the pinned state, the one value, the honest fixture's three lines, each plant's status
   and exact line, the stated limit of the page comparison, `audit-libs` on stand-in folders. It runs in
   the gate's self-tests and in `qa.sh`'s `sealed-rules` stage.
3. A mutation check of the comparison, when it was written: 96 changes that each remove or weaken one rule
   of `figures` or `audit-libs`; each makes a case of 1 or 2 fail.

Not tested here, because the build step is not built: the audit program built in a sealed directory, a run
of the audit by the release, the files of a sandboxed phase A mixed with a sealed build's (the one probe
under "The folders" used a developer's build folders), `--final-check` with an audit output.

## Cost, as measured

At the pin, one machine (M2 Ultra) with other work running.

| What | Measured |
|---|---|
| `lake build pilean-audit` from nothing, `LEAN_NUM_THREADS=8` | 33.0 s wall, 443 Lake jobs |
| The program | 113,127,872 bytes |
| One run of the audit on the manual (25 figures, 7 with a theorem) | 7.3 s to 10.8 s wall; peak memory 4.0 GB |
| `figure-audit.sh folders` (the copies, APFS clones) | 23 s to 26 s |
| `release-data.py take` of the copies (2,229,613,002 bytes in 2,508 entries) | 5.3 s |
| `release-data.py audit-libs` on a sealed build and them | 8.4 s |
| `release-data.py figures` on the manual's site (605 pages, 206 MB) | 2.6 s |

## When the PILean pin moves

- `AUDIT_LAYOUT` gets the layout that the new pin's audit prints; `tests/build/release_figures.sh` and the
  self-test then hold that the script takes the honest fixture, and the fixture's first line is the new
  pin's.
- The list of standings gets a new standing of the new PILean; until then that word fails the comparison.
- The audit's tags and the forms of its lines `figure`, `ok`, `established`, `axioms` and `summary` are
  read again against the new `PILean/Trust/AuditOutput.lean`; the forms of the renderer's figure block and
  of a figure's own page against the new adapter. Between the pin and `main` as read for this note, only
  the first line differs.
- `manual/figure-audit.txt` and `manual/figure-statements.txt` are written again and read.
- Then the build step: the sealed build's audit target, the second take, the step of phase C, the final
  verification, the documents that state what a release does with the figures.

## Known limits

1. The condition of the claim: a crafted compiled file of phase A can make the audit print a false line.
2. Pages are compared in the forms that PILean's renderer writes; a page built to show a label without the
   renderer's class names is not found.
3. The pictures and the printed statements are not compared with anything.
4. PILean's rules of classification are code that is read, not shown by a theorem; a release takes them as
   given.
5. The publisher chooses the PILean revision, so the run is a self-check in PILean's sense.
6. A figure whose name is not a plain Lean name, and a standing word that the comparison does not know,
   fail the comparison; neither occurs in the manual.
7. The comparison requires an `established` line for every figure whose standing is `partial` or
   `conditional` too. PILean's audit prints that line for every figure with a theorem that it gives an `ok`
   line (`PILean/Trust/Audit.lean`, read at the pin); the manual has no such figure, so this was not run
   against the real audit.
8. `audit-libs` trusts `SEAL` as given: its caller verifies `SEAL`'s digest first.
