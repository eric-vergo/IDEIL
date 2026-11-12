# WP7-TR3 status: web tabs fail closed (SECURITY S-5, S-6), and the location of IDEiL's own pages

Branch `wt-tr3` in `../IDEIL-wt-tr3`, from `c60c641b`. Model: Opus.

## Steps

- [x] 1. The gate in Lean (`Ideil/UI/WebPolicy.lean`: `WebGate`, `WebLocation`), wired into the web tabs
      (`RunWebTab`, `RunWebJump`), the scripted runs' click steps and the terminal's viewer; the native side
      fails closed (`_isUserInitiated` unknown → no) and its event queue moved to plain C
      (`c/ideil_gui_webq.c`: a page's own navigations take at most 48 of 64 places); unit tests
      `LeanTests/WebGate.lean`; existing jump / open tests send the page press first
- [ ] 2. Scripted flow in the real web view (hidden instance), parent run of both tests
- [ ] 3. Docs: SECURITY rows, guide, architecture, decision file, FEATURES, PURITY, BUGS
- [ ] 4. Gates: `lake build --wfail`, test executables, `qa.sh --quick` with main merged
