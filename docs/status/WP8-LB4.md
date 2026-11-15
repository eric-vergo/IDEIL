# LB4: Mathematics in Lean in the Library (round 8)

Seat O2 with R8-D2. The one real fetch was approved by the owner on 2026-11-15.

## Before the fetch (done)

- Repository `https://github.com/leanprover-community/mathematics_in_lean.git`: no tags; one
  default branch `master` at `cff01285` (2026-10-28). No revision for Lean 4.35.0: the newest is
  taken. Its `lean-toolchain` is `v4.34.0`, Mathlib `v4.34.0` (`5ed29652`).
- `LICENSE` read from the commit with a blob-less depth-1 probe: the Apache License 2.0 text
  (11,357 bytes, the standard file). GitHub reports the repository with its history at about 67 MB.
- Get runs only git (no Lake); opening a folder whose dependencies are missing runs no Lake.

## The one fetch (done)

Through the product's own Get, in a hidden GUI flow (scratch home, `IDEIL_LIBRARY`, `IDEIL_TRUST`,
`IDEIL_TRASH=off`; the shipped catalogue with the pin): 12 expects. Licence dialog with Apache-2.0,
the commit and the `needs` line; Accept and Get; the trust prompt names exactly
`/private/tmp/r8-lb4-run/lib/mil`; Stay restricted records nothing. Commit `cff01285` verified.
**Transferred 7,145,046 bytes** (the shallow pack); **on disk 21,865,460 bytes**, 200 files.
Nothing from the repository ran: no hooks folder, no `.gitattributes` anywhere (no filters or
textconv), no fsmonitor or filter in the local config, no symbolic links, no `.lake`. Kept as the
local mirror `/tmp/r8-lb4-mil`; nothing below touched the network.

## Checks on the mirror (`file://`)

- Get, Trust (exactly the folder recorded), Update to a tagged later revision (trust dropped, asked
  again), Remove (Delete): 15 expects; the Library folder and trust file end empty.
- A book file (`MIL/C02_Basics/S01_Calculating.lean`) in a trusted copy, Mathlib absent: "dependencies
  not downloaded in mil (mathlib, plausible, LeanSearchClient, +6): Build (F7) fetches them"; no Lake
  ran, no `.lake` created, no hang. About 15 s later the message becomes "The Lean v4.34.0 worker for
  this file stopped with a fatal error (see the file's first error) …", which no longer says why:
  BUGS `LB4-01` (open, P4; the engine's message code, not this batch's).

## Built

- Catalogue key `needs` (`LibraryItem.needs`): Get's dialog says before Accept what the book needs
  that Get does not download and what does (Build, F7, once trusted); the row says it too. Mathematics
  in Lean: "Lean v4.34.0 and Mathlib v4.34.0 with its dependencies (about 8 GB on disk once built)"
  (measured here: Mathlib v4.35.0 with its build 7.3 GB, its dependencies 0.4 GB).
- The catalogue pins `ref` and `commit` to `cff01285`. Stub checks `LB4 …` in `LeanTests/Library.lean`;
  FEATURES row; manual Guide (The Library), Architecture (Sites), Licences; THIRD-PARTY section.

## Left, and why

- "Show solution" (the matching `solutions/` file beside an exercise): not built; a later package.
- Functional Programming in Lean: stays `waiting` (no licence answer).
- The book's HTML in a web tab from the download: not built (the book's `html/` is in the folder;
  opening it is a later package).

## Defaults taken, pending the owner's review

1. Pinned the newest commit of `master`: the book has no tags and no revision for Lean 4.35.0.
2. `update-tag = v{lean}` kept: Update works once the book tags a release for IDEiL's Lean; today
   Update on the real item would fail cleanly (no such tag) and change nothing (not tried against the
   network: only the one fetch was allowed).
3. The `needs` size is stated "on disk once built", measured on Mathlib v4.35.0; the download itself
   (Mathlib's sources and its build cache) was not measured (no Mathlib download allowed).

## Gate

`bash scripts/batch-gate.sh --id R8-D2 --targets "ideil ideil-gui ideil-gui-test ideil-test"
--units LeanTests.Library.run,LeanTests.LibraryPointer.run,LeanTests.DocsBooks.run,LeanTests.CodeSiteUi.run,LeanTests.SiteGenerator.run,LeanTests.AutoBlueprintUi.run
--test <terminal scenarios 141_library, 96/97_blueprint, blueprint_create> --test <t1b.sh nodeview stats codesite
policy staticmath books library figures> --frames --manual` on the merged head: **BATCH GATE PASS** (every
step ok, the manual built). Not run (left to the sentinel): auto-blueprint crashdump dmg-build engine-unit
engine-unit-build fuzz fuzz-build gui-<k> gui-timing provenance pty unit unit-timing. The `docs` flow
skips without built books (`.lake/books/site`).
