# WP7-LB1 status: Theorem Proving in Lean and the Language Reference, built offline

Worktree `../IDEIL-wt-lb1`, branch `wt-lb1` (from `e5c2be6d`). Scratch: `/tmp/lb1-src` (fetched
sources), `/tmp/lb1-books` (build trees), logs `/tmp/lb1-*.log`.

## Sources (fetched once, shallow)

| Book | Repository | Revision | Toolchain upstream | Size (shallow) |
|---|---|---|---|---|
| Lean Language Reference | `leanprover/reference-manual` | tag `v4.35.0` = `54e83e8e886c960ae86deb160e52c8f234290364` | v4.35.0 | 75 MB |
| Theorem Proving in Lean 4 | `leanprover/theorem_proving_in_lean4` | `master` = `4e28129fdd58037f8f5857548d5e99fe4fb0cc57` | book v4.34.0-rc1, examples v4.33.0 | 72 MB |

GitHub's sizes before the fetch (whole history): reference-manual 470 MB, TPIL 39 MB; both under
the 500 MB stop.

## Steps

1. Read AGENT-RULES, PLAN-7 (1, 2, 3.6, 4.2, 5, 6, 7), WP5-forks, BP1 / BP2 records. Worktree set
   up. Preconditions: none.
2. Fetched both sources. Build trees: APFS copies, the forks' verso `ea2e2ab3` and subverso
   `7202fb62` (the manual's pins) as APFS clones of `manual/.lake/packages`, no network.
3. The Reference built on the forks: `lake build generate-manual` (992 jobs) and the site; then
   through `scripts/books-build.sh reference` (setup kept the `.lake`, incremental): PASS, 235 pages,
   1888 Open in Scratchpad links on 132 pages, nothing from the network, no root-absolute asset
   path.
4. IDEiL side (`57f3fe35`, `2b5537a3`): `Ideil.Project.BookLinks` (the link writer, pure),
   `Url.percentEncode`, `manual/BookLinks.lean` (`ideil-book-links`), `Jump.scratch`
   (`lean:scratch/<code>`: fills the Scratchpad, runs nothing, other group when split), the
   Scratchpad's multi-line input (`⏎` on screen, U+2028 in the history file), probes `scratch` /
   `scratchrows`, `LeanTests/Books.lean` (23 checks), GUI flow `t1b.sh books`
   (`tests/gui/t1b_books.txt` on `tests/fixtures/web/book-page.html`, and on a built TPIL page):
   PASS on the fixture, 18 expects (the code from the page into the Scratchpad, Enter → `✓ 42`).
5. Docs (`0ccab2e3`): Sites chapter "The Bundled Books", FEATURES row, PURITY rows, decision file
   `docs/decisions/WP7-LB1-books.md`, API pages.
6. TPIL: all examples on 4.35.0 built except Type Classes (Lean 4.35.0 changed `Decidable`, three
   examples no longer elaborate); the examples project now runs on the installed Lean 4.34.0, the
   book on 4.35.0 and the forks (decision file). `books-build.sh tpil`: PASS.
7. One link per example: TPIL writes each command as its own block, its output after it and its
   setup lines in hidden divisions; runs of these are one example. TPIL 565 links for its 565
   examples; the Reference 1684. The GUI flow on TPIL's first example runs it whole in the
   Scratchpad with the book's outputs.
8. Main merged twice (`74cb9194`, `ee2ced8e`, `7cff2de1`); quick QA on `7cff2de1`: QA PASS.

## Results

| Book | Pages | Files | Size (apparent) | Open in Scratchpad links |
|---|---|---|---|---|
| Lean Language Reference (4.35.0) | 235 | 864 | 163128 KiB | 1684 on 132 pages |
| Theorem Proving in Lean 4 | 15 | 476 | 56030 KiB | 565 (one per example) on 12 pages |

Both offline (no script or stylesheet from the network, no root-absolute asset path); the links add
about 1 MB. Build at load 30-90 on this machine: the Reference's first build about 12 minutes,
TPIL's about 78 minutes (its examples are extracted one at a time); a fresh rebuild of either
after a change to the link writer takes under two minutes.

GUI flow `bash tests/gui/t1b.sh <out> books` (with `IDEIL_BOOKS_DIR=/tmp/lb1-books`): PASS,
fixture 18 expects, TPIL 18 expects.

## Forks

No fork change was needed: verso `ea2e2ab3`, subverso `7202fb62`, verso-blueprint unchanged; no
push; no pin moved.

## Not run / not verified

- `scripts/accept.sh` (end-of-round batch); the books are not in the bundle yet (LB2).
- Under load the quick QA timed out several stages (pty, engine-unit, api, docs) and two timing
  checks failed (`50k first frame < 150 ms`, `R6M2 timing`, `test_qa6_a10_big_paste_is_fast`);
  each passed alone, and the final run passed whole.
- By hand: a real press on a link in the installed app; Safari; the Reference's links in the
  GUI flow (only TPIL's and the fixture's are driven).
