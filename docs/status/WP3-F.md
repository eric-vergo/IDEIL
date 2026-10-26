# WP3-F status: final fix round of round 3 (QA6-501..516)

**Done**, solo, in a worktree on top of `abaa535`. Decisions: `docs/decisions/WP3-F5-fixes.md`;
rows updated in place in `docs/qa/BUGS.md`.

| row | result |
|---|---|
| QA6-501 (P1) | fixed: `Chrome.declAt` compared the lines below the keyword with the docstring line; marks now on documented / attributed / `private` declarations; engine fixture `docdecl` (embedded + supervised) shows the source ranges were right |
| QA6-502 (P1) | fixed: unmodified tabs reload when their file changes on disk (focus, tab switch, F5, before diff / audit, 2 s poll); modified tabs get `… file changed on disk (Revert File to reload)` once; `File: Revert File` |
| QA6-503 (P2) | fixed (minimum + count): references / rename say `in this file` and count the other files mentioning the name; project-wide rename not done |
| QA6-504 (P2) | fixed: input prompt titles drawn under the command bar input (both shells), the replace confirmation shows its count |
| QA6-505 (P2) | fixed: a declined check is not a kernel failure (`?` stays) |
| QA6-506 (P2) | fixed: test executables disable the recent and theme files; `scripts/home-leak-check.sh` + qa.sh stage |
| QA6-507 (P2) | fixed: File > New File opens `untitled-N.lean`; Save asks for the path |
| QA6-508 (P2) | fixed: Git: Commit commits the active file only (`add --`, `commit -m … -- file`) |
| QA6-509 (P3) | fixed: quit kills the app's descendants (collected before the engine shutdown) |
| QA6-510 (P3) | fixed: `ƒ` in the GUI font ranges |
| QA6-511 (P3) | fixed: diff tabs drop the infoview |
| QA6-512 (P3) | not reproduced (TUI, both engines, chrome on and off) |
| QA6-513 (P3) | fixed: GUI status text padded by one cell |
| QA6-514 (P3) | deferred: per-tab elaborated state is an engine change |
| QA6-515 (P3) | fixed: undo / redo with the Search tab open searches again |
| QA6-516 (P3) | fixed: a declared axiom listed once, not a helper |
| QA6-111 | fixed: GUI Key Reference rounded box |
| QA6-112 | fixed: NSAppearance follows the theme (title bar light in Light+) |
| QA6-120 | stays documented |

Acceptance: see the end of this file.

## Acceptance (this branch)

- `lake build --wfail`: OK; `ideil-test`: `unit: 1071 passed, 0 failed`; `ideil-gui-test`:
  `gui stub: 380 passed, 0 failed`, also with `HOME=/tmp/f5/home` (nothing created);
  `ideil-engine-test`: `engine-unit: 257 passed, 0 failed`; `purity-check.sh`: PASS.
- pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`): `Ran 173 tests`, OK.
- `tests/engine/run.sh`: `engine tests: 253 passed, 0 failed`.
- `gui-smoke.sh` PASS; `gui-regress.sh` PASS (idle CPU 0 %); `bundle-app.sh --test` OK;
  `mac-menu-check.sh` PASS (first try).
- Real GUI (`dist/IDEIL.app`, `open -n`, config / recent / theme off, own pid), one shot each:
  QA6-501 `✓✓` on `theorem a1` under its docstring (and `ƒ` in OUTLINE, QA6-510); QA6-502
  `ext.lean` rewritten on disk shows `def externalEdit := 42` after a tab switch, engine ✓ and
  outline updated; QA6-504 the Replace in Files confirmation reads `Replace "double" → "twice": 2
  matches in 2 files? (Enter confirms, Esc cancels)` under the bar; QA6-112 Light Theme gives a
  light title bar. Cmd-Q left no process behind; `~/.config/ideil` absent.
- TUI on a Rokicki copy (`/tmp/f5/rok`, `.lake` symlinked): Chi4 `chi4`, `chi4_natCast`,
  `chi4_ne_one`, `chi4_oddPrime`, … all documented, all marked (`✓` / `✓✓`).
