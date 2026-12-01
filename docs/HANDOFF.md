# Handoff

The resume point for the next session. Read this file and [`docs/AGENT-RULES.md`](AGENT-RULES.md) (the standing
rules). The plans, logs, reports, reviews and QA records are kept by the overseer outside the repository; this
file and the rules are not part of the published tree (`scripts/release-tree.sh`, `.claude/unpublished.txt`).

## The state of main

- Branch `claude/ideil-research-scope-az6yia` (the trunk; it is also `origin`'s). Lean **4.36.0**
  (`lean-toolchain`: `leanprover/lean4:v4.36.0`); every pin below is on its 4.36.0 line.
- Two builds of one tree: the product (`lake build ideil-product ideil-gui-product`, what
  `scripts/bundle-app.sh` ships, no test hooks) and the test build (`lake build ideil ideil-gui`) the suites
  run on. After a change of `Ideil/Engine/Types.lean` run a bare `lake build` before any terminal test: the
  worker's library (`libideil_engine.dylib`) is a default target and no test executable's dependency.
- The marks: a positive mark is derived when drawn from the record of the engine that holds the file, only the
  followed tab shows one, and a record never says more than the bridge knows (`docs/proved/MARKS.md`, "The
  construction"; `docs/design/proved-and-marks.md`). A generated site's "proved" rests on the generator's
  two-checker kernel replay (`docs/proved/SITES.md`, `docs/design/site-kernel-replay.md`).
- `/Applications/IDEiL.app` is an older install. Installs happen only on the owner's word: `bash
  scripts/bundle-app.sh --dmg --install`. The public release (`scripts/release-build.sh`, `docs/MAC-APP.md`:
  the one commit, the image, a Developer ID signature and notarization) has not been cut.
- **What acceptance needs**: the test projects and fixtures below present and current (check each one's
  revision and its built outputs first), then on main `bash scripts/accept.sh` (it ends `ACCEPT PASS` only
  when every row ran and passed) with `IDEIL_BOOKS_DIR=/tmp/r9-books` and `IDEIL_GENERATOR_SOURCES` naming a
  copy of the generator sources in its environment; beside it every site flow (`bash tests/gui/app-flows.sh
  <out> <flow…>`: the default list, `replay` on the checkout's own `generator/` build or `/tmp/rok6`'s, `stats`,
  `figures` and `figurepage` on `/tmp/ideil-pilean-example`), `python3 -I scripts/verdict-plants.py run
  <scratch>`, the proofs (`scripts/proofs-check.sh`) and the full manual build (`scripts/docs-build.sh`); then
  an independent check against the installed app.

## Repositories and heads

All on this machine under `/Users/eric/Github/`; every one has `origin` on GitHub under `eric-vergo`. Heads as
seen locally (from the last fetch each checkout made; no fetch was made to write this).

| Repository | Local path | Trunk | Head (origin, as known locally) | What it is |
|---|---|---|---|---|
| IDEiL | the main checkout | `claude/ideil-research-scope-az6yia` | the commit of this file | the IDE (private) |
| LeAnTeX | `LeAnTeX` | `main` | `be3eb1be`; IDEiL pins `7af03d4b`, one commit on top of it, held in the package folders | TeX renderer in Lean |
| PILean | `PILean` | `main` | `e2e6f177` (IDEiL's pin) | image library in Lean, with `verso/` (the Verso adapters), `verso/manual`, `verso/example`, `leantex/`, `mathlib/` |
| verso (fork) | `verso` | `release/v4.36.0` | `94cea086` (IDEiL's pin) | the documentation tool |
| subverso (fork) | `subverso` | `release/verso-v4.36.0` | `27c7e30e` (the manual's pin) | Verso's code highlighting |
| verso-blueprint (fork) | `verso-blueprint` | `v4.36.0` | `5170bcf2` (IDEiL's pin) | the blueprint genre and site generator (`vbp`) |
| Rokicki's Constant | `Rokicki-s-Constant` | `main` | `f9cb266` | the owner's project; its site at <https://eric-vergo.github.io/Rokicki-s-Constant/> |

The owner's checkouts may lag their `origin` and may sit on side branches with uncommitted work (PILean's
does): read only; never reset or move them. Agents work in worktrees or in clones under `/tmp`.

## Pins and how each package folder is obtained

| Pin | Where | Revision |
|---|---|---|
| Lean | `lean-toolchain` | `v4.36.0` |
| LeAnTeX (`leantex`) | root, `manual/`, `proofs/`, `generator/` manifests | `7af03d4b` |
| PILean (`pilean`) | root, `manual/`, `proofs/` manifests | `e2e6f177` |
| PILean (`pilean`) in the generator | `generator/` manifest | `542cdfd7` (VersoBlueprint's own pin: it lays out and draws the dependency graph) |
| `pilean-verso-manual` (PILean's `verso/manual`) | `manual/` manifest | `e2e6f177` |
| verso | `manual/`, `generator/` | `94cea086` |
| subverso | `manual/` | `27c7e30e` (a module's source looked up in every root of the search path, so PILean's figure pages show highlighted code) |
| subverso | `generator/` | `4e04c61d` (VersoBlueprint's pin) |
| VersoBlueprint | `generator/` manifest and `/tmp/rok6` | `5170bcf2` (trunk `v4.36.0`: the graph laid out and drawn at generation time with PILean; a kernel replay behind every "proved" of a site, in which the project toolchain's `con-leche` and `con-ron` must both accept an export of what the site's declarations rest on; verdicts held to the sources of the modules they rest on, and the replay band beside sources that changed since the build says the acceptance is the compiled build's, without a check mark; Project Stats schema 9) |
| The Language Reference | `scripts/books-build.sh` | `leanprover/reference-manual` `v4.36.0` (`496fa422`) |

**Never fetch a pinned package; clone it locally.** The folders a worktree needs:

- root `.lake/packages/leantex`, `.lake/packages/pilean`;
- `manual/.lake/packages/leantex`, `pilean`, `pilean-verso-manual` (and verso, subverso, `Cli`, `MD4Lean`,
  `illuminate`, `plausible`, which come with the copied `manual/.lake`);
- `proofs/.lake/packages/leantex`, `pilean`;
- `generator/.lake/packages/*` (filled by `scripts/generator-build.sh` from local sources, below).

Take them with the build folders (`cp -c -R <main>/.lake .lake`, the same for `manual/.lake` and `proofs/.lake`).
When one is missing or at the wrong revision, `cp -c -R` it from the main checkout's folder, or clone it locally
(`git clone /Users/eric/Github/PILean <folder>`, check out the manifest's `rev`, set `origin` to the manifest's
URL; LeAnTeX's pin is only in the package folders, so copy one of those). If Lake finds a folder missing or its
remote different from the manifest's URL, it clones from GitHub: a download. Stop and report instead.

**The generator** (`generator/`, the `vbp` library the app ships): `IDEIL_GENERATOR_SOURCES=<copy of
<session>/keep/generator-sources> bash scripts/generator-build.sh --fresh` fills `generator/.lake/packages` from
local checkouts at the pins (the sources in the script's header: the named folders, the main checkout's
`generator/.lake/packages`, `manual/.lake/packages`, the checkout's own `.lake/packages`, the clones beside the
repository, `/tmp/rok6`) and builds `generator/.lake/build/lib/libideil_vbp.dylib`; `--check` says whether the
built library matches the pins. Three of the generator's sources (`lean_vir`, `proofwidgets`, `verso-slides` at
their pins) live nowhere else on the machine than `<session>/keep/generator-sources/`; without them the bundle
needs `--no-generator`. `<session>` is the overseer's session folder,
`~/.claude/projects/-Users-eric-Github-IDEIL/1b450261-e415-4fa5-af49-8e03106044a4` (read and copy only; outside
the repository and not guaranteed to last).

## Test projects and fixtures under `/tmp`

A restart wipes `/tmp`, and macOS removes files under it that were not opened for three days. Before any suite
that needs them, check each one below (its revision, its built outputs) and rebuild what is missing; the marker
`/tmp/ideil-testprojects.ready` says only that someone once made them. Nothing below is a large download; stop a
step that starts fetching. Lake in a test project only as the toolchain's own
(`$ELAN_HOME/toolchains/leanprover--lean4---v4.36.0/bin/lake`), with `GIT_ALLOW_PROTOCOL=file`, never `lake
update`.

1. **`/tmp/rok6`**: Rokicki's Constant on Lean 4.36.0 (Mathlib `fc4f59e5`), a test copy whose commits
   ("Test copy only: …") move VersoBlueprint to IDEiL's pin; its site in `_out/site`, its generator
   `.lake/packages/VersoBlueprint/.lake/build/bin/vbp` (the site flows' generator when the checkout's own
   `generator/` has no `vbp` build). To move it to another VersoBlueprint revision: `git -C
   .lake/packages/VersoBlueprint fetch /Users/eric/Github/verso-blueprint <rev>` and check it out (`origin`
   stays the manifest's URL), set the revision in `lakefile.toml` and in `lake-manifest.json` (`rev` and
   `inputRev`), commit, then `lake build`, `lake build vbp` and `lake exe vbp build` (the site, with its kernel
   replay). Nothing is fetched when every package is present. Check first that every folder of
   `.lake/packages` is at the revision `/tmp/rok6/lake-manifest.json` names (`git -C .lake/packages/<name>
   rev-parse HEAD` against each package's `rev`; the folder of `«verso-slides»` is `verso-slides`). Those
   revisions are VersoBlueprint's own pins, not IDEiL's root ones: `pilean` `542cdfd7`, `leantex`
   `be3eb1be`, `subverso` `4e04c61d` (IDEiL's `generator/` takes `pilean` and `subverso` at the same
   revisions and `leantex` one commit later, `7af03d4b`), so a comparison with the root manifest shows
   differences that are not a fault. Checked on 2026-11-25: every folder at its manifest revision.
2. **`/tmp/ideil-pilean-example`**: the PILean checkout the `figures` and `figurepage` flows read
   (`APP_FLOWS_PILEAN`, whose default it is), at the root manifest's `pilean` revision, with its example's
   site generator built (`verso/example/.lake/build/bin/example-blueprint`; the example package's default
   target builds only its figures library and leaves the generator as it was). Build it offline: `bash
   tests/gui/pilean-example.sh /tmp/ideil-pilean-example /Users/eric/Github/PILean <packages>`, where
   `<packages>` holds the example's Lake packages at the example's pins (an earlier fixture's
   `verso/example/.lake/packages`). The flows fail, naming that command, when the checkout is missing, at
   another revision or not built by the script (`.ideil-fixture` records the revision built).
3. **`/tmp/r9-books`**: the built Language Reference (source `src/reference` at `496fa422`, build tree, site
   `site/reference` with its `.fingerprint`); `IDEIL_BOOKS_DIR=/tmp/r9-books` for `bundle-app.sh`. A durable
   copy is `<session>/keep/lb2-books-4.36/` (`site/` and `src/`): `cp -c -R` it back and rebuild or restamp as
   below. `books-build.sh --fingerprint reference` prints the fingerprint the site must carry; it covers the
   Reference's pin, the manual's verso and subverso pins, `lean-toolchain`, `scripts/books-build.sh`,
   `manual/BookLinks.lean`, `Ideil/Project/BookLinks.lean`, `Ideil/Core/Url.lean` and `Ideil/UI/Scratch.lean`,
   so a change of any of them makes `bundle-app.sh` refuse the copy. Rebuild offline from the copy's source:
   `IDEIL_BOOKS_DIR=<copy> bash scripts/books-build.sh --force reference` (no `--fetch`; take a gate place
   first). A change whose book output cannot differ may instead have the new fingerprint written into
   `site/reference/.fingerprint` after a rebuilt site was compared with the copy, with the comparison written
   down. Both copies carry `c570b04c…`, the fingerprint of the manual's subverso `27c7e30e`: the Reference was rebuilt offline from the copy's source at that pin and its site compared with the copy built at `4e04c61d` (864 files, only `.fingerprint` differs; `RESTAMP.txt` beside each copy says so). Without any copy, a rebuild downloads the Reference's source (a shallow clone, about
   30 MiB) and needs the owner's permission.
4. **`/tmp/r9-p-fc`**: the ported example project (`OAI.FiniteCongruence`, Lean 4.36.0, its Mathlib packages
   copies of `<session>/keep/mathlib-4.36-packages`), built with the toolchain's `lake build`;
   `PROVED_SHOTS_EXAMPLE=/tmp/r9-p-fc` for `tests/gui/proved-shots/run.sh <out> example` (rows M6 and M7 of
   `docs/proved/MATRIX.md`). The port recipe is in `docs/proved/README.md`, "The example project".
5. **Gone or stale**: `/tmp/pnt7`, `/tmp/ideil-preflight-mathlib` and `/tmp/r8-x2` hold only remnants of their
   `.lake` folders; `/tmp/noper5` and `/tmp/rok5` are of Lean 4.35.0. The checks that read them skip or fail with
   the folder named (`codesite`, the parity runner, `mathlib-check.sh --reuse-preflight`). A Mathlib project
   for them is made from `<session>/keep/mathlib-4.36-packages` (APFS copies, git limited to local
   transports); PrimeNumberTheoremAnd needs small package fetches and the owner's word first.

Then `touch /tmp/ideil-testprojects.ready`. The VS Code test copy is not re-created (a download the owner
allows); the parity runner reads VS Code's recorded figures.

## Gate tools

- `bash scripts/gate.sh --id <ID> …` — a batch's one gate (AGENT-RULES "Gates"); it always runs every fast
  static and documentation check of the quick gate and prints the stages it left to the sentinel; `--manual`
  builds the whole manual and takes a gate place itself, `--proofs` checks the proofs, `--frames` runs the
  digest guards.
- `python3 -I scripts/gate-slot.py take|free <ID>` — a gate place for a heavy run; two at once across every
  checkout.
- `bash scripts/qa.sh --quick` — the sentinel's gate; `bash scripts/qa.sh` the whole gate; `bash
  scripts/accept.sh` both builds, the GUI suites and the home guard.
- `bash scripts/gui-smoke.sh` (the hidden smoke flows and every default flow of `tests/gui/app-flows.list`),
  `bash scripts/gui-regress.sh` (the goldens, 0 px), `bash tests/gui/app-flows.sh <out> [flow…]`.
- `python3 -I scripts/verdict-plants.py check|run <scratch>` — the planted old behaviours of the marks, each of
  which a check must catch; `LeanTests/VerdictOracle.lean` the verdict oracle.
- The static checks the gates run, among them: `lake exe ideil-reach check`, `scripts/product-check.sh
  names`, `scripts/merge-marker-check.py`, the `art-sync` stage, `python3 -I scripts/gen-registry.py --check`,
  the style, brand, purity, layer and documentation checks, `scripts/feature-coverage.sh`,
  `scripts/docs-coverage.sh`, `scripts/api-coverage.sh`, `scripts/release-check.sh --tracked`.
- `bash scripts/proofs-check.sh` — the proofs package, exported with leanexport and checked by con-leche.
- `bash scripts/release-build.sh <folder> … --commit-only` — the published tree as one commit; its tree hash
  is the one `codex/outbound/BRIEF-IDEiL.md` names.

## The real-display tools and their guards

Used only under `bash scripts/gui-lock.sh run --why "<what>" …`, for short stretches, while nobody else needs
the screen.

- `scripts/mac-drive.sh` — the guarded input tool; it requires `IDEIL_PID`, checks the target is frontmost and
  refuses a binary that is not a build output or the test bundle of its own checkout or a `/tmp` copy outside
  every checkout. `edgedrag` is the one real window-edge drag (`docs/QA-GUI.md` "Safety" item 7).
- `tests/tools/wincap/` — the screen recorder (test-only, needs the Screen Recording permission).
- `tests/gui/flicker_run.sh`, `tests/gui/flicker_measure.py`, `tests/gui/flicker_check.sh`,
  `tests/gui/live_present_check.sh`.
- `scripts/fresh-binary.sh` — the drivers refuse a binary that is not the content of a fresh build.

## Where everything is

Design notes `docs/design/`; what "proved" means `docs/proved/`; measurement records `docs/measurements/`;
security of IDEiL's own code `docs/SECURITY.md`, `docs/HARDENING.md`; features `docs/FEATURES.md`; the manual
`manual/` (also in the app: Help ▸ Documentation), its Architecture part the code map; GUI testing
`docs/QA-GUI.md`; non-Lean files `docs/PURITY.md`; third-party code `docs/THIRD-PARTY.md`; the published tree
`scripts/release-tree.sh`, its check `scripts/release-check.sh`, and the release build `scripts/release-build.sh`;
the outside reviewers' briefs `codex/outbound/`.
