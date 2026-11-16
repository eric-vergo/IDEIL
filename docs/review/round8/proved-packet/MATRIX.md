# The test matrix

Each row is one state, with the sentences it must show, the words it must not show, and a screenshot in
`shots/`. Part 1 is the generated site, part 2 the editor.

**How these were made, for this packet.** Sites were generated or built fresh at the revisions IDEiL pins
(generator VersoBlueprint `10e889c1`, `generator/lake-manifest.json`; Lean 4.35.0), served on 127.0.0.1 and read
in headless Chromium (rendered text, whitespace collapsed; headings that CSS shows in capitals compared without
case). Editor shots come from the test build of the repository at `05e9079d`, as hidden background GUI
instances driven by step scripts, with the real supervised engine and con-leche. The checks were made by a
helper agent that did not write the product code; its scripts are not in the repository. Result of the site
checks: **280 of 280 expectations passed**. Tests run on the same build: `tests/pty/test_verdict_currency.py` (4
of 4), the stub units `LeanTests.VerdictOracle`, `LeanTests.TabCheckStates`, `LeanTests.CheckedWords` (47 checks
passed, 0 failed), `scripts/spawn-check.py --selftest` (pass).

The rows M1 to M5 and M10 are small reconstructed projects (a definition `Cmp.double` / `Demo.double`, lemmas,
a challenge `Comparator/Challenge.lean` stating `Cmp.double_even` with `sorry`, its solution); their counts are
those of the reconstructions. M9 is a reconstruction of the fork's statements fixture.

Everywhere, on every site (checked on all ten):

- E1. Stats shows "This page reports on one build, made with Lean v4.35.0" and "No other toolchain or revision
  was checked."
- E2. Stats has "What this page reports, and what it does not" with the entry "Not checked by any tool"
  (`shots/m1-proved-meaning.png`).
- E3. No page shows "fully proved", "Proved in Lean", "Statement: completed" or "lake comparator is the
  authority" (Stats, front page, graph page).
- E4. No node of a site generated from code is titled with a number.

## Part 1: the generated site

| Row | Site | State | Must show (as seen) | Must not show | Shots |
|---|---|---|---|---|---|
| M1 | `proved` | challenge proved | "Lean statement proved"; "Its node on this site"; "Lean statement, from the challenge"; "Docstring in the challenge (not checked against the Lean statement)"; "Compared by this site's generator from the compiled modules of this build: not rebuilt in a sandbox and not replayed in a kernel, as lake comparator does."; "5 nodes: 3 theorems, 2 definitions"; "Lean complete (…): 3 of 3 theorems, 2 of 2 definitions."; "Informal statements: 1 of 5 nodes has one. No tool has checked any of them against the Lean statements."; node view of `Demo.double_eq` (a real click on the graph): "Lean proof complete: no sorry in it or in what it uses", "Informal statement from the docstring. No tool has checked that this text says the same as the Lean statement.", a link "What this means"; card: "Informal statement from the docstring · not checked against the Lean statement" | a definition called "proved"; the docstring above the Lean statement | `m1-proved-headline.png`, `m1-proved-progress.png`, `m1-proved-nodeview.png`, `m1-proved-card.png`, `m1-proved-meaning.png` |
| M2 | `differs` | the solution's statement differs | "Lean statement differs from the challenge: the statement differs (Cmp.double_even)"; verdict attribute `differs` | "Lean statement proved" as the verdict | `m2-differs-headline.png` |
| M3 | `notbuilt` | the challenge does not compile | "Not compared: The challenge module has not been built." followed by the build's error | a verdict; "Compared by this site's generator"; "The challenge states no theorem." | `m3-notbuilt-headline.png` |
| M4 | `nochallenge` | no challenge | "No headline result: a Comparator challenge (a module that states the main theorems with sorry, and a solution module that proves them) would add one here."; "3 nodes: 2 theorems, 1 definition" | a headline card | `m4-nochallenge-headline.png` |
| M5 | `axiom` | the solution uses a project axiom; a `sorry`; `native_decide`; author's claims | "Same Lean statement as the challenge; the proof rests on an axiom outside Lean's standard three (Cmp.assumed)", verdict `axioms`; "Author's claim", "Proposition 1.4 of Notes on doubling (A. Author; draft 3)", "Attested by R. Reader (a made-up name for this test), 2026-11-15: compared with draft 3", "An attestation is a person's statement, not a check."; band "Author's claims" with "Lemma 1.2 of …" and "Nobody has recorded comparing it with the Lean statement."; "9 nodes: 6 theorems, 3 definitions"; **"5 of 6 theorems, 2 of 3 definitions."** (the two theorems resting on the axiom and on compiled code count as Lean complete); ledger "a sorry of its own" 1, "sorry through a dependency" 0, "axioms beyond Lean's standard three" 2, "the result of compiled code (native_decide)" 1; node views: `Cmp.double_even` "Lean proof without sorry, resting on an axiom outside Lean's standard three (Cmp.assumed)" with the warning mark; `Demo.double_big` "… resting on the result of compiled code (Demo.double_big._native.native_decide.ax_1_1)" with the warning mark; `Demo.double_mono` "Lean code incomplete: a sorry in the proof or in what it uses"; `Cmp.assumed` "Declared without a proof or a body (an axiom or an opaque constant): assumed, not proved" | "Lean statement proved" as the verdict; a check mark on `Cmp.double_even` or `Demo.double_big`; "verified" or a mark beside an attestation | `m5-axiom-headline.png`, `m5-axiom-progress.png`, `m5-axiom-ledger.png`, `m5-axiom-nodeview-warning.png`, `m5-axiom-nodeview-native.png` |
| M6 | the ported example (`OAI.FiniteCongruence`, from OpenAI's release, Apache-2.0), generated from code; an `informal-claims.json` added for the test | proved; no informal statements; an author's claim without attestation | site title "OAI", not "Readme"; "OAI.FiniteCongruence.graph_criterion", "Lean statement proved", "Its node on this site"; "Author's claim", "Theorem 2.2 (restated as Theorem 1.1(i)) of Finite congruence lattices: characterization and undecidability (preprint of September 24, 2026)", "Nobody has recorded comparing it with the Lean statement."; "51 nodes: 32 theorems, 19 definitions"; "32 of 32 theorems, 19 of 19 definitions."; "Informal statements: none. Every node shows its Lean code alone."; "Lean v4.35.0", "mathlib v4.35.0 · 56a0058"; node view (a real click): "Theorem OAI.FiniteCongruence.graph_criterion", "Lean proof complete: …", the claim, axioms `Classical.choice`, `Quot.sound`, `propext` | "Theorem 2.28"; "Readme"; "100% fully proved" | `m6-fc-headline.png`, `m6-fc-headline-dark.png`, `m6-fc-progress.png`, `m6-fc-nodeview.png`, `m6-fc-meaning.png` |
| M7 | the example's blueprint from Create from Code, built offline | a blueprint whose theorems mostly have no statement | "License: Apache-2.0"; the project's headline with "Lean statement proved"; "This site's Theorem 2.28" as a link (this blueprint's own number); "Informal statements: 22 of 51 nodes have one." | "No headline result"; "No license file"; "Statement to be written." on Stats or any chapter page; "fully proved" | `m7-created-headline.png`, `m7-created-progress.png` |
| M8 | Rokicki's constant, a written Verso blueprint, built with VersoBlueprint `10e889c1` | proved; informal statements everywhere | "rho_irrational", "Lean statement proved", "This site's Theorem 7.2"; "58 nodes: 46 theorems, 12 definitions"; "46 of 46 theorems, 12 of 12 definitions."; "Informal statements: 58 of 58 nodes have one. No tool has checked any of them against the Lean statements."; card "Informal statement from the blueprint · not checked against the Lean statement"; node view of the main theorem "Informal statement from the blueprint. No tool has checked that this text says the same as the Lean statement."; the status legend's last sentence "A mark is about the Lean code only. No tool checks that an informal statement says the same as the Lean statement."; graph legend "Lean code without sorry, dependencies too" | "fully proved"; "locally formalized" | `m8-rokicki-headline.png`, `m8-rokicki-progress.png`, `m8-rokicki-card.png` |
| M9 | statements fixture (`demo`, reconstructed) | statements from TeX and a docstring, a hostile statement, a claim with an attestation | card of `Demo.double_eq`: "Informal statement from the project's TeX blueprint · not checked against the Lean statement", then "Author's claim", "Theorem 2.2 of Finite lattices (A. Author; v2)", "Attested by R. Reader, 2026-01-31: compared with v2", in that order | a script element or an event attribute from a statement | `m9-demo-card.png` |
| **M10** | `forged` (added for this packet) | the solution proves `Cmp.double_even` by `False.elim sneaky`, where `sneaky : False` was added by `Lean.addDecl` under `set_option debug.skipKernelTC true` with the value `True.intro` | **as seen**: "Lean statement proved"; "Axioms of the solution's proof: no axioms"; "Lean complete (…): 3 of 3 theorems, 2 of 2 definitions."; the node of `Cmp.double_even` with the check mark and "Lean proof complete: no sorry in it or in what it uses"; the sentence under the card "… not replayed in a kernel, as lake comparator does." | — (this row records what is shown; it is not a pass) | `m10-forged-headline.png`, `m10-forged-nodeview.png` |

On M10, the pinned toolchain's `leanchecker` on the solution module says: "leanchecker found a problem in
Comparator.Solution … while replaying declaration 'sneaky': (kernel) declaration type mismatch, 'sneaky' has type
True but it is expected to have type False" (exit 1). The site says "Lean statement proved" for a theorem whose
proof the kernel rejects. This is what `SITES.md` and `OPEN-CHOICES.md` item 1 discuss; the site's footnote is
true, the badge is not.

The nine shots that `docs/qa/round8/passes/x5/CHECK.md` lists are regenerated from these sites at the same
paths beside that file (`x5_example_headline.png` = M6 headline, `x5_example_progress.png`, `x5_example_meaning.png`,
`x5_example_nodeview.png` now from a real click on the graph, `x5_rokicki_headline.png`, `x5_rokicki_card.png`,
`x5_axiom_headline.png`, `x5_axiom_ledger.png`, `x5_created_headline.png`).

## Part 2: the editor

Test build, supervised engine, re-check con-leche on unless stated; status bar hidden unless stated. Hover texts
are as read from the app.

| Row | State | How produced | Tab mark (GUI / terminal) | Hover, and status items | Shots |
|---|---|---|---|---|---|
| X1 | double tick | a clean file, saved, re-check accepted | `check-all` in the success colour / `K.lean ✓✓` | "No errors or warnings; this saved version was re-checked by a second checker (the re-check on save), which accepted it"; `supervised idle`, `kernel: cpp`, `check: con-leche ✓ 1281 (551 ms)`; gutter `✓✓` beside each theorem, a single success tick beside the definition | `p2-01-checked-hover.png`, `p2-01-checked-gutter.png` |
| X2 | dim tick, unsaved | X1 plus an edit, not saved | dim `check` / `K.lean* ✓` | "No errors or warnings; accepted by Lean's kernel while it was elaborated, not re-checked by a second checker: it has unsaved changes (the re-check runs on save)"; `check: - (unsaved)` | `p2-02-unsaved-edit-hover.png`, `p2-02-unsaved-edit-gutter.png` |
| X3a | dim tick on the forgery, unsaved | the `FORGED` text of `tests/pty/test_verdict_currency.py` typed into a checked file | dim `check` / `K.lean* ✓` | **the same hover as X2, "accepted by Lean's kernel while it was elaborated"**; a dim gutter tick beside `theorem false_holds : False` (open finding J) | `p2-03-forgery-checked-before.png`, `p2-03-forgery-unsaved-hover.png`, `p2-03-forgery-unsaved-gutter.png` |
| X3b | rejected | X3a saved | `error` in the error colour / `K.lean K✗` | "Rejected by the kernel: the verified re-check: type mismatch in theorem sneaky"; `check: rejected: type mismatch in theorem sneaky`; no tick in the gutter | `p2-03-forgery-saved-hover.png`, `p2-03-forgery-saved-gutter.png` |
| X4a | changed while hidden | Replace in Files on a tab that is not shown | `history` / `?` | "Changed since its last check: not checked yet (it is checked when its tab is shown)" | `p2-04-hidden-replaced-hover.png` |
| X4b | import rebuilt outside | `A.lean` changed and rebuilt with the toolchain's `lake` while `B.lean` (which imports it) is hidden | `history` / `?` | "Not confirmed any more: A was rebuilt since this file was checked (it is checked again when its tab is shown)"; once shown, checked again and `✓✓` | `p2-04-import-rebuilt-hover.png`, `p2-04-import-rebuilt-after-show.png` |
| X5 | checking | a file with `#eval (IO.sleep 100000 : IO Unit)` | `sync` / `⟳` | "Checking… (line 2)"; `supervised ⟳ L2`, `check: -` | `p2-05-checking-hover.png`, `p2-05-checking-gutter.png` |
| X6 | stopped | a file whose `#eval` ends the worker (one automatic restart, then stopped) | `circle-slash` in the error colour / `K.lean ✗` | "Not checked: its engine stopped (Lean: Restart Engine)"; `supervised ✗ stale`; messages "engine error: worker exited (exit code 0) (Cmd-R restarts)", "Engine worker stopped and was restarted: …" | `p2-06-stopped-hover.png`, `p2-06-stopped-gutter.png` |
| X7 | restricted | an untrusted folder, Stay restricted | `shield` / `⊘` | "Restricted mode: not checked until the folder is trusted"; banner "Restricted mode: Lean, Lake, Git and the blueprint site are off for proj"; the terminal's first line "IDEiL: … is in restricted mode, so this shell starts in your home folder (a prompt there could run the folder's git settings). To go there: cd '…'" | `p2-07-restricted-hover.png`, `p2-07-restricted-terminal.png` |
| X8 | trust prompt | the first open of an untrusted folder | — | "Trust this folder?", "This folder can run code when IDEiL checks it:", "Lake project: …", "Trust it only if you trust the authors.", "After Trust, IDEiL runs its lakefile and Lean files;", "Lake may run its update hooks and fetch dependencies;", "your commits and stashes run its git hooks.", … | `p2-08-trust-prompt.png` |
| X9 | status bar shown; a file with `sorry` | View: Toggle Status Bar Visibility | `⚠1` on the sorry file | clean file: `supervised idle (pid N)`, `kernel: cpp`, `check: con-leche ✓ 1281 (523 ms)`; sorry file: `check: skipped: the file uses sorry`, gutter `?`, tab hover "No errors, 1 warning" | `p2-09-bar-clean.png`, `p2-09-bar-sorry.png`, `p2-09-tab-sorry-hover.png` |
| X10 | re-check off | `IDEIL_CHECKER=off` | dim `check` / `✓` | "No errors or warnings; accepted by Lean's kernel while it was elaborated, not re-checked by a second checker: the re-check is switched off"; `check: off` | `p2-10-checker-off-hover.png`, `p2-10-checker-off-bar.png` |
| X11 | kernel off | `IDEIL_KERNEL=skip` | `unverified` in the warning colour / `K-` | "No errors or warnings, but not checked by the kernel: the kernel check is switched off"; `kernel: NONE`; **`check: con-leche ✓ 1281` and green double ticks in the gutter** (see `MARKS.md` O-2) | `p2-11-kernel-skip-hover.png`, `p2-11-kernel-skip-bar.png` |

Not produced as a shot: `K⟳` (the kernel's verdict pending is too short to catch in a frame here, as the earlier
QA pass also found); a lasting `?` for an import rebuilt so that the file breaks (the terminal test
`test_changed_import` covers that case: the tab then shows the errors).

Also regenerated for the owner, outside the packet: `docs/qa/round8/art/explorer-drawn-icons.png` (the Explorer
with the drawn file icons, light and dark side by side, from the test build).
