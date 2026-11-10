# WP5-S3: reproducible Blueprint output

2026-11-09, S3. Code: `eric-vergo/verso-blueprint` `feat/reproducible-output`. Consumer: B9 (freshness).

## What differed between two builds

Measured on `/tmp/noper5` (sites built twice with `lake exe vbp build --output …`, `diff -rq`): **only
`html-multi/index.html`**, and only the title-page build metadata's "Compiled" timestamp. The manifest
(`-verso-data/blueprint-manifest.json`) is stable between builds of the same checkout but records
absolute realpaths (`/private/tmp/noper5/Chapters/Cayley.lean`), so it changes when the project moves
(e.g. a fresh `/tmp` clone, another user's checkout). Git commit/subject change on every commit even
when no blueprint input changed.

## Options (as implemented)

| Generator flag | Effect |
|---|---|
| `--omit-build-time` | no "Compiled" item in the title-page build metadata |
| `--omit-git-metadata` | no project/upstream commit + subject, no versions of *path* dependencies read via Git; versions pinned in `lake-manifest.json` and repository links stay |
| `--relative-source-paths` | `sourceLocation.location.path` in `blueprint-manifest.json` relative to the generator's working directory (realpath) when the file is under it |
| `--reproducible` | all three; also accepted by `lake exe vbp build --reproducible`, which forwards it |

Lean-level: `blueprintMainWithPreviewData … (reproducibility := ReproducibilityOptions.all)`; CLI flags
are OR-ed with that value. `BuildMetadata.compiledAt/commit/subject` became `Option String` (API change,
allowed by the repo's "no compatibility promised" rule; the one in-repo test constructing it was updated).

Not covered on purpose: the GitHub source links inside Lean code panels (`…/blob/<commit>/…`) are
computed when the chapters are elaborated (they are in the `.olean`s, not in the generator), so they
follow the project's commit. They are identical between two builds of the same commit, which is what
"unchanged project" means here; B9 should fingerprint inputs (as PLAN-5 says), not the site.

## Test

`tests/VersoBlueprintTests/BlueprintMainWrapper.lean`: a document with a `(lean := "Nat.add")` node is
generated twice into fresh directories with `--reproducible`; every file is compared byte for byte; the
manifest has `"path":"tests/VersoBlueprintTests/BlueprintMainWrapper.lean"` and no absolute path under
the working directory; the title page has build metadata without "Compiled". Plus option-parsing,
`relativeToRoot` edge cases (`/root/projX` is not under `/root/proj`), metadata HTML without time/commit,
and `vbp build --reproducible` parsing/help text in `tests/VersoBlueprintTests/Vbp.lean`.

Real projects: see `docs/status/WP5-S3.md` (Noperthedron and Rokicki built twice with
`--reproducible`, `diff -r` empty).

## Upstream

Self-contained, one commit on `4943d33`. PR title `feat: add reproducible output options to the
generator and vbp build`.
