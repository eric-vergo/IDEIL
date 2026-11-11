# WP6-X2 status: the `theme-sync` gate after the VS Code update — done

2026-11-11, Opus agent (package X2; no subagent used). Branch `wt-x2` (worktree
`/Users/eric/Github/IDEIL-wt-x2`), cut from `64c73d3`. Decision: `docs/decisions/WP6-X2-theme-sync.md`.

## Outcome

- The gate no longer reads the installed VS Code. `Ideil/UI/ThemeVsCode.lean` is generated from the vendored
  snapshot `vendor/vscode-theme/vscode-1.146.0.json` (`PRODUCT` in `scripts/gen-theme-vscode.py`); `--check`
  compares the two. Stage `theme-sync` runs `--check --self-test`.
- The extractor (`--refresh`, `--diff-installed`, `--diff A B`) finds the minified names structurally, and
  1.146.0 extracts with no changes to the code: `registerColor=ue Color=nt RGBA=_i`, helpers `lh` darken,
  `Hb` lighten, `Li` transparent, `tJi` opacity, `EP` opaque, `V0` oneOf, `_Ee` ifDefinedThenElse.
- **1.145.2 → 1.146.0: 0 visible slot changes and 0 raw-value or source changes** over 5 presets × 188 slots
  (203 keys per preset, all identical). The 1.145.2 snapshot was rebuilt from the round-5 Lean file
  (`--from-lean`; no 1.145.2 install is left), and regenerating from it reproduces all 940 rows byte for byte.
- Product: moved to the genuine 1.146.0 extraction. The Lean file changes only in its header comment and in
  `vsCodeVersion` (`"1.145.2"` → `"1.146.0"`); no colour changed. **Goldens: none touched.**
- Self-test: the fixture `tests/fixtures/theme-vscode` (23 values worked out by hand), a renamed copy with
  permuted op numbers (same values), and 6 unknown shapes, each ending in a one-line `ExtractError`.

## Acceptance

| run | result |
|---|---|
| `python3 -I scripts/gen-theme-vscode.py --check --self-test` | OK; self-test OK (23 keys, renamed copy, 6 shapes diagnosed) |
| `--diff vendor/vscode-theme/vscode-1.145.2.json vendor/vscode-theme/vscode-1.146.0.json` | 0 visible, 0 same-output changes |
| `VSCODE_APP=/nonexistent … --check` | OK (no dependency on the app); `--diff-installed` there: one-line error, exit 1 |
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib scripts/qa.sh`, run 1 (754 s, 12:56) | QA FAIL on `unit` only: `50k first frame < 150 ms` (1075 / 1076; load: B4's engine suite ran at the same time); every other stage ok incl. `theme-sync`, `crashdump` (0 new dumps) |
| same, run 2 (565 s, 13:10) | **QA PASS**: all 19 stages ok incl. `theme-sync` and `crashdump` (0 new crash dumps; 170 before) |
| `ideil-test` alone between the runs, twice | 1076 passed, 0 failed (both) |
| `scripts/gui-regress.sh /tmp/x2/gui-regress` (GUI lock, after B2's GUI suites released it) | **gui-regress: PASS**; goldens 9 / 9 at 0 px (none touched) |

## Open (for the owner)

- `mac/Credits.html` (About IDEiL) names Codicons and KaTeX but not VS Code's theme colours, which the
  presets have carried since round 5 V2 (MIT, Microsoft). `docs/THIRD-PARTY.md` and `vendor/vscode-theme/LICENSE`
  now record them; a Credits line was outside this package's files.
- After the next VS Code update: `python3 -I scripts/gen-theme-vscode.py --refresh` writes the new snapshot and
  prints the slot changes; adopting it is a commit (`PRODUCT`, regenerate, goldens if colours change).
- `.gitignore` got `!vendor/vscode-theme/` (vendor subfolders are ignored by default), outside the listed files
  but needed for the snapshot to be tracked.
