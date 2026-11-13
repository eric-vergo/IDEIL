# WP7-PV1: excerpts from compiled modules, checked roles, and the ratchet

## Problem
PLAN-7 PV1 (research `docs/research/round7/DOCS-CODE-PROVENANCE-LITERATE.md`, L1 and L2): the manual
names IDEiL's code in prose but never shows it, and its paths, `IDEIL_*` variables and C functions are
plain backticks that nothing checks. The package adds `{declSource N}` / `{declSig N}` (excerpts with
hovers from the code the build compiles, with signature-only and fields-only elisions), `{file}`,
`{env}`, `{cfun}`, and a ratchet in the docs gate on the plain spans that could be roles. A renamed
declaration, file, variable or C function must fail the docs build.

## Where the code lives
- **`manual/Manual/Meta/` modules, imported by `Manual.Meta`** (chosen): `Roles` (the three roles),
  `Excerpt` (the two excerpt elements) and `Checks` (their pure part). The research recommended IDEiL's
  meta first and the verso fork once the design has settled; no fork change is needed now.
- **The pure part is its own module** because of the module system's phases: a `meta def` cannot call a
  plain `def` of the same module, and the pages' `#guard`s (and `manual/tests/RoleChecks.lean`) need the
  plain one. `Checks` is imported both ways (`public import` and `public meta import`).
- **Role syntax** (chosen): the argument in backticks, `{file}`… like `{name}` and `{api}`, rather than a
  string argument: the ratchet then treats every role uniformly (a span right after `}` is a role's).

## Where the highlighted JSON comes from
SubVerso's `highlighted` module facet works from the manual's workspace on a module of the required
`ideil` package (checked first: `lake build +Ideil.Core.Buffer:highlighted` in `manual/` writes
`manual/.lake/build/highlighted/Ideil/Core/Buffer.json`, 2.2 s; about 1.8 KB of JSON per source line).
Which modules to build:
- **The docs build builds the facet first** (chosen) for every module with a JSON already and every
  module a page asked for: an element whose module has no JSON leaves the module's name in
  `manual/.lake/build/highlighted-wanted/` and fails; the docs build then builds those and the manual
  once more. Only modules that are quoted are re-elaborated; Lake caches each by the module's source,
  its `.olean` and the extractor.
- A committed module list (rejected: one more list to keep in sync), the role running `lake build`
  itself from inside the manual's build (rejected: a nested Lake in the same workspace while the outer
  one builds, and parallel pages writing the same JSON), or every IDEiL module (rejected: about 280
  re-elaborations for a handful of excerpts).

## Why an excerpt cannot go stale
- The element checks, at every elaboration, that the command's text holds the source file's text at
  the declaration's range (the facet's command carries the blank lines before it, so the check is
  "contains", not "equals"); an older JSON fails with "run the docs build".
- Lake re-elaborates a page only when its source or imports change, not when a file an element reads
  changes (a comment edited inside a quoted declaration leaves the `.olean` as it was). So the docs build
  keeps a stamp of what the checked roles read — the highlighted JSONs, `docs/FEATURES.md`,
  `docs/PURITY.md`, the tracked paths, the C sources — and when it changed removes the Lake traces of
  the pages that use a checked role (`checking_pages`), which Lake then elaborates again. The same
  inputs are in the docs build's fingerprint, so a change to any of them starts a build.

## The elisions
- **Signature**: the command's tokens without a leading doc comment and attribute block, up to the first
  `:=`, `where`, `|` or `deriving` outside brackets (so a default argument's `:=` does not end it).
  Inline, line breaks and their indentation become one space.
- **Fields**: by lines, as SubVerso's `Highlighted.lines` splits them (each line keeps its messages and
  proof states): the header up to the line with `where` (or the lines before the first `|`), then items
  at the first body line's indentation, each with its doc comment and the deeper lines that continue it;
  each run of omitted items becomes one `…` line; `deriving` and other lines indented less are kept. A
  name the declaration lacks fails with the names it has.
- `-docstring` drops a first line that holds only the doc comment.

## The ratchet
The orders for this run: other packages regenerate API pages and add manual lines while PV1 and PV2
run, and the gate must not fail on their pages; the ratchet is a committed count that only PV1 and PV2
lower. So:
- **Per chapter and kind, only for the chapters listed in `manual/ratchet.tsv`** (chosen). Every other
  hand-written chapter is counted and reported (the totals line) but not gated. PV1 lists the chapter it
  writes; PV2 lists each chapter as it migrates it (`--add`) and lowers counts (`--update`, which never
  raises one). A single committed total over every chapter was rejected: any package adding a plain
  path anywhere would fail the gate.
- **What counts**: a plain span (not a role's argument, not in a fence or `%%%` block) that is a
  registry variable, a tracked path, a ledger C function, a module with an API page, or a constant IDEiL
  defines in full or as a dotted suffix of exactly one (single words never: `update`, `State`). The
  constants come from the build's `.ilean` files (complete: constructors and fields too; a module whose
  source is gone is ignored), not from the API pages (which list 4,120 public declarations and no
  constructors). Lean's own constants are not counted (`{name}` accepts them, but the ratchet is about
  IDEiL's names).
- **C functions count only with an underscore in the name**: the ledger also lists file-local helpers
  (`where`, `find`, `has`, `fail`), which in prose are nearly always English or Lean (`where` was the
  first false hit, in the new chapter). The role itself accepts every ledger function of a C or
  Objective-C file.
- Counts with this package's chapter added: 318 plain spans in 52 chapters (env 136, file 123, cfun 0,
  module 9, name 50); `manual/Manual/Guide/Environment.lean` alone has 106 (its variable tables). The
  gated chapter, "The Manual and Its Checks", is at 0 of every kind.

## The checks that renames fail
`manual/tests/RoleChecks.lean`, elaborated by the docs build with `lake env lean` after the manual's
build: one broken use of each element (a missing file, variable, C function, declaration for
`declSource` and for `declSig`, and a missing field) whose errors must be exactly those listed in its
`expect:` lines, and `#guard`s on the pure parts. `#guard_msgs` around a `#doc` does not capture the
document's errors, hence the script-side comparison.

## Defaults taken, pending the owner's review
1. `{env}` links to the User Guide's Environment Variables chapter (there are no per-variable anchors).
2. `{file}` links only Lean, C and Objective-C files (the extensions `Ideil.Project.OwnSource.relOk`
   accepts, so IDEiL can open the link); other paths and directories are checked and shown as code. The
   chapter "The Manual and Its Checks" guards that the two extension lists agree.
3. An omitted run of fields shows as one `…` line at the fields' indentation.
4. A signature leaves out the docstring and the attributes (as an editor's hover shows a signature).
5. Excerpts show proof states in their hovers, and their names are not link targets (the API reference
   holds those; two targets for one name would compete).
