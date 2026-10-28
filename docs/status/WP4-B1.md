# WP4-B1 status: blueprint build + serve + build cancel (round 4)

Branch `worktree-agent-a496ad3a9f7c0605b`, merged with `claude/ideil-research-scope-az6yia` at
`7e01fa5` before acceptance. Decision file: `docs/decisions/WP4-B1-blueprint-build.md`.

## Done

- Runner (`Build.lean`, `BuildKind.lean`), detection (`Workspace.blueprint?`), bridge
  (`onBlueprint`, `blueprintPoll`, `displayRun`, quit cleanup, `offHooks`), state
  (`BlueprintState.lean`, `-- B1` blocks), commands (`RunBlueprint.lean`: Build, Build and Serve,
  Stop Server, Open (B2 placeholder), Open in Web View (B3 hook), Open in Browser, Work Queue (B5
  placeholder), Build: Cancel), status item (`§ blueprint [:port]` / ` | blueprint`, clickable),
  Build tab `vbp build: …` summary, dimmed progress lines, `[Cancel]` button (B-common panel button
  row), macOS `Blueprint` menu + View > Cancel Build, `IDEIL_OPEN_URL=off` for tests.
- Tests: `LeanTests/B1Blueprint.lean` (lib `B1Tests`, run by `ideil-gui-test`: 27 checks);
  `tests/scenarios/87_blueprint_build.txt` (fake toolchain; serve → `:8123`, stop, cancel →
  `exit 130` + `cancelled`, `pgrep` shows no orphan); `tests/gui/blueprint_build_mouse.txt` via
  `scripts/gui-blueprint-check.sh` (`r10` in `gui-smoke.sh`); recipe in `tests/scenarios/README.md`.

## Acceptance (merged tree)

ACCEPTANCE_TAILS

## Real-input check (dist/IDEIL.app, `/tmp/rok4`, `open -n` with IDEIL_CONFIG=/tmp/b1/config,
IDEIL_RECENT/THEME/SESSION=off; pid pinned; shots in /tmp/b1/shots, each read)

| step | result |
|---|---|
| launch on `/tmp/rok4` | Welcome tab, status `§ blueprint` (detected: `BlueprintMain.lean`) |
| Blueprint > Build and Serve (00:05:14) | Build tab `vbp build: running`, `[Cancel]` row, lake → `vbp` (the exe was compiled/replayed in ~31 s) → site → `python3 -c import functools, http.server …` grandchild at 00:06:09 |
| URL | message `Blueprint: serving at http://127.0.0.1:8000/`, status `§ blueprint :8000`, summary `vbp build: serving http://127.0.0.1:8000/` |
| Blueprint > Open in Browser | Safari opened `127.0.0.1:8000` with the TOC (7 chapters, Dependency Graph, Summary) |
| Blueprint > Stop Server | `exit 130 … cancelled`, status back to `§ blueprint`; lake / vbp / python pids gone, nothing on :8000 (`pgrep -f http.server` lists only two unrelated servers started 50 and 75 days ago by other projects) |
| Blueprint > Build, `[Cancel]` clicked at 3 s | `vbp build: exit 130 in 3.7 s`, `cancelled`; no `lake exe vbp` / `vbp` / `lean BlueprintMain.lean` left |
| Build and Serve again, Cmd-Q while serving | app exited, no lake / vbp / python3 left |

Build times: first Build and Serve **~55 s** to the Preview URL (the vbp exe already partly built
in the copy; the site generation itself ~25 s); an incremental `Blueprint: Build` **11.4 s**; a
second serve **~14 s**. Output: `_out/site/html-multi` **12 MB, 164 files**.

Notes: a `[Cancel]` click while Safari was frontmost only activated the IDEIL window (macOS first
click), as for any GUI app; with the window active it cancels at once. Safari's tab opened by the
check was left open (it is the user's browser).
