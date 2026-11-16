# WP4-B4: Mathlib docs lookup

Round 4, package B4 (`docs/PLAN-4.md` "B4 docs lookup", design in
`docs/plan4/b-blueprint-web-tools.md` section 5). Builds on B3's web window (GUI) and C2's
`Cmd.openUrl` (terminal).

## What landed

* `Ideil/UI/DocsUrl.lean` (pure): `docsBase`, `hostedRoots` (the one module → site table, with the
  verification note), `moduleOfPath root path`, `moduleOfName?`, `urlOf`, `docsUrl?`,
  `fullNameOfSignature`.
* `NavKind.docs` (tag 9), `NavAnswer.docs id loc? name`, `EngineUpdate.docs`, `queueNavAnswers`
  line, `NavAnswer.id` arm; `EngineBridge.startNav` `.docs` arm: `definitionAt` (first location,
  `uiLocation`) + `hoverAt` (`fullNameOfSignature` of the code block).
* `Ideil/UI/RunDocs.lean`: `RunDocs.openDocs` (the request), `RunDocs.handle`, `State.docsAnswer`
  (GUI → `AppJob.webOpen url "Documentation"`, terminal → `Cmd.openUrl url`, not hosted →
  `No hosted docs for <name> (project-local)`), `RunDocs.urlFor`.
* `Command.openDocs` ("Go: Open Documentation"), `Ctrl-Shift-D` (GUI, shown `Cmd-Shift-D`), Go menu
  `Open Documentation` (after Go to Definition), `ContextMenu.forText` row `Open Documentation` over
  an identifier (after Rename), `RunDocs.handle` before `RunCore.handle`.
* Tests `LeanTests/MathlibDocs.lean` (27 checks, `ideil-gui-test`), `tests/gui/open_docs_mouse.txt`
  (gui-smoke r12), `IDEIL_DOCS_BASE`.

## Deviations from the brief

* **`State.docsBase` + `IDEIL_DOCS_BASE`** (read once in `IdeilGui.Loop.run`, tests only): the
  mouse-only GUI script must not depend on the network, so gui-smoke points the site at a local
  directory with one page (`docs/Init/Prelude.html`, a copy of the B3 fixture) and checks the trace
  for `…/Init/Prelude.html#Nat`. The real URL is the same path on `docsBase`.
* **`RunDocs` sits below `RunNav`** in the import graph (`RunNav.handleAnswer` is an exhaustive
  match on `NavAnswer` and calls `State.docsAnswer`), so `RunDocs.openDocs` builds the
  `NavRequest` inline instead of calling `State.navRequest` (same two lines).
* **Fallback when the source was not found**: a `UILocation` with `path = ""` still names the module
  (`module?`), and `moduleOfName?` maps it to the same page; `fullNameOfSignature` giving `""` (an
  anonymous instance, no hover) falls back to the identifier word at the request position.
* **Hosted roots**: besides the brief's Mathlib / Batteries / Aesop / Plausible / ProofWidgets / Qq /
  Init / Std / Lean / Lake, `LeanSearchClient` is hosted (200) and listed; `ImportGraph` is not
  (404) and gives the project-local message.
* **Pre-checks in the command**: an external engine, a read-only tab or no identifier word at the
  cursor answers with a message instead of a request (as `renameCmd` does).
* **No TUI key**: `Ctrl-Shift-D` is GUI only (a terminal sends plain Ctrl-D); the terminal has the
  palette and the context menu.
* **Unit tests live in `ideil-gui-test`** (`LeanTests/MathlibDocs.lean`), as every round-4 package did;
  `U3Menus` is unchanged (it pins no Go list); the Go menu entry is checked in `B4Docs`.
* The menu item was inserted after `Go to Definition` (not appended at the end of the Go menu) so it
  sits next to the command it belongs with and stays clear of B1's Blueprint menu insertion point.

## Verified on the live site (2026-11-08, `curl`)

| Root | Page (200) | Anchor present (`id="…"`) |
|---|---|---|
| Mathlib | `Mathlib/Algebra/Group/Defs.html`, `Mathlib/Logic/Function/Basic.html` | `Function.const_injective` |
| Init | `Init/Prelude.html`, `Init/Data/Nat/Basic.html`, `Init/Core.html` | `Nat`, `Nat.add_comm` |
| Std | `Std/Data/HashMap/Basic.html` | `Std.HashMap.insert` |
| Lean, Lake | `Lean/Elab/Command.html`, `Lake/Config/Package.html` | — |
| Batteries, Aesop, Qq, ProofWidgets, Plausible, LeanSearchClient | one module page each | — |
| ImportGraph | 404 | not hosted |

The table of roots lives only in `DocsUrl.hostedRoots`.
