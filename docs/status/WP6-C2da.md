# WP6-C2da status: style pass over the UI core's state, reducer, views and shell

Branch `wt-c2da` (worktree `/Users/eric/Github/IDEIL-wt-c2da`), cut from main `2502f77`; main `913101e`
(C2a) merged before the last two commits (it touched none of these files). Opus, with one Sonnet
subagent for the mechanical rewrap of long code lines outside `State/` (every rewrapped line checked
by the token tool and the build; two of its breaks were inside string literals and were reverted,
below). Rulebook: `docs/STYLE.md`. Formatting, headers, comments and docstrings only: no code token,
name, visibility, order or string literal changed.

## Files

48 files of `Ideil/UI/`: `State.lean`, `State/*` (13), `EngineBridge.lean`, `EngineBridge/*` (8),
`View.lean`, `View/*` (5), `App.lean`, `App/*` (6), `Reduce.lean`, `Update.lean`, `Layout.lean`,
`Layout/*` (3), `KeyMap.lean`, `Commands.lean`, `Infoview.lean`, `Event.lean`, `AppMsg.lean`,
`Launch.lean`. `RunEdit.lean` belongs to C2c (`style-check.py`'s table). 44 files are clean for every
text rule and the doc check and are appended to `scripts/style-enforced.txt` as explicit paths;
`style-check --enforce` (230 files) and `ideil-doc-check --enforce` (227 modules) PASS.

## Gate counts, before → after (these 48 files)

| Rule | Before | After |
|---|---:|---:|
| header | 11 | 0 |
| module-doc | 0 | 0 |
| line-length | 380 | 10 |
| ticket | 1,595 | 0 |
| blank-lines | 6 | 0 |
| doc (undocumented public, `ideil-doc-check`) | 515 | 0 |
| total | 2,507 | 10 |

## What was done

* `--fix-safe` (eleven headers, six blank-line runs).
* Every module docstring checked against the code and given "Implementation notes" where a reader
  needs the design: the state record's layout and who writes it, the doc-level rule of
  `EngineUpdate`, the bridge's op epochs and single-flight flags, the order of `poll`'s steps and
  why, the pixel/cell layout units, the decoration layers, the guards' reasons. Decision-file paths
  moved from docstrings and comments into the module docstrings' "References".
* Docstrings on every public declaration, field and constructor: the `State` record's 115 fields
  (units, who updates them), `Cmd`/`AppJob` (what the shell does, the answer, synchronous or a
  task), `AppMsg`, `NavKind`/`NavAnswer`, the bridge's `Shared`/`Local` refs, the layout records
  (`Layout`, `LayoutPrefs`, `PxGeom`, `PxLayout`: cells, points, hundredths of a point), `Region`,
  `Scope`, `Binding`, the infoview's goal mirrors. Constructors written on one line (`| a | b | c`)
  were put one per line so each could carry its docstring (whitespace only). `Command`'s 150
  constructors carry their palette title (`Command.title`) and each group keeps its explanation as a
  comment above it.
* Ticket ids, package names, round numbers and the 166 hot-spot markers removed; tag-only comments
  deleted; a ticket plus a reminder rewritten from the code into what the line does or why; markers
  with a description became `/-! ### -/` headings (or `--` headings inside a structure).
* Long lines rewrapped (370 of 380). Trailing comments that pushed a line past 100 columns moved above
  it.

## Lines left over 100 columns (string literals)

* `EngineBridge/Build.lean`: the "blueprint is up to date" message (line 87) and the two
  `BlueprintCache.trace s!"…"` lines (102, 121; the breaks there would fall inside a hole's string).
* `EngineBridge/Config.lean`: `evalWarnMessage`, `importGuardMessage`, `foreignToolchainMessage?`.
* `Reduce.lean`: the quit confirmation, the "project config changed" and the "changed on disk"
  `s!"…"` messages.
* `State/Layout.lean`: `resize`'s "Split needs at least …" `s!"…"` message.

These four files are not on the enforced list; their docstrings are complete. A string gap would fix
each without changing the value (a later package's call).

## Proof that nothing changed

* **Tokens.** C2e's reducer (`leantok.py`) does not parse `s!` interpolation: whitespace inside a string
  that sits in a `{…}` hole looked like code to it, so a line break inside such a string passed. A
  stricter reducer (`leantok2.py`: comments removed, whitespace collapsed in code and holes, every
  string's contents verbatim, holes parsed recursively, string gaps resolved) caught two such breaks
  in the helper's rewrap of `EngineBridge/Build.lean` (inside `" "` and `", recorded"` of two trace
  messages); both were reverted. With it, all 48 files are token-identical to `2502f77` after every
  batch and at the end. Run over the earlier packages' files as well (C2b's and C2e's against
  `3aa0503`, C2a's 54 against `2502f77`): identical, so their results stand.
* **Test names** (`IDEIL_TEST_NAMES=1`, stdout, sorted, digits normalised, passed and failed names
  together): baseline on `2502f77` before the first edit, again at the end. `ideil-test` 1,076,
  `ideil-gui-test` 2,980, `ideil-engine-test` 349, name lists identical. The baseline run (load
  average about 50) failed five timing checks (`vt feeds 2 MB …`, `vt 1 MB < 500 ms`,
  `50k first frame < 150 ms`, `O1 scanner: 50k lines < 150 ms`, `R6M2 timing: a keystroke frame …`);
  the final run passed every check.
* `R6B5aHit` digests: part of `ideil-gui-test` (passing); `tests/b5/` untouched.
* `lake build --wfail` PASS (and the GUI, test and tool executables); `scripts/layer-check.sh` PASS
  (276 modules, 0 exceptions); `bash scripts/docs-build.sh` PASS, no warnings (57 pages).

## Docstrings corrected because they were wrong

* `AppJob`: "Nothing produces them yet": 48 of its 51 constructors are produced and handled (the three
  that are not are now documented as such).
* `Hooks.onBuild`, `EngineBridge.onBuild` and the `EngineBridge` module docstring: the build key is
  F7, not Ctrl-B (Ctrl-B toggles the sidebar).
* `AppMsg` module docstring: `Event` is defined in `Ideil.UI.Event` (namespace `Ideil.Term`), not in
  `Ideil.Term.Input`. `AppMsg.ptyOutput`: one tick's read is at most 4 MB (`drainTerminal`), not
  256 KB. `AppMsg.webEvent`: described a separate web window (`Backend.webPoll`, id 0) that no longer
  exists; now web tabs (`Backend.webViewPoll`) and the shell's viewer events.
* `KeyMap` module docstring: F5 works from any pane; the sidebar-only binding is F2's file rename.
* `Commands`: the web view commands and Blueprint: Open in Web View open web tabs, not "the GUI's web
  window".
* `View.drawContextMenu` said it draws "the completion popup's style"; it draws the context menu (in
  that style). `View.clipDecos` said it adds the outline; the caller does.
* `AppJob.setFontSize`: the size is in points, not pixels.
* `State` docs on `EngineUpdate`'s doc-level fields: they apply when `path` is the active tab's (not
  "any open tab's"); `Mode.help`, `Popup`, `Overlay.popup` documented from their handlers.

## Low-confidence docstrings (worth a second read)

* `EngineUpdate.kernelLabel` / `checkLabel` and `State.kernelLabel` / `checkLabel` (read off the
  bridge's label strings).
* `Local.toolchainTag`, `Local.projectWarning`, `Shared.build` ("or blueprint build, which uses the
  same slot").
* `PxTile.name`, `PxLayout.edX` / `textTop`, `LayoutPrefs.splitPt` ("0: … or an even split").
* `Binding.mods` ("all three compared, except for a control character's `ctrl`", from the module
  docstring's matching rule).

## Noticed for a fix package (not touched)

* Dead constructors: `AppJob.writeRecovery`, `removeRecovery`, `rename` are never produced and fall
  to `runJob`'s `_ => pure ()`.
* Vestigial state: `State.sidebar` (`SidebarState`): `scroll` is written only by `scrollPaneBy .sidebar`
  with a maximum of 0, `sel` is never read.
* `Overlay.popup`: no production code opens one (only `LeanTests/Unit.lean`); the reducer, mouse and
  view handle it.
* `State.tabBarItems`: after `if let some g := s.pxGeom then … return …`, the next
  `match s.pxGeom with | some g => …` arm is unreachable.
* `RunCore.handle`'s `.nextDiag => nextBuildError` arm is unreachable: `RunPanel`'s handler comes earlier
  in `Command.handlers` and takes `nextDiag` (not this package's file).
* The ten string-literal lines above want string gaps.

## Acceptance

`bash scripts/accept.sh` on `78a3cd7` (main `913101e` merged; main unchanged since): **ACCEPT PASS (13
checks)**, wall 542 s, GUI lock held 112 s, 0 new crash dumps.

| Check | Result | Seconds | Summary |
|---|---|---:|---|
| build | PASS | 23 | every target |
| qa | PASS | 170 | QA PASS (full): unit, gui-test, purity, brand, style, doc-check, layer, … all ok |
| pty | PASS | 352 | 225 tests OK |
| engine | PASS | 336 | 301 passed, 0 failed |
| docs-bundle | PASS | 17 | docs-build PASS (57 pages) |
| gui-smoke | PASS | 243 | PASS |
| gui-regress | PASS | 150 | golden PASS |
| mac-free | PASS | 78 | MAC SMOKE PASS |
| bundle-test | PASS | 35 | document, argv, worker PASS |
| menu-check | PASS | 14 | PASS |
| mac-locked | PASS | 35 | MAC SMOKE PASS |
| idle-cpu | PASS | 25 | 20 ms CPU in 10 s idle (0 %) |
| crashdump | PASS | 5 | 0 new dumps |
