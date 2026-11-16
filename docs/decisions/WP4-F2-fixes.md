# WP4-F2: fix pass for QA-2 of round 4 (QA7-201..208)

Fix agent F-2, solo in the main checkout, on `b176f74` (QA-2's `docs/qa/round5/PASS-2.md`,
`docs/qa/BUGS.md` section "Round 4: QA pass 2"). Fixes + tests: `6d3a0cf`; `ab07cc9` adds a shutdown guard to the scratch restart and the
`docs/PURITY.md` rows for the two new `IO.FS.realPath` sites (`Ideil/UI/App.lean` 1 → 2,
`Ideil/Project/Blueprint.lean` 1; `realpath(3)` has no shim, as the EngineBridge row says). Rule: no behaviour
change beyond the filed rows; every fix has a regression check (`LeanTests/SameFileRegressions.lean`, lib
`F2R4Tests`, run by `ideil-gui-test`; `scratchRunawayTests` in `LeanTests/Engine.lean`;
`tests/pty/test_f2r4.py`; scenario 88 updated). Real re-checks ran through the TUI pty harness
(`tests/harness`) on `/tmp/rok4` (external engine, Lean 4.34.1) and `/tmp/ideil-preflight-mathlib`
(supervised); macOS Automation is still not granted (`osascript … System Events` times out), so
`mac-menu-check.sh` stays blocked and no GUI real-input check was possible.

## QA7-201 (P2): the manifest's real path

The blueprint manifest writes `sourceLocation.path` / `provenance.inWorkspace.sourcePath` under
the project's **real** path: `/private/tmp/rok4/…` for a workspace opened as `/tmp/rok4`. The
reader's `Lean:` jump passed that path to `Cmd.openFile`, which compared `FileTree.absOf` strings
with the open tabs (none matched) and opened a second document whose breadcrumbs showed
`private › tmp › …`; the tree and Ctrl-P then opened the `/tmp` spelling as a further tab.

Two local changes, one per half of the row:

1. `Project.Blueprint.respellUnder root realRoot p` (pure): a path equal to or under
   `realRoot` is respelled under `root`; anything else (another project, a relative path, a root
   that is its own real path, `/`) is unchanged. `readSite` computes `realPath info.root` once
   (the root as given otherwise) and maps every declaration path through it
   (`respellNodes`), so the UI never sees the real spelling. `findDecl` results already walk
   from the root and need nothing.
2. `App.sameOpenFile cwd st path` (IO, computed once per `Cmd.openFile`): the predicate used by
   both the group switch (`toGroupWith`) and the tab search: the normalised spellings agree, or
   the tab's path has the same `IO.FS.realPath` as the requested one (the tabs' real paths are
   resolved into an alias list, so the reducer-side predicate stays pure). This also covers a
   symlinked folder and the reverse order (the tab holds the real path, the tree's spelling is
   opened).

Not done: resolving real paths in the pure `RunTree.openPath` / quick open (they fall through to
`Cmd.openFile`, which now dedupes). Tests: `respellUnder` cases; `readSite` on a `/tmp` copy of
the fixture whose manifest names `/private/tmp/…/A.lean` (macOS: `/tmp` → `/private/tmp`; the
detail string records both spellings, so a platform where they coincide shows a vacuous pass);
three `step`s through the stub with `AppMsg.declFound` (same file either way: one tab; another
file: a second tab). Real: `/tmp/rok4`, Chapter 3, click `Lean: Function.EventuallyPeriodic` →
tab `RokickiConstant › BinaryExpansion.lean` Ln 50; Ctrl-P `BinaryExpansion` Enter → still one
`BinaryExpansion.lean` tab (quick open already tagged it `open`).

## QA7-202 (P2): the runaway scratch evaluation

B6 documented the limitation: interpreted `#eval` code cannot be cancelled, the embedded engine
answers `scratchTimeoutMsg` after two goal timeouts while the task spins, and the supervised
watchdog's stuck rule only fires after an `update`. QA saw the worker at 23 GB RSS with the
message on screen and `supervised ✓` in the status bar until Ctrl-R.

Fix in `Supervised.evalScratch` only: when the worker's answer contains a timeout diagnostic
(`Engine.isScratchTimeout`: the message starts with `scratchTimeoutPrefix`), or when the call
gets no answer at all within `queryTimeout + 2 × goal`, the engine runs `respawn` under
`mutLock` (kill + spawn + replay of the current document: the path the stuck rule and the RSS
watchdog already take), sets the status note `worker restarted (a scratch evaluation did not
stop)` (shown as the message, like the watchdog's notes), and rewrites the row to
`scratchTimeoutRestartedMsg`: `scratch evaluation did not finish in N ms (a runaway #eval?); the
worker was restarted`. The "no answer" row says `… the worker was restarted` too (a worker that
cannot answer a scratch call within four goal timeouts is the same runaway). The next scratch
command waits (as always) up to one goal timeout for the replayed file and runs in the new
worker; no Ctrl-R needed. The restart is skipped once `shutdown` ran (`st.stopped`): a scratch
call still pending at quit would otherwise answer "no answer" and spawn a worker after the app
left (`ab07cc9`).

Why not cancel the task: the worker's `evalScratch` runs `Elab.IO.processCommands` in a dedicated
task; Lean's cancellation is cooperative (`checkInterrupted`) and interpreted loops never check
(docs/decisions/WP-08-eval-guard.md), so the only way to stop it is to end the process. The
embedded engine therefore keeps B6's behaviour (`scratchTimeoutMsg`, Ctrl-R), as the row allows;
`docs/MAC-APP.md` and B6's notes say so.

Test (engine-unit, `scratchRunawayTests`): a supervised engine at a 1.5 s goal timeout, a tiny
document, `#eval Id.run do … while i < 10 ^ 18 do i := i + 1 …` (CPU only: no 23 GB spike in the
test) → the restarted row within the call's bound, a new pid in the status label with the note,
the old process gone from `ps` (its memory released), `#eval two + 2` → `4` in the new worker,
which is then kept. Real (TUI harness, preflight project): worker 85449 at 834 MB → 22.9 GB at
4 s → the row at 10 s, worker 85725 at 832 MB, message `worker restarted (a scratch evaluation
did not stop)`, `#eval 1+1` → `✓ 2`; Ctrl-Q left no `ideil-engine`.

## QA7-203 (P3): what lands in Problems after a blueprint build

The entries QA counted were **not** the `Blueprint: …` progress lines: those never parse as
locations (`locPrefix` needs a space-free `PATH.lean:L:C:` prefix). A real `lake exe vbp build
--verbose` (`/tmp/f2/vbp2.out`, 1:14 on the rebuilt `/tmp/rok4`) prints
`warning: src/VersoBlueprint/Data.lean:443:0: … universes … only occur together` twice when Lake
replays `VersoBlueprint.Data` (once for the exe, once in vbp's own `lake build`): 2 problems per
build, 4 per serve run, plus the open file's own warnings — QA's 2 / 4 / 5 / 7. The path is
relative to the *dependency* (`.lake/packages/VersoBlueprint/src/…`), so `buildData` resolved it
to a file that does not exist under the root. The state replaces `build.data` per run, so there
was no accumulation across runs in IDEIL's state, only larger outputs.

Fix: for `BuildKind.blueprint` / `.blueprintServe`, `EngineBridge.buildData` keeps only entries
whose resolved file exists (`Rt.IO.fileExists`: the project's own `blueprint/Chapter.lean` error
of the fake lake still counts and the summary still says `1 error`); the Build tab's output is
untouched. As the row asked, `Project.parseOutputFor kind` also drops `isBlueprintProgress`
lines for blueprint kinds (a belt: no such line can parse today). `lake build` runs are
unchanged (dependency warnings in a `lake build` are a pre-existing, unfiled behaviour). Tests
on captured lines: `parseOutputFor` per kind, `buildData` on a temp root for the three kinds,
`State.problems` of the result.

## QA7-204 (P3): `[Open in Web View]` in the terminal

`BlueprintPage.webView` (default true, the GUI) is set from `State.isGui` in `bpRelayout`
(the one place pages are laid out) and `tocLines` skips the button and its gap when false. The
terminal's row reads `[Rebuild]  [Open in Browser]`; the `≡` menu already omitted the command.
Scenario 88 expects the new row and `expect_not Open in Web View`.

## QA7-205 (P3): the header hint under the right-hand buttons

`Panel.draw` drew the key hint to the panel's right edge; `View.drawPanel` then painted ` ⤢ ×`
and M2's ` [⟳]` / ` [+]` over it. `Panel.draw` now takes `reserveRight` (computed by the shell:
4 cells for ` ⤢ ×` plus the width of `Panel.headerButtonCells`'s text when the chrome's panel
buttons are on) and draws `Panel.fitHint keys room`: the whole hint when it fits, `ellipsize` to
`…` otherwise, nothing under `minHintCells` (8). Tests render frames at 80 / 100 / 120 (terminal,
Scratchpad) and 140 (GUI, Build tab after a vbp build) columns and check the row ends in the
buttons with the hint whole or ending in `…`; chrome off reserves nothing.

## QA7-206 (P3): not reproduced

The action spans include the brackets (`LLine.addAct` spans the whole `[…]` string; on the
contents row `[Open in Browser]` is cells 31–47 and `actionAt` answers `.openBrowser` at 31 and
47). In the TUI harness on `/tmp/rok4` the `[` is at 0-based column 65 of row 6; an SGR press
there (`\e[<0;66;7M`, SGR columns are 1-based) started the server, and so did the `]` (column
81). QA's "col 64" is the two-space gap before the button (the harness ruler is 0-based, so a
click meant for 64 landed on the space either way). Regression checks pin `actionAt` on both
brackets for both shells' pages and a terminal press on the `[` cell through `update`.

## QA7-207 (P3): the untitled tab's directory

`Chrome.breadcrumbParts` resolved the relative `untitled-1.lean` against `tree.cwd` (the
process's directory, the IDEIL repo in QA's run) and, since that is outside `/tmp/rok4`, showed
the full path. An untitled tab (`EditorDoc.untitled`: the split placeholder, File > New File) now
shows its bare name, like a tab with no root. The placeholder keeps its relative name (the
`untitled-N` numbering and `saveAsPath`, which resolves a typed name against the root, depend
on it). The `supervised ✓` QA saw in the status bar for the placeholder is the engine label of the
previous tab and is not part of this row.

## QA7-208 (P3): `ViewFull Graph`

`Html.inlinesOf` descended into `<label>` and `<select>` as plain inline containers, and
`tidyInlines` merged the adjacent text runs (`View` + `Full Graph`) with no whitespace between
them because the source has none. Form controls render as their own boxes, so `isAtomTag`
(`label select option optgroup button input textarea output`) adds a space on each side of the
element's inlines; `tidyInlines` collapses the doubles and trims the ends. Plain inline elements
(`<span>a</span><span>b</span>`) still join, as the chapter fixture requires. The graph page's
controls read `View Full Graph` (`button` stays dropped, as before).

## Side notes

* During the pass a `lake exe vbp build` was run by hand in `/tmp/rok4` with the IDEIL env's
  PATH (Lean 4.35.0's `lake`), which started rebuilding Verso's packages with the wrong
  toolchain and failed; `~/.elan/bin/lake exe vbp build --verbose` (the project's 4.34.1)
  rebuilt them and the site in 1:14 (`/tmp/f2/vbp2.out`), so `/tmp/rok4` is consistent again.
  Lesson for the night log: run lake in `/tmp/rok4` through `~/.elan/bin/lake` only.
* `IDEIL_CONFIG=/tmp/f2/config` (the F-2 harness config) saved `sidebar = on`; scenario 85 fails
  if that file is exported to the pty suite (it expects the split column at 60). Not a
  regression: the suite passes with its own config.
* With `IDEIL_ENGINE=off` the Blueprint features do nothing (the build hooks and the blueprint
  mirror live in the engine bridge): `Blueprint: Open` on `/tmp/rok4` said "Building the
  blueprint" and no run started. Pre-existing (test_b1 notes it); not filed by QA-2, left for Q.
