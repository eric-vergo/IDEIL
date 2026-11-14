## RV-PV batch 1: verifier's verdicts (AB1 at 91db8396)

Ran on `/Users/eric/Github/IDEIL-wt-qa` at `91db8396` (the reviewed commit; its `BuildVerify` olean and IR are dated
after the commit). `Ideil/Project/BuildVerify.lean`, `Ideil/Cli.lean`, `Ideil/UI/VerifyBuild.lean` and
`Ideil/Rt/IO.lean` have not changed on main since `91db8396`. Every run: `source scripts/crashpad-off.sh` and
`source scripts/home-isolate.sh` in that copy (scratch HOME `/tmp/ideil-home.4mMPN9`, the real ELAN_HOME), the copy's
`tests/build/verify-build.sh fixture` into `/tmp/rev-rv-pv-ab1/fresh`, an APFS clone `term` with bit 0 of byte 20000
of `term/ideil` flipped (the script's own `term` variant), then the built `.lake/build/bin/ideil --verify-build ARG`
with `IDEIL_CONFIG=off`. One `#eval` of `System.FilePath.parent` with the 4.35.0 toolchain's `lean` called by full
path. No Lake, no elan proxy, no build, no GUI. Nothing was downloaded; no process is left running. Scratch:
`/tmp/rev-rv-pv-ab1*`, `/tmp/rev-rv-pv-*.lean|.sh|.py` (removed at the end). Third parties: nothing to report.

| id | verdict | severity | fix |
|---|---|---|---|
| AB1 | CONFIRMED (ran) | P1 | small |

### AB1: CONFIRMED (ran), P1, small

**Read.**
- `Ideil/Cli.lean:72-81`: `ideil --verify-build A` passes `System.FilePath.mk a` to `BuildVerify.check` unchanged and
  exits `if r.ok then 0 else 1`.
- `Ideil/Project/BuildVerify.lean:516`: the only guard is `isRealDir app` (`Ideil/Rt/IO.lean:226-227`, an `lstat`),
  which accepts `X.app/`, `X.app/.` and `.` alike; nothing strips a trailing separator or a `.` component.
- `:543`: `extraPaths := outputs.extra.map fun (n, _) => (app.parent.getD ".") / n`. Lean 4.35.0's
  `FilePath.parent` is syntactic (cut at the last separator): `#eval` gives `"/x/IDEiL.app/"` -> `"/x/IDEiL.app"`,
  `"/x/IDEiL.app/."` -> `"/x/IDEiL.app"`, `"."` -> `none` (so `"./ideil"`), `"IDEiL.app/"` -> `"IDEiL.app"`.
- `:645-648`: an `lstat` failure of that path sets the group to `.absent`, "`{n}` is not beside the app", and adds no
  problem; `Report.ok` (`Ideil/UI/VerifyBuild.lean:157`) counts problems only. Decision default 4 of
  `docs/decisions/WP7-PV4-verify-this-build.md` makes "absent" intended only for an app with no terminal editor
  beside it, not for an editor that is there.
- The menu command is not affected: `locate` -> `appOf` builds the app path from `IO.appPath` (`:430-450`), never with
  a trailing separator. No test passes such a path (`tests/build/verify-build.sh` `run`, `LeanTests/BuildVerify.lean`
  `checkApp`, `tests/pty/test_verify_build.py`); not recorded in `docs/status/WP7-PV4.md` or `docs/qa/BUGS.md`.

**Ran** (fixture as above, terminal editor beside the app changed).
- `ideil --verify-build /tmp/rev-rv-pv-ab1/term/IDEiL.app`: exit 1, "This build differs from its build manifests:
  1 problem.", `Terminal editor differs`, `ideil (beside the app): changed`.
- `.../term/IDEiL.app/`: exit 0, "This build matches its build manifests.", `Terminal editor absent      ideil is not
  beside the app` (false: it is there), every other group matches, `Signature matches valid`.
- Also exit 0 with the same false line: `.../term/IDEiL.app/.`, `IDEiL.app/` from `term/`, and `.` with the current
  folder inside the app. `IDEiL.app` from `term/` (relative, no slash): exit 1, changed, as it should.
- An unchanged app with a trailing slash reports the terminal editor "absent" instead of "matches".
- The reference, `build-manifest.py check .../term/IDEiL.app/ --extra ideil=...`, exits 1 (it is given the editor's
  path explicitly).

**Severity.** P1 by the brief's definition: a wrong result shown as right. The verifier prints "matches" and exits 0
while a file BUILD-OUTPUTS.json records has changed, and states that the editor is not beside the app. The terminal
editor lies outside the app's signature, so this `extra` entry is the only check that covers it, and the form is
ordinary command-line use (bash's completion of a folder leaves the slash; `APP/.` and `.` hit it too). It is limited
to the printed command with a path argument; the menu command and `ideil --verify-build` without an argument are
correct.

**Fix (narrowest acceptable).** Compute the folder beside the app from a canonical path, once, inside `check` (so the
CLI and any later caller benefit): after the `isRealDir` guard, `let beside := ((← IO.FS.realPath app).parent).getD
"."` and use it at `:543` (`realPath` also handles `X.app/.`, `X.app//` and `.`, which dropping trailing separators
alone does not). Tests: in `tests/build/verify-build.sh`, run the `term` variant also as `"$1/IDEiL.app/"` and
`"$1/IDEiL.app/."` and expect exit 1 with `ideil (beside the app): changed`, and the fresh app with a trailing slash
expects `Terminal editor +matches`; in `LeanTests/BuildVerify.lean` `onApps`, check the fresh app named with a
trailing slash (Terminal editor `.matches`) and a variant with a flipped byte in `ideil` named with a trailing slash
(Terminal editor `.differs`). Both fail on `91db8396`.
