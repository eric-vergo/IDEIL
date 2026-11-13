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
- [x] 1. Detection (`Workspace.lean`: `versoMarker?`, `latexBlueprintAt?`, `LatexBlueprint`,
      `texFiles`); `CodeSite.versoBlueprint` uses the same rule; the bridge mirrors `latex`, and
      `onBlueprint` runs no `lake exe vbp` without a Verso blueprint; RunCodeSite's Build, Rebuild,
      Open, Build and Serve say the leanblueprint message first; the trust prompt names it.
- [x] 2. `Build.lean`: `finishedSummary`, `lastErrorLine?` (the bridge's `buildData` uses them).
- [x] 3. `Setup.lean`: `notBuiltMessage`, `lakeUnbuilt`, `firstUnbuilt?`, `notBuiltFor` in
      `runSetupFile` (early and late paths); new `Ideil/Project/DefaultTarget.lean`.
- [x] 4. Tests: `LeanTests/BlueprintFolders.lean` (from CodeSiteUi, `ideil-gui-test`: 4313/0),
      `LeanTests/NotBuiltImports.lean` (from LakeServerSetup, `ideil-engine-test`: 522/0); the
      stand-in `lake` of LakeReuse can exit 3. On the parent `97554e9f` (throw-away worktree, removed)
      the parent-compatible checks fail: B1 bare `blueprint/`, detection, the bridge ran
      `lake exe vbp` (`error: unknown executable vbp`), the summary `0 errors`, Build and Serve sent
      `.blueprint .build`, the warning `imports not built: run build (F7)`.
- [x] 5. Evidence on `/tmp/pnt7-bp7` (scratch probe executable, not committed; load 26-37):
      Verso none, LaTeX `blueprint/src/web.tex` (3 TeX files); default target 104 modules
      (closure 33 ms); `BP7Scratch.lean` (imports `IEANTN.PrimarySummary`), `IEANTN/FKS2Cor24.lean`,
      `IEANTN/CH2/CH2_part1.lean` each get "… is outside the default target; run lake build …"
      naming their unbuilt direct import; `Wiener.lean` no warning. Hidden GUI runs: Blueprint ▸
      Build shows the leanblueprint message (trusted copy); restricted copy: the trust prompt with
      the two LaTeX lines first, nothing extracted. `/tmp/rok5`, `/tmp/noper5` still Verso.
- [x] 6. Docs: guide (Blueprint, Lean, Troubleshooting), architecture (Project, Sites, Engine),
      FEATURES rows, BUGS QA10-BP7-01..04, decision file.
- [x] 7. Gate (the overseer's light gate, decisions 94-95, replaces `qa.sh --quick`): `lake build
      --wfail` and every test executable; `ideil-gui-test` 4395/0, `ideil-engine-test` 522/0; style,
      brand, purity, layer, local headers, feature coverage, API coverage, trust and toolchain
      suites PASS; the touched manual chapters built. Main `146882ba` merged (BUGS: both blocks
      kept), rebuilt and re-run as above. `/tmp/pnt7-bp7` removed.
