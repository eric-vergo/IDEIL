# WP7-BP4 status: a generated blueprint site for any built project

Worktree `../IDEIL-wt-bp4`, branch `wt-bp4` (from `c9475d43`). Fork work: verso-blueprint
`feat/code-site` off `sbs` (`2aabae89`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/code-site` (the fork's `blueprint_harness
create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh`.

Preconditions: BP3, FU1, BP13 in `/tmp/ideil-merged/`.

## Steps

1. Read the brief, AGENT-RULES, PLAN-7, AUTO-BLUEPRINT §3–§8, the BP2/BP3/BP9/BP11/BP13/BP16/TR7
   records. Worktrees created.
2. Decision: the generator lives in the fork (`vbp code-site`, fed with a fork-defined JSON
   schema `verso-blueprint-code-1`); IDEiL converts BP3's data to it and runs the generator. Fork
   commits on `feat/code-site`: `43eb3ed8` (`vbp build --no-stats-page` handed on), `a0ecf295`
   (pure summary), `0dae313c` (graph `initialView`), `ba566623` (plain declaration render),
   `f3cb76a7` (the generator), `98118c2c` (Lean test `BlueprintCodeSite`), `aa53070f` (MANUAL,
   schema). Spike on the copies: Rokicki 87 declarations generated in 4.3 s; PNT 2,866
   declarations (104 built modules, 130 unbuilt).
3. IDEiL: `Ideil/Project/CodeSite.lean` (data in the fork's format, generator lookup, generation,
   record, freshness check), `Ideil/UI/RunCodeSite.lean` (Blueprint: Open / Build / Rebuild
   (force) / Reveal on a project without a Verso blueprint, Open Site Generated from Code
   anywhere, the Lake-build-end check, background regeneration with the banner, reload in place),
   jobs `codeSite` / `codeSiteCheck` / `serveCodeSite` (trust subject: the project), the Verso
   probe on ticks. Stats-chain follow-up (a): `BlueprintCache.statsInputs` / `statsChapter`.
   Tests: `LeanTests/CodeSiteUi.lean` (reducer, shell jobs, record), `B9Fresh` stats-page checks
   (fail on the parent: README and unimported files did not change the fingerprint),
   `WorkspaceTrust` table. `ideil-gui-test`: 4122 passed, 0 failed.
4. Fork: `eac6f4fc` node-view signature rows get their editor link. Fork suites at `eac6f4fc`:
   `lake build`, `lake test` exit 0 (Comparator fixtures rebuilt without the artifact cache);
   `validate-test-blueprints.sh` (root venv copied, `UV_OFFLINE=1`): 6 failed, 106 passed, 108
   skipped, the same six as the baseline. `feat/code-site` merged into `sbs` (`f8a37f71`); pushed
   `feat/code-site` and `sbs` to `origin` only.
5. Copies `/tmp/rok5-bp4`, `/tmp/noper5-bp4` moved to `f8a37f71` (manifest rev edited, commit
   fetched from the local clone, `lake build VersoBlueprint vbp`, `vbp build --reproducible`).
   GUI flow `t1b.sh codesite` (`tests/gui/t1b_web_codesite.txt`, `_restricted.txt`): on an APFS
   clone of each copy, trusted through `IDEIL_TRUST`.
6. Main merged (`55c62b3d`; conflicts in `Cmd.lean`, `AppMsg.lean`, `TrustPolicy.lean`,
   `Jobs.lean` resolved keeping both sides); `lake build --wfail` and every test and product
   executable built.
7. Fork: `30ab9b32` a graph opens on its initial view (the view selector's first option had won:
   Noperthedron's 805-node full graph kept WebKit's page busy). Fork suites again: `lake test`
   exit 0, browser suite 6 failed / 106 passed / 108 skipped, the baseline's six. Merged into
   `sbs` (`3fdb6b90`), pushed `feat/code-site` and `sbs` to `origin` only.
8. **Pins moved**: `/tmp/rok5` and `/tmp/noper5` VersoBlueprint `2aabae89` → `3fdb6b90`
   (copies `/tmp/rok5-bp4`, `/tmp/noper5-bp4` rebuilt at the pin: `lake build VersoBlueprint
   vbp`, `vbp build --reproducible`; their `.lake`, `_out` and `lake-manifest.json` swapped into
   the shared projects in one step at 13:10; `lake build VersoBlueprint vbp` in place is a no-op);
   verso `ea2e2ab3`, subverso `7202fb62` unchanged; the manual pins nothing of verso-blueprint.
   `docs/PLAN-6.md` "Test projects" updated.
9. `t1b.sh codesite` on the shared projects (each an APFS clone, trusted): PASS — Rokicki 20
   expects (Open Site Generated from Code, graph, node view Lean alone, `lean:` jump to
   `CharacterSums.lean` and back, edit + Lake build → banner → regenerated with the new theorem →
   reload) and the restricted case 8; Noperthedron 16; PrimeNumberTheoremAnd 16 (Blueprint: Open,
   no Verso blueprint, 2,866 declarations, module view). Captures `/tmp/bp4-t1b/`.
10. Main merged again (`811e63a6`; `Run.lean`, `TrustPolicy.lean` both sides kept);
    `manual/` and `proofs/` package dirs got the root's `leantex` checkout (a failed fetch had
    left empty clones); rebuilt `--wfail` with every executable; `qa.sh --quick` → QA PASS (quick,
    877 s; `gui-test`, `gui-test-home`, `engine-unit` passed on their retry under load).

## Not run here (for the end batch)

- `bash scripts/accept.sh`; `t1b.sh codesite` is not in the default flow list (it clones and
  builds real projects): an `accept.sh` row is left to the overseer.
- The generated site in Safari or published; a project on another toolchain; a Mathlib-sized
  project.
