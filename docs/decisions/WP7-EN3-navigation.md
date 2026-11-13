# WP7-EN3: navigation and completion over the external engine, on both routes

Status: accepted (round 7, package EN3). Inputs: EN1's contract (`docs/decisions/WP7-EN1-lean-beam.md`
section 7), EN2's client (`docs/decisions/WP7-EN2-lsp-client.md`) and the owner's decision 75 (a project
on any toolchain other than IDEiL's 4.35.0 gets the LSP-backed engine; older toolchains are not "limited").

## What was built

1. **Every request of the engine interface that Lean's server has**, for both routes (lean-beam's server
   on 4.36 and newer, plain `lean --server` on older toolchains, and IDEiL's own toolchain's server for a
   loose file or a 4.35.0 project when the external engine is chosen): `Ideil/Engine/External/Nav.lean`,
   applied by `Project.createExternal` after `External.engineOf`.

   | `Engine` field | LSP request | Notes |
   |---|---|---|
   | `hoverAt` | `textDocument/hover` | markdown split as the embedded engine splits it (`Embedded.splitHover`) |
   | `definitionAt` | `textDocument/definition` | `Location` or `LocationLink`; positions converted against the target file's text (the open document's, else read once per answer); the server's real paths spelled under the project root as opened |
   | `referencesAt` | `textDocument/references` | this document's ranges |
   | `projectReferencesAt` (new field) | `textDocument/references` | every file the server knows; the References tab groups them by file |
   | `completionsAt` | `textDocument/completion`, `completionItem/resolve` | ranked and kinded by the embedded engine's functions; the first items resolved for their types within one goal timeout |
   | `renameAt` | `textDocument/rename` | this document's edits; `none` when the definition is in another file (as the embedded engine) |
   | `codeActionsAt` | `textDocument/codeAction`, `codeAction/resolve` | the published diagnostics in the range as context; normalised by `Embedded.normalise` |
   | `semanticTokens` | `textDocument/semanticTokens/full` | once the file is checked; decoded through the legend of the server's `initialize` answer (re-numbered onto Lean 4.35's list) |
   | `goalsAt`, `symbols`, `waitIdle`, … | EN2's | unchanged |

2. **lean-beam's extras, Beam route only** (`Ideil/Engine/Beam.lean`, `Beam.extend`):
   * `goalsStructuredAt`: `$/lean/goalsPrev` (EN2), now marked against `$/lean/goalsAfter`: when the
     tactic closes every goal each is `isRemoved`; a hypothesis bundle whose names are gone in the
     matched goal is `isRemoved`.
   * `codeActionsAt`: the server's actions plus `Try exact? here` on each `sorry` of `$/lean/todo`;
     the empty range at a `sorry` runs `exact?` there through `$/lean/runAt` (the file is not changed)
     and gives one action per `Try this` suggestion.
   * `evalScratch`: each top-level command of the scratchpad run by `$/lean/runAt` at the end of the
     current document; the messages become the commands' rows.
3. **A request the server does not answer** (`-32601`, "method not found") switches its feature off for
   that server: `Nav.ask` records the method in `State.off`, queues one note for the message line
   (`State.notes`, handed out by `status` as `note?`), and throws `Limits.unavailable` with the message;
   later requests throw the same message at once, without a round trip. The bridge (`startNav`'s
   `catch`, `unavailableUpdate`) shows the message in place of an error, and none for an automatic
   request; the answer is the empty one, so nothing waits. A side request that only adds to an answer
   (`completionItem/resolve`, `codeAction/resolve`) is dropped silently when the server lacks it.
4. **One place for the limits** (`Ideil/Engine/External/Limits.lean`): `serverLacks`, `needsOwnEngine`
   (the features only IDEiL's own engines have), `needsBeam`, `ownEngineOnly`; the external engine's
   `auditDecls` and `hoverGoalTerm` throw `needsOwnEngine`, its scratchpad on the plain route
   `needsBeam`. EN4 rewords these and adds the manual section without touching the requests.
5. **The editor's paths**: the bridge's "Not available with the external engine" branch in `poll` is
   gone (every engine gets the navigation requests); the UI core no longer refuses rename, automatic
   completion, Open Documentation or the scratchpad for the external engine (`RunNav.autoCompleteOk`,
   `RunNav.renameCmd`, `RunDocs.openDocs`, `RunScratch.scratchBlocked?`). Find All References keeps
   EN8's wait while the file is checked (the request waits and the status says so).

## What the servers answer (measured with the probe)

`ideil-engine-test --external-nav` (`LeanTests/ExternalNav.lean`) on each fixture, a built copy:

| Request | 4.36.0-rc2 + Beam (`beam436`) | 4.34.1 (`oldtc`) | 4.8.0 (`oldtc48`) | 4.3.0 (from `oldtc48`) |
|---|---|---|---|---|
| hover | yes (1 ms) | yes (1 ms) | yes (4 ms) | yes (5 ms) |
| definition, also into another file | yes (10 ms) | yes (2 ms) | yes (5 ms) | yes (5 ms) |
| references, other files included | yes | yes | yes | yes |
| completion, with types | yes (589 ms) | yes (536 ms) | yes (646 ms) | yes (873 ms) |
| rename | yes | yes | yes | **no** (`-32601`): switched off with its message |
| semantic tokens | yes | yes | yes | yes |
| code actions (`Try this` of `exact?`) | yes | yes | yes | not measured |
| structured goals, removed marks | yes (`goalsPrev` + `goalsAfter`) | no (plain goals) | no (plain goals) | no (plain goals) |
| `Try exact? here` (`todo` + `runAt`) | yes | — | — | — |
| scratchpad (`runAt`) | yes | says it needs lean-beam | says it needs lean-beam | says it needs lean-beam |

Times are the probe's single runs at load 10-28 (the machine was shared); the end-of-round batch
re-measures. The Lean 4.8.0 worker crashed on `exact?` in a module that imports a module with an error
(its build failed); a module without imports answered.

**Not answered by any server tested**, so not offered on the external engine: nothing of the interface
beyond what IDEiL's own engines alone have. **Only IDEiL's own engines** (they elaborate in IDEiL's
process, and these need its environments and info trees): `elabResult`, `declStatus`, `auditDecls`,
`kernelCheck`, `verify`, `hoverGoalTerm`, and goals with spans (`goalsStructuredAt … (spans := true)`).
Lean's server has requests the interface does not ask for (signature help, document highlight, folding
ranges, inlay hints, workspace symbols, type definition, call hierarchy); IDEiL's editor has no path for
them yet.

Lean's server reads the other files' uses from the `.ilean` files of the built modules when it starts,
and from the open documents: a module built after the server started (the file workers' own
`lake setup-file`) is not among the references until the server restarts. VS Code behaves the same.

## Alternatives not taken

- **Keep the `.ilean` reader for other files on the external routes** (EN8's `Ideil.Project.IleanRefs`):
  it parses Lean 4.35's `.ilean` format, which other toolchains may change; the server's own answer is
  exact for its toolchain, as the brief asked.
- **A capability check before asking** (`renameProvider` and friends in the `initialize` answer):
  Lean's servers do not list everything they answer, and an absent key would switch off a feature the
  server has. "Method not found" is the server's own word.
- **An error dialog, or a message on every automatic request** for a switched-off feature: the brief
  asks for a clear one-time message, never a dialog; explicit requests still say why nothing happens.
- **The scratchpad on the plain route through a hidden second document** (the file's text with the
  commands after it): it elaborates the whole file again in another worker for every run, which on a
  large file is the file's whole checking time. Beam's `runAt` runs on the elaborated state.
- **Rename across files** (applying the server's whole `WorkspaceEdit`): the editor has no path for edits
  in other files; it renames in the open file and counts the other files, as with the embedded engine.

## Defaults taken, pending the owner's review

1. **A feature the server lacks**: one note when it is switched off; after that an explicit request
   (F2, F12, Ctrl-Space) shows the same message again, an automatic one (hover on rest, the code-action
   light bulb, semantic tokens) shows nothing. VS Code shows nothing at all for a capability the server
   lacks; IDEiL says why once and then answers explicit requests.
2. **The scratchpad over lean-beam runs each top-level command on its own** at the end of the file:
   `runAt` takes one command, so a `def` in one command is not seen by the next (IDEiL's own engines
   run them in sequence). A command is a line starting in column 0 and its indented continuation lines.
3. **The removed marks on Beam's goals** are matched by case name, else by place (Beam's answers carry
   no link between the goals before and after); a goal with no match keeps no mark.
4. **References on the external engine come only from the server** (every file it indexed), never mixed
   with the `.ilean` reader's rows.
5. **The server's real paths are spelled under the project root as it was opened** (`/tmp/…` rather
   than `/private/tmp/…`), so a definition or reference row opens the tab the editor already has.

## Not verified

- 4.36.0 stable (not released); Mathlib-sized projects on the external engine (completion answers there
  are much larger); the latency on a quiet machine.
- Code actions on 4.3.0; signature help and the other requests the interface does not have.
- Lean's own unknown-identifier code action (add the import) through the external engine.
