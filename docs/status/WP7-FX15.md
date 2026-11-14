# WP7-FX15 status: the sentinel's four findings (two terminal tests, the manual's menu block, fuzz limits)

Branch `wt-fx15` in `/Users/eric/Github/IDEIL-wt-fx15`, from `02d86e10`. Model: Sonnet. Spec: the task brief
(no PLAN-7 block). Preconditions FE16, EN4, FX14 merged (`/tmp/ideil-merged/`). Light gate.

## Steps

- [x] 1. `tests/scenarios/QA1-05_external_worker_crash_reported.txt`: EN4's wording is the intended one
      (`Limits.workerCrashed`, status file WP7-EN4 step 4). The message is longer than a 100-column row and
      wraps onto two rows, so the first row is -3, not -2; the pattern keeps the old alternatives and adds
      `stopped with a fatal error`. Scenario passes (2 s, was a 45 s timeout).
- [x] 2. `tests/pty/test_f3r4.py` `test_qa7_302`: wheels one step at a time until the `▼ N more` mark on the
      last row is gone (at most 40 steps), then asserts `Redraw Screen` is shown. The status bar itself
      carries a `▼` at 24 rows, so the loop matches `▼ \d+ more`, not the bare character. Passes.
- [x] 3. `manual/Manual/Architecture/GuiWeb.lean`: the example prints each menu line without its last field
      (the id, the entry's index), so no new menu entry can change the block; a sentence says why. The
      chapter's module builds (`lake build Manual.Architecture.GuiWeb`, no warnings).
- [x] 4. `LeanTests/Fuzz/Extreme.lean`: `strictMs := 1000` for the six cases that had 50 ms. The two Markdown
      parse cases and the TeX case were too small to tell linear from quadratic at all (1, 0 and 3 ms; the
      quadratic scans took 0.03 to 0.17 s at those sizes), so they are now 20,000 `[`, 20,000 `<a` and
      50,000 nested `\frac{` (quadratic: 7 s, 14 s, 8 s by BUGS QA10-TR10-02 and -03). The other limits
      (500 to 5,000 ms) are over ten times their measured times and stay.
- [x] 5. Search under `tests/`, `LeanTests/`, `manual/` for quoted menu ids (none besides the GuiWeb block;
      the Lean tests compute ids from `Menu.flat`) and for the wording EN4 replaced ("the Lean server of",
      "(IDEiL's own engine)", "needs lean-beam (a project on Lean 4.36 or newer)", `does not answer`): the
      remaining hits are EN4's own updated tests and manual text. Terminal tests that mention a worker
      crash or the message row ran: `test_f3r4.py`, `test_engine_ui.py`, `test_crash.py` (48 OK),
      scenarios 47, 79, 94 and QA1-05 (4 OK).

## Figures

`ideil-fuzz --seed 7 --count 2000`, load average 34 to 35, twice: extremes ok (FUZZ PASS, 8 to 11 s). The
six strict cases took 3 to 46 ms (highlighting `[`/`![`/`<a`/`\[`: 46 and 40 ms; `*a `/`__a `: 19 and 47 ms;
`[a]`: 30 and 15 ms; backtick runs 3 and 6 ms; Markdown 20,000 `[`: 6 and 25 ms, 20,000 `<a`: 31 and 36 ms;
TeX 50,000 `\frac{`: 20 and 22 ms). Before the change, at load 28, the first highlighting case took 74 ms
against 50 and failed.

## Docs to write

- `manual/Manual/Architecture/GuiWeb.lean` (Native Menus): already changed here (the one exception of
  rule 8): the block prints `menu | title | keyspec` without the id and the paragraph below it says the id
  is the entry's position and moves with every new entry. Nothing else to do; the chapter builds.
- No FEATURES rows, no coverage rows, no API pages: the change is in tests only. BUGS row QA10-FX1501 added.
