# R8-D2: pins on the merged fork trunks; two fork fixes (round 8)

Seat O2, worktree `IDEIL-wt-r8-d2`, branch `wt-r8-d2`. Forks pushed to `origin` only; nothing upstream;
no pull request merged; the verso fork untouched.

## Fork state after the owner's merges (2026-11-15)

| Fork | Trunk | Head | Same tree as `sbs`? |
|---|---|---|---|
| subverso | `main` | `a7c17e56` (merge of `sbs-main`) | no: `main` is upstream `main` (Lean 4.36 line) plus the lookup |
| verso-blueprint | `v4.35.0` | `8f9b8458` (merge of `sbs`) | yes (`cd3f3c51`) |

## The subverso decision

subverso fork `main` (`a7c17e56`) builds with Lean 4.35.0 and its internal tests pass, but Verso
`v4.35.0` (and the fork's `sbs`) do not build against it: upstream subverso added a field to
`Highlighting.Context` that no released Verso fills (`VersoManual/Docstring/DocName.lean`:
"Insufficient number of fields"). Every Verso release up to `v4.36.0-rc2` uses subverso `892d6dc`
(tag `verso-v4.35.0`). So a 4.35 consumer needs a release-line branch: **`release/verso-v4.35.0`**
on the subverso fork, `f53c070f` = `sbs` (`7202fb62`: the tag plus the lookup) plus `490be6a`
(`declSourceAt?` returns `Option`). The test-only commit `fcf17e4` needs a helper only upstream's
later commits add, so it stays on `main`. Built and internal tests passed on 4.35.0, 4.36.0-rc2,
4.34.1, 4.29.0-rc7. Pushed to `origin`.

verso-blueprint: branch `chore/subverso-release-line` (`2ed11f5d`) requires subverso at `f53c070f`;
`lake build`, `LAKE_RESTORE_ARTIFACTS=true scripts/lean-low-priority lake test`, `lake build vbp`
exit 0; browser suite 134 passed, 6 failed (the known six), 134 skipped. Pull request
https://github.com/eric-vergo/verso-blueprint/pull/2 (not merged).

## Part C: the two fork fixes

Branch `fix/label-round-trip` (on top of `chore/subverso-release-line`), pull request
https://github.com/eric-vergo/verso-blueprint/pull/3, merged by the owner with #2 and #4 (build-time math,
seat O3) into `v4.35.0` (head `824254d1`). The branch also carries `d581ad85`, cherry-picked from #4: the
comparator test's cleanup followed a link to the package's build folder and deleted its `.olean` files.

1. **R8-P5-01, dark-on-dark code (diagnosed; no colour change needed).** Verso's highlighting CSS
   gives every token `transition: all 0.25s`, so a colour-scheme change while a page is open fades
   the tokens to the new colours. A hidden instance's web view does not advance animations, so in
   hidden flows the tokens keep the light colour. Evidence in IDEiL's hidden WebKit view (probe
   lines in the figures flow, not committed): 72 of 72 rendered tokens `rgb(0, 0, 0)` after the
   switch, with the token's own `--verso-code-keyword-color` already `#e5e7eb`; not changed by
   literal token variables, by fallback rules, by rules inside the dark blocks, by a full restyle,
   nor by a red `!important` rule (a running transition keeps its start); unrendered tokens take
   the new value; after a reload 0 of 144 low. Chromium: a `CSSTransition` on `color` on each token
   (480 on the fixture page) right after the switch; once it ends every token is readable, and
   fresh loads are readable in both engines (sweep of every page of the Rokicki and PILean sites,
   0 low tokens). The fork gets a browser test of the live switch
   (`test_code_tokens_are_readable_after_the_scheme_changes`, waits for the fade). Not checked in a
   visible window (GUI work stays hidden).
2. **Labels that read back.** A label with `»` (also `«»`, `«quoted»`) made the generator panic
   reading its render model (reproduced: `PANIC at Informal.RenderModel.fromJsonString!`).
   `VersoBlueprint/NameJson.lean`: names are written as `Name.toString` writes them whenever that
   reads back as the same name (unchanged output for every name writable in Lean syntax), else
   escaped (each component in guillemets, `»` doubled); read back from both; text that is neither
   is an error naming it. The instances are scoped to `Informal` with high priority, so the whole
   class is covered: labels, parents, the `Name`-typed label fields of the graph, summary and
   statistics, declaration names. `blueprint_render_model%` checks the model reads back
   (elaboration error otherwise); `RenderModel.fromJsonString?` returns the error. Control
   characters already round-tripped (probed over U+0000-U+001F, U+007F-U+009F, U+2028/9, U+FEFF).
   Test `BlueprintLabelRoundTrip`.

Fork runs at `17d45f54` and, after the cherry-pick, `lake test` again at `d581ad85` (GNU coreutils and bash 5.3 first): `lake build`, `lake test` (with
`LAKE_RESTORE_ARTIFACTS=true`), `lake build vbp` exit 0; browser suite: the six baseline failures
(`test_generated_slides_render_static_shell_and_rewrite_links`,
`test_single_page_custom_graph_clients_use_generated_api_urls`,
`test_graph_remains_interactive_after_variant_switch`,
`test_external_declaration_docstrings_render_markdown`,
`test_proof_uses_multiple_dependencies_loads_panel_previews`,
`test_grouped_statement_and_proof_uses_columns_align`); the new test passes after it was made to
wait for the fade (dark-theme file 7 passed).

## IDEiL pins

| Package | Pin | On a trunk? |
|---|---|---|
| VersoBlueprint | `17d45f54` | on the trunk `v4.35.0` (merged with #3); not its head `824254d1`, see below |
| subverso | `f53c070f` | on `release/verso-v4.35.0`, not on `main` (see above) |
| verso | `ea2e2ab3` (`sbs`) | unchanged; verso held |

Moved in `generator/lake-manifest.json` and `generator/lakefile.lean`, `manual/lake-manifest.json`
and `manual/lakefile.lean` (subverso), `/tmp/rok5` and `/tmp/noper5` (manifests and lakefiles;
packages checked out from the local clones; no `lake update`), and the documents. The generator
built offline (`libideil_vbp.dylib` 52,237,904 bytes).

## The trunk's head `824254d1` (with build-time math, #4): tried, not pinned

The owner merged #2, #3 and #4 into `v4.35.0` (head `824254d1`, with the dependency `leantex` at
IDEiL's own pin `0b90627a`). Pinned on a trial: the generator built offline (61,922,576 bytes) and
both test sites rebuilt with build-time math (Rokicki 451 formulas on 28 pages, Noperthedron 576 on
19; nothing fetched). New hidden flow `staticmath` (`tests/gui/t1b_web_static_math.txt`): on the
Rokicki chapter page the formulas are inline SVG with no script, sized, in the text colour under IDEiL
Light and light under IDEiL Dark, and the content policy refused nothing: PASS (14 expects). But two
existing flows fail at that head: `codesite` (Rokicki, Noperthedron: the node preview's statement has
no KaTeX output) and `policy`'s real-site part (`window.bpTexPreludeTable` undefined on the graph page:
#4 adds the prelude table only from a formula that takes the browser path). So the pins went back to
`17d45f54` (generator, both test projects and sites rebuilt), and the flow `staticmath` skips until a
site has build-time math. The fix belongs to the build-time math change and the graph's node view;
routed to the overseer. Both test projects: `lake build` and
`lake exe vbp build --output _out/site --reproducible` exit 0 with Git limited to local transports.

## Defaults taken, pending the owner's review

1. subverso's 4.35 line is a new long-lived branch `release/verso-v4.35.0` (named after the
   upstream tag it starts from) rather than the fork's `main`, which no released Verso builds with.
2. The test-only commit `fcf17e4` is not on the release line (it needs a helper only upstream's
   later commits add).
3. Lakefiles name the long-lived branches (`release/verso-v4.35.0`, `v4.35.0`); the manifests pin
   the commits.
4. Part C item 1 changes no colours: the cause is a fade that hidden views do not run.

## Gate

`bash scripts/batch-gate.sh --id R8-D2 --targets "ideil ideil-gui ideil-gui-test ideil-test"
--units LeanTests.Library.run,LeanTests.LibraryPointer.run,LeanTests.DocsBooks.run,LeanTests.CodeSiteUi.run,LeanTests.SiteGenerator.run,LeanTests.AutoBlueprintUi.run
--test <terminal scenarios 141_library, 96/97_blueprint, blueprint_create> --test <t1b.sh nodeview stats codesite
policy staticmath books library figures> --frames --manual` on the merged head: **BATCH GATE PASS** (every
step ok, the manual built). Not run (left to the sentinel): auto-blueprint crashdump dmg-build engine-unit
engine-unit-build fuzz fuzz-build gui-<k> gui-timing provenance pty unit unit-timing. The `docs` flow
skips without built books (`.lake/books/site`).
