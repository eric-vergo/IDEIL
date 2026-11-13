# WP7-FU1 status: wheel and web-tab follow-ups from the owner's choices

Branch `wt-fu1` (worktree `../IDEIL-wt-fu1`), cut from `e5c2be6d`. Model: Opus.
Spec: the task brief (no PLAN-7 block yet); owner decisions 36/47 (web tabs) and 48 (wheel).
Preconditions FE5 and TR3 merged on main (`/tmp/ideil-merged/`).

## Steps

- [ ] 0. Worktree, status file
- [ ] 1. Tests first (five changes), parent failures recorded
- [ ] 2. Wheel over the unfocused group scrolls it without moving focus, caret, selection
- [ ] 3. Option-wheel × 5 in the terminal
- [ ] 4. Trackpad factor 1.25
- [ ] 5. `WebLocation.shown` percent-decodes path and fragment for display
- [ ] 6. Status messages show the site path; `f5_web_interrupt.txt` repaired
- [ ] 7. Docs (guide, architecture, FEATURES, BUGS, decision), API pages
- [ ] 8. Gate: build `--wfail`, test executables, own tests, `qa.sh --quick`
- [ ] 9. Main merged, rebuild, own tests
