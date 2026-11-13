# WP7-LB1: building the bundled books offline, and Open in Scratchpad

PLAN-7 §3.6 LB1: build Theorem Proving in Lean (TPIL) and the Lean Language Reference at their
4.35.0 state with IDEiL's Verso pipeline (the forks), offline, with "Open in Scratchpad" on each
code block, and measure the sizes.

## The sources

| Book | Repository | Revision | Licence (repository) |
|---|---|---|---|
| Lean Language Reference | `leanprover/reference-manual` | tag `v4.35.0` = `54e83e8e886c960ae86deb160e52c8f234290364` | Apache-2.0 (`LICENSE`; GitHub: Apache-2.0) |
| Theorem Proving in Lean 4 | `leanprover/theorem_proving_in_lean4` | `master` = `4e28129fdd58037f8f5857548d5e99fe4fb0cc57` | Apache-2.0 (`LICENSE`; GitHub: Apache-2.0) |

- The Reference's `v4.35.0` tag pins verso `304b856` and subverso `892d6dc`, exactly the base of the
  forks' `sbs`; it builds on the forks unchanged in substance.
- TPIL has no 4.35.0 state: its newest revision (2026-08-14) is on `v4.34.0-rc1` (book) and `v4.33.0`
  (examples), with a Verso older than `v4.35.0`. Chosen: that revision; the book (Verso, the
  document) on IDEiL's 4.35.0 and the forks, the examples project on **Lean 4.34.0**, an installed
  toolchain. The book and its examples already run on different toolchains upstream (they talk
  through SubVerso's JSON, the same fork revision on both sides). All examples on 4.35.0 was tried
  first: every chapter built except Type Classes, whose examples show the definition of `ite` /
  `dite` by cases on `Decidable` and `#check @decide`, which Lean 4.35.0 changed (`Decidable` now
  carries `decide` and a `Reflects` proof), so three examples no longer elaborate. Rewriting the
  authors' prose for 4.35 is not ours to do; 4.34.0 shows the text as written. Alternatives: a newer
  upstream TPIL (none yet), or the book's own `v4.33.0` (a toolchain download, not allowed).
- Both were fetched shallow (75 MB and 72 MB checked out; GitHub's whole-history sizes 470 MB and
  39 MB, under the 500 MB stop).

## How they are built (`scripts/books-build.sh`)

- **No network after the fetch.** Each build tree is a copy of the source whose verso / subverso
  requires point at the forks and whose manifest is the manual's (the forks at the manual's pins and
  their dependencies, all of which the Reference already pins at the same revisions); the packages
  are APFS clones of `manual/.lake/packages`, so Lake finds every revision locally.
- **Patches, to the copy only** (nothing is changed upstream or in the forks):
  - the analytics script in each book's page head (loaded from the network) is dropped;
  - root-absolute `/static/…` paths become relative (Verso pages carry `<base href>`; the bundle
    serves the books under a path prefix);
  - remote cross-reference configurations are empty: TPIL names a remote it never uses (its
    default source would be fetched with curl), and the Reference's remotes are its own output and
    the separate tutorials site;
  - the Reference's five references into the tutorials site (a different site, built from a package
    that is not among the allowed fetches) become plain links to
    `https://lean-lang.org/doc/tutorials/4.35.0/`, opening in the browser;
  - the Reference's `versowebcomponents` require is dropped (only the tutorials use it; the
    tutorials are not built);
  - TPIL's example extraction runs `elan run --install <toolchain> …` with `ELAN_HOME` unset; under
    the scratch `HOME` every IDEiL script uses, that could install a toolchain. The copy keeps
    `ELAN_HOME` and drops `--install`, so it uses the installed 4.35.0 or fails.
- **Freshness** as for the manual: a fingerprint of the pin, the script, the forks' pins, the
  toolchain and the link writer's sources; a fresh site is not rebuilt. A new setup keeps the
  `.lake` folders, so a rebuild after a pin move is incremental.
- **Checks** after generating: the landing page, the links, no `<script>` / `<link>` from the
  network, no root-absolute asset path, no stylesheet importing from the network.
- **Where**: `IDEIL_BOOKS_DIR`, default `<repo>/.lake/books` (git-ignored, beside the manual's
  `.lake`): `src/`, `build/`, `site/<book>`. LB2 bundles from `site/`.

## Open in Scratchpad

The spec allowed a fork feature or a build-time link to IDEiL's `lean:` scheme. Chosen: a
**build-time link written by IDEiL**, in Lean (`Ideil.Project.BookLinks`, run by the
`ideil-book-links` executable of the manual's package):

- the `lean:` scheme is IDEiL's, so it does not belong in the forks, which are kept upstreamable;
- build time rather than a script in the page: no new JavaScript shipped with the books, and the
  writer is pure Lean with unit tests;
- the links are hidden outside IDEiL (the page's style shows them only under
  `<html data-lean-links>`, which IDEiL's web view sets on every page), so the same site still reads
  normally in a browser.

The code of a block is its text without what Verso nests inside a block that is not code (hover
boxes with an example's messages, tactic states: found by surveying the classes inside all the
Reference's blocks). One link per **example**, not per block: TPIL writes each command of an
example as its own block, with its output in a `pre.lean-output` after it and its setup lines
(`namespace Ex`, `end Ex`) in a `div.hidden`; a run of blocks with only white space, outputs and
the edges of hidden divisions between them is one example, and its link carries all of its code,
hidden lines included, after its last block and output. TPIL: 565 links for its 565 examples (a
link per block gave 1837, and a block alone often lacks the definitions above it). The Reference:
1684 links. Code over 64 KiB or blank gets no link.

### The Scratchpad side

The Scratchpad was a one-line input (a paste turns newlines into spaces), and most book examples
are several commands over several lines, where layout matters (tactic blocks, `where`, comments).
Kept as decided before for typing and pasting; a `lean:scratch/` link instead puts the code in with
its newlines, the input and the command rows draw a newline as `⏎` (one character for one, so the
cursor stays right), Enter sends the text as it is (the engine elaborates a multi-command text), and
the history file writes a newline inside a command as U+2028 so its one-line-per-command format
holds.

## Defaults taken, pending the owner's review

1. **A press on the link fills the Scratchpad and runs nothing**; Enter runs it. (A page cannot make
   IDEiL run code; one press, one action, as the web gate already requires.)
2. **With the book beside a Lean file (two groups), the Lean file's group becomes active**, as for
   the other `lean:` jumps, so Enter runs in that file's context. Without a Lean file the code is
   still put in and the message says a Lean file is needed.
3. **The link's place and look**: a small right-aligned "Open in Scratchpad" under each block, in
   the page's link colour; no icon.
4. **TPIL at its newest revision, the book on 4.35.0 and its examples on 4.34.0** (above): the
   Type Classes chapter describes `Decidable` as it was before 4.35.0, as upstream's text does.
5. **The Reference without the tutorials**: its links into them open the published tutorials in the
   browser.

## Observed, not changed

- Right after a jump moves to the Lean file's group, the status bar's engine label still names the
  web tab's (`engine: -`) until the bridge's next poll, so an Enter in that moment says the engine is
  off. Pressing Enter again a moment later runs. This is the Scratchpad's existing check after any
  tab switch; the fill message avoids repeating it (it only says when no Lean file is there).
- TPIL's example extraction is serialised across chapters by a lock on the examples project's
  toolchain file and runs one `lake build` per example, so its build is slow on a loaded machine.
