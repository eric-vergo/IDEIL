# WP6-C1: the style gate

Round 6, package C1 (`docs/PLAN-6.md` "C1 — Style gate"). Owner's intent: "Update code to follow
mathlib/lean standards for formatting, commenting, documentation." Decided before C1: Apache 2.0 +
the Mathlib-style header on every Lean file, no internal ticket references in comments, 100 columns,
a module docstring in every file, a docstring on every public declaration, a gate in `qa.sh`. C1
builds the gate, the guide (`docs/STYLE.md`) and the work list (`docs/review/STYLE-WORKLIST.md`);
the style pass itself is C2.

## 1. Two checkers, split by what they need to see

* **Text rules** (`scripts/style-check.sh` → `scripts/style-check.py`): header, module docstring,
  line length, ticket references, whitespace, blank lines, three syntax spellings. These are
  properties of the text, so the check reads the text: it runs in under a second without building
  anything and can be run on a fixture tree (`--root`). Python, not Lean, for the reason the purity
  gate gives for its own checker: a gate that must run before and without a build, doing text
  processing with the standard library. The one piece of real work is a scanner that classifies
  every character as code, string literal, comment, docstring, module docstring or Verso text
  (nested block comments, escapes and string gaps, raw strings, char literals such as `'"'`, the
  `{…}` holes of `s!` / `m!` / `f!` strings, everything after a `#doc` line is Verso text).
* **Docstrings** (`lake exe ideil-doc-check`, `LeanTests/DocCheck.lean`): whether a declaration is
  public, generated, an instance or a `where` helper is a fact about the elaborated environment, not
  the text. The checker imports the built `.olean`s and asks Lean (declaration ranges, the docstring
  extensions, the instance attribute, projection and structure info). It lives in `LeanTests/`
  (test tooling, like `FeatureDump`), is not a default target, and D4's API gate reuses it through
  `--tsv`.

## 2. What "public" means

The exemptions are exactly those of Lean core's `linter.missingDocs` (read from
`src/lean/Lean/Linter/MissingDocs.lean` in the 4.35 toolchain), so that switching that linter on at
the end of C2 (plan, C1 item 3) reports nothing the doc-check did not:

* checked: `def`, `abbrev`, `opaque` (incl. `partial def`), `axiom`, `initialize` refs, `inductive`,
  `structure`, `class`, inductive constructors, structure / class fields;
* exempt: `private`; theorems; instances; `deriving` output; generated declarations (no declaration
  range: recursors, `casesOn`, `noConfusion`, `ctorIdx`, …); internal names (`_…`, `match_`,
  `proof_`, `eq_`); a structure's `mk`; `extends` projections; `where` / `let rec` helpers
  (declaration range inside the parent's).

Two cases where the environment cannot see what the syntax-based linter sees, both on the safe
side: a field the linter skips because it re-declares an inherited one is checked here (none exist
today); and a `where` helper with its own docstring is exempt here as there. The built-in fixture
(`--selftest`, elaborated in-process with `Lean.Elab.runFrontend`) pins every case: 25 declarations,
the 9 that must be reported, and the naming report.

## 3. One process per import group

IDEiL's modules import `Lean`, and the executable roots (`Main`, `EngineMain`, `IdeilGui.Main`, the
test drivers, the doc-check itself) each declare `main`, so no two of them can share one environment:
the modules without `main` are one import group, each root is its own. Importing the groups (eleven
at the time) in one process held every environment mapped: 13 GB peak footprint, measured with
`/usr/bin/time -l`.
The checker now runs itself as a child per group (`--entries FILE…`, rows on stdout): peak
footprint of the parent 13 MB, each child about one `import Lean`; 6–10 s for the whole tree.

## 4. Ticket references

`TICKET` in `style-check.py`: `WP…`, `QA<n>-…` / `QA-<n>`, `USR<n>`, `VIS-<n>`, `T5-…`, `F-<n>` /
`F-<letter>`, `round <n>` (any case, also `round-<n>`), in comments, docstrings, module docstrings and
Verso text, never in string literals (test check names keep the ids that link them to
`docs/qa/BUGS.md`). Round 6 also writes bare package ids (`E2b:`, `(U11)`, `-- B4`, `-- A3 begin`).
Those are ambiguous in general (`F12` is a key, `M2` a chip), so `TICKET_BARE` flags them only where
they can only be a reference: a comment's first word followed by `:`, alone in parentheses, alone at
the end of a comment, or a hot-spot marker; `F` is excluded (function keys). About 770 hits. A scan
of bare ids in other positions found ~1,100 more candidates, most of them function keys and
mouse-button names: not machine-checked; the checklist in `docs/STYLE.md` covers them. Exception: a
`docs/…` path in a module docstring may contain a ticket id (it is the only name of the decision
file a "References" section points to); not in `--` comments or declaration docstrings.

## 5. Enforcement

`scripts/style-enforced.txt` (empty at the start): one selector per line, a directory ending in `/`,
a glob (`*` within a segment, `**` across) or a file. Both checkers read it; the report modes fail
only for violations under it, `--enforce` with no paths checks exactly it. Globs were needed because
C2c and C2d split `Ideil/UI/` by file name. Package names (`--package C2c`) are a convenience for the
style pass's agents, defined once in `style-check.py` (`PACKAGES`, first match wins, so C2d is "the
rest of `Ideil/UI`"); the enforced list uses plain paths so it stays meaningful after round 6.

`qa.sh` gets two stages after `engine-unit` (by then the test libraries are built):
`style` (self-test, then the report) and `doc-check` (builds the doc-check and the three test
drivers no other stage builds — `ideil-kernel-test`, `ideil-rt-test`, `ideil-interp-test`, 2–3 s when
current — then its self-test and report). Neither writes outside the log, so several worktrees can
run them at once. X3 is restructuring the stage wiring for parallel runs; C1's change is the two
`stage` lines and one word in the header comment.

## 6. `--fix-safe`

Only fixes that cannot change what Lean reads: insert the header where there is none, strip trailing
whitespace and CR, expand tabs in comments, collapse blank-line runs, normalise the final newline,
each **outside string literals** (a trailing space or tab inside a multi-line string is part of its
value; it is reported for a hand fix) and blank lines not in Verso text. Never a rewrap, never a
generated file (the sync stages compare those with their generator; the generator is fixed instead:
`gen-abbrev.py`, `gen-theme-vscode.py`, `gen-codicons.py`; `purity-doc.py chapter` already emits the
header). It refuses to run without a selector, so nobody mass-edits the tree by accident. Checked by
the self-test (each fixable fixture becomes clean, the code tokens and string literals are
unchanged, a second run changes nothing) and by a dry run over the whole tree on 2026-11-11: 311
files would change, none of them in a code token, nothing fixable left.

## 7. Rules beyond the plan's list

The plan's rules are all there (header, imports-then-module-docstring, 100 codepoints, tickets
outside strings, tabs, trailing whitespace, final newline). Added because they are Mathlib's,
machine-checkable and nearly free here: `crlf` (Mathlib `ERR_WIN`), `blank-lines` (Mathlib separates
declarations by one blank line; 22 runs today), `syntax` (`$`, `λ`, `by` alone on a line: 0 today,
kept at 0). Mathlib's URL and import-line exemptions from the line limit are adopted. A Verso
document's `#doc` title stands for its module docstring.

## 8. Mathlib conventions not adopted

The table at the end of `docs/STYLE.md`: the module system (`module` / `public import`), theorem
docstrings, `↦` over `=>`, the no-empty-lines-in-declarations linter, sorted imports, per-file author
lists, the long-file linter, the Unicode allow-list linter, the "Main results" / "Tags" sections.
Each with its reason; none of them is a readability rule this codebase lacks today, and each would
add churn without telling a reader more.

## 9. Other choices

* `LICENSE` (added by E, `1d24a85`) is the apache.org text of the Apache License 2.0 (202 lines):
  compared with Batteries' copy (`/tmp/rok5/.lake/packages/batteries/LICENSE`) the only differences
  are apache.org's leading blank line and the appendix's example notice, which names "2026 Eric
  Vergo" instead of "[yyyy] [name of copyright owner]". Not re-added.
* The research slices (`IdeilNative/`, `IdeilSys/`, `Ideil/Rt/Bignum.lean`) are gone (B4); every list
  here is cut from the current tree. `LeanTests/Rt.lean`, `Interp.lean`, `Kernel.lean` still exist and
  are covered.
* `tests/**/*.lean` are test inputs (their bytes are what the tests read: `crlf.lean`, `bad_utf8.lean`,
  lexer samples) and are not checked.
* `ideil-doc-check` does not cover `manual/` (a separate Lake package; its build already fails on
  warnings); `style-check` does.
* Naming is a report (`--naming`), never a failure: renames move call sites and the plan limits C2 to
  the renames B1 listed. One report today (`Ideil.Rt.Interp.Prim.P`).
