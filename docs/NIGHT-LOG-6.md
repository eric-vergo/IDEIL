# Night log, round 6 (resume point)

Plan: `docs/PLAN-6.md` (== `~/.claude/plans/federated-baking-widget.md`, made executable by P0).
Protocol (PLAN-6 "Operating rules"): Fable is the overseer only (no file edits); packages run by Opus agents
(explicit `model: "opus"`) in worktrees (`git worktree add -b wt-<pkg> ../IDEIL-wt-<pkg>`, symlinks
`vendor/lean4lean` and `tests/harness/node_modules`, never added), each may use one Sonnet subagent at a time;
agents commit in their worktree, never push or merge; acceptance on the merged tree, push after every merge;
decision files `docs/decisions/WP6-*.md`, status files `docs/status/WP6-*.md`; QA and fix passes solo; GUI-input
lock `/tmp/ideil-gui.lock`; guarded `scripts/mac-drive.sh` only; the machine is never restarted, shut down,
logged out or put to sleep. Forks: `/Users/eric/Github/{verso,subverso,verso-blueprint}` (`sbs`, push to `origin`
only).

- 2026-11-10 ~20:45  Round 6 plan approved by Eric (federated-baking-widget, round 6). Base `b902b6b`.
  P0 (setup: PLAN-6, HANDOFF pointer, this log) dispatched as Opus in `/Users/eric/Github/IDEIL-wt-p0` (`wt-p0`).
  A1 (logo variants, `scripts/mac-icon.py` only) dispatched as Opus in `/Users/eric/Github/IDEIL-wt-a1` (`wt-a1`).
- 2026-11-10 22:25  P0 done on `wt-p0`: `docs/PLAN-6.md` (per-package specs, B5 split B5a–B5j, C2 split C2a–C2f,
  order, risks), HANDOFF round-6 pointer, this log; `/tmp/rok5`, `/tmp/noper5`, `/tmp/ideil-preflight-mathlib`
  present. Next: A2 (slot A) once A1's slot allows; see PLAN-6 "Order".
- 2026-11-10 23:07  S6 done on `wt-s6` (verso fork): `feat/manual-dark-theme` `4c9108e7`, `fix/find-page-title`
  `6602a5c8`, `sbs` `bcdd9406` pushed to `origin`. verso `lake test` 766/0, browser 118 passed; verso-blueprint on
  the new verso: build/test exit 0, browser 6 failed / 92 passed = baseline; `/tmp/s6-noper` site exit 0. Shots
  `docs/qa/round7/s6/`; status `docs/status/WP6-S6.md`.
- 2026-11-10 23:35  A2 done on `wt-a2` (rebrand to IDEiL; bundle `IDEiL.app`, executable `Contents/MacOS/IDEiL`,
  dmg / volume `IDEiL`; gate `scripts/brand-check.sh` + `brand-allow.txt` as `qa.sh` stages): qa.sh PASS (full,
  535 s; unit 1076, stub 2310, engine-unit 303, pty 222, brand PASS), home-leak clean ×3, gui-smoke PASS, gui-regress
  PASS (goldens v3_0/v3_3/v3_4/v3_5/v3_6 regenerated after two identical runs), bundle-app --test --dmg OK,
  mac-menu-check PASS, mac-smoke PASS; shots `docs/qa/round7/a2/`; `/Applications` not touched. Status
  `docs/status/WP6-A2.md`.
- 2026-11-11 ~00:40  M1 done on `wt-m1` (main `7ce13d1` merged): spike `docs/decisions/WP6-M1-display-map.md`
  (true virtual rows for display math, 11 sites in 8 files), `MathScan` / `TexUnicode` / `DisplayMap`, editor
  sites through the map, setting `mathPreview` (off) + `Lean: Toggle Math Preview` + `IDEIL_MATH_PREVIEW`.
  unit 1076, gui stub 2436 (+126 `R6M1Math`), engine-unit 303, pty Ran 223 OK (+`101_math_tui`), purity,
  home-leak, feature-coverage PASS, gui-smoke PASS (+`m1_math_mouse`), gui-regress PASS (goldens 0 px);
  `brand-check` FAIL on A1/A2 docs only (same on main). Keystroke frame off 1149 µs / on 1249 µs. Status
  `docs/status/WP6-M1.md`.
- 2026-11-11 00:45  A1b done on `wt-a1b` (Eric's pick `c-flip-gold-tuned` shipped as `ideil`): `c2f7ea8` brand gate
  green on the merged tree (allow-list line entries, cherry-pickable), `b357011` icon (`mac/IDEiL.icns` renamed and
  regenerated, `mac/logo.png`, plist / bundle / gate / docs), `ec6c769` Welcome mark (`ChromeOp.image`, mipmapped,
  left of the title; `IDEIL_LOGO`; `R6A1bLogo` 10 checks): qa.sh PASS (full, 549 s; unit 1076, stub 2320,
  engine-unit 303, pty 222, brand PASS), home-leak clean ×3, gui-smoke PASS, gui-regress PASS (golden `v3_0_empty`
  regenerated after two identical runs), bundle-app --test --dmg OK, mac-menu-check PASS, mac-smoke PASS; shots
  `docs/qa/round7/a1b/` (About panel with the new icon, Welcome, Dock sizes); `/Applications` not touched. Status
  `docs/status/WP6-A1b.md`.
