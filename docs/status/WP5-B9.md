# WP5-B9 status: blueprint freshness

Branch `wt-b9` (worktree `/Users/eric/Github/IDEIL-wt-b9`, from `e4a55b5`). Spec: `docs/PLAN-5.md` §B9 (+ the
overseer's brief: Eric's requirement, the fork-side fix list). Decision: `docs/decisions/WP5-B9-freshness.md`
(fingerprint definition, what is and is not detected, behaviour (a)–(g), measured timings). One Sonnet helper
(the night-log lines), reviewed.

## Milestones

| # | Milestone | Commit | State |
|---|---|---|---|
| 1 | fingerprint, records, verdict (`BlueprintCache`), freshness types, `ideil --blueprint-status` | `fc272bb` | done |
| 2 | reducer + bridge: Open checks, background rebuild, reload keeping the scroll, rebuild on save, Rebuild (force), status item and menu, page scripts (`c/ideil_gui_webeval.m`) | `855c45f` | done |
| 3 | tests: `LeanTests/BlueprintFreshness.lean`, pty `97_blueprint_fresh`, fake lake logs its runs; redraw when a build ends on a tick | `9865ab2` | done |
| 4 | FEATURES rows, gui script `blueprint_fresh_mouse` + gui-smoke block; night log (Sonnet) | `73f0939` | done |
| 5 | decision, MAC-APP / HANDOFF; quiet background panel; banner wording | `e82872d`, `686d369`, `3a704b8` | done |
| 6 | fork fixes (verso-blueprint), real-project checks, acceptance | this file | done (below) |

## Acceptance (tails), on `3a704b8`/`eb8ec0e` (GUI suites under `/tmp/ideil-gui.lock`)

| Check | Result |
|---|---|
| `lake build --wfail` (default targets; + ideil-test, ideil-gui-test, ideil-engine-test, ideil-gui, ideil-features) | Build completed successfully (385 / 509 jobs) |
| `scripts/qa.sh` (full) | QA PASS (590 s): unit 1073, gui stub 1909 (B9Fresh 86 checks; 1910 after `686d369`), engine-unit 303, feature-coverage PASS (582 rows), pty `Ran 216 tests … OK (skipped=4)` (incl. `97_blueprint_fresh`) |
| `tests/engine/run.sh` | engine tests: 292 passed, 0 failed |
| `scripts/home-leak-check.sh` × ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME ×3 |
| `scripts/purity-check.sh` | PASS (`c/ideil_gui_webeval.m` 22 lines, ledger row) |
| `scripts/gui-smoke.sh` | PASS, 120 shots; rB9 `blueprint_fresh_mouse`: banner, keep-reload, restore-scroll in the trace, one `vbp`, second Open fresh |
| `scripts/gui-regress.sh` | PASS |
| `scripts/bundle-app.sh --test` | OK (document, argv, worker PASS) |
| `scripts/mac-menu-check.sh` | PASS |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS (every row) |
| fork `sbs` `bd847a90`: `lake test`; test blueprints + browser | exit 0; panel OK, `6 failed, 89 passed, 91 skipped` = S4 baseline failures, +3 new passing |

## Real projects (M2 Ultra, APFS clones `/tmp/b9-noper`, `/tmp/b9-rok` on fork `sbs` `bd847a90`; isolated env, cache `/tmp/b9-cache`)

Timing table of the five cases (+ touch / unrelated file / no-op): `docs/decisions/WP5-B9-freshness.md` "Measured".

| Check | Result | Evidence |
|---|---|---|
| Noperthedron, site up to date, Blueprint ▸ Open (`ideil-gui`, scripted menu, `IDEIL_WEB_TRACE=1`) | `check fresh in 1 ms: 66 files, 200 stat, 0 read`; page `show` +35 ms, `done` +343 ms after the check; **no `lake`/`vbp` child of the app in 80 samples (0.2 s apart)** | `/tmp/b9-logs/real-noper/{real_open.png,trace.txt,pgrep.txt}` |
| Rokicki, same | `check fresh in 0 ms: 19 files, 64 stat, 0 read`; `done` +343 ms; no child | `/tmp/b9-logs/real-rok/` |
| Rokicki, one chapter's prose edited, Open | at once: home page, status `▤ blueprint :47132 · rebuilding: PartialSums`, banner; `check stale [RokickiBlueprint.PartialSums]`; background `lake exe vbp build --verbose --reproducible` 28 s; `1 pages changed` (the chapter's page; the home page tab stayed, only its banner went: `eval 1 banner-off`) | `/tmp/b9-logs/real-rokstale/{real_stale.png,real_rebuilt.png,trace.txt}` |
| Fake project (gui script `blueprint_fresh_mouse`), stale → rebuild → the changed page reloads | `eval 1 banner-building`, `keep-reload`, `restore-scroll`; second Open `check fresh`, one `vbp` in total | `/tmp/b9-logs/gui1/bp_fresh_*.png` |
| `ideil --blueprint-status` unchanged | 1 ms, 0 files read, both projects | |

## Fork fixes (`/Users/eric/Github/verso-blueprint`, pushed to `origin` only; no PR, nothing to `upstream`)

| # | Finding (B7) | Branch, commit | Fix | Test |
|---|---|---|---|---|
| 1 | `sbs` nodes without Lean declarations rendered plain (heading spread, `○` alone, proof as a separate "Proof for Theorem 9.3.2 / uses 0" block) | `feat/side-by-side-nodes` `0d90f351` | statements without `(lean := …)` get the same card (`bp_sbs bp_sbs_single`, one full-width column); the page script then folds the proof into it | browser `test_node_without_lean_uses_the_card_in_one_column` (fixture `used_proof`: one track, glyph in the title row, `Proof` folded inside, nothing after the card) |
| 2 | light mode: "Status legend ▸" in the sidebar foot 1.45:1 | `feat/sidebar` `d8e32969` | foot summaries always take the sidebar's muted colour (higher specificity than a control's own colour): 4.96:1 on the real Noperthedron page | `test_sidebar_text_contrast` now includes `.bp_sidebar_foot summary`; new `test_adopted_folded_control_keeps_contrast` (light + dark) |
| 3 | sites emit only `lean:decl/`, the contract also named `lean:source/` | `feat/lean-source-anchors` `a9e965e9` | decided: pages emit only `lean:decl/<Name>` (names survive edits after the build, positions do not — and B9 shows stale sites on purpose); positions stay in `data-lean-source`; `LeanSourceAnchor.sourceHref` documented as the helper for viewers / custom generators; MANUAL and module doc say so. IDEIL keeps accepting `lean:source/` | `BlueprintLeanSourceAnchors`: the rendered page has no `lean:source/` |

`sbs` = `bd847a90` (merges of the three). Acceptance on `sbs`: `scripts/lean-low-priority lake test` exit 0 (176 s);
`generate-test-blueprints.sh && validate-test-blueprints.sh`: panel regression OK, browser **6 failed, 89 passed, 91
skipped** — the 6 are S4's baseline (slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped
uses alignment), +3 new tests passing (logs `/tmp/b9-logs/fork-{test,tb}.log`). Both clones rebuilt from pushed `sbs`
(`lake update VersoBlueprint verso subverso` + `vbp build`): Noperthedron 124 s, Rokicki 135 s, exit 0. Shots
(`docs/qa/round6/blueprint/`): `b9-noper-thm-main-{before,after}-light.png` (Theorem 9.3.2),
`b9-noper-legend-{before,after}-light.png` (sidebar foot). Worktree `.worktrees/lean-source-anchors` added (harness).

## Open notes

- Not detected by design: edits inside a git package checkout under `.lake/packages` without a manifest change,
  generator inputs read by path at run time (non-Lean assets), Lake options from another command line; adoption of a
  site built outside IDEIL trusts mtimes (decision file).
- The chapter map is coarse where modules are shared (Noperthedron's `CayleyMatrix.lean` makes all 8 Lean-backed
  chapters stale); reloads use the exact page hashes instead, so only the changed page reloads.
- The terminal `ideil` gets the status item, the stale message and the background rebuild; its viewer window /
  browser is not reloaded (no web tab to script).
- Pre-existing (B1), not changed: if a blueprint build is refused because the build slot runs `lake build`, the
  reducer's optimistic `building` can linger until the next mirror change.
- `--delay-html-*` / `--resume-html-*` investigated, not adopted (no measurable gain; decision file).
- Real projects were edited only in my APFS clones `/tmp/b9-noper`, `/tmp/b9-rok` (restored from `/tmp/{noper5,rok5}`
  after each measurement; their manifests now pin fork `sbs` `bd847a90`); the originals were only read.
