# WP5 forks: verso, subverso, verso-blueprint (`eric-vergo`), branch scheme and upstreaming rules

2026-11-09, P0. Read with `docs/PLAN-5.md` (track S). Everything here was checked against the clones and
GitHub on this date.

## Clones and base revisions

| Repo | Clone | `origin` | `upstream` | Base of `sbs` | Upstream ref of the base |
|---|---|---|---|---|---|
| verso-blueprint | `/Users/eric/Github/verso-blueprint` | `eric-vergo/verso-blueprint` | `leanprover/verso-blueprint` | `4943d3335ffa9221a39949e60836a8ad5dc2a456` | branch `upstream/v4.35.0` (also upstream's default branch and `branch-policy.json`'s `default_dev_branch`) |
| verso | `/Users/eric/Github/verso` | `eric-vergo/verso` | `leanprover/verso` | `304b8561790c50222551c937ce02928df0d5b445` | tag `v4.35.0` (`chore: bump toolchain to v4.35.0 (#1029)`); pinned by verso-blueprint's manifest |
| subverso | `/Users/eric/Github/subverso` | `eric-vergo/subverso` | `leanprover/subverso` | `892d6dc520270b5fb8c1291dd1b131e8c16255ed` | tag `verso-v4.35.0`; pinned by verso-blueprint's manifest |

All three: branch `sbs` created at the base and pushed to `origin` (`git push -u origin sbs`) on 2026-11-09.
Nothing was pushed to `upstream`; no PR was opened anywhere.

Other pins of verso-blueprint `v4.35.0` (inherited by every test project, not forked): verso-slides
`b43d452d8023773b0731899b51bc6d373c17b111` (`v4.35.0`), ProofWidgets4 `df72b02…` (`v0.0.116`), lean-vir
`225218e…`, lean4-cli `c24fe60…` (`v4.35.0`), illuminate `f77493b…`, MD4Lean `31907cc…`, plausible
`dfa4f38…`. Toolchain `leanprover/lean4:v4.35.0` in all three repos.

Upstream heads on 2026-11-09 (for the S4 rebase): verso `main` = `6c2396a` (ahead of the `v4.35.0` tag),
subverso `main`, verso-blueprint `v4.35.0` = `4943d33` (= our base).

## Branch scheme

**Deviation from the approved plan**: the plan says feature branches `sbs/<feature>` plus an integration
branch `sbs`. Git cannot hold both: `refs/heads/sbs` (a file) and `refs/heads/sbs/<feature>` (needs `sbs` to
be a directory) conflict, locally and on GitHub. Since `sbs` is the pinned integration branch, feature
branches use the upstream naming instead:

- `sbs` (integration): what test projects pin. Only merges of feature branches (`git merge --no-ff
  feat/<slug>`) plus at most the one integration-only commit described below. Never rebased once pushed
  (test-project manifests pin its commits); S4's upstream rebase produces `sbs-v2` etc. if needed.
- Feature branches, one per upstreamable change, **off the base revision** (not off `sbs`):
  `feat/<slug>`, `fix/<slug>`, `doc/<slug>`-style per verso-blueprint's `doc/CONTRIBUTING.md` (`feat/`,
  `fix/`, `docs/`, `chore/`; `wip/` stays local). Use the same scheme in verso and subverso. A feature that
  needs another fork's feature (S3 side-by-side needs S1's API) is still branched off its own repo's base;
  its build against the fork comes only through `sbs` (see "Requires"), and its upstream PR waits for the
  dependency's PR.
- Push feature branches and `sbs` to `origin` (authorized). Do not push to `upstream`, do not open PRs
  (opening PRs against `leanprover/*` needs the user's explicit go-ahead).
- Agents work directly in the clones (one S package at a time per repo, so no worktrees needed); if a
  second checkout is needed in verso-blueprint, its AGENTS.md wants
  `python3 -m scripts.blueprint_harness create-worktree <name>` (worktrees under `.worktrees/`).
- Never edit `main`/`v4.35.0` in the clones; `git status` clean and on `sbs` when a package ends.

## Requires: how a test project uses the forks

Verified on 2026-11-09 with Lake 5.0.0 (Lean 4.35.0), both by reading
`~/.elan/toolchains/leanprover--lean4---v4.35.0/src/lean/lake/Lake/Load/Resolve.lean` and by running it
(a scratch project, then `/tmp/noper5`; see `docs/status/WP5-P0.md`):

1. **Root-level requires win.** Lake resolves the dependency graph breadth-first from the root: all of
   the root's direct `require`s are materialized first, and a package name that is already in the
   workspace is reused for every later (transitive) `require` of the same name
   (`resolveDepsCore`: "already handled in another branch"; doc comment of `updateAndMaterializeCore`:
   "Requires written by a user should take priority over those inherited from dependencies"). So a test
   project overrides verso-blueprint's own `require verso`/`require subverso` (and verso-slides' and
   verso's own `require subverso`) by requiring the forks itself:

   ```lean
   require subverso from git "https://github.com/eric-vergo/subverso" @ "sbs"
   require verso from git "https://github.com/eric-vergo/verso" @ "sbs"
   require VersoBlueprint from git "https://github.com/eric-vergo/verso-blueprint.git" @ "sbs"
   ```

   (TOML: three `[[require]]` tables with `git`/`rev = "sbs"`.) Names must be exactly `subverso`, `verso`,
   `VersoBlueprint` (the package names in the manifests). Then `lake update VersoBlueprint verso subverso`
   (selective: mathlib and the rest keep their locked revisions; a bare `lake update` would move Mathlib).
   The manifest then has the three as non-inherited git entries with `inputRev: "sbs"`; after every new
   push to a fork's `sbs`, re-run the same selective `lake update`. Checked result in the scratch project:
   `VersoBlueprint 4943d33 sbs eric-vergo`, `verso 304b856 sbs eric-vergo`, `subverso 892d6dc sbs
   eric-vergo`, everything else inherited from verso-blueprint's manifest.

2. **Local iteration without pushing: `.lake/package-overrides.json`.** Lake reads this file (and
   `lake --packages=<file>`) and replaces manifest entries by name before materializing. A path entry
   points a project at the clone's working tree:

   ```json
   {"schemaVersion": "1.3.0",
    "packages": [
     {"type": "path", "name": "subverso", "dir": "/Users/eric/Github/subverso", "inherited": false,
      "scope": "", "configFile": "lakefile.lean", "manifestFile": "lake-manifest.json"}]}
   ```

   Checked: `lake env printenv LEAN_PATH` then lists `/Users/eric/Github/subverso/.lake/build/lib/lean`.
   The clone builds in its own `.lake` (shared by every project overriding it: same toolchain, fine). The
   file is untracked and per-project; delete it before an acceptance run, which must use the pushed `sbs`.

3. **Integration-only commit on verso-blueprint `sbs` (optional, not needed with 1).** If a project should
   get the forks by requiring only verso-blueprint, `sbs` may carry one commit `chore: require the sbs
   forks of verso and subverso` that changes verso-blueprint's `lakefile.lean` requires to the forks **and
   regenerates its `lake-manifest.json`** (`lake update verso subverso` in the clone). Both are needed:
   inherited entries come from the dependency's *manifest*, not its lakefile (`addDependencyEntries`).
   This commit never goes on a feature branch and is dropped from every upstream PR. Decision for P0: not
   made; test projects use mechanism 1, which works without it.

What must be reverted or dropped in upstream PRs: any fork URL (`eric-vergo/...`) in a lakefile or
manifest, the integration commit of (3), and the test-project lakefile edits (which never leave `/tmp`).
Feature branches themselves keep upstream requires, so a verso-blueprint feature that needs a new
verso/subverso API cannot pass upstream CI until that API is released upstream: the PR order is
subverso → verso → verso-blueprint, each waiting for the previous one's release tag.

## Upstreaming rules (from the repos)

### verso-blueprint (`AGENTS.md`, `doc/CONTRIBUTING.md`, `branch-policy.json`)

- `branch-policy.json` (version 2): `default_dev_branch = "v4.35.0"`, `required_backport_branches = []`,
  one release target `v4.35.0` (toolchain `v4.35.0`, `verso_ref` `v4.35.0`, deploys Pages). Our base *is*
  the default-development branch, so feature work is allowed (a checkout whose `lean-toolchain` line
  differs from `default_dev_branch` is backport-only). Check with
  `python3 -m scripts.blueprint_harness release-status` /
  `python3 -m scripts.blueprint_harness require-branch-role default_dev`.
- Branch names `feat/<slug>`, `fix/<slug>`, `docs/<slug>`, `chore/<slug>`, local-only `wip/<slug>`; paired
  backport branches `fix/backport-<release-marker>-<slug>`.
- Commits and PR titles: Lean upstream form `type: summary`, types `feat fix doc style refactor test chore
  perf`, no scope (`feat(x):` is wrong), imperative, lower-case first letter, no final period.
- PRs: body starts `This PR ...`; generate the scaffold with `python3 -m scripts.blueprint_harness
  prepare-pr`; no tool prefixes like `[codex]`; no validation transcripts; with no required backport line
  (today), ordinary PRs need no `Backport <release>:` lines. When a backport line is required later,
  source/scripts/tests/templates/config/runtime-asset changes need paired backport PRs built with
  `git cherry-pick -x` (`prepare-backport-pr <release> --main-pr <pr>`); docs/metadata-only may be
  `exempt:`.
- Development model: no compatibility promised (APIs, schemas, CLI, browser APIs); no compatibility
  layers; keep each change coherent: update tests, docs (`doc/MANUAL.md`), templates, examples and the
  reference blueprints together.
- Docs must describe `lake exe vbp build` as the user interface; no Python or Graphviz requirement for
  normal use; separate current from planned behaviour.
- Style: avoid duplication, one source of truth per datum, descriptive names, no new inductives unless
  needed; authorship headers name the human driving the work (Eric), not the AI.
- Tests to run: `scripts/lean-low-priority lake build`, `scripts/lean-low-priority lake test`
  (`VersoBlueprintTests` is the `test_driver`), `./scripts/generate-test-blueprints.sh` +
  `./scripts/validate-test-blueprints.sh` (rendering fixtures incl. `preview_runtime_showcase`), browser
  regressions under `tests/browser` (pytest + Playwright), `./scripts/validate-reference-blueprints.sh`
  (the reference catalog, which includes `ejgallego/verso-noperthedron`; heavy: Mathlib). Long Lake runs
  go through `scripts/lean-low-priority` (shared artifact cache under `.worktrees/_lake-artifact-cache`).
- Upstream-backlog items for verso go in `doc/roadmap/cards/UPC-*` (not GitHub issues).
- AGENTS.md says feature branches are local-only unless the user asks for a push: the user has asked
  (pushes to `eric-vergo` are authorized by the round-5 plan).

### verso (`README.md` "Contributions", `.github/workflows`)

- Contributions: "get in touch with David Thrane Christiansen and discuss your plans ahead of time";
  extensions that need no Verso change are preferred (open an issue for a missing extension point). So
  S2 should be generic and small, and S3 should not hard-depend on S2 where verso-blueprint can do it
  itself (it already injects its own CSS/JS).
- Release note required for significant PRs: a module under `doc/UsersGuide/Releases/Entries/` with
  `release_note` (`version` = the version under development: `⟨4, 36, 0⟩` while `lean-toolchain` names
  the stable 4.35.0, `breaking`, `tag`, `prs`) and a `#doc`; else a `No-Changelog: <reason>` line in the
  PR body.
- CI: commit-convention check (PR title `type: summary`, same Lean types), copyright header on every
  `.lean` under `src/` and `test-projects/` (`/-\nCopyright (c) <year> Lean FRO LLC…` style: new files
  need a `/-` `Copyright …` header first), no bare `import Lean`, trailing newlines, prettier for JS/CSS,
  `lake test -- --test-options --verbose --wfail …` (needs inkscape for `--check-tex`; locally run
  `lake test` and note the TeX check), `lake exe demosite`, `lake exe simplepage`, `lake exe
  tutorial-example`, `./generate.sh` (the manual), browser tests (`uv run --project browser-tests …`),
  `npm ci && npm run typecheck:widget`, consistent subverso manifests across test projects.
- Branches: `main` works with Lean releases, `nightly-testing` with nightlies; the `v4.35.0` tag is our
  base, PRs go to `main` (S4 rebases the feature branches onto `upstream/main` before preparing them).

### subverso (`README.md`, `.github/workflows`)

- Data formats are explicitly not a public API ("use SubVerso itself to read and write the data"), so S1
  adds an API, not a format consumers parse.
- Broad Lean-version compatibility: CI builds on every Lean release since 4.0.0 via the `no-modules`
  demodulized branch (`demodulize.py`); new code must compile on old toolchains after demodulizing (no
  new-only APIs without guards). Run `lake build`, `lake exe subverso-tests`, and the demo projects
  (`demo/`, `demo-toml/`).
- formalities: no bare `import Lean`, copyright headers on `src/ demo/ demo-toml/` `.lean` files, no
  orphan modules (`lake query SubVerso:orphanMods` must be empty: import new modules from
  `SubVerso.lean`).
- Commit/PR titles in the same `type: summary` form (follow verso's convention; subverso has no written
  rule).

## License finding (recorded, not resolved)

- verso and subverso: Apache-2.0 (`LICENSE` at the root, GitHub license metadata Apache-2.0).
- verso-blueprint: **no LICENSE file at the root, and none in any commit** (`git log --all -- LICENSE` is
  empty). `gh api repos/leanprover/verso-blueprint/license` → 404 "Not Found" (GitHub detects no license;
  repository `license` field is null). All 110 `.lean` files under `src/` carry the header
  `Copyright (c) 2025 Lean FRO LLC. All rights reserved. / Released under Apache 2.0 license as described
  in the file LICENSE.` (authors Emilio J. Gallego Arias, David Thrane Christiansen), i.e. the intent is
  Apache-2.0 but the referenced file is missing. `package.json` has no `license` field. Our fork adds
  nothing license-related; new files we add carry the same header form (with Eric as author). Worth a
  question upstream (an issue needs the user's approval).
- Codicons (V1): `microsoft/vscode-codicons`, icons/font under CC-BY-4.0, code under MIT (see PLAN-5 V1).
