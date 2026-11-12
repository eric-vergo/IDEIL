# WP6-H1: the per-file header

Round 6, package H1. Decided by the owner: the per-file header carries no copyright line.

## Decision

Every file written for IDEiL starts with the licence reference and the authors, nothing else. For
Lean files, exactly:

```lean
/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
```

Other languages use the same two content lines in their comment syntax (`//` or `/* */` in C and
Objective-C, `#` in shell and Python, `//` in JavaScript, `<!-- -->` in HTML and the plist).

* **The licence is the `LICENSE` file** (standard Apache License 2.0 text, not edited). The header
  points to it; it does not restate a year or a holder.
* **Authors**: Eric Vergo (Two-Circle Solutions) and Claude (Anthropic), who wrote the code together.
* **Vendored and third-party files** (`vendor/**` and whatever the ledger in `docs/PURITY.md` marks as
  third-party) keep their own headers and notices untouched. `docs/THIRD-PARTY.md` and the app's
  Credits keep the third-party notices as they are.
* The app's About panel string (`NSHumanReadableCopyright`) says `Released under the Apache License
  2.0`.

## Gates

* `scripts/style-check.py`, rule `header`: requires exactly the four Lean lines. The former five-line
  header (with `Copyright (c) 2026 Eric Vergo. All rights reserved.`, authors `Eric Vergo`) is a
  fixable violation: `--fix-safe` rewrites it into the new header, only when the first comment block
  is exactly that; any other differing block is "malformed" and fixed by hand.
* `scripts/purity-doc.py`: the non-Lean check requires the two new lines in each language's comment
  syntax, followed by a purpose comment, and rejects a header that still has the copyright line.
* The generators that emit a header (`scripts/purity-doc.py chapter`, `scripts/docs-reference.sh`) emit
  the new one. The three table generators emit files without a header (their module docstring only).

History (`docs/NIGHT-LOG-*.md`, earlier decisions and status files) keeps describing the old header.
