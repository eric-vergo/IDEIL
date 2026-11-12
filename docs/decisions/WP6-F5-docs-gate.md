# WP6-F5: the docs build fails on the generator's errors and on an example's warning (QA9-501)

2026-11-12, F-5.

## Problem

`scripts/docs-build.sh` piped `lake exe ideil-manual --output _out` into `tail -3`, so the
generator's exit status was lost. Verso's Manual genre resolves `{ref}` targets while it writes the
site, after `lake build` has passed: an unknown tag prints `No destination found for tag '…'` and
`An error was encountered!`, and `ideil-manual` exits 1 (`Verso.BuildLog.Logger.failIfErrors`), but
the script went on to `docs-build: PASS` and wrote the fingerprint, so the broken site even counted
as fresh on the next run.

Separately, a Lean example (a ` ```lean ` block) with an unused variable produced no warning. That
is Verso's design: `Verso.Genre.Manual.InlineLean.reportMessages` logs an example's non-error
messages as *silent* (they are shown on the page, highlighted, and are not build warnings), so the
manual's `lake build` and its "a warning fails the gate" rule never see them.

## Decision

* The generator's output goes to a log; the build fails, and writes no fingerprint, when
  `ideil-manual` exits non-zero or its log has `No destination found`, `An error was encountered!`,
  `N errors were encountered!`, `error:` or `ERROR` lines. The script then names where each
  unresolved tag is used (`grep` of the manual's sources; Verso names only the tag).
* **Examples are held to "no warnings"**, checked on the generated site: no page may carry Verso's
  `has-info warning` or `has-info error` mark (the highlighted message of an example). Today the
  site has none (34 `has-info information`, the `#eval` results), so this is a guard, not a
  change. An example that must show a warning on purpose would need an allow-list entry, which does
  not exist yet; the fork is not changed (`reportMessages` is shared with every Verso user).
* `docs-build.sh --selftest` (qa stage `docs-selftest`) proves both checks on planted inputs (a
  clean log, an unresolved-tag log with exit 0, a non-zero exit; a page with an information mark
  and one with a warning mark).

## Proof

On this branch (`docs/status/WP6-F5.md`): `See {ref "no-such-section"}[nowhere].` appended to
`manual/Manual/Guide/Markdown.lean` → `docs-build: FAIL (ideil-manual reported errors; no fingerprint
written)` with `used at manual/Manual/Guide/Markdown.lean:59`; a ` ```lean ` block
`def f5Unused (x : Nat) : Nat := 1` in `UiReducer.lean` → `FAIL: Lean examples with a warning or an
error: …/The-Reducer-and-Commands/index.html`; both reverted → `docs-build: PASS (359 pages)`.
