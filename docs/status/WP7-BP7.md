# WP7-BP7 status: leanblueprint folders recognised, honest build and import messages

Branch `wt-bp7` in `/Users/eric/Github/IDEIL-wt-bp7` (from `97554e9f`). Spec: `docs/PLAN-7.md`
§3.4 BP7 and the task brief. Test copy `/tmp/pnt7-bp7` (APFS copy of `/tmp/pnt7`; delete when
done). Logs `/tmp/bp7-*.log`.

Preconditions BP4, EN5b, EN7, EN9, FE7, TR6: all in `/tmp/ideil-merged/`.

## Plan

1. `Workspace.lean`: a `blueprint/` folder is a Verso blueprint only with `BlueprintMain.lean` /
   `VbpMain.lean` or `VersoBlueprint` in the manifest; leanblueprint's layout is recorded as a
   LaTeX blueprint (`Workspace.latexBlueprint?`, for BP5 too). The bridge mirrors it; Blueprint
   menu messages say so (also in a restricted folder, after the trust prompt); no `lake exe vbp`
   without a Verso blueprint.
2. `Build.lean`: a failing run with no parsed error shows its last error line, not "0 errors".
3. `Setup.lean`: "imports not built" names the first unbuilt module and says `lake build <Module>`
   when the module is outside the default target; early and late (checkFile) paths.
4. Tests (stub/unit), evidence on `/tmp/pnt7-bp7`, docs, gate, main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned (`proofs/.lake/packages/leantex` cloned from
      the main checkout at the pinned `370b7f88`).
