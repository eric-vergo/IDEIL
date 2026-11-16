# WP4-C2 status: Markdown preview tab + hover markdown

Branch `worktree-agent-a942b1222164a0a6a` (from `11fef4d`; main merged at `423e0d2` (W1) and
`8421691` (W3)). Decisions: `docs/decisions/WP4-C2-markdown.md`.

## Acceptance (2026-10-27, macOS, worktree, on the tree merged with main `8421691`)

| Check | Tail |
|---|---|
| `lake build --wfail` | Build completed successfully (318 jobs). |
| `lake exe ideil-test` | unit: 1071 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 690 passed, 0 failed (C2 checks in `LeanTests/MarkdownPreview.lean`) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `scripts/purity-check.sh` | purity-check: PASS |
| `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME (exit 0), all three |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 180 tests … OK (incl. `83_markdown_preview`) |
| `scripts/gui-smoke.sh` | gui-smoke: PASS (… markdown_mouse_preview, markdown_mouse_folded, markdown_mouse_source, markdown_mouse_tabmenu, markdown_mouse) |
| `scripts/gui-regress.sh` | gui-regress: PASS (idle-cpu 0 %) |
| `scripts/bundle-app.sh --test` | bundle-app: OK dist/IDEIL.app |

After the full run, the wide-table change (real-input finding below) was re-checked with
`lake build --wfail`, `ideil-gui-test` (690 passed, the `table` dump updated), `ideil-test`
(1071 passed) and `bundle-app.sh --test` (OK).

The `tests/gui/markdown_mouse.txt` shots (read with the Read tool): the preview of basic.md
(heading lines, emphasis colour, link underline, quote bars, rule, `[image: logo]`); the H1 folded
(`▸`, body hidden); the source tab after `[Edit source]`; the tab menu with `Open Preview` /
`Open Preview to the Side`; the preview again.

## Real-input check (dist/IDEIL.app from `bundle-app.sh --test`)

`open -n dist/IDEIL.app --env IDEIL_CONFIG=off --env IDEIL_RECENT=off --env IDEIL_THEME=off --env
IDEIL_SESSION=off --args /tmp/rok4/README.md`, pid pinned (`IDEIL_PID`), driven with
`scripts/mac-drive.sh`, window shots read with the Read tool:

- Cmd-Shift-V on `README.md` opened `Preview: README.md`: headings with lines under them, the
  `lean` fence highlighted (`noncomputable def`, `theorem` in keyword colour), code spans in the
  string colour, links underlined.
- A click on the `Mathlib` link: message `Opening https://github.com/leanprover-community/mathlib4`,
  Safari opened the page (left open, not touched).
- PgDn twice, a click on the relative link `Verso blueprint` opened `blueprint/README.md`;
  Cmd-Shift-V there opened its preview (breadcrumbs `blueprint › README.md ▸ preview`).
- `RokickiConstant/Defs.lean` (Go to File), line 58, F4 on `Nat.nth`: the hover box shows the
  signature in bold and the Mathlib docstring rendered (`n`, `nth p 0`, `Subtype.orderIsoOfNat`
  in the code colour without backticks), cut with `…` at 8 rows.
- Finding, fixed: the README's `Layout` table is wider than the pane and its padded rows and
  separator wrapped into broken border rows. Now a too-wide table leaves its last column
  unpadded (continuation rows indented to the column) and cuts the separator at the pane width;
  re-checked on `/tmp/rok4/blueprint/README.md` with the rebundled app (View > Markdown: Open
  Preview from the menu bar): the table reads cleanly.
- The app was quit (pid killed after Cmd-Q left it running with no window prompt; its
  `ideil-engine` child killed too); no process of this worktree remains.

## Open issues

See the decision file: "to the side" waits for C4 (two hook lines); no scroll sync; theme
changes re-render a preview only on its next render; nested lists keep bullets.
