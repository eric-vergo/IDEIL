# WP2-E3: completion ranking, `replace?` fallback, and the fixture's `function` token

Status: accepted (WP-E3)

## Problems

1. engine.md §2.4 says "sort by `sortText?`, then `label`; truncate to `maxItems`". In 4.35.0 no
   completion collector sets `sortText?` (`grep sortText $TC/Server/Completion/*.lean` only hits the
   JSON compressor), and `Completion.find?` returns items unranked: identifier completions are
   filtered by subsequence match (`String.charactersIn`) and ranking is left to the client (VS Code
   fuzzy-sorts). Sorting by label alone puts `add_le_of_le_sub`… before `succ` for `Nat.su`, and
   truncating that list to `maxItems` would drop the best matches.
2. §2.4 says `replace?` comes from `textEdit?` (with `insertReplaceSupport`). In 4.35.0 only
   `trailingDotCompletion` (option and error-name completions, `CompletionCollectors.lean:527`)
   produces a `textEdit?`; identifier, dot, field and tactic completions never do.
3. Labels are relative to the typed namespace: `Nat.su` yields `succ`, not `Nat.succ`.
4. Lean 4.35 emits the `function` semantic token only for the binder of an auxiliary
   (`where`/`let rec`) declaration (and inside Verso doc comments); `features.lean` had none.

## Chosen

1. Rank by `sortText?` (kept first, so a future toolchain that sets it wins), then a match tier of the
   label's last component against the typed component before the cursor (0 prefix, 1
   case-insensitive prefix, 2 substring, 3 other subsequence), then label length, then label. Then
   truncate and resolve the first `resolveTop`. `Completions.items` is "already sorted" in this sense.
2. When an item has no `textEdit?`, `replace?` is the identifier component around the cursor
   (`isIdRest` characters on both sides, stopping at `.`), which is what a relative label replaces.
   `insertText?` stays `none` for those items. Items with a `textEdit?` use it as §2.4 says.
3. The `--complete` check in `run.sh` accepts `succ` or `Nat.succ`.
4. Two lines were appended at the end of `features.lean`: `example : Nat := Nat.succ 0` (line 37,
   completion at 37:24, a successfully elaborated identifier still gets `CompletionInfo.id` via
   `resolveName`, so no error diagnostic is needed) and `def countdown … where go …` (lines 39-42,
   the `function` token at 40:7). `features.diags.expected` is unchanged; `features.symbols.expected`
   genuinely gains the two new top-level entries. All position-keyed expected files are unchanged.

## Also

- `semanticTokens` uses its own `finishedSnapsWithComplete` (same rule as `GoTo.finishedSnaps`,
  plus the `complete` flag), so `GoTo.lean` is untouched.
- Tactic completions: kind `keyword` with `documentation?` → `tactic`, as §2.4 says. Theorems arrive
  with an LSP kind outside the §2.4 map and show as `other`.
