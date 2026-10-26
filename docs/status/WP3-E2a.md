# WP3-E2a status: tagged goals (spans)

**Done.** `Engine.goalsStructuredAt pos width (spans := true)` returns every hypothesis type,
`let` value and target with per-line `Span`s (`const name | local | keyword | sort | literal |
mvar | other`) read off the delaborator's tags (`ppExprWithInfos` + `prettyTagged`); the text
is identical to the spans-off path (`IDEIL_SPANS_CHECK=1` asserts it). Embedded computes,
supervised forwards the flag through `Protocol`/`Worker`/`Supervised`, external has no
structured goals. CLI `ideil-engine --goals-structured L:C FILE --spans` prints
`  @<k>: s-e kind[(name)] …` after each hypothesis/target line.

Files: `Ideil/Engine/Embedded/Spans.lean` (new: `ppExprSpans`, `flatten`, `kindOfInfo`,
`tagKindOfInfo`, `spanKeywords`, `innermostTagAt` for E2b), `Ideil/Engine/Types.lean`
(`SpanKind`, `Span`, `Hyp.typeSpans/valueSpans`, `Goal.typeSpans`, `goalsStructuredAt` signature),
`Ideil/Engine/Embedded/Goals.lean` (`goalToPlain … spans`), `Ideil/Engine/Embedded.lean`,
`Ideil/Engine/Worker.lean`, `Ideil/Engine/Supervised.lean`, `Ideil/Engine/Protocol.lean` (doc),
`EngineMain.lean` (`--spans`), `tests/engine/run.sh` (`goals2spans`, `IDEIL_SPANS_CHECK`),
`tests/engine/fixtures/features.goals2spans.{15_61,18_24,18_3,21_17,21_3}.expected`,
`LeanTests/Engine.lean` (section Spans: flatten, innermostTagAt, JSON, `stripTags == pretty`
at 40/120, const/keyword/literal spans).

Deviations (see `docs/decisions/WP3-E2a-spans.md`): keywords are also recognised inside
`.other` tags (the delaborator tags whole binders); identifier tokens directly inside an
application tag get `.const head`; `↦` is the 20th keyword; extra `goals2spans` position
`21:3`. UI mirror (`UISpan`, `uiGoalsOf`) left to E2b.
