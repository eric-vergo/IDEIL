# WP6-D3a status: the Architecture part of the IDEiL manual (all but the UI view layer)

2026-11-11, Opus agent; no subagent used. Branch `wt-d3a` (worktree `/Users/eric/Github/IDEIL-wt-d3a`),
cut from the local main `0ba0aff`; main merged again before the final run (no new commits on main).
`manual/.lake` is an APFS clone of `../IDEIL-wt-b5a/manual/.lake` (the main checkout has none), the
app's `.lake` an APFS clone of the main checkout's.

## What landed

| Part | Where |
|---|---|
| 14 Architecture chapters (12 written, 2 marked placeholders for D3b) and a new part page with cards | `manual/Manual/Architecture.lean`, `manual/Manual/Architecture/*.lean` |
| 35 Lean examples, every one elaborated by the docs build; 34 of them are `#eval`s whose output is checked (`leanOutput`), so a change of behaviour fails the docs gate; the one that would touch the system (`Rt.IO.run`) is compiled, not run | the chapters |
| The module mapping of `scripts/docs-coverage.sh` is a **gate** now: every module of `Ideil/` outside `Ideil/UI/` (and `EngineMain`) must be named, in backticks, by a file under `manual/Manual/Architecture/`; `Ideil/UI`, `IdeilGui`, `Main` stay report-only; `--list` prints the module → chapter map; a missing module fails (mutation-checked with a scratch `Ideil/Core/Zzz.lean`) | `scripts/docs-coverage.sh`, `scripts/docs-build.sh` (header) |

Regrouping against the brief (justified in the chapters themselves): the regex engine has a chapter of
its own (it is the most reusable piece of `Ideil.Core` and needs syntax, design and complexity
sections); `Ideil.Project` is two chapters, *Project Services* (workspace and Lake, builds, files and
search, git, settings files) and *Blueprints and Sites* (freshness, the resident session, the keyed
server, the manual's location, anchors, the viewer); `EngineMain` is in *The Engines*; the outline
scanners, which live in `Ideil/UI/Outline*.lean`, get a pointer section in *Languages and Lexers* and
belong to D3b.

## Chapters

| # | Chapter (tag) | File | Words (prose, approx.) | Examples (checked) |
|---|---|---|---|---|
| — | Architecture (part page, `architecture`) | `Architecture.lean` | 350 | — |
| 2.1 | The Overall Picture (`arch-overview`) | `Overview.lean` | 1550 | 1 (1) |
| 2.2 | The Text Core (`arch-core`) | `Core.lean` | 1950 | 4 (4) |
| 2.3 | Regular Expressions (`arch-regex`) | `Regex.lean` | 1370 | 4 (4) |
| 2.4 | Editing Operations (`arch-edit`) | `Edit.lean` | 1450 | 4 (4) |
| 2.5 | Languages and Lexers (`arch-lang`) | `Lang.lean` | 1900 | 5 (5) |
| 2.6 | The Terminal Layer (`arch-term`) | `Term.lean` | 1720 | 5 (5) |
| 2.7 | The Runtime Layer (`arch-rt`) | `Rt.lean` | 1580 | 2 (1) |
| 2.8 | The Engines (`arch-engine`) | `Engine.lean` | 2800 | 2 (2) |
| 2.9 | Kernel Checks (`arch-kernel`) | `Kernel.lean` | 790 | 2 (2) |
| 2.10 | Project Services (`arch-project`) | `Project.lean` | 1690 | 3 (3) |
| 2.11 | Blueprints and Sites (`arch-sites`) | `Sites.lean` | 1790 | 3 (3) |
| 2.12 | The User Interface (`arch-ui`) — placeholder for D3b | `Ui.lean` | 120 | — |
| 2.13 | The GUI Shell (`arch-gui`) — placeholder for D3b | `Gui.lean` | 110 | — |
| 2.14 | The Test System (`arch-testing`) | `Testing.lean` | 1640 | — |

About 20 000 words of prose. Diagrams are plain-text code blocks (theme-neutral in dark and light,
kept within 66 columns so they are not clipped); Verso's `diagram` block was not used (fixed SVG
colours).

Every declaration the prose names is a `{name}` role, so a rename or removal breaks the docs build
(it found seven wrong names while writing: `Workspace.find?` and the `Build.*` names are top-level in
`Ideil.Project`). Links between chapters and to the User Guide are `{ref}`s.

## Coverage

`bash scripts/docs-coverage.sh`: modules described by the Architecture part —
Ideil.Core 12/12, Ideil.Edit 9/9, Ideil.Engine 18/18 (incl. `Ideil.Engine` and `EngineMain`),
Ideil.Kernel 3/3, Ideil.Lang 14/14, Ideil.Project 20/20, Ideil.Rt 9/9, Ideil.Term 8/8; **93/93
gated**; report only (UI, GUI shell): 11/144. FEATURES rows 683/683, `IDEIL_*` 87/87 (unchanged).

## Acceptance

| Check | Result |
|---|---|
| `bash scripts/docs-build.sh` (final tree) | PASS, no warnings: 57 pages, 15 MB; coverage PASS (FEATURES 683/683, `IDEIL_*` 87/87, modules 93/93 gated, UI/GUI 11/144 report-only) |
| `bash scripts/qa.sh` (full, on `81ab78b` + the declaration-states fix, main merged: no change) | **QA PASS (566 s)**: build, unit-build, unit, gui-test-build, gui-test, gui-test-home, purity, brand-selftest, brand, crashdump-selftest, engine-unit-build, engine-unit, abbrev-sync, theme-sync, menu-check-guard, feature-coverage, pty, docs, crashdump all ok; 0 new crash dumps |
| after QA: example restructuring (manual only) | docs-build PASS again; purity and brand re-run on the final tree (below) |
| GUI suites | not run (no code, menu or GUI change) |

## Read-through

Built pages read in a headless Chromium (Playwright from `tests/harness/node_modules`), 1280 × 900,
`prefers-color-scheme` light and dark; 22 captures of eleven representative pages in
`docs/qa/round7/d3a/` (force-added). Fixed from the read-through: diagrams wider than the text column
were clipped (narrowed to ≤ 66 columns); long `#eval` outputs ran past the text column (the widest
examples now print one result per line; three outputs still overflow by a few characters and
scroll horizontally, Verso's `overflow-x: auto`); the comma in "Blueprints, Sites and the Viewer"
made the page's URL `Blueprints___-Sites-…` (retitled *Blueprints and Sites*).

## Things in the code that contradicted the docs (found while writing)

1. **The layering claim of the old Architecture page** ("each layer uses only the layers above it") was
   wrong. Upward edges: `Ideil.Term.Input` imports `Ideil.UI.AppMsg` (the shells' `Event` carries the
   UI's message type), so `Ideil.Edit.Abbrev` (which uses `Key`) pulls in 26 modules including UI ones;
   `Ideil.Edit.Run` imports `Ideil.UI.Reduce`; `Ideil.Core.Document` imports `Ideil.Rt.IO`;
   `Ideil.Lang.TexUnicode` imports `Ideil.Edit.AbbrevTable`; eight `Ideil.Project` modules import pure
   UI data modules (`UI.Config`, `UI.SessionText`, `UI.ThemeSpec`, `UI.Git`, `UI.Search`, `UI.Sorries`,
   `UI.FileTree`, `UI.BlueprintFresh`, `UI.Commands`); `Ideil.Kernel.Route`/`Verify` import
   `Ideil.Engine.Types` while `Ideil.Engine.Embedded` imports both. The new overview states the real
   picture. Not in B1's review §1.30.
2. **"The UI core stays free of `Lean.*`"** (PLAN-6 "Builds") holds — the import closure of
   `Ideil.UI.Update` and `Ideil.UI.View` has no `Lean.*` and no engine (`Std.Data.HashMap` only) — but no
   gate checks it; the manual says so.
3. **The external engine implements far less than `Engine.Types` suggests**: only the core fields and
   `symbols` (no hover, definition, completion, tokens, references, rename). `Engine.Types`' module
   docstring says "Two implementations exist" (no Supervised), and many fields are documented
   "Embedded only" although the supervised engine implements them.
4. `docs/decisions/WP6-D1-manual.md` §2 describes link stubs for `IdeilSys.Mem` / `c/ideil_mem.h`;
   neither exists any more (`IdeilSys` is named only in `manual/Manual/NonLean.lean`).
5. `Ideil/Kernel/Route.lean` has a stale comment: "`Mode`, `KernelError`, `Outcome`:
   `Ideil/Engine/Types.lean`" — they live in `Ideil/Kernel/Types.lean`.
6. `docs/PURITY.md`'s `External.lean` row still says "WP-08 is changing crash handling around this
   child in parallel" (history, round 1).
7. `Ideil.Project.Serve`'s module docstring lists `..` and NUL as refused; the code also refuses a
   backslash (`resolvePath`).
8. `Ideil.Project.Viewer.available` has the line `if v == some "force" then return true` twice (dead
   duplicate; behaviour unaffected).
9. `tests/kernel/run.sh` (the kernel acceptance suite) is not run by `scripts/qa.sh` (it needs the
   checkers in the toolchain); the Kernel chapter says so.
10. Running an `#eval` that reaches an IDEiL `@[extern]` inside the docs build aborts `lean` (no native
    symbol in the elaborator), and under VS Code that abort leaves a Crashpad dump: one 253 KB dump
    `~/Library/Application Support/Code/Crashpad/completed/54802afa-39aa-4a80-b2fa-44c3decbc3ce.dmp`
    (18:53) is from this package's first try; not deleted (listed for the overseer). Every later docs
    build ran under `scripts/crashpad_off.py`; the examples now never run externs.

## Docstring gaps for the style pass (production Lean untouched)

Found while writing, with what a reader of the manual needs:

- `Ideil/Engine/Types.lean`: module doc names two engines (add Supervised); "Embedded only" on
  fields the supervised engine implements (`hoverAt`, `definitionAt`, `completionsAt`,
  `semanticTokens`, `referencesAt`, `renameAt`, `goalsStructuredAt`, `declStatus`, `auditDecls`) and
  `symbols` (the external engine has it too); `Severity`, `Diagnostic`, `EngineStatus`, `Location`,
  the completion, token, symbol, goal and `Hyp` types undocumented.
- `Ideil/Engine.lean` (the root): no module docstring. `Ideil/Core/Version.lean`: no module
  docstring, `Ideil.version` undocumented.
- `Ideil/Core/Buffer.lean`: `Buffer`, `cursor`, and 14 operations (`lineCount`, `getLine`, `cur`, the
  movements) undocumented. `Ideil/Core/Undo.lean`: `Undo`, `redo`. `Ideil/Core/Document.lean`:
  `Document` and fields `path`, `existed`, `dirty`; `SaveResult`; `fromLf`.
- `Ideil/Term/Screen.lean`: `Color`, `Style`, `Cell`, `Screen`, the colour constants, `blank`, `get`.
  `Ideil/Term/Input.lean`: `Key`, `Mods`, `MouseButton`, `MouseKind`, `Mouse`, `Event` have no
  docstring of their own, and the module doc does not mention why it imports `Ideil.UI.AppMsg`.
  `Ideil/Term/Vt.lean`: 37 undocumented (the parser, cursor and mode types, `VtScreen`).
  `Ideil/Term/Ansi.lean`: the escape-sequence constants.
- `Ideil/Lang/Lex.lean`: `Kind`, `State`, `SemKind` and the identifier predicates copied from the
  toolchain; `Ideil/Lang/Lang.lean`: `Lang` and its seven functions; each scanner's `State` and
  `scanLine` (`Json`, `Markdown`, `Python`, `Shell`, `Toml`, `Yaml`).
- `Ideil/Engine/Protocol.lean`: `Req`, `Resp`, `Notify` and their constructors (the wire format's
  reference); `Ideil/Engine/Supervised.lean`: `State`, `WatchCfg` (fields), `WatchAct`;
  `Ideil/Engine/Worker.lean`: `Args`, `serve`; `Ideil/Engine/External.lean`: 13.
- `Ideil/Kernel/Types.lean`: `Route.Mode`, `KernelError`, `Route.Outcome`, `Verify.Checker`,
  `Verify.Outcome`, `Verdict` (types and constructors).
- `Ideil/Rt/IO.lean`: 45 (the `@[extern]` syscalls, `Fd` operations, `Stat`, `Kind`);
  `Ideil/Rt/Interp/*`: `Value`, `Error`, `Config`, the evaluator's helpers, 31 in `Prim.lean`.
- `Ideil/Project/*`: `Workspace`, `SetupResult`, `Snapshot`, `Run`, `Fingerprint`, and the
  per-file `path` / `load` / `save` helpers.
- Ticket names and plan-file references (`WP-08`, `QA1-04`, `round 6 B2`, `docs/plan2/…`) in most
  module docstrings of these directories — they render into the API reference.

(A heuristic count — public `def`/`structure`/`inductive`/`abbrev`/`opaque` without a docstring,
fields and constructors not counted — gives 400 across `Ideil/{Core,Edit,Lang,Term,Rt,Engine,Kernel,
Project}` and `EngineMain.lean`.)

## What D3b must cover

- *The User Interface* (`manual/Manual/Architecture/Ui.lean`, tag `arch-ui`, already linked from the
  overview, Edit, Term, Lang, Testing): `State` and `EditorDoc`, the reducer (`Update`, `Reduce`,
  the `Run*` handlers and their order), `Commands`/`KeyMap`/`MenuTree`, `AppMsg`/`AppJob`, the shared
  shell loop (`App`: `Shell`, `Platform`, `Hooks`, `tickOnce`) and `EngineBridge` (ops and goals
  tasks, kernel checks, builds), the views and view models, the pixel chrome (`Px*`, `PxFrame`,
  `PxTargets`: named targets), hit testing, `DisplayMap`/math display, `Highlight` caches, sessions,
  themes (`Theme*`), `Outline`/`OutlineLean`.
- *The GUI Shell* (`Gui.lean`, tag `arch-gui`, linked from the overview and Testing): `IdeilGui`
  backend interface, raylib/AppKit backend and the stub, `Loop`, `Render`, menus, web views and
  `WebSync`, input, live resize, `Script`/`Probe`, the C/Objective-C layer.
- Make the module mapping gate cover `Ideil/UI/` and `IdeilGui/` (drop the report-only branch in
  `scripts/docs-coverage.sh`: the `gated` function) once those chapters list their modules.
- The overview's "Three Programs" and "The Pure Reducer" sections describe the shells only as far as
  the reducer rule needs; D3b may want to move detail there.

## Not done / notes

- No screenshots of the app (none needed; `scripts/docs-shots.sh` not run, GUI lock not taken).
- `scripts/qa.sh` was run as below; the GUI suites were not (no GUI or menu change).
