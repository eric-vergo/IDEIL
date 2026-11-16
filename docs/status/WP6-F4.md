# WP6-F4 status: the style pass's findings, the last style-gate violations, the Verso crash, load flakes

Branch `wt-f4` (worktree `/Users/eric/Github/IDEIL-wt-f4`), cut from main `575b419`; main merged at
`20ad817` (`cce5935`, D3b) and `1421487` (`db190d8`, QA-3). Opus; one Sonnet subagent for the
mechanical string gaps of row B (its output checked with the tokenizer). Rows `QA9-401` … `QA9-412`
in `docs/qa/BUGS.md`. Fork: verso `fix/docstring-raw-html` `3690f7ff`, merged into `sbs` `3ed2a180`
(was `af43fa3d`), both pushed to `origin` only.

## Outcome

| Row | Outcome |
|---|---|
| A. Dead code | **deleted**: the unreachable blueprint path and its pending opens (QA9-401), unreachable arms and constant hooks (QA9-402), unproduced jobs and `runJob`'s catch-all (QA9-403), unread state and test-only code (QA9-404). **Kept with evidence**: `UIConfig.chrome` (live; docstring corrected), the 41 undrawn theme slots (file format; THEMES.md now lists them, QA9-405). **Renamed**: eight names with package ids and the `(V2)` marker (QA9-406) |
| B. Style gate | **0 violations, 705 of 705 Lean files enforced** (QA9-407); `linter.missingDocs` **on** for `Ideil` and `IdeilGui`, and the doc-check bug it exposed fixed (QA9-408) |
| C. Docstrings | 30 corrected, 5 confirmed (QA9-409) |
| D. Verso | crash fixed in the fork, manual and both test projects on the new pin, docs build without its network exemption (QA9-410) |
| E. Load flakes | fixed; second three-copy run clean with no retry (QA9-411); `nohup` line in QA-GUI.md (QA9-412) |

### The blueprint handlers (QA9-401)

**Owner: `RunWebJump`.** It comes first in `Command.handlers` and answers Build and Serve, Stop Server,
Open in Web View and Open in Browser with the in-process server. `RunBlueprint`'s arms for them were
unreachable, so `openServed` never ran, `BlueprintState.pendingOpen` was never set, and the tick's
`pendingReady` / `firePending` were dead. No user-visible behaviour was lost: "open the blueprint once
the build finishes" is `RunWebJump.askSite` (the request waits in `SiteState.pending?`), `siteKick`
(serves when the build ends) and `siteServedMsg` (opens it). In the GUI that is a web tab; in the
terminal the viewer, else the browser; Open in Browser goes to the browser. The B1 checks
(`cmd .blueprintOpenWeb` / `.blueprintOpenBrowser`) and `test_b1` cover it. `RunBlueprint` keeps
Blueprint: Build and Build: Cancel.

Left: the engine bridge's `vbp build --serve` slot (`BlueprintOp.serve`, `Shared.serve`,
`BuildKind.blueprintServe`, the `Preview URL` parse) is now unreachable from the reducer, since
nothing sends `.blueprint .serve`. It is shell and Project code with its own tests, so I recorded
it rather than removed it.

### Removed checks (they exercised only removed code)

`popup below anchor`, `popup above when no room`, `vt BEL sets bell` (ideil-test);
`QA6-523: unescapeMd drops markdown escapes outside code spans`, `QA6-523: a lone backslash and
letters stay` (ideil-gui-test). Check names: ideil-test 1076 → 1073, ideil-engine-test 352 = 352,
ideil-gui-test 2999 → 2997, exactly these five fewer, none renamed or added (`IDEIL_TEST_NAMES=1`,
digits normalised). `R6B5aHit` digests identical (gui-test PASS against `tests/b5/hit-digests.txt`);
no golden changed.

### Renames (QA9-406)

`RunSorries.b5Kick` → `sorriesKick`, `RunMouse.m2Mouse` → `barsMouse`, `m2Msg` → `hunkTreeMsg`,
`m2Pointer?` → `barsPointer?`, `panelM2Mouse` → `panelHeaderMouse`, `RunDialog.m1Pointer?` →
`overlayPointer?`, `RunPanel.p4Mouse` → `findPanelMouse`, `ThemeSpec.v2Extras` → `extraSlotStyle`, and
the theme tables' `(V2)` marker → `(extra)`. Proof: every renamed file reduces
(`docs/review/tools/leantok.py`) to its HEAD text after the inverse renaming. History documents
(plans, decisions, status files) keep the old names. Too risky to rename here: the test modules and
libraries (`LeanTests/ScrollbarsTabsMouse.lean`, `R6B5aHit`, …; decision `WP6-F3-names.md`), and
`FindState.caseTag`, which tags all three find options (a name narrower than what it does).

## Row B: the style gate

* 39 over-long lines in 18 UI files. The Sonnet subagent wrapped them with string gaps;
  `leantok.py --compare-rev` reports 17 of 17 files token-identical. `PxImage.targets` binds the
  control's name to a `let`, because a `{…}` hole cannot span lines (a pure binding).
* 10 ticket ids in `manual/Manual/NonLean.lean`, fixed in the ledger it is generated from.
* `docs/review/tools/leantok.py`: the tokenizer from C2d-A, with a header, function comments,
  `--compare` and `--compare-rev`, and a purity-ledger row. On every tracked Lean file its output
  equals the original's.
* `scripts/style-enforced.txt` now ends with `Ideil/`, `IdeilGui/`, `LeanTests/`, `manual/` and the
  roots: **0 violations, 705 of 705 files enforced**. `ideil-doc-check --enforce` PASS (0
  undocumented in 356 modules). `api-coverage.sh --strict` PASS.
* `linter.missingDocs` (C1's plan, `docs/review/STYLE-WORKLIST.md`): one full `lake build --wfail`
  found **6 undocumented definitions the doc-check had passed**, all in `Ideil/UI/Reduce.lean`. The
  doc-check's "helper inside its parent's range" rule compared positions across files. `State.nextTab`
  in `Reduce.lean` lay "inside" `State`'s range in `State/Record.lean`, so every `State.*` definition
  in another file whose lines fell into that range was exempt. Fixed: the parent must be in the same
  module, and a self-test case puts a definition inside an imported structure's range (it fails on
  the old rule). The six are documented; one of them, `macTextKey`, then needed its `<digit>` in
  backticks for the API page. The linter is now on for `Ideil` and `IdeilGui`, and a full `--wfail`
  build of every target is clean. A mutation proves it: an undocumented definition in
  `Ideil/UI/App/Jobs.lean` or `IdeilGui/Probe.lean` fails the build.

## Row C: docstrings (QA9-409)

Corrected (each read against the code, and for the resident against the fork):

* Project and engine: `SetupResult.dynlibs`, `ResidentDone.mode` / `.chapters`, `Fingerprint.chapters`.
* Lower layers: `Parser.priv`, the eleven `Prim` argument-shape helpers, `Lex.Kind.variable` /
  `property` / `function` (overlay only).
* Build and GUI C layer:
  * `CFlags.objcDepr`: `activateIgnoringOtherApps:` is `API_TO_BE_DEPRECATED` and does not warn with
    the SDK 27 tools; all three files compile with `-Werror` without the flag.
  * `rlIdle`: the wait runs on the main thread; the wake sources are now named.
  * The `Raylib` threads list: `rlOpenPoll`'s first call goes to the main thread.
* Engine bridge: `Shared.build`, `Local.toolchainTag` / `projectWarning`.
* Layout and pixel chrome: `LayoutPrefs.splitPt`, `PxLayout.edX` / `textTop`, `GutterMarker.progress`
  / `.git`, `StatusHit` lang / blueprint / kernel / check, `VM.Surface.themeEditor` (the picker is not
  on the layer), `SuggestGeo.itemH` (it described something else), `PxSide.Row.right`.
* Reducer and shells (from D3b): `State.updateCore`, `Update`'s key-dispatch order (dialog first,
  `dispatchKey`'s stages, the special tabs' keys, `macTextKey`), `App`'s terminal tick (a 100 ms poll
  of stdin and the pty, one `read(2)`, a lone Esc after 50 ms; not VTIME), `Render.plan`'s neighbour
  repaint.
* Two docstrings with package ids (`RunNav.hoverRect`, `RunTreeOps` delete).
* `UIConfig.chrome` (QA9-404).
* `docs/decisions/WP6-M2-renderer.md` gets a one-line superseded note: the math preview is on by
  default.

Confirmed: `CompletionKind.tactic` (`completionKindOf`: a keyword item with documentation),
`Binding.mods` (`matches`), `PxTile.name`, the kernel / check labels (the bridge's strings),
`Probe`'s `prefs` (`reprStr s.prefs`).

## Row D: the Verso crash (QA9-410)

The crash reproduces as `lean` exit 139 on `/-- a <title> b -/` with `{docstring zz}`. MD4Lean, with
HTML spans on (CommonMark's default), puts an inline HTML span where verso's converters expect a
`Text` node. The fix, `Verso.Genre.Manual.Markdown.parse`, parses docstrings with
`MD_FLAG_NOHTMLSPANS`: the span stays text and renders escaped. An HTML block is still rejected with
verso's error message. All eight `MD4Lean.parse` calls in `VersoManual/Docstring.lean` use it.

Tests, in the repository's style:

* `VersoTests.VersoManual.Markdown` (`#test_msgs`): inline HTML is text, an autolink is still a
  link, an HTML block gives its error. The file crashes with exit 139 when the flag is dropped.
* `VersoTests.VersoManual.RawHtmlDocstring` (`@[test]`): `{docstring}` renders a declaration's and a
  field's `<…>` escaped.

Verso `lake test`: **769 passed, 0 failed**. F-3 had 765 / 1, with an LSP timing test that failed
once. The run rewrote five tracked fixture files, restored with `git checkout`.

The repro exits 0 in the manual's own environment. The manual moved from `bcdd9406` (it had never
taken F-3's pin) to `3ed2a180`. `docs-build.sh` PASS (359 pages). The site's no-network check no
longer exempts verso's CDN tag for `marked` (QA9-502's part): 0 remote scripts, stylesheets, images
or frames.

`/tmp/rok5` and `/tmp/noper5` were updated on APFS clones first (Rokicki: build 7 s, site 141 s;
Noperthedron: build 111 s, site 17 s), then on the originals with the sites built into
`_out/site.f4` and swapped in. The new sites are identical to the old except the order of two inline
`<script>` blocks on the find page.

The two `Commands.lean` docstrings keep their backticked placeholders. With the fix the manual would
render `<language>` as text, but an editor's hover and other Markdown renderers drop it as a tag.
`ApiMeta.rawTags` now gives that reason (it used to say "the build crashes"), and D4's decision §3
has an update note.

## Row E: load flakes (QA9-411)

Method as X3 and F-3: three APFS copies of the tree, each running the pty suite, the engine suite,
`ideil-engine-test`, `ideil-test` and `ideil-gui-test` at once. Flakes are counted as first-attempt
failures (`retried alone`), not final results.

| run | pty (first attempt) | engine | engine-unit / unit | gui-test |
|---|---|---|---|---|
| before (peak load 17.5) | `test_engine_ui` `test_goals_pane`, `test_line_shift_keeps_marker` ×3; `test_b1` ×2 (passed retried alone) | 308 / 0, no retry | 352 / 0; 1073 / 0 | **2995 / 2 ×3**: S5 first / second request |
| after (peak 15.2) | 225 OK ×3, **no retry** | 308 / 0 ×3 | 352 / 0; 1073 / 0 ×3 | **2997 / 0 ×3** |

* The pty failures were the 10 s first-screen wait (`test_engine_ui`; F-3's `test_b1` and
  `test_project`) and the wait for a spawned fake `lake`'s first line (`test_b1`). The app kept
  running meanwhile (its build clock read 9.9 s). Now: `App.wait_start` (30 s) for every pty test's
  first screen, and 30 s for test_b1's first build line. Every later wait keeps its bound.
* S5: the fake session's first answer came after `waitRun`'s 10 s, so the second request started a
  new session. `waitRun` is now a 60 s hang guard. A cancel that did not work still fails, because
  the fake ends with 0 after its 30 s sleep.
* Performance checks now read the process's CPU time (`Support.timed`, new `timedPure`) with the same
  bounds: lex 10k, abbrev 10k, vt 1 MB, vt 2 MB, O1 scanner, V1 keystroke frame, the regex and
  `enclosingScan` checks. Quiet, CPU ≈ wall (30 / 32, 90 / 89, 350 / 349 ms). With 48 busy
  processes, the vt 2 MB check took 440 ms CPU and 787 ms wall against its 1000 ms bound.
* `test_project…test_build_error_in_other_file` and the engine lane `fx:sorryterm` did not fail in
  either run. On top of that I ran each of `fx:sorryterm`'s jobs 48 times concurrently (code actions,
  and diags on all three engines): all as expected. They benefit from the first-screen bound; no
  other cause was found.

## Measurements

| | main `cce5935` | `wt-f4` |
|---|---:|---:|
| production Lean (277 files) | 67,636 lines | 67,473 lines |
| `leandefs.py dead` candidates | 55 | 53 (`unescapeMd`, `sorryCount` gone) |
| style-check | 49 violations, 341 files enforced | 0, 705 of 705 enforced |
| `linter.missingDocs` | off | on (`Ideil`, `IdeilGui`) |

## Manual chapters

D3b merged before this package finished, so I fixed its chapters on this branch. The State chapter's
overlay list no longer has the popup. The renamed `b5Kick` in the Reducer chapter is updated. No
`{name}` names a removed declaration, and `docs-build.sh` passes. Nothing is left for a second
merger.

## Acceptance

`bash scripts/accept.sh` on `8ae1be3` (main `db190d8` merged), logs `.lake/accept/20261112-035009/`.
No stage was retried (F-3's run had `gui-test ok(retried)`):

| check | result | seconds | dumps | summary |
|---|---|---:|---:|---|
| build | PASS | 1 | 0 | every target |
| qa | PASS | 119 | 0 | QA PASS (full): every stage ok, including unit, gui-test, gui-test-home, purity, brand, style, doc-check, layer, feature-coverage, api, local-headers |
| pty | PASS | 136 | 0 | 225 tests OK |
| engine | PASS | 178 | 0 | 309 passed, 0 failed |
| docs-bundle | PASS | 39 | 0 | docs-build PASS (359 pages, 79 MB) |
| gui-smoke | PASS | 200 | 0 | PASS |
| gui-regress | PASS | 71 | 0 | golden PASS |
| mac-free | PASS | 62 | 0 | MAC SMOKE PASS |
| bundle-test | PASS | 48 | 0 | document, argv, worker PASS |
| menu-check | PASS | 15 | 0 | PASS |
| mac-locked | PASS | 14 | 0 | MAC SMOKE PASS |
| idle-cpu | PASS | 25 | 0 | 20 ms CPU in 10 s idle |
| crashdump | PASS | 5 | 0 | 0 new crash dumps |

```
accept: wall 355 s; GUI lock held 103 s, waited 0 s for it; IDEIL_TEST_JOBS=8
ACCEPT PASS (13 checks)
```

Also: `style-check.sh` 0 violations, 705 of 705 enforced; `ideil-doc-check --enforce` PASS;
`api-coverage.sh --strict` PASS; verso `lake test` 769 / 0; the manual and both test-project sites
build.

## Left / noticed

* The bridge's `vbp --serve` slot, unreachable from the reducer (above).
* `PxMenu.levelOps`' `selected` argument: every caller passes `true`.
* `FindState.caseTag` (name narrower than its use); the test-module names (decision `WP6-F3-names`).
* `Markdown.parse`'s `;` statement separator at a line's end (C2db): unchanged.
