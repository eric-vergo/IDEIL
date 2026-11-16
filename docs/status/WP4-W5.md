# WP4-W5 status: mouse control on the colour theme page

Done (worktree branch `worktree-agent-af3764fe94b494ffe`, main merged up to `e2395df` incl. C4).
Decision file: `docs/decisions/WP4-W5-theme-mouse.md`. User doc: `docs/THEMES.md` ("Mouse (round 4 W5)").

## What landed

- `Ideil/UI/ColorPicker.lean`: `◂R 86 ▸` fields (new `fieldCells`, `invalidCol` 33), `PickButton`,
  `buttonCells` (`[OK] [Cancel] [Default]`, row 13), `titleCells` (`[✓][✗]`, both box sizes),
  `compactH = 13` (flags kept), `Picker.press … (shift)`, `Picker.buttonStep`, `Picker.wheel`,
  `Picker.clickable` extended, `ThemeEditorState.wheelTop?`.
- `Ideil/UI/ThemeEditor.lean`: `listTop` honours `wheelTop?`; wheel arms; `SlotAction`,
  `actionCells`, the action row (replaces the hint row), key `D`; `SampleGeo`/`sampleGeo`,
  `infoSlotAt`, `slotAtSample` (re-derivation); sample press / double press; `clickable` for rows,
  sample cells and controls (`shapeAt` uses it: no Loop change).
- `Ideil/UI/ThemeSpec.lean`: `ThemeSlot.ofToken` (exhaustive, no wildcard).
- Tests: `LeanTests/ThemeDesignerMouse.lean` (`W5Tests`), `tests/scenarios/86_theme_mouse.txt`,
  `tests/gui/theme_mouse.txt` (+ `r9` in `scripts/gui-smoke.sh`).
- `scripts/mac-drive.sh wheel` (JXA scroll events) for real-input QA.
- Hot spots: `lakefile.lean` (one lib), `LeanTests/Gui.lean` (import + run line), `gui-smoke.sh`
  (one line). No `Update.lean`, `KeyMap.lean`, `Commands.lean`, `State.lean`, `View.lean` change.

## Acceptance (on this branch after the C4 merge)

- `lake build --wfail`: Build completed successfully (326 jobs)
- `lake exe ideil-test`: unit: 1071 passed, 0 failed
- `lake exe ideil-gui-test`: gui stub: 843 passed, 0 failed (W5: about 60 checks in `LeanTests/ThemeDesignerMouse.lean`)
- `lake exe ideil-engine-test`: engine-unit: 269 passed, 0 failed
- `bash scripts/purity-check.sh`: PASS
- `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test: nothing written under HOME (exit 0)
- pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`): Ran 183 tests, OK (new `86_theme_mouse`;
  `72_theme_editor` unchanged and green)
- `bash scripts/gui-smoke.sh`: PASS (incl. `r9` = `tests/gui/theme_mouse.txt`, 8 shots, read)
- `bash scripts/gui-regress.sh`: PASS; `tests/gui/f4_theme.txt` (not in any script) run by hand: exit 0,
  shots read
- `bash scripts/bundle-app.sh --test`: bundle-app: OK

## Real-input check (dist/IDEIL.app, `open -n`, pid pinned, IDEIL_CONFIG/RECENT/THEME/SESSION=off, `/tmp/w5real/theme_sample.lean`)

- View > Color Theme Editor; real wheel ×3 over the list: first row `editor.text` → `editor.findCurrentBg`.
- Click on `token.keyword`'s row, `[fg…]` → picker; wheel ×2 on the hue strip (+30°); `▸` of B → 215;
  `[Cancel]` → `#569CD6` back; `[fg…]`, hue cell 8, `[OK]` → `#56D656` kept; `[fg…]`, `[Default]` →
  `· default`; click on the sample's `sorry` → `token.sorry — from the sample`, row selected.
- Hand pointer (captured with `screencapture -C`) over the sample's `sorry` and over a slot row.
- Window 800×450 pt (100×~20 cells): `token.char`'s picker is the 13-row compact box with the flags
  row and `[✓][✗]`; `[I]talic` then `✓` → `·I··` kept.
- App killed afterwards; nothing under `~/Documents` or `~/.config/ideil/` touched.
