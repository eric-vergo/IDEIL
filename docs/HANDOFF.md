# Handoff: the start of round 9

The resume point for the next session. Read this file, then [`docs/NIGHT-REPORT-8.md`](NIGHT-REPORT-8.md) (what
round 8 delivered, what is not done or not verified, the owner's hand checks), [`docs/AGENT-RULES.md`](AGENT-RULES.md)
(the standing rules), [`docs/PLAN-8.md`](PLAN-8.md) (round 8's plan and the record of the owner's answers),
[`docs/qa/round8/OWNER-LIST-8.md`](qa/round8/OWNER-LIST-8.md) (the confirmations that wait for the owner) and
[`docs/review/round8/README.md`](review/round8/README.md) (every review and QA pass of round 8). Earlier rounds'
hand-offs are in git history and in their night reports.

## The state of main

- Branch `claude/ideil-research-scope-az6yia`: round 8's fix batches FX-V2, FX-V3, FX-ORACLE and FX-REPLAY
  landed after the documents batch; the final acceptance ran at `c63d67de` and failed 4 of 25 rows
  (`docs/qa/round8/accept/ACCEPT-FINAL.md`); FX-ACC8 fixed its findings and three from the two reviews made
  before the release and ran the four rows again (`docs/status/FX-ACC8.md`). **Not done: a full acceptance on
  the tree with FX-ACC8, the independent final check against the installed app, the install.**
- Two builds of one tree: the product (`lake build ideil-product ideil-gui-product`, what `scripts/bundle-app.sh`
  ships, no test hooks) and the test build (`lake build ideil ideil-gui`) the suites run on.
- Counts in FX-ACC8's runs: unit 1,095; GUI stub 6,614 + the timing shard; engine suite 468; terminal suite
  354; hidden GUI smoke 102 flows; goldens 0 px (one re-recorded); the manual 539 pages; 186 theorems at the
  final acceptance (not run again).
- `/Applications/IDEiL.app` is round 6's install until the end-of-round install (the owner's decision 127: the
  final build is installed, with the dogfooding brief [`docs/DOGFOOD.md`](DOGFOOD.md)). Installs happen only on
  the owner's word: `bash scripts/bundle-app.sh --dmg --install`.

## Repositories and heads

All on this machine under `/Users/eric/Github/`; every one has `origin` on GitHub under `eric-vergo`. Heads as
seen locally when this was written (no fetch was made to check them).

| Repository | Local path | Visibility | Trunk | Head (origin, as known locally) | What it is |
|---|---|---|---|---|---|
| IDEiL | `/Users/eric/Github/IDEIL` | private | `claude/ideil-research-scope-az6yia` | `0d865a4a` + this batch | the IDE |
| LeAnTeX | `LeAnTeX` | public | `main` | `1a4a3d93` | TeX renderer in Lean |
| PILean | `PILean` | public | `main` | `3b6ae17c` | image library in Lean, with `verso/`, `verso/manual`, `leantex/`, `mathlib/` packages |
| verso (fork) | `verso` | public | `sbs` (held) | `ea2e2ab3` | the documentation tool; its 4.36 copy `sbs-main` (`f37e8787`) is local only, held at the owner's decision |
| subverso (fork) | `subverso` | public | `main` (4.36 line); `release/verso-v4.35.0` (4.35 line) | `a7c17e56` / `f53c070f` | Verso's code highlighting |
| verso-blueprint (fork) | `verso-blueprint` | public | `v4.35.0` | trunk moved past IDEiL's pin by FX-V2 (pull request #10) | the blueprint genre and generator |
| Rokicki's Constant | `Rokicki-s-Constant` | public | `main` | `12aced5` | the owner's project; its site at <https://eric-vergo.github.io/Rokicki-s-Constant/> |

The local checkouts' own branches may lag their `origin` (agents work in worktrees and push from there): the
LeAnTeX checkout's `main` is at `1a4a3d93` (its `origin/main`), PILean's at `6fa972f`, the parent of its
`origin/main` `3b6ae17c`. Never
reset or move the owner's checkouts.

## Pins and how each package folder is obtained

| Pin | Where | Revision |
|---|---|---|
| Lean | `lean-toolchain` | `v4.35.0` |
| LeAnTeX | root, `manual/`, `proofs/`, `generator/` manifests | `1a4a3d93` |
| PILean (`pilean`) | root, `manual/`, `proofs/` manifests | `3b6ae17c` |
| `pilean-verso-manual` (PILean's `verso/manual`) | `manual/` manifest | `3b6ae17c` |
| VersoBlueprint | `generator/` manifest and the test sites | `9f7cabb5` (trunk `v4.35.0` with pull requests #5 to #16: a kernel replay behind every "proved" of a site, which checks what a site's declarations depend on, in dependencies too, from an export in a worker process; one divider per side-by-side node) |
| verso | `manual/`, `generator/` | `ea2e2ab3` (`sbs`) |
| subverso | `manual/`, `generator/` | `f53c070f` (`release/verso-v4.35.0`) |
| Mathlib in the test projects | | `v4.35.0` (`56a00585`) |

**Never fetch a pinned package; clone it locally.** The folders a worktree needs:

- root `.lake/packages/leantex`, `.lake/packages/pilean`;
- `manual/.lake/packages/leantex`, `pilean`, `pilean-verso-manual` (and verso, subverso, `Cli`, `MD4Lean`,
  `illuminate`, `plausible`, which come with the copied `manual/.lake`);
- `proofs/.lake/packages/leantex`, `pilean`.

Take them with the build folders (`cp -c -R <main>/.lake .lake`, the same for `manual/.lake` and `proofs/.lake`).
When one is missing or at the wrong revision, `cp -c -R` it from the main checkout's folder, or clone it locally:
`git clone /Users/eric/Github/LeAnTeX <folder>` (or `PILean`; for `pilean-verso-manual` a clone of PILean, Lake
reads its `verso/manual` subfolder), check out the manifest's `rev`, and set `origin` to the manifest's URL. If
Lake finds a folder missing or its remote different from the manifest's URL, it clones from GitHub: that is a
download, which happened twice in round 8 (about 47 MB once). Stop and report instead.

## Test projects under `/tmp`

A restart wipes `/tmp`. Before any suite that needs them, check the marker `/tmp/ideil-testprojects.ready` and
rebuild what is missing. Nothing below is a large download; stop a step that starts fetching more than a few
MiB. `<session>` is the overseer's session folder,
`~/.claude/projects/-Users-eric-Github-IDEIL/1b450261-e415-4fa5-af49-8e03106044a4` (read and copy only; outside
the repository and not guaranteed to last).

1. **`/tmp/rok5`, `/tmp/noper5`, `/tmp/ideil-preflight-mathlib`**: the recipe in `docs/PLAN-6.md` "Test
   projects" (check each fork clone out at its pin before `lake update` and set its remote URL to the
   lakefile's, or Lake clones it again). After the pins of round 8, rebuild their sites offline at
   VersoBlueprint `9f7cabb5` and LeAnTeX `9badbe4c`, or the `codesite` and `staticmath` flows fail on them.
2. **`/tmp/pnt7`** (PrimeNumberTheoremAnd at `938912b`): `docs/research/round7/SCALE-PNT.md` §1; its three small
   package fetches (about 10 MB) need the owner's word first.
3. **`/tmp/r8-x2/FiniteCongruence`** (the example from OpenAI's release): an APFS copy of `<session>/keep/r8/x2-example/`,
   with its packages an APFS copy of the built Mathlib 4.35.0 already on the machine (as
   `docs/qa/round8/passes/PASS-X2-EXAMPLE.md` §2 describes), Git limited to local transports, then the
   toolchain's `lake build`. Nothing is fetched.
4. **`/tmp/r8-lb4-mil`** (the Mathematics in Lean mirror at `cff01285` for the Library flows): it came from the one
   approved fetch (7.1 MB); recreating it is a fetch again and needs the owner's word.
5. **The built Language Reference**: an APFS copy of the kept build,
   `mkdir -p /tmp/lb2-books/site && cp -c -R <session>/keep/lb2-books/site/reference /tmp/lb2-books/site/`, then
   `IDEIL_BOOKS_DIR=/tmp/lb2-books` for `bundle-app.sh` (its default is `.lake/books`). The kept copy was rebuilt
   at verso `ea2e2ab3`, subverso `f53c070f`, VersoBlueprint `10e889c1`, LeAnTeX `9badbe4c`, the Reference at
   `54e83e8e` and Lean 4.35.0 (235 pages, 864 files, 163128 KiB), by
   `books-build.sh --fetch reference` with `IDEIL_BOOKS_DIR=/tmp/lb2-books-new`, keeping only `site/reference`.
   **The kept copy's stamp (`29d1a9f5`) is not the tree's fingerprint (`3fd74c83`)**: an import line of
   `Ideil/UI/Scratch.lean`, one of the fingerprint's inputs, changed after it was built. The correctly stamped
   copy is `/tmp/lb2-books-accept8` (source, build tree and site; rebuilt offline from `/tmp/lb2-books-new`,
   its site identical to the kept one except `.fingerprint`): use `IDEIL_BOOKS_DIR=/tmp/lb2-books-accept8`, and
   after a restart rebuild it the same way from the kept copy's source or stamp the kept site by hand after
   comparing. Any edit of the files named below makes the copy stale again; the book itself uses only two
   constants of `Scratch.lean` (`Scratch.linkPrefix`, `Scratch.linkMaxBytes`), and narrowing the fingerprint to
   them changes `books-build.sh`, itself an input, so it waits for a batch that rebuilds the book.
   `books-build.sh --fingerprint reference` prints the fingerprint the copy must carry (its
   `site/reference/.fingerprint`). The fingerprint covers the Reference's pin, the manual's verso and subverso
   revisions, `lean-toolchain`, `scripts/books-build.sh`, `manual/BookLinks.lean`, `Ideil/Project/BookLinks.lean`,
   `Ideil/Core/Url.lean` and `Ideil/UI/Scratch.lean`, so a move of the verso or subverso pin makes the script
   refuse the kept copy. A pin move whose book output cannot change may stamp the new fingerprint into the copy
   after comparing a rebuilt site with it. Without the kept copy, a rebuild downloads the Reference's source (a
   29.7 MiB shallow clone of leanprover/reference-manual at v4.35.0) and needs the owner's permission.
6. **The generator's three sources** that live nowhere else on the machine (`lean_vir`, `proofwidgets`,
   `verso-slides` at the generator's pins) are in `<session>/keep/generator-sources/`; point
   `IDEIL_GENERATOR_SOURCES` (colon-separated checkout folders) at a copy for `scripts/generator-build.sh` and
   `bundle-app.sh`; without them the bundle needs `--no-generator`.
7. **The figures flow** (`tests/gui/t1b.sh figures`) skips unless `T1B_PILEAN` names a PILean checkout whose
   example generator is built (`verso/example`); use a local clone of `/Users/eric/Github/PILean` at the pin.

Then `touch /tmp/ideil-testprojects.ready`. The VS Code test copy is not re-created (a download the owner
allows); the parity runner reads VS Code's recorded figures (`docs/qa/round8/parity/VSCODE.md`).

## Gate tools

- `bash scripts/batch-gate.sh --id <ID> …` — a batch's one gate (AGENT-RULES "Gates"); it always runs every fast
  static and documentation check of the quick gate and prints the stages it left to the sentinel; `--manual`
  builds the whole manual and takes a gate place itself, `--no-build` skips the build.
- `python3 -I scripts/gate-slot.py take|free <ID>` — a gate place for a heavy run; two at once across every
  checkout.
- `bash scripts/qa.sh --quick` — the sentinel's gate; `bash scripts/qa.sh` the whole gate; `bash
  scripts/accept.sh` both builds, the GUI suites and the home guard.
- The static checks the gates run, among them: `lake exe ideil-reach check` (on the built programs: what
  starts a process, loads or elaborates code, opens a file or lists a folder around a permit, the bounded
  readers and the one walk; `selftest`, `plants`; the lists in `LeanTests/Reach/Allow.lean`),
  `scripts/product-check.sh names` (every variable the product reads is documented, none a test hook's),
  `scripts/merge-marker-check.py` (unresolved merge markers in tracked text), the `art-sync` stage (the hashes of the pictures
  `ideil-art` draws), `python3 -I scripts/gen-registry.py --check` (the shared lists), the style, brand, purity,
  layer and documentation checks, `scripts/feature-coverage.sh`, `scripts/docs-coverage.sh`,
  `scripts/api-coverage.sh`.
- `bash scripts/proofs-check.sh` — the proofs package with the kernel replay.

## The real-display tools and their guards

Used only under `bash scripts/gui-lock.sh run --why "<what>" …`, for short stretches, while nobody else needs
the screen.

- `scripts/mac-drive.sh` — the guarded input tool; it requires `IDEIL_PID`, checks the target is frontmost and
  refuses a binary outside a build, worktree, test-bundle or `/tmp` path and anything under `/Applications`.
  `edgedrag` is the one real window-edge drag (the pointer at rest first, mouse events only, bounded, the button
  released on every exit; `docs/QA-GUI.md` "Safety" item 7).
- `tests/tools/wincap/` — the screen recorder (test-only, needs the Screen Recording permission).
- `tests/gui/flicker_run.sh`, `tests/gui/flicker_measure.py` — the flicker runner and measure;
  `tests/gui/flicker_check.sh` — the permanent check (no default bundle: name it);
  `tests/gui/live_present_check.sh` — the hidden check of the live layer.
- `scripts/fresh-binary.sh` — the drivers refuse a binary older than its sources.

## What round 9 starts with

1. **The end of round 8**: a full acceptance on main after FX-ACC8 (`IDEIL_BOOKS_DIR=/tmp/lb2-books-accept8`);
   an independent final check against the installed artifact; the reviews' findings left for batches of their
   own (`docs/review/round8/README.md`); the install to `/Applications/IDEiL.app`; the
   Rokicki pin bump to the fork trunk after FX-V2; the owner's confirmations (`OWNER-LIST-8.md`) and hand checks
   (night report section (e)).
2. **Testing**, starting with the dogfooding session ([`docs/DOGFOOD.md`](DOGFOOD.md); findings in
   `docs/qa/round9/DOGFOOD-FINDINGS.md`).
3. **Verso documentation for PILean and LeAnTeX** (the owner's one feature item for round 9): manuals built from
   each library's code, figures by PILean, LeAnTeX samples and parity tables at build time, published on GitHub
   Pages from each repository.
4. **The quiet-machine figures** the night report's section (b) names, and the deferred rows of the carry-over
   inventory (`docs/status/WP8-R8-I6.md`) marked for the testing round.

## Where everything is

Plan `docs/PLAN-8.md`; status `docs/status/WP8-*.md`, `docs/status/R8-*.md`; decisions `docs/decisions/WP8-*.md`,
`docs/decisions/R8-*.md`; reviews `docs/review/round8/` (the index lists every review and QA pass); QA passes
`docs/qa/round8/passes/`; bugs `docs/qa/BUGS.md`; security of IDEiL's own code
`docs/SECURITY.md`, `docs/research/round7/HARDENING.md`; features `docs/FEATURES.md`; the manual `manual/` (also in
the app: Help ▸ Documentation), its Architecture part the code map; GUI testing `docs/QA-GUI.md`; non-Lean files
`docs/PURITY.md`; third-party code `docs/THIRD-PARTY.md`.
