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
   path. Size: 163154 KiB apparent (1.0 MB of it the links).
4. IDEiL side (`57f3fe35`, `2b5537a3`): `Ideil.Project.BookLinks` (the link writer, pure),
   `Url.percentEncode`, `manual/BookLinks.lean` (`ideil-book-links`), `Jump.scratch`
   (`lean:scratch/<code>`: fills the Scratchpad, runs nothing, other group when split), the
   Scratchpad's multi-line input (`⏎` on screen, U+2028 in the history file), probes `scratch` /
   `scratchrows`, `LeanTests/Books.lean` (23 checks), GUI flow `t1b.sh books`
   (`tests/gui/t1b_books.txt` on `tests/fixtures/web/book-page.html`, and on a built TPIL page):
   PASS on the fixture, 18 expects (the code from the page into the Scratchpad, Enter → `✓ 42`).
5. Docs (`0ccab2e3`): Sites chapter "The Bundled Books", FEATURES row, PURITY rows, decision file
   `docs/decisions/WP7-LB1-books.md`, API pages.
