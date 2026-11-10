# WP5-B7 status: remove the non-HTML blueprint, verify the viewer on real sites

Branch `wt-b7` (worktree `/Users/eric/Github/IDEIL-wt-b7`, from `82733e3`). Spec: `docs/PLAN-5.md` §B7
(+ the overseer's brief: FEATURES.md after B8, real-site verification, T5-01). Decision:
`docs/decisions/WP5-B7-removal.md`. One Sonnet helper at a time (FEATURES.md rows for B8; pruning the
LeanTests), reviewed.

## Milestones

| # | Milestone | Commit | State |
|---|---|---|---|
| 0 | FEATURES.md: B8's rows, `pending (B8)` filled; feature-coverage green | `59c7366` | done |
| 1 | reader tab + native work queue removed; Ready to Prove; tests, scripts, docs | `f4649aa` | done |
| 2 | T5-01 (BOM) in theme / session / UI config readers | `89d81d9`, `042388d` | done |
| 3 | real-site verification (noper5, rok5); viewer fixes (find bar, stable port, section names, infoview); fixture made faithful | `5ee9f7e` | done |
| 4 | night log (Sonnet) | `99503bb` | done |
| 5 | merge of main `1bc6af5` (V1), FEATURES rows `IDEIL_PX_CHROME` / `IDEIL_CODICONS`; acceptance on the merged state | `a43aa29` + this file | done |

## Lines removed

Milestone 1 alone: `Ideil/` + `IdeilGui/` +204 −2485 (net −2281); `LeanTests/`, `tests/`, `scripts/` +210 −814.
Whole package (`82733e3..5ee9f7e`): `Ideil/` + `IdeilGui/` + `c/` +285 −2494 (net −2209, including the new find bar
and manifest module); tests/scripts +244 −822; all files +731 −3364.

## Acceptance (tails), on the merged state `a43aa29` (main `1bc6af5` + wt-b7), GUI suites under `/tmp/ideil-gui.lock`

| Check | Result |
|---|---|
| `lake build --wfail` (+ ideil-test, ideil-gui-test, ideil-engine-test, ideil-gui, ideil-features) | Build completed successfully |
| `scripts/qa.sh` (full) | QA PASS (509 s): unit 1073, gui stub 1824, engine-unit 303, feature-coverage ok (575 rows), pty `Ran 215 tests … OK` |
| `tests/engine/run.sh` | engine tests: 292 passed, 0 failed |
| `scripts/home-leak-check.sh` × ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME ×3 |
| `scripts/gui-smoke.sh` | PASS |
| `scripts/gui-regress.sh` | PASS (idle CPU PASS) |
| `scripts/bundle-app.sh --test` | OK |
| `scripts/mac-menu-check.sh` | PASS |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS (every row) |
| B7 grep `BlueprintPage\|Html.parse\|workQueue` in Ideil IdeilGui LeanTests | empty |

Before the merge (`99503bb`) the same suites were green too (gui stub 1792; one engine-unit QA6-102 failure
in the first qa run, under load with a GUI and two engines of mine running, passed in every later run).

## Real input (M2 Ultra, `scripts/mac-drive.sh`, isolated env; sites rebuilt in place with `lake exe vbp build --output _out/site` on `sbs` 2e8337b9, both had `data-lean-decls`; GUI runs on APFS clones `/tmp/b7-noper`, `/tmp/b7-rok`)

| Step | Result | Shot (`docs/qa/round6/viewer/`) |
|---|---|---|
| Noperthedron: Blueprint ▸ Open | web tab, served in process, dark (system) | `noper-home-dark.png` |
| Blueprint ▸ Ready to Prove | the fork's page (`Ready-to-Prove/`, Theorem 9.3.2 ready) in the tab | `noper-ready-to-prove-dark.png` |
| a node's `open in editor` (`lean:decl/Cayley.kpt`) | `Cayley/Soundness/KSem.lean` Ln 37 `noncomputable def kpt` | |
| Reveal in Blueprint, cursor in `def Bad` (KSem.lean:47) | Chapter 6, Definition 6.1.2 highlighted, through `data-lean-decls` (the site has anchors, so `findNode` never reads the manifest; `B7Ready` checks the same on `/tmp/noper5`) | `noper-reveal-bad-dark.png` |
| the page's light / dark switch | light; kept across pages; after the stable-port fix kept across an app restart (before: lost, new origin) | `noper-chapter6-light.png` |
| split (Move Tab to Other Group), `open in editor` in the right group | the page narrow on the right; KSem.lean Ln 37 opens in the left group | `noper-split-light.png`, `noper-split-jump-light.png` |
| ⧉ Detach, then the window's Dock | own window with ◀ ▶ ⟳ Lean Dock, same page; docked back as a tab | `noper-detached-window.png` |
| Cmd-F in the page | before: nothing; after the fix: find bar, "2 of 3", marks, Esc clears | `noper-find-in-page-dark.png` |
| Rokicki: Reveal in Blueprint on `norm_sum_chi4_le` (inside `section Bounded`) | before: "not in the blueprint" (section in the name); after: Lemma 6.2.1 on the sub-page "The bounded case" | `rok-reveal-dark.png` |
| Rokicki: `open in editor` on Lemma 6.2.2 | CharacterSums.lean Ln 140 | |
| Rokicki: Ready to Prove | the page ("Nothing is ready to formalize.") | `rok-ready-to-prove-dark.png` |
| terminal `ideil` (pty, `IDEIL_VIEWER=on`, real `ideil-gui`) on the Rokicki copy: Blueprint: Ready to Prove | viewer window at `/Ready-to-Prove/` after 0.34 s; chapter 6 → `open in editor` → the terminal shows CharacterSums.lean Ln 60 `theorem tendsto_exp_re_of_exp_eq_LFunction`; the viewer ends with the terminal | `rok-terminal-viewer-ready.png` |

## Forked-site findings (not fixed here: the forks are read-only for B7)

1. **Nodes without Lean declarations are not in the side-by-side card.** Noperthedron `thm:main`
   (Theorem 9.3.2, `The-case-analysis-and-the-main-theorem/`) renders with the plain theme classes
   (`bp_wrapper … theorem-style-plain bp_style_plain`, no `bp_sbs_*` wrapper): the heading spreads
   "Theorem" and "9.3.2." across the row, the status glyph `○` sits alone on the next line, `uses 3 /
   used by 0` and the `X L∃∀N` chip sit in a cramped row, and the proof facet is a separate
   `<details class="bp_wrapper bp_kind_proof_wrapper …">` whose summary reads "Proof for Theorem 9.3.2"
   with "uses 0" under it, outside the card, instead of the folded `Proof [show]` row. Same at 1300 px
   and at 420 px (in-app split). Expected: the same card as formalized nodes, Lean column empty or
   hidden.
2. **Light theme: "Status legend ▸" at the sidebar's foot is nearly invisible** (light grey on the
   slate sidebar), Noperthedron chapter pages, light mode.
3. (Note, not a defect) the sites emit only `lean:decl/…` jump links; `lean:source/…` is accepted by
   IDEIL but no page uses it.

## Open notes

- The real-input checks typed into whatever window had the keys when IDEIL's was not key: "rupert"
  (the find-bar test, ~23:40) landed in V1's gui-smoke window. Since the overseer's GUI-input lock, every
  GUI run here took `/tmp/ideil-gui.lock`.
- Opening a file inside Noperthedron's submodule makes `Noperthedron/` the workspace (its own
  `lakefile.toml`); the engine's Lake then fetched packages into `/tmp/noper5/Noperthedron/.lake/packages`
  (removed again; the GUI checks ran on APFS clones). Opening the root folder avoids it.
- A long `Opening http://…` message wraps over three rows of the message line (V1's area).
- Not automated: the find bar (real input only; WKWebView pages cannot be typed into by `gui-drive.sh`).
