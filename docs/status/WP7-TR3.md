# WP7-TR3 status: web tabs fail closed (SECURITY S-5, S-6), and the location of IDEiL's own pages

Branch `wt-tr3` in `../IDEIL-wt-tr3`, from `c60c641b`. Model: Opus.

## Steps

- [x] 1. The gate in Lean (`Ideil/UI/WebPolicy.lean`: `WebGate`, `WebLocation`), wired into the web tabs
      (`RunWebTab`, `RunWebJump`), the scripted runs' click steps and the terminal's viewer; the native side
      fails closed (`_isUserInitiated` unknown → no) and its event queue moved to plain C
      (`c/ideil_gui_webq.c`: a page's own navigations take at most 48 of 64 places); unit tests
      `LeanTests/WebGate.lean`; existing jump / open tests send the page press first
- [x] 2. Scripted flow `tests/gui/t1b_web_gate.txt` (`t1b.sh gate`, hidden instance, real web view). Parent run in a
      throw-away worktree at `c60c641b` with the tests copied in: `LeanTests/WebGate.lean` `behaviour` 14 of its
      checks fail there (all S-5 refusals, the S-6 refusals and limit, every location check); the flow fails at
      `expect message !~ G.script`, and the browser got 8 script + 5 pressed opens (branch: 0 + 3). BP2's
      `t1b.sh nodeview` (rok5, noper5) passes on the branch. The C queue's 48/16 share checked by a scratch C
      harness (100 `nav` then 100 `done`: 48 and 16 kept)
- [x] 3. Docs: SECURITY rows, guide, architecture, decision file `docs/decisions/WP7-TR3-web-gate.md`, FEATURES,
      PURITY + Non-Lean chapter, BUGS, QA-GUI, API pages, coverage rows
- [x] 4. Gates, with main `c58ac5ea` merged, after the power cut: `lake build --wfail`, `ideil-gui-test`,
      `ideil-test`, t1b flows gate web lean gesture ownsrc interrupt holes PASS; `qa.sh --quick` (see below)

Not run (end-of-round batch): `accept.sh`, the golden suite, the noper / nodeview / fresh flows after the reboot
(their `/tmp` projects were wiped; they passed before it).
