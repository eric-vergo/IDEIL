# WP3-U7 status: diff view and Comparator audit

**Done.** A read-only side-by-side diff tab (`DocKind.diff`): left line on the removed colour,
`│`, right line on the added colour, right-hand line numbers and `-`/`+`/`~` in the gutter, the
cursor / `Ln N` / scrolling as in a text tab, Esc closes it without a prompt, no engine. Opened by
"Git: Diff with HEAD" (palette and the macOS Go menu; left = HEAD, right = the buffer, tab
`a.lean ⇄ HEAD`), "Compare: Active File with…" (quick open picks the other file; tab
`a.lean ⇄ b.lean`) and the Comparator audit. The LCS is bounded by a 4 M cell cap (4 MB
direction table); above it the middle is compared line by line and the message says so.
"Comparator: Audit Challenge vs Solution" finds the pair (sibling of the active file, else the
scan), opens both, asks the engine for each file's `auditDecls` in turn (switching tabs
automatically; answers cached per path and text), then shows the verdict (`✓ Solution matches:
N declarations, 0 sorry, axioms of <main>: …` / `✗ Solution differs: …`) and one row per
declaration in the panel's Audit tab (Enter jumps into the Solution), and opens the
Challenge ⇄ Solution diff. With the external engine (or none) it says the audit needs the
embedded or supervised engine and still opens the diff.

Files: `Ideil/Edit/Diff.lean`, `Ideil/UI/Diff.lean`, `Ideil/UI/RunDiff.lean` (new);
`Ideil/UI/{State,AppMsg,App,Commands,Run,Update,View,Panel,RunPanel,RunMenu,Theme,ThemeSpec}.lean`
(hooks), `IdeilGui/Menu.lean` (one line), `LeanTests/Unit.lean` (`DiffT`, `themeDiff`),
`tests/engine/fixtures/comparator/{Challenge,Solution}.lean` + `.audit.expected`,
`tests/engine/run.sh` (U7 block), `tests/scenarios/69_diff_view.txt`,
`tests/scenarios/70_comparator_audit.txt`, `tests/scenarios/README.md`, `docs/MAC-APP.md`.
Decision: `docs/decisions/WP3-U7-diff-audit.md`.

Deviations: no quick pick when no pair is found (a message); definitions compared by type only;
no identical-line folding; scenarios 69/70 (not 55).

Open (for QA-3): Rokicki's real pair runs on the external engine until its toolchain is bumped,
so there the audit only says it needs the embedded/supervised engine and opens the diff; the
real verdict needs E-side support (or the toolchain bump). Mathlib-sized files: `auditDecls`
waits for the whole file (goal timeout) per side. Large diffs over the cap align positionally
(no hunk anchoring). A file opened read-only (outside the workspace) cannot be audited.
