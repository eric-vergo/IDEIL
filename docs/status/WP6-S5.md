# WP6-S5 status: incremental blueprint build (fork `eric-vergo/verso-blueprint` + IDEiL)

2026-11-11, Opus agent (no subagent used). Design, profile and the full timing table:
`docs/decisions/WP6-S5-incremental.md`. Nothing pushed to `upstream`, no PR or issue opened.

## Outcome

A one-chapter prose edit now rebuilds in **2.2–2.4 s** on Rokicki and Noperthedron (before:
27–34 s / 18.5–18.7 s) through a resident build session, from the second edit of a chapter in a
session or when the chapter was prepared (IDEiL prepares the chapter that is the active document);
an unprepared first edit of a chapter takes 8.3 s (its environment is imported then). The output is
byte-identical to a full `vbp build`. A Lean edit is as fast as the one-shot build (which itself got
7–15 s faster on Rokicki from the shared analysis cache). The unchanged open is unchanged: `fresh`
in 0–1 ms, no `vbp`.

## Fork (`/Users/eric/Github/verso-blueprint`, worktree `.worktrees/incremental-build`)

| Branch | Head | Content |
|---|---|---|
| `feat/incremental-build` (off `sbs` `9971dcf8`) | `59b136bf` | `e8b0919f` perf: shared inspection cache; `796a41c3` refactor: render model capture / state reconstruction; `6e4bbc92` feat: `vbp build --resident`; `59b136bf` perf: prepare no-op for kept chapters |
| **`sbs`** | **`9624b32a`** | `--no-ff` merge of the above (tree = the branch's) |

Both pushed to `origin`. Files: `SorryAnalysis.lean`, `ProvedStatus.lean`, `RenderModel.lean`,
`Environment.lean`, `Resident.lean` (new: substitution hook), `PreviewManifest.lean` (hook calls),
`VbpResident.lean` (new: the session), `VbpMain.lean` (`--resident`), `doc/MANUAL.md` "Resident
builds", `tests/VersoBlueprintTests/ResidentBuild.lean` (new), `lakefile.lean` (test root).

| Fork check (branch, before the last 3-line commit unless said) | Result |
|---|---|
| `scripts/lean-low-priority lake build` | exit 0 |
| `scripts/lean-low-priority lake test` | exit 0 (incl. `ResidentBuild`: substitution, plan, requests, chapters, cache equivalence) |
| `./scripts/generate-test-blueprints.sh` | exit 0 |
| `./scripts/validate-test-blueprints.sh` | panel regression OK; browser **6 failed, 92 passed, 94 skipped** = baseline, same six (slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped uses alignment) |
| `lake build vbp` on `59b136bf` | exit 0; used by every "after" measurement and the GUI runs |
| byte identity | `diff -r` of the session's site after chapter-path rebuilds vs a full `vbp build` of the same sources: empty, Rokicki and Noperthedron |

## IDEiL (`wt-s5`, worktree `/Users/eric/Github/IDEIL-wt-s5`)

Commits `59fc64c` (client, detection, bridge call, tests, decision), `b456105` (pty test, fake
toolchain, FEATURES rows), `711dd6a` (merge main `0305ce8`), `131808f` (prepare hint), `f238a1b`
(hint after each build; GUI flow scripts), + this file.

- `Ideil/Project/Build.lean`: `startBlueprint` (resident request or one-shot), `startResidentBuild`,
  the session (one at a time; started on first build; `build` / `build --full` on stdin; a `Run`
  per request ending at its `done` line; restart / crash / cancel → a new session next time),
  `prepareResident`; `vbp resident:` lines dimmed as progress.
- `Ideil/Project/BlueprintCache.lean`: `vbpHasOption` (checkout, manifest path packages and
  `.lake/package-overrides.json`), `residentAvailable` (+ `IDEIL_BLUEPRINT_RESIDENT=off`);
  `generatorFlags` uses the same lookup. The fingerprint and record are unchanged (`--resident` is
  not a flag of the fingerprint: same output).
- `Ideil/UI/EngineBridge.lean` (outside the plan's file list, 3 + 5 lines): the build call and the
  trace (`mode one-shot | resident | resident (new session)`), the `prepare` arm.
- `Ideil/UI/State.lean` (`BlueprintOp.prepare`, one constructor), `BlueprintFresh.lean`
  (`BpAuto.preparedPath`), `RunBlueprintFresh.lean` (`bpPrepareHint`, reset at build end).
- Fallback: an unmodified (upstream) verso-blueprint has no `--resident` → one-shot as before
  (test_b1 / test_b8 / test_f12 unchanged and passing).

## Acceptance (worktree after merging main `0305ce8`)

| Check | Result |
|---|---|
| `scripts/qa.sh` (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | **QA PASS (full, 568 s)**: build, unit 1076, gui stub 2588 (+22 `R6S5Resident`), gui-test-home, purity, brand-selftest, brand, engine-unit 303, abbrev-sync, theme-sync, feature-coverage PASS (82 env vars), pty Ran 225 OK (+1 `test_s5.py`) |
| `scripts/home-leak-check.sh` × ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME ×3 |
| `scripts/purity-check.sh` | PASS |
| `scripts/gui-smoke.sh` (GUI lock, 04:16–04:32) | **PASS** (all flows incl. `t1b_fresh_flow`, `blueprint_build_mouse`) |
| `scripts/gui-regress.sh` (same lock hold) | **PASS** (goldens 0 px) |
| engine suite, bundle / mac-menu / mac-smoke | not run: not an engine, menu or bundle package (PLAN-6 common acceptance) |

## Real projects

APFS clones `/tmp/s5-rok`, `/tmp/s5-noper` of `/tmp/rok5`, `/tmp/noper5`; verso bumped to `sbs`
`bcdd9406` in the clones (Rokicki's lakefile got the plan's three `[[require]]` tables);
VersoBlueprint through `.lake/package-overrides.json` to copies `/tmp/s5-vbp`, `/tmp/s5-vbp-noper` of
the fork worktree (one per clone, so they never share a build directory). Timing table: decision
file "Outcome".

| Measurement | Result |
|---|---|
| before / after, 3 runs each (fork CLI) | decision file "Outcome" table |
| byte identity after chapter-path rebuilds | `diff -r` empty, both projects |
| unchanged open (`ideil --blueprint-status`, warm cache) | `fresh` in 0 ms (Rokicki, 20 files, 0 read) / 1 ms (Noperthedron, 67 files), no `vbp`; first adoption 7 / 33 ms |
| failing chapter edit (unknown directive) | `exit=1 mode=chapters`, Lean's errors printed; reverting it: `mode=unchanged` 0.9 s |
| session memory (Rokicki, generator + one chapter env) | 6.5 GB physical footprint (`vmmap`) |

**Not run: the in-app end-to-end flow** (save in the editor → background rebuild → page reload) on
the real projects. Scripts `docs/qa/round7/s5/s5_real_{rok,noper}.txt` (gui-drive) were written; the
runs got as far as the site open on the chapter's page (navigation, `check fresh (adopted)` in
5–9 ms) but opening the chapter through Go to File… did not reach the editor in the scripted app
(the tab stayed `Welcome` / the web page), and before that was solved the GUI lock was taken by the
QA-1 real-input pass (`IDEIL-wt-qa1`, from 04:43), which runs solo; I stopped waiting. The scripts
are unvalidated. What is covered: the fake-toolchain session in the terminal (`test_s5.py`), the
stub checks, and the reload path itself, which is unchanged (the bridge's page hashes; gui-smoke's
`t1b_fresh_flow`). Expected end-to-end time = the resident rebuild above + the reload (round 5:
reload within ~0.3 s of the build end) + the 2 s save debounce.

## Test projects

`/tmp/rok5`, `/tmp/noper5`: **not modified** (still VersoBlueprint `9971dcf8`, verso `304b8561`).
Not moved to the new `sbs` heads: QA-1 was running on clones of them, disk is at 12 GiB free, and
moving them rebuilds verso, VersoBlueprint and the doc modules in both. My clones (`/tmp/s5-rok`,
`/tmp/s5-noper`) and fork copies (`/tmp/s5-vbp`, `/tmp/s5-vbp-noper`) are deleted. For the move
(overseer, when the slot is free): Rokicki's `lakefile.toml` needs the plan's three `[[require]]`
tables (its manifest was edited by hand, so `lake update` would follow the upstream pin), then
`lake update VersoBlueprint verso subverso && lake build && lake exe vbp build --output _out/site
--reproducible` in each. IDEiL then uses the resident session on them automatically.

## Open

- The in-app flow above (needs a free GUI lock; the quick-open step of the script needs fixing).
- First edit of a chapter not opened in IDEiL (edited elsewhere): 8.3 s. Lowering it means
  importing faster (a header-only snapshot saved per chapter, Lean's `--incr-header-save`, was not
  tried) or keeping more environments (memory).
- A Lean edit is not faster than one-shot: Lake's rebuild dominates; the session re-imports.
- Memory: a session holds several GB; it ends when IDEiL quits or builds another workspace, not on
  idle.
- `EngineBridge.lean` and `State.lean` were touched beyond PLAN-6's S5 file list (a call site, the
  `prepare` arm, one constructor): small, but the overseer should know for the hot-spot table.
- Disk: 12 GiB free at the end (was ~47 at the start; most of the drop is other agents' clones).
