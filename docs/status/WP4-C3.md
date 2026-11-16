# WP4-C3 status: image viewer

Branch `worktree-agent-a8e9f7c36bb4ba930` (from `7b587e8`). Decisions: `docs/decisions/WP4-C3-image.md`.

## Acceptance (2026-10-27, macOS, worktree)

| Check | Tail |
|---|---|
| `lake build --wfail` | Build completed successfully (280 jobs). |
| `lake build --wfail ideil-test ideil-gui-test ideil-engine-test ideil-gui` | Build completed successfully (336 jobs). |
| `lake exe ideil-test` | unit: 1071 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 452 passed, 0 failed (C3 checks in `LeanTests/ImageViewer.lean`) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `scripts/purity-check.sh` | purity-check: PASS (`c/ideil_gui_image.c` 58, `c/ideil_gui.c` 94, `c/ideil_gui.h` 39) |
| `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME (exit 0), all three |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 175 tests … OK (incl. `81_image_tab`; `F1b_QA4-01_binary_not_opened` updated: images are listed now, an unreadable `pic.png` says `Not opened: pic.png is not a readable image`) |
| `scripts/gui-smoke.sh` | gui-smoke: PASS (shots qa_smoke_palette, qa_smoke, image_mouse_zoom, image_mouse) |
| `scripts/gui-regress.sh` | gui-regress: PASS |
| `scripts/bundle-app.sh --test` | bundle-app: OK dist/IDEIL.app |

The `image_mouse.png` shot (read with the Read tool) shows the a.png tab: toolbar `[Fit] [1:1] [+] [−]  fit`,
the 2 × 3 picture fitted and centred, status `a.png 2×3 PNG 80 B`; `image_mouse_zoom.png` shows `300%`
(1:1, +, +, wheel = 100 → 150 → 200 → 300) with the picture at 300 % of its pixels.

## Real-input check (dist/IDEIL.app from `bundle-app.sh --test`)

`open -n dist/IDEIL.app --env IDEIL_CONFIG=off --env IDEIL_RECENT=off --env IDEIL_THEME=off --env
IDEIL_SESSION=off --args /tmp/c3-real/x.lean` (work dir `/tmp/c3-real` with `shot.png` 2240×1600 and
`b.jpg`), pid pinned (`IDEIL_PID`), driven with `scripts/mac-drive.sh` (plus a CGEvent scroll-wheel JXA
in the scratchpad, since mac-drive has no wheel verb), window shots read with the Read tool:

- Tree click on `shot.png`: an image tab opens (`[2/2] [read-only]`, `engine: – (read-only)`), the
  screenshot drawn fit-to-area and centred, status `shot.png 2240×1600 PNG 246 KB`.
- Cmd-= twice on the image tab: indicator `150%`, the font did not change (on the x.lean tab before,
  the same keys zoomed the font, as intended).
- One wheel notch toward the user over the image: `100%`.
- **JPG**: tree click on `b.jpg` opens the tab with `b.jpg 2×3 JPEG 4 KB`, but the picture area stays
  empty: Homebrew's raylib is built without JPG support. PNG (and GIF/BMP in the design) decode.
- The app (only the pid started here) was closed with `kill`; nothing under `~/Documents` or
  `~/.config/ideil/` was touched; no permission prompt appeared.

## Open

- JPEG pictures are not drawn in the GUI (raylib build); header and status work.
- The mouse script switches to an a.png tab opened from the command line (gui-drive copies only its
  arguments); P1's `GUI_DRIVE_WORK` would let it open from the tree. The tree-open path is covered
  by the real-input check and the `F1b_QA4-01` scenario.
