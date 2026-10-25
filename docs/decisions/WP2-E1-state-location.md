# WP2-E1: embedded engine state moved to `Embedded/Requests.lean`

Status: accepted (WP-E1)

## Problem

engine.md 2.1 adds `inflight`/`nextReq` to `Embedded.State` and has `runRequest (st : State)` live in
`Ideil/Engine/Embedded/Requests.lean`. `Embedded.lean` builds the `Engine` record, so it has to import
`Requests.lean`. If `State` stayed in `Embedded.lean`, `Requests.lean` would have to import it too,
which is an import cycle.

## Options

1. Move `DocState`, `ReportState`, `State` and `toEditableDocument` into `Requests.lean` (same
   namespace `Ideil.Engine.Embedded`, same names).
2. Leave `State` where it is and give `runRequest` the individual refs as parameters.
3. Add a third module just for the state. That file is not on the E1 owned-file list.

## Chosen

Option 1. The definitions keep their fully qualified names, so code outside these files is not
affected. Nothing outside `Embedded.lean` used them anyway.

## Consequences

`Requests.lean` is now the base module of the embedded engine. `Goals.lean` (and `GoTo.lean` in
WP-E2) import it. `Embedded.lean` imports both and keeps the core: processor, reporter, `#eval`
display, `goalsAt`, `create`.
