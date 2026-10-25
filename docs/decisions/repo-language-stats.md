# GitHub language bar: count only the app

## Problem

The user wants GitHub's language percentages to show how much of IDEIL is Lean. Linguist
counts every programming-language file in the repository: the Playwright/node-pty harness
(JavaScript), the pexpect pty tests (Python) and the scripts (Shell) are 27% of the bytes but
not part of the IDE. Files hit by `.gitignore` are not in the repository at all, so ignoring
cannot be the mechanism.

## Decision

`.gitattributes` marks `tests/`, `scripts/`, `native-test/` and `rt-test/` as
`linguist-vendored`, the attribute that removes a path from the statistics while keeping it
in the repository, search and diffs. `docs/` and `vendor/` are already excluded by Linguist's
defaults. The C shims in `c/` and `mac/launcher.m` stay counted because they are part of the
app and are the honest non-Lean remainder (`docs/PURITY.md`). No directory was moved: a move
would have touched every script, the harness, and most docs for the same result.

Measured with a local approximation of Linguist (bytes per language over tracked files):

| | Lean | C | Objective-C | Python | Shell | JavaScript |
|---|---|---|---|---|---|---|
| before | 67.9% | 4.9% | | 11.0% | 9.6% | 6.6% |
| after | 91.4% | 7.3% | 1.4% | | | |

GitHub recomputes the bar on push; it can take a few minutes to update.
