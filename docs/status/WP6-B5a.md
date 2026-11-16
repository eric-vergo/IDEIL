# WP6-B5a status: view-model foundation — one pixel hit path, the frame's layout passed down

Branch `wt-b5a` (worktree `/Users/eric/Github/IDEIL-wt-b5a`), cut from main `1027aa5`; main `fb10f61` (E, purity)
merged before the acceptance run. Briefs: `docs/PLAN-6.md` "B5" and `docs/review/ROUND6-REVIEW.md` §5 (governing). Decision for all of
B5: `docs/decisions/WP6-B5-view-models.md`. New checks: `LeanTests/PixelHitPath.lean` (run by `ideil-gui-test`),
digests `tests/b5/hit-digests.txt`.

## Outcome

- `Ideil/UI/VM/Types.lean` and `Ideil/UI/VM/Hit.lean`: one hit map per frame state (`VM.Hit.Map`). It
  replaces `PxFrame.toCell`'s 19-step `cellAt?` ladder, `PxFrame.actionAt?`, `IdeilGui.cellFrac` and the
  per-event `PxTargets.find?`/`lines` lookups; `Loop`'s `remapMouse`, `pixelAction`, `resolveTargets`,
  `textTargets` and `present` work on the frame's map.
- `Layout.lean` split into `Layout/{Rect,Px,Cells}.lean` (moves; `Layout.lean` re-exports).
- Every pixel painter, hit and target function takes the frame's layout as its last argument
  (`l : Layout := layout s`); `PxFrame.screen`, `PxChrome`, `PxTargets` and the map pass it down; the map
  computes each surface's geometry once (sliders, strips, rows, bars, `geo?`s).
- Semantic targets proven on two surfaces: the frame targets (`PxTargets.FrameTarget`: cards, tiles,
  `split.sash`, status items, formulas) and the title bar (`PxTitle.Target`, `hits`, `layer`: the first
  layer made from a painter's hit rectangles).
- The status items' ranges computed once per frame (`RunChrome.statusRanges`, `statusHitIn`): the named
  targets had recomputed the status text four times per status segment.
- Zero diff: every hit-path answer, named target and composed frame identical over 33 states (below).

## Equivalence test (`R6B5aHit`)

Landed first against the old code (`509d0f5`), digests written there, then the switch (`559a787`,
`69ce350`). 33 scenes: base 1440×900 (two tabs), three tabs with a dirty one, a hovered tab close button,
side bar hidden, panel Problems, terminal panel, infoview, split, split + panel + infoview, find, find +
replace, palette, quick open, context menu, dialog (closing a dirty tab), key reference, hover,
completion, toast, web tab, web tab to the side, image tab, diff tab, Welcome, theme editor, Markdown
preview, search side view, tree inline input, math (inline + display bitmaps, stub renderer), zoom in
(842×2100), zoom out (602×1500) with the panel, minimum window 640×420 with the panel, minimum window
with find + replace. Per scene: every 6th point of the window in both directions plus the corners
(inside and just outside) and centre of every named target — about 30,000 points per 1440×900 scene —
each asked the cell of a press (`strict`), the cell of a drag, the pixel action of a left press, and its
text-cell fraction; then the targets file (`PxTargets.lines`: names, rects, order), a scripted press at
every named target (`resolveTargets`: the events handed to the reducer), and the composed frame
(`render` cells, chrome ops, tiles, images, cursor, decorations). 1.04 million probe lines; the full text
dumps before and after (122 MB, `IDEIL_B5_HIT_DUMP`) are byte-identical, digests identical.

## Frame time

Stub, same state (1440×900 pt, side bar, panel, 300-line file), µs per call, before (`1027aa5`) → after:

| | before | after |
|---|---|---|
| `PxFrame.screen` (composition, cells given) | 100–109 | 72–79 |
| `PxTargets.lines` (targets file, every frame) | 1,038–1,052 | 137 |
| pointer cell (`toCell` → `Map.of` + query) | 32–35 | 20 |
| keystroke frame (update, prepare, `screenOf`, targets, fit) | 4,472–4,508 | 3,428 |
| `render` (cells; untouched) | 2,727–2,817 | 2,822–2,895 |
| `layout` calls per keystroke frame on the present path | 105 | 53 |

`R6B5a stub frame` line of `ideil-gui-test` (split + panel + infoview scene): keystroke 4,887–5,006 →
3,919–4,030 µs, targets 1,249–1,255 → 203–212 µs, composition 3,425–3,502 → 3,565–3,773 µs (render
dominated, within run-to-run spread). `layout` itself costs 1.5 µs: threading it saves ≈ 0.08 ms per
frame; the gain is the status ranges.

Real app (`IDEIL_GUI_TRACE=1`, scripted GUI run: chrome on, engine off, a 572-line Lean file, 40 single-key
`type` steps 120 ms apart, ~500 frames each; the time includes `EndDrawing`'s vsync wait, so every frame is
one 60 Hz interval): before (`1027aa5`) median 16.90 / 16.92 ms, p90 16.97 / 16.99; after median 16.86 /
16.86 ms, p90 16.91 / 16.92 (two runs each, alternated). Idle CPU (`gui-regress`): 20 ms in 10 s (0 %).

## Lines (production: `Ideil/`, `IdeilGui/`, `IdeilNative/`, `IdeilSys/`, the roots)

| | files | lines | code lines |
|---|---|---|---|
| before (`1027aa5`) | 229 | 56,575 | 39,560 |
| after | 234 | 56,886 | 39,686 |

+311 lines, +126 code lines (B1 estimated −80): the two new VM modules (≈ 300 lines with their docs) and the
typed frame targets add more than the ladder, `actionAt?` and `cellFrac` remove; the 19 surface `cellAt?`s
stay until their sub-packages replace them by hit rectangles. Tests +310 / −33 (the new check file and the
call sites moved to the map).

## Acceptance (`84ac6ae`, main `fb10f61` merged)

| Check | Result |
|---|---|
| `scripts/qa.sh` (full, `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | **QA PASS** (584 s): unit 1076/0, gui stub 2898/0, engine-unit 303/0, pty 225 OK, purity, brand, feature coverage, docs, crashdump 0 new |
| check names (`IDEIL_TEST_NAMES=1`, sorted, digits normalised) vs main `1027aa5` | unit and engine identical; gui stub = main + 34 (`R6B5a …`), none lost |
| `R6B5aHit` digests (33 scenes) and full dumps | identical (dumps byte-identical, 122 MB) |
| named targets | identical (in the digests: names, rects, order, per scene) |
| `home-leak-check.sh` × 3 test executables | nothing written under HOME |
| `scripts/gui-smoke.sh` | PASS |
| `scripts/gui-regress.sh` | PASS, goldens 0 px, idle CPU 0 % |
| `scripts/bundle-app.sh --test` | OK |
| `scripts/mac-menu-check.sh dist/IDEiL.app` | PASS |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS (first run) |
| `tests/gui/a4_live_check.sh` | FAIL **on main too** (`1027aa5`, same machine, same hour): every capture "stretched" — the probe assumes a 2× display and this one is 1× (2560×1440). Live frames ran inside AppKit's live resize in both (270 / 271), 35.5 / 35.7 per second, Lean side + compose mean 3.8 / 3.9 ms. Not a regression; not verified as a pass |
| crash dumps (GUI suites) | 0 new |
| `tests/engine/run.sh` | not run (no engine change) |

## Open notes

- The terminal front end's hit test is unchanged (the reducer's cell rules, shared with the GUI after
  the remap); `VM/CellHit.lean` comes with the first cell painter that returns hits (B5b).
- `R6B5aHit` is the zero-diff oracle for B5b–B5i (checklist in the decision, §8); it takes ≈ 7 s.
- `PxTitle.items` now carries `PxTitle.Target` instead of the name string (two test sites adjusted).
- `tests/gui/a4_live_check.sh` demo file is now `Ideil/UI/Layout/Cells.lean` (`Layout.lean` is a 9-line
  re-export).
