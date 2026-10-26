# WP3-E1b: kernel merge, bridge push, progress line, audit

Status: accepted (E1b)

Design: docs/plan3/engine.md §2.2 and §8. This file records where the implementation differs or had
to choose.

## Chosen

1. **The merge is pure and lives in `Ideil/UI/DeclStatus.lean`, without `Lean.*`.**
   `kernelStateOf (f : KernelFacts) startLine stopLine constants` and
   `UIDeclStatuses.mergeKernel` are what `LeanTests/Unit.lean` tests (that test must not import
   `Lean.*`, and `Route.Outcome`/`Verify.Verdict`/`DeclStatus` carry `Lean.Name`/`Environment`
   types). `EngineBridge.mergeKernel ds route? check? epoch (running := false)` has the pinned
   signature; it builds the `KernelFacts` (route outcomes and verdicts of another op epoch are
   ignored) and applies `kernelStateOf` to each engine `DeclStatus`. The only addition to the
   pinned signature is the defaulted `running` flag, which the "pending while the run for this
   epoch is in flight" rule needs.
2. **Which route command a declaration belongs to**: the last recorded command line (`okLines ++
   errors.line`) at or before the declaration's start line. A plain "start line ∈ `okLines`"
   misses `mutual` members (the command starts at `mutual`, the members later). `verified` needs
   `constants ≠ #[]` in both the route and the checker case, so an `example` or an errored
   declaration (no constants) is never verified by an earlier command's success.
3. **Order of the rules**: `failed` (an error line in `[start, stop]`, the belonging command
   rejected, or the checker's `failingDecl?` among the constants) > `verified` > `pending` >
   `notRun`. A rejected/declined verdict without a named declaration leaves everything `notRun`.
4. **The verdict is kept apart from its label**: `startCheck` now takes the op epoch and also
   writes `Shared.verdictAnswer : Option (Nat × Verdict)`; `checkAnswer` still carries the label,
   so the check badge is unchanged. E4b rewrites `startCheck` around `eng.verify`; it must keep
   the `verdictAnswer` write.
5. **Re-merge triggers**: a new `declStatus` answer for the current epoch, a route answer, a
   verdict, or the "kernel run in flight for this epoch" flag flipping (so `pending` shows when
   lean4lean or the checker starts, without a new engine request). Requests go out on the same
   schedule as the semantic tokens (idle transition, then every `progressiveAfterMs` while busy;
   single-flight; never with an op in flight; not for the external engine).
6. **Progress line**: `EngineUpdate.progressLine := some p` whenever `p` (the engine's
   `progressLine` while busy, else `none`) differs from the last one sent; reset on a tab switch
   so the new document gets a fresh value. The engine label while busy with a known line is
   `embedded ⟳ L42` (1-based); with an error or unknown line it stays `embedded ⟳`. Every
   existing test matches the label by substring, so none changed.
7. **Audit**: `Embedded.auditDecls` waits up to the goal timeout for `report.done` of the current
   generation, then lists the final environment's stage-2 constants passing E1a's
   `isUserConst` that have `findDeclarationRanges?`; `line` is **0-based** in `AuditDecl` /
   `UIAuditDecl` and printed 1-based by `--audit`. Kind: `isInstanceCore` → `instance`, then
   `ConstantInfo` (`abbrev` by `hints.isAbbrev`, `structure` by `isStructure`); constructors and
   quotient constants are `other`. The error declaration `broken` of `status.lean` audits as
   `sorry=true axioms=sorryAx` (the elaborator closes a failed proof with `sorryAx`), which is
   the right answer for the Comparator.
8. **Acceptance grep** `viaHoled .*sorry=true.*axioms=.*sorryAx` cannot match the pinned
   TAB-separated format (no space after the name), so `run.sh` uses
   `viaHoled[[:space:]].*sorry=true.*axioms=.*sorryAx` (same situation as WP3-E1a item 7).
9. **`NavKind.audit` has tag 8** (6 and 7 are reserved for E2b's goal hover and E3's code
   actions). The answer is stored doc-level in `EditorDoc.audit` (request id, constants), so the
   Comparator (U7) finds each tab's last audit on that tab; the external engine answers
   `audit := (id, #[])` plus the usual "Not available" message for a non-auto request.
10. **`StaleLines.index?`** (Highlight.lean) is the old `SemLines.forLine` body returning the
    index; `forLine` and `UIDeclStatuses.atLine` both use it. `atLine` returns the declaration
    whose start line is the mapped index (the gutter mark sits on the first line).

## Open

- `Route` reports exceptions from the replay task itself as an error at line 0, which marks the
  first declaration `failed`.
- `Verify.parseFailingDecl?` reads the name with `String.toName`; a name with `«»` escapes is
  split at its dots.
- E4b (engine field checklist): forward `auditDecls` through `Protocol`/`Worker`/`Supervised`.
