# IDEIL round 5: side-by-side blueprint, in-app viewer, VS Code look, coverage

Approved plan: `~/.claude/plans/federated-baking-widget.md` (2026-11-09). This file is the executable
version: every package below is meant to be runnable by an agent that has only this file, the code and
the files it names. File:line references were re-checked against `6255726` on 2026-11-09 by P0
(corrections to the approved plan are marked **[P0]**); re-verify before editing, lines drift.

## Context

Round 4 shipped (`docs/NIGHT-REPORT-4.md`, HEAD `6255726`). Eric's testing produced:

1. The OUTLINE is empty for Lean files (it works for Markdown).
2. A much richer Verso blueprint, using the old side-by-side blueprint (`/Users/eric/Github/IDEIL/SBS.png`)
   as a *style* guide: two-column nodes (statement + proof toggle left, highlighted Lean declaration
   right), status glyphs in the heading (◐ ⚠ …), type hovers on the Lean side, a left sidebar (Blueprint
   Home, numbered chapters, Dependency Graph, Paper [web]/[pdf], GitHub) with a light/dark switch at its
   foot, dark mode. Verso-native authoring only. Implemented in forks of verso, subverso and
   verso-blueprint under `eric-vergo`, written to be upstreamed, with nothing IDEIL-specific in them.
3. IDEIL's non-HTML blueprint integration goes; one HTML site serves the in-app viewer and (later) GitHub
   Pages. Reader/work-queue features move into the site.
4. Opening a blueprint is fast: IDEIL tracks freshness itself; nothing rebuilds when up to date.
5. Visual polish (the tab strip looks janky).
6. Broader test coverage of user features.
7. Replicate the VS Code 2026 default dark UI (colours, fonts, layout, styling).

Decisions taken with Eric: full pixel-level chrome with a proportional UI font (the editor text stays a
monospace cell grid); the activity bar returns, no minimap; the viewer is in-app (a tab, works in
splits) and detachable to its own window; terminal `ideil` opens a standalone native viewer window
(browser fallback without a window server); forks based on the `v4.35.0` line; Rokicki bumped to Lean
4.35.0 via a fresh `/tmp` clone → branch + PR on `eric-vergo/Rokicki-s-Constant` (local checkouts
untouched); second acceptance project Noperthedron (`ejgallego/verso-noperthedron`); round-4 protocol.

## Findings (verified by P0)

- **Outline**: on a project pinned to another toolchain (Rokicki at 4.34.1, IDEIL at 4.35.0)
  `EngineBridge.guardEngine` (`Ideil/UI/EngineBridge.lean:123-146`) picks the *external* engine.
  `Ideil/Engine/External.lean` is a real LSP client (`request`/`await` :81-99, `goalsAt` :238-250 is the
  template) but its `Engine` record (`create` :283-343) has no `symbols` field, so the default
  `pure #[]` (`Ideil/Engine/Types.lean:490`) applies. Refusals: `RunChrome.kick` :42 (`if
  s.engineLabel.startsWith "external" then s`), `EngineBridge.unavailableAnswer` :1033-1039 and its use in
  the poll step 6 at :1436-1445, `View.drawOutline` :732-733 (`(symbols unavailable)`), `EngineMain.lean`
  :494-500 (`--engine external --symbols` prints `unavailable`) **[P0: the plan missed EngineMain]**.
  `Outline.symbols` (`Ideil/UI/Outline.lean:172-179`) has scanners for markdown/toml/python/shell/yaml and
  `| _ => #[]` for Lean. The embedded engine answers with `FileWorker.handleDocumentSymbol` +
  `flattenSymbols` (`Ideil/Engine/Embedded/GoTo.lean:264-271`); the external answer is the same LSP
  payload, so its output can be compared to `tests/engine/fixtures/features.symbols.expected`.
- **Blueprint in IDEIL**: non-HTML = `Ideil/Project/{Blueprint,Html}.lean` (299 + 723 lines),
  `Ideil/UI/{Blueprint,BlueprintSite,RunBlueprintDoc,WorkQueue}.lean`, the work-queue half of
  `RunSorries.lean`, `DocKind.blueprint` (`Ideil/UI/Diff.lean:47-48`). HTML = `c/ideil_gui_web.m` (99
  lines: separate `NSWindow` "ideil.web" + strip + `WKWebView` + event queue) + `Ideil/UI/RunWeb.lean`
  (101 lines; `jumpHook` :57 is a stub). Build = `lake exe vbp build --verbose [--serve]` every time
  (`Ideil/Project/Build.lean:94-97` `vbpArgs`), no staleness check. `Workspace.blueprint?`
  (`Ideil/Project/Workspace.lean:143`).
- **verso-blueprint** (`/Users/eric/Github/verso-blueprint`, `src/VersoBlueprint/`): node shell
  `Informal/Block/Render.lean:739 renderInformalBlockShell`; CSS in `Informal/Block/Assets.lean`; `--bp-*`
  variables in `Commands/Common.lean:20…`; `StyleSwitcher.lean` sets `html[data-bp-style]`; status glyphs
  in `Informal/CodeSummary.lean:~301`; `(lean := "Foo.bar")` panels show signature + docstring only
  (`ExternalDeclRender.lean:~559`), no declaration source; no dark mode; nondeterminism: `compiledAt`
  (`PreviewManifest.lean:487`), absolute source paths, git metadata; `--delay-html-single` /
  `--resume-html-single` (`PreviewManifest/Cli.lean:24-29`); `vbp build` runs the generator via `lake env
  lean --run <gen> --output <dir>` (`VbpMain.lean:367`).
- **subverso**: `subverso-extract-mod` / Lake facet `:highlighted` give per-module JSON with
  `items[].defines`; no by-name declaration API.
- **GUI**: monospace cell grid (`c/ideil_gui.c` 94 lines, `c/ideil_gui_font.c` 95), 4 `Deco` primitives
  (`Ideil/Term/Screen.lean:69-80`: `hline vline box boxFill`, cell units), no UI font, no icons; 74 theme
  slots (`Ideil/UI/ThemeSlot.lean`, `all` :104), presets `darkPlus dark16 light` (`ThemeSpec.lean:252`).
  Hard-coded colours **[P0 corrected]**: `c/ideil_gui.c:9` (`BG = {30,30,30}`) and `:63` (cursor
  `{255,200,0}`), `c/ideil_gui_win.c:19` (clear colour), `IdeilGui/Raylib.lean:96-104` (`defaultFg/Bg`,
  xterm palette). Tab strip: `View.drawTabBar` :454, `State.tabBarItems` :958, `State.tabAt` **:1041**
  (plan said 1052). Backend API `IdeilGui/Backend.lean:35`. No golden-image tests; `gui-regress.sh` probes
  exact colours/ink counts (`tests/gui/png_probe.py`). No feature-coverage matrix exists.
- **Every C file stays under 100 lines** (`scripts/purity-check.sh`, `docs/PURITY.md`):
  `c/ideil_gui_web.m` is at 99, `c/ideil_gui_menu.m` 98, `c/ideil_gui.c` 94. New native code goes in new
  files with PURITY rows; the language bar must stay ≥ 90 % Lean.
- **VS Code's 2026 default dark theme is "Dark 2026", not "Dark Modern" [P0]**: VS Code `main`
  `src/vs/workbench/services/themes/common/workbenchThemeService.ts` has `COLOR_THEME_DARK = 'Dark
  2026'`; the VS Code on this Mac (1.145.2) ships `extensions/theme-defaults/themes/2026-dark.json`, which
  `include`s `dark_modern.json` (→ `dark_plus.json` → `dark_vs.json`). Track V targets **Dark 2026** (what
  Eric's VS Code shows, and what V4's reference screenshots will show) and adds Dark Modern as a preset.
  Overseer: confirm (open question in the P0 report).

## Operating protocol

- **Roles.** Fable (`claude-fable-*`) is the overseer only: dispatch, `git merge`/`push`, run the
  acceptance suites, write nothing but the night-log line if needed (prefer a Sonnet agent for that).
  **All file edits are made by agents dispatched with an explicit model**: `model: "opus"` for packages
  (code, tests, QA, fixes), `model: "sonnet"` for the night log, mechanical docs and keep-both merges.
  Never dispatch without the model argument (round 4 lost a night to inherited models:
  `docs/decisions/WP4-agent-model.md`).
- **Slots.** Two worktree slots, each held by one Opus agent. Each Opus agent **may spawn one Sonnet
  subagent at a time** (Agent tool, explicit `model: "sonnet"`, same worktree) for mechanical parts of its
  package (test scaffolding, repetitive edits, doc/status files, log triage); it reviews that output
  before reporting and stays responsible for it. No deeper nesting, no Fable subagents.
- **Worktrees.** `git worktree add -b wt-<pkg> /Users/eric/Github/IDEIL-wt-<pkg> <main HEAD>`; in the
  worktree: `ln -s /Users/eric/Github/IDEIL/vendor/lean4lean vendor/lean4lean` and `ln -s
  /Users/eric/Github/IDEIL/tests/harness/node_modules tests/harness/node_modules`; **never `git add`
  either symlink**; `source scripts/env.sh`; `git merge --ff-only <main>` before starting if the branch is
  behind. Fork packages (S1–S4) work in the fork clones instead (`docs/decisions/WP5-forks.md`), one
  agent per clone at a time, and IDEIL-side docs/status in an IDEIL worktree.
- **Isolation.** Every IDEIL run by an agent: `IDEIL_CONFIG=/tmp/<pkg>/config IDEIL_RECENT=off
  IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off` (+ any new override this round adds, e.g.
  `IDEIL_BLUEPRINT_CACHE`, B9). Never touch `~/.config/ideil/` (Eric's `config`, `recent` live there), the
  Rokicki checkouts (`/Users/eric/Github/Rokicki-s-Constant`, `/Users/eric/Github/Rokicki's Constant`,
  `/Users/eric/Documents/GitHub/Rokicki-s-Constant`), or any process the agent did not start. GUI runs on
  projects use copies under `/tmp` (QA6-102: no symlink into `~/Documents`). Run Lake in test projects as
  `~/.elan/bin/lake`.
- **Builds.** `lake build --wfail` for everything incl. test executables; no new warnings.
- **Records.** One decision file per deviation `docs/decisions/WP5-<pkg>-<topic>.md`; one status file per
  package `docs/status/WP5-<pkg>.md` (acceptance tails table, real-input table with shot paths, open
  notes; format of `docs/status/WP4-B3.md`); night log `docs/NIGHT-LOG-5.md` (resume point; one dated
  bullet per dispatch/merge with hashes and acceptance tails). QA writes `docs/qa/round6/` and bug rows
  `QA8-<pass><nn>` in `docs/qa/BUGS.md`. Scenario numbers continue from **95** (`ls tests/scenarios`
  first). Designs, if any, in `docs/plan5/`.
- **Commits.** Small, on the package branch; message subject `<PKG>: <what>`; trailers exactly as in the
  agent's own attribution reminder, i.e. `Co-Authored-By: Claude <its model name> <noreply@anthropic.com>`
  and `Claude-Session: <url>` (see `git log -3`). In the forks: upstream style instead (`type: summary`,
  WP5-forks.md), still with the trailers.
- **Merging.** The overseer merges (`--no-ff` or ff) after running the acceptance on the merged tree,
  pushes after every merge, `caffeinate` detached for the night, 40-minute heartbeat. QA and fix passes
  run **solo** (no other slot active). Outward-facing actions allowed: pushes to the three `eric-vergo`
  forks, push of a `lean-4.35` branch + one PR on `eric-vergo/Rokicki-s-Constant`. Not allowed without
  asking Eric: PRs/issues against `leanprover/*`, anything on `ejgallego/verso-noperthedron`.

**Common acceptance (IDEIL packages)**: `lake build --wfail && lake exe ideil-test && lake exe
ideil-gui-test && lake exe ideil-engine-test && bash scripts/purity-check.sh && bash
scripts/home-leak-check.sh` (for `ideil-test`, `ideil-gui-test`, `ideil-engine-test`) `&& pty suite
(IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib) && bash scripts/gui-smoke.sh && bash
scripts/gui-regress.sh`; + `bash tests/engine/run.sh` for engine packages; + `bash scripts/bundle-app.sh
--test && bash scripts/mac-menu-check.sh` for GUI/menu packages. (`scripts/qa.sh` wraps most of these;
~7 min.) Round-4 rules stay: mouse-only GUI script per feature (`tests/gui/<pkg>_mouse.txt`, only `wait
move mouse menu resize shot quit` steps), UI core free of `Lean.*` and direct `IO.FS`/`IO.Process`, every
new `~/.config/ideil/*` or cache file gets an env override + `disabled` ref in the test mains + harness
default `off` + home-leak coverage.

**Hot spots** (append-only, one marked block per package): `State.lean` (`AppJob`, `State`, `EditorDoc`,
`EngineUpdate` fields at the end), `AppMsg.lean`, `Commands.lean` (constructors + `all` + `title`),
`KeyMap.lean`, `Run.lean` handler list, `Update.lean` hook lines, `App.lean` job arms,
`IdeilGui/Menu.lean` (+ `LeanTests/MacMenuBar.lean` expected list), `IdeilGui/Loop.lean`, `lakefile.lean`
targets, `scripts/gui-smoke.sh` list, `docs/PURITY.md` rows, `docs/THIRD-PARTY.md`. **`View.lean`,
`Layout.lean`, `Chrome.lean`, `Theme*.lean`, `c/ideil_gui*.c` belong to track V while V1–V4 run: no other
package edits them at the same time** (B8 adds one dispatch line to `View.drawEditor` and must land
before V1 starts or after V3 merges; B7 deletes blueprint draw code before V2).

## Test projects

**Noperthedron** (`/tmp/noper5`, read-only upstream, never pushed). Recorded by P0 on 2026-11-09:

- `git clone https://github.com/ejgallego/verso-noperthedron /tmp/noper5 && cd /tmp/noper5 && git
  submodule update --init --recursive` (submodules: `Noperthedron` = `jcreedcmu/Noperthedron` at
  `0ec3d16`, a path dependency of the root; `tools/verso-harness` = `ejgallego/leanblueprint-to-verso`).
  HEAD `3071cda` (2026-10-22).
- Toolchain `leanprover/lean4:v4.35.0` (root and `Noperthedron/`). Root `lakefile.lean`: `require
  Noperthedron from "./Noperthedron"`, `require VersoBlueprint from git
  "https://github.com/leanprover/verso-blueprint.git" @ "v4.35.0"` (manifest: `d3f20dc`, 4 commits behind
  the fork base `4943d33`; verso `304b856`, subverso `892d6dc` = the fork bases), `require mathlib …
  @ "v4.35.0"` (`56a0058`); library `Contents` (roots `Authors Contents Chapters Bibliography Macros`), exe
  `blueprint-gen` (`Main.lean`).
- Build as-is: `~/.elan/bin/lake exe cache get` (131 s) → `lake build` (189 s) → `lake exe vbp build
  --output _out/site` (14 s): all exit 0; site `_out/site/html-multi/` (22 entries, 16 MB). No-op times:
  `lake build` 3 s, `vbp build` 9 s. (Upstream CI runs `scripts/ci-pages.sh`, i.e. `lake exe vbp build
  --output _out/site` plus harness checks.)
- **On the forks** (the state `/tmp/noper5` is in now): replace the VersoBlueprint require with the three
  root requires of `docs/decisions/WP5-forks.md` ("Requires", mechanism 1), then `lake update
  VersoBlueprint verso subverso` (19 s), `lake build` (72 s), `lake exe vbp build --output _out/site`
  (14 s): all exit 0; manifest shows the three packages at `inputRev sbs` from `eric-vergo`. Originals saved
  in `/tmp/noper5-logs/{lakefile.lean,lake-manifest.json}.upstream`. After each push to a fork's `sbs`:
  `lake update VersoBlueprint verso subverso && lake exe vbp build --output _out/site`.
- If `/tmp` was wiped (reboot), redo the clone and both steps (≈ 7 min with the Mathlib cache).

**Rokicki** (`/tmp/rok5`, created by R0): `git clone https://github.com/eric-vergo/Rokicki-s-Constant
/tmp/rok5` (never the local checkouts). Today: Lean `v4.34.1`, `lakefile.toml` requires VersoBlueprint
`a1cf706…` (head of upstream `v4.34.0`) then mathlib `v4.34.1` (mathlib last on purpose: later requires
shadow earlier ones), libs `RokickiConstant`, `Comparator`, `ComparatorChallenge`, `RokickiBlueprint`
(`srcDir = "blueprint"`), generator `BlueprintMain.lean`. After R0 it is on 4.35.0; for the fork sites add
the three fork requires (TOML `[[require]]` tables, before mathlib) on a local, never-pushed edit.

**Fixture projects** in IDEIL tests: a 4.34-pinned mini project for O1 (`tests/fixtures/proj434/`:
`lean-toolchain` `leanprover/lean4:v4.34.1`, `lakefile.toml`, one `A.lean` with `namespace`/`def`/
`theorem`/`structure`/`instance`/`section`); the fake-toolchain recipe of B1 (`tests/pty/README.md`) for
blueprint flows without Lake.

## Interface contract (names pinned)

- O1: `External.symbols : State → IO (Array Symbol)`; `Engine.symbols` filled in `External.create`;
  `Outline.lean (lines) : Array UISymbol` + `Outline.symbols .lean` returning it; `EditorDoc.symbolsSyntactic
  : Bool` (true while the shown symbols come from the scanner).
- B8: `DocKind.web (w : WebTab)`, `WebTab {id : Nat, url : String, title : String, detached : Bool}`,
  `State.webTabs` lookups by `id`; Backend `webViewShow (id url x y w h)` / `webViewHide id` /
  `webViewClose id` / `webViewDetach id` / `webViewDock id` / `webViewSnapshot id path` (pixel rect in
  window points), stub log lines `webview show <id> <url> <x> <y> <w> <h>` etc.; `AppMsg.webEvent` gains
  the tab id (`kind id arg`); native file `c/ideil_gui_webview.m` (+ `_webview2.m` if needed, each < 100
  lines); `Ideil/Project/Serve.lean` static server (`Serve.start root port? : IO Server`, `Server.url`,
  `Server.stop`); `Commands`: `blueprintOpen` now opens the web tab; `webDetach`, `webDock`,
  `blueprintReveal` (`Blueprint: Reveal in Blueprint`); viewer mode `ideil-gui --viewer <url>`.
- B9: `Ideil/Project/BlueprintCache.lean` (`Fingerprint {total : String, chapters : Array (String ×
  String)}`, `compute ws info : IO Fingerprint`, `load/save` under `IDEIL_BLUEPRINT_CACHE=<dir>|off`,
  default `~/Library/Caches/ideil/blueprint/<hex of realpath hash>.json` on macOS, `$XDG_CACHE_HOME` /
  `~/.cache/ideil/blueprint/` elsewhere), `BlueprintState.freshness : Freshness | unknown | fresh |
  stale (chapters : Array String) | building`.
- S3 anchors: every node's root element carries `data-lean-decls="<Name1> <Name2>"` and, per declaration,
  `data-lean-source="<module-relative path>:<startLine>:<startCol>-<endLine>:<endCol>"` (1-based lines,
  0-based UTF-16 columns as LSP); links `lean:decl/<Name>` (and `lean:source/<path>:<line>:<col>`) are
  the jump URLs an embedding viewer intercepts. Generic, not IDEIL-named.
- V1: Backend `drawUiText (x y : Nat) (text : String) (size : Nat) (color : UInt32) (weight : Nat)`,
  `measureUiText (text size weight) : IO Nat`, `drawRectPx (x y w h color)`, `drawRoundRectPx (x y w h
  radius color)`, `drawLinePx (x0 y0 x1 y1 thick color)`, `drawIcon (codepoint x y size color)` (all in
  window points; HiDPI scaling in C), queued like decos and replayed after the cell canvas; `Screen.chrome
  : Array ChromeOp` beside `decos`/`images`; `Layout.px : PxLayout` (pixel rects of every region; the
  cell rects derived from it); stub logs `ui text …`, `ui rect …`, `ui icon …`.

## Packages

Each spec: goal, files, deliverables, tests, acceptance (beyond common), hot spots, needs.

### P0 — Setup (Opus; done 2026-11-09, `docs/status/WP5-P0.md`)

Forks created and cloned by the overseer; P0 created `sbs` in each at the base revs and pushed it; wrote
`docs/decisions/WP5-forks.md` (bases, branch scheme, require mechanism, upstreaming rules, license);
cloned and built Noperthedron (as-is and on the forks); this plan; HANDOFF pointer; `docs/NIGHT-LOG-5.md`.

### R0 — Rokicki → Lean 4.35.0 (Opus, slot A, first)

- Goal: Rokicki builds (library + blueprint site) on Lean 4.35.0, pushed as branch `lean-4.35` with one
  PR on `eric-vergo/Rokicki-s-Constant` (base `main`).
- Work in `/tmp/rok5` only (fresh clone, above). `lean-toolchain` → `leanprover/lean4:v4.35.0`;
  `lakefile.toml`: VersoBlueprint `rev` → the head of upstream `v4.35.0` (`4943d33…`, record it; a branch
  name `v4.35.0` is acceptable only if Rokicki already pins branch names: it pins a SHA, keep a SHA),
  mathlib `rev = "v4.35.0"`; keep mathlib last; `~/.elan/bin/lake update` (full update is right here),
  `lake exe cache get`, `lake build`, `lake exe vbp build` (as `blueprint/README.md` says), fix every
  breakage in Rokicki's own sources (Mathlib renames, VersoBlueprint syntax drift between 4.34 and 4.35:
  read verso-blueprint's `doc/MANUAL.md` and git log `upstream/v4.34.0..upstream/v4.35.0` for migrations),
  no `sorry` added, `Comparator` still builds; update `README.md`/`blueprint/README.md` version mentions.
- Deliverables: branch `lean-4.35` pushed to `origin` (`eric-vergo/Rokicki-s-Constant`), PR opened with
  `gh pr create --repo eric-vergo/Rokicki-s-Constant --base main --head lean-4.35` (title `Bump to Lean
  4.35.0 (Mathlib v4.35.0, VersoBlueprint v4.35.0)`, body: what changed, build/blueprint commands run,
  timings). Times recorded: cache get, full build, blueprint build, no-op blueprint build.
- Acceptance: in `/tmp/rok5` `lake build` exit 0 with no new warnings in Rokicki modules; `lake exe vbp
  build` exit 0 and `_out/site/html-multi/index.html` exists; `git -C /Users/eric/Github/Rokicki-s-Constant
  status` unchanged (agent never touches it). Status `docs/status/WP5-R0.md` in an IDEIL worktree.
- Needs: P0. Hot spots: none in IDEIL.

### O1 — Lean outline under every engine (Opus)

- Goal: the OUTLINE and breadcrumbs show Lean symbols under the external engine, instantly from a
  syntactic scan, then replaced by the engine's answer; read-only tabs and `engine: off` get the scan.
- Files: `Ideil/Engine/External.lean`, `Ideil/UI/Outline.lean` (+ new `Ideil/UI/OutlineLean.lean` if it
  grows past ~150 lines), `Ideil/UI/RunChrome.lean`, `Ideil/UI/EngineBridge.lean`, `Ideil/UI/View.lean`
  (one condition), `EngineMain.lean`, `Ideil/UI/State.lean` (one field), tests.
- Deliverables:
  1. `External.symbols st`: `request st "textDocument/documentSymbol" {textDocument := {uri}}` with
     `await` and the goal timeout; decode both result shapes: hierarchical `DocumentSymbol[]` (what Lean
     sends: reuse/port `flattenSymbols` from `Embedded/GoTo.lean`, factoring it into `Engine/Types.lean`
     or a shared module so both engines use one function) and flat `SymbolInformation[]` (nest by range
     containment). LSP kinds → `SymbolKind`: Namespace(3)/Module(2)/Package(4) → `namespace`, the
     section-like kinds Lean uses for `section` → `section`, everything else → `declaration`. Positions:
     LSP UTF-16 → codepoints via the document's `FileMap` for the requested version (`textForVersion`).
     Wait for the document to be idle first (same rule as `goalsAt`); empty array on timeout/error.
     Add `symbols := symbols st` in `create`.
  2. `EngineBridge`: `.symbols` requests go to the engine for external tabs too (drop `.symbols` from
     `unavailableAnswer`'s effect for external; the other kinds stay unavailable); `RunChrome.kick` drops
     the `external` bail (:42); `View.drawOutline` :733 no longer says `(symbols unavailable)` for
     external (keep it only when no scan and no engine: never, after this package; replace with
     `(no symbols)`).
  3. `Outline.symbols .lean`: a comment/string-aware syntactic scanner using `Ideil/Lang/Lex.lean`'s
     lexer (no `Lean.*` in `Ideil/UI`): `namespace X`/`end X`, `section [X]`/`end`, declarations
     `def theorem lemma abbrev instance structure class inductive opaque axiom example` with modifiers
     (`private protected noncomputable partial unsafe @[…]` and doc comments before) at line start; name =
     the next identifier (`instance` without a name → `instance : <type head>` as Lean's server names it,
     e.g. `instance : Add Point`); ranges to the line before the next declaration/`end`; depth from the
     namespace/section stack; `mutual` blocks flattened. Output equal in names/depth/kind to the engine's
     for `tests/engine/fixtures/features.lean` (ranges may differ: document where).
  4. Display rule: on a text version with no engine answer yet, `kick` fills `symbols` from the scanner
     with `symbolsSyntactic := true` and **does not set `symbolsGot`**, so the engine request still goes
     out; the engine answer replaces it (empty engine answer while elaborating does not wipe the scan).
     Read-only tabs, `engine: off`, a dead external engine: the scan only.
  5. `EngineMain --engine external --symbols FILE` prints the symbols (remove `a.symbols` from the gate at
     :494-500).
  6. Check `pathToUri` (`Engine/Types.lean:640`) with apostrophe and space paths (`/tmp/o1/Rokicki's
     Constant/A.lean`): the URI must match what `lean --server` echoes (percent-encoding of `'`); fix if
     not, with a unit check.
- Tests to add/update: `LeanTests/PerTypeLanguages.lean:189` (`Outline.symbols .lean md` is no longer empty: use a
  non-Lean text there or assert the scan); `LeanTests/QuickOpenChromeRegressions.lean:151-152` (external now shows symbols;
  read-only shows the scan); new `LeanTests/LeanOutline.lean` (scanner table: comments/strings with
  `def` inside, doc comments, attributes, `instance` naming, nested namespaces, `mutual`, `where`
  helpers excluded; display rule: scan then engine answer, `symbolsGot` untouched by the scan);
  `tests/engine/run.sh`: drop `--symbols` from the external-unavailable loop at :288 and add an external
  symbols section comparing `features.symbols.external` to `features.symbols.expected`; pty scenario
  `95_outline_external` (fixture project on 4.34.1 → engine label external, OUTLINE filled); GUI script
  `tests/gui/outline_mouse.txt` on the fixture project (click an outline row → cursor moves; shot).
- Acceptance: common + `tests/engine/run.sh`; real: `/tmp/rok5` before R0's bump or the 4.34 fixture:
  open `Defs.lean`-like file → scan appears at once, engine outline within the elaboration time.
- Needs: P0. Hot spots: `State.lean` one field, `View.lean` one line (before V1 starts).

### S1 — subverso: declaration source by name (Opus, fork)

- Goal: given module highlight data, return the highlighted source of a declaration by name (with hovers
  and the source range), cacheable per module; generic, upstreamable.
- Where: `/Users/eric/Github/subverso`, branch `feat/declaration-source` off `892d6dc`; merged into `sbs`.
- Deliverables: an API in `src/SubVerso/Module.lean` or a new `src/SubVerso/Module/Decl.lean` (imported
  from `SubVerso.lean`: no orphan modules): `Module.findDecl? (m : Module) (n : Name) : Option
  DeclSource` with `DeclSource {name, code : Highlighted, range? (start/end line+col), kind}` built from
  `items[].defines` (a command item whose `defines` contains `n`); structures and classes (fields,
  constructors map to the defining command), instances (auto-generated names `instAddPoint` and
  `defines` entries), `mutual` blocks (the whole block), declarations produced by `where`/`deriving`
  (map to the parent command). Optional JSON index `<mod>.decls.json` (name → item index) emitted by the
  `:highlighted` facet only if measurement shows lookup is a bottleneck. No change to the existing JSON
  format consumers depend on (subverso: formats are internal; expose functions).
- Tests: in subverso's own suite (`lake exe subverso-tests`, `Tests.lean`/`InternalTests.lean`):
  def/theorem/structure/class/instance/mutual/where cases from a small test module; the formalities
  (headers, no `import Lean`, `lake query SubVerso:orphanMods` empty), demodulize check (`python3
  demodulize.py src` on a scratch copy compiles with the oldest supported toolchain is CI's job: at least
  keep to APIs that exist in 4.0-era Lean or guard them as the existing code does).
- Acceptance: `lake build` and `lake exe subverso-tests` green in the clone; measured: highlight + lookup
  time for Rokicki's largest module and for one Noperthedron chapter module (`docs/status/WP5-S1.md`).
- Needs: P0. Upstream note: PR `feat: look up a declaration's highlighted source by name` later (S4).

### S2 — verso: dark theme + toggle for VersoManual (Opus, fork)

- Goal: every VersoManual site gets dark values and a light/dark/auto toggle; plus the minimal generic hook
  S3's sidebar needs (if any; prefer none: verso-blueprint injects its own CSS/JS already).
- Where: `/Users/eric/Github/verso`, `feat/manual-dark-theme` off `304b856`.
- Deliverables: dark values for `verso-vars.css` (the Manual's CSS variables) under `html[data-theme="dark"]`
  and `@media (prefers-color-scheme: dark)` for `html:not([data-theme="light"])`; dark `highlightingStyle`
  token colours (readable on the dark background, same hue families as the light ones); tippy hover theme
  dark; a toggle control in the Manual's header/toc (sun/moon switch like `SBS.png`'s foot) persisting the
  choice in `localStorage` (key `verso-theme`), default `auto`; no flash of the wrong theme (inline
  `<head>` script sets `data-theme` before CSS paints). Release-note entry under
  `doc/UsersGuide/Releases/Entries/` (version per README: the version under development), copyright
  headers on new files, prettier-clean JS/CSS.
- Tests: `lake build`, `lake test` (TeX check may need inkscape: note if skipped), `lake exe demosite`,
  `./generate.sh` (the manual) with screenshots light/dark of two pages; browser test under
  `browser-tests/` for the toggle (persisted after reload, `prefers-color-scheme` honoured) if the uv
  environment works locally.
- Acceptance: the above green; Noperthedron site on `sbs` (after merge) renders in dark with readable
  code and hovers (shots in the status file).
- Needs: P0. Upstream: talk-first rule (WP5-forks.md) → prepared as a branch only.

### S3 — verso-blueprint: side-by-side blueprint (Opus, fork, several branches)

Branches off `4943d33`, each merged into `sbs` when done; tests per verso-blueprint's rules
(`scripts/lean-low-priority lake build`, `lake test`, `./scripts/generate-test-blueprints.sh`,
`./scripts/validate-test-blueprints.sh`, `tests/browser` where touched; `doc/MANUAL.md` updated per
feature; commits `type: summary`; authorship headers: Eric).

1. `feat/side-by-side-nodes`: node layout in two columns: left = heading (kind, number, title, status
   glyph), statement, collapsible proof (`Proof [show]` folded by default per `foldProofBlock`), right =
   the Lean declaration **source** of each `(lean := …)` name, highlighted (S1 via the `:highlighted`
   facet data, with hovers like `SBS.png`'s `riemannZeta` tooltip), several declarations stacked; one
   column under ~900 px. Offered as a style through `StyleSwitcher.lean` (`html[data-bp-style="sbs"]`)
   and settable as the site default (a generator option, e.g. `blueprintStyle := .sideBySide`). Fallback
   when no source is found: today's signature + docstring panel.
2. `feat/dark-theme`: dark values for every `--bp-*` variable (`Commands/Common.lean`), graph
   (`blueprint-graph-*.mjs` colours), summary/status CSS; follows S2's `data-theme` and works without S2
   (own `prefers-color-scheme` rule) so it can be upstreamed independently.
3. `feat/sidebar`: left sidebar like `SBS.png`: Blueprint Home, numbered chapters (current bold), a rule,
   Dependency Graph, configurable external links (Paper [web], Paper [pdf], GitHub: from generator
   options, absent when unset), a rule, theme switch at the foot; collapsible on narrow screens; uses
   Verso's TOC data.
4. `feat/work-queue-page`: a generated "Ready to prove" page from the manifest data (nodes with
   `statementStatus = ready` or `proofStatus ∈ {ready, incomplete}`, ready first, with `needs:` links) —
   replaces IDEIL's native work queue; linked from the sidebar.
5. `feat/reproducible-output`: generator options to omit `compiledAt` and git metadata and to emit source
   paths relative to the package root; with them, two builds of an unchanged project are byte-identical
   (test: build twice, `diff -r`).
6. `feat/lean-source-anchors`: the anchor contract above (`data-lean-decls`, `data-lean-source`,
   `lean:decl/<Name>` links on the Lean panel heading); documented in `doc/MANUAL.md` as an API for
   embedding viewers.
- Acceptance: each branch's tests green; `sbs` merged; Noperthedron (`/tmp/noper5`) and the Rokicki copy
  build on `sbs` (fork requires) and render light + dark (shots of the same two chapters; compare to
  `SBS.png` in the status file); browser test for the proof toggle and the theme switch.
- Needs: S1 (for 1), S2 optional (2 must not need it). Order inside S3: 6 and 5 first (small, unblock
  B8/B9), then 1, 2, 3, 4.

### S4 — Acceptance sites + visual review (Opus, fork)

- Goal: both sites build from `sbs`, reviewed against `SBS.png` light and dark; fix loop in the forks;
  feature branches rebased onto current upstream (`verso main`, `subverso main`, verso-blueprint's
  `default_dev_branch`) as `*-upstream` branches ready for PRs (not opened).
- Deliverables: `docs/qa/round6/SITES.md` (rows: page, light/dark shot paths, finding, fixed-in commit);
  the PR text drafts (`This PR …`, verso release note) in `docs/plan5/upstream-prs.md`.
- Acceptance: no open rows; both sites build from clean (`rm -rf .lake/packages/{verso,subverso,
  VersoBlueprint}` then update + build) on `sbs`.
- Needs: S3.

### B7 — Remove the non-HTML blueprint (Opus)

- Goal: delete IDEIL's reader tab, HTML tokenizer and native work queue; keep the sorry tracker and the
  build/serve status UI.
- Delete: `Ideil/Project/Html.lean`, `Ideil/Project/Blueprint.lean` (keep any manifest reading B9 needs:
  move it to `Ideil/Project/BlueprintManifest.lean` first if B9 uses it), `Ideil/UI/Blueprint.lean`,
  `Ideil/UI/BlueprintSite.lean`, `Ideil/UI/RunBlueprintDoc.lean`, `Ideil/UI/WorkQueue.lean`, the
  work-queue half of `RunSorries.lean` (`blueprintWorkQueue`, `workQueueRefresh`, `PanelTab.workQueue`),
  `DocKind.blueprint`, their commands/menu rows (`Commands.lean`, `IdeilGui/Menu.lean`, `MenuTree`,
  `U3Menus` expected list, `mac-menu-check.sh` item list), tests (`LeanTests/B2Blueprint.lean`, B5 work
  queue checks), pty scenarios `88_blueprint_reader`, `90_work_queue`, GUI scripts
  `blueprint_reader_mouse.txt`, `work_queue_mouse.txt`, fixtures used only by them; docs (NIGHT-REPORT
  rows stay historical; update `docs/QA-GUI.md`, `docs/MAC-APP.md` mentions). `blueprintOpen` now opens
  the web tab (B8).
- Acceptance: common + `bundle-app --test` + `mac-menu-check`; `grep -rn 'BlueprintPage\|Html.parse\|
  workQueue' Ideil IdeilGui LeanTests` empty; line count drop recorded.
- Needs: B8 merged and S3 4 (work queue page) merged into `sbs`.

### B8 — In-app web viewer (Opus; starts with a spike)

- Goal: the blueprint (any URL) in a tab of the main window: a `WKWebView` child view bound to a web tab
  kind; works in splits, hides/shows with tab activation, follows resize; detach to its own window and
  dock back (same view reparented); node → source jumps; "Reveal in Blueprint"; terminal `ideil` opens a
  standalone viewer window.
- Spike first (≤ 1 h, decision file `docs/decisions/WP5-B8-webview-embed.md`): a WKWebView added as a
  subview of the GLFW window's content view above the raylib `NSOpenGLView`/`CAMetalLayer` view: z-order,
  redraw when raylib swaps, mouse/key routing (key equivalents still reach the menu: `c/ideil_gui_menu.m`
  routing must handle a first-responder web view), capture (`mac-window-shot.sh`). Fallback if the child
  view misbehaves: a borderless child `NSWindow` glued to the pane rect (`addChildWindow:ordered:`),
  moved on every frame change.
- Files: new `c/ideil_gui_webview.m` (< 100 lines; split in two files if needed), `lakefile.lean` target,
  `docs/PURITY.md` rows, `IdeilGui/Backend.lean` + `Raylib.lean` + `Stub.lean` ops, `Ideil/UI/Diff.lean`
  (`DocKind.web`), `Ideil/UI/RunWeb.lean` (tab open/activate/close/detach/dock, `jumpHook` filled),
  `Ideil/UI/RunBlueprint.lean`, `Ideil/Project/Serve.lean` (new), `Ideil/UI/View.lean` (one dispatch line:
  the web tab draws an empty pane + a toolbar row; the native view covers the pane rect), `IdeilGui/Loop.lean`
  (send the pane rect every frame it changes), `IdeilGui/Script.lean` (shots composite
  `webViewSnapshot` output into the PNG), `IdeilGui/Main.lean` (`--viewer <url>`), menus.
- Deliverables:
  1. Web tab: toolbar row `◀ ▶ ⟳ | url | Open in Browser | ⧉ Detach` (cells now, pixel chrome after V3);
     the native view shown only for the active tab of each visible group (two in a split), hidden on tab
     switch / when an overlay (quick pick, menu, dialog) covers it (hide while open), resized with the
     pane; `Cmd-W` closes the tab; history per tab.
  2. Detach/Dock: "Move to New Window" reparents the same `WKWebView` into an `NSWindow` (state kept);
     "Dock" (window button + command) moves it back into a tab; closing the window closes the tab.
  3. Blueprint commands: `Blueprint: Open` opens the site in a web tab (served, see 5); `Open in Browser`
     stays; `Blueprint: Reveal in Blueprint` (editor context menu + palette) opens/activates the tab at
     the node whose `data-lean-decls` contains the declaration at the cursor (until S3-6 lands: search the
     manifest `codeData.externalDecls`, anchor `href`).
  4. Jumps: `lean:decl/<Name>` / `lean:source/…` navigations (intercepted, cancelled) and the toolbar
     `Lean` action → `gotoLocation` / `Project.Search.findDecl`, opening the file in the other group when
     split.
  5. Static server in-process: `Ideil/Project/Serve.lean` serves `_out/site/html-multi` on
     `127.0.0.1:<free port>` (Rt.IO sockets if available; else a tiny C shim `c/ideil_serve.c` < 100
     lines with a PURITY row) — no python grandchild; `blueprintServe` uses it when the site exists.
  6. Menu-shortcut routing with the web view focused: Cmd-W/Cmd-Q/Cmd-, and IDEIL's menu keys still work;
     Cmd-C/V/A/F go to the page.
  7. Scripted GUI shots: `webViewSnapshot` (`takeSnapshotWithConfiguration`) composited at the pane rect.
  8. Terminal `ideil`: `Blueprint: Open` launches `ideil-gui --viewer <url> --jump-fifo <path>` (a small
     viewer mode: one window, one web view, no editor) when a window server is available
     (`launchctl managername` = `Aqua`, not over ssh); jump events written to the fifo/pipe and read by the
     TUI as `AppMsg.webEvent`; otherwise `/usr/bin/open <url>` (browser fallback, message says so).
  9. Retire the round-4 web window (`c/ideil_gui_web.m`) once the tab + detached window cover its uses
     (`Open URL in Web View…` opens a tab; docs lookup opens a tab).
- Tests: stub (`webview show 1 http://127.0.0.1:… x y w h` once per change, hide on tab switch, two in a
  split, detach/dock lines, close), unit (anchor → node lookup, jump URL parsing, server: GET index,
  404, path traversal refused), pty `96_blueprint_viewer_tui` (fake toolchain, browser fallback message,
  no viewer without Aqua: `IDEIL_VIEWER=off`), GUI scripts `tests/gui/web_tab_mouse.txt` (menu Blueprint
  Open, toolbar clicks, split, detach, dock; shots show page content via the snapshot) on the fixture site
  copied to `/tmp`.
- Acceptance: common + `bundle-app --test` + `mac-menu-check`; real input on `/tmp/rok5` (or `/tmp/rok4`)
  site: open in tab, split, detach, dock, click a node's Lean link → source, Reveal in Blueprint from a
  `.lean` file, Cmd-W, menu keys with the page focused; terminal `ideil` → viewer window → jump back;
  load time recorded.
- Needs: P0 (uses today's site; S3-6 anchors when available). Hot spots: `View.lean` one dispatch line
  (land before V1).

### B9 — Blueprint freshness (Opus)

- Goal: opening an up-to-date blueprint runs no `vbp`; stale shows the existing site at once and rebuilds
  in the background; per-chapter staleness.
- Files: `Ideil/Project/BlueprintCache.lean` (new), `Ideil/Project/Build.lean`, `Ideil/UI/RunBlueprint.lean`,
  `State.lean` (`BlueprintState.freshness`), `Ideil/UI/EngineBridge.lean` (poll mirror), config/test mains
  (`disabled` ref), `scripts/home-leak-check.sh` (cache dir), harness defaults.
- Deliverables: fingerprint = SHA-256 (or Lean's `hash` 64-bit twice: record the choice) over: the
  blueprint doc sources (`BlueprintInfo.root`/`blueprint/**/*.lean` + generator file), for each Lean module
  they import transitively inside the workspace the Lake trace hash (`.lake/build/lib/lean/**/*.trace`
  content) or the `.olean` hash, `lake-manifest.json`, `lean-toolchain`, the generator packages' revs from
  the manifest; per-chapter sub-hashes (one per top-level doc module); stored as JSON in the cache dir
  keyed on the project's realpath (`IDEIL_BLUEPRINT_CACHE=<dir>|off`; test mains and harness off; never
  under `~/.config/ideil`). Open: fresh → open the site (B8) with **no** `vbp` process; stale → open the
  existing site immediately with a `stale` status (`▤ blueprint · stale: ch. 2, 5`), rebuild in the
  background, reload the tab preserving scroll (JS `scrollY` round trip); missing → build then open.
  Rebuild on save of a blueprint/imported file (debounced 2 s; setting `blueprintAutoRebuild` in the UI
  config, default on). Try `--delay-html-single`/`--resume-html-single` and the Lake no-op path; adopt
  only where it measurably helps (numbers in the status file).
- Tests: unit (fingerprint stable across runs, changes per input kind, chapter map), stub (no `build`
  job emitted when fresh: trace line), pty `97_blueprint_fresh` with the fake toolchain counting `vbp`
  invocations (second open: zero), home-leak clean.
- Acceptance: common; real: second open of Rokicki and Noperthedron sites paints ≤ 1 s with no `vbp`
  child (`pgrep -f 'vbp build'` empty); touching one chapter marks only it stale and reloads in place;
  edit-one-chapter rebuild times recorded for both projects (night report).
- Needs: B8 (tab), S3-5 (reproducible output makes "unchanged" checkable; not a hard blocker).

### V1 — Pixel chrome foundation (Opus; track V is serialized, owns the hot files)

- Goal: drawing primitives in window points with a proportional UI font and icons, behind the Backend API,
  testable in the stub; no visual change yet except the editor font metrics.
- Files: new `c/ideil_gui_ui.c` (UI text via raylib `LoadFontEx` on `/System/Library/Fonts/SFNS.ttf`
  (SF Pro, what VS Code's `-apple-system` resolves to on macOS), sizes 11/12/13 at the DPI scale, a
  measured-width cache; fallback `HelveticaNeue.ttc`), `c/ideil_gui_px.c` (rect/round rect/line queue +
  replay), `c/ideil_gui_icons.c` (Codicons TTF glyph draw), each < 100 lines + PURITY rows;
  `IdeilGui/Backend.lean`, `Raylib.lean`, `Stub.lean`, `Ideil/Term/Screen.lean` (`ChromeOp`),
  `Ideil/UI/Layout.lean` (`PxLayout`), `mac/` bundle resources, `docs/THIRD-PARTY.md`.
- Codicons: from `microsoft/vscode-codicons` (npm `@vscode/codicons`, latest release `0.0.46-24`,
  2026-07-23): vendor `dist/codicon.ttf` (+ `codicon.css` only for the name → codepoint table, generated
  into a Lean table `Ideil/UI/Codicon.lean` by a script `scripts/gen-codicons.py`) under
  `vendor/codicons/`. **License: the icons/font are CC-BY-4.0, code MIT** (repo `LICENSE` /
  `LICENSE-CODE`; GitHub reports CC-BY-4.0): add the attribution ("Codicons © Microsoft Corporation, CC
  BY 4.0, https://github.com/microsoft/vscode-codicons") to `docs/THIRD-PARTY.md` and the app's About/
  credits file in the bundle.
- Editor font: Menlo 12 pt, line height 18 pt (VS Code macOS defaults `editor.fontFamily` Menlo,
  `fontSize` 12, `lineHeight` 18): load `/System/Library/Fonts/Menlo.ttc` face 0 (check raylib/stb loads a
  `.ttc`; else `SFNSMono.ttf` and a decision file), cell height = 18 pt × DPI, cell width from the
  advance; zoom (Cmd-=/−/0) keeps working in steps of 1 pt with line height `round(size × 1.5)`.
- `Layout`: `PxLayout` computes every region in points from the window size and the metrics table below;
  the cell grid (`Layout` rects) is derived for the regions that stay cell-based (editor text, gutter,
  infoview, terminal, panel bodies); chrome regions (activity bar, tab strip, breadcrumbs, section
  headers, status bar) are pixel-only. The TUI keeps cell layout (`PxLayout` absent).
- Tests: stub logs for each primitive; unit: `PxLayout` invariants at 1280×800 and 1920×1200 and HiDPI
  200 % (regions tile the window, no overlap, cell grid inside its region); `U9Bounds` updated.
- Acceptance: common + `bundle-app --test`; gui-regress unchanged except the font metrics probes
  (updated with justification); purity PASS.
- Needs: B8's `View.lean` line merged (or B8 not started). Blocks: V2, V3.

### V2 — Theme: Dark 2026 default (Opus)

- Goal: the GUI default theme is VS Code's **Dark 2026** across all 74 slots (+ new slots for the chrome V3
  draws), Dark Modern and the existing presets kept; no hard-coded colours left in C or `Raylib.lean`; the
  TUI gets the palette (truecolor; the 16/256-colour fallbacks keep working) and the tab behaviours in cells.
- Files: `Ideil/UI/ThemeSpec.lean` (presets `dark2026`, `darkModern`; `presets` order: Dark 2026 first),
  `ThemeSlot.lean` (new slots appended at the end of their group: `activityBarBg`, `activityBarFg`,
  `activityBarInactiveFg`, `activityBarActiveBorder`, `tabBorder`, `tabHoverBg`, `tabInactiveFg`,
  `breadcrumbBg`, `sectionHeader`, `statusBarBorder`, `statusItemHoverBg`, `scrollbarSlider`,
  `focusBorder`, `widgetBorder`, `inputBg`, `inputBorder`, `badge`, `buttonBg` …; keep `key` names
  stable, document them in `docs/THEMES.md`), `Theme.lean`, `c/ideil_gui.c:9,63`, `c/ideil_gui_win.c:19`,
  `IdeilGui/Raylib.lean:96-104` (take colours from the theme: the clear colour = `editor` bg, cursor =
  `editorCursor.foreground`, xterm palette = VS Code `terminal.ansi*`), `scripts/gui-regress.sh` probes,
  theme editor sample, `LeanTests` theme checks.
- Alpha: VS Code colours with alpha (`#RRGGBBAA`) are pre-blended by `ThemeSpec` onto the background they
  sit on (the slot's documented base: editor bg for editor overlays, sidebar bg for list rows) unless the
  GUI primitive takes alpha (V1 rects do: keep alpha there).
- Target values (source: `extensions/theme-defaults/themes/2026-dark.json` in VS Code 1.145.2 on this
  Mac = `main` as of 2026-11-09; keys missing there fall back to `dark_modern.json`, then
  `dark_plus.json`/`dark_vs.json`, then VS Code's colour-registry defaults, marked *reg*: these were not fetched by P0 and are
  **unverified**; V2 confirms them against a VS Code screenshot or `src/vs/platform/theme/common/colors/*.ts`). The Dark Modern
  column is the `darkModern` preset.

  | ThemeSlot (fg/bg) | VS Code key | Dark 2026 | Dark Modern |
  |---|---|---|---|
  | editor | editor.foreground / editor.background | `#BBBEBF` / `#121314` | `#CCCCCC` / `#1F1F1F` |
  | gutter | editorLineNumber.foreground / editorGutter.background | `#858889` / `#121314` | `#6E7681` / `#1F1F1F` |
  | gutterCurrent | editorLineNumber.activeForeground | `#BBBEBF` | `#CCCCCC` |
  | currentLineBg | editor.lineHighlightBackground | `#242526` | none (*reg* border only) |
  | currentLineBorder | editor.lineHighlightBorder | `#282828` (*reg*) | `#282828` (*reg*) |
  | selection | editor.selectionBackground | `#276782DD` | `#264F78` (*reg*) |
  | bracketMatchBg | editorBracketMatch.background (border) | `#3994BC55` (`#2A2B2C`) | `#0064001A` (*reg*) |
  | findMatchBg | editor.findMatchHighlightBackground | `#27678280` | `#EA5C0055` (*reg*) |
  | findCurrentBg | editor.findMatchBackground | `#27678290` | `#9E6A03` |
  | indentGuide | editorIndentGuide.background1 / activeBackground1 | `#8384854D` / `#838485` | `#404040` / `#707070` |
  | trailingWsBg | (IDEIL-only) errorForeground @ 25 % | `#F4877240` | `#F8514940` |
  | abbrevFg | (IDEIL-only) textLink.foreground | `#48A0C7` | `#4DAAFC` |
  | tokKeyword | `keyword.other.lean4` → `keyword` | `#FF7B72` | `#569CD6` |
  | tokHashCommand | `keyword.other.lean4` (`#check`…) | `#FF7B72` | `#569CD6` |
  | tokComment / tokDocComment | `comment` | `#8B949E` | `#6A9955` |
  | tokString / tokInterp / tokChar | `string` | `#A5D6FF` | `#CE9178` |
  | tokNumber | `constant.numeric` → `constant` | `#79C0FF` | `#B5CEA8` |
  | tokAttribute | `storage.modifier.lean4` → `storage` | `#FF7B72` | `#569CD6` |
  | tokSorry | `invalid.illegal.lean4` (sorry/admit) | `#FFA198` italic | `#F44747` |
  | tokSymbol / tokIdent / tokText | no scope → editor.foreground | `#BBBEBF` | `#CCCCCC`/`#D4D4D4` |
  | (decl names) | `entity.name.function.lean4` | `#D2A8FF` | `#DCDCAA` |
  | (Type/Prop/Sort) | `storage.type.lean4` → `storage` | `#FF7B72` | `#569CD6` |
  | (true/false) | `constant.language` → `constant` | `#79C0FF` | `#569CD6` |
  | semFunction | semantic `function` → entity.name.function | `#D2A8FF` | `#DCDCAA` |
  | semVariable | semantic `variable` → variable.other.readwrite (`variable.other`) | `#C9D1D9` | `#9CDCFE` |
  | semProperty | semantic `property` → variable.other.property | `#C9D1D9` | `#9CDCFE` |
  | tabBar | editorGroupHeader.tabsBackground / tabsBorder | `#191A1B` / `#2A2B2C` | `#181818` / `#2B2B2B` |
  | tabActive / tabActiveBg | tab.activeForeground / activeBackground | `#BFBFBF` / `#121314` | `#FFFFFF` / `#1F1F1F` |
  | tabInactiveBg (+fg) | tab.inactiveBackground / inactiveForeground | `#191A1B` / `#8C8C8C` | `#181818` / `#9D9D9D` |
  | tabUnderline | tab.activeBorderTop (top edge, 1 px) | `#3994BC` | `#0078D4` |
  | (tab border, hover) | tab.border / tab.hoverBackground | `#2A2B2C` / `#121314` | `#2B2B2B` / `#1F1F1F` |
  | border / borderLine | panel.border, sideBar.border, widget.border | `#2A2B2C` | `#2B2B2B` |
  | borderActive / accent | focusBorder (`accent` solid) | `#3994BCB3` / `#3994BC` | `#0078D4` |
  | header | sideBarSectionHeader fg/bg (+border) | `#BFBFBF` / `#191A1B` (`#2A2B2C`) | `#CCCCCC` / `#181818` |
  | dim | descriptionForeground | `#8C8C8C` | `#9D9D9D` |
  | status | statusBar fg/bg (+border) | `#8C8C8C` / `#191A1B` (`#2A2B2C`) | `#CCCCCC` / `#181818` |
  | (status hover / prominent) | statusBarItem.hoverBackground / prominentBackground | `#323233` / `#3994BC` | `#F1F1F133` / `#6E768166` |
  | confirm | button fg/bg | `#FFFFFF` / `#297AA0` | `#FFFFFF` / `#0078D4` |
  | popup | quickInput fg/bg, editorWidget.background | `#BFBFBF` / `#202122` | `#CCCCCC` / `#222222` |
  | popupSel | quickInputList.focusForeground / focusBackground | `#FFFFFF` / `#297AA0` | `#FFFFFF` / `#04395E` (*reg*) |
  | promptBorder / helpBorder | widget.border | `#2A2B2C` | `#313131` |
  | commandBar | commandCenter fg/bg/border | `#BFBFBF` / `#191A1B` / `#2E3031` | `#CCCCCC` / `#181818` (titleBar) |
  | breadcrumbFg | breadcrumb.foreground / background | `#8C8C8C` / `#121314` | `#CCCCCCCC` (*reg*) / `#1F1F1F` |
  | success | gitDecoration.addedResourceForeground | `#73C991` | `#81B88B` (*reg*) |
  | sidebar | sideBar fg/bg | `#BFBFBF` / `#191A1B` | `#CCCCCC` / `#181818` |
  | (activity bar) | activityBar bg/fg/inactiveFg/activeBorder/border | `#191A1B` / `#BFBFBF` / `#8C8C8C` / `#BFBFBF` / `#2A2B2C` | `#181818` / `#D7D7D7` / `#868686` / `#0078D4` / `#2B2B2B` |
  | (activity bar active bg) | activityBar.activeBackground | `#313233` | none |
  | (badge) | activityBarBadge / badge bg/fg | `#307E9F` / `#FFFFFF` | `#0078D4` / `#FFFFFF` |
  | (list) | list.activeSelectionBackground / hoverBackground / inactiveSelectionBackground | `#FFFFFF22` / `#FFFFFF14` / `#2C2D2E` | `#04395E` / `#2A2D2E` / `#37373D` (*reg*) |
  | (scrollbar) | scrollbarSlider.background / hover / active | `#A8A9AA85` / `#A8A9AA90` / `#A8A9AA9C` | `#79797966` / `#646464B3` / `#BFBFBF66` (*reg*) |
  | (input) | input bg/border/fg/placeholder | `#191A1B` / `#333536` / `#BFBFBF` / `#555555` | `#313131` / `#3C3C3C` / `#CCCCCC` / `#989898` |
  | (menu) | menu bg/fg/selectionBackground/border | `#202122` / `#BFBFBF` / `#3994BC26` / `#2A2B2C` | `#1F1F1F` / `#CCCCCC` / `#0078D4` / `#454545` |
  | (notifications) | notifications bg/fg/border | `#202122` / `#BFBFBF` / `#2A2B2C` | `#1F1F1F` / `#CCCCCC` / `#2B2B2B` |
  | infoGoal | (Lean infoview = editor colours) editor.foreground | `#BBBEBF` | `#CCCCCC` |
  | infoHyp | hypothesis names: semantic variable | `#C9D1D9` (verify vs. infoview shot) | `#9CDCFE` |
  | infoTurnstile | `⊢` keyword colour | `#FF7B72` | `#569CD6` |
  | infoCase | descriptionForeground | `#8C8C8C` | `#9D9D9D` |
  | infoStale | disabledForeground | `#555555` | `#CCCCCC80` (*reg*) |
  | panelHeader | panelTitle.activeForeground / inactiveForeground, panel.background | `#BFBFBF` / `#8C8C8C`, `#191A1B` | `#CCCCCC` / `#9D9D9D`, `#181818` |
  | panelSel | list.activeSelectionBackground | `#FFFFFF22` | `#04395E` (*reg*) |
  | panelEdge | panelTitle.activeBorder | `#3994BC` | `#0078D4` |
  | panelError / msgError / lensError | errorForeground | `#F48771` | `#F85149` |
  | findEdge | editorWidget.border | `#2A2B2C` | `#454545` (*reg*) |
  | progress | progressBar.background | `#878889` | `#0078D4` |
  | diagError / diagWarning / diagInfo | editorError/Warning/Info.foreground | `#F14C4C` / `#CCA700` / `#3794FF` (*reg*) | same (*reg*) |
  | msgWarning / lensWarning | list.warningForeground | `#E5BA7D` | `#CCA700` |
  | msgInfo / lensInfo | notificationsInfoIcon.foreground | `#3A94BC` | `#3794FF` (*reg*) |
  | gitAdded / gitModified / gitDeleted (gutter) | editorGutter.added/modified/deletedBackground | `#72C892` / `#0078D4` (from DM) / `#F28772` | `#2EA043` / `#0078D4` / `#F85149` |
  | diffAddedBg / diffRemovedBg | diffEditor.insertedLineBackground / removedLineBackground | `#347D3926` / `#C93C3726` | `#9BB95533` / `#FF000033` (*reg*) |
  | (terminal) | terminal.background / foreground | `#191A1B` / (fg *reg* `#CCCCCC`) | `#181818`(panel) / `#CCCCCC` |

  Before trusting a *reg* value, check it in a screenshot of the real VS Code (V4 does this
  systematically); the token rows were mapped from the Lean 4 extension's grammar
  (`~/.vscode/extensions/leanprover.lean4-0.0.240/syntaxes/lean4.json` scopes) and Lean's semantic token
  types (`keyword function property variable parameter type leanSorryLike`); semantic highlighting is on in
  Dark 2026 (`semanticHighlighting: true`).
- Tests: unit (every slot has a value in both new presets; `ThemeSpec.toText`/`ofText` round trip; alpha
  blend function table), stub (clear colour from the theme), gui-regress probes re-baselined with the new
  colours (justify each change in the status file).
- Acceptance: common + `bundle-app --test`; `grep -n '(Color){\|0x1E1E1E\|30, 30, 30' c/ IdeilGui/` only in
  theme-fed code; screenshots of the editor with a Lean file next to the same file in VS Code (Dark 2026)
  in the status file.
- Needs: V1. Parallel only with non-V packages (B7, S-track).

### V3 — Chrome rebuild (Opus)

- Goal: VS Code's chrome drawn with the V1 primitives and V2 colours.
- Metrics (VS Code source, `main` 2026-11-09; on this Mac's VS Code 1.145.2 confirm in V4 from
  screenshots, ±1 pt): activity bar width **48** (`ActivitybarPart.ACTIVITYBAR_WIDTH`), action height 48,
  icon 24 px, active indicator 2 px left bar; tab height **35** (`EDITOR_TAB_HEIGHT.normal`; a "modern UI"
  experiment with 32 px rows exists in `main`: ignore unless the reference shows it); status bar **22**
  (`StatusbarPart.HEIGHT`); breadcrumbs **22** (`BreadcrumbsControl.HEIGHT`); sidebar/list row **22**;
  sidebar title and panel header **35**; section header 22; UI font 13 pt (status bar 12, tab labels 13,
  section headers 11 bold uppercase), editor Menlo 12/18; the following are
  P0's best knowledge, **to be measured in V4**: tab padding ≈ 10 left, close button 16×16 at the right,
  default `workbench.editor.tabSizing` `fit` (label width; `fixed` min/max are settings), editor vertical
  scrollbar 14 px (`editor.scrollbar.verticalScrollbarSize`), sash ≈ 4 px hit area / 1 px drawn, quick
  pick ≈ 600 wide with 22 rows, context menu rows ≈ 24 (macOS native menus stay where IDEIL uses them).
- Deliverables: activity bar (Explorer, Search, Source Control, Blueprint, Settings gear at the bottom;
  click toggles the sidebar view; badges for git changes/problems); sidebar with view title + section
  headers (`▸ OUTLINE` etc. as collapsible 22 pt headers with Codicon chevrons); tab strip (35 pt, file
  icons by language (Codicons `file`, `file-code`, `markdown`, `json`, `gear`…), hover background,
  dirty dot ↔ × on hover, always visible (even with one tab), min/max widths, overflow with scroll +
  `…` menu, drag indicators kept from C4, split groups each with their strip); breadcrumbs row (Codicon
  separators, symbol icons); panel header (35, tabs uppercase 11 pt with active underline, actions at
  right); status bar (22, items with icons, hover background, left/right groups, prominent item for
  errors); overlay scrollbars; quick pick/palette (centred, rounded 6, shadow, input box, highlighted
  matches); context menus in-window (rounded, separators, key hints right); notifications (toasts
  bottom-right); split sashes; focus borders (1 pt `focusBorder` on the focused list/input).
- TUI: tab strip behaviours (always visible, dirty dot ↔ ×, overflow) in cells; colours from V2.
- Tests: stub (chrome ops per region, hover changes), unit (tab overflow/geometry/hit testing in points:
  `tabAt` replaced by a point version, cell version kept for the TUI), GUI scripts updated (every
  `*_mouse.txt` with cell coordinates in the chrome: recompute via the U9-style pinned unit), mouse-only
  script `tests/gui/chrome_v3_mouse.txt`.
- Acceptance: common + `bundle-app --test` + `mac-menu-check`; shots of the main states in the status
  file.
- Needs: V2.

### V4 — Visual polish review (Opus reviewer + fix loop)

- Goal: IDEIL's GUI matches VS Code (Dark 2026, Lean 4 extension) in the same states.
- Method: reference screenshots from the real VS Code on this Mac (`/Applications/Visual Studio Code.app`,
  1.145.2, launched with a throwaway `--user-data-dir /tmp/v4/vscode-user --extensions-dir` copy holding
  only the Lean 4 extension; never Eric's profile), same window size (1440×900 pt), same folder (the
  Rokicki copy), same files and states: empty window, one tab, five tabs with one dirty, split, outline
  open, problems panel, terminal, quick open, command palette, context menu, hover, find widget, settings
  tab avoided. Captures with `scripts/mac-window-shot.sh`. Side-by-side review per region; findings in
  `docs/qa/round6/VISUAL.md` (row: region, VS Code shot, IDEIL shot, difference with measured px/colour,
  severity, fixed-in). Tabs first. Fix loop (the same agent or a fix agent) until no open rows.
- Acceptance: no open rows; gui-regress goldens updated (T1).
- Needs: V3.

### T1 — Coverage (Opus; two halves)

- Goal: a feature matrix and a script that keeps it complete; fill the gaps.
- Deliverables: `docs/FEATURES.md`: one row per palette command (`Command.all`), menu item
  (`IdeilGui/Menu.lean`, `MenuTree`), key binding (`KeyMap.lean`), mouse target (the round-4
  `docs/plan4/mouse-inventory.md` list), setting (UI config keys, env overrides) × columns `unit | stub |
  pty | gui script | real QA` with the test names; `scripts/features-check.sh` (or a `LeanTests` check)
  that fails when a `Command` has no row or a row names a test that does not exist. Gap tests: session +
  split restore, project-wide rename, image viewers, web-view content (snapshot), theme-conf edge cases,
  tab-strip interactions, external-engine features (O1), blueprint viewer flows (B8), freshness states
  (B9). Second half (after V3): golden-image comparison in `gui-regress.sh` (tolerance: per-channel ±8,
  ≤ 0.5 % pixels differing, chrome regions only; goldens in `tests/gui/golden/`, updated only by an
  explicit `--update-goldens`).
- Acceptance: the check passes; every gap row has a test or a recorded reason.
- Needs: first half after B9; second half after V3 (with V4).

### QA-1, QA-2, QA-3 and fix packages F-1..F-3 (Opus, solo)

- QA-1 after O1, B7, B8: outline on external/embedded/supervised/read-only, viewer tab flows (split,
  detach, dock, jumps, Reveal), terminal viewer, removal leftovers (menus, palette), infoview checklist
  (PLAN-3). `docs/qa/round6/PASS-1.md`, bugs `QA8-1xx`.
- QA-2 after B9, S4: freshness on Rokicki and Noperthedron (timings), both sites light/dark in the
  viewer, work-queue page, rebuild-on-save, cache isolation (`IDEIL_BLUEPRINT_CACHE`), home-leak.
  `PASS-2.md`, `QA8-2xx`.
- QA-3 after V3, V4: real input (grants are in place: `scripts/mac-drive.sh`) on `/Applications/IDEIL.app`
  vs VS Code, every chrome control by mouse, HiDPI/non-HiDPI, zoom, TUI parity. `PASS-3.md`, `QA8-3xx`.
- QA rules: QA agents never change code; `open -n` with `--env IDEIL_CONFIG=/tmp/qa/config --env
  IDEIL_RECENT=off --env IDEIL_THEME=off --env IDEIL_SESSION=off --env IDEIL_SCRATCH_HISTORY=off` (+
  `IDEIL_BLUEPRINT_CACHE=/tmp/qa/bpcache`), `IDEIL_PID` pinned, captures read with the Read tool.
  Fix agents fix only filed rows; each fix has a test.

### R — Final regression and report (Opus)

All of "Verification" below, `docs/NIGHT-REPORT-5.md` (verdict, features, key map + menus deltas,
packages, measurements incl. freshness and viewer load times, fork branches and upstream-PR readiness,
decisions, bugs, next steps), `bash scripts/bundle-app.sh --dmg --install`, HANDOFF update, memory.

## Order (two slots)

| Step | Slot A | Slot B | Notes |
|---|---|---|---|
| 1 | P0 (done) → R0 | — | R0 in `/tmp/rok5` |
| 2 | O1 | S1 | |
| 3 | B8 (spike first) | S2 | B8 uses today's site |
| 4 | V1 | S3 (6, 5, then 1–4) | V track owns View/Layout/Theme/C from here |
| 5 | V2 | B7 | B7 needs B8 + S3-4 merged into `sbs`; B7 edits no V-owned file except deleting blueprint draw code (coordinate: merge B7 before V2 touches the same lines) |
| 6 | V3 | S4 | |
| 7 | B9 | T1 (matrix + non-visual gaps) | |
| 8 | V4 | T1 (goldens, visual gaps) | |
| 9 | QA-1/F-1 (after step 5), QA-2/F-2 (after step 7), QA-3/F-3 (after step 8) | solo | QA-1 can run between steps when O1, B7, B8 are merged |
| 10 | R | — | |

When a slot would wait, the overseer pulls the next package whose needs are met.

## Risks

- WKWebView over the raylib GL view (z-order, redraw, capture): B8 spike + decision file; fallback a
  borderless child window glued to the pane.
- Declaration-source highlighting cost on Mathlib-sized projects (S1): measure on Rokicki/Noperthedron;
  cache per module through the `:highlighted` facet.
- Pixel chrome touches every draw path: V1 lands behind the stub-testable Backend API before any visual
  change; V never runs in parallel with other `View.lean` work.
- The 100-line C-file rule: V1/B8 need several new C/ObjC files; keep each focused (PURITY rows).
- Upstream drift and acceptance: verso asks contributors to talk first; S2 kept small and S3 independent
  of it; PR order subverso → verso → verso-blueprint; branches only, no PRs this round.
- SF Pro (`SFNS.ttf`) is a variable font; stb_truetype uses its default instance (regular). Bold UI text
  may need `SFNS.ttf` named instances unavailable to stb: fallback `HelveticaNeue.ttc` bold; decision
  file if so. Menlo is a `.ttc`.
- Theme target ambiguity (Dark 2026 vs Dark Modern): resolved here as Dark 2026 default; overseer to
  confirm with Eric.

## Verification (end of round)

- Every merge: `scripts/qa.sh`, `tests/engine/run.sh`, `scripts/home-leak-check.sh`, `scripts/gui-smoke.sh`,
  `scripts/gui-regress.sh`, `scripts/bundle-app.sh --test`, `scripts/mac-menu-check.sh`,
  `scripts/mac-smoke.sh`, `scripts/mathlib-check.sh --reuse-preflight`.
- Forks: each repo's own suite + `lake build`; both acceptance sites build from `sbs`; light/dark
  screenshots of the same chapters reviewed against `SBS.png`.
- Outline: a 4.34-pinned project → outline fills under the external engine; the syntactic outline
  appears before the engine answers.
- Viewer: Rokicki blueprint in a tab, split, detach, dock; node → source; "Reveal in Blueprint" from a
  `.lean` file; from the TUI the standalone window opens and jumps back.
- Freshness: second open runs no `vbp` (trace) and paints ≤ 1 s; touching one chapter marks only it
  stale and reloads in place.
- Look: V4 has no open rows; coverage check passes; final real-input QA on `/Applications/IDEIL.app`.
