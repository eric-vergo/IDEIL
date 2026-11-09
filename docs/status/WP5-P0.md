# WP5-P0 status: setup (forks, PLAN-5, Noperthedron)

Done 2026-11-09 on branch `wt-p0` (worktree `/Users/eric/Github/IDEIL-wt-p0`, from `6255726`), Opus agent.
Decision file: `docs/decisions/WP5-forks.md`. Plan: `docs/PLAN-5.md`.

## Forks

| Repo | Branch `sbs` at | Pushed to |
|---|---|---|
| verso-blueprint | `4943d33` (= `upstream/v4.35.0`) | `eric-vergo/verso-blueprint` `sbs` |
| verso | `304b856` (= tag `v4.35.0`) | `eric-vergo/verso` `sbs` |
| subverso | `892d6dc` (= tag `verso-v4.35.0`) | `eric-vergo/subverso` `sbs` |

Clones left checked out on `sbs`, clean (untracked `.DS_Store` in subverso and verso-blueprint predates P0).
No push to `upstream`, no PR.

## Require mechanism (verified)

Scratch project (`require subverso/verso/VersoBlueprint` from the forks @ `sbs`, `lake update`, 62 s):
manifest has the three as non-inherited `eric-vergo` entries at `sbs`, the rest inherited. A
`.lake/package-overrides.json` path entry for subverso put `/Users/eric/Github/subverso/.lake/build/lib/lean`
on `LEAN_PATH`. Details: WP5-forks.md.

## Noperthedron (`/tmp/noper5`)

| Step | Command (`~/.elan/bin/lake`) | Result |
|---|---|---|
| clone | `git clone https://github.com/ejgallego/verso-noperthedron /tmp/noper5 && git submodule update --init --recursive` | HEAD `3071cda`; submodules `Noperthedron` `0ec3d16`, `tools/verso-harness` `4c90b3e` |
| toolchain | `lean-toolchain` | `leanprover/lean4:v4.35.0` (root and `Noperthedron/`) |
| pins | `lake-manifest.json` | VersoBlueprint `d3f20dc` (`v4.35.0`), verso `304b856`, subverso `892d6dc`, mathlib `56a0058` (`v4.35.0`) |
| cache | `lake exe cache get` | exit 0, 131 s |
| build | `lake build` | exit 0, 189 s (warnings only: universe linter in VersoBlueprint.Data, module-system notes, docstring notes) |
| site | `lake exe vbp build --output _out/site` | exit 0, 14 s; `_out/site/html-multi/` 22 entries, 16 MB |
| on forks | lakefile: three root requires from `eric-vergo` @ `sbs`; `lake update VersoBlueprint verso subverso` | exit 0, 19 s; manifest: VersoBlueprint `4943d33`, verso `304b856`, subverso `892d6dc`, all `sbs` / `eric-vergo`; mathlib unchanged |
| build on forks | `lake build` / `lake exe vbp build --output _out/site` | exit 0, 72 s / 14 s |
| no-op | `lake build` / `lake exe vbp build --output _out/site` | 3 s / 9 s |

Nothing running detached any more (both scripts finished at 18:51). Logs: `/tmp/noper5-logs/build.log`
(as-is), `/tmp/noper5-logs/sbs.log` (forks); scripts `/tmp/noper5-logs/{build,sbs}.sh`; upstream
`lakefile.lean`/`lake-manifest.json` saved as `/tmp/noper5-logs/*.upstream`. `/tmp/noper5` is now on the
forks (`git status`: `lakefile.lean`, `lake-manifest.json` modified; never pushed).

## Findings for the overseer

- `sbs/<feature>` branch names are impossible next to a branch `sbs` (git ref conflict): feature branches
  are `feat/<slug>` etc. (WP5-forks.md).
- VS Code's 2026 default dark theme is "Dark 2026" (`2026-dark.json`), not "Dark Modern"; PLAN-5 targets
  Dark 2026 and keeps Dark Modern as a preset. To confirm with Eric.
- verso-blueprint has no LICENSE file (headers say Apache-2.0); recorded.
- Plan line references corrected in PLAN-5 (Findings): `c/ideil_gui.c:9,63`, `Raylib.lean:96-104`,
  `State.tabAt` :1041, plus `EngineMain.lean:494-500` (external `--symbols` gate) for O1.
- verso's README asks contributors to discuss plans with the maintainer first: S2 kept generic and small,
  S3 must not depend on it.
