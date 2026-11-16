# FX-SITE: the generated site's kernel replay checks what a theorem reaches

Round 8, batch FX-SITE. Worktree `IDEIL-wt-r8-fxsite`, branch `wt-r8-fxsite`, from main `793102d0`.
Decision record: `docs/decisions/WP8-FX-SITE-replay-what-is-reached.md`.

GATE-LINE

## The fork

`eric-vergo/verso-blueprint`, trunk `v4.35.0`:

- Pull request #14 (`feat/replay-what-is-reached`: `d3547ffb`, `f219c04c`, `1958cfa4`), merged as `0735643f`:
  the replay of what a site's declarations depend on.
- Pull request #15 (`feat/replay-worker-variable`), merged as `d708d33e`:
  `VERSO_BLUEPRINT_KERNEL_REPLAY_WORKER` names the worker of a generator that a launcher loads as a library.
- Pull request #16 (`fix/replay-last-line`), merged as **`9f7cabb5`**, the trunk head: the replay's last
  progress line says why nothing was checked (IDEiL's message line shows the last line).

Run in the fork: `lake build` (1,422 jobs) and `lake test` exit 0 at `1958cfa4` and at the branch heads of #15 and #16;
the browser suite offline at `f219c04c` (146 passed, 6 failed, 146 skipped: the six known failures; the divider
test and the spacing test passed in Chromium); a non-author re-check of both reproductions and seventeen
variations at `f219c04c` (no false "proved"; two wording findings fixed in `1958cfa4`).

## Pins

| Where | VersoBlueprint |
|---|---|
| `generator/lake-manifest.json` | `9f7cabb5826719440e1caf42974af41545f36ce9` |
| `/tmp/rok5`, `/tmp/noper5` (manifest and package) | the same; sites rebuilt offline, replay accepted (59,247 and 34,357 constants) |
| `docs/PLAN-6.md`, `docs/HANDOFF.md` | `9f7cabb5` |

## IDEiL

- `Ideil/Project/CodeSite.lean`: `replayEnv` names the replay's worker (`replayWorkerVar`: the generator as
  IDEiL starts it, the launcher's two paths first) beside the record.
- `Ideil/Project/Build.lean`: `replayRecordEnv`, `replayRecordVar`: a blueprint build IDEiL starts keeps the
  replay's record in IDEiL's blueprint cache (none when that cache is off), not in the user's cache folder.
- `tests/gui/t1b.sh` flow `replay`: six states (`forgeddep` and `namesake` new, from
  `tests/fixtures/replay-states/dependency` and `/namesake`); the no-time state now has no card.
- `LeanTests/SiteGenerator.lean`: two checks of the replay's environment.
- Docs: the decision record; the manual's Marks and Blueprint pages; the packet's `SITES.md`, `VOCABULARY.md`,
  `MATRIX.md`, `OPEN-CHOICES.md`, `HISTORY.md` J8, `QUESTIONS.md` Q14, `README.md`; `docs/FEATURES.md`;
  `docs/HANDOFF.md`; `docs/PLAN-6.md`.

## Measured

In the decision record, "Measured".

## Not verified

NOT-VERIFIED
