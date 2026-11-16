# WP6-B3 status: engine client core (round 6)

Branch `wt-b3` (worktree `/Users/eric/Github/IDEIL-wt-b3`), cut from main `1027aa5`; main `fb10f61` (E, purity) merged at `65e4dba`
(no production Lean in it; `docs/PURITY.md`'s External row updated after it, `26ffea0`). Briefs: `docs/PLAN-6.md` "B3", `docs/review/ROUND6-REVIEW.md` §1.22 / §7 "B3".
Decision: `docs/decisions/WP6-B3-client.md` (the core's API, what each adapter keeps and why). New checks:
`LeanTests/EngineClient.lean` (library `R6B3Tests`, run by `ideil-engine-test`).

## Outcome

`Ideil/Engine/Client.lean` is the one request / await / reader / shutdown core: frames (`lspFrame`, `readLspBody`,
`lineFrame`), `Client` (ids, pending table, `await` with a timeout, `failPending`, guarded writes under the write
lock, generations, the stderr tail, the reader's exit epilogue `endOfOutput`, `kill`), `Link` (alive, exit code
from one waiter task, end of stderr), `readLoop`, `stop` (orderly shutdown, bounded waits, the kill last).
`External` and `Supervised` are adapters on it: each keeps its transport, its message handling and its document
state. Wire traffic, ids, timeouts, status strings and the process lifecycle are unchanged (pinned by the fake-child
checks, committed before the port). Also from B1's B3 list: `watchLimit` used by `watchDecide`,
`Ideil/Rt/Proc.lean` (`psSample`, `parseCpuTime`), kind names in `Engine/Types`, `Ideil/Kernel/Types.lean`. Not
done: `EngineMain/Format.lean` (decision file, "Not done").

Commits: `0b6612b` pinning checks (fake children) → `2d4f34b` core + core checks → `5518e1a` Supervised →
`2c0a77e` External → `6be6a85` watchLimit / psSample / kind names / Kernel types → `268f1ad` `readLspBody` without
an `IO.FS` type (purity gate) → `65e4dba` merge of main `fb10f61` → `26ffea0` PURITY row → this status commit.

## Checks added (46, all in `ideil-engine-test`)

- Core against an in-process fake peer (byte pipes whose reads return chosen chunks): the toolchain's LSP frame
  bytes, two frames in one read, a frame split across reads (and one byte per read), UTF-8 lengths, extra header
  lines, a stream ending inside a body, a header without `Content-Length`; ids and generations; a refused request;
  three requests answered in reverse order; a timeout (forgotten, `onTimeout` runs, a late answer unseen); a
  forgotten request; `failPending`; writes to a dead child / a failing write; the 20-line tail; exit reports; a dead
  child (exit code awaited, tail reported, pending requests fail); the exit deadline; the stderr wait; a replaced
  child ends silently; `stop` order (orderly → detach → exit → kill; kill after the exit wait; dead child: kill
  only; no child: nothing); `kill` order.
- Engines against scripted fake children (Python `lean --server` / worker, shell scripts that die): message order
  and ids of a session (External: `initialize 0`, `initialized`, `didOpen`, `waitForDiagnostics 1`, the answer to
  a server request, `plainGoal 2`, `$/cancelRequest`, `shutdown 3`, `exit`; Supervised: `openDoc 1`, `waitIdle 2`,
  `goalsAt 3`, `shutdown 4`, no cancel), progress and diagnostics folded in, labels with the pid, the goal / query
  timeouts, orderly shutdown without a kill, the kill after 2 s for a child that does not exit, dead-child status
  strings (`initialize failed: lean --server exited (exit code 3): boom`, `worker exited (exit code 3): boom`,
  `worker exited: stack overflow (exit code 134)`), a request to a dead child (External waits its timeout,
  Supervised answers at once).

## Lines (production: `Ideil/`, `IdeilGui/`, `Main.lean`, `EngineMain.lean`; code = without comments and blank lines)

| | files | lines | code |
|---|---|---|---|
| before (`1027aa5`) | 227 | 56,544 | 39,692 |
| after (`wt-b3`) | 230 | 56,730 | 39,701 |

| File | lines before → after | code before → after |
|---|---|---|
| `Engine/External.lean` | 530 → 478 | 410 → 347 |
| `Engine/Supervised.lean` | 733 → 669 | 574 → 499 |
| `Engine/Client.lean` (new) | — → 276 | — → 137 |
| `Engine/Types.lean` | 646 → 579 | 333 → 293 |
| `Kernel/Types.lean` (new, moved from `Engine/Types`) | — → 79 | — → 49 |
| `Rt/Proc.lean` (new) | — → 42 | — → 27 |
| `EngineMain.lean` | 697 → 673 | 518 → 496 |
| `UI/EngineBridge.lean` | 1,583 → 1,578 | 1,121 → 1,116 |

Production in all: +3 files, +186 lines, +9 code lines. External + Supervised: −116 lines, −138 code lines; the core adds 137 code lines and its documentation (module
docstring, a docstring per public definition). B1 estimated −150 to −180: the duplication was structure (the same
steps in the same order) more than lines. `LeanTests/EngineClient.lean`: 528 lines.

## CPU (50k-line file, A3's method)

`/tmp/ideil-b3/big/Big50k.lean` (regenerated as A3 describes it: 50 000 lines, 5 000 sections × 8
`theorem tN : N + 0 = N := rfl`), opened alone in `ideil-gui` (isolation env on the command line, a loose file:
the external engine; `IDEIL_ENGINE=supervised` for the other), `top -l 22 -s 1 -pid <gui>` 15 s after the launch,
the last 20 samples (% of one core, GUI process). "base" = `1027aa5` built in a temporary worktree
(`/tmp/ideil-b3/base`); runs interleaved base / B3 under the GUI lock, quit by an in-process press on the red
light (`IDEIL_GUI_INJECT`). Load average 2–5 (other slots building).

| engine | binary | runs | min | max | mean | median | run means |
|---|---|---|---|---|---|---|---|
| external | base | 3 | 4.7 | 7.5 | 5.91 | 5.90 | 5.98 5.49 6.25 |
| external | **B3** (final) | 3 | 4.6 | 7.8 | **6.02** | 5.85 | 5.55 6.29 6.20 |
| supervised | base | 3 | 4.4 | 7.3 | 5.58 | 5.65 | 5.66 5.46 5.62 |
| supervised | **B3** (final) | 3 | 4.6 | 8.4 | **6.06** | 6.00 | 5.53 5.96 6.69 (the last at load 5) |

An earlier set (B3 before `268f1ad`, whose only change is how External hands its stream to `readLspBody`;
Supervised identical): external base 6.31 (3 runs) / B3 7.02 (3 runs; one sample at 59.8 %, median 5.90 vs
6.20), supervised base 6.14 (5 runs) / B3 5.89 (5 runs). Both sets together: external B3 6.52 (6 runs, median 5.90; 6.07 without the
one 59.8 % sample) vs base 6.11 (6 runs, median 6.00); supervised B3 5.96 (8 runs, median 5.95) vs base 5.93
(8 runs, median 5.90). Not worse than A3's figures (external mean 6.1, supervised 6.6); the
differences between base and B3 are within the run-to-run spread (5.2–7.2 between runs of the same binary).
Quit time (red light → process gone): 0.6–1.0 s for both binaries and both engines.

## Check names (`IDEIL_TEST_NAMES=1`, sorted, digits normalised)

Baseline = this worktree at `1027aa5` before any change. `ideil-test` 1076 = 1076 identical, `ideil-gui-test`
2864 = 2864 identical, `ideil-engine-test` 303 → 349: the 303 identical, plus the 46 `engine client: …` checks.

## Acceptance

On the merged tree (`26ffea0`, main `fb10f61` merged); GUI suites under `/tmp/ideil-gui.lock`, each block guarded by
`crashdump-check.sh snapshot` / `compare`.

| Check | Result |
|---|---|
| `lake build --wfail` (default targets + `ideil-test ideil-gui-test ideil-engine-test ideil-gui ideil-features`) | no warnings |
| `scripts/qa.sh` (full) | **QA PASS** (542 s), every stage ok incl. purity (extended gate), theme-sync, docs, crashdump; unit **1076/0**, gui-test **2864/0**, engine-unit **349/0** (303 + 46), pty **225 OK** (4 skipped). (A first full run before the merge failed only `purity`: `Client.readLspBody` was typed on `IO.FS.Stream`; fixed in `268f1ad`.) |
| check names (`IDEIL_TEST_NAMES=1`) | unit and gui-test identical to `1027aa5`; engine-test = `1027aa5` + the 46 `engine client: …` names, none removed |
| `tests/engine/run.sh` | **300 passed, 0 failed** (incl. the guarded `rok` check on an APFS clone of `/tmp/rok5`); with `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`: 301 / 0 |
| pty Mathlib tests (`test_mathlib`, `test_fr4`, `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | 3 + 5 OK |
| `scripts/home-leak-check.sh` (`ideil-gui-test`, `ideil-test`, `ideil-engine-test`) | nothing written under HOME |
| `scripts/gui-smoke.sh` | PASS |
| `scripts/gui-regress.sh` | PASS, goldens 0 px |
| `scripts/bundle-app.sh --test` | OK (`dist/IDEiL.app`, worker PASS) |
| `scripts/mac-menu-check.sh` | PASS (second run; the first: `save` FAIL, see Flakes) |
| `scripts/mac-smoke.sh` | **MAC SMOKE PASS** (second run; the first: gui-smoke step and lights-check FAIL, see Flakes) |
| crash dumps | 0 new in each of the three guarded GUI blocks and in qa.sh |
| real project, supervised (`/tmp/ideil-b3-rok`, APFS clone of `/tmp/rok5`) | `ideil-gui` on `RokickiConstant/Chi4.lean` (isolation env, a step script: wait, shot): status `supervised ✓`, 0 errors / 0 warnings, the outline from the engine (shot `/tmp/ideil-b3/rok-open.png`, not committed); `ideil-engine --engine supervised` on the same clone: `--diags` none (idle in 4.9 s), `--goals 83:3` `⊢ chi4 2 = 0`, `--hover 83:20` `RokickiConstant.chi4_natCast (n : ℕ) : chi4 ↑n = ↑(ZMod.χ₄ ↑n)` |
| real project, external (4.34.1 fixture `tests/fixtures/oldtc`, a copy) | `--engine external --diags Oldtc/Outline.lean`: `lean --server` of 4.34.1, idle, the one expected unused-variable warning; `--symbols` = `Outline.symbols.expected` |
| CPU, 50k-line file | above: not worse than A3 (external 6.0 / supervised 6.1 % mean in the final set) |

## Flakes

- First `mac-smoke` (18:15): its gui-smoke step failed `tests/gui/v6_pages.txt` (`expect chrome ~ Source Control`
  after 3 s) and lights-check failed (`mac-drive: REFUSED: pid … is not the frontmost application`, then the
  AXPress-close dialog step); the first `mac-menu-check` (18:17) failed `save` (keys typed into the wrong place).
  The same `gui-smoke.sh` had passed standalone at 18:02, and both reran clean alone at 18:19 / 18:33. The
  frontmost refusal says another window had the focus; no engine code is involved in these steps.
- The known flakes (`50k first frame`, QA7-311 worker memory, `blueprint_build_mouse`, `t1b_web_noper`) did not
  appear.
- The scratchpad of this session is shared with other agents: summary files with generic names (`gui-summary.txt`)
  were other agents'; B3's GUI logs are under `…/scratchpad/b3gui/`.

## Open notes

- The engines send no SIGTERM (unchanged): shutdown request → 2 s for the answer → (`exit`) → 2 s for the exit →
  SIGKILL if still running. The quit path's SIGTERM pass is `EngineBridge.onQuit`'s (blueprint server, build),
  untouched.
- `EngineBridge.lean`: only the two kind-name definitions changed (to `Engine.*Kind.name`); its structure is B5's.
- Not done: `EngineMain/Format.lean` (B1 "low priority"); needs a library stanza for a module outside `Ideil/`.
- `docs/PURITY.md`: the External row now allows 8 hits (was 9; `readBody` moved to `Client.readLspBody`, which
  names no `IO.FS` type), the overseer's request after E merged.
