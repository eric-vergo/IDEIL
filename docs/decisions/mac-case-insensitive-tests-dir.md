# Decision: Lean unit-test roots moved from `Tests/` to `LeanTests/`

**What.** `Tests/Unit.lean` and `Tests/Kernel.lean` are now `LeanTests/Unit.lean` and
`LeanTests/Kernel.lean`; the `ideil-test` and `ideil-kernel-test` exe roots in `lakefile.lean`
changed accordingly. Nothing else moved.

**Why.** The build now runs on macOS, whose default file system is case-insensitive. There
`Tests/` (Lean) and `tests/` (Python, harness, fixtures, scenarios) are one physical directory.
Git keeps both spellings in the index, but a *new* file created under `tests/` shows up to
`git add` as `Tests/...`, because that is the on-disk name. WP-05's agent hit this and had to
stage with `git update-index --cacheinfo`. A commit with a mis-cased path would silently land the
file in the wrong directory on a Linux checkout (where `tests/pty` discovery would miss it).

**Consequence.** No directory in the repo differs only by case any more. Older status files still
mention `Tests/Unit.lean`; they describe the history and were left alone. Agents can use plain
`git add` again.
