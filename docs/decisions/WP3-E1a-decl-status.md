# WP3-E1a: message tags, declaration status, `accomplished`

Status: accepted (E1a)

Design: docs/plan3/engine.md §2.1. This file records where the implementation differs or had to
choose.

## Chosen

1. **`tagOf` and `convertMessages` live in `Ideil/Engine/Embedded/Status.lean`**, not in
   `Embedded.lean`: `declStatus` needs them and `Embedded.lean` imports `Status`, so defining them in
   `Embedded.lean` would be an import cycle (same reason as WP2-E1-state-location). The names are
   unchanged (`Ideil.Engine.Embedded.tagOf`, `.convertMessages`); `reportTree` calls them.
2. **`declStatus` derives each finished command's diagnostics from that command's own snapshot
   subtree** (`treeDiags`) instead of reading `ReportState.diags`: the reporter is a separate task
   and may not have reached a command whose tasks have finished, which would briefly show `ok` for a
   declaration with an error. The result is cached with the constants and axioms per
   `(gen, command index)` in `State.statusCache` (`CmdData`, `StatusCache` in `Requests.lean`), so a
   poll while busy only computes newly finished commands. `ReportState.silent` is still filled (it
   feeds `StructuredGoals.accomplished`).
3. **Constants are attached by selection containment, then range containment, then "only
   declaration of the command"**: selection containment alone would drop `where` helpers
   (`countdown.go`) and derived instances; the last rule covers constants without declaration
   ranges. Filter: `isInternalDetail` of the user name (so `private` declarations survive), aux
   recursors, `noConfusion`, recursors. Axioms come from `collectAxioms` and declaration ranges from
   `findDeclarationRanges?`, both in one `CoreM.toIO` per command. On `error` the entry reports
   `constants := #[]` and no axioms, as the type's docstring says.
4. **Anonymous instance names are trimmed** (`instance : Inhabited Unit`): the toolchain's matcher
   (and `features.symbols.expected`) keeps the trailing space of `declSig.reprint`.
5. **Fixture line 5 is `theorem broken : 1 = 2 := by decide`**, not `:= rfl`. With `rfl` the
   kernel's "Not a definitional equality" error is reported at `5:9-5:15` by the embedded engine
   (synchronous elaboration) and at `5:1-5:30` by `lean --server` (`Elab.async`, the same as
   `IDEIL_ELAB_ASYNC=1` embedded), so `status.diags` would differ between the engines. `by decide`
   is still an error and gives identical diagnostics; the declaration's status is `error` either way.
6. **Generated names can embed the document URI.** Outside a package the module name is
   `_external:file://…`, and Lean's anonymous instance name carries it
   (`instInhabitedUnit_external:file:///…/status.lean`). `--decl-status` prints the URI as `$URI` so
   `status.status.expected` does not depend on the checkout path.
7. **Acceptance greps are anchored as `' name( .*)? status( |$)'`**: the literal `viaHoled .* sorry`
   needs two spaces between name and status, which the pinned line format
   (`<kind> <name> <status>[ …]`) never has.
8. `deriving instance ToJson, FromJson for Pos, Range, Severity` sits in the first E1 block of
   `Types.lean` because `DeclStatus` derives JSON. **E4a must delete that line when it adds
   `deriving ToJson, FromJson` to the existing types**, or the instances clash.
9. `coveredThroughLine` is the 0-based start line of the first unfinished command; when the next
   command is not parsed yet, the end line of the last parsed one; when complete, the line of the end
   of the text (same convention as `Tokens.coveredThroughLine`: 13 for the 13-line fixture).
10. `features.goals2.21_17.expected` (end of `exact ⟨hq, hc⟩` in `pair`) is the new positional file
    for the `accomplished` marker; no old goals2 position has an empty goal list, so their files are
    unchanged.
