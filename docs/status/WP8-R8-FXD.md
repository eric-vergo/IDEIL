# R8-FXD: fixes from the fork review, slide fonts out of the bundle (round 8)

Seat O2. Fork work in `eric-vergo/verso-blueprint` and `eric-vergo/subverso`, pushed to `origin` only;
nothing pushed to an `upstream` remote, nothing opened or commented upstream, no pull request merged.
The verso fork was not touched.

## Fork heads and pins

| Fork | Branch | Head | Pushed |
|---|---|---|---|
| verso-blueprint | `sbs` | `cd3f3c51` | `origin` (with `fix/side-by-side-runs`, `fix/vendored-licences`, `docs/build-notes`) |
| subverso | `sbs-main` | `490be6a` | `origin` (pull request eric-vergo/subverso#1 follows it) |

IDEiL's VersoBlueprint pin: `5aee6b0d` → `cd3f3c51` in `generator/lake-manifest.json`, `/tmp/rok5` and
`/tmp/noper5` (fetched from the local clone, the manifest's `rev` set, no `lake update`), `docs/PLAN-6.md`,
`docs/HANDOFF.md`, `docs/research/round8/FORK-INVENTORY.md`. verso and subverso pins unchanged
(`ea2e2ab3`, `7202fb62`). The pull request eric-vergo/verso-blueprint#1 describes head `cd3f3c51` (155
commits, 27 branches).

## Findings

| Id | Fixed | Test (fails without the fix) |
|---|---|---|
| P2-1 other styles: nodes of a run touch | the stacked styles space the nodes by `--bp-sbs-node-gap` | browser `test_nodes_of_a_run_are_spaced_in_every_style` (default, sbs, blueprint, modern, bold) |
| P2-2 vendored licences missing from sites | the five `LICENSE*` files written next to the scripts (`PreviewManifest.vendoredLicenseFiles`; one writer for blueprint and code-site; the Lake input tracks them) | browser `test_blueprint_site_ships_vendored_licences`, `test_code_site_ships_vendored_licences` (byte-equal to `static-web/vendor`); the side-by-side fixture now starts from an empty folder, so a stale file cannot pass it |
| P3-1 malformed fragment stops the page script | `decodeURIComponent` caught, the raw fragment used | browser `test_malformed_fragment_leaves_the_page_script_running` |
| P3-2 a block that renders nothing splits a run | runs are grouped from one Blueprint block to the next; whether a block between them ends the run is decided on its rendered output (`renderRun`); `transparentBlockNames` gone | Lean `BlueprintSideBySide`: a hidden `tex` block between two nodes leaves one run; `renderRun` drops empty and whitespace-only parts |
| P3-3 Lean partner's `aria-expanded` | set by `setOpen` for every toggle it changes, and by the toggle listener | browser `test_one_toggle_opens_prose_and_lean_proofs` (the hidden Lean summary says true, then false). Whether `aria-expanded` on a native `<summary>` is redundant: no specification text is available offline (no axe-core or ARIA-in-HTML copy on the machine); left as it is |
| P3-4 print: padding doubled, target tint | print rules of the same weight as the screen rules: no run padding, one 1rem margin, no tint | browser `test_print_spaces_nodes_once_and_drops_the_target_tint` |
| P3-5 layouts per toggle | measured, then batched (three read passes for a node's whole group) | numbers below |
| P3-6 `partial def`, nested `.concat` | `flattenInto`, `prepareBlock`/`groupBlocks` (mutual, well-founded on `sizeOf`), `groupRuns` total; concatenations flattened and searched at any depth | Lean `BlueprintSideBySide`: nested concatenations with a container inside |
| P3-7 lakefile comment | says the lookup is on the branch `feat/declaration-source` of the fork, not in an upstream release | (text) |
| P3-8 stale texts | pull request description; `FORK-INVENTORY.md` pin line | (text) |
| fresh-worktree build failure | cause found (below); documented in the fork's `AGENTS.md` | reproduced with a planted edit (below) |
| S-1 | `namespacedDefinitionSites` uses `toolchainVersion?` | subverso build and internal tests on 4.36-rc2 |
| S-2 | `Module.declSourceAt?` returns `Option` (`items[index]?`) | `InternalTests.lean`: an index past the last item gives `none`, the defining item's index gives it |
| P2-3 node-view flow passes wrongly | the divider's x between the prose column's right edge and the Lean column's left edge, its colour not transparent; each linked press checked in the press's own task (`window.bpFlowLinked`) before any `toggle` event, on the hidden-page path and on the visible path (visibility forced for the press, then hidden again so both proofs settle) | planted faults below |
| R8E1-01 order dependence | see BUGS row; guard `LeanTests.Support.keepState` | below |
| TH18 at its budget's edge | no code change since round 7 closed (`git diff e6564ca2 HEAD -- Ideil IdeilGui c` empty); budget left | figures below |

### P3-5: layouts per linked toggle (Rokicki, `Binary-expansions-of-rational-numbers`, the longest chapter page, 8 linked nodes, 48 presses, Chromium headless, load 3.7–4.4)

| Lean partners k | Layouts per press before | after | Handler time before (median / max) | after |
|---|---|---|---|---|
| 1 | 4 | 2 | 2.20 / 3.40 ms | 2.45 / 4.50 ms |
| 2 | 6–7 | 2 | 3.15 / 6.10 ms | 3.25 / 6.40 ms |
| 4 | 12 | 2 | 2.70 / 2.90 ms | 2.40 / 3.00 ms |

The handler time was small already and did not move measurably; the layouts no longer grow with k.

### The fresh-worktree failure

The fork's wrapper `scripts/with-blueprint-lake-cache` runs Lake with `LAKE_ARTIFACT_CACHE=true` and
`LAKE_RESTORE_ARTIFACTS=false` (upstream's design: artifacts stay in the shared cache, the build folder
keeps no `.olean`). `VersoBlueprintTests.BlueprintComparator` reads the compiled Comparator challenges
from `.lake/build/lib/lean` while it elaborates; when its result is not cached yet (a fresh worktree on
new contents, an edited test) it runs and finds nothing there (12 errors, each `challengeNotBuilt`); once
any run has cached it, every later command passes. Reproduced on a private copy of the cache with a
planted edit: fails with restore off, passes with `LAKE_RESTORE_ARTIFACTS=true`. The other module
families named in the earlier reports (about 37 and about 90 files) were not reproduced; they may have
been the same cause on a partly filled cache. A fix in the test was tried (asking Lake for the
challenges' cached parts with `lake query +M:olean.server`/`olean.private`), but Lake does not answer
those queries for replayed modules in this setting, so the fork documents the working command instead
(`AGENTS.md`): `LAKE_RESTORE_ARTIFACTS=true scripts/lean-low-priority lake test`.

### P2-3: planted faults (headless Chromium, the page hidden as in a hidden instance, the flow's own steps)

pristine PASS; divider at `left: 0` FAIL; divider colour transparent FAIL; click handler's partner link
removed FAIL; the `toggle` fallback alone removed PASS (the press no longer depends on it, which is what
the flow checks). The probe is `/tmp/r8-fxd-probe/probe.py` (scratch).

### R8E1-01

Causes: `SettingsFiles` set the trust mode to none (EngineItemSwitch then saw a restricted folder);
`IdeilGui.masksShown` took an earlier backend's masks as stored on a new backend whose eviction count
matched. Guard: the stub suite registers the trust mode and the settings switches (`kept`), and fails a
unit that leaves one changed (`keepState`), in any order and alone; chosen over a randomised order because
it is deterministic, costs nothing per run and names the unit that leaks. Planted: SettingsFiles' old line
fails alone (`FAIL: unit LeanTests.SettingsFiles.run left the trust mode … changed`); MathCost's new check
fails on the old rule.

### TH18

Alone under the timing lock at load 9.2–9.3 (other seats running), p95 at 2560 × 1440: light background
one preview 3.34 / 3.64 ms, Check f in a scene shown before 3.85 / 4.60 ms (round 7: 2.96 and 2.40 at load
4.1). No product code changed since round 7 closed, so the difference is load, not cost; the budget stays
at 4 ms. Not measured on a quiet machine.

## Part B: slide fonts

`scripts/generator-build.sh` (`slim_slides`) leaves the reveal.js theme fonts Lato, Montserrat, Open Sans,
News Cycle, Quicksand, Ubuntu and League Gothic out of the generator's copy of verso-slides with a sparse
checkout (the checkout stays at its pinned revision and clean; each folder kept empty, so verso-slides'
font list compiles to nothing; no other repository changed). Source Sans Pro, whose licence the bundle
ships, stays. `libideil_vbp.dylib`: 53,762,944 → 52,196,704 bytes (−1,566,240). `scripts/bundle-app.sh`
(`slide_font_problems`, run with the generator check) fails a bundle that holds a font folder of those
names or the start of any of their font files in the library (Z85, as verso-slides compiles them in):
clean on the new library, 98 files reported on the old one, a planted folder reported. League Gothic's
licence file and the fonts' notices left `vendor/licenses`, `mac/Credits.html`, `docs/THIRD-PARTY.md` and
the manual's Licences chapter. Not linking verso-slides at all would need a verso-blueprint without its
`Slides` modules (they import VersoSlides); the smaller change was taken.

## Run

- verso-blueprint at `cd3f3c51` (GNU bash and coreutils first): `lake build` 1,179 jobs exit 0, `lake
  test` exit 0, `lake build vbp` exit 0. Browser suite (Chromium): 134 passed, 6 failed, 134 skipped; the
  six are the known baseline (slides static shell, two graph layout, docstring Markdown, proof-uses
  panel, grouped uses alignment).
- subverso `sbs-main` on Lean 4.36.0-rc2: `lake build`, `lake build subverso-internal-tests
  subverso-tests`, `lake exe subverso-internal-tests` exit 0. The full test driver not run (it needs
  every toolchain of `demo-toolchains`).
- IDEiL: stub suite in one process 5,923 passed, 1 failed (TH18 above its load limit); units
  `MathCost.run`, `EngineItemSwitch.run`, `SettingsFiles.run` alone pass.

## Not verified

- The divider, toggles and print in WebKit other than through IDEiL's node-view flow; print only
  emulated (Chromium's print media), not printed.
- TH18 on a quiet machine.
- The cause of the 37 / 90 missing-file reports beyond the comparator test.
