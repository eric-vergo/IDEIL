# Round 8 plan

Round 8 started on 2026-11-14 on the owner's approval of the overseer's plan. This file is the executable version of
that plan: agents are briefed from it together with `docs/AGENT-RULES.md`, which holds the standing rules; section 2
lists only what this round adds or changes. File and line references are from main `e6564ca2`; lines drift, so
re-check before editing. Sizes are relative; this document has no time estimates.

---

## 1. Context

Round 7 is complete on main `e6564ca2` (pushed). A hand-test build sits in `dist/` and is not installed. The owner
deferred hand-testing because the app still suffers from text flicker while resizing, which makes it almost unusable.
Round 8 has five aims:

1. **Resize flicker fixed and provable.** No test sees it today, so the first deliverable is an instrument that does.
2. **Blueprint polish and less IDE chrome.** Side-by-side blocks without boxes, one divider per run, one animated
   proof toggle; status bar hidden by default; a slim row on the integrated blueprint.
3. **Forks toward upstream.** One pull request per fork, inside `eric-vergo/*` only, so the fork trunks carry our
   code.
4. **LeAnTeX toward a LaTeX typesetter for documents.** First deliverable: a text-mode core used by the blueprint
   and by PILean.
5. **PILean.** A new pure-Lean image library (Pillow's role) with plots, a vector canvas and graphs, SVG and PNG
   output, and traceability from every image back to the Lean that made it.

Carried over from round 7, sequenced behind the new items in each lane: PV2, CL1, TX7, LB4, BP6, the leftovers and
ideas lists, and the owner's list.

## 2. Rules of the round

1. **Budget: three Opus agents at once, each with one Sonnet subagent, six in all; every agent counts.** Follow-on
   work queues for a free seat. The overseer only plans, dispatches, checks and reports; every file edit and every
   landing is done by an agent with an explicit model.
2. **Batches, not packages.** An agent does several tasks in one worktree. There is one gate at the end of the batch:
   the build with warnings as errors, the batch's own tests, and the fast static checks (docs-coverage, walk-check,
   gui-flow-check, style, purity), with digest files re-recorded when a frame changes. There is no gate per task and
   no re-gate after a clean merge.
3. **Sentinel.** Seat S2 runs the quick gate on main after every three to four landings; findings go to the seat
   whose batch caused them.
4. **Docs.** Each batch keeps its own docs current (manual lines, FEATURES rows, API pages). The full manual build
   runs when a batch touched the manual and in every sentinel run.
5. **Reviews and QA beside the work**, by an agent that is not the author, against the real artifact (the product
   bundle, the published fork site). Workers run at high effort and reviewers at max; one comparable pair of batches
   is run high against max and compared.
6. **No token tracking.** Batch R8-E1 generates or union-merges the shared lists as append-only registries and makes
   the gates load-proof, because all ten rework rounds of round 7 came from those lists.
7. **Standing rules unchanged** (`docs/AGENT-RULES.md`): no restart, shutdown or sleep of the machine; real input
   only through the guarded `scripts/mac-drive.sh` under the GUI lock; no new Objective-C in the product (plain C is
   allowed); forks are pushed to `origin` only, with no pull requests, issues or comments upstream; matters the owner
   holds back stay out of the public forks, commit messages, pull-request texts, searches and repository files, and
   one fork-side change is held back by the owner; large downloads need a question first; nothing is installed unless
   asked; LeAnTeX and PILean stay private until their reviews pass and the owner answers one publication question.
8. **Visual choices go to the owner as a few rendered variants**, and decisions through the choice UI. Lanes carry
   on with other tasks while a pick is open.

## 3. Before the lanes start

- **R8-0 Owner's list** (decision 106), now done: sections 1-3 of `docs/qa/round8/OWNER-LIST.md` (23 differences from
  VS Code, 6 flagged defaults, 7 licence and release items) went through the choice UI, and the 516 small defaults
  went through as a "tick to change" selection. The answers are decisions 108-114 in section 8 and feed the batches
  below.
- **PLAN-8:** the first docs task writes this plan into `docs/PLAN-8.md`, so that agents are briefed from the
  repository, together with `docs/AGENT-RULES.md`.
- **Already approved:** `git fetch upstream` in the three forks; creating the private `eric-vergo/PILean`; test-only
  native tools for the flicker work; the New Computer Modern download only after the owner has seen its licence.

## 4. Lanes and batches

### Lane 1: IDE (seat O1 with S1)

- **R8-I1 Flicker instrument and baseline.**
  Content: a Swift ScreenCaptureKit capture tool `tests/tools/wincap/` (test-only, never linked into the product)
  recording IDEiL's window; a guarded `mac-drive.sh edgedrag`; `tests/gui/flicker_measure.py`, computing per frame
  the text-anchor position (sideways and up-down jumps), the content scale (stretch and blur) and the pane-edge
  positions (jitter); a layer-tree dump; `docs/qa/round8/flicker/BASELINE.md`.
  Done when: the baseline on today's product bundle reproduces all three symptoms the owner named, in numbers and
  frames. If it does not, the instrument is not done.
- **R8-I2 Fix ladder without Objective-C.**
  Content, in order and each rung measured: (a) present synchronised with the resize step (finish before swap, swap
  interval during live resize); today `ideil_gui_present_only` (`c/ideil_gui_live.m:59-63`) swaps outside AppKit's
  transaction, so a stale surface can be shown stretched; (b) the canvas render texture allocated with slack instead
  of reloaded every step (`c/ideil_gui.c:29-40`); (c) a cheaper live frame (`IdeilGui/Loop.lean` `liveResize`);
  (d) web-view sync before the swap.
  Done when: either the pass bar of R8-I4 is met, or an evidence packet goes to the owner: what each rung changed,
  what remains, and the smallest further options (a few lines in an existing `.m`; the same call from plain C
  through the runtime; accept). The decision is the owner's.
- **R8-I3 Chrome.**
  Content: **status bar hidden by default**: a setting plus View > Status Bar and a palette command; messages stay
  as toasts; the tab shows the check state (`Ideil/UI/PxChrome.lean` `statusOps`, `View/StatusBar.lean`,
  `IdeilGui/Backend.lean` `statusBarPt`, `Layout/Px.lean`, `Layout/Cells.lean`). VS Code shows the bar by default;
  this deviation is the owner's choice. The test harness keeps the bar on to limit re-baselines, and new goldens
  cover the default. **Slim blueprint row**: Back, Forward and Reload on the left, Lean on the right; no breadcrumb,
  no path; Open in Browser and Detach move into the menu and the palette (`Ideil/UI/RunWebTab.lean`, `PxWeb.lean`,
  `Chrome.lean`). The overseer's reading: the slim row applies to IDEiL's own sites (blueprint, generated sites,
  manual, books); an external page keeps its address visible. The chrome items of decision 108 (section 8) are done
  in this batch.
  Done when: stub, terminal and hidden GUI tests pass, and the engine item's information is reachable with the bar
  hidden.
- **R8-I4 Flicker closed.**
  Content: the final fix verified on the **product bundle** with the final chrome; the measurement becomes a
  permanent row in acceptance's locked tail.
  Done when (pass bar): in a real recorded drag the text anchor never jumps (at most 1 px between frames, no
  reversal), no frame is stretched, and the pane edges move monotonically; then the owner's hand test.
- **R8-I5 Speed.**
  Content: the targets file, written only as a test hook (`IdeilGui/Raylib.lean` `setTargets`; whole key frame
  10.7 ms against 8); typing on a very long line (29 ms); the first key of an undo step; M5 elaboration against
  VS Code; M9 idle; M10.
  Done when: the parity rows pass on a quiet machine.
- **R8-I6 Carry-over.**
  Content: the owner's-list outcomes for the IDE (decisions 108 and 114, minus the chrome items done in R8-I3),
  `fx16-leftovers.md`, `round8-ideas.md` (project TeX macros in the editor, crash reports from IDEiL's own children
  in test builds, the large-graph view), PV2, and the verification of the section-2 items of the owner's list named
  in section 8.
  Done when: each item is closed or listed with its reason.
- **R8-CL1.** Import narrowing and test renames, alone and last. Done when the full gate passes.

### Lane 2: enabling, forks, blueprint (seat O2 with S2; S2 is also the rolling sentinel and verifier)

- **R8-E1 Enabling (first of all).** Registries generated (`scripts/gen-registry.py`) with `.gitattributes` merge
  rules; the gate-slot helper moved into `scripts/`; `scripts/batch-gate.sh`; load-proof timing checks; the docs
  rule and the round rules in `docs/AGENT-RULES.md`; `docs/PLAN-8.md`.
- **R8-D0 Fork inventory.** Per fork: commits by theme, anything IDEiL-specific, and a screen of diffs and messages
  against the rule on matters the owner holds back (rule 7).
- **R8-D1 Sync and pull requests.** `git fetch upstream`; sync the fork trunks; one pull request per fork with
  `gh pr create --repo eric-vergo/<fork>` (the repository named explicitly, never upstream): subverso `sbs` to
  `main`; verso-blueprint `sbs` to its trunk; **verso from a 4.36 copy** `sbs-main` (synced main plus `sbs`, tested
  on the installed 4.36-rc2) to `main`, while `sbs` stays the 4.35 line IDEiL pins. Neutral pull-request texts.
- **R8-C1 Blueprint polish I.** The box around side-by-side blocks removed (`side-by-side.css` `.bp_sbs_grid`);
  consecutive blocks wrapped by Lean in a run element (`Render.lean` `renderSideBySideNode`) with **one divider
  through the whole run** (prose between blocks ends it); the `:target` highlight replaces the box as locator; light
  and dark tokens. Two or three rendered variants go to the owner (divider weight, spacing).
- **R8-C2 Blueprint polish II.** **One toggle on the prose side**, at "Proof [show]", opening prose and Lean proof
  together (Lean-only declarations keep a Lean-side toggle); a smooth height animation in `side-by-side.js`, with
  reduced motion respected and working without scripts; scripts stay in files (IDEiL's content policy). Animation
  variants go to the owner.
- **R8-D2 Review and merge.** Review RV-D by a non-author; merge commits after the sync; pins moved in IDEiL; test
  sites and the bundled generator rebuilt; flows checked on the published fork site and in IDEiL's web view.
  State: the owner merged the subverso (`main` <- `sbs-main`) and verso-blueprint (`v4.35.0` <- `sbs`) pull
  requests inside the forks; then pull requests #2 (`chore/subverso-release-line`), #3 (`fix/label-round-trip`) and #4
  (build-time math) of `eric-vergo/verso-blueprint`. The pins moved (VersoBlueprint `17d45f54`, on the trunk through #3;
  subverso `f53c070f` on `release/verso-v4.35.0`; verso `ea2e2ab3` `sbs`), the generator library and both
  test sites were rebuilt offline, and the site flows pass. The trunk's head `824254d1` (with #4) was tried:
  build-time math draws in IDEiL's web view under the content policy (flow `staticmath`), but the `codesite`
  and `policy` flows fail there, so the pin waits for a fix. The verso fork is held, untouched.
- **R8-L1 Carry-over.** BP6 (Create from Code), LB4, TX7 with lane 3, and the licence flags from round 7
  (verso-blueprint LICENSE, slide fonts, Graphviz/EPL) prepared for the owner; decisions 110, 111 and 112 apply
  (section 8).

The forks' old worktrees remain the owner's command to run. The one fork-side change the owner holds back waits for
the owner's word.

### Lane 3: LeAnTeX and PILean (seat O3 with S3)

- **R8-T0 Foundations.** A differential harness against the installed BasicTeX (`/Library/TeX/texbin`, no download):
  line breaks, hyphenation points, box sizes; an OpenType/CFF font reader in Lean; **the New Computer Modern licence
  packet for the owner**, with the download after the owner's yes.
- **R8-P0 PILean skeleton.** Private `eric-vergo/PILean` (package `pilean`, namespace `PILean`); colour, geometry and
  path types built on IDEiL's `Ideil/Core/PathFill.lean` and `Color.lean`; Pillow's licence checked at the source
  before any API is ported; a first SVG plot end to end.
- **R8-T1 Text-mode core.** Paragraphs with Knuth-Plass line breaking, Liang hyphenation (pattern licences checked),
  glue and penalties, macros (`\newcommand`, project macro files), fonts and sizes, lists and basic sectioning;
  parity with KaTeX kept for math (12,272 cases).
- **R8-P1 Raster and PNG.** An anti-aliased scanline rasteriser, a stroker (joins, caps, dashes), both fill rules,
  gradients and compositing; a PNG writer and reader with deflate, CRC and Adler in pure Lean; a Pillow-shaped
  `Image` and `ImageDraw` core; text through LeAnTeX's font reader.
- **R8-T2 Back ends.** SVG and HTML back ends for text and math; TX7 (build-time HTML in the forks, on local branches
  until publication).
- **R8-P2 Plots and graphs.** Axes, scales, ticks, and line, scatter, bar, histogram and function plots; legends;
  LaTeX labels through LeAnTeX; node-and-edge graphs with a layered layout in Lean; **style variants for the
  owner**, the craftsmanship bar being the owner's "manic levels".
- **R8-T3 Document layer.** Vertical lists and page breaking, counters and cross-references, floats and simple
  tables, paged SVG and HTML output. A PDF writer is not in this round.
- **R8-P3 Trust.** All four: (1) every image carries its source, Lean file and declaration, in SVG metadata or a PNG
  text chunk, with a "Source" link beside it; (2) images are built only by the site build (CI); (3) a SHA-256
  fingerprint (pure Lean) of spec and source in the file and in a manifest, with a checker; (4) a `Figure` spec as a
  Lean value with theorems tying it to the Lean object it shows (statements first: the plotted function is the
  definition; data points are the evaluated term; graph edges are the declared relation). Stated limit: the
  rasteriser works in floating point and is tested, not proved. A gallery.
- **R8-P4 Blueprint integration.** Figures in blueprint pages through an adapter package (local until publication,
  so the public forks do not depend on a private repository); in IDEiL an image shows "Generated by
  file:declaration" with a jump; reviews RV-T and RV-P; then **one publication question** to the owner.

### Cross-lane order

T0's font reader comes before P1's text; T1 before P2's labels; D2 before P4; I2 and I3 before I4. Everything else
runs in parallel from the start.

## 5. Verification

1. Per batch: its gate on the branch with main merged in; the hand-back says what was and was not run.
2. Rolling: S2's sentinel runs; reviews RV-A (IDE), RV-D (forks and blueprint), RV-T and RV-P, with a skeptic on
   every serious finding; QA passes on the product bundle; fixes go back to the owning seat.
3. Flicker: the recorded-drag measurement on the product bundle, before and after, kept in
   `docs/qa/round8/flicker/`.
4. End: `bash scripts/accept.sh` on both builds on a quiet machine, an independent final check on the final head,
   then a hand-test build (no install) and a short list for the owner: resize flicker, status bar and toggle,
   blueprint row, side-by-side blocks and the proof toggle, a PILean figure with its source link, a LeAnTeX text
   sample.
5. Not verifiable by agents, and said so each time: the feel of a real drag, real trackpad input, Finder views.

## 6. Stops that need the owner

1. The owner's list (R8-0), done as decisions 108-114.
2. New Objective-C, if the fix ladder needs it (evidence first).
3. The New Computer Modern licence yes.
4. Visual picks (divider, animation, plot styles).
5. Publication of LeAnTeX and PILean.
6. Installs.
7. Matters the owner holds back, and the one fork-side change held back by the owner.
8. Any macOS permission the capture tool needs; the overseer names the exact setting.

## 7. The end of the round

The report is `docs/NIGHT-REPORT-8.md`, followed by the hand-off and the clean-up of worktrees and processes. The
last step is to refresh `.claude/agents/ideil-*.md`, `docs/AGENT-RULES.md` and the overseer's memory.

## 8. Record of answers

### (a) The round-8 planning answers of 14 November (choice UI)

- LeAnTeX goal: a LaTeX typesetter for documents, text-mode core first.
- Flicker symptoms: jumps, stretch and blur, pane jitter.
- PILean: plots, vector canvas, graphs; SVG and PNG; private `eric-vergo/PILean`.
- Carry-over: all of it, behind the new items.
- Divider: spans a run of consecutive blocks.
- Toggle: on the prose side.
- Forks: one pull request per fork, sync then merge commits; verso from a 4.36 copy.
- Image trust: all four measures.
- Publication: when the reviews pass, with one question.
- Status bar: hidden by default, with a toggle.
- Lanes: everything in parallel.
- New Computer Modern: after the licence is shown.
- Objective-C: none new at first.
- Drag test: a real guarded drag with recording.
- Blueprint row: slim, with arrows only.
- Docs: per batch.
- Token tracking: none.

### (b) Decisions 108-114 from the owner's list

108. **Changed to VS Code's behaviour:** 1.1 Find in Files searches as you type; 1.9 full Unicode case folding in
   search; 1.2 workspace-symbol search waits 200 ms; 1.7 scroll bars in the quick pick, pickers, Library page and
   designer list; 1.8 a press on the long-line marker shows the whole line; 1.6 the OUTLINE section can be any
   height; 1.11 the current-line outline in the unfocused group and the most important child's git colour on
   folders; 1.10 C1 marks for U+0085 only, the outline on the text's edge, and the find widget may run past a narrow
   group's edge; 1.15b the restricted banner reads a theme's `banner.*` keys and panel tabs get an overflow menu.
   Routing: these items go to lane 1, R8-I3 for the chrome ones and R8-I6 for the rest.
109. **Kept as IDEiL does them:** 1.3, 1.4, 1.5, 1.12, 1.13, 1.14, 1.15a, 1.16, 1.17, 1.18, 1.19, 1.20, 1.21, 1.22,
   1.23.
110. verso-blueprint's missing LICENSE: decide at the release audit.
111. verso-slides' seven theme fonts: dropped from the bundle. Routing: R8-L1.
112. Graph layout: `dot` stays optional now; the generator switches to PILean's layered layout in Lean when it is
   ready and measured.
113. The 516 small defaults: the twenty most noticeable, in one dialog (an agent picks them; the rest stay as
   built). Not asked and kept for the release audit: 3.3 (Graphviz WebAssembly under the EPL), 3.5 and 3.6 (LeAnTeX
   in Credits, and publication), 3.7 (GMP). Section 2 of the owner's list: 2.4 is stale; 2.5 is batch R8-I5; 2.1,
   2.2, 2.3 and 2.6 look answered by later round-7 packages (FX16b, FX16a, FX-THb, BP4 and FX-BP) but are not
   verified, so R8-I6 verifies each; 2.7 stays text only.
114. **The twenty most noticeable small defaults** (the list with alternatives is in
   the overseer's records). Changed, six: (a) a build the user starts by hand runs at normal priority, and
   automatic builds stay low; (b) the infoview shows "waiting for Lean..." instead of the old goals while the check
   has not reached the caret's line; (c) in a trusted folder, `lean` and `lake` typed in the terminal panel follow
   the project's toolchain, restricted folders stay as now, and nothing may bring back a pre-trust run of
   folder-chosen programs (S-16); (d) "Stay restricted" is remembered on disk per folder and stops asking (Manage
   Trust undoes it); (e) Help > Documentation opens the manual directly with the books linked at its top, and the
   listing stays reachable through the Library; (f) Follow macOS Appearance stays on across launches once switched
   on. The other fourteen are kept as built, among them: Esc may close a designer tab, 3:1 lines in the IDEiL
   themes, References order, parked workers, the trust prompt without a parent checkbox, the restored-tab notice,
   lazy worker start, site generation without asking, the Stats page last, Library Update, and the window-wide
   import preview. Routing: all six go to lane 1's R8-I6, with (c) and (d) getting a non-author security re-check;
   the remaining small defaults stay as built.
