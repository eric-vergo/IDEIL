# WP7-FX-END status: the last fixes of round 7

Branch `wt-fx-end` in `../IDEIL-wt-fx-end`, from main `43983b84`. Model: Opus. Spec: the task brief (no
block in `docs/PLAN-7.md`); the record QA-CLOSE (`/tmp/ideil-qa/QA-CLOSE-result.json`,
`/tmp/ideil-qa/PASS-QA-CLOSE.md`). Preconditions FX-FE2c, FX-THa, DOC6 merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`, `proofs/.lake`; LeAnTeX at the
      pinned `856cb93b` in all three).
- [x] 1. QA10-QACLOSE-01: the stub main (`LeanTests/Gui.lean`) installs a hook table that reads no hook,
      so the frame loop keeps presented frames for the probes (`IdeilGui.Probe.wanted`) as in the test
      build; F3Round5's taps fail their own check when a target does not resolve; a unit that throws is
      one failed check and the run goes on (`LeanTests.Support.guardUnit`, `unitErrors`, both mains add
      it to their totals). New checks in `GuiFlowHarness.frameKept`. T1bHarness 36 / 0, F3Round5 and
      WorkspaceTrust in one run 100 / 1 before step 2 (the trust table), GuiFlowHarness 11 / 0.
- [x] 2. QA10-QACLOSE-02: the ten missing `AppJob` rows (verifyBuild `.tool`, the rest `.inProcess`);
      the constructors are read from the types (`ctorNames%`, `LeanTests/Support/Ctors.lean`) and the
      check names each one without a row. WorkspaceTrust 37 / 0 (Cmd 16, AppJob 79, BlueprintOp 6).
- [x] 3. QA10-QACLOSE-04: `ThFixes.run` and `ThFixes.shellTiming` are unit lines of the stub main;
      `LeanTests/TestEntryPoints.lean` fails by name on a `run` / `timing` entry point under
      `LeanTests/` that no main's unit lines reach (its planted self-test included). It found one more:
      `ThProv.run` (a selector's subset of `ThProv.runAll`, now called by it). `IDEIL_TEST_UNITS`
      naming no unit is a failed check (`checkUnitsNamed`). Planted: removing the ThFixes lines
      makes the check name `ThFixes.run` and `ThFixes.shellTiming`.
- [x] 4. QA10-QACLOSE-03: the Markdown preview and the infoview draw the display formulas whose head
      row lies up to `mathRowsMax - 1` rows above the first shown row (`State.mathOverAbove`), placed in
      their whole block (`FormulaDraw.above`, honoured by `PxFrame.formulaOrigin`) and cut at the pane.
      Stub (`PaneMath` part 5): every offset 0 to rows - 1 into a 16-row block in the preview and the
      infoview, once with `above = k`, cut at the pane's top, its origin `k` rows higher; a 161-row
      formula drawn at every offset; without the painter change all three fail (offsets 1-15). Hidden
      flow `math_scrolled` (gui-smoke): `expect math ~ drawn 1` after 0-3 notches; formula ink 8504,
      5268, 5164, 5000 (re-check before the fix: 8504, 5268, 0). The re-checker's infoview flow by
      hand: drawn 1 at all four probes (before: 1, 1, 0). The editor's block rows: not this defect (the
      editor scrolls by buffer lines and a line's block rows are shown whole with it; the re-checker's
      run and the code agree).
- [x] 6a. `scripts/accept.sh` stops with a FAIL line and status 1 when `env.sh` fails; its self-test
      runs it under an empty elan folder (`--help` as the probe, so a regression prints the usage and
      runs no check). Planted: without the stop the self-test fails.
- [x] 6b. Scale-1 key frame measured (below).
- [ ] 5. The stub suite (four shards and gui-timing) and the terminal suite on the merged head.
- [ ] 7. Gate (light), main merged.

## Key frames at both display scales (for the overseer, not fixed)

Timing lock held, load 1.2-1.6. Hidden test-build GUI, 1500 × 900 pt, chrome on, engine off, a 401-line
file (a 200-character first line, 400 declarations), the re-checker's key script (20 Down, 20 Up, Go to
Line 50, typing 10 letters, 3 more at the top). Medians of the frames with input (first left out), 58
frames each, two runs per scale:

| scale | whole frame (ms) | Lean side (ms) | backend (ms) |
|---|---|---|---|
| 1 | 10.9 / 10.5 | 7.4 / 7.3 | 3.8 / 3.9 |
| 2 | 9.5 / 9.1 | 7.9 / 7.1 | 3.3 / 3.2 |

So it is not the scale: the Lean side costs about 7 ms per key frame at both scales (the 4.8 ms of
QA-FE1 was another control). The same Down key varies from 2 to 10 ms. A `sample` of the Lean thread
over 240 such frames: about a quarter of its busy time is the named-targets file
(`Raylib.setTargets`: the hit map's lines forced every frame, `Ideil.UI.VM.Hit.Map.lines`, and the
file written and renamed in `$TMPDIR` whenever they change, which a caret move does through the
status bar), a third is drawing (`Ideil.UI.render`, `Screen.fillDefaults`, `PxFrame.screen`), a sixth
`State.prepareFrame` (the visible lines' lexing); the backend's part is GL buffer flushes. Not one
thing, so reported; the targets file (written on every changed frame in the product too, where only
`scripts/mac-drive.sh` reads it) is the largest single item.

## Tests and what each would catch

- `GuiFlowHarness` "one stub step leaves a frame the probes read": the stub main without a hook table
  (probes answer `(no frame)`, `@text:` targets throw).
- `GuiFlowHarness` "a unit that throws is one failed check": a throwing unit ending the shard.
- F3Round5 taps: a tap whose target does not resolve ending the run instead of failing its check.
- WorkspaceTrust "TR6 tables": a constructor of `Cmd`, `AppJob` or `BlueprintOp` without a row (named).
- `TestEntryPoints`: a test module's `run` / `timing` that only a selector runs (named), a stale
  `gateSelectors` row; its planted self-test: a wrong reading of comments, selectors or namespaces.
- `IDEIL_TEST_UNITS=Nope.run`: a selector naming no unit passing with no checks.
- `PaneMath` "scrolled block" (3): a display block vanishing once its head row scrolls out (preview,
  infoview), a formula taller than the view blanking the pane, a block drawn at the wrong height.
- gui-smoke `math_scrolled`: the same in the real app, by its ink and `probe math`.
- `accept.sh --selftest` "missing toolchain": accept carrying on after `env.sh` failed.
