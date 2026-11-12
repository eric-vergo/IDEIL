# Round 7: opportunities, the shape of the round, and the decisions it needs

Planning agent D (Opus), 2026-11-12, branch `wt-r7d` from main `cce81b88`. **For Eric, to be read cold.** It is
the starting point of the down-select: what the fifteen research documents of round 7 found, what they found
together that none of them says alone, which of their claims hold up in the code, every candidate work item in one
table, three possible shapes of the round, and the questions only you can answer.

Sizes are relative — **S** small, **M** medium, **L** large — and order is by dependency only. There are no time
estimates in this document; where a research document still carries one (FRO-ROADMAP's effort legend), ignore it:
the sizes below replace it.

Words used: a **slot** is one of the three Opus agents of the round (each with one Sonnet helper); a **gate** is a
check that fails the build; **parity** means the feel and speed of VS Code with the lean4 extension on the same Mac,
file and window; the **forks** are your copies of verso, subverso and verso-blueprint.

Pending input: `SCALE-PNT.md` (the first scale test, on PrimeNumberTheoremAnd) was still being written when this
document was finished (its agent was measuring reference timings). Nothing below depends on it; read it beside
section 4's Q rows when it lands.

---

## 1. One-page overview: what the research found

| # | Finding, in plain words | Where |
|---|---|---|
| 1 | **The jumpy, click-losing mouse wheel is fully explained by IDEiL's own code**: all wheel movement within one frame is summed into one event, and every pane then scrolls exactly 3 lines per event whatever the size. Five quick notches scroll 3 lines; a trackpad's tiny momentum deltas scroll 3 lines every frame. The size is already measured and passed to Lean; only the tab strip uses it. The fix is small (S) and needs no new design. | VSCODE-PARITY §4, PERF-PARITY §3.1; verified here (§3) |
| 2 | **Outside live resize, IDEiL draws at most 60 frames a second** (`SetTargetFPS(60)`), on a 120 Hz display, and a key that wakes the idle loop is drawn one frame late. The work per frame is 3–4 ms; the latency is waiting, not work. | PERF-PARITY §3.2; verified (§3) |
| 3 | **Text moving sideways during a resize has one confirmed cause**: every resize resets the horizontal scroll to column 0 and recomputes it for the caret. The "Explorer changes width" path you suspected was not found by anyone at ordinary widths (nor by me); it needs measuring, not guessing. | VSCODE-PARITY §2; §3 below |
| 4 | **VS Code's layout is point-first and priority-based**: the editor absorbs every resize; the side bar keeps its pixel width until the editor is at its minimum. IDEiL's layout is cells-first with points following. Porting the small `splitview.ts` algorithm (logic, not text; MIT) is the principled layout rework you asked for (M), and it reverses round 5's "cells first" decision for the GUI. | VSCODE-PARITY §1–2 |
| 5 | **Opening a project runs its code, with no trust prompt** — the lakefile during setup, the file's `#eval`/`initialize` in the engine, and `git status` with the folder's own git configuration on the first frame. VS Code asks first. Workspace trust (M) is the one real fix; six small server, web-tab and file fixes should be made whatever else is chosen. | SECURITY |
| 6 | **IDEiL's parsers are robust; one function is a denial-of-service**: a quick fuzz of 14 parsers found no crash, but `.gitignore` matching is exponential (×4 per `*`; verified by running here). A repository's `.gitignore` is untrusted input. | HARDENING; §3 |
| 7 | **A pure-Lean KaTeX is feasible and fast**: a 230-line spike matches KaTeX's box sizes to 1e-4 em and lays a formula out in 2.4 µs (KaTeX in the web view: 18 ms warm, 717 ms cold). The work is volume (L), shippable in stages behind today's KaTeX as fallback; the first two stages live outside IDEiL entirely. | TEX-RENDERER |
| 8 | **Any built Lean 4.35 project can get a blueprint with no change to it**: an extractor read Rokicki's whole environment (Mathlib included) in 4 s and every own declaration, docstring, sorry flag and dependency edge in 0.26 s. The same data gives the dependency graph, API pages and a node page with **LaTeX beside Lean when there is LaTeX, Lean always** — your ask. The black box on the graph page is very likely Verso's search-highlight bar (a quick check for you). | AUTO-BLUEPRINT |
| 9 | **Proofs about the IDE are cheap where the code is shaped for them**: eight theorems about the unchanged app code (undo, cursor clamping, "the server's path resolution never yields `..`") took a small spike. What blocks more is loops (`while` compiles to a `partial` loop), not IO. Proving the security fixes is the best value. | PROVABLE-PROPERTIES |
| 10 | **The command-line binaries already build byte-identically in two folders**; the only account-specific byte is your home path in one assertion string; the GUI has one unpinned input (Homebrew raylib). Reproducible, verifiable releases are a short step (M). | DOCS-CODE-PROVENANCE-BUILDS |
| 11 | **Background builds slow the active file by 25–100 %, and macOS QoS classes fix it completely**; IDEiL sets no QoS today. 4 of 7 flagship projects are on other toolchains, where IDEiL's external engine has no hover, definition, references or completion — so a scale campaign today would mostly measure that gap. | SCALE-TESTING |
| 12 | **The FRO's roadmap plays to IDEiL's strengths**: all six kernel checkers and `lake check` / `lake comparator` ship in the 4.35 toolchain IDEiL already uses; a trust panel over them is S–M with no collision risk. The formatter is still unshipped (do not write one). | FRO-ROADMAP, TOOLS |

Also found: the offline library is mostly a licensing question (Mathematics in Lean, TPIL and the Reference are
Apache-2.0 and can be served by IDEiL's own Verso pipeline; the Natural Number Game is playable natively only if you
download GameServer, which is GPL) — OFFLINE-LEARNING. Windows and Linux are reachable (the Lean core is portable;
the work is the five POSIX shims on Windows and the macOS-only GUI pieces) — PORTING. Of the non-Lean code, only the
math renderer and the tooling (gates, generators) pay to port — NON-LEAN-PORTING. The manual already references the
code by name; it lacks real excerpts, which SubVerso can provide — DOCS-CODE-PROVENANCE-LITERATE.

## 2. What the individual documents did not see

### 2.1 Combinations across topics

**One "feel" programme, one new primitive.** The resize fix (1a), the wheel fix, frame pacing, the point-first
layout and pixel scrolling are one programme, not five patches, and they share one missing primitive: **positions
finer than a cell**. Pixel scrolling needs a sub-row offset on the editor tile (VSCODE-PARITY 2c); the pure-Lean math
renderer needs glyphs and rules at 1/64-point positions (TEX-RENDERER §6.1); the point-first layout needs pane edges
in points with cells derived. Design that primitive once — a fractional origin per tile and a fractional glyph/rule
op in the `ChromeOp` family — and all three use it. Order inside the programme: measure → keep scroll on resize →
size-aware wheel → display-rate pacing and early input poll → point-first layout → pixel scroll. Each step is
shippable and testable on the stub backend.

**Math and feel are linked.** Today a formula's bitmap arrives frames after the line is first drawn, and the line is
laid out again at the bitmap's size (TEX-RENDERER §1; display math gets its own rows). Scrolling into a math-heavy
region therefore re-lays-out lines after they appear: content can move after the scroll stops. Nobody measured this;
it is a plausible part of "jumpy" in docstring-heavy Mathlib files. The synchronous Lean layout (TexMath stage 3)
removes it by construction. Also: TEX-RENDERER's frame budget says "one 60 Hz frame" — under the parity goal it
should be one frame at the display's rate (8.3 ms at 120 Hz).

**One renderer for editor, hovers, sites, books and the auto-blueprint.** TexMath's web back end (stage 5) renders
math at site build time without JavaScript. The same function then serves the IDEiL manual, real blueprints,
generated blueprints (API pages and the LaTeX column of node pages), and every Verso book of the offline library
(TPIL, the Reference) — one KaTeX version instead of two (0.19.1 in the app, 0.16.22 in the Verso sites). Stage 5 is
independent of stages 3–4, so the reach side can start before the feel side touches the GUI's drawing.

**Security shapes three other plans.**
- *The auto-blueprint extractor runs project code.* AUTO-BLUEPRINT says "read-only, without touching" the project,
  and that is true for its files — but loading an environment with its extensions needs
  `enableInitializersExecution` (its own §2), which runs the project's `initialize` code, and it maps the project's
  prebuilt `.lake` artefacts, which SECURITY's threat model lists as author-supplied. So the extractor is "opening the
  project" in the trust sense: it belongs behind workspace trust, and in the supervised worker process, not in the
  editor's own process (HARDENING §5: the embedded engine is for trusted code only). The same holds for the native
  game player (OFFLINE-LEARNING: it reads level data from the game's compiled environment).
- *Workspace trust has one chokepoint to design for.* Every subprocess IDEiL starts goes through a few `Cmd`s
  interpreted in `Ideil/UI/App/Jobs.lean` and the engine bridge. A pure predicate `allowed : Trust → Cmd → Bool`
  applied there is easy to test and to prove ("in restricted mode no Lake, engine, git or blueprint process is
  started"), and new features cannot forget it. Spreading `if trusted` checks over features would be neither.
- *Porting inherits the server and trust design.* The server hardening (realpath containment, `Host` check, a random
  path token) is pure Lean over one `realpath` shim, so it carries to Linux and Windows unchanged; the trust record
  belongs in `IDEIL_HOME`, which PORTING's `Platform` record already has to place per OS.

**Proofs about exactly the flagged code.** The findings of SECURITY and HARDENING are the natural first theorems,
each small once the fix has the right shape:

| Finding | Theorem after the fix | Shape the fix must have |
|---|---|---|
| S-2 symlinks served | every file `respond` reads is inside the root's real path | `respond` takes its file system as a record (`stat`, `realpath`, `read`) |
| H: exponential glob | the linear `globName` agrees with the old definition (on a fuel version) and runs in O(|p|·|s|) steps | the old one restated with fuel |
| S-9 `..` toolchain | the toolchain directory is a single path component under `toolchains/` | validation as a pure function |
| S-5/S-6 gestures | a jump or external open is emitted only after a recorded press | the decision in Lean, not in the Objective-C delegate |
| S-1 trust | restricted ⇒ the job interpreter starts no subprocess | the chokepoint above |
| wheel (new code) | the accumulator never loses distance: total scrolled + remainder = total delta | a pure accumulator |
| layout (new code) | pane sizes sum to the window; minimums hold when the window allows; a resize changes only the high-priority view while it is above its minimum; path independence without clamping | the `SplitView` port as a pure function |

VSCODE-PARITY already calls its layout properties "theorems in waiting"; the point is to write the new feel code so
that they are provable on arrival (structural recursion, no `while`; PROVABLE-PROPERTIES recommendation 3), not to
retrofit.

**Lean-script gates + reproducible builds + provenance are one chain.** NON-LEAN-PORTING measured that a Lean script
starts in 0.19 s (0.63 s with `Lean`), which removes the reason the gates are Python and shell. A gate written in Lean
can *import* what it checks (the layer table, the feature registry, the purity ledger's parser), so it cannot drift.
The same Lean code can then hash the build inputs and outputs (DOCS-CODE-PROVENANCE-BUILDS's manifests), power the
in-app "Verify This Build", check the literate excerpts' `{file}` / `{cfun}` roles against the ledger
(DOCS-CODE-PROVENANCE-LITERATE), and run the proofs package's axiom allow-list (PROVABLE-PROPERTIES). One chain: the
source hash names the build inputs, which name the outputs, which the manual's excerpts and the proved theorems were
checked against. Each link is S–M; the chain is the showcase.

**QoS before scale; the external engine before both.** The scheduling study shows that without QoS classes a
concurrent build costs the active file 25–100 %; a scale campaign run before QoS would measure a product nobody
intends to ship. And with 4 of 7 flagship projects on other toolchains, the external engine's missing hover,
definition, references and completion would dominate any campaign. Toolchain churn makes this permanent, not
temporary: after a bump to 4.36, the 4.35 projects (FLT, Sphere Eversion, PNT) become the "other toolchain" ones. So
closing the external-engine gap through `lean --server`'s standard LSP methods is the durable answer (SCALE-TESTING
§5), and it is also a prerequisite for *feature* parity with VS Code on most real projects.

**Trust and the offline library meet.** Library items (Mathematics in Lean, games) are Lake projects someone else
wrote; a "Get" that fetches a pinned commit is the natural moment to record trust for that folder, with the licence
shown at the same time.

### 2.2 What IDEiL has that nothing else in the Lean ecosystem has, and how to make it visible

| Capability | Today | Make it visible |
|---|---|---|
| Lean engine *inside* the editor (embedded) and a supervised worker; native infoview; no LSP needed on its own toolchain | works; invisible to a user | status bar shows it; a Welcome card "how IDEiL runs Lean" |
| Every save re-checked by an independent kernel (con-leche by default) with per-declaration marks | works | **trust panel** over all six shipped checkers + `lake check --from-export` + `lake comparator` (E1, E2): the most distinctive feature relative to the FRO's own direction |
| An offline manual whose API reference links into the IDE's own shipped source, with one build identity everywhere | works | "Verify This Build" in About (R3); excerpts of real code in the Architecture chapters (L1) |
| Blueprints built incrementally and served in-app, with jumps both ways | works for blueprint projects | auto-blueprint for *any* built project (B1–B3): open a folder, see its dependency graph |
| Rendered TeX inside Lean comments and docstrings in the editor | works (KaTeX bitmaps) | instant math, math in hovers and the infoview (TexMath stages 3–4) |
| Theorems about the IDE's own code | spike (8) | `proofs/` package as a gate and a generated manual chapter "Proved properties" (V1, V8): no other IDE ships proofs about its own server |
| 94.8 % Lean product; byte-identical command-line builds | measured | the purity and reproducibility numbers on the This Build page |

### 2.3 Cheap wins (S, low risk, visible)

Documentation button in the activity bar (P1, checked: one more `Item` in `Ideil/UI/PxSide.lean`, the Blueprint
button already uses the `book` codicon, so Docs needs another); keep the scroll on resize (F1); size-aware wheel
(F3) and wheel scrolls the view, not the selection (F5, new); the Lean thread at user-interactive QoS (F12, one
call); the linear glob (H1); the six "fix regardless" security items (S2–S7); `lake comparator` beside the in-editor
audit (E2); `lake lint` rows in Problems (E10); `lake shake` as "Remove Unused Imports" (E12, also closes round 6's
umbrella-import item); the Welcome logo above the title (round 6 (g) 6); the black-box fix once you confirm its cause
(P3); your theme tweaks folded into the default theme once you supply the file (P4).

### 2.4 Contradictions and overlaps between documents

| # | The two sides | Which I believe, and why |
|---|---|---|
| 1 | VSCODE-PARITY §5 treats IDEiL's render scheduling as "equivalent" and notes that input ends the idle wait; PERF-PARITY §3.2 says frames are capped at 60 and input is drawn a frame late | **PERF-PARITY.** `c/ideil_gui.c` calls `SetTargetFPS(60)` at window creation, and the idle wait only peeks the waking event (`dequeue:NO`). Both statements are true at once: input wakes the loop, but the loop then paces at 60 |
| 2 | AUTO-BLUEPRINT: extract "in-process in the engine, read-only, without touching the project"; SECURITY: opening a project runs its code | **SECURITY**, for the reason in §2.1: the extractor needs initializer execution and loads author-supplied artefacts. Run it behind trust and in the supervised worker; keep everything else of the design |
| 3 | PERF-PARITY's first recommendation bundles pixel scrolling into the wheel fix and suggests one wheel event per OS event; VSCODE-PARITY separates the size-aware wheel (S) from pixel scrolling (M) and keeps the per-frame sum | **VSCODE-PARITY's order.** The per-frame sum loses no distance once its size is used, and one event per OS event would multiply reducer passes for nothing. The size-aware step alone removes both symptoms; pixel scrolling touches the hit map and the cursor and should come after the layout work. Two details to keep: the C packer caps a frame's wheel at 655 steps and quantises to hundredths of a step (`c/ideil_gui_input.c`), harmless in practice |
| 4 | VSCODE-PARITY 1a: "do not call `ensureVisible` from `resize`"; the code's own docstring says the reset is deliberate ("text that fits after the window grew is shown from its start") | **Both, with a clamp.** VS Code keeps `scrollLeft` and clamps it to the content's scroll width; IDEiL has no content-width notion today. 1a needs "the widest visible line" (cheap) to clamp, or the old intent is lost |
| 5 | FRO-ROADMAP recommends lean-beam (after a 4.36 bump) as a route to the external engine's missing features; SCALE-TESTING says those are plain LSP methods of `lean --server` | **SCALE-TESTING.** The LSP route works today on every toolchain and needs no beta interface; lean-beam stays the right thing for hosting AI agents |
| 6 | NON-LEAN-PORTING recommends gates and generators as Lean scripts; `docs/PURITY.md` says tooling "is not ported to Lean: it must run before anything is built" | **NON-LEAN-PORTING's measurement** removes the premise (a Lean script needs no build). But it is a change to a written rule, so it is your decision (§6, Q21), and it is L — not for this round |
| 7 | SECURITY S-12: test hooks only in test builds; the acceptance suite drives bundled apps | **Compatible**: `bundle-app.sh --test` already exists as a flavour; the product bundle drops the hooks. Do it before any public release, not now |
| 8 | TEX-RENDERER and PORTING both add font loading (KaTeX faces; bundled monospace and UI faces with stb) | **Overlap, not conflict**: one face table in the GUI back end, used by both; plan it once |
| 9 | FRO-ROADMAP's effort legend uses time units | ignored; every size here is relative |

### 2.5 What all three agents missed

- **The wheel moves the selection, not the view, in several lists.** In the panel lists (`RunPanel.lean`: `select
  (sel ± 3)`), the Welcome page (`RunWorkspace.lean`: moves the cursor) and the popup lists, a wheel step changes the
  selected row. In VS Code the wheel scrolls the viewport and leaves the selection alone. Confirmed by reading; F5.
- **There are about fourteen wheel consumers**, each with its own literal step (`Reduce`, `RunTree`, `RunPick`,
  `RunMouse` with a literal 3, `RunPanel`, `RunWorkspace`, `RunDialog`, `RunScratch`, `RunTerminal`, `RunImage`,
  `RunMenu`, `RunNav`, `ThemeEditor`, the tab strip). The wheel fix must be one helper used by all of them, or the
  feel will differ by pane.
- **Feature parity has no owner.** VSCODE-PARITY is about feel; nobody listed the lean4 extension's infoview features
  (goal diffs, pinning, hovers inside goals, widgets) against IDEiL's. TOOLS calls it an S checklist; it should exist
  before anyone claims parity (E18).
- **Accessibility.** VS Code has a screen-reader mode; IDEiL draws its own pixels and exposes nothing to VoiceOver.
  Not proposed for this round, but it is a parity gap that a pixel-drawn UI cannot close cheaply later.
- **Trust changes every test.** Every suite opens projects. The trust design must include the test side from the
  start: fixtures pre-trusted through the isolated `IDEIL_HOME`, plus the marker-file test that restricted mode runs
  nothing (SECURITY §4). Also your existing recent projects: a one-time migration that trusts them avoids a prompt on
  every project you already use.
- **The release-rights audit gains two derivative works this round**: a logic port of Code-OSS layout and scrolling
  (MIT) and a port of KaTeX (MIT). Both need their notices from the first commit. Checked: the style gate requires the
  Lean file header to be exactly four lines, so the MIT credit cannot go there; it goes in the module docstring and
  `docs/THIRD-PARTY.md` (resolves VSCODE-PARITY's last open question).
- **Measuring needs no GUI input but does need instrumentation first**: `IDEIL_GUI_LIVE_LOG` and `IDEIL_GUI_TRACE`
  should log, per frame, the editor's text x, the side bar card width, `scrollCol`, the wheel delta and its
  remainder, and the frame's start and swap times. That is the first package of the feel programme (F2), because it
  turns your hand observations into numbers the gates can hold.
- **Nobody covered two of your asks**: the Documentation button and folding your theme tweaks into the default theme.
  Both are S (P1, P4). The theme file is in `~/.config/ideil/`, which agents may not read: please supply a copy.

## 3. Load-bearing claims, checked

"Confirmed by reading" means I read the code at `cce81b88`; "by running" means I ran it (unit level, no GUI).

| Claim (document) | Result | Evidence |
|---|---|---|
| Wheel offsets are summed per frame into at most one event per direction (VSCODE-PARITY, PERF-PARITY) | **confirmed by reading** | `c/ideil_gui_mbtn.c` `on_scroll`: `g_wx += dx; g_wy += dy`; `ideil_gui_take_wheel` resets; `c/ideil_gui_input.c` pushes one `wheelUp`/`wheelDown` word with the size in bits 8–23, capped at 655 steps |
| The editor scrolls 3 lines per event whatever its size; only the tab strip uses the size | **confirmed by reading**, and extended | `Ideil/UI/Reduce.lean` `wheelLines := 3` and the `.wheelUp \| .wheelDown` arm; `RunSplit.wheelPts` is the one size-aware consumer; about fourteen consumers in all, some moving the selection (§2.5) |
| GLFW multiplies precise (trackpad) deltas by 0.1 | **could not confirm** | raylib is linked from Homebrew as a static library; its GLFW source is not on this machine. Both documents read GLFW's master copy, not 6.2 |
| 60 fps cap outside live resize | **confirmed by reading** | `c/ideil_gui.c` `ideil_gui_init`: `SetConfigFlags(… FLAG_VSYNC_HINT …)` then `SetTargetFPS(60)` |
| The idle wait only peeks the waking event, so input is handled a frame late | **confirmed by reading** (the peek); the extra frame's latency **could not confirm** (not timed) | `c/ideil_gui_idle.m`: `dequeue:NO`, "raylib's next PollInputEvents takes it" |
| Every resize resets the horizontal scroll and lets `ensureVisible` recompute it | **confirmed by reading** | `Ideil/UI/State/Layout.lean` `resize`: `ensureVisible ({ s with cols, rows }.setScroll s.scrollLine 0)`; the docstring states the intent |
| The side bar changes width with the window only through cell clamps that do not fire at ordinary widths | **confirmed by reading; the Explorer path you see could not confirm** | `Layout.sidebarWidthFor` clamps to `cols / 2`; `layout` uses `sidePt` only when the cells equal the preference; `PxFrame.fitGrid` falls back to `cols0` when a re-laid-out width differs. I also checked the grid-extra path (`setGridExtra`): it sizes window requests only, it does not place panes. No trigger at widths above about 60 text columns. Live frames (`IdeilGui/Loop.lean` `liveResize`) go through the same `resize`, so 1a applies to them too |
| The site server follows symbolic links and checks no `Host` | **confirmed by reading** (agent C also ran it) | `Ideil/Project/Serve.lean` `respond`: `stat` / `readBytes` on `root / segs` with no real-path check and no header inspection |
| One OS thread per connection, no cap | **confirmed by reading** | `Serve.listen`: `IO.asTask (prio := .dedicated) (serveConn root c)` per accept |
| `.gitignore` glob is exponential | **confirmed by running** | a copy of `Ideil/Project/Ignore.lean` `globName` under the 4.35.0 toolchain's interpreter (scratch folder, outside the repository), pattern `*a`×k + `*b` against `a`×2k: k = 8 → 27 ms, 9 → 105, 10 → 409, 11 → 1,618, 12 → 6,411 ms (×4 per star; the compiled app is faster per step, the growth is the same) |
| git runs with the folder's own configuration, on the first frame | **confirmed by reading** | `Ideil/Project/Git.lean` `git`: env sets only `GIT_OPTIONAL_LOCKS`, `LC_ALL`, `GIT_TERMINAL_PROMPT`; `Ideil/UI/RunGit.lean`: a status is wanted on the first frame, save and focus |
| Opening a `.lean` file runs `lake --no-build setup-file` | **confirmed by reading** | `Ideil/Project/Setup.lean` `computeSearchPath` → `computeOleanPath`; that Lake elaborates `lakefile.lean` for this is Lake's design (not re-run) |
| The embedded engine enables initializer execution | **confirmed by reading** | `Ideil/Engine/Embedded.lean`: two `unsafe Lean.enableInitializersExecution` |
| `lean-toolchain` = `..` resolves to elan's proxy directory | **confirmed by reading** | `Workspace.elanDirName` replaces `/` and `:` only; `toolchainBin?` accepts any directory holding `bin/lean`, and `~/.elan/toolchains/../bin` is elan's own `bin` |
| IDEiL sets no QoS class anywhere | **confirmed by reading** | no `qos` in `c/`; `ideil_sys.c` spawns with `posix_spawnp` and default attributes |
| Recovery copies next to the file; `/tmp` stderr log with `freopen(…, "a")` | **confirmed by reading** | `Ideil/UI/App/Files.lean` `recoveryPath`; `c/ideil_gui_main.c`, `c/ideil_term.c` |
| An MIT attribution line can go in a Lean file's header (VSCODE-PARITY, open) | **confirmed by reading: it cannot** | `scripts/style-check.py` `check_header`: the header must be exactly the four lines |
| A Documentation button is a small addition | **confirmed by reading** | `Ideil/UI/PxSide.lean`: `Item` has explorer, search, scm, blueprint, settings; `actionAt?` maps each to a command |
| The black box is Verso's search-highlight bar | **could not confirm** (needs your view) | reproduced by agent B in Chromium only |
| Fuzz, scheduling, extractor, spike, two-folder build figures | **not re-run** | agents' raw outputs are committed under `a/`, `b/`, `c/` |

## 4. Candidate work items

Columns: **id**; **what**; **value** (who benefits, how); **size**; **risk**; **after** (dependencies); **source**.
**P** in the id column marks a prerequisite of the VS Code parity goal; **!** marks a security or hardening item to
fix whatever shape is chosen. Sources: VP VSCODE-PARITY, PP PERF-PARITY, SE SECURITY, HA HARDENING, ST SCALE-TESTING,
PR PROVABLE-PROPERTIES, PB DOCS-CODE-PROVENANCE-BUILDS, PL DOCS-CODE-PROVENANCE-LITERATE, TX TEX-RENDERER, AB
AUTO-BLUEPRINT, NL NON-LEAN-PORTING, PO PORTING, FR FRO-ROADMAP, TO TOOLS, OL OFFLINE-LEARNING, R6 NIGHT-REPORT-6,
D this document.

### Feel and performance

| id | what | value | size | risk | after | source |
|---|---|---|---|---|---|---|
| F1 P | keep `scrollCol` / `scrollLine` on resize, clamped (needs the widest visible line) | you: text stops sliding during a resize | S | low | — | VP 1a, D |
| F2 P | per-frame instrumentation: text x, side bar width, `scrollCol`, wheel delta and remainder, frame start / swap | everyone: hand observations become numbers; gates possible | S | low | — | VP §8, PP, D |
| F3 P | one size-aware wheel helper with a remainder, for all ~14 consumers (50 pt per notch, precise deltas in points) | you: no lost notches, no 3-line jumps | S–M | low | F2 | VP 2a, PP |
| F4 P | precise / phase / momentum flags from `NSEvent` (≤ 40 lines Objective-C, one ledger row) | trackpad momentum treated as such; no guessing | S | low | F3 | VP 2b, PP |
| F5 P | the wheel scrolls the viewport, not the selection, in panel lists, Welcome and popups | feel matches VS Code everywhere | S | low | F3 | D |
| F6 P | draw at the display's rate while something moves (replace `SetTargetFPS(60)`; display-link pacing), idle unchanged | half the latency and twice the smoothness on 120 Hz | S–M | medium (power; idle CPU gate) | F2 | PP |
| F7 P | poll input at the start of a frame (dequeue the waking event) | one frame less key latency | S–M | medium (raylib's poll inside `EndDrawing`) | F6 | PP |
| F8 P | point-first `SplitView` layout for the GUI (priorities, mins, snap), cells derived; terminal runs it in cells | panes behave like VS Code's on every resize; one layout pass instead of `fitGrid`'s search | M | medium–high (goldens re-baselined once; many stub tests) | F1, your decision Q2 | VP 1b |
| F9 P | pixel scrolling with a sub-row offset (editor first, then panes); hit map and cursor follow | smooth trackpad scrolling | M | medium | F3, F8, the sub-point primitive | VP 2c, PP |
| F10 | scroll-blit and single-pass layout | fewer pixels per scroll | M | low | F9; only if F14 shows a need | VP 3 |
| F11 | dirty-rectangle or per-pane cache | headroom at 4K and two groups | M | medium | only if F14 fails there | PP §3.3 |
| F12 P | QoS: the Lean thread user-interactive; the active worker user-initiated; builds utility / background | typing and goals unaffected by builds (measured: idle speed restored) | S | low | — | ST |
| F13 P | the side-by-side harness: a pinned VS Code in a scratch folder (≈ 150 MB download), CDP driver, ScreenCaptureKit capture | parity becomes a measured row, not a claim | M | medium (download; never the installed VS Code) | F2; a fast connection | PP §1 |
| F14 P | parity gates in `accept.sh`: wheel distance, frames per second while scrolling, key → swap | regressions caught | S | low | F2, F3, F6 | PP |
| F15 | smooth-scroll animation as an off-by-default setting | for those who want it | S | low | F9 | VP |
| F16 | one sub-point primitive: fractional tile origins, fractional glyph / rule ops (shared with TexMath) | designed once for F9 and T3 | S–M | low | F8 | D |

### Your product asks

| id | what | value | size | risk | after | source |
|---|---|---|---|---|---|---|
| P1 | Documentation button in the activity bar (opens the manual; its own icon) | you asked | S | low | — | D |
| P2 | graph node click → node page: LaTeX beside Lean when there is LaTeX, Lean always — for real blueprints in the verso-blueprint fork's preview panel | you asked; works without the extractor | M | medium (fork) | — | AB §5 |
| P3 | the black box: fix in the Verso fork once its cause is confirmed | you asked | S | low | your quick check (Q23) | AB §7 |
| P4 | fold your theme tweaks into the default theme | you asked | S | low | your `theme.conf` copy (Q24) | D |

### Trust, security and hardening

| id | what | value | size | risk | after | source |
|---|---|---|---|---|---|---|
| S1 | workspace trust: per-folder record in `IDEIL_HOME`, restricted mode (no Lake, engine, git, blueprint), banner, one chokepoint, tests incl. pre-trusted fixtures and a migration of recent projects | the only fix for "opening runs code" | M | medium (touches every suite's flow) | Q8 | SE S-1, S-4, D |
| S2 ! | server: real-path containment, `Host` / `Origin` checks, random path token, 32-connection cap, whole-request deadline | closes symlink reads and DNS rebinding | S | low | — | SE S-2, S-3 |
| S3 ! | git hardening: `-c core.fsmonitor=false`, `--no-textconv` on `show` / `diff` | defence in depth even when trusted | S | low | — | SE S-4 |
| S4 ! | web tabs: gestures fail closed; external opens only after a recorded press; per-tab rate limit | no script-driven jumps or browser floods | S | low | — | SE S-5, S-6 |
| S5 ! | reject `.` / `..` and dot-leading toolchain names | no elan proxy on a crafted project | S | low | — | SE S-9 |
| S6 ! | stderr logs with `O_NOFOLLOW`, mode 0600, in the user temp dir, never `/tmp` | no symlink planting | S | low | — | SE S-8 |
| S7 ! | recovery copies under `IDEIL_HOME/recover/`, mode 0600 | unsaved text never lands in a repository | S | low (tests that expect `<file>.ideil-recover` change) | — | SE S-11 |
| S8 | visible markers for bidirectional and invisible characters, plus a Problems row | code reads as Lean checks it | S–M | low | — | SE S-10 |
| S9 | test hooks only in `--test` bundles; "test mode" in the title when one is set | no persistence via `launchctl setenv` | S–M | low | before a release | SE S-12 |
| S10 | `-ffile-prefix-map` for the toolchain path | no account name in binaries; reproducible across accounts | S | low | before a release | SE S-13, PB |
| S11 | C1 controls to U+FFFD in the terminal editor | safety margin | S | low | — | SE S-14 |
| H1 ! | linear `.gitignore` glob, property test against the old one | removes the denial of service | S | low | — | HA |
| H2 ! | caps: `LineReader` max line and linear append; LSP `Content-Length` cap; whole-file reads streamed | no memory blow-up from hostile `#eval` output | S | low | — | HA |
| H3 | `LeanTests/Fuzz`: generators, oracles, shrinking, fixed-seed stage in `qa.sh`, a long run, regressions as fixtures | parsers stay robust | M | low | — | HA §3 |
| H4 | sanitizer builds of the C layer (ASan + UBSan; TSan on live resize) | the C layer has never been checked | M | low | — | HA §4 |
| H5 | crash-recovery drill; main-thread heartbeat; RSS in the trace | evidence for "it froze" reports | S–M | low | S7 | HA §5 |
| H6 | unify the two percent-decoders | one behaviour on bad input | S | low | — | HA |

### Proofs

| id | what | value | size | risk | after | source |
|---|---|---|---|---|---|---|
| V1 | `proofs/` package, `qa.sh` stage, axiom allow-list | proofs become a gate | S | low | — | PR |
| V2 | security tranche: containment over an FS record, source-link guards, `jsStr`, `encodeSegment`, toolchain name, trust chokepoint | the fixes become guarantees | M | low | S1, S2, S5 | PR, D |
| V3 | undo / buffer tranche | data-loss properties | M | low (`splitOn` lemmas may need Batteries) | V1 | PR |
| V4 | `SplitView` properties and the wheel accumulator as theorems | the feel code arrives proved | S–M | low | F3, F8 | D |
| V5 | glob equivalence (fuel) | the DoS fix is correct | S | low | H1 | PR |
| V6 | rule for new pure code: `for` ranges or structural recursion, no `while` | keeps the door open | S | low | — | PR |
| V7 | generated manual chapter "Proved properties" | visible | S | low | V1 | PR |
| V8 | lexers partition the line; regex VM agrees with a semantics in linear steps | deep properties | L | medium | V6 refactors | PR |

### Provenance and tooling

| id | what | value | size | risk | after | source |
|---|---|---|---|---|---|---|
| R1 | input and output manifests in every bundle; identity hash over the input manifest | anyone can check a build | M | low | — | PB |
| R2 | raylib pinned by version and hash (or vendored and built) | the GUI reproducible | M | low | — | PB |
| R3 | "Verify This Build" in About and on This Build | visible provenance | S–M | low | R1 | PB |
| R4 | second-account / second-path GUI rebuild check | proof of reproducibility | S | low | S10, R2 | PB |
| R5 | `vendor/lean4lean` cloned per checkout (no symlink into another tree) | worktree builds read their own tree | S | low | — | PB |
| L1 | `{declSource}` / `{declSig}` excerpts in `manual/Manual/Meta.lean` | the manual shows real code that cannot go stale | S–M | medium (facet build of IDEiL modules untested) | — | PL |
| L2 | checked `{file}`, `{env}`, `{cfun}`, `{fixture}` roles and a ratchet | prose names are checked | S | low | — | PL |
| L3 | chapter-by-chapter migration (50–70 excerpts) | — | M | low | L1, L2 | PL |
| G1 | gates and generators as Lean scripts, run beside the old ones until they agree | one language; runs on Windows | L | medium (the gates keep the tree honest) | Q21 | NL |
| G2 | the acceptance runner in Lean | Windows CI | M | medium | G1 | NL |

### TeX renderer, auto-blueprint, offline learning

| id | what | value | size | risk | after | source |
|---|---|---|---|---|---|---|
| T1 | TexMath package (own repository): differential harness on all corpora, parser and macro expander with KaTeX's errors | synchronous error squiggles; the parity report | M | low (outside IDEiL) | Q19 | TX |
| T2 | layout core (scripts, fractions, operators, accents, delimiters, `\sqrt`) | — | M | medium (long tail) | T1 | TX |
| T3 | GUI back end: glyph / rule / path ops, layout in `prepareFrame`, `IDEIL_MATH_ENGINE=auto` fallback | instant math, no cold start; no re-layout after scroll | M | medium | T2, F16 | TX, D |
| T4 | arrays, stretchy pieces, the rest; math in hovers and the infoview | parity; math where VS Code has none | M | medium | T3 | TX |
| T5 | web back end in the Verso forks (build-time HTML, no KaTeX JS) | one renderer for manual, blueprints, books | M | medium (forks) | T2 | TX, D |
| T6 | remove the web-view math renderer | one Objective-C file and 600 KB fewer | S | low | T4 | TX |
| B1 | extractor in the supervised worker, behind trust; per-module cache by `.olean` hash; status incl. "unverified" | data for any built project | M | medium | S1 | AB, D |
| B2 | generated site: graph with clusters and ego view, node pages, API pages, freshness | blueprint for any repository | M | medium | B1 | AB |
| B3 | LaTeX column from blueprint manifests, leanblueprint TeX, docstring math | your node-page ask for every project | M | low | B2, T5 helps | AB |
| B4 | scaffold a real verso-blueprint package from code | upgrade path | M | low | B2 | AB |
| B5 | on-demand semantic highlighting; native graph view | richer pages | M | medium | B2 | AB |
| O1 | Library page: Get / Update / Remove, caches under `~/Library/Caches/ideil`, trust and licence on Get | offline learning | M | low | S1 | OL, D |
| O2 | Mathematics in Lean: book in a web tab, exercises in the editor, solutions one click away | the best-fitting book | M | low | O1 | OL |
| O3 | TPIL and the Reference (4.35.0) built with IDEiL's Verso pipeline; "Open in Scratchpad" on code blocks | core-Lean learning offline | S–M | low (built size unmeasured) | O1, Q17 | OL |
| O4 | Natural Number Game: data-format check (S), then a native player (L), GameServer downloaded by the user | the most attractive item | S, then L | medium (GPL; clean-room) | O1, S1 | OL |
| O5 | Metaprogramming and Type Checking books (mdBook, small) | second wave | S | low | O1 | OL |
| O6 | local Mathlib docs via doc-gen4 + `IDEIL_DOCS_BASE` (measure size first) | offline API docs | S–M | medium (size) | — | OL, TO |

### Ecosystem tools

| id | what | value | size | risk | after | source |
|---|---|---|---|---|---|---|
| E1 | trust panel over the six shipped checkers; "Lean: Check Project" via `lake check --from-export` | IDEiL's most distinctive feature, made visible | S–M | low (sandbox question: no bubblewrap on macOS) | — | FR, TO |
| E2 | `lake comparator` beside the in-editor audit | upstream verdict, no duplication | S | low | — | FR |
| E3 | toolchain bump to 4.36 when stable (forks moved; `String` order audit) | instance caching, lean-beam bundle | M | medium | Q16 | FR |
| E4 | "Try automation here" (`try?` / `grind?` / `exact?` through `Try this`) | one key to automation | S | low | — | FR, TO |
| E5 | host lean-beam's MCP server for AI agents | agents share IDEiL's files | M | medium (beta) | E3 | FR, TO |
| E6 | Format Document plumbing, wired when upstream ships | parity as soon as upstream ships | S | low | upstream | FR |
| E7 | Verso authoring: live preview beside source | for document writers | M | low | — | FR |
| E8 | VC view for `vcgen` | verification users | M | medium (experimental upstream) | — | FR |
| E9 | Palomar tab with local re-check | attractive | M | medium (content licence unstated) | — | FR |
| E10 | `lake lint` (and `runLinter`, `lint-style`) into Problems | cheap | S | low | — | FR, TO |
| E11 | offline type search (Loogle-style) in the engine | the main offline search gap | M | medium (Loogle is on 4.30) | — | TO |
| E12 | `lake shake` as "Remove Unused Imports"; run on IDEiL's umbrella imports | cheap; closes a round-6 item | S | low (touches many imports: run last) | — | TO, R6 |
| E13 | import-graph web tab | cheap | S–M | low | — | TO |
| E14 | project-only doc-gen4 | offline docs of own modules | S | low | — | TO |
| E15 | Reservoir "Add Dependency…" picker | online | M | low | — | TO |
| E16 | ProofWidgets: decide web-view infoview vs native renderers vs none | Mathlib users meet widgets | decision, then L / M | — | — | TO |
| E17 P | external engine: hover, definition, references, rename, completion, code actions over `lean --server` | parity on 4 of 7 flagship projects, and on every project after any bump | M | low (client work) | — | ST, R6 |
| E18 P | infoview feature checklist against `@leanprover/infoview` | an honest parity claim | S | low | — | TO, D |

### Platforms, ports, scale, housekeeping

| id | what | value | size | risk | after | source |
|---|---|---|---|---|---|---|
| X0 | `Platform` record; CI matrix for the TUI and engine on Linux and Windows | starts portability | S | low | — | PO |
| X1 | Linux TUI | first other platform | S | low | X0 | PO |
| X2 | Windows TUI (console, ConPTY, Job Objects, paths, CRLF) | Windows users | M | medium | X0 | PO |
| X3 | Linux GUI without web tabs (stb text, bundled fonts, system browser for sites) | Linux GUI | M | medium | X1 | PO |
| X4 | Windows GUI without web tabs | — | L | high | X2, X3 | PO |
| X5 | web tabs on Linux / Windows | — | M each | medium | X3 / X4 | PO |
| X6 | packaging (AppImage, zip, installers, signing) | — | M | low | X3 / X4 | PO |
| N1 | Lean font loader and glyph rasteriser | identical goldens everywhere; TexMath raster | M | medium | — | NL |
| N2 | Lean software renderer: spike, then decide | thin portable shell | S, then L | high (scroll throughput) | N1 | NL |
| N3 | pty suite driver in Lean, pyte screens recorded as the oracle | Windows tests | M | low | — | NL |
| N4 | toolchain built with `USE_GMP=OFF` (experiment) | removes LGPL from binaries | M | medium (self-built toolchain; slower bignums) | Q10 | NL |
| Q1 | QoS gate: goal latency under a 24-process load ≤ 1.2 × idle | keeps F12 honest | S | low | F12 | ST |
| Q2 | goal-latency probe (timestamped `expect`) | latency under load measured | S | low | — | ST |
| Q3 | full scale campaign (FLT, Sphere Eversion, Mathlib, one other-toolchain project) | real-world failure catalogue | L | medium (3–4 GB download) | F12, E17, a fast connection | ST |
| Q4 | worker parking policy for many open files | memory at scale | M | medium | Q3 findings | ST |
| K1 | rename round-numbered tests and libraries | readability | S | low (touches many files: last) | Q13 | R6 |
| K2 | remove the unreachable `vbp build --serve` path | dead code | S | low | — | R6 |
| K3 | open rows: QA2-09 (panic backtrace fills the message rows), QA6-120 (Ctrl-Cmd-F opens find instead of full screen), QA3-01/02 (Build panel counts and noise) | small polish | S | low | — | BUGS |
| K4 | release-rights audit (decided: after the down-select, before any public release), including the two new MIT ports | release | M | low | the down-select | brief, D |

## 5. Proposed shape of round 7

Three shapes, each with three slots running in parallel. The hot files that two packages must not edit at once are
the layout and frame path (`Ideil/UI/State/Layout.lean`, `Ideil/UI/Layout/*`, `Ideil/UI/PxFrame.lean`,
`Ideil/UI/Reduce.lean`, the `Run*` wheel arms, `IdeilGui/Loop.lean`, `IdeilGui/Mouse.lean`, `c/ideil_gui*.c`), the
project layer (`Ideil/Project/*`, `Ideil/UI/App/Jobs.lean`, the engine bridge), and the shared ledgers
(`docs/FEATURES.md`, `docs/PURITY.md`, `lakefile.lean`, `docs/THIRD-PARTY.md`, the manual's chapters, `BUGS.md`).
The rule in every shape: **one slot owns each directory group**; ledger rows are append-only and union-merged by the
overseer, as round 6 did.

### Shape A — "feel first" (recommended)

| Slot | Themes in order | Owns |
|---|---|---|
| 1 — Feel | F2 instrumentation → F1 keep scroll → F3 + F5 wheel (one helper) → F4 NSEvent flags → F6 + F7 pacing and early poll → F12 QoS of the Lean thread → F14 gates → F8 point-first layout (after Q2) + V4 → F16 sub-point primitive → F9 pixel scroll. P1 Documentation button rides along (activity bar) | the layout and frame path; `c/ideil_gui*` |
| 2 — Trust | the "!" set first (S2–S7, H1, H2, S3), then S1 workspace trust with its chokepoint and test migration, then V1 + V2 + V5 proofs of exactly those, then H3 fuzz stage; F12's spawn half (QoS of child processes) here, in `c/ideil_sys.c` | `Ideil/Project/*`, `Ideil/Rt/*`, `App/Jobs`, `c/ideil_sys.c`, `c/ideil_net.c`, `c/ideil_gui_webview5.m`, `proofs/` |
| 3 — Reach | E17 external-engine features (engine bridge, not UI) → P2 node page in the verso-blueprint fork → P3 black box → T1 + T2 TexMath (its own repository: no hot files) → P4 theme fold when your file arrives → E2, E10, E1 if room | `Ideil/Engine/External*`, the forks, the TexMath repository, theme data |

**In**: everything above. **Deferred** (to a later round, in this dependency order): F9 if F8 runs long; T3–T6
(they touch the frame path, so after slot 1 is done); B1–B5 auto-blueprint (needs S1); O1–O6 library (needs S1); the
side-by-side harness F13 (needs a fast connection; until then, IDEiL-only gates); R1–R5 provenance, S9, S10, N4 (all
before a release); X0–X6 platforms; Q3 campaign. **Dropped**: F10, F11 unless F14 fails; N2; G1–G2 this round; E5,
E8, E9, E15.

**Acceptance evidence per theme** (gates; all measurable on background instances with in-process injection):

| Theme | Gate |
|---|---|
| Resize | over an in-process right-edge drag from 1500 to 600 pt with the caret at column 5 and at column 200: the editor's text x changes by 0 pt while the editor is above its minimum, `scrollCol` changes only by the clamp, the side bar width is constant until the editor reaches 220 pt |
| Wheel | N notches posted inside one frame scroll N × 50 pt (± 1 pt); a hundred 0.1-step precise events travel 10 steps, not 300 lines; a recorded trackpad trace replayed at 60 and 120 Hz travels the same distance (± 5 %); no consumer moves a selection on wheel |
| Pacing | while scrolling on a 120 Hz display, ≥ 110 frames per second; key → swap p95 ≤ one refresh + the frame's work (≈ 12 ms); idle CPU ≤ 1 % and not above today's accept bound |
| Layout | the `SplitView` properties as unit tests (theorems where V4 reaches); goldens re-baselined once in one commit; the full stub suite green |
| QoS | goal latency under 24 default-QoS burners ≤ 1.2 × idle (Q1) |
| Trust | the marker fixture: restricted mode leaves no marker after open, tree, search and preview, and starts no `lake`, `git` or worker; trusted mode writes it; a `core.fsmonitor` fixture runs nothing in either mode |
| Server | a link to a file outside the root → 403; a foreign `Host` → refused; the 33rd connection refused; the containment theorem builds with no `sorry` |
| Hardening | the 20-star glob pattern matches in < 1 ms; a 1 GB line from a child is truncated with a marker; the fuzz stage runs in `qa.sh` at a fixed seed |
| External engine | on the 4.34.1 fixture: hover, go to definition, references, completion answer through `lean --server` (engine suite rows) |
| TexMath | stage 1: acceptance and error messages equal to KaTeX's on every corpus (parity report); stage 2: height, depth, width within 1e-3 em on the corpora it claims |
| Product asks | the Docs button opens the manual (stub + script test); the black box is gone on the affected page; the default theme equals your file's values |

### Shape B — "reach first"

Slot 1: TexMath T1–T3 (and F16, since T3 needs it), then T5 in the forks. Slot 2: S1 trust → B1–B3 auto-blueprint
→ O1–O3 library. Slot 3: the cheap feel fixes only (F1, F3, F5, F6, F12) plus P1–P4 and E17. **Deferred**: F8, F9,
the rest of security after S1, proofs, provenance. **Gate**: auto-blueprint on Rokicki and Noperthedron with the
node page; parity report for TexMath; MIL exercise flow. It shows the most new capability, but leaves your stated
goal (feel parity) at the patch level you cancelled in round 6, and puts the auto-blueprint extractor — which runs
project code — on a trust design built in the same round.

### Shape C — "trust first"

Slot 1: S1–S11, H1–H5. Slot 2: V1–V7 proofs and R1–R5 provenance, S10, the release-rights audit (K4), N4 `USE_GMP=OFF`
experiment. Slot 3: the cheap feel fixes plus E17. **Deferred**: F8, F9, TexMath, auto-blueprint, library.
**Gate**: everything in shape A's Trust, Server and Hardening rows, plus a second-account reproducible GUI build and
"Verify This Build". It is the right shape if you want a public release soon; you have said the repository stays
private for now, so it optimises for a moment that has not come.

### Recommendation: shape A

1. It is the goal you set for the round: parity in feel and speed, done as a principled rework (layout model, input
   model, frame pacing), not patches.
2. The research made the feel programme low-risk: every symptom you reported has a cause read in the code, the
   VS Code behaviour to match is read in its source, and every step is testable without GUI input.
3. The "fix regardless" security items are small and live in a different directory group, so they run beside the
   feel work without collisions; workspace trust, which everything that runs project code later needs (auto-blueprint,
   the game player, library items), lands in the same round.
4. Slot 3 starts the reach work where it cannot collide: the external-engine features (a parity prerequisite on most
   real projects), your two blueprint asks in the fork, and TexMath's first two stages in their own repository. When
   slot 1 finishes, TexMath's GUI stage and the auto-blueprint have both their prerequisites (the sub-point primitive,
   workspace trust).
5. Its gates are numbers (frames, points, milliseconds), so the round ends with evidence, and your hand checks become
   confirmation rather than discovery.

## 6. Decisions needed from you

Each: the question, my recommended answer, and what it unblocks.

1. **Which shape?** — A, feel first. Unblocks the slot briefs.
2. **Reverse round 5's "cells first" for the GUI, so panes are laid out in points and cells derived?** — Yes, for
   the GUI only; the terminal keeps cells (the same algorithm in cell units). Unblocks F8, F9, and makes F16
   possible.
3. **On resize, keep VS Code's rule (scroll positions kept and clamped; the caret may leave the view) for both
   directions?** — Yes for both. Today's vertical "keep the caret visible" is friendlier but differs from VS Code;
   parity is the goal. Unblocks F1.
4. **Match VS Code's wheel constants (50 pt a notch, sensitivity 1, Option × 5) and keep smooth-scroll animation off
   by default?** — Yes. Unblocks F3, F15.
5. **Draw at the display's rate (120 Hz here) while something moves, at some power cost?** — Yes; idle stays idle and
   gated. Unblocks F6, F7.
6. **Add about 40 lines of Objective-C for the `NSEvent` precise / phase / momentum flags (a purity ledger row)?** —
   Yes. Unblocks F4.
7. **May an agent download a pinned VS Code (about 150 MB) into a scratch folder for the side-by-side harness, on a
   fast connection only, never touching the installed one?** — Yes, when you are on a fast connection; until then
   the IDEiL-only gates hold. Unblocks F13.
8. **Workspace trust default.** — Untrusted folders open restricted (no Lake, engine, git, blueprint) with a
   one-click Trust; a "trust the parent folder" option; loose files per file; your current recent projects trusted
   once by migration, with a notice. Unblocks S1, and later B1, O1, O4.
9. **Fix the "!" items now, whatever the shape (S2–S7, H1, H2)?** — Yes. Unblocks slot 2's first package.
10. **GMP / LGPL (inherited).** — No action this round. Two routes exist: comply with the LGPL for the static link,
    or build the toolchain with `USE_GMP=OFF` (Lean's own `mpn.cpp` fallback; a self-built release toolchain and
    slower big-number arithmetic, not measured). Let the release-rights audit choose; run the `USE_GMP=OFF`
    experiment (N4) only then. Unblocks nothing now.
11. **The manual's source / issue link (inherited).** — Hide the link while the repository is private; set it to
    your `origin` repository when it becomes public. Unblocks closing the item.
12. **Narrow the umbrella imports (inherited).** — Yes, with `lake shake` (E12), as the last package of the round
    (it touches many imports and would collide with every slot). Unblocks faster incremental builds.
13. **Rename the round-numbered tests and libraries (inherited).** — Yes, also at the end of the round, in the same
    quiet window as 12. Unblocks K1.
14. **Pin elan's default toolchain on your Mac (inherited).** — Yes, but please run
    `elan default leanprover/lean4:v4.35.0` yourself: it changes your own shells, which agents do not touch.
15. **The external engine's missing features (inherited).** — Close them this round over `lean --server`'s standard
    methods (E17), not through lean-beam. Unblocks parity on other-toolchain projects and the scale campaign.
16. **The 4.36 toolchain bump.** — Not this round: wait for 4.36.0 stable, and do it after E17 so the 4.35 projects
    lose nothing when they become "other toolchain"; audit `String` ordering first. Unblocks E3, then E5.
17. **Which books to bundle and which to download.** — Bundle none for now (built sizes are unmeasured; the manual
    alone is 80 MB); a download-once Library: Mathematics in Lean first, then TPIL and the Reference built by IDEiL's
    Verso pipeline. FPIL only after its author confirms the licence of the FRO's changes; *Mechanics of Proof* and
    the *Hitchhiker's Guide* link only; lean4game and GameServer user-download only (GPL-3.0). Unblocks O1–O3.
18. **When to run the full scale campaign.** — On a fast connection, after F12 (QoS) and E17, one project at a time
    and deleted after its run: FLT and Sphere Eversion first, then Mathlib, then one other-toolchain project. Read
    `SCALE-PNT.md` first. Unblocks Q3.
19. **TexMath as its own private repository on your account (Apache-2.0 with KaTeX's MIT notice)?** — Yes; it keeps
    the renderer reusable by the forks and outside IDEiL's hot files. Unblocks T1.
20. **Code-OSS logic port: credit in `docs/THIRD-PARTY.md` and the module docstrings (the file header cannot carry
    it)?** — Yes. Unblocks F8's first commit.
21. **Allow tooling in Lean (a change to `docs/PURITY.md`'s rule that tooling is not ported)?** — Yes in principle,
    measured start-up removes the reason; but not this round (L). Unblocks G1 later.
22. **Strip test hooks from the product bundle before any public release?** — Yes, before a release, not now.
    Unblocks S9.
23. **The black box: does the page's URL contain `?terms=`?** — If yes, it is Verso's search-highlight bar (fix in
    the fork); if it appears on a plain URL in Safari too, it is the canvas resize grip. Unblocks P3.
24. **Please supply a copy of your `theme.conf`** (agents may not read `~/.config/ideil/`). Unblocks P4.
25. **The node page for real blueprints now (fork), for generated sites later?** — Yes. Unblocks P2.
26. **Round 6's remaining (g) items.** — Welcome logo above the title: yes (S). Verso's light / dark control
    replacing the blueprint's own switch: keep. IDEiL's workers detaching from a hosting terminal's crash reporter:
    yes (the tests already do; it protects your disk when you run IDEiL from a terminal inside VS Code).
    Housekeeping (scratch branch, old worktrees, the seven small dumps): yes, by you or on your word.

## 7. Risks to the round, and how to contain them

| Risk | Containment |
|---|---|
| The point-first layout breaks many stub tests and all goldens at once | land it behind the GUI path only; property tests first; re-baseline goldens once in one commit; keep the old path until the suite is green |
| Slots collide on hot files and ledgers | the ownership map in §5; append-only ledger rows, union-merged by the overseer; the layout package and the trust package never share a file |
| "Parity" is argued instead of measured | F2 and F14 before any feel change; the VS Code half (F13) when a fast connection allows; your hand checks at the end, against the same gates |
| 120 Hz drawing raises idle or thermal load | drawing at the display rate only while something moves; the idle CPU gate stays; measure power in the trace |
| Workspace trust breaks the test suites' flows | pre-trusted fixtures through the isolated `IDEIL_HOME`; the marker test; land trust behind a switch until the suites are migrated |
| TexMath's long tail swallows a slot | only stages 1–2 this round, in their own repository, with the parity report as the progress bar; KaTeX stays the fallback |
| Fork rebases (Verso hardening upstream) | keep fork changes small (P2, P3); no upstream contact |
| Network: the machine may be on a phone hotspot | no campaign, no VS Code download, no toolchain fetch until you say the connection is fast |
| Machine safety | no GUI input outside the guarded tools, no global taps, no power keys; agents never restart, shut down, log out or sleep the machine; test children detached from VS Code's crash reporter |
| Embargoed matters | none described in the repository; anything third-party goes privately to the overseer |
| A finding that no gate covers (the Explorer width you saw) | F2's instrumentation logs the side bar width per frame; if it moves at ordinary widths, the log names the frame and the path |

## Not verified

- The extra frame of input latency and the 60 Hz half-rate effect on scrolling were read from the code, not timed.
- GLFW's 0.1 factor for precise deltas in Homebrew raylib 6.2 (source not on this machine).
- The Explorer-width path you observed: no trigger found by reading; it may exist in a path I did not read.
- The math re-layout after a scroll as a cause of jumpiness is a hypothesis from TEX-RENDERER's description of the
  asynchronous protocol; not observed.
- The black box's cause (agent B's reproduction was in Chromium, not IDEiL's WebKit).
- Every measurement in the fifteen documents other than the glob timing was taken from their committed raw outputs,
  not re-run.
- That Lake elaborates `lakefile.lean` on `setup-file` for a fresh clone (Lake's design as documented; not re-run).
- `SCALE-PNT.md` was not available; its findings may change Q3 and Q4.
- No VS Code figure in this document was measured; every VS Code behaviour is from Code-OSS source as read by agent A.
