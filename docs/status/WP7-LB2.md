# WP7-LB2 status: the Lean Language Reference in the bundle, with notices and a place in Help

Branch `wt-lb2` in `/Users/eric/Github/IDEIL-wt-lb2`, from `43945147`. Model: Opus. Spec: `docs/PLAN-7.md`
§3.6 LB2 with decision 86 (only the Reference is bundled; Theorem Proving in Lean is a Library link).
Preconditions LB1, LB3, PV3, EN9, TR9: markers present. Scratch `/tmp/lb2-*` (books build copy
`/tmp/lb2-books`, an APFS copy of LB1's `/tmp/lb1-books`, rebuilt there: the link writer had changed).

## Plan

1. `Serve`: several roots under one token (mounts) with a generated listing at the root.
2. `Docs`: where the bundled books are (`IDEIL_BOOKS`, the bundle, the source tree); the listing page;
   the docs job serves the manual and the books together when books are present.
3. The Library: TPIL a link row with its note; the Reference's Open shows its page.
4. `bundle-app.sh`: the Reference's site (books-build.sh, no network) and the catalogue; licence texts;
   the bundle test checks site, catalogue and notices; size before and after.
5. Notices: THIRD-PARTY, Credits, the manual's licences chapter, vendor/licenses.
6. Tests: stub module, a hidden GUI flow on the test bundle (offline, a link inside, Open in Scratchpad,
   the Library rows, the tutorials link to the browser), d4 flow updated.
7. Docs (guide, Sites chapter, environment), FEATURES, decision file, BUGS; gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones; Reference rebuilt in `/tmp/lb2-books` (PASS, 163128 KiB,
      1684 links on 132 pages; forks verso `ea2e2ab3`, subverso `7202fb62`).
- [x] 1-3. Serve mounts, Docs books and listing, Library rows and Open (`7ceeda8f`); stub module
      `LeanTests/DocsBooks.lean`; LB3's checks follow decision 86.
- [x] 4-5. bundle-app.sh books block (LB2 begin/end), `books_problems`, `--no-books`; licence texts,
      THIRD-PARTY, Credits, Licences chapter; flow `t1b_bundle_books` (t1b.sh `bundle-books`), d4 through the
      listing.
- [x] 7. Docs, FEATURES, coverage, ledger, decision file, BUGS QA10-LB201/202, API pages (`d1dfe1a5`..`a0db8cd3`).
- [x] 6. Test bundle assembled (manual + Reference; provenance PASS); `t1b.sh bundle-books` on it: PASS,
      41 expects; d4 flow through the listing: PASS, 8 expects; `licence_problems` and `books_problems` on it:
      none; planted faults (an extra book, a changed page, a network script, a changed font licence, TPIL
      included in the catalogue) each reported. Product bundles: product-check static PASS, provenance PASS.
      Size: 535,757,138 bytes without the Reference (`--no-books`), 702,909,431 with it: +167,152,293 bytes
      (the site is 164,576 KiB allocated; BUILD-OUTPUTS.json 98 KB to 295 KB).
- [x] 8. Main (`2744d375`) merged (`aaf4f3ac`; coverage.tsv and t1b.sh conflicts: both sides kept); rebuilt
      `--wfail` with ideil-gui-test, ideil-test, ideil-fuzz and both products; own stub units 261/0; static
      checks PASS; the changed manual chapters build.

Not run: `bundle-app.sh --test` as a whole (its `open` launches activate the app; end batch), accept.sh,
qa.sh, the full web flow on the installed bundle (end batch). Scratch removed at the end except
`/tmp/lb2-books` (the built Reference, IDEIL_BOOKS_DIR for the end batch).
