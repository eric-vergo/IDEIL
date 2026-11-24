# Handoff

The resume point for the next session. Read this file and [`docs/AGENT-RULES.md`](AGENT-RULES.md) (the standing
rules). The plans, logs, reports, reviews and QA records of the earlier work are kept by the overseer outside
the repository; this file and the rules are not part of the published tree (`scripts/release-tree.sh`). A path below under
`docs/qa/`, `docs/status/`, `docs/research/` or `docs/PLAN-*` is a file of that archive.

## The state of main

- Branch `claude/ideil-research-scope-az6yia`: round 8's fix batches FX-V2, FX-V3, FX-ORACLE and FX-REPLAY
  landed after the documents batch; the final acceptance ran at `c63d67de` and failed 4 of 25 rows
  (`docs/qa/round8/accept/ACCEPT-FINAL.md`); FX-ACC8 fixed its findings and three from the two reviews made
  before the release and ran the four rows again (`docs/status/FX-ACC8.md`). **Not done: a full acceptance on
  the tree with FX-ACC8, the independent final check against the installed app, the install.**
- FX-FINAL landed after the full acceptance (25 of 25 rows): one rule for a second checker's acceptance on the
  tab, in the gutter, in the bar and in a press's words (`docs/proved/MARKS.md`, "The rule of the tick"), the
  verdict oracle settling on the bridge's own rest report, the drive tool's path rule by checkout, and
  `scripts/release-build.sh` (how a release is cut: `docs/MAC-APP.md`). **Not done: the public release itself
  (push of the one commit, the image, a Developer ID signature and notarization), the install.**
- FX-FINAL2 landed after an independent final check judged `01c0e1e7` not fit (a hidden tab renamed in the
  Explorer, or of a folder whose trust was taken back, kept `✓✓`; an answer of a worker the engine had
  replaced counted for the new run). The fix is structural (`docs/design/proved-and-marks.md`, "An engine that
  is gone says nothing"): every engine leaves the bridge through `release`, the tabs are held against the
  kept engines (`holdTabs`), a run of an engine is numbered by the op epoch, which the engine's own run
  number moves, and a tab is given another path only by `EditorDoc.withPath`. The verdict oracle renames,
  stops trusting and replaces workers, and takes its seeds from `IDEIL_ORACLE_SEEDS`. `scripts/bootstrap.sh`
  no longer stops without Node. **Not done: the public release itself, the install, a full `accept.sh` on
  this head.** After a change of `Ideil/Engine/Types.lean` run a bare `lake build` before any terminal test:
  the worker's library (`libideil_engine.dylib`) is a default target and no test executable's dependency, and
  a stale one's status is not understood by the editor (every file then stays "checking").
- FX-FINAL3 landed after a second independent final check found a `✓✓` without ground where the audit of
  FX-FINAL2 did not look (two tabs of one file under two spellings of its path) and five more defects around
  it. The mark is no longer kept with a tab and cleared: it is derived when drawn from the record of the
  engine that holds the file (`Ideil/UI/EngineBridge/Guard.lean`, `publish` in `Poll.lean`, `State.board`;
  `docs/proved/MARKS.md`, "The construction", and `docs/design/proved-and-marks.md`, "The verdict lives with
  the engine"). `holdTabs`, `tabsToTell`, `Shared.audit`, `EditorDoc.verdict` and the oracle's textual
  `sites` counts are gone; the reach gate has a class `verdict`. A document's identity is read from the disk
  again every 250 ms; a project's `lean-toolchain` and lakefiles are inputs compared every 2 s; one file has
  one tab at launch and from a session. The oracle's engines are created by the bridge through
  `Config.spawn?`. **Not done: the public release itself, the install, a full `accept.sh` on this head.**
- FX-FINAL4 landed after a third independent final check found one more `✓✓` without ground (the followed
  tab's worker stopped, its record still said `ready`, and a tab switch published it for two seconds) and a
  project's settings that stopped at the workspace's own four files. Three things changed in kind:
  **only the followed tab shows a positive mark** (the active tab of the focused editor group; every other
  tab reads `ready` as `seen` and shows a dim dot `·`: `State.follows`, `State.verdictOf`,
  `EngineRun.seen`, `TabCheck.seen`); **a record never says more than the bridge knows** (no answer, a
  changed import, changed settings, another run, a path that leads elsewhere each take the statement back
  where they are found; `docs/proved/MARKS.md`, "The construction"); and **a project's settings are the
  files of every package it has on disk** (`Project.settingsScan`; Restart Engine always asks Lake again).
  The kept engines of hidden tabs are no longer asked about their imports in turn. The oracle's stand-ins
  fall silent, answer late and answer across a restart; `scripts/verdict-plants.py` plants 24 old behaviours
  and requires a stub check to fail on each. **Not done: the one targeted re-check by a non-author on the
  landed head, the install, the public release, a full `accept.sh`.** Not regenerated: the manual's
  pictures (`scripts/docs-shots.sh` ran its project in restricted mode on this machine, also on the commit
  before this batch; the pictures show one tab each and are not changed by the rule).
- FX-POST landed after the last check of the release candidate: a mark beside a declaration is
  drawn only from statuses of the run in which the followed tab's engine confirmed its present visit
  (`DocVerdict.confirmed`, `confirmsStatuses`; no dash of the last visit while Lake's lookup is slow
  or hangs, after Stop Trusting, over a worker whose word was taken back); a header whose imports
  could not be loaded lists what it looked for as its inputs (`Embedded.listLookedFor`: an import
  error from a build that was still writing clears by itself); a re-check out with an engine that
  gave no answer is given up when another tab asks for one (`dropSilentCheck`); the manual's pictures
  regenerated (`scripts/docs-shots.sh` now trusts its volume; a picture of two tabs); known limits
  in the README and the Marks page; the neutral mark is one constant (`PxTabs.seenIcon`), its
  alternatives left to the owner. **Not done: the install, the public release, a full
  `accept.sh`.**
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
| LeAnTeX | `LeAnTeX` | public | `main` | `c3fdbeec` | TeX renderer in Lean |
| PILean | `PILean` | public | `main` | `795c7259` | image library in Lean, with `verso/`, `verso/manual`, `leantex/`, `mathlib/` packages |
| verso (fork) | `verso` | public | `sbs` (held) | `9aa40617` (upstream's `v4.35.0-patch1` merged) | the documentation tool; its 4.36 copy `sbs-main` (`f37e8787`) is local only, held at the owner's decision |
| subverso (fork) | `subverso` | public | `main` (4.36 line); `release/verso-v4.35.0` (4.35 line) | `a7c17e56` / `f53c070f` | Verso's code highlighting |
| verso-blueprint (fork) | `verso-blueprint` | public | `v4.35.0` | `17b967df` (pull request #22, the two-checker replay; IDEiL's pin) | the blueprint genre and generator |
| Rokicki's Constant | `Rokicki-s-Constant` | public | `main` | `12aced5` | the owner's project; its site at <https://eric-vergo.github.io/Rokicki-s-Constant/> |

The local checkouts' own branches may lag their `origin` (agents work in worktrees and push from there): the
LeAnTeX checkout's `main` is at `c3fdbeec` (its `origin/main`); PILean's `origin/main` is `795c7259`, with
the checkout itself on a side branch with uncommitted work (read only). Never
reset or move the owner's checkouts.

## Pins and how each package folder is obtained

| Pin | Where | Revision |
|---|---|---|
| Lean | `lean-toolchain` | `v4.35.0` |
| LeAnTeX | root, `manual/`, `proofs/`, `generator/` manifests | `c3fdbeec` |
| PILean (`pilean`) | root, `manual/`, `proofs/`, `generator/` manifests | `795c7259` (lays out and draws the blueprint graph inside the generator; the test sites keep the fork's own pin `03a97d84`) |
| `pilean-verso-manual` (PILean's `verso/manual`) | `manual/` manifest | `795c7259` |
| VersoBlueprint | `generator/` manifest and `/tmp/rok5` | `17b967df` (trunk `v4.35.0` with pull requests #5 to #22: the graph laid out and drawn at generation time with PILean; a kernel replay behind every "proved" of a site, in which the project toolchain's `con-leche` and `con-ron` must both accept an export of what the site's declarations resting on Lean's standard three axioms depend on, in dependencies too, written by a worker process; the record `kernel-replay-checkers.json`; Project Stats schema 7) |
| verso | `manual/`, `generator/` | `9aa40617` (`sbs`: upstream's v4.35.0 patch release merged) |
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

1. **`/tmp/rok5`, `/tmp/noper5`, `/tmp/ideil-preflight-mathlib`** (on 2026-11-19 the system's `/tmp` cleanup had
   removed files of `/tmp/rok5` and `/tmp/noper5`: rok5's packages were replaced by copies at the same revisions and
   it was rebuilt at the new pins; noper5 was not repaired, its Mathlib build, `checkdecls`, `tryAtEachStep` and
   `.git` are incomplete and its site is from the old pins): the recipe in `docs/PLAN-6.md` "Test
   projects" (check each fork clone out at its pin before `lake update` and set its remote URL to the
   lakefile's, or Lake clones it again). After the pins of round 8, rebuild their sites offline at
   verso `9aa40617`, VersoBlueprint `17b967df` (with the `pilean` package at `03a97d84` cloned locally and its manifest entry) and
   LeAnTeX `9badbe4c`, into empty `_out` folders, or the `codesite` and `staticmath` flows fail on them.
2. **`/tmp/pnt7`** (PrimeNumberTheoremAnd at `938912b`): `docs/research/round7/SCALE-PNT.md` §1; its three small
   package fetches (about 10 MB) need the owner's word first.
3. **`/tmp/r8-x2/FiniteCongruence`** (the example from OpenAI's release): an APFS copy of `<session>/keep/r8/x2-example/`,
   with its packages an APFS copy of the built Mathlib 4.35.0 already on the machine (as
   `docs/qa/round8/passes/PASS-X2-EXAMPLE.md` §2 describes), Git limited to local transports, then the
   toolchain's `lake build`. Nothing is fetched.
4. **`/tmp/r8-lb4-mil`** (the Mathematics in Lean mirror at `cff01285` for the Library flows): it came from the one
   approved fetch (7.1 MB); recreating it is a fetch again and needs the owner's word.
5. **The built Language Reference**: **current copy `/tmp/verso-patch-books`** (source, build tree and site,
   rebuilt offline at verso `9aa40617` with upstream's v4.35.0 patch release, fingerprint `abee6b4d`; use
   `IDEIL_BOOKS_DIR=/tmp/verso-patch-books`). Every copy described below was built before that release and is
   stale: its `find/` and `-verso-search/` scripts are the old ones; rebuild from its `src/` offline
   (`books-build.sh reference`, no `--fetch`). macOS removes files under `/tmp` that were not opened for three
   days (it damaged `/tmp/rok5` and `/tmp/noper5` on 2026-11-19), so a copy left unused goes bad. The older
   recipe: an APFS copy of the kept build,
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
   **A stale `generator/.lake/packages`** (a folder at another revision than `generator/lake-manifest.json`
   pins, or a pinned package missing: the main checkout's had VersoBlueprint at `9f7cabb5` for the pinned
   `08a5079d` and no `pilean`) is refreshed from local sources by `bash scripts/generator-build.sh` in that
   checkout, with `IDEIL_GENERATOR_SOURCES` set as above: each folder that is not at its pin is replaced by an
   APFS copy or a local clone of a checkout that holds the revision (the sources in the script's header:
   the folders named, `manual/.lake/packages`, the checkout's own `.lake/packages` for `pilean` and
   `leantex`, the clones beside the repository, the test projects), and the script says which folder was at
   which revision. When no local checkout holds the pinned revision it fails, names the package and the
   revision the folder is at, and leaves the folder; nothing is fetched without `--fetch`.
7. **The figures flow** (`tests/gui/app-flows.sh figures`) skips unless `APP_FLOWS_PILEAN` names a PILean checkout whose
   example generator is built (`verso/example`); use a local clone of `/Users/eric/Github/PILean` at the pin.

Then `touch /tmp/ideil-testprojects.ready`. The VS Code test copy is not re-created (a download the owner
allows); the parity runner reads VS Code's recorded figures (`docs/qa/round8/parity/VSCODE.md`).

## Gate tools

- `bash scripts/gate.sh --id <ID> …` — a batch's one gate (AGENT-RULES "Gates"); it always runs every fast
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
- `bash scripts/proofs-check.sh` — the proofs package, exported with leanexport and checked by con-leche.

## The real-display tools and their guards

Used only under `bash scripts/gui-lock.sh run --why "<what>" …`, for short stretches, while nobody else needs
the screen.

- `scripts/mac-drive.sh` — the guarded input tool; it requires `IDEIL_PID`, checks the target is frontmost and
  refuses a binary that is not a build output or the test bundle of its own checkout or a `/tmp` copy outside every
  checkout (a product bundle in any checkout's `dist/`, another checkout's files, anything under `/Applications`).
  `edgedrag` is the one real window-edge drag (the pointer at rest first, mouse events only, bounded, the button
  released on every exit; `docs/QA-GUI.md` "Safety" item 7).
- `tests/tools/wincap/` — the screen recorder (test-only, needs the Screen Recording permission).
- `tests/gui/flicker_run.sh`, `tests/gui/flicker_measure.py` — the flicker runner and measure;
  `tests/gui/flicker_check.sh` — the permanent check (no default bundle: name it);
  `tests/gui/live_present_check.sh` — the hidden check of the live layer.
- `scripts/fresh-binary.sh` — the drivers refuse a binary that is not the content of a fresh build.

## Where everything is

Design notes `docs/design/`; what "proved" means `docs/proved/`; measurement records `docs/measurements/`;
security of IDEiL's own code `docs/SECURITY.md`, `docs/HARDENING.md`; features `docs/FEATURES.md`; the manual
`manual/` (also in the app: Help ▸ Documentation), its Architecture part the code map; GUI testing
`docs/QA-GUI.md`; non-Lean files `docs/PURITY.md`; third-party code `docs/THIRD-PARTY.md`; the published tree
`scripts/release-tree.sh`, its check `scripts/release-check.sh`, and the release build `scripts/release-build.sh`.
