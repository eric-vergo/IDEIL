# WP3-E2a: tagged goals (spans) for infoview syntax highlighting

Status: accepted (E2a)

Design: docs/plan3/engine.md §3.1. This file records where the implementation had to choose
or differs, and what E2b needs.

## Shape

- `Ideil/Engine/Types.lean` (`-- E2a begin/end`): `SpanKind (const name | local | keyword | sort |
  literal | mvar | other)`, `Span {start stop kind}` (codepoints, `[start, stop)`, per printed
  line), `Hyp.typeSpans/valueSpans`, `Goal.typeSpans : Array (Array Span) := #[]`. All derive
  `BEq, Repr, Inhabited, ToJson, FromJson`; the defaults keep every existing value (and JSON
  reader) working.
- `Engine.goalsStructuredAt : Pos → (width := 120) → (spans := false) → IO (Option StructuredGoals)`.
  Engine field checklist: `Protocol.Req.goalsStructuredAt` already carried `spans` (E4a);
  `Worker.query` now passes it through; `Supervised` sends the caller's flag instead of `false`;
  `Embedded.create` takes it. External: unchanged (no structured goals, so no spans).
- `Ideil/Engine/Embedded/Spans.lean`: `ppExprSpans e width` = `ppExprWithInfos` +
  `TaggedText.prettyTagged fmt (w := width)`; the string is `stripTags`, the spans
  `flatten (tagKindOfInfo infos[n]?) tt`. `goalToPlain … (spans := false)` (and `ppLetValue`,
  `tacticGoalsStructured`, `termGoalStructured`, `goalsStructuredAt`) take the flag; with
  `spans = false` the old `ppExpr … |>.pretty` path runs unchanged, so all `goals2` expected
  files are byte-identical.
- `IDEIL_SPANS_CHECK=1`: `ppExprSpans` also runs `ppExpr … |>.pretty width` and prints
  `IDEIL_SPANS_CHECK: mismatch at width W: …` on stderr when they differ. `tests/engine/run.sh`
  sets it for every feature case and fails a case whose stderr contains the marker.

## Choices

1. **Keywords inside `.other` tags, not only untagged text.** The delaborator tags the whole
   `∀ …`, `fun …`, `∃ …` term, so the binder words are never untagged; the rule is: a token in
   `spanKeywords` whose innermost tag is untagged or has kind `.other` is `.keyword`. `Type`,
   `Sort`, `Prop` keep `.sort` (their tag is a sort). The word set has the 19 words of the spec
   plus `↦` (printed for `fun` under `pp.unicode.fun`) = 20.
2. **Application heads.** Without `pp.tagAppFns` (which would change the text: no field
   notation) the head constant of `f a b` is not tagged; its name is text directly inside the
   application's tag. `TagKind.head?` records the head constant of an `.other` tag, and an
   identifier-like token directly inside it (`Nat.succ`, `.x` of `p.x`) gets `.const head`.
   Symbol tokens there (`+`, `=`, `∧`, parentheses) stay `.other`.
3. **Literals.** `OfNat.ofNat _ (raw lit) _` (how `1 : Nat` reaches the delaborator) is
   `.literal`, as is a bare `.lit`.
4. **Tokens and merging.** Text pieces split into blank runs, identifier runs (`isIdRest` or
   `.`), and single other characters. Adjacent non-blank tokens with the same kind and the same
   innermost tag id merge (blanks between them absorbed); blanks around spans are not covered.
   Untagged non-blank text is `.other` (or `.keyword`). Every line array exists, so
   `typeSpans.size == (type.splitOn "\n").length`; a hidden `let` value (`⋯`) gets `#[#[]]`.
5. **CLI numbering** is 0-based (`@<k>` line, `s-e` columns into the type/value string, not the
   whole printed line) since it prints the raw data; `@v<k>` lines are `let` values.
6. `goals2spans` cases cover the four `goals2` positions plus `21:3` (has a `let` value);
   embedded and supervised outputs must agree.
7. `docs/decisions/WP3-E4a-worker.md` still says the worker ignores `spans`; that note is now
   historical (this file supersedes it).

## For E2b (hover inside goals)

- Recompute the part's expression exactly as `goalToPlain` does, then
  `let ⟨fmt, infos⟩ ← ppExprWithInfos e; let tt := TaggedText.prettyTagged fmt (w := width)`.
- `Embedded.innermostTagAt tt line col : Option (Nat × Nat)` returns the innermost tag
  `(id, indent)` around the character at codepoint `(line, col)` of the printed text (the same
  coordinates as `Span`); `infos[id]?` is the `Elab.Info` (`.ofTermInfo ti` / `.ofDelabTermInfo`
  / `.ofFieldInfo`). `none` = untagged text or past the line end; to hover a whole
  application when the user points at a head name, the innermost tag is that application
  (`kindOfInfo` says `.other`, `tagKindOfInfo … |>.head?` gives the head constant).
- `kindOfInfo` gives the `GoalTermHover.kind`; for `.const n`, `n` is the name for
  `findDocString?` / `declTargets`.
- The UI mirror (`UISpan {start stop kind name?}`, `uiGoalsOf` copying spans) is left to E2b;
  the bridge currently calls `goalsStructuredAt ep width` (spans off), so nothing is sent yet.
