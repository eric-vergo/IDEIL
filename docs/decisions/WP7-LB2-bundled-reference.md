# WP7-LB2: the Lean Language Reference in the bundle

PLAN-7 §3.6 LB2 with the owner's decision 86 (2026-11-13): only the Lean Language Reference is bundled;
Theorem Proving in Lean (TPIL) is a link row of the Library until a revision for IDEiL's Lean version
exists. The Reference is built by LB1's `scripts/books-build.sh` (no network at build time) from
`leanprover/reference-manual` at `v4.35.0`, against the forks' Verso at the manual's pins (verso
`ea2e2ab3`, subverso `7202fb62`).

## How the Reference is served

Three ways were possible:

1. **One server, several roots under one token** (chosen). `Ideil.Project.Serve.Site.mounts`: the first
   path segment names a site (`manual`, `reference`), the rest is a path in that site's own root, and the
   token's root is a page given to the server (`Docs.indexPage`). Every check of the server (token, `Host`,
   `Origin`, `..`, links out of the root) applies per mounted root; an unknown first segment is 404.
2. A second keyed server for the Reference. Two origins: a link from the listing or the manual to the
   Reference would count as "another site" for the web view and open the browser, and the toolbar, the
   Library's Open and `docsTab?` would each need a second URL to know about.
3. A static layout written at bundle time (`Contents/Resources/docs/{index.html,html-multi,reference}`)
   served as one root. No server change, but a third generated HTML file in the bundle (a new non-Lean
   file), and it cannot serve the source tree's `manual/_out` with `.lake/books/site` in a development run.

One origin keeps every link between the listing, the manual and the Reference inside the tab, while links
to other sites (the Reference's tutorials, its source links) open the browser as on every IDEiL site, so
nothing a bundled book links to needs the network inside IDEiL.

## What the documentation's root shows

Help ▸ Documentation (and the activity bar's Documentation button) opens the server's root. With the books
served it is the listing: the manual first, then under "Lean books (community)" the Reference with its
authors, its licence as its files state it (Apache-2.0 at repository level, the prose not licensed
separately), a link to the licence text (`manual/licenses/…`) and its source. The alternative, the manual
at the root with the books under a reserved prefix, would have left Help ▸ Documentation without a place
that lists both, as the plan asks. Without a book (`--no-books`, a stand-in manual through `IDEIL_DOCS`,
`IDEIL_BOOKS=off`) the manual is served alone at the root, so every existing flow that names a stand-in
manual is unchanged.

The books are found beside the manual (`Docs.booksBeside`: the bundle's `Contents/Resources/books`, the
source tree's `.lake/books/site`) or in `IDEIL_BOOKS`; never beside a stand-in manual.

## The Library

`LibraryScan.books` records the books the documentation serves. The Reference's **Open** shows its page
in the documentation's tab (`State.helpDocsAt`: the open tab loads it, or the server is asked for and the
page shown when it answers); a build without the Reference says "Included with IDEiL, but not in this
build" and offers no Open. TPIL is `kind = link` with the note "A link for now: it will be bundled when a
revision for this Lean version exists", shown as its row's status.

## Licences and notices

- `vendor/licenses/Lean-Language-Reference-Apache-2.0.txt`: the tag's `LICENSE` (the repository has no
  `NOTICE` file).
- The Reference's site carries four font families under the SIL OFL 1.1 (Adobe's Source Sans 3, Source
  Serif, Source Code Pro with the Reserved Font Name "Source"; Noto Sans Mono). Their licence files stay in
  the site's `static/fonts/*` folders, and copies are in `vendor/licenses/` (one per family, since the
  copyright lines differ), checked identical to the bundled site's files by `bundle-app.sh --test`.
- Everything else in the site is either the Reference repository's own (Apache-2.0) or Verso's assets,
  the same files as the manual's and already credited.
- THIRD-PARTY, Credits.html and the manual's Licences chapter name exactly that; nothing of TPIL ships
  and nothing names it as bundled (`books_problems` checks Credits for it).

## Provenance

`BUILD-OUTPUTS.json` (PV3) is written after the books and the catalogue are copied and before signing, so
the Reference's files are hashed one by one like every other file. A tree hash like the manual's was
possible but would have changed the manifest's format for PV4; one entry per file keeps it unchanged.

## Defaults taken, pending the owner's review

1. **Help ▸ Documentation opens a listing** of the manual and the Reference (one more click to the manual)
   rather than the manual with a link to the books somewhere in it.
2. **The listing's look**: a plain page in the system's colours, following the macOS light or dark
   appearance, no logo.
3. **TPIL's note** reads "A link for now: it will be bundled when a revision for this Lean version exists".
4. **The Reference's fonts ship as the book's build writes them** (every format, about 40 MB of the
   163 MB), not trimmed to the WOFF2 files WebKit uses: a trimmed copy would be a modified third-party
   site.
5. **`bundle-app.sh --no-books`** builds without the Reference (a development convenience); the default
   bundles it and fails when it cannot be built offline, naming `--no-books`.
6. **The Library's Open of the Reference reuses the documentation's tab** (as Help ▸ Documentation does)
   instead of opening a second tab.
