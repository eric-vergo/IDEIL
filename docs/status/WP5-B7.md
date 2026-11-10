# WP5-B7 status: remove the non-HTML blueprint, verify the viewer on real sites

Branch `wt-b7` (worktree `/Users/eric/Github/IDEIL-wt-b7`, from `82733e3`). Spec: `docs/PLAN-5.md` §B7
(+ the overseer's brief: FEATURES.md after B8, real-site verification, T5-01). Decision:
`docs/decisions/WP5-B7-removal.md`. One Sonnet helper at a time (FEATURES.md rows for B8; pruning the
LeanTests), reviewed.

## Milestones

| # | Milestone | Commit | State |
|---|---|---|---|
| 0 | FEATURES.md: B8's rows, `pending (B8)` filled; feature-coverage green | `59c7366` | done |
| 1 | reader tab + native work queue removed; Ready to Prove; tests, scripts, docs | (this commit) | done |
| 2 | T5-01 (BOM) in theme / session / UI config readers | `89d81d9`, `042388d` | done |
| 3 | real-site verification (noper5, rok5); viewer fixes (find bar, stable port, section names, infoview); fixture made faithful | (next commits) | done |
| 4 | acceptance | | |

## Lines removed (milestone 1)

`Ideil/` + `IdeilGui/`: +204 −2485 (net −2281); `LeanTests/`, `tests/`, `scripts/`: +210 −814.

## Acceptance (tails)

(filled at the end)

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
