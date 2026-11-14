# RV-PF verdicts, batch 1 (A1, A2, A3, B1, B2, B3)

Reviewed code: main at 52c59dee, read with `git show 52c59dee:<path>`. Runs: `lake env lean` on scratch
files in /Users/eric/Github/IDEIL-wt-qa and the built `proofs/.lake/build/bin/ideil-proofs-check` of
/Users/eric/Github/IDEIL-wt-sentinel, both at f5a895b5 (45 commits behind 52c59dee; `git diff 52c59dee
f5a895b5` is empty for proofs/, scripts/proofs-check.sh, scripts/env.sh, scripts/qa.sh,
scripts/toolchain-suites-check.py, Ideil/Core/Buffer.lean, Ideil/Edit/Indent.lean, Ideil/UI/Reduce.lean,
Ideil/UI/Layout/, Ideil/Project/Recovery.lean). Every run under `bash -c 'source scripts/home-isolate.sh'`
(env.sh status 0, toolchain v4.35.0 by full path), its scratch HOME removed at the end. Nothing was built
in either copy, nothing downloaded; the QA copy's `git status` is clean afterwards. Scratch files:
/tmp/rev-rv-pf-a1, -a2, -a3, -b3. No third-party vulnerability found.

## A1 - CONFIRMED (ran) - P2 - fix medium

- The editor's keys: `plainKey` runs `Ideil.Edit.Indent.insertNewline` for Enter and
  `Ideil.Edit.Indent.backspace` for Backspace (Ideil/UI/Reduce.lean:517, 519); `editText` / `editDelete`
  (:153-162) apply them unchanged when there is no selection; plain Enter and Backspace have no KeyMap
  binding (only Alt-, Ctrl-Alt-, Ctrl-Shift-Enter and Alt-/Ctrl-Backspace, KeyMap.lean:104-179).
- `Indent.insertNewline` (Ideil/Edit/Indent.lean:60-72) does its own split (auto-indent, the moved part's
  leading spaces dropped) and never calls `Buffer.insertNewline`; `Indent.backspace` (:76-82) deletes to the
  previous 2-column stop inside leading whitespace and falls back to `Buffer.backspace` otherwise.
- `git grep` at 52c59dee: besides proofs/ and docs, `Buffer.insertNewline` is called only by
  LeanTests/Unit.lean:193 and LeanTests/Fuzz/EditCaches.lean:138.
- Ran (/tmp/rev-rv-pf-a1/Eval.lean): `"  ab"` at (0,3): the editor's pair gives (#["  a","b"], 1, 0), the
  proved pair (#["  ab"], 0, 3). `"  x"` at (0,1), a space typed, the editor's Backspace: (#[" x"], 0, 0);
  the proved pair gives `"  x"` back. Also no indentation needed: `"ab cd"` at (0,2) gives `"abcd"` (a space
  lost) and `"x := y"` at (0,4) gives (#["x :=","y"], 1, 0). The editor gets the line back only when it has
  no indentation, nothing left of the cursor opens a block and no space follows the cursor. A letter typed
  then Backspace does round-trip in the editor (the fallback), so `insertChar_backspace` fails only for a
  space typed inside the leading whitespace.
- So the docstrings at proofs/IdeilProofs/Core/Buffer.lean:176, 305, 330, 388 and the module text (:10-14,
  :32-33) describe editor behaviour that is false (the round trips) or proved about another function
  (Valid, the line count). Three of the four theorems are about `Buffer.insertNewline`, which the product
  never runs. TR13's decision file lists the round trips as proved and does not mention this limit; no
  BUGS row.
- Fix: reword the four docstrings and the module text so they describe the core buffer's operations,
  not the editor's keys, and say where they stop: the editor's Enter and Backspace are `Edit.Indent`'s
  (auto-indent, trimmed right part, 2-column stops). Restate `Valid` and the line count over
  `Edit.Indent.insertNewline` / `Edit.Indent.backspace` (the same `setCursor` / `deleteRange` proof
  shapes). Then either prove the editor's Enter round trip under its hypotheses or drop that claim.
  Test: `#guard` counterexamples beside the theorems (the `"  ab"` and `"  x"` cases), so the stated limit
  is checked, and non-vacuity examples for the new `Indent` statements.

## A2 - CONFIRMED (ran) - P2 - fix small

- `ProofsCheck.check` (proofs/ProofsCheck.lean:164-197) only collects axioms over the imported
  environment; `importModules` (:311) does not re-check imported declarations; scripts/proofs-check.sh
  (:46-52) builds, builds the plants, runs the self-test and the check, with no kernel replay. No style rule
  or other stage refuses `debug.skipKernelTC` in proofs/ (`git grep`: only the engine uses it).
- Ran: /tmp/rev-rv-pf-a2/run/IdeilProofs/Plant.lean adds `IdeilProofs.Plant.aux.proof_1 : False :=
  True.intro` with `set_option debug.skipKernelTC true in run_cmd liftCoreM (addDecl (.thmDecl ...))`, then
  `/-- Falsity, proved. -/ theorem false_holds : False := aux.proof_1`. Compiled with the pinned lean and
  the library's options (`-DwarningAsError=true -Dlinter.missingDocs=true -DautoImplicit=false`): exit 0,
  no warning, `#print axioms`: "does not depend on any axioms". The sentinel's built
  `ideil-proofs-check --out` run over it (cwd holding IdeilProofs/Plant.lean, LEAN_PATH at its olean):
  "proofs: 1 theorems in 1 modules, 2 declarations; ... 0 faults", exit 0; the generated chapter contains
  `{docstring IdeilProofs.Plant.false_holds}`. The pinned toolchain's leanchecker, called by full path, on
  the same olean: "(kernel) declaration type mismatch, 'IdeilProofs.Plant.aux.proof_1' has type True but it
  is expected to have type False", exit 1. I did not run leanchecker over the 30 real modules. The `proof_`
  component also keeps the helper out of the docstring check and the chapter (`isPublicTheorem`,
  :120-127).
- Fix: in proofs-check.sh, after the build, replay the IdeilProofs modules through
  `$IDEIL_SUITE_TOOLCHAIN_DIR/bin/leanchecker` (by full path: `~/.elan/bin/leanchecker` is elan's proxy)
  and fail when it fails. Add this plant as tests/fixtures/proofs/ProofsPlanted/SkipKernel.lean, with the
  self-test requiring the replay to refuse it and to pass Clean. A text check refusing `debug.skipKernelTC`
  and raw `addDecl` in proofs/ is a cheap extra, not a replacement.

## B1 - REFUTED: duplicate of A2

The same fault (`debug.skipKernelTC`, no kernel replay). Its other points belong to the other batch's
findings: an `example` is elaborated without changing the environment, so a `native_decide` in one is never
seen (A4). With `warn.sorry false` the axiom check still refuses `sorryAx`, so the gate fails; only the
chapter's sentence (ProofsCheck.lean:220-222) gives the wrong reason (A8).

## A3 - CONFIRMED in part (ran) - P3 - fix small

- scripts/proofs-check.sh:20 `lake="${LAKE:-${ELAN_HOME:-$HOME/.elan}/bin/lake}"`. On this machine
  ~/.elan/bin/lake and ~/.elan/bin/elan are one file (same inode): elan's proxy. It takes the toolchain
  from the folder's lean-toolchain (proofs/lean-toolchain) and installs one that is missing. I read this;
  I did not run an install.
- Ran in /tmp/rev-rv-pf-a3: copies of env.sh, proofs-check.sh and both lean-toolchain files at 52c59dee,
  plus a fake ELAN_HOME with no toolchains whose bin/{lake,lean,elan} only record their call. Sourcing
  env.sh prints its ERROR line, returns 1 and strips from PATH every folder that holds an elan. Then
  `bash scripts/proofs-check.sh` reaches the fake four times in proofs/ (`lake build --wfail IdeilProofs
  ideil-proofs-check`, `lake build ProofsPlanted`, `lake exe ideil-proofs-check --selftest`, `--out`). So
  a direct run of the gate script, which STYLE.md:440 calls the gate and which agents run directly, reaches
  the proxy whatever env.sh said.
- Nothing compares proofs/lean-toolchain with the root's. toolchain-suites-check.py checks Lake projects
  only under tests/ and docs/qa/ (FIXTURE_SCAN, :51), and allows another toolchain there. Rule A's text
  (:13) calls `"$ELAN_HOME/bin/lake"` fine, and the scanner passes proofs-check.sh's `"$lake"`.
- REFUTED part, the qa.sh route. After env.sh fails closed, no `lake` is left on PATH (the same run:
  `command -v lake` gives none). So qa.sh's `stage build 600 lake build --wfail` (qa.sh:83) fails and sets
  FAILED=1, and the proofs stage (:156) sits inside `if [ $FAILED -eq 0 ]` (:96-199), so it never runs.
  accept.sh queues qa.sh only when its own bare-lake build passed (:121, :133-134). Through qa.sh, a
  download needs proofs/lean-toolchain drifted to an uninstalled toolchain while the root's is installed.
  Under a scratch HOME without ELAN_HOME the default path does not exist, so the build step fails without a
  download.
- Not run: elan installing a toolchain; the drifted-pin case rebuilding the root's .lake with another
  toolchain (my reading of `require ideil from ".."`). Overlaps B9 (other batch).
- Fix: proofs-check.sh sources scripts/env.sh, exits 1 when it fails and calls
  `"$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake"` (LAKE still overrides). The toolchain gate requires
  proofs/lean-toolchain and manual/lean-toolchain to equal the root's (or proofs/lean-toolchain goes), and
  rule A's example is corrected. Test: a rule-F-style probe (fake ELAN_HOME without the toolchain:
  proofs-check.sh exits non-zero and the recording proxy is never called) and a self-test plant with a
  drifted proofs/lean-toolchain.

## B2 - CONFIRMED (read) - P3 - fix small

- `Recovery.dir` (Ideil/Project/Recovery.lean:122-126) makes the choice itself: `dirOverride`, else
  `dirIn home` when `ConfigDir.dir` is some, else `tempDir` (:114-118, with the `privateDir` check). It
  never calls `dirFrom` (:60). `git grep` at 52c59dee: besides proofs/ and docs, `dirFrom` is called only
  by LeanTests/LocalHardening.lean:323-328.
- `dirFrom_eq_some` and `dirFrom_none` (proofs/IdeilProofs/Project/Recovery.lean:77-86) are about
  `dirFrom`. docs/research/round7/SECURITY.md S-11 cites them under "Proved by", and TR12's decision file
  says the tranche proves "the security-relevant definitions the app runs". `dir`'s docstring (:120-121)
  names a `dirFrom` call that is not made; its description of the result is right.
- The finding's planted regression (`dir` falling back to /tmp/ideil-recover) passes both theorems and the
  proofs gate, but not the pty suite: tests/pty/test_crash.py:599-609 checks that the copy lands in
  <TMPDIR>/ideil-recover and that /tmp/ideil-recover does not exist. So "would not be caught" is
  overstated: the proof does not cover it, a test does. That, and the property holding today, is why I rate
  it P3.
- Fix: make `dir` go through `dirFrom` (e.g. `dirFrom home (← userTempDir)`, then `none` when home is
  none and something not `privateDir` is at that name), or state the theorem over the `IO` `dir` as the walk
  theorems are stated over `walkEntry`. Correct `dir`'s docstring and S-11's cell. Test: keep
  test_crash.py's temporary-folder cases, and add a unit check of `dir`'s choice once it goes through
  `dirFrom`.

## B3 - CONFIRMED (ran) - P3 - fix small

- Ran (/tmp/rev-rv-pf-b3/Eval.lean; numbers are (size, minimum, within limits)):
  - The terminal's groups as `cellGroups` builds them (Ideil/UI/Layout/Cells.lean:397-402), want 0, ew 100:
    start [(1,30,false),(1,30,false)]; `laidOut` gives [(50,30,true),(50,30,true)]; `cellGroups 0 100` = 50.
  - Want 10: start [(90,30,true),(10,30,false)]; laid out [(70,30,true),(30,30,true)].
  - The GUI's groups too: `Points.groupsOf 1 1` (Ideil/UI/Layout/Points.lean:164-165, minimum 220) starts at
    [(1,220,false),(1,220,false)]; `Points.groups 1 1 1000` gives [(500,220,true),(500,220,true)].
  - `proportionalOf` (SplitView.lean:365-369) stores the proportions as the sizes, by design.
- So "The hypotheses are what the app keeps: every view starts within its limits" (the proofs module,
  :17-18, shown in the chapter) is false for the editor groups of both front ends. `layout_inLimits`
  (:269) and `layout_contentSize` (:668) do not apply to those calls; `layout_layout_proportional` (:725)
  has no such premise and does apply.
- By my reading the within-limits conclusion still holds for these calls: every group has a saved
  proportion and the total is positive, so each size goes through `clampSize`, and `distributeEmptySpace`
  clamps again. So the chapter overstates what the theorems cover; it does not misstate the layout's
  result. P3.
- Fix: reword the module text to say which split views start within their limits (the row and the
  column) and that the editor groups start at their proportions. Add a theorem for a proportional split
  view where every view has a saved proportion and the total is positive, needing only `Sane` (it covers
  `cellGroups` and `Points.groups`). Non-vacuity: a `#guard` that `cellGroups 0 100`'s start is outside
  `InLimits`.
