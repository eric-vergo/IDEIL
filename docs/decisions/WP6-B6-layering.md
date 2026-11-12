# WP6-B6: the module layering, as it should be, and the gate that keeps it

The architecture chapters (round 6 D3a) found lower layers importing upward, and nothing checked
the rule. This decision fixes the layer order and the allowed-import matrix, says how each
violation was fixed, and what `scripts/layer-check.sh` (stage `layer` of `scripts/qa.sh`)
enforces. The full list of violations at the start, with commits, is `docs/review/LAYERING.md`;
the table is `scripts/layers.txt`.

## 1. The order and the matrix

Bottom first; a layer may import its own modules and the layers it lists, transitively:

| Layer | Directory | May import |
|---|---|---|
| Core | `Ideil/Core` | — |
| Lang | `Ideil/Lang` | Core |
| Term | `Ideil/Term` | Core |
| Edit | `Ideil/Edit` | Lang, Term |
| UI (core) | `Ideil/UI` except the shell's three modules | Edit |
| Rt | `Ideil/Rt` | Core |
| Kernel | `Ideil/Kernel` | Rt |
| Engine | `Ideil/Engine` | Kernel |
| Project | `Ideil/Project` | UI, Engine |
| Shell | `Ideil/UI/App`, `EngineBridge`, `Launch` | Project |
| Gui | `IdeilGui` | Shell |
| App | `Main`, `EngineMain`, `IdeilGui/Main`, the umbrellas | Gui |

Two columns meet at Project: the pure column (Core, Lang, Term, Edit, the UI core) and the system
column (Rt, Kernel, Engine). Corrections to the order in the brief
(Core → Edit, Lang → Term → Rt → Engine, Kernel, Project → UI → IdeilGui):

- **Lang below Edit**, not beside it: `Edit.Brackets` uses the Lean lexer, and the only
  Lang → Edit import was the abbreviation table, which is language data (fix 7).
- **Term below Edit**: `Edit.Abbrev` reacts to keys (`Term.Key`); nothing in Term needs Edit.
- **Rt beside the pure column, not above Term**: Rt imports nothing of IDEiL, and nothing in Term
  or Edit needs the runtime. Putting Rt below Term would allow the pure layers to do IO.
- **Kernel below Engine**: the engine creates kernel checks and hands them what it elaborated;
  the kernel needs no engine (fixes 5, 6).
- **The UI core below Project**, the shell loop above it. The UI core (state, reducer, commands,
  key maps, views, pixel chrome: every `Ideil/UI` module except `App`, `EngineBridge` and `Launch`)
  imports no runtime, engine or project module once fix 1 is in; the project services read and
  write the UI's own formats (`UIConfig`, `Session`, `ThemeSpec`, the search's hits, the git
  status, the file tree's ordering, the blueprint verdict), and the shell joins the reducer to the
  services. Moving those data types down instead would have meant moving `Commands.lean` (a hot
  spot several packages append to), `Config`, `ThemeSpec` with the theme, `Search` with the find
  bar (owned by the view-model packages) and `Sorries` with `State`: a reorganisation of `Ideil/UI`
  this package was not to make, for no gain in what the rule protects. The "data-only UI modules"
  question is answered by placing the whole pure UI core lower, not by splitting it.
- **The shell is a layer of its own** although its modules sit in `Ideil/UI`: the table assigns by
  exact module name, the most specific row winning. `IdeilGui.Main` is `ideil-gui`'s root and so
  in App (it imports the umbrella `Ideil`).

## 2. The fixes (one commit each)

| Violation | Fix | Kind |
|---|---|---|
| `Core.Document` → `Rt.IO` | split: IO part to `Ideil.Project.Document`, names kept | moved down/up (the IO half leaves Core) |
| `Edit.Run` → `UI.Reduce` | `Ideil.UI.RunEdit` | moved up (it is a UI command handler) |
| `Engine.Embedded`, `Engine.Embedded.GoTo` → `Project.SrcPath` | `Ideil.Engine.SrcPath` | moved down |
| `Kernel.Route` → `Engine.Types` | `ElabResult`, `CommandEnv` to `Ideil.Kernel.Types` (as `Ideil.Kernel.*`) | moved down |
| `Kernel.Verify` → `Engine.Types` | imports `Ideil.Kernel.Types` (all it used) | import narrowed |
| `Lang.TexUnicode` → `Edit.AbbrevTable` | `Ideil.Lang.AbbrevTable` (namespace `Ideil.Lang.Abbrev`) | moved down |
| `Term.Input` → `UI.AppMsg` | decoder yields `Ideil.Term.InputEvent`; `Event` to `Ideil.UI.Event`, `Event.ofInput` | inverted (the narrower type stays down, the wider one moves up) |

No exception is accepted: the table has no `allow` rows.

For the Term/UI edge three other shapes were weighed: moving `AppMsg` down into Term (it drags
`Commands`, `Git`, `ThemeSpec` and the theme with it), parameterising `Event` by the message type
(every `.app` pattern and `Event.app` / `Event.key` reference would change: about 280 lines,
mostly tests), and an opaque payload (the reducer could no longer match on it). `InputEvent` changes four call sites (the terminal loop
and three tests) and leaves every user of `Event` as it was.

## 3. Namespaces that do not follow their module (for the style pass)

Kept where moving the namespace would touch hundreds of sites:

- `Ideil.Term.Event` (+ `Event.ofInput`, `Event.toKey?`) is defined in `Ideil/UI/Event.lean`.
- `Ideil.Core.Document.mtimeOf`, `.loadErrorText`, `.load`, `.SaveResult`, `.save` are defined in
  `Ideil/Project/Document.lean` (dot notation `d.save b` needs the `Document` namespace).

Renamed with the move (few sites): `Ideil.Edit.Run` → `Ideil.UI.RunEdit`,
`Ideil.Project.SrcPath` → `Ideil.Engine.SrcPath`, `Ideil.Edit.Abbrev.table` →
`Ideil.Lang.Abbrev.table`, `Ideil.Engine.ElabResult` / `CommandEnv` → `Ideil.Kernel.ElabResult` /
`CommandEnv`.

## 4. What the gate enforces

`bash scripts/layer-check.sh` runs `scripts/layer_check.py --selftest`, then the check. It fails on

1. an **upward import**: a module importing a module of a layer that is neither its own nor one its
   layer may import (transitively), unless an `allow <from> -> <to> : <reason>` row names it;
2. a **cycle between layers** in the graph of the actual imports (exceptions included);
3. a production module that **no row assigns**, and a row that matches no module (stale);
4. an `allow` row for an import that does not exist or is not upward;
5. a **forbidden import in the UI core**. The UI core is every module of the `pure-layer` layers
   (UI) and every module they import, transitively. Forbidden, exactly: `Lean`, `Lean.*`, `Lake`,
   `Lake.*`, `Lean4Lean`, `Lean4Lean.*`, `LeanExport`, `LeanExport.*` (so `Lean.Elab.*`,
   `Lean.Meta.*`, `Lean.Compiler.*`, `Lean.Server.*` and also `Lean.Data.*`), and IDEiL's
   `Ideil.Rt.*`, `Ideil.Kernel.*`, `Ideil.Engine`, `Ideil.Engine.*`, `Ideil.Project.*`. `Init` and
   `Std` are allowed. The whole `Lean` library rather than its elaborator parts: today the UI core
   imports none of it, and the strict rule is the one that keeps the reducer buildable without the
   compiler; a future need (say `Lean.Data.Json` in a UI format) is a table change with its reason;
6. a disagreement between the header parser and Lean's own (`lean --deps-json` over every file),
   when `lean` is on PATH (the wrapper sources `scripts/env.sh`).

The self-test plants, in memory, an upward import, a cycle (through a planted exception), an
unassigned module, an unused row, a stale exception, `Lean.Elab.Command` / `Lean.Meta.Basic` /
`Lean.Compiler.IR.Basic` / `Lean` imported by `Ideil.UI.Update`, and `Lean.Elab.Frontend` imported
by a Core module the UI core reaches; each must be caught. It also parses a header with comments,
a doc comment containing `import`, `public`/`meta`/`all` modifiers and a `«»` name.

The tool reads only source text and writes nothing: it is safe to run from several worktrees at
once, and takes about a second (most of it `scripts/env.sh` asking elan for the toolchain).

## 5. Recorded in

`docs/STYLE.md` § "Layers" (the style guide has landed), the architecture overview
(`manual/Manual/Architecture/Overview.lean` § "The Layers"), `docs/PURITY.md` (ledger rows for the
three files). `scripts/qa.sh`: the one `layer` stage line, and the `abbrev-sync` line's path.
