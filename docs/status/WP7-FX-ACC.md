# WP7-FX-ACC: main green for the acceptance

Worktree `/Users/eric/Github/IDEIL-wt-fx-acc`, branch `wt-fx-acc`, from main at `94a73b00`. The record of
acceptance run 1: `/tmp/ideil-accept/run1/result.json`.

## Steps

- [x] 1. Cursor-line outline at `default` (product): `ThemePalette.solidBg`; `drawEditorLine` resolves the line's
      and the gutter's background before making the edges. U10a names its one intended difference; new stub
      check "no cursor-line outline edge is left at default (every preset)".
- [ ] 2. Re-record `tests/th/frame-digests.txt` and `tests/th/screen-digests.txt` on the merged head.
- [x] 3. FAFixes "Ctrl-B clears the sidebar's edge line": looks for the side bar's own edge line.
- [x] 4. SubPoint limits: the far glyph built directly (and the kern back laid out); the capped kern at 100 em.
- [x] 5. walk-check: `ElanToolchain.lean:installedIn`.
- [x] 6. math_masks_mouse: `mouse click @text:Delimiters`.
- [x] 7. Engine scratch lane: `unavailable: <why>` with its reason.
- [x] 8. t1b_bundle_books follows the page-fill behaviour; gui-flow-check requires the refusal and the Run press.
      Bundle run: pending.
- [x] 9. elan-default-check: `NO_PROXY` / `no_proxy` = the loopback names. Gate run: pending.
- [x] 10. accept.sh: SKIPPED rows, verdict counts them; `--selftest`.
- [ ] 11. Load-bound flakes: diagnosis pending.
- [ ] 12. Merge main, gate, digests, checks on the merged head.
