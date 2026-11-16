# Round 8: the independent reviews and QA passes

Every review and QA pass of round 8, with the head it looked at, its verdict and where its fixes landed. They
ran on main beside the batches, by an agent that was not the author, against the real artifact where there was
one (a product bundle, a built site, the libraries' own test runs). A report is the record of what was found at
the head named; the product has changed since, as the fix batches' status files say. Defects have rows in
[`docs/qa/BUGS.md`](../../qa/BUGS.md) under the ids given; security rows of IDEiL's own code are in
[`docs/research/round7/SECURITY.md`](../../research/round7/SECURITY.md).

Where a report is "kept outside the repository", it lives with the overseer's records for the round; its
findings and fixes are summarised here and in the fix batch's status file or the libraries' own repositories.

## Reviews

| Review | What it read | Head | Verdict | Findings | Fixed by | Report |
|---|---|---|---|---|---|---|
| RV-D | The first fork pull requests (subverso#1, verso-blueprint#1) and IDEiL's side of the blueprint polish | IDEiL `b9e0db9d`; fork `sbs` `5aee6b0d` | subverso#1 ready to merge; verso-blueprint#1 ready after fixes; IDEiL with changes | spacing of runs in other page styles (P2); the vendored scripts' licence texts missing from generated sites (P2); the node-view flow blind to a moved divider and a broken partner link (P2); eight P3 | R8-FXD ([`docs/status/WP8-R8-FXD.md`](../../status/WP8-R8-FXD.md)) | kept outside the repository |
| RV-T, RV-P | LeAnTeX and PILean as libraries: untrusted input end to end, escaping, agreement claims, proofs, fonts and licences, the trust features | LeAnTeX `3fdb812`, PILean `50bb8f9` | both sound with changes; LeAnTeX fit to be public on hygiene and licence grounds | LeAnTeX: work not bounded on small inputs (P1), wrong list labels when lists nest (P2); PILean: decoders allocating far past their caps (P1), tool output not escaped (P2); the gallery's craft | FX-T, FX-P, in the libraries' repositories (LeAnTeX `5011577`, PILean `a4da1e0`) | kept outside the repository |
| RV-A | What the IDE had gained in round 8 by then: trust items, buffer and undo rewrite, idle frames, live layer, hidden status bar, slim row, case folding, Create from Code, the image source line, gates and drivers | `b93ca9dc` | sound with changes; the image source line not sound as shipped | F1 an image tab on a FIFO hangs the window (P1); F2 a background mask fill never drawn (P2); F3 a green tab mark for a rejected check (P2); P3 notes | FX-A ([`docs/status/WP8-FX-A.md`](../../status/WP8-FX-A.md)) | [REVIEW-RV-A.md](REVIEW-RV-A.md) |
| Check of R8-T6 | LeAnTeX's TeX-rule math layout, including its fallback without an installed TeX | LeAnTeX `648d738` | the figures confirmed; the fallback did not hold | `lake test` failed on 18 documents without metric files | the same batch (LeAnTeX `0b90627a`) | in the batch report |
| RV-T2 | LeAnTeX since `5011577`, PILean since `a4da1e0`, build-time math (verso-blueprint#4), IDEiL's pin move | LeAnTeX `0b90627a`, PILean `678c204`, IDEiL `c506845b` | LeAnTeX not sound as claimed; PILean sound with changes; IDEiL's part sound | F1 a metric file's ligature program could loop (P1); F2 the notice about Computer Modern measurements in the fixtures was wrong (P1; kept by the owner's decision 123, the notice corrected); F3 a test that tested nothing; F4 the first held-out set had been tuned to once; F5 `\ne` drawn wrong; F6 to F12 | FX-T2 ([`docs/status/WP8-R8-FXT2.md`](../../status/WP8-R8-FXT2.md)), fork pull requests #5 and #6 | kept outside the repository |
| Re-check of R8-X5 | The rewording of what marks mean, on nine built sites | the R8-X5 branch before `054aac59` | 309 of 309 expectations held | none | — | [`docs/qa/round8/passes/x5/`](../../qa/round8/passes/x5/) |
| RV-V | The marks that say a file was checked (FX-QA8) and the trust audit with the hostile project | `86a31729` | verdict currency not sound; trust sound with changes; guide sound with changes | five ways to see a positive mark without a current positive verdict (two P1, three P2); the spawn gate passing with checks removed (P2); detectors that could not fire (P2); guide overclaims (items 12, 13, 15) | FX-V ([`docs/status/WP8-FX-V.md`](../../status/WP8-FX-V.md)); rows R8-RVV-01 to -15; S-33 | [REVIEW-RV-V.md](REVIEW-RV-V.md) |
| Re-check of R8-X10 | `pilean-mathlib`: whether the sine theorem fails when the figure changes | the PILean branch before `df5efb3` | nine prescribed mutations fail the build; one extra mutation built | the theorem did not mention the figure | the same batch (a first conjunct ties the figure's series); the four older core example theorems are a follow-up | in the batch report |
| Review packet | Assembling [`proved-packet/`](proved-packet/README.md) for reviewers who start cold | `21981dfc` | three open contradictions | a generated site said "Lean statement proved" for a forged proof the toolchain's own checker rejects; the dim tick's hover claimed a kernel verdict; with the kernel off the tab, gutter and manual disagreed | see "In progress at the time of writing" below | [`proved-packet/`](proved-packet/README.md) |

Also in the round, not reviews in this sense: the pre-publication checks of PILean and LeAnTeX before they were
made public (both clear: no credentials, machine paths, private dependency or third-party font files); a
non-author attempt to break the remembered trust choices in R8-I6a (three problems found and fixed in that
batch, [`docs/status/WP8-R8-I6a.md`](../../status/WP8-R8-I6a.md)).

The reproductions RV-A names (`RvaDiff.lean`, `fifo_probe.sh`) are not kept here: the differential editor test
is `LeanTests/EditDiff.lean`, the FIFO case is in `LeanTests/UserFileOpen.lean`.

## QA passes

| Pass | Head | Verdict | Defects | Fixed by | Files |
|---|---|---|---|---|---|
| QA-I2 (the resize flicker fix) | `2b533d39` | fixed, with residue | R8-QAI2-01 to -11 (four P2) | R8-I2b, FX-S2, R8-I3 | [PASS-QA-I2.md](../../qa/round8/passes/PASS-QA-I2.md) |
| QA-R8 (the IDE's round-8 additions as a user meets them) | `a97c7dce` | pass with defects | R8-QAR8-01 to -04 (three P2) | FX-QA8 ([`docs/status/WP8-FX-QA8.md`](../../status/WP8-FX-QA8.md)) | [PASS-QA-R8.md](../../qa/round8/passes/PASS-QA-R8.md) |
| X2 (the example from OpenAI's release) | `46a098a3` | pass with defects | R8-X2-01 to -07 (two P1) | R8-X2 (01), R8-X5 (02 to 07) | [PASS-X2-EXAMPLE.md](../../qa/round8/passes/PASS-X2-EXAMPLE.md) |

The sentinel runs on main (`qa.sh --quick`; from run 2 on also the goldens, the terminal suite and, from run 3,
the hidden GUI smoke suite):

| Run | Head | Result | What it found | Fixed by |
|---|---|---|---|---|
| 1 | `b9e0db9d` | QA PASS (two stages on retry) | an order-dependent stub check (R8E1-01); five checks that assumed a 120 Hz display | R8-FXD (R8E1-01), R8-I2 (the 120 Hz checks) |
| 2 | `16be7c69` | QA FAIL | five stale tests or documents left by batches with narrower gates | FX-S2 ([`docs/status/WP8-R8-I5b.md`](../../status/WP8-R8-I5b.md)); the batch gate since runs every fast check of the quick gate |
| 3 | `424976d6` | clean: QA PASS, goldens, terminal suite 335, GUI smoke 97 | nothing | — |
| 4 | main after `32549277` | every stage ok after its repairs | unresolved merge markers in a guide chapter; pictures the owner was pointed to that were not tracked; a decision file out of step; stale flows | the run itself (`05e9079d`): `scripts/merge-marker-check.py`, exceptions to the `.gitignore` rule, the files committed |

## After the reviews: the fix batches, the final acceptance and two reviews before the release

Nothing was in progress when this section was written. FX-V2, FX-V3, FX-ORACLE and FX-REPLAY landed (their
status files under `docs/status/`). Then:

| Run | On | Found | Fixed by |
|---|---|---|---|
| The final acceptance ([`docs/qa/round8/accept/ACCEPT-FINAL.md`](../../qa/round8/accept/ACCEPT-FINAL.md)) | main `c63d67de` | 4 of 25 rows failed; R8-ACC-01 (P1: the engine program on the command line lost the project's options and reported a timeout), R8-ACC-02 to R8-ACC-05 (a stale test, two tools, the kept Reference's stamp) | FX-ACC8 |
| The first review before the release | main `87226e6d` | R8-ACC-06 (P1: a file checked without its project's Lake options could show the double tick in the editor) | FX-ACC8 |
| The second review before the release | main `87226e6d` | R8-ACC-08 (P1: lean4lean's replay of the open file's own declarations shared the double tick) | FX-ACC8 |
| FX-ACC8's own extension of the verdict oracle | its branch | R8-ACC-07 (P2: the gutter kept its tick while the file was checked again) | FX-ACC8 |

Not taken by FX-ACC8, for batches of their own: the reviews' findings on generated sites (a module of the same
name in a dependency; a forgery in a dependency), the rewrite of `spawn-check.py`, the environment variables the
engine program reads directly (`IDEIL_FAULT`, `IDEIL_FAULT_HANG_MS`, `IDEIL_WORKER_RSS_FAKE`), `ideil-engine`
with `TMPDIR` naming a missing folder, and an import replaced by a file of the same size and modification time.

## Final acceptance and the independent final check

The acceptance of record is the run at `c63d67de`: `ACCEPT FAIL (4 of 25 checks not passed)`. FX-ACC8 ran the
four failed rows again on its branch; the table, what failed and how it was fixed are in
[`docs/NIGHT-REPORT-8.md`](../../NIGHT-REPORT-8.md), section "Final acceptance". No full acceptance has run on
the tree with FX-ACC8's changes, and the independent final check against the installed artifact has not run.

