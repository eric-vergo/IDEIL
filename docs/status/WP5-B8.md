# WP5-B8 status: in-app web viewer

Branch `wt-b8` (worktree `/Users/eric/Github/IDEIL-wt-b8`). Spec: `docs/PLAN-5.md` §B8. Decision
files: `docs/decisions/WP5-B8-webview-embed.md` (spike: child view works; host view for the keys),
`docs/decisions/WP5-B8-viewer.md` (shape and deviations). User doc: `docs/MAC-APP.md` "Web tabs and the
blueprint viewer".

## Milestones

| # | Milestone | Commit | State |
|---|---|---|---|
| 0 | night log 18:55–21:00 (Sonnet) | `4bd3dc0` | done |
| 1 | spike + decision file | `d2946b3` | done |
| 2 | web tabs, WebSync, detach/dock, in-process server, jumps, Reveal, viewer mode | `62da007` | done |
| 3 | round-4 web window retired; B8 tests; old tests follow | `f1123df` | done |
| 4 | Build and Serve / Stop Server in process; pty 96 + test_b8; script updates | `a0fc319` | done |
| 5 | gui-smoke `web_tab_mouse.txt` with the snapshot composite; titles; PURITY rows | `f9e8a40` | done |
| 6 | docs; viewer + server stop on quit | `a5a7c0c` | done |
| 7 | acceptance | `b9e6b58` + this file | done (below) |

## Acceptance (tails)

| Check | Result |
|---|---|
| `scripts/qa.sh` (build, unit, gui stub, home-leak gui-test, purity, engine-unit, abbrev, pty) on `f9e8a40` | unit 1073, gui stub 1874 (B8Web 68 checks), engine-unit 303, pty `Ran 211 tests … OK (skipped=4)`, EXIT 0 |
| `lake build --wfail` (+ test exes) on `a5a7c0c` | Build completed successfully |
| `scripts/gui-smoke.sh` (on `a5a7c0c`) | PASS, 116 shots; rB8 `web_tab_mouse.txt`: page white 983/1000 in `web_tab_open.png`, right page 975/1000 in `web_tab_two.png` (hand run); r11/r12/r13 follow the web tab |
| `scripts/gui-regress.sh` | PASS (idle CPU 30 ms in 10 s) |
| `tests/engine/run.sh` | engine tests: 292 passed, 0 failed |
| `scripts/home-leak-check.sh` × ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME ×3 |
| `scripts/bundle-app.sh --test` | OK (document, argv, worker PASS) |
| `scripts/mac-menu-check.sh` | PASS (menus, frontmost, sidebar, save, quit) |
| `scripts/mac-smoke.sh` | 1 FAIL: "TUI 3 s (harness)" (empty screen read at 3 s while the machine was loaded; the same step run alone right after: status bar drawn, `supervised ✓`, alive); every other row PASS incl. gui-smoke, bundle, mathlib-check |

## Real input (M2 Ultra, `mac-drive.sh`, isolated env, `/tmp/b8-fix` = fixture site with the fork's anchors, `/tmp/b8-proj` = Noperthedron copy)

| Step | Result | Shot |
|---|---|---|
| Blueprint ▸ Open (Noperthedron copy) | in-process server, web tab with the site | `/tmp/ideil-b8/t1s.png` |
| Blueprint ▸ Open (fixture) | tab "B8 Fixture Blueprint"; load `show` → `done` 187 ms | `/tmp/ideil-b8/real/r01-open_s.png` |
| click a link in the page | navigates (`nav`/`done`), tab renamed from `document.title` | `r02-chapter_s.png` |
| click the node's `Lean` link (`lean:decl/B8.alpha`) | Alpha.lean opens at Ln 3 | `r03-jump_s.png` |
| Blueprint ▸ Reveal in Blueprint (cursor in `alpha`) | the tab loads `Chapter-One/#thm-alpha` | `r04-reveal_s.png` |
| click a `lean:source/B8/Alpha.lean:7:0` link | Alpha.lean Ln 7 | `r05-source_s.png` |
| click in the page, Cmd-A, Cmd-C | page text on the clipboard (`CHAPTER ONE …`) | |
| Cmd-P with the page focused | Quick Open opens, the page hides, typing goes to the picker | `r06-cmdp_s.png`, `r07-typed_s.png` |
| Cmd-W with the page focused | the web tab closes (`close 1`) | `r08-cmdw_s.png` |
| split (Move Tab to Other Group) | page on the right, editor left | `r09-split_s.png` |
| `Lean` link in the right group | the file opens in the left group, the page stays | `r11-jumpsplit_s.png` |
| `⧉ Detach` (real click) | page (same history) in its own window; the group closes | `r12-detached_s.png`, `r12w_s.png` |
| `Lean` link in the detached window, then its `Dock` button | jump; docked back as a tab with its page | `r14-docked2_s.png` |
| window resize | the view follows (`show 2 … 672 480`) | `r15-resized_s.png` |
| Cmd-Q with the page focused | the app quits | |
| Reveal on the Noperthedron site (no anchors: manifest) | `Cayley.Bad` (KSem.lean:48) → Definition 6.1.2 | `r16-reveal-noper_s.png` |
| terminal `ideil` (pty harness, `IDEIL_VIEWER=on`): Blueprint: Open | viewer window after 0.74 s; click Chapter One, then its `Lean` link → the terminal shows `Alpha.lean Ln 3` | `r17-viewer_s.png`, `r18-viewer_s.png` |
| scripted (gui-smoke `web_tab_mouse.txt`) | two pages side by side in the shot (composite), detach/dock/close in the trace | `/tmp/ideil-b8/smoke/web_tab_two_s.png` |

## Open notes

- The built sites `/tmp/noper5/_out/site` and `/tmp/rok5/_out/site` had no `data-lean-decls` when
  checked (21:40); the fork's anchors were verified on `tests/fixtures/web-site` (hand-written to the
  WP5-S3 contract) and the manifest fallback on the Noperthedron site.
- Not done: page find bar (Cmd-F) is wired to WebKit's text finder but not verified by a test.
