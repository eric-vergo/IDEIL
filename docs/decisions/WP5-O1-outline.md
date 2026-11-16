# WP5-O1: the Lean outline everywhere (external engine symbols, syntactic outline)

2026-11-09. User report: a Lean file from a project whose `lean-toolchain` (4.34.1) differs from
IDEIL's (4.35.0) runs on the external engine (`guardEngine`, F-A QA6-A11), and the GUI's sidebar
OUTLINE said `(symbols unavailable)`, Ctrl-T `No symbols`. Wanted: the outline there, and an
instant syntactic outline for Lean in all cases that the engine's answer then replaces.

## Decisions

1. **External engine symbols via `textDocument/documentSymbol`** (`Ideil/Engine/External.lean`,
   `symbols`, `symbolsOfJson`). Both answer shapes are accepted: hierarchical `DocumentSymbol[]`
   (what Lean's server sends; children give the depth) and flat `SymbolInformation[]` (entries
   with a `location`; sorted by position, depth = number of earlier symbols whose range contains
   the entry, selection = range). Kinds are mapped exactly as `Embedded.flattenSymbols` does:
   LSP `namespace` named `<section>` is a `section`, any other `namespace` (also a named
   `section`) a `namespace`, everything else a `declaration`. Positions are converted with the
   text of the version the request was made for. On `tests/engine/fixtures/features.lean` the
   external answer is byte-identical to the embedded `features.symbols.expected`.
2. **Routing.** `EngineBridge` sends `.symbols` nav requests to the external engine like to the
   others; every other nav feature keeps its "Not available with the external engine" refusal.
   `RunChrome.kick` no longer bails out for `external`. `ideil-engine --symbols` works with
   `--engine external` (it printed `unavailable`).
3. **Ask only while the engine is idle.** `startNav .symbols` answers "none yet" (empty, so the
   doc is not marked answered and `kick` asks again after `retryMs` = 3 s) while
   `eng.status.busy`. Reason: Lean's server answers `documentSymbol` only after the whole file is
   elaborated (`cmdSnaps.waitAll`), so a request while busy blocks a nav slot until the timeout;
   and the embedded engine's answer while busy is only the finished prefix, which used to be
   cached as the outline of that version. The syntactic outline covers the busy time.
4. **Syntactic Lean outline** (`Ideil/UI/OutlineLean.lean`, `Outline.symbols .lean`):
   - recognises a command only as the first token of a line (after comments, doc comments,
     `@[…]` and modifiers `private protected public noncomputable unsafe partial nonrec meta
     scoped local`): `namespace`, `section` (named / anonymous, also `noncomputable section`),
     `end [A.B]` (closes that many name components, or a `mutual` block), `mutual`, and
     `def theorem lemma abbrev instance structure class (inductive) inductive coinductive
     opaque axiom example`. Other commands (`open`, `variable`, `set_option`, `#check`, … at
     column 0, `/-! … -/`, `deriving instance`) end the previous declaration; column 0 because
     `open … in` / `set_option … in` are tactics too;
   - mirrors the server's `handleDocumentSymbol` so kinds and glyphs agree (`{}` namespace and
     named section, `§` anonymous section, `ƒ` declaration), names (`instance <signature>` with
     the blank before `:=`/`where` as the server's reprint, `example`), depths and ranges (from
     the doc comment / first attribute or modifier to the end of the last token; a namespace to
     the end of its `end`, or of the file). Codepoint columns, as the buffer;
   - skips comments (nested block comments), doc comments, strings (also `s!"…"`, multi-line),
     raw strings `r#"…"#` and character literals (`'"'`), across lines;
   - speed: one tail-recursive pass over each line's UTF-8 bytes (no `Array Char`, no spans, no
     per-byte state tuples; a first version over `Lex`-style mutable loops took 140 ms on 50k
     lines); strings only for a line's first word and for names. 39–42 ms for the 50k-line
     template of the `50k first frame` check on the M2 Ultra; checked `< 150 ms`
     (`docs/decisions/mac-m2-ultra-timing.md`: the threshold for a full pass over 50k lines).
5. **Lifecycle** (`RunChrome.synKick`, new `EditorDoc.symbolsSyn` / `symbolsSynAt`, appended):
   for a Lean tab whose shown symbols are empty or syntactic, the scanner runs once per
   `editGen` (above 10000 lines at most every 250 ms), *without* touching `symbolsGot` /
   `symbolsAsk`, so the engine request still goes out. Read-only tabs and `engine: off` get it too
   (they make no request). A non-empty engine answer replaces it (`RunNav`, `symbolsSyn := false`),
   merged with the scanner's declarations since WP5-O1b (decision 9); an empty answer keeps it. Once the engine has answered, later edits keep the engine's (stale)
   outline until its next answer, as before WP5-O1: going back to the syntactic one and then to
   the engine's again on every edit would flicker. An equivalent answer leaves the rows
   unchanged (names, kinds, depths match; only range ends may differ).
6. **Ctrl-T** opens with the tab's outline (syntactic until the engine answered) and keeps it
   when the answer is empty; an equal answer keeps the selection (QA6-222 rule).
7. **OUTLINE texts**: `(symbols unavailable)` only for a read-only / `engine: off` tab whose
   outline was never computed; computed but empty there: `(no symbols)`; an engine tab
   (embedded, supervised, external) waiting: `(no symbols yet)`.
8. **Paths with a space and an apostrophe**: `Engine.pathToUri` (`System.Uri.pathToUri` of the
   real path) escapes both (`%20`, `%27`); the 4.34.1 server answers diagnostics, goals and
   symbols for the escaped URI, and `lake setup-file` builds an import of the package there. No
   fix needed; `tests/engine/run.sh` and the GUI script now run in such a folder.

9. **Merge (WP5-O1b, 2026-11-09, overseer decision).** Lean's server lists only
   `Lean.Parser.Command.declaration` commands: nothing inside `mutual … end`, and not Mathlib's
   `lemma` (its own syntax kind). Checked on Lean 4.35.0 with Mathlib v4.35.0
   (`textDocument/documentSymbol` of a file importing `Mathlib.Tactic.Lemma` sent to `lake serve`):
   `theorem` and `def` rows are listed, `lemma` (also with a doc comment and `@[simp]`) and both
   declarations of a `mutual` block are not. The scanner lists them, so under WP5-O1 they
   disappeared when the answer arrived. Now a non-empty answer for a Lean tab is merged
   (`Outline.mergeLean`, called from `RunNav.engineOutline`):
   - the engine's rows are kept as they are;
   - a scanner *declaration* is added when no engine declaration has its name line (`selection`
     start line), or its name and start line. Matching on the name line as well as the overseer's
     "name and start line" means an engine row whose name is printed differently (an
     `instance` signature) or whose range starts earlier (`open … in`, doc comment) is never
     duplicated. Scanner namespaces and sections are never added: the server lists all of them,
     and the `end B` after `namespace A.B` difference below would duplicate them;
   - added rows go in source order (one merge pass over the two position-sorted lists), with
     depth one more than the innermost engine namespace / section row containing them (0 at the
     top level);
   - the scanner rows are the shown syntactic outline when it was computed for the current
     `editGen`, otherwise a fresh scan of the current text (once per answer);
   - an answer to a request made for an older `editGen` (`symbolsAsk`; lines may have moved) adds
     only declarations whose *name* the answer lacks, so moved lines cannot duplicate rows;
   - Ctrl-T lists the merged outline.
   Effect: the rows the user saw in the syntactic outline stay when the answer arrives (no
   flicker: `mutual` / `lemma` rows keep their place and depth), and the engine's names, kinds
   and ranges win where both have a row. Languages other than Lean are unchanged (no engine).

## Known differences between the syntactic and the engine outline

- Inside `mutual` and for `lemma`: merged since WP5-O1b (decision 9). The rows come from the
  scanner, so their ranges are the scanner's.
- `end B` after `namespace A.B` (closing fewer components than opened): the server splits the
  entry, the scanner just shortens it.
- `open X in` + declaration: the server's range starts at `open`, the scanner's at the keyword.
- An interpolated string with a `"` inside a hole (`s!"{"a"}"`) and a multi-line `@[…]` are
  approximated.

## Other external-engine features (not done; for a later package)

Lean's server answers these per snapshot (no whole-file wait), so they would follow the
`goalsAt` / `symbols` pattern in `External.lean` plus removing the refusal in `EngineBridge`:

| feature | LSP request | cost | notes |
|---|---|---|---|
| hover | `textDocument/hover` | small (≈1 h) | Markdown: split the ```lean block (signature) from the doc |
| go to definition | `textDocument/definition` | small–medium | `LocationLink[]`, URI → path, the other toolchain's sources are read-only (`uiLocation` already decides) |
| references | `textDocument/references` | small | answers other files too (ileans); filter to this file as the embedded engine does |
| semantic tokens | `textDocument/semanticTokens/full` | medium | legend + delta encoding to `Engine.Tokens`; UTF-16 columns |
| completion | `textDocument/completion` (+ `completionItem/resolve`) | medium | edit ranges in UTF-16, kinds mapping |
| rename | `textDocument/rename` | medium | a multi-file `WorkspaceEdit`: refuse or filter to the in-file rename IDEIL offers |
| code actions | `textDocument/codeAction` (+ resolve) | medium–large | edits, "Try this" actions, preferred flags |
| structured goals, goal hover (E2), audit / decl status, scratchpad | `$/lean/rpc/*` (interactive goals, widgets) or none | large | needs an RPC session and `TaggedText` decoding; audit and scratch have no LSP equivalent |

## Consequences

- Updated checks: `LeanTests/PerTypeLanguages.lean` (`.lean` has an outline), `LeanTests/QuickOpenChromeRegressions.lean`
  (external tab: `(no symbols yet)`), scenario `45_nav_external` (Ctrl-T lists symbols),
  `tests/engine/run.sh` (`--symbols` out of the external-unavailable loop).
- New: `LeanTests/LeanOutline.lean` (`ideil-gui-test`), `tests/fixtures/oldtc` (pinned to
  4.34.1; `run.sh` and `gui-smoke.sh` skip it when that toolchain is not installed), scenario
  `95_outline_external`, GUI script `tests/gui/outline_external_mouse.txt` in `gui-smoke.sh`.
- WP5-O1b: `Outline.mergeLean` (`Ideil/UI/OutlineLean.lean`), `RunNav.engineOutline`; checks
  `O1b *` in `LeanTests/LeanOutline.lean` (merge, state, Ctrl-T); scenario `95_outline_external`
  and `tests/gui/outline_external_mouse.txt` now expect `even`/`odd` to stay after the answer.
  Status: `docs/status/WP5-O1b.md`.
