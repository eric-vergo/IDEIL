# IDEiL night report, round 8 (2026-11-14 → 2026-11-15)

**For Eric, to be read cold.** Written by the closing documents batch from the round's records: the plan
[`docs/PLAN-8.md`](PLAN-8.md), the status files `docs/status/WP8-*.md` and `docs/status/R8-*.md`, the decision
files `docs/decisions/WP8-*.md` and `R8-*.md`, the reviews and QA passes indexed in
[`docs/review/round8/README.md`](review/round8/README.md), the bug rows in [`docs/qa/BUGS.md`](qa/BUGS.md), and the
overseer's run log (decisions 108 to 138 and every landing). Round 7's report is
[`NIGHT-REPORT-7.md`](NIGHT-REPORT-7.md).

Words used below: a **batch** is one agent's set of tasks in one worktree with one gate at its end; a **seat** is
the agent that runs and lands a batch; **main** is the branch `claude/ideil-research-scope-az6yia`; the **batch
gate** is `scripts/batch-gate.sh` (the build with warnings as errors, the batch's own tests and every fast static
and documentation check); the **sentinel** is a run of `qa.sh --quick` and the whole suites on main every few
landings; a **fork** is your copy of a Verso project on GitHub (`eric-vergo/verso`, `subverso`,
`verso-blueprint`); **P1 / P2 / P3** are severities (P1: a wrong result shown as right, a security boundary, lost
data). A **mark** is any tick, badge or word in the app or on a generated site that says something was checked.

---

## Verdict

**Round 8 delivered every area it set out to do, plus the four additions and the later items you asked for
during the round. The fix batches that followed this report have landed; the final acceptance ran once and
failed four rows, which a last fix batch took, and it has not run again as a whole (the last two sections).**
The resize flicker is fixed and you confirmed it by hand. The chrome, editor core, trust, blueprint, forks,
LeAnTeX and PILean work landed with batch gates and independent reviews beside it; every confirmed review and
QA finding was fixed by a fix batch, the three the review packet found last by FX-V2 (see "After this report:
the fix batches and the final acceptance"). 409 commits landed on main between round 8's start
`e6564ca2` and `0d865a4a`. Nothing was installed into `/Applications` yet: the install, with the dogfooding brief
[`docs/DOGFOOD.md`](DOGFOOD.md), follows the final acceptance.

The most important thing to know about this round: **what a mark means** took more work than any feature.
Two independent reviews and the review packet found, in turn, five ways to see a wrong check mark in the editor,
and a forged proof shown as proved on a generated site. The first five are closed with tests on the real
engine; the last is being fixed now. Section (a), "What marks mean", tells it straight.

## (a) What round 8 set out to do, and what it delivered

Round 8 was planned as the last round of major features ("After this is test-test-test!", 14 Nov), in three
lanes: the IDE; enabling work, the forks and the blueprint; LeAnTeX and PILean. You added four items on 15 Nov
(Rokicki's Constant on GitHub Pages, an example from OpenAI's release, PILean in the documentation, dogfooding)
and several more as the round went (marks wording, build-time math in node previews, artwork by PILean, `Rat`
and `pilean-mathlib`).

### The resize flicker

- **Instrument first.** A recorder (`tests/tools/wincap/`, test-only, uses macOS's screen capture), a real
  window-edge drag through the guarded `scripts/mac-drive.sh edgedrag`, a runner and a measure
  (`tests/gui/flicker_run.sh`, `tests/gui/flicker_measure.py`, whose self-test fails if a detector is removed).
  The baseline on your 5K display (scale 2, 60 Hz): **152 of 155 drags and 82 % of frames affected**, every drag
  kind, both builds. Cause: the GL frame reached the screen one to three frames before the window's new size,
  and the GL layer stretched it to fit.
- **The fix.** Each frame drawn during a live resize is copied into a fresh IOSurface (a macOS shared image
  buffer) and shown as the contents of a layer over the GL view in the same transaction as the window's new
  size, so the window server shows both together. The rung without Objective-C did not meet the bar, so a new
  Objective-C file was added under your decision 120 (`c/ideil_gui_livelayer.m`, 90 lines, in the purity
  ledger and [`docs/decisions/WP8-R8-I2-live-present.md`](decisions/WP8-R8-I2-live-present.md)).
- **Checked.** After the fix: 0 of 141 drags. An independent QA pass (QA-I2) found no flicker in 307 drags but
  two residues (text looked bolder during a drag; Window ▸ Zoom stretched the old frame); both were fixed
  (an alpha-channel clear; live frames drawn from the idle wait), and on the final product bundle **all seven
  symptoms were at zero over 217 recordings and 19,422 frames**, while the control (the old behaviour,
  `IDEIL_GUI_LIVE=swap`) still flickers. A permanent check, `tests/gui/flicker_check.sh`, passed again after a
  later change to the layer code (25 drags, 2,187 frames, 0 affected).
- **Your confirmation**, 15 Nov about 10:00: "Flicker looks like it is fixed!!!!" on the hand-test bundle.
  This outranks the instrument.

### Chrome

- **Hidden status bar** by default in both front ends (View ▸ Status Bar shows it; the setting
  `statusBarVisible` is kept). Every status item was accounted for: what moved where is in
  [`docs/status/WP8-R8-I3.md`](status/WP8-R8-I3.md).
- **Tab marks**: a Lean tab carries its check state (problem counts in the error and warning colours as VS
  Code's decorations, icons for checking, checked, stopped, restricted, read-only; hover gives the details).
  These marks were then rebuilt twice (see "What marks mean").
- **Slim web row** on IDEiL's own sites: Back, Forward, Reload on the left, the Lean switch on the right; Open in
  Browser and Detach moved to the View menu, palette and tab menu. External pages and failed own pages keep the
  address bar.
- **Your list of small defaults** (decisions 108 and 114): builds started by hand at normal priority; "Waiting
  for Lean…" in the infoview until the check reaches the caret; in a trusted folder `lean` and `lake` typed in the
  terminal follow the project's toolchain; "Stay restricted" remembered per folder (Manage Trust ▸ Forget
  Choice undoes it); Help ▸ Documentation opens the manual with the books linked at its top; Follow macOS
  Appearance kept across launches; Find in Files as you type; full Unicode case folding; the 200 ms wait in
  symbol search; the long-line marker turning the limit off for a tab; list scroll bars in pickers; the Outline
  sash; banner theme keys; a `…` menu for panel tabs that do not fit.
- **Pictures drawn by PILean at build time**: the Welcome mark, the app icon at every size, both disk-image
  backgrounds and 35 file-type icons of our own (setting `fileIcons = drawn | glyph`), by the program
  `ideil-art`; the Python and Pillow art scripts are retired. Comparison sheets are in
  [`docs/qa/round8/art/`](qa/round8/art/).

### Editor core

- **Long lines**: typing on a 2,000,000-character line went from about 29 ms a key to 2.7–3.1 ms (ASCII) and
  5.7 ms (non-ASCII, in the middle), Backspace 6.0 ms, Enter 6.7 ms (budget 8), each by byte-level edits with
  theorems that the new code computes what the old did.
- **Undo**: the history stores changes instead of snapshots, so it keeps up to 1,000 steps on any file (before,
  a 500,001-line file kept three); undo and redo there take 2.5 / 3.3 ms. An independent differential test
  (random keys, pastes, selections and undo against a simple model: 240,000 steps, no failure) is now a unit
  (`LeanTests/EditDiff.lean`); it found one real defect (a recovery copy with Windows line endings), fixed.
- **Speed and idle**: the product no longer writes the test driver's target file; unchanged frames are not
  drawn; idle CPU 0.50 % (VS Code 1.7 %). Reopening a file in the same session takes 4.1–4.6 s against VS Code's
  7.8 s; the first open is 16.0 s in both.

### Trust

- **Remembered choices**: "Stay restricted" is stored per folder in `trust.restricted` with a theorem that the
  lookup remembers exactly what was stored; an attempt by a non-author agent to break it found three problems,
  fixed.
- **The audit**: a deliberately hostile test project (lakefile, Lean files, git settings and hooks that write
  marker files; links and FIFOs pointing outside; files named like options) is opened in a GUI flow on every
  path that builds, checks, generates, serves or reads. Four places read files outside a restricted folder
  (twice the symbol index through links, a linked `.gitignore`, an image manifest above the folder); fixed.
  Nothing of the folder ran while restricted. New guide page "Opening Projects You Did Not Write".
- **The permit type**: an independent review (RV-V) showed the static gate over process starts passed with
  checks removed. Now every place that starts a folder's code or loads it (worker, Lean's server, Lake, git,
  the site generator, the extraction, plugins) takes an `Ideil.Rt.Permit`, a value only the trust decision can
  make: a start without its check does not compile. `scripts/spawn-check.py` lists what goes around a permit,
  and its self-tests plant each kind of bypass. A restricted folder's terminal starts in your home folder; a
  commit from IDEiL is refused in a repository that defines its own filter drivers (SECURITY S-26 to S-33).

### What marks mean

- **Vocabulary.** A written account of what each check establishes
  ([`docs/decisions/WP8-R8-X5-what-proved-means.md`](decisions/WP8-R8-X5-what-proved-means.md)): no errors;
  accepted by Lean's kernel while elaborating; accepted by a second checker; no `sorry`; which axioms; the
  Comparator relation (that a solution proves exactly the challenge's statement); and what no tool checks — that
  the Lean statement says what the paper says. The manual page "What IDEiL's Marks Mean and Do Not Mean" says it
  for users.
- **Rewording.** An inventory of 62 places that say checked, proved or verified: 31 exact, 15 overstated, 16
  ambiguous; all reworded but three. Three computations changed: the headline says "proved" only with permitted
  axioms; an extra axiom or a compiled-code result removes a node's check mark; generated sites carry no
  numbering of their own (it read as the paper's). Informal claims: the source of an informal statement is
  named, and an author's paper reference and attestations live in `informal-claims.json`, shown as claims,
  never as checks.
- **The first review (QA-R8, then RV-V).** A QA pass found an inactive tab showing a green check for a file the
  kernel rejected; the fix tagged each verdict with the text's version. Then an independent review on the
  strongest model, RV-V, found **five ways to see a positive mark without a current positive verdict**: a tab
  stayed checked after an import changed and was rebuilt; a dead worker read as "ready and clean" (in a crash
  loop the tick was on screen about a third of the time); "accepted by the kernel" was said for an unsaved
  buffer or with the checker off (a forged proof of `False` showed a tick until saved); a restored hidden tab kept
  its old mark; an unknown blueprint freshness looked fresh. Its own words: "`ready` should be a positive
  statement from a live worker about a named version, not the absence of bad news."
- **The fix (FX-V)** closed all five, each with a test on the real engine: imports are identified on disk and
  re-asked; "finished" is the engine's own statement for the version it holds; two positive marks (a double
  tick: this saved text accepted by a second checker; a dimmed single tick: no errors, Lean's inline kernel
  only); one text-mutation function that moves the version tag; "freshness unknown". An oracle test drives the
  real loop and bridge and fails on each of four planted old behaviours; it found a sixth defect, fixed.
- **The review packet** for reviewers who start cold (other models, your choice;
  [`docs/review/round8/proved-packet/`](review/round8/proved-packet/README.md)) found three more while it was
  assembled: **a generated site said "Lean statement proved", "no axioms" and showed a check mark for a forged
  proof** (built with the kernel check switched off) that the toolchain's own checker rejects, because the site
  trusted the compiled files; the dim tick's hover said "accepted by Lean's kernel" where no kernel had seen the
  text; with the kernel switched off, tab, gutter and manual told three different stories. FX-V2 fixed
  these.

### Blueprint

- **Polish**: chapter pages without boxes, one hairline divider through each run of side-by-side blocks, one
  "Proof [show]" that opens the prose and Lean proofs together with a short animation (immediate under Reduce
  Motion), the linked node tinted; the cleanest variant chosen as the default with eight adjustable values
  (decision 119).
- **Create from Code**: a palette command (and `ideil-engine --create-blueprint`) writes a Verso blueprint in a
  new `blueprint/` folder from the generated site's data (a chapter per module, a node per declaration, proof
  stubs), never overwriting, trusted folders only; on a Rokicki copy 7 chapters and 83 nodes, building offline.
- **Build-time math everywhere**: formulas on generated sites are typeset by LeAnTeX when the site is built,
  not by KaTeX in the browser (fork pull requests #4 to #9): pages with hidden MathML for screen readers and
  copyable TeX, glyphs stored once per page, and graph node previews typeset the same way (stored once per page
  as inert templates; no markup built from strings). On the Rokicki code site 538 of 538 formulas and on
  Noperthedron 871 of 871 are typeset at build time; pages that still load KaTeX went from 13 to 1 and from 52 to
  0. The app bundle carries five New Computer Modern files (4.6 MB) so the bundled generator can do it.
- **Informal claims** beside the Lean statement, with their source named (see "What marks mean").

### Forks

- **Pull requests inside your forks**: you merged subverso#1 and verso-blueprint#1, then #2 to #4; from your
  decision 122 the run merged its own gated pull requests (#5 to #9) and told you after. Never upstream, never
  force.
- **Pins** (IDEiL's generator and manual): verso-blueprint `10e889c1` on its trunk `v4.35.0`; subverso
  `f53c070f` on a new long-lived fork branch `release/verso-v4.35.0` (the fork's `main` does not build under
  Verso 4.35); verso `ea2e2ab3` unchanged.
- **verso's pull request is held at your decision** (decision 118).
- The fork's own browser suite has six known failures that predate the round; a proposed split of the fork's
  changes for upstream readers is in [`docs/research/round8/FORK-INVENTORY.md`](research/round8/FORK-INVENTORY.md).

### LeAnTeX

LeAnTeX is your TeX renderer written in Lean; it became **public** this round
(<https://github.com/eric-vergo/LeAnTeX>).

- **Text core**: TeX's hyphenation (1,691 of 1,691 words as TeX), TeX's line breaker in exact scaled points (174
  of 174 reference paragraphs, break for break), a LaTeX front end with macros, a pure-Lean OpenType reader,
  New Computer Modern (29 files under the GUST licence, unmodified; decision 115), SVG and HTML output.
- **Documents**: the `article` class with LaTeX's layout values, TeX's page builder with footnotes and floats,
  sections, counters and references, lists, theorems, the equation family, `tabular`, bibliographies.
- **TeX-rule math**: a second math layout following TeX's own rules (Appendix G of the TeXbook, in TeX's
  arithmetic), with font metrics read at run time from an installed TeX; without one, formulas use the
  KaTeX-compatible layout and the comparison says so.
- **Agreement with LuaLaTeX** (the author's figures; an independent review re-ran and confirmed the box figure
  and that the comparison fails on a planted fault): formula boxes **12,166 of 12,750** at TeX's position to the
  scaled point (before the TeX-rule layout: 0 of 418); documents: reference set 72 of 72, regression set 15 of
  15, ten fresh documents 7 of 10. **Held-out sets, told exactly**: the first set of 20 was meant to be blind
  but was tuned to once — 8 of 20 agreed blind, 9 after one fix, 398 of 469 lines exact; the second set of 10
  was untouched: **5 of 10 documents**, 374 of 400 lines. Math parity with KaTeX on the committed corpus: 11,885
  of 11,885 (the often-quoted 12,272 needs a local corpus that is not in the repository).
- The fixtures hold the sizes TeX set each glyph at; they stay, with a notice saying exactly what they contain
  (decision 123).

### PILean

PILean is your image library in pure Lean, **public** at <https://github.com/eric-vergo/PILean>, with no
dependencies in its core.

- **Plots and graphs**: 13 plot kinds with one adjustable style (light and dark, the Okabe–Ito palette),
  function curves that break at poles; a layered graph layout in Lean with clusters, a DOT reader and writer.
  Against Graphviz's `dot`: edge length 0.87–1.10× on unclustered graphs, but 1.08–1.38× the crossings and
  1.56–1.72× the edge length on clustered ones; the generator keeps Graphviz (question B3).
- **Animations** as animated SVG (no script), APNG and GIF, with a still poster under reduced motion
  (decision 116).
- **Trust features**: the source of every image recorded inside it (`pilean-info`), `@[figure]` declarations,
  `pilean-build` with a deterministic manifest and `--check`, `pilean-verify`, SHA-256 in pure Lean, theorems
  tying figures to Lean objects, and a fingerprint that covers the renderer's source.
- **`Rat`**: PILean's own rational type replaced by Lean core's `Rat` (image bytes unchanged; six statements
  restated as plain equalities); the proofs page reworded ("Floating point", "Samples, not graphs", "Which
  functions").
- **`pilean-mathlib`** (an experiment, optional package): a real-number specification of a sampled plot, a
  theorem that a sampled curve stays within ε + M·h²/8 of the true one, and **a proved `sin` figure**: the
  degree-15 Taylor polynomial on [−3, 3] in 96 steps, within 1/2000 of `Real.sin` (0.072 pixel at gallery size).
  An independent re-check broke the first version (the figure could change without the theorem failing); fixed.
- **Verso adapters**: `pilean-verso` (a `:::figure` block for blueprints with source line, fingerprint, "Proved
  by" and a Figures page), `pilean-verso-manual` (the same for Verso manuals), `pilean-leantex` (labels typeset
  by LeAnTeX).

### PILean in IDEiL

- **Artwork and file icons** (above, Chrome).
- **Image tabs** say "Generated by `decl` — file:line · fingerprint · matches its manifest / stale / …" through
  IDEiL's own bounded reader, and `g` jumps to the declaration.
- **Manual figures**: architecture pictures drawn from the code (the layer graph from the real import graph,
  the processes from the permit call sites, trust decisions, tab verdict states, drawing operations), seven
  figures tied to theorems of the proofs package in a new chapter "Proved Properties in Pictures", and 13
  annotated screenshots whose callouts come from the app's own target positions. Contact sheet:
  [`docs/qa/round8/art/manual-figures-sheet.png`](qa/round8/art/manual-figures-sheet.png).

### The example from OpenAI's release

From the projects in `openai/math` you chose "Finite congruence lattices" (decision 129): 12 raw files
(1.43 MB) fetched, built on Lean 4.35.0 with the Mathlib already here, **with no change to any Lean file**; the
three standard axioms; the toolchain's checker accepts it; an independent comparison of 21 challenge
declarations agrees with IDEiL's headline. `lake comparator` was not run (its sandbox does not exist on macOS).
The pass ([`docs/qa/round8/passes/PASS-X2-EXAMPLE.md`](qa/round8/passes/PASS-X2-EXAMPLE.md)) found that the
headline kept "Proved" after the challenge statement was edited (P1, fixed) and six wording problems, all closed
by the marks work. Whether the Lean statement is the paper's Theorem 2.2 was read by an agent, not checked by a
mathematician.

### Rokicki's Constant on GitHub Pages

Live at **<https://eric-vergo.github.io/Rokicki-s-Constant/>**, built by a GitHub Actions workflow in your
repository (decision 124); your open `lean-4.35` branch was merged as part of it. Pins were bumped once more
after the node-preview work: no page loads KaTeX, 60 page loads without console errors, 28 of 28 interactive
checks in a headless browser, no horizontal scrolling at 390 px. Remaining on the site: a warning from the graph
library's worker, absolute build paths in its data files.

### The Library item

Mathematics in Lean in the Library (decision 121): the one fetch through the product's own Get, 7.1 MB, pinned
at `cff01285` (Lean and Mathlib 4.34.0; it has no 4.35 revision); the Get dialog says it needs about 8 GB once
built. The bundled Lean Language Reference was rebuilt (decision 138; a 29.7 MiB fetch) because a pin it depends
on had moved; the rebuilt site is byte-identical to the old one apart from its fingerprint.

### The context research

You asked for an understanding of what has happened in mathematics and AI since mid-2026. A research agent read
the public record (OpenAI's `ten-proofs` and `openai/math` releases, the responses on the blogs you named and
others, comparable releases, the state of the Lean tooling) and drew eight implications for IDEiL. Its core
point for a tool: a Lean check proves the Lean statement, not that it is the paper's theorem. You chose three to
build in this round (decision 130: the exact wording of "proved", the trust audit against hostile downloaded
projects, the informal claim beside the Lean statement); `lake comparator` / `lake check` integration and the
rest wait. The research is the agent's reading, not verified by the overseer, and is kept with the overseer's
records.

## (b) Figures of record

All timing figures were taken on a busy machine (load average in brackets) and **need a quiet-machine run**,
which is part of the final acceptance; the display figures were taken on your 5K display (scale 2, 60 Hz), which
also means the app draws at most 60 frames a second there.

| What | Figure | Load / conditions |
|---|---|---|
| Resize flicker, before | 152 of 155 drags, 82 % of frames | display measure |
| Resize flicker, final product bundle | 0 of 217 recordings, 0 of 19,422 frames, all seven symptoms; control still flickers | display measure; your hand check agrees |
| Live resize pacing | 59–60 frames a second; designer's live frame 9.4 → 2.9 ms | busy machine |
| Key frame work, chrome on | median 3.1–4.2 ms, p95 ≤ 5.4 ms (budget 8) | load 22–33 |
| Key to screen (M3) | median / p95 5.65 / 8.34 ms (VS Code 5.3 / 10.9) | load 22–33 |
| Woken input p95 | 6.46 ms (was 12.6) | load 22–33 |
| Idle CPU | 0.50 % (VS Code 1.7 %); 0.4 % in the QA pass | load 22–33 |
| First open of PartialSums (M5) | 16.0 s, VS Code 16.0 s; reopen in the session 4.1–4.6 s (VS Code 7.8 s) | load 5–15 |
| First text after launch | 51.6 → 11.0 ms (VS Code 38) | load 5–15 |
| Typing on a 2,000,000-character line | 2.7–3.1 ms ASCII; 5.7 ms non-ASCII middle; Backspace 6.0; Enter 6.7 | load 5–32 |
| Undo / redo, 500,001 lines | 2.5 / 3.3 ms, up to 1,000 steps | load 5–15 |
| File icons on a 5,000-file tree | 1.18 ms either way (no measurable cost) | Lean side |
| Suites at the last full gate (R8-CL1) | unit 1,088 + 7; stub 6,497 + 83; engine 683; terminal 339; GUI smoke 101 flows; goldens 0 px | `0d865a4a` |
| Proofs package | 186 theorems, three standard axioms, replayed by the kernel checker | `0d865a4a` |
| Manual | 539 pages | `0d865a4a` |
| LeAnTeX boxes / documents | 12,166 of 12,750; reference 72/72; second blind set 5/10 | author's figures, box figure re-run by a review |
| Build-time math | 538 of 538 (Rokicki), 871 of 871 (Noperthedron) | site builds |

Missed or open: a 20,000,000-character line (9.5–10.1 ms a key: the byte copy alone is 8–13 ms); M10 goals beside
24 busy processes 1.26× against 1.2×; the declarations row at the start of a 500,001-line file p95 8.58 ms; the
theme designer's live frames at 45–48 frames a second before the composition work. Every one needs the quiet
run before it is called a miss.

## (c) Not done, dropped or deferred

- **Dropped at your word**: the ligature-termination theorem and a Lean-native font (decision 135: "let's drop
  all the custom font work for now"); generating all glyphs from our own font ("too ambitious for now"). The
  reader's refusal of looping fonts and its step budget, already landed, stay.
- **After the testing round**: exact geometry up to the pixel grid in PILean (decision 136); more of
  `pilean-mathlib`, and closing in the four older core example theorems the weakness the sine theorem's re-check
  found; Lean container writers (ICNS, TIFF) so no macOS tool touches the pictures.
- **Deferred from the context research**: `lake comparator` / `lake check` integration with the checker named
  per verdict; very large generated projects; labels for machine-written code; older toolchains.
- **Fork defects listed for later**: the graph library's worker warning; the graph clipped at the sides at
  1500 px; "Open in editor" `lean:` links on a public site; absolute build paths in data files; preview cards
  through the per-page store; the six known browser-suite failures; the manual's blueprint picture is stale.
- **Graph layout**: the generator keeps Graphviz (PILean's layout has more crossings on clustered graphs).
- **LeAnTeX**: `\intertext`, `split`, `alignat`; the 12 pt bibliography label width; the `\mapsto` bar and
  `\hookrightarrow` hooks; eight formula boxes in two constructs; the remaining document differences are mostly
  in the document layer.
- **IDE, open or partial**: an import edited but not rebuilt is not detected (Lean itself would use the old
  compiled file); on the external engine, a build made outside IDEiL; the hostile flow does not open the site
  generator and the extraction (held by the type and unit tests); quick open shows no file icons; the icon
  cache's eviction path is untested; LB4-01 (a later engine message hides why Mathematics in Lean does not build);
  R8-QAI2-03 (one drag in 307, not reproduced since); `home-isolate.sh` sourced from zsh does not source
  `env.sh`.
- **The carry-over inventory** ([`docs/status/WP8-R8-I6.md`](status/WP8-R8-I6.md)): 129 rows, 32 deferred (24 to
  the testing round), 22 waiting for your decision; the noticeable ones are in the owner's list.
- **Never verified by real input or your eyes**: a physical mouse and trackpad during resizes, switching spaces,
  a real title-bar double-click and green button; the Proof animation on a visible page; Safari and a real phone
  on the Rokicki site; the figures inside an installed bundle; screen readers.

## (d) Incidents and unplanned downloads

- 14 Nov evening: a LuaLaTeX probe created a cache folder under `~/Library/texlive` in your home; the agent
  deleted it at once.
- 15 Nov early morning: a comparison script ran `lake` under a scratch home, so elan **downloaded the Lean
  toolchain about four times (roughly 2.4 GB)**; stopped, deleted, fixed; every brief since names the rule.
- One `git fetch` by mistake in the flicker fix batch (refs only).
- The network dropped about 11:05–11:15 on 15 Nov; all three seats stopped and were resumed; nothing was lost.
- Lake cloned PILean from GitHub twice where a local copy was meant: about 47 MB into a worktree (FX-V) and a
  checkout of the new revision in the main checkout (R8-X3, small).
- The fork's own browser test suite ran `lake update` and cloned its showcase project's packages from the
  network (size not recorded); a measuring run of `lualatex` wrote a font cache under `~/Library/texlive`.
- A review helper added 41 cache files to the fork's shared build-artifact cache.
- Pictures you were pointed to were **not in the repository** when you were pointed to them (the art comparison
  sheets, the marks screenshots, the Explorer icons shot, the manual figures sheet): a `.gitignore` rule for
  `docs/qa/**/*.png` swallowed them. Now tracked, with exceptions in `.gitignore` and a rule for agents.
- Approved downloads, for the record: New Computer Modern 34.5 MB; Mathematics in Lean 7.1 MB; the
  `openai/math` project's 12 raw files 1.43 MB; the Language Reference's source 29.7 MiB; about 150 KB for the
  Rokicki workflow.
- Some clock stamps in the overseer's log were written from memory and ran up to an hour fast; corrected there.

## (e) Ready for your hands

Reply item by item. Numbers are the stable numbers of the overseer's list (section C). **The bundle**: the final
build installed to `/Applications/IDEiL.app` after the final acceptance; before that, `/tmp/r8-handtest/IDEiL.app`
is from `fe9d56b5` and lacks the later work (marks, permit, artwork). "A test build" means
`bash scripts/bundle-app.sh --flavour test` from a checkout.

**In the app**

1. **Resize**: every edge and corner, slow and fast; text weight steady; Window ▸ Zoom, a title-bar
   double-click, the green button; full screen and back; a slow bottom drag with a long Outline; trackpad and
   physical mouse; switching spaces.
2. **Chrome**: no status bar at launch; an error count in red on a Lean tab, hover it; View ▸ Status Bar shows
   it and it stays after relaunch.
3. **Blueprint tab**: the slim row (Back, Forward, Reload, Lean); an external URL shows its address; the tab's
   right-click has Open in Browser.
4. **Blueprint pages**: no boxes, one divider per run, "Proof [show]" opens prose and Lean together with the
   animation, also with Reduce Motion on; other page styles spaced; the Blueprint button's stale badge.
5. **Side bar**: drag the line between the Explorer and the Outline; fold and unfold; double-click it.
6. **Panel**: narrow the window with the panel open — the `…` menu lists the hidden tabs; right-click the
   panel's header for its tabs (20).
7. **Lists**: scroll and drag the thumb in the palette, the Library and the theme designer.
8. **Search**: Find in Files as you type; a Greek or Cyrillic capital in Replace in Files; Go to Symbol in
   Workspace.
9. **Builds**: F7, then `ps -o pri` on `lake` (about 31, not 20).
10. **Infoview**: "Waiting for Lean…" near the end of a long file while it checks.
11. **Trust**: Stay restricted, quit, reopen — no prompt, the banner, Manage Trust has Forget Choice; in a trusted
    project on another toolchain, `lean --version` in a new terminal; a terminal in a restricted folder starts in
    your home folder.
12. **Help ▸ Documentation** opens the manual; its top links work.
13. **Follow macOS Appearance**: switch on, relaunch, switch the system appearance.
14. **Long lines**: "Show more" on a line over 10,000 characters; typing, Backspace and Enter in the middle of a
    very long line with non-ASCII text (19, 23).
15. **Create from Code** on a project with a generated site; open the new folder; Blueprint: Build.
16. **Image tabs**: an image generated by PILean shows "Generated by …"; `g` jumps.
17. **Themes**: a theme with `banner.*` colours imported, then a restricted folder's banner.
23. **Project TeX macros**: a blueprint project's file whose formulas use its own macros; edit the macro file,
    save (and once in another editor, then switch back), see the formulas change.
24. **Library**: Get on Mathematics in Lean (a 7 MB download), the trust prompt for the new folder, the "needs"
    line.
26. **The example** (test build): open `/tmp/r8-x2/FiniteCongruence`, Blueprint: Open, Project Stats; edit line 58
    of the challenge file and save — within about 15 s the headline changes from "Lean statement proved" to
    "Lean statement differs from the challenge: …".
28. **Marks with the bar hidden**: check a file, run Replace in Files on it while another tab is active: its
    tab shows `?`, not a check mark.
31. **Artwork by eye**: the Dock and Finder icon, the mounted disk image's window, the Explorer's icons on a 1×
    and a Retina display.
33. **The new marks**: a saved, re-checked file shows the double tick; type in it — dimmed single tick or `?`;
    change and rebuild a file it imports outside IDEiL — "Checking again: … was rebuilt"; kill its worker in
    Activity Monitor — no tick, one restart, then "stopped"; a forged proof of `False` under
    `debug.skipKernelTC` unsaved shows only the dim tick, and `K✗` after saving. (Since FX-V2 the dim tick is a
    dim dash.)
34. **Manual pictures**: Architecture ▸ Overview (layer graph, process picture), "Proved Properties in
    Pictures", the guide's annotated screenshots; check the theme designer's Contrast and Filter callouts and the
    Blueprint tab's Lean switch against the real controls.

**On the Rokicki site** (<https://eric-vergo.github.io/Rokicki-s-Constant/>)

27. Formula look and size, `\ne` and other negated relations, a long inline formula breaking at a relation, a
    wide display formula scrolling on a narrow window, copying a passage gives the TeX source.
29. Read it as a visiting mathematician would: the Project Stats headline, "Fully closed 67" on the summary, and
    your own Introduction's "complete formal proof" and "Every statement is formalized".

**On GitHub**

18. PILean's gallery (<https://github.com/eric-vergo/PILean/blob/main/examples/README.md>), `wave.svg` in Safari;
    LeAnTeX's `examples/` (<https://github.com/eric-vergo/LeAnTeX/tree/main/examples>): article, mixed.
22. PILean's typeset labels (<https://github.com/eric-vergo/PILean/tree/main/leantex>).
32. PILean's proofs page as reworded (<https://github.com/eric-vergo/PILean/blob/main/docs/PROOFS.md>) and the
    package `mathlib/`: its README, `IsVerticallyWithin`, `Exact.isVerticallyWithin_plot`, the sine figure.

**Documents to read** (all tracked in this repository)

30. The marks wording on the example's site, as an expert would read it: screenshots in
    [`docs/qa/round8/passes/x5/`](qa/round8/passes/x5/) and the manual page "What IDEiL's Marks Mean and Do Not
    Mean".
31. Artwork, old against new: [`docs/qa/round8/art/`](qa/round8/art/) — `logo-compare.png`,
    `icon-sizes-compare.png`, `dmg-window-light.png`, `dmg-window-dark.png`, `file-icons-sheet.png`,
    `explorer-drawn-icons.png`, `manual-figures-sheet.png`.
- The guide page "Opening Projects You Did Not Write" (Help ▸ Documentation, or
  `manual/Manual/Guide/HostileProjects.lean`).
- The review packet [`docs/review/round8/proved-packet/`](review/round8/proved-packet/README.md), to hand to other
  models once the running batch has updated it.
- Your confirmations list [`docs/qa/round8/OWNER-LIST-8.md`](qa/round8/OWNER-LIST-8.md).

## (f) Round 9, as you have set it

**Testing** ("After this is test-test-test!"), starting with the dogfooding session: a chat started in IDEiL's
own terminal panel, briefed by [`docs/DOGFOOD.md`](DOGFOOD.md), reporting into
`docs/qa/round9/DOGFOOD-FINDINGS.md`. **Plus one feature item** (15 Nov, about 19:50): Verso documentation for
PILean and LeAnTeX, built from their code as IDEiL's manual is — API reference from the declarations, checked
excerpts, figures drawn by PILean through `pilean-verso-manual` (proof-linked where a theorem exists), LeAnTeX's
samples and parity tables generated at build time, published on GitHub Pages from each repository. Your
reasoning: documentation built directly off the code can be trusted to match it.

Kept ideas (not scheduled): a Lean-native font and all glyphs drawn by PILean; Lean container writers for ICNS
and TIFF; exact geometry in PILean; `lake comparator` / `lake check` integration and the other research items.

## After this report: the fix batches and the final acceptance

Nothing was in progress when this section was written. Five batches landed after the documents batch, each
with its batch gate, and one run of the full acceptance was made between the fourth and the fifth:

| Batch | What it did | Record |
|---|---|---|
| FX-V2 | generated sites say "proved" and show success marks only after a kernel replay of the build (`leanchecker`); the editor's weaker mark is a dash that claims no kernel verdict; one story with the kernel switched off | `docs/status/FX-V2.md` |
| FX-V3 | a site's success colours follow the replay; a tab follows its file on disk | `docs/status/FX-V3.md` |
| FX-ORACLE | a re-check's answer counts only for the text it was asked about; a text finished between two status reads gets its diagnostics before it is reported checked | `docs/status/FX-ORACLE.md` |
| FX-REPLAY | the site's kernel replay runs one checker process per module under a memory limit | `docs/status/FX-REPLAY.md` |
| the final acceptance | `accept.sh` on main at `c63d67de`: 21 of 25 rows passed, 4 failed, 5 findings | [`docs/qa/round8/accept/ACCEPT-FINAL.md`](qa/round8/accept/ACCEPT-FINAL.md) |
| FX-ACC8 | the acceptance's five findings and three more from the two reviews made before the release (below) | `docs/status/FX-ACC8.md`, `docs/decisions/FX-ACC8-permits-and-project-settings.md` |

## Final acceptance

**The acceptance of record is the run on main at `c63d67de`
([`ACCEPT-FINAL.md`](qa/round8/accept/ACCEPT-FINAL.md)): `ACCEPT FAIL (4 of 25 checks not passed)`.** FX-ACC8
fixed what the four rows found and ran those four rows again on its own branch; it did not run the other 21
rows again, and no full acceptance has run on the tree with its changes. That run, the independent final check
against the installed artifact and the install are still to do.

| Check | At `c63d67de` | After FX-ACC8 (its branch, the same display unless said) |
|---|---|---|
| `accept.sh`, all 25 rows | FAIL: 21 passed, 4 failed (`engine`, `elan-default`, `mac-locked`, `flicker`) | not run again as a whole |
| `engine` | FAIL (`watchdog RSS rule`) | PASS: `engine tests: 468 passed, 0 failed` |
| `elan-default` | FAIL (the same line) | PASS: `qa=ok engine=ok` under a scratch default of 4.36.0-rc2 (the second run; the first failed on three terminal tests whose fixture changed state with the fix, since adjusted) |
| `mac-locked` | FAIL (the lights check, three checks) | PASS: `MAC SMOKE PASS`, the lights check 9 of 9; planted without unsaved changes it fails |
| `flicker` | FAIL on the 1080-point display (1 of 25 drags not measured), PASS on the 1440-point one | PASS on the 1440-point display: 25 drags, 2,177 frames, 0 affected, control 2 of 2 (on the retry: the first attempt lost one drag to a fault of the new guard, fixed during the run). The 1080-point display was not available: the placement there is covered by the self-test only |
| Both builds and bundles | PASS | PASS: `docs-build: PASS (539 pages)`, both bundles (the `docs-bundle` row) |
| Whole suites | unit, stub, terminal, fuzz PASS; engine FAIL | unit 1,095 / 0; stub 6,614 with only long-line timing checks failing in a run beside other builds (load-bound; they pass in the acceptance's own stub shards); engine 468 / 0; terminal 354 OK (5 skipped); fuzz not run again |
| GUI suites: smoke, regress with goldens | PASS | smoke PASS (102 flows); regress PASS after one golden was re-recorded (the theme designer's preview shows the lean4lean replay's new words) |
| Proofs with kernel replay | PASS: 186 theorems | not run again (the batch touched nothing the proofs import) |
| Full manual build | PASS: 539 pages | PASS in the batch gate |
| Parity and timing rows | PASS (figures in `ACCEPT-FINAL.md`) | not run again |
| Elaboration parity, three large files | GATE FAIL: diagnostics differ (the lost options) | GATE PASS: diagnostics the same; wall against Lean with the server's options 0.84 ×, 1.06 ×, 1.00 ×, memory 1.00 × (load 7.5 to 13.6, no display involved; [`fxacc8/elab-parity.txt`](qa/round8/accept/fxacc8/elab-parity.txt)) |
| Idle CPU, trust rows, home guard | PASS | home guard PASS; the others not run again |
| Independent final check against the installed app | not run | not run |
| Install to `/Applications/IDEiL.app` | not done | not done |

**What failed and how it was fixed** (`docs/qa/BUGS.md` R8-ACC-01 to R8-ACC-08):

1. *The engine program cut Lake's lookup short on the command line and reported a timeout (P1).* A running
   lookup re-asked the trust store every quarter of a second, whoever had allowed it; the command line's
   permit is the invocation, which the store does not list. A lookup now asks the authority that made its own
   permit, and a lookup stopped for trust says so. **The editor could not meet this one**: its lookups hold
   permits of the trust decision, and the new terminal tests of a slow lookup (a trusted folder on both
   engines, a folder trusted while the editor runs, trust taken back during the lookup) pass on the build
   before the fix too.
2. *A file checked without its project's options could show the double tick (P1, found by the first review;
   the editor could meet this).* When Lake gave no answer for a file (an import edited and not rebuilt, a
   lookup over its limit, a failed lookup) the engines elaborated it without the lakefile's options and the
   result counted as checked: with `autoImplicit = false` a file `lake build` rejects reached `✓✓`. Such a
   check is now its own state: `L?` on the tab, no dash or tick in the gutter, no tick in the status items,
   `idle [no project settings]`; a file whose own answer from Lake is still to come counts as still being
   checked; `ideil-engine` exits 3 and gives no verdict.
3. *The gutter kept its tick while the file was checked again after a restart (P2, found by the extended
   oracle).* The tick is shown only while the engine says it has finished the text as it is.
4. *lean4lean's replay shared the double tick (P1, found by the second review).* The replay covers the open
   file's own declarations and takes imported constants as given; a theorem proved from a forged constant of
   an import showed `✓✓` with the re-check off. The replay now has its own mark (`K+`, a ring) and words
   ("replayed N (imports as given)"); the tick is the re-check's alone.
5. *The lights check no longer found the unsaved-changes dialog (stale test).* It finds it again and fails
   when planted without a dialog.
6. *The flicker set did not fit a 1080-point display (tool).* Windows are placed inside the visible frame for
   each drag, and the drag tool refuses a press on no screen.
7. *`t1b.sh` took a flow's name as its output folder (tool).* Refused now; the `replay` flow runs in the
   acceptance's site row.
8. *The kept Language Reference's stamp is stale.* Recorded in the hand-off with the correctly stamped copy.

Why no gate caught the first: the engine suite failed on it from the commit that introduced it, but a batch
gate does not run whole suites and no sentinel run fell between that landing and the acceptance. The batch
gate now runs the engine suite's `lookup` lane every time.

Also in FX-ACC8: the blueprint generator's pin moved to the fork's trunk `fd59b81e` (each side-by-side node its
own divider), the two test projects' sites rebuilt offline at it and the site flows passed; the fork's two
rewritten browser tests ran for the first time and passed.

## How to run and verify

```sh
cd /Users/eric/Github/IDEIL && source scripts/env.sh
bash scripts/accept.sh                 # both builds, every suite and gate, the GUI checks, the home guard
bash scripts/bundle-app.sh --dmg       # dist/IDEiL.app and the disk image (the product build)
bash scripts/proofs-check.sh           # the theorems, replayed by the kernel checker
```
