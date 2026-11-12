# IDEiL module layering: the import graph against the layer table (round 6 B6)

Produced with `python3 -I scripts/layer_check.py --report` (the tool behind `scripts/layer-check.sh`,
stage `layer` of `scripts/qa.sh`), over the 237 production modules of main at `5589706`
(`Ideil.lean`, `Ideil/**`, `IdeilGui.lean`, `IdeilGui/**`, `Main.lean`, `EngineMain.lean`): 702
imports between IDEiL modules. The header parser agreed with `lean --deps-json` on every module.
The decision behind the table is `docs/decisions/WP6-B6-layering.md`; the table itself is
`scripts/layers.txt`.

## The layer table

Bottom first; a layer may import its own modules and those of the layers listed, transitively.

| Layer | Modules | May import |
|---|---|---|
| Core | `Ideil.Core.*` | — |
| Lang | `Ideil.Lang.*` | Core |
| Term | `Ideil.Term.*` | Core |
| Edit | `Ideil.Edit.*` | Lang, Term (so Core) |
| UI (the UI core, pure) | `Ideil.UI.*` except the three below | Edit (so Lang, Term, Core) |
| Rt | `Ideil.Rt.*` | Core |
| Kernel | `Ideil.Kernel.*` | Rt (so Core) |
| Engine | `Ideil.Engine`, `Ideil.Engine.*` | Kernel (so Rt, Core) |
| Project | `Ideil.Project.*` | UI, Engine (so everything above) |
| Shell | `Ideil.UI.App`, `Ideil.UI.EngineBridge`, `Ideil.UI.Launch` | Project (so everything above) |
| Gui | `IdeilGui.*` except `IdeilGui.Main` | Shell |
| App | `Main`, `EngineMain`, `IdeilGui.Main`, the umbrellas `Ideil`, `IdeilGui` | Gui |

The UI core (every module of layer UI and everything it imports, transitively; 166 modules at
`5589706`) must not import `Lean`, `Lean.*`, `Lake`, `Lake.*`, `Lean4Lean`, `Lean4Lean.*`,
`LeanExport`, `LeanExport.*`, nor `Ideil.Rt.*`, `Ideil.Kernel.*`, `Ideil.Engine`,
`Ideil.Engine.*`, `Ideil.Project.*`.

## Every problem at `5589706`, and its fix

| # | Problem | Fix | Commit |
|---|---|---|---|
| 1 | `Ideil.Core.Document` (Core) imports `Ideil.Rt.IO` (Rt); also the only forbidden import of the UI core (`Ideil.Rt.IO` reached through it) | **moved**: the record and the pure conversions stay; `mtimeOf`, `loadErrorText`, `load`, `SaveResult`, `save` move to the new `Ideil.Project.Document` (namespace `Ideil.Core.Document` kept) | `12ae41a` |
| 2 | `Ideil.Edit.Run` (Edit) imports `Ideil.UI.Reduce` (UI) | **moved**: it is a command handler on `State`; now `Ideil.UI.RunEdit` (namespace follows) | `f88ed0e` |
| 3 | `Ideil.Engine.Embedded` (Engine) imports `Ideil.Project.SrcPath` (Project) | **moved**: `Ideil.Engine.SrcPath` (namespace follows) | `892d2be` |
| 4 | `Ideil.Engine.Embedded.GoTo` (Engine) imports `Ideil.Project.SrcPath` (Project) | as 3 | `892d2be` |
| 5 | `Ideil.Kernel.Route` (Kernel) imports `Ideil.Engine.Types` (Engine) | **moved**: `CommandEnv`, `ElabResult`, `ElabResult.finalEnv` into `Ideil.Kernel.Types`, as `Ideil.Kernel.CommandEnv` / `Ideil.Kernel.ElabResult` | `131cba1` |
| 6 | `Ideil.Kernel.Verify` (Kernel) imports `Ideil.Engine.Types` (Engine) | it needed only the kernel's own types: imports `Ideil.Kernel.Types` | `131cba1` |
| 7 | `Ideil.Lang.TexUnicode` (Lang) imports `Ideil.Edit.AbbrevTable` (Edit) | **moved**: the generated table is `Ideil.Lang.AbbrevTable` (namespace `Ideil.Lang.Abbrev`); generator, `abbrev-sync` stage, ledger, third-party notes follow | `5eb66a0`, `9b8f9a1` |
| 8 | `Ideil.Term.Input` (Term) imports `Ideil.UI.AppMsg` (UI); through it `Ideil.Edit.Abbrev` pulled in UI modules | **moved and narrowed**: the decoder produces `Ideil.Term.InputEvent` (key, mouse, focus); the reducer's `Event` moves to the new `Ideil.UI.Event` (namespace `Ideil.Term` kept), `Event.ofInput` embeds one in the other | `2b1a485` |
| 9 | cycle Edit ↔ Lang ↔ Term ↔ UI | consequence of 2, 7 and 8; gone with them | — |
| 10 | cycle Engine ↔ Kernel ↔ Project | consequence of 3 to 6; gone with them | — |

After the fixes: `layer-check: PASS (239 modules in 12 layers, 709 imports between them, 0
exceptions, UI core of 167 modules)`.

## Edges that the first draft of the order called upward, and the table does not

The brief's order put the whole of `Ideil/UI` above `Ideil.Project`. Against that order, these
imports were upward too; the decision (§2) places the pure UI core below the project services and
only the shell loop above them, which is what the code does — no UI-core module imports a project,
runtime or engine module once fix 1 is in:

- `Ideil.Project.BlueprintCache` → `Ideil.UI.BlueprintFresh`
- `Ideil.Project.Config` → `Ideil.UI.Config`, `Ideil.UI.Commands`
- `Ideil.Project.Git` → `Ideil.UI.Git`
- `Ideil.Project.Search` → `Ideil.UI.Search`, `Ideil.UI.Sorries`
- `Ideil.Project.Session` → `Ideil.UI.SessionText`
- `Ideil.Project.ThemeFile` → `Ideil.UI.ThemeSpec`
- `Ideil.Project.Tree` → `Ideil.UI.FileTree`
- `Ideil.UI.App` → 12 `Ideil.Project` modules, `Ideil.Rt.IO`, `Ideil.Rt.Pty`;
  `Ideil.UI.EngineBridge` → `Ideil.Engine`, `Ideil.Kernel.*`, 3 `Ideil.Project` modules;
  `Ideil.UI.Launch` → `Ideil.UI.EngineBridge` (the three Shell modules)
- `IdeilGui.Main` → `Ideil` (the umbrella): `IdeilGui.Main` is `ideil-gui`'s root, layer App.

## Observations, not violations

- `Ideil.Project.Search` imports `Ideil.UI.Sorries`, which imports `Ideil.UI.State`, so that one
  project module's import closure is most of the UI core. Allowed (downward), and only the shell
  imports it; it makes `Ideil.Project.Search` rebuild on any UI-core change.
- `Ideil.Lang.TexUnicode` keeps its own copy of the table's binary search
  (`Ideil.Edit.Abbrev.lowerBound`), since Lang sits below Edit.
- `Ideil.Term.Raw` (raw mode, signals) binds C: the Term layer is pure except for it.
- `Ideil.Kernel.Types` defines names in the `Ideil.Kernel.Route` and `Ideil.Kernel.Verify`
  namespaces (as before), and now `Ideil.Kernel.ElabResult` / `CommandEnv`.
