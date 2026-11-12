# IDEiL round 7: feel parity, trust, and reach

Approved decisions: `~/.claude/plans/federated-baking-widget.md`, top section "Round 7 — decisions from the
down-select" (Eric, 2026-11-12). This file is the executable version, written from main `ffad17ac` on the
research of `docs/research/round7/` (starting point `ROUND7-OPPORTUNITIES.md`). Every package is meant to be
runnable by an agent that has this file, `docs/AGENT-RULES.md`, the code and the documents it names. Where this file
and the decisions disagree, **the decisions win** and the overseer is told; where `ROUND7-OPPORTUNITIES.md`
recommends something the decisions changed (lean-beam instead of plain LSP, a first-open prompt, test hooks this
round, books bundled, no new Objective-C), this file follows the decisions.

The standing rules are `docs/AGENT-RULES.md`; section 5 lists only what this round adds or changes. File and line
references are from `ffad17ac`; lines drift, re-check before editing.

Sizes are relative: **S** small, **M** medium, **L** large. There are no time estimates in this document.

---

## 1. Goals and the decisions

**Goal.** Eric: "Deep on all three. We are building world class software that will be scrutinized by experts."
The three are **Feel** (VS Code parity in layout, scrolling, pacing and latency, measured against a real VS Code),
**Trust** (opening a project no longer runs its code unasked; the known findings fixed and the fixes proved) and
**Reach** (lean-beam for new toolchains, blueprints for every project, a Lean TeX renderer, offline books,
provenance a reader can check). The budget: "You can have new agents run after the others complete. The budget is
for agents at a single time" — **five agents at once, each with one subagent**, follow-on packages queued.

### The 22 decisions, compactly

| # | Decision | What it means here |
|---|---|---|
| 1 | Shape: deep on all three | every track below has full depth; nothing is a token package |
| 2 | Five agents at a time, each with a subagent; queue the rest | section 4's lanes and queue |
| 3 | Point-first layout for the GUI only, ported from VS Code's splitview (MIT, credited in THIRD-PARTY and module docstrings); the terminal keeps cells | FE8–FE10 |
| 4 | Workspace trust: a prompt on first open (Trust / Restricted for each new folder) | TR6–TR8 |
| 5 | VS Code scroll and pacing defaults (50 pt a notch, Option × 5, smooth scrolling off, 120 Hz while moving, idle at zero CPU), **but no new Objective-C**; trackpad momentum may stay approximate | FE5, FE6, FE12; section 3.1 "Without new Objective-C" |
| 6 | External engine via the FRO's lean-beam (4.36+ toolchains); older toolchains stay limited, with a clear message | EN1–EN4 |
| 7 | Toolchain bump to 4.36 only after 4.36.0 stable, String-ordering audit first; for lean-beam work now, install the 4.36 toolchain via elan plus a small non-Mathlib 4.36 test project | EN1; nothing bumps IDEiL's own toolchain |
| 8 | Bundle the Apache-licensed books (Theorem Proving in Lean, the Language Reference); the rest via a download Library, Mathematics in Lean first; FPIL waits on the author; Mechanics of Proof and the Hitchhiker's Guide are links; games user-download only | LB1–LB4 |
| 9 | The TeX renderer in its own private repository (working name TexMath) | TX1–TX8; section 3.5 "The repository" |
| 10 | Tooling stays Python and shell; no porting of gates or generators | no G-packages |
| 11 | GMP / LGPL left to the release audit | out |
| 12 | The pinned VS Code copy may be fetched now (scratch folder, own data dirs, never the installed one); the full scale campaign waits | FE3; SC1 is triage only |
| 13 | Narrow umbrella imports (`lake shake`) and rename round-numbered tests, both as the last package | CL1 |
| 14 | The manual's source / issue link points at the private repository | PV5 |
| 15 | Separate product build (no test hooks) and test build this round; acceptance tests both | TR9 |
| 16 | Queued as slots free: auto-blueprint (after trust), offline library + bundled books, docs tied to code + Verify This Build. Not selected: Linux builds (deferred with Windows) | BP3–BP6, LB, PV |
| 17 | Tests independent of `elan default` (every test names its toolchain) | TR5 |
| 18 | Round-6 leftovers, all three: Welcome logo above the title; keep Verso's light / dark control; workers detach from a hosting terminal's crash reporter in the product | FE14, BP2, FE7 |
| 19 | The black box: Eric opened the graph directly (not from search), so not the `?terms=` bar; reproduce in IDEiL's own web view and fix | BP1 |
| 20 | Theme fold: not ready; Eric will say when | out until he says |
| 21 | Installs into `/Applications` on request only | section 5 |
| 22 | Watch mode on, golden suite only (toggled by the overseer at his request) | section 5 |

**Implied and uncontested:** the fix-regardless security set (SECURITY S-2 to S-6, S-8, S-9, S-11; HARDENING's
linear glob and input caps); QoS classes for IDEiL's processes; the Documentation button; the node page for real
blueprints now; credit Code-OSS; the last step of the round updates `.claude/agents/` and `docs/AGENT-RULES.md`.

### Explicitly out of round 7

- Linux and Windows builds (and the `Platform` record work that would start them).
- Porting tooling (gates, generators, the acceptance runner) to Lean.
- The 4.36 toolchain bump for IDEiL itself, before 4.36.0 stable and the String-ordering audit.
- A plain-LSP fallback that gives older toolchains hover, definition and the rest: they stay limited (decision 6).
- The full scale campaign (FLT, Sphere Eversion, Mathlib, other-toolchain projects) until the connection allows;
  only the scale test already running is folded in (SC1).
- The theme fold until Eric says so.
- GMP / LGPL, `USE_GMP=OFF` experiments: the release audit decides.
- The release-rights audit itself: it is **the gate after this round**, not a package in it (section 6).
- From the candidate table, also not in this round: lean-beam's MCP hosting for AI agents, the native game player,
  local Mathlib docs, ecosystem tool panels (trust panel over the checkers, `lake comparator`, `lake lint` rows,
  automation key), scroll-blit and dirty rectangles (unless a parity gate fails for lack of them), sanitizer builds,
  a Lean software renderer. Each stays in `ROUND7-OPPORTUNITIES.md` §4 for a later round.

---

## 2. How to read the packages

Each track has a table, then one block per package: the spec, what it **owns** (hot files in bold: no other package
edits them while it runs), and the **acceptance** (a gate or a measured number). Table columns:

- **Agent**: the definition in `.claude/agents/` that runs it (`ideil-worker`, `ideil-qa`, `ideil-docs`,
  `ideil-research`, `ideil-review`, `ideil-forks`). Every dispatch names its model explicitly; the default is Opus.
- **Sonnet**: *yes* — a Sonnet agent can run the whole package; *helper* — Opus runs it and its one Sonnet
  subagent does the mechanical part; *no* — judgement throughout.
- **After**: packages that must be merged first. **From**: the candidate id in `ROUND7-OPPORTUNITIES.md` §4.

Shared ledgers that many packages append to (one marked block per package, union-merged by the overseer, as in
round 6): `docs/FEATURES.md`, `docs/PURITY.md`, `docs/THIRD-PARTY.md`, `mac/Credits.html`, `lakefile.lean` rows,
`scripts/qa.sh` stages, `scripts/accept.sh` rows, `Ideil/UI/Commands.lean`, `KeyMap.lean`, `State.lean` fields,
`AppMsg.lean`, `manual/Manual.lean` chapter list, `docs/qa/BUGS.md`, `docs/NIGHT-LOG-7.md`.

Common acceptance for IDEiL packages is `bash scripts/accept.sh` ending `ACCEPT PASS` on the branch with main
merged in (AGENT-RULES "Gates"), plus the package's own evidence below. From TR9 on, that run covers both builds.

---

## 3. Tracks and packages

### 3.1 Feel — VS Code parity

Order inside the track: **measure → keep scroll on resize → one wheel path → display-rate pacing and early input
→ QoS → point-first layout → sub-point positions → pixel scrolling**. Each step is shippable and testable on the
stub backend and hidden background instances; no step needs global input.

**The parity metrics** (from `PERF-PARITY.md` §1; FE2 makes them IDEiL gates, FE3 measures the VS Code column on
the same Mac, file and window). "VS Code" below means the pinned copy of FE3 with the lean4 extension.

| Metric | IDEiL today | Target (gate) |
|---|---|---|
| M1 live-resize pacing and stability | 115–119 frames/s, 95–99 % one refresh apart; text slides on resize | ≥ VS Code's rate and ≤ its stale-frame share; IDEiL's floor (90 frames/s, 70 % one refresh) stays. Right-edge drag 1500 → 600 pt, caret at column 5 and at 200: editor text x moves 0 pt while the editor is above its minimum; side bar width constant until the editor reaches 220 pt |
| M2 scroll | 3 lines per frame-event, any delta; ≤ 60 frames/s; whole lines | N notches inside one frame scroll N × 50 pt (± 1 pt); a hundred 0.1-step precise events travel 10 steps; a recorded trackpad trace replayed at 60 and 120 Hz travels the same distance (± 5 %); ≥ 110 frames/s while moving on the 120 Hz display; offsets monotone per gesture; no consumer moves a selection on wheel |
| M3 key → swap | work 3.7 ms median; one extra frame of waiting (read from the code) | p95 ≤ one refresh + the frame's work (≤ 12 ms at 120 Hz); ≤ VS Code's app-level median and p95 |
| M4 launch to first frame | 0.45–0.47 s (bundle) | ≤ VS Code |
| M5 file open | not measured | text ≤ VS Code; first diagnostics within 10 % of VS Code |
| M6 large files | 50k lines: elaboration 5.2–5.4 % of a core | 500k lines: open ≤ 1 s, keystroke work ≤ 8 ms |
| M7 infoview update after a cursor move | not measured | ≤ VS Code |
| M8 memory | 124 → 277 MB over a long session | ≤ VS Code's sum over its processes, same files open |
| M9 idle CPU | 0.5–1.1 % of a core | ≤ 1 % and ≤ VS Code |
| M10 typing and goals under a concurrent build | goal 3.5 s idle, 4.9 s beside 24 default-QoS processes | goal latency under 24 default-QoS burners ≤ 1.2 × idle; keystroke p95 unchanged by a concurrent build |

**Without new Objective-C (decision 5), and what it costs.** No new Objective-C is written anywhere this round;
existing Objective-C files may lose lines or change a constant, nothing more. What this costs:

- *No `NSEvent` precise / phase / momentum flags* (VSCODE-PARITY 2b is dropped). GLFW passes only the delta (it
  multiplies precise deltas by 0.1 and drops the phases). IDEiL therefore **infers** precise versus notch from the
  delta's shape: a pure Lean port of VS Code's `MouseWheelClassifier` (a ring of the last five events scored by
  "non-integer", "both axes", "a multiple of the previous one", with an exponentially weighted mean), fed by the
  amount the C layer already measures. Misclassification is possible for free-spinning mice; the classifier is
  tested on sequences recorded with FE1's log.
- *Momentum is approximated by magnitude.* The momentum tail arrives as ordinary small deltas and is scrolled by
  its size, which is what VS Code's editor does in effect (inertia off, every event at its magnitude). Lost: a
  "gesture ended" signal, so no snap or rubber-band at the end of a fling, and no explicit cancel of momentum on a
  click (macOS stops sending momentum on touch anyway). Momentum feel is a hand check, not a gate.
- *Display-rate pacing in C*: the rate comes from raylib (`GetMonitorRefreshRate`, C) or the existing present path
  F-7 added; no `CADisplayLink`. A fixed sleep is not phase-locked to the display, so an occasional missed refresh
  stays possible; M2's frames-per-second gate measures whether it matters.
- *Early input poll in C*: raylib's event poll is called at the start of the frame from the existing C loop; the
  idle wait in `c/ideil_gui_idle.m` keeps its peek unchanged.
- *TexMath glyphs* are drawn through the existing C text path (`c/ideil_gui_uitext.c`) or as bitmaps through the
  existing in-memory image store; no CoreText additions.

New C stays allowed inside the 100-line rule (open point 6 asks Eric to confirm).

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| FE1 | Per-frame instrumentation | S | — | ideil-worker | no | F2 |
| FE2 | IDEiL parity runner and gates | S–M | FE1 | ideil-worker | helper | F14 |
| FE3 | VS Code side-by-side harness and the VS Code numbers | M | — | ideil-qa | no | F13 |
| FE4 | Keep scroll on resize | S | FE1 | ideil-worker | no | F1 |
| FE5 | One size-aware wheel path; the wheel scrolls the view | M | FE1 | ideil-worker | helper | F3, F5 |
| FE6 | Display-rate pacing, input polled at frame start | M | FE1 | ideil-worker | no | F6, F7 |
| FE7 | QoS classes and worker spawn attributes | M | — | ideil-worker | no | F12, R6 (g) |
| FE8 | `SplitView` core, pure, with properties | S–M | — | ideil-worker | no | F8 (part) |
| FE9 | Point-first GUI layout | M | FE4, FE8 | ideil-worker | no | F8 |
| FE10 | Terminal on `SplitView` in cells; sessions in points; legacy path removed | M | FE9 | ideil-worker | helper | F8 |
| FE11 | Sub-point primitive | S–M | FE9, TR4 | ideil-worker | no | F16 |
| FE12 | Pixel scrolling in the editor | M | FE5, FE11 | ideil-worker | no | F9 |
| FE13 | Pixel scrolling in panes and lists | M | FE12 | ideil-worker | helper | F9 |
| FE14 | Documentation button and the Welcome logo above the title | S | — | ideil-worker | yes | P1, R6 (g) |

**FE1 — Per-frame instrumentation.** Extend `IDEIL_GUI_LIVE_LOG` and `IDEIL_GUI_TRACE` so every frame logs: the
editor text's left x, the side bar card width, the infoview width, `scrollCol` / `scrollLine` (later the pixel
offset), each wheel event's delta and the accumulator's remainder, the arrival time of the first input of the
frame (GLFW callback time), the frame's start, the end of its work and the swap. A small reader
(`scripts/trace-stats.py`) turns a trace into the M1–M3 figures (rates, percentiles, distances). Baseline runs on
today's code are committed as the reference (`docs/qa/round8/feel-baseline/`). Owns: **`IdeilGui/Loop.lean`**
(trace lines), **`c/ideil_gui_input.c`**, **`c/ideil_gui_mbtn.c`** (timestamps only). Acceptance: the stub suite
unchanged; a background run on `tests/fixtures/big5k.lean` produces every field; the baseline table names the
Explorer-width question (does the side bar move at ordinary widths during a drag?) with numbers.

**FE2 — IDEiL parity runner and gates.** `scripts/parity.sh` runs M1–M10 on a hidden instance with in-process
injection (wheel lines with real deltas, key posts, drags through the existing inject path), plus the probes the
metrics need: a timestamped goal-latency probe (`expect goals` with arrival times) for M7 and M10, a 500k-line
fixture generated at run time for M6, `ps` sampling of the GUI, every worker and the web content processes for
M8. Output: one JSON per run and a Markdown table. `accept.sh` gets a `parity` row: report-only first, each
metric switched to failing when the package that owns it lands (M2 with FE5/FE6, M3 with FE6, M10 with FE7, M1 with
FE9). Owns: `scripts/parity.sh`, `tests/parity/` (new), the `parity` block of **`scripts/accept.sh`**. Acceptance:
the table on today's main with every metric filled or marked "probe missing" with the reason; the gate's
self-test fails a planted regression.

**FE3 — VS Code side-by-side harness.** The only large download of the Feel track: a pinned VS Code `darwin-arm64`
zip and a pinned lean4 extension `.vsix`, into a scratch folder outside every checkout (section 5), launched with
`--user-data-dir`, `--extensions-dir`, `--disable-workspace-trust`, `--skip-welcome`, `--remote-debugging-port` and a
scratch `HOME`, under `crashpad-off`, never `/Applications/Visual Studio Code.app` and never Eric's profile. A home
guard row checks `~/Library/Application Support/Code` and `~/.vscode` before and after. The driver uses the
installed Playwright (Electron over CDP) from `tests/harness/node_modules`: wheel events with pixel deltas, key
events, Tracing for frame and input events, `ps` for memory and CPU, the same files and window size as FE2. The
photon rig is not built this round (open point 5): comparisons are app-level (input dispatch to frame or swap) on
both sides. Output: `docs/qa/round8/parity/VSCODE.md` with each M-row's VS Code number, which become FE2's targets.
Owns: `tests/parity/vscode/`, the scratch folder. Acceptance: every M-row has a VS Code number or a stated reason;
the home guard is clean; nothing written under Eric's VS Code folders.

**FE4 — Keep scroll on resize.** `State.resize` (`Ideil/UI/State/Layout.lean`, `resize` around L244) stops resetting
`scrollCol` to 0 and stops calling `ensureVisible`; both scroll positions are kept and clamped to the new maximum,
as VS Code does (open point 3 confirms the vertical half). The clamp needs "the widest visible line", computed
cheaply from the lines on screen; the docstring's old intent (text that fits after the window grew is shown from
its start) is kept by that clamp. Live frames (`IdeilGui/Loop.lean` `liveResize`) go through the same path. Owns:
**`Ideil/UI/State/Layout.lean`** (`resize`, `ensureVisible`). Acceptance: stub checks (1000 → 990 → 1000 pt with the
caret at column 200 leaves `scrollCol` unchanged; clamp at the new maximum); M1's text-x row passes for scroll; the
goldens unchanged.

**FE5 — One size-aware wheel path.** A pure module (`Ideil/UI/Wheel.lean`): a signed accumulator in points per
scrollable surface; notches → `steps × 50 pt`, precise deltas → their points (undoing GLFW's 0.1), Option × 5,
predominant axis, fractions rounded away from zero for a single small event, the remainder carried; the
classifier above. Written for proof (no `while`, structural recursion; TR13 proves "scrolled + remainder = total
delta"). Every consumer uses it — the editor (`Reduce.lean` `wheelLines`), `RunTree`, `RunPick`, `RunMouse` (its
literal 3), `RunPanel`, `RunWorkspace`, `RunDialog`, `RunScratch`, `RunTerminal`, `RunImage`, `RunMenu`, `RunNav`,
`ThemeEditor`, the tab strip (`RunSplit.wheelPts`) — and in panel lists, Welcome and popups **the wheel scrolls the
view and leaves the selection alone**. Until FE12 the editor still shows whole lines; the remainder makes the
distance right. Owns: **`Ideil/UI/Reduce.lean`** (wheel arm), the wheel arms of the fourteen `Run*` modules,
`Ideil/UI/Wheel.lean`. Acceptance: M2's distance rows as stub checks (five notches in a frame = 5 × 50 pt; a hundred
0.1-step events = 10 steps, not 300 lines); a per-consumer test that no selection moves; FE2's M2 distance gate
switched on.

**FE6 — Display-rate pacing and input at frame start.** Replace `SetTargetFPS(60)` (`c/ideil_gui.c`
`ideil_gui_init`) with pacing at the display's rate while something moves (scroll, drag, animation; the caret blink
excepted) and the existing idle wait when nothing changes; poll input at the start of a frame so a key is drawn in
the frame it woke, not the next one. C only (see above). Owns: **`c/ideil_gui.c`**, **`IdeilGui/Loop.lean`**
(frame loop), `c/ideil_gui_idle.m` (read only; a constant at most). Acceptance: M2 ≥ 110 frames/s while scrolling
on the 120 Hz display; M3 p95 ≤ 12 ms in FE1's trace; M9 idle CPU ≤ 1 % and not above today's `accept.sh` bound;
FE2's M3 gate switched on.

**FE7 — QoS classes and worker spawn attributes.** Give every thread and process a class: the Lean UI thread
user-interactive (`pthread_set_qos_class_self_np`), the active file's worker user-initiated, background builds and
blueprint builds utility (or background), set at spawn with `posix_spawnattr_set_qos_class_np` in `c/ideil_sys.c`;
a worker whose file stops being active is told to lower its own class over its protocol. In the same spawn call,
**product workers detach from a hosting terminal's crash reporter** (exception ports reset, as
`scripts/crashpad_off.py` does for the tests), so running IDEiL from a terminal inside VS Code cannot fill Eric's
disk. Owns: **`c/ideil_sys.c`**, the spawn block of **`Ideil/Rt/IO.lean`** (never concurrently with TR4, which owns
its `LineReader` block), the spawn sites in `Ideil/Engine/Supervised.lean` and `Ideil/Project/Build.lean`.
Acceptance: M10 — goal latency beside 24 default-QoS burners ≤ 1.2 × idle (the probe of FE2, five runs, median);
a test that a deliberately aborting child of the product build leaves no dump in a watched crash folder;
`ps -o qos` (or `taskinfo`) shows each class.

**FE8 — `SplitView` core.** A pure Lean port of the logic of Code-OSS `splitview.ts` (`layout`, `resize` with
priorities, `distributeEmptySpace`, min / max, snap, cached sizes for hidden views), in point or cell units alike,
with the workbench part table (activity bar fixed; side bar Low, min 170, snap; editor High, min 220; infoview Low,
min 170; panel Normal, min height 77). Credit: module docstring *References* naming the Code-OSS files and commit
`ba311972`, and a `docs/THIRD-PARTY.md` section "VS Code layout and scrolling logic (ported)" (the file header
cannot carry it). A decision file `docs/decisions/WP7-FE8-point-first.md` reverses round 5's "cells first" for the
GUI. Owns: `Ideil/UI/Layout/SplitView.lean` (new), its THIRD-PARTY block. Acceptance: property tests (sizes sum to
the window; minimums hold when the window allows; a resize changes only the High view while it is above its
minimum; path independence without clamping), shaped for TR13 to prove.

**FE9 — Point-first GUI layout.** The GUI's root row and editor column are laid out by `SplitView` in points;
cells are derived (`cols = ⌊pane width / cellW⌋`, the remainder a right padding inside the pane); the `sidePt` /
`infoPt` / `splitPt` "only while cells equal the preference" rules and `PxFrame.fitGrid`'s search are removed from
the GUI path; the editor-group split becomes a ratio. **Goldens are re-baselined once, in one commit, with the
reason.** Owns: **`Ideil/UI/Layout/*`**, **`Ideil/UI/State/Layout.lean`**, **`Ideil/UI/PxFrame.lean`**, the golden
references. Acceptance: M1 in full (text x 0 pt, side bar constant until the editor reaches 220 pt, then shrinks to
170 and snaps); the full stub suite green; FE2's M1 gate switched on; one golden commit.

**FE10 — Terminal layout and sessions.** The terminal runs the same `SplitView` in cell units, so `computeBase` and
the GUI path collapse into one; sessions store pane sizes in points (cells derived) and the split as a ratio, with
a reader for old session files. Owns: `Ideil/UI/Layout/Cells.lean`, **`Ideil/UI/Session.lean`**,
**`Ideil/UI/SessionText.lean`**. Acceptance: pty suite byte-identical where the layout is unchanged (differences
listed and justified); old session files load; the dead cell-first code removed.

**FE11 — Sub-point primitive.** Designed once for pixel scrolling and TexMath: a fractional origin per tile and
fractional glyph and rule operations in the `ChromeOp` family (`Ideil/Term/Screen.lean`), drawn by the raylib
backend at device-pixel positions (C), ignored or rounded by the stub and the terminal. Owns: **`Ideil/Term/Screen.lean`**
(`ChromeOp`), **`IdeilGui/Backend.lean`**, **`IdeilGui/Raylib.lean`**, **`IdeilGui/Stub.lean`**,
`c/ideil_gui_uitext.c`. Acceptance: a stub test of fractional ops; a 2× golden of a tile drawn at a half-point offset
matches its reference; goldens otherwise unchanged.

**FE12 — Pixel scrolling in the editor.** `scrollTopPt` per document (integer points, VS Code's future-position
rule), first row = `scrollTopPt / lineH`, the sub-row offset drawn by shifting the editor tile with a clip and one
extra row; hit map (`VM.Hit`), cursor and selection follow the offset; the terminal still scrolls by lines. Owns:
the editor tile path in `PxFrame.lean` and `Ideil/UI/VM/Hit.lean`, the editor scroll state. Acceptance: M2 in full
(trace replay equal at 60 and 120 Hz ± 5 %, monotone offsets); clicks land on the drawn row at every sub-row
offset (stub); goldens unchanged at offset 0.

**FE13 — Pixel scrolling in panes and lists.** The same for the tree, panel lists, quick pick, hover and the
infoview; the off-by-default smooth-scroll setting (VS Code's 125 ms ease-out, retargeting) as a pure function.
Acceptance: M2's rows for each surface; the setting off by default and covered by a stub test.

**FE14 — Documentation button and Welcome logo.** An activity-bar item beside Blueprint (`Ideil/UI/PxSide.lean`
`Item`, `actionAt?`) with its own codicon (Blueprint already uses `book`), opening or focusing the manual's web tab
(API search from there); the Welcome page's mark moved above the title (`PxWelcome.lean`, the cell Welcome
equivalent). Owns: `PxSide.lean`, `PxWelcome.lean`, the Welcome golden (one commit, reason stated). Acceptance: a
stub and a mouse-only GUI script open the docs by the button; FEATURES rows; the Welcome golden re-baselined once.

### 3.2 Trust

The fix-regardless set first (small, in the project and runtime layers, beside the Feel work without collisions),
then workspace trust with its single chokepoint and the migration of every suite, then the product / test build
split, then the proofs of exactly those fixes and a fuzz stage. IDEiL's own findings are referred to by their ids in
`docs/research/round7/SECURITY.md` (S-n) and `HARDENING.md` (H-n as listed there).

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| TR1 | Site server hardening | S–M | — | ideil-worker | no | S-2, S-3 |
| TR2 | Git configuration, toolchain names, linear glob | S | — | ideil-worker | no | S-4, S-9, H1 |
| TR3 | Web tabs fail closed | S | — | ideil-worker | no | S-5, S-6 |
| TR4 | Logs, recovery copies, input caps, C1 controls | S | — | ideil-worker | no | S-8, S-11, H2, S-14 |
| TR5 | Tests independent of `elan default` | S–M | EN1 | ideil-worker | helper | decision 17 |
| TR6 | Workspace trust: model, store, chokepoint, restricted mode | M | TR2 | ideil-worker | no | S-1 |
| TR7 | Trust prompt, banner and migration | M | TR6 | ideil-worker | no | S-1 |
| TR8 | Every suite migrated; marker fixtures; trust switched on | M | TR7 | ideil-worker | helper | S-1 |
| TR9 | Product build without test hooks, and a test build | M | TR8 | ideil-worker | no | S-12 |
| TR10 | Fuzz stage | M | — | ideil-worker | helper | H3 |
| TR11 | `proofs/` package, `qa.sh` stage, axiom allow-list, "Proved properties" chapter | S–M | — | ideil-worker | no | V1, V6, V7 |
| TR12 | Security proof tranche | M | TR1, TR2, TR3, TR6, TR11 | ideil-worker | no | V2, V5 |
| TR13 | First general proof tranche | M | TR11, FE5, FE8 | ideil-worker | no | V3, V4 |
| TR14 | Visible bidirectional and invisible characters | S–M | — | ideil-worker | no | S-10 |

**TR1 — Site server hardening (S-2, S-3).** `Serve.respond` takes its file system as a record (`stat`,
`realpath`, `read`) so a model can stand in for the disk; the real path of every file must lie inside the root's
real path (the `within` that `BlueprintAnchors.resolveSource` uses); `Host` must be `127.0.0.1:<port>` or
`localhost:<port>`; a foreign `Origin` or `Sec-Fetch-Site: cross-site` is refused; a per-run random path token
prefixes every URL IDEiL opens; at most 32 connections with a whole-request deadline. Owns: **`Ideil/Project/Serve.lean`**,
`c/ideil_net.c`, the URL construction in `RunWebTab.lean` / `RunDocs.lean`. Acceptance: unit tests — a link to a
file outside the root → 403; a foreign `Host` → refused; the 33rd connection refused; the token required; the
existing four `..` encodings still 403; manual and blueprint tabs still load (accept).

**TR2 — Git configuration, toolchain names, linear glob (S-4, S-9, H1).** Every git call gets
`-c core.fsmonitor=false`, and `show` / `diff` get `--no-textconv` (defence in depth; trust is the real fix); a
`lean-toolchain` of `.` or `..` or starting with `.` is rejected and `elanDirName t` must be one path component;
`Ignore.globName` becomes the linear two-pointer glob, with the old definition kept on fuel for TR12's equivalence
proof and a property test against it on small inputs. Owns: **`Ideil/Project/Git.lean`**, **`Ideil/Project/Workspace.lean`**
(toolchain parsing), **`Ideil/Project/Ignore.lean`**. Acceptance: the 20-star pattern matches in < 1 ms; a
`core.fsmonitor` fixture runs nothing; `..` toolchains refused with a message; property test green.

**TR3 — Web tabs fail closed (S-5, S-6).** The `lean:` / `ideil:` jump and every external `open` require IDEiL's own
record of a pointer press in that page in the recent past; WebKit's private gesture flag, when absent, means no.
The decision moves into Lean (`RunWebTab` / `RunWebJump`), the Objective-C delegate only reports, so the change
**removes** Objective-C lines. A per-tab rate limit, and `nav` events dropped before `jump` / `done` when the queue is
full. Owns: `c/ideil_gui_webview.m`, `c/ideil_gui_webview5.m`, **`Ideil/UI/RunWebTab.lean`**,
**`Ideil/UI/RunWebJump.lean`**. Acceptance: stub tests (a jump without a recorded press is dropped; with one it
lands; a scripted burst of external opens yields at most the limit); the blueprint `Lean` button and source links
still work (accept's web flow).

**TR4 — Logs, recovery copies, input caps, C1 controls (S-8, S-11, H2, S-14).** Stderr logs opened with
`O_NOFOLLOW`, mode 0600, in the per-user temp dir (never `/tmp`); recovery copies under `IDEIL_HOME/recover/`, mode
0600 (tests that expect `<file>.ideil-recover` change); `LineReader` gets a maximum line (16 MiB, truncation marker)
and a linear append; C1 controls shown as U+FFFD in the terminal editor. The LSP `Content-Length` cap of H2 belongs
to EN2, which owns `Engine/Client.lean`. Owns: `c/ideil_gui_main.c`, `c/ideil_term.c`, **`Ideil/UI/App/Files.lean`**,
the `LineReader` block of **`Ideil/Rt/IO.lean`**, the C1 line of `Ideil/Term/Screen.lean`. Acceptance: a planted
symlink at the old log name is not followed; a 1 GB line from a child is truncated with the marker; recovery
copies land only under the home; unit tests for each.

**TR5 — Tests independent of `elan default` (decision 17).** Every suite names its toolchain: fixtures carry a
`lean-toolchain`, scripts call the toolchain's binaries by full path or through the project's file, loose-file
tests name `leanprover/lean4:v4.35.0`. Proof of independence without touching Eric's elan: a scratch `ELAN_HOME`
whose settings name **the 4.36 toolchain as default** (installed by EN1) and whose toolchains are read-only links to
the installed ones; `qa.sh`, the pty suite and the engine suite run green under it. If elan writes through a link,
stop and report. Owns: test scripts and fixtures (sweep), `scripts/elan-default-check.sh` (new). Acceptance: the
three suites green under the scratch default; the check added to `accept.sh`.

**TR6 — Workspace trust: model, store, chokepoint, restricted mode (S-1).** A trust record per folder in
`IDEIL_HOME/trust` (canonical real paths; loose files per file), with an `IDEIL_TRUST=<file>|off` override for tests
(and the harness default). One pure predicate `allowed : Trust → Cmd → Bool` applied **where every subprocess starts**:
the job interpreter (`Ideil/UI/App/Jobs.lean`) and the engine bridge's start path (`Ideil/UI/EngineBridge.lean`).
Restricted mode keeps the tree, editor, lexer highlighting, search, Markdown, images and the text outline; Lake,
engine, git and blueprint builds are off; the terminal stays (the user's own action). In this package the switch
defaults to "everything trusted", so behaviour is unchanged until TR8. Owns: **`Ideil/UI/App/Jobs.lean`**,
**`Ideil/UI/EngineBridge.lean`** (start path), `Ideil/Project/Trust.lean` (new). Acceptance: unit tests of the
predicate over every `Cmd`; with the switch on in a test, the marker fixture (a lakefile that writes a marker when
elaborated) leaves no marker after open, tree, search and preview, and no `lake`, `git` or worker process is
started (process list); trusted mode writes it.

**TR7 — Trust prompt, banner, migration.** On the first open of a folder that is not trusted, a dialog drawn by
IDEiL (no new Objective-C): "This folder can run code when IDEiL checks it" with **Trust** and **Stay restricted**;
the restricted state shown by a banner with a Trust action; loose files the same per file; the terminal UI asks in
its message line. Trust starts the engine and git at once. A one-time migration for Eric's existing recent projects
(open point 4). The prompt also gates a Library "Get" (LB3). Owns: the dialog and banner surfaces, `RunWorkspace`
open path, the migration. Acceptance: mouse-only GUI script and pty scenario for both answers; the migration runs
once and says so; stub tests for each state.

**TR8 — Every suite migrated; marker fixtures; trust on.** The harness opts test projects in: the isolated
`IDEIL_HOME` of every suite gets a trust file listing its fixture roots (written by the suite's set-up, the
`IDEIL_TRUST` override), so suites behave as today; suites that test trust use an empty file. Covers the unit and
stub mains, the pty harness, `gui-drive.sh` and the GUI scripts, the engine suite, `accept.sh`'s journeys and
`mac-smoke.sh`. Then the default switches to "ask". Owns: test set-up code across `LeanTests/`, `tests/`, `scripts/`
(sweep; Sonnet helper for the mechanical part). Acceptance: `accept.sh` green with trust on; the marker and
`core.fsmonitor` fixtures as `accept.sh` rows (restricted: nothing runs; trusted: marker written); a count of suites
migrated equal to the count of suites.

**TR9 — Product build without test hooks, and a test build (S-12, decision 15).** Two flavours from one tree: the
**product** honours none of `IDEIL_GUI_SCRIPT`, `IDEIL_GUI_INJECT`, `IDEIL_OPEN_URL`, `IDEIL_SHELL`, the background
and trust-all test values, and does not link the inject objects; the **test** build honours them and shows "test
mode" in the title when any is set. `bundle-app.sh` builds the product by default and the test flavour with
`--test`. The design (a build flag through the lakefile, two targets, or a generated flavour module) is the
package's decision file. Owns: **`lakefile.lean`** targets and flags, **`scripts/bundle-app.sh`**,
**`scripts/accept.sh`** (structure), `IdeilGui/Script.lean`, the hook reads in `UI/App/Files.lean` and
`UI/App/Terminal.lean`. Acceptance: `accept.sh` runs the suites on the test build and checks the product
statically (no hook names in the binary's strings, inject objects not linked) and with one launch under the GUI lock
(hooks set in the environment are ignored; quit by pid); both rows in the table.

**TR10 — Fuzz stage.** `LeanTests/Fuzz` grown from `docs/research/round7/c/probe/FuzzProbe.lean`: generators and
oracles per parser (HARDENING §1 table: VT feed whole = chunked, lexers' spans in bounds and ordered, Markdown,
regex, percent-decode ∘ encode, server path and range parsing, TeX → Unicode, math scanner, git output, config /
session / theme print ∘ parse, image probe, web event lines), shrinking, failing inputs written to
`tests/fixtures/fuzz/<module>/` as regression cases; a `fuzz` stage in `qa.sh` at a fixed seed and a fixed input
count; a long run at random seeds by script, on request. Owns: `LeanTests/Fuzz*`, the `fuzz` stage block. Acceptance:
the stage green; a planted bug in one parser is found and shrunk; regression fixtures replayed.

**TR11 — `proofs/` package.** At the repository root, its own Lake package (`require ideil from ".."`), never
imported by the app; the spike's eight theorems moved in; a `proofs` stage in `qa.sh` (build, then `#print axioms`
of every theorem against an allow-list: the standard three, never `sorryAx`); a generated manual chapter "Proved
properties" (statements and docstrings) and a line on each module's API page; the rule for new pure code in
`docs/STYLE.md` (`for` ranges or structural recursion, no `while`). Owns: `proofs/`, the `proofs` stage block, the new
chapter. Acceptance: stage green; a planted `sorry` fails it; the chapter builds.

**TR12 — Security proof tranche.** After the fixes: every file `respond` reads is inside the root's real path (over
the FS model of TR1); `resolvePath` yields no `..`, `.`, empty, `\` or NUL segment; `sourceRelOk` / `relOk` /
`resolveSource` stay inside the project; the toolchain directory is one component under `toolchains/`; the linear
glob agrees with the old one (fuel) and is linear in steps; `jsStr` output has no raw `"`, `\`, CR, LF, `<`;
`encodeSegment` output is unreserved or `%XX`; a jump or external open is emitted only after a recorded press
(TR3's Lean decision); restricted mode starts no subprocess (`allowed` at the chokepoint). Acceptance: every
theorem in the stage, no `sorry`, allow-listed axioms; each named in SECURITY.md's row as "proved by".

**TR13 — First general proof tranche.** From PROVABLE-PROPERTIES §4: the undo / redo laws, buffer invariants for
every edit, `Rect` facts and the split helpers, the GUI's packed mouse and key words (`bv_decide` over a Lean model of
the packer); and the feel code as it arrives: the wheel accumulator never loses distance (FE5), `SplitView`'s
properties (FE8). Batteries in the proofs package only if `String.splitOn` facts need it. Acceptance: as TR12.

**TR14 — Visible bidirectional and invisible characters (S-10).** Bidi overrides (U+202A–202E, U+2066–2069),
zero-width and similar characters (U+200B–200F, U+FEFF) drawn as visible markers in both UIs, as VS Code's
`editor.unicodeHighlight` does, with a Problems row per file. Queued: it runs when a slot is free after TR9.
Acceptance: a Trojan-Source fixture shows the markers in both UIs and one Problems row; goldens unchanged.

### 3.3 Engine — lean-beam for 4.36+

Projects on 4.36 or newer get hover, definition, references, completion and goals through the FRO's lean-beam;
4.35 projects keep IDEiL's own engines; older toolchains stay limited, with a clear message. **Nothing bumps IDEiL's
own toolchain**: `lean-toolchain`, the lakefiles, the manifests and the forks stay on 4.35.0.

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| EN1 | 4.36 toolchain, test project and lean-beam probe | S | — | ideil-research | no | E5 / decision 6 |
| EN2 | lean-beam engine: lifecycle, diagnostics, goals, routing | M | EN1 | ideil-worker | no | decision 6 |
| EN3 | Navigation and completion over lean-beam | M | EN2 | ideil-worker | no | decision 6 |
| EN4 | Limited mode for older toolchains, with a clear message | S | EN2 | ideil-worker | yes | decision 6 |

**EN1 — 4.36 toolchain, test project, lean-beam probe.** Install the newest 4.36 toolchain that ships lean-beam
(4.36.0 if stable by then, else the newest release candidate) with `elan toolchain install` — **never `elan default`,
never an override in Eric's folders**. Commit a small non-Mathlib fixture `tests/fixtures/beam436/` (`lean-toolchain`,
`lakefile.toml`, a few modules with a theorem, a `sorry`, an error, cross-module references) created with that
toolchain's `lake new`, copied to `/tmp` for runs. Probe lean-beam: how it starts (daemon, CLI, LSP plugin), which
requests it answers (diagnostics, goals, hover, definition, references, completion, code actions), its framing and
error behaviour, start-up and per-request latency, memory. Output: `docs/decisions/WP7-EN1-lean-beam.md` with the
interface contract EN2 implements, and what Beam does not answer (EN3 then reports those as limits, it does not
invent them). Acceptance: the decision file with measured numbers; no change to IDEiL's toolchain files (diff).

**EN2 — lean-beam engine core.** `Ideil/Engine/Beam*.lean` implementing IDEiL's engine interface over lean-beam
for projects whose toolchain is 4.36 or newer: start in the project with its toolchain (trusted folders only, through
TR6's chokepoint once it lands), restart, diagnostics, goals, progress, shutdown; the QoS class of FE7; the
`Content-Length` cap of H2 in `Engine/Client.lean` if Beam reuses that framing. Routing in
`Ideil/Project/Engines.lean`: 4.35 → today's engines, ≥ 4.36 → Beam, older → the limited external engine. Owns:
`Ideil/Engine/Beam*.lean` (new), **`Ideil/Engine/Client.lean`**, **`Ideil/Project/Engines.lean`**. Acceptance:
engine-suite rows on `beam436` (diagnostics, goals at a position, restart after a kill); the 4.35 rows unchanged.

**EN3 — Navigation and completion over lean-beam.** Hover, go to definition, find references, completion (and
rename / code actions where Beam has them), wired to the same UI paths the embedded engine uses. Acceptance: engine
rows and one GUI script on `beam436` for each request Beam answers; the ones it does not answer listed in the
decision file and shown as unavailable, not as errors.

**EN4 — Limited mode, clear message.** For a project on a toolchain other than 4.35 and older than 4.36: a status
bar mark and a one-time banner naming the toolchain and what works (diagnostics and goals through `lean --server`)
and what does not (hover, definition, references, completion), with a link to a new user-guide section
"Toolchains and engines". Acceptance: stub and pty checks on the existing 4.34.1 fixture; the manual section builds;
FEATURES row.

### 3.4 Blueprint

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| BP1 | The black box on the dependency graph, reproduced in IDEiL's web view and fixed | S | — | ideil-forks | no | P3 |
| BP2 | Node page for real blueprints: LaTeX beside Lean, Lean always | M | BP1 | ideil-forks | no | P2 |
| BP3 | Auto-blueprint extractor in the supervised worker, behind trust | M | TR8, FE7 | ideil-worker | no | B1 |
| BP4 | Generated blueprint site for any built project | M | BP2, BP3 | ideil-forks | no | B2 |
| BP5 | LaTeX column for generated sites | M | BP4 | ideil-forks | no | B3 |
| BP6 | Scaffold a real verso-blueprint package from code | M | BP4 | ideil-forks | helper | B4 |

**BP1 — The black box.** Eric opened the graph page directly, so the search bar is ruled out. Reproduce in
**IDEiL's own web view** (a hidden background instance with a web tab on the Noperthedron and Rokicki
`Dependency-Graph/` pages, dark and light, the window sizes of AUTO-BLUEPRINT §7, captured with the existing web
snapshot path), and decide between the remaining candidates: WebKit's resizer for `.bp_graph_canvas { resize:
vertical }`, an IDEiL overlay hole without its toast, or something not yet listed. Fix where the cause is (the
verso-blueprint fork, `fix/<slug>` off `sbs`; or IDEiL's overlay code). If the box does not reproduce, stop and
report: the overseer asks Eric for the screenshot and the page. Acceptance: before / after captures in
`docs/qa/round8/blackbox/`; a check in the fork's or IDEiL's suite that fails on the box.

**BP2 — Node page for real blueprints.** In the verso-blueprint fork: a graph node click opens a node view (in the
graph's preview panel and as its own URL) with the node's informal statement (LaTeX) on the left **when it has one**
and the Lean side **always** (signature, docstring, highlighted source through `DeclarationSource`, status with the
sorry location, axioms, "Open in editor"), full width when there is no LaTeX. It follows Verso's light / dark control
(decision 18: keep it; no second switch). IDEiL side: *Reveal in Blueprint* and the web tab's `Lean` button can target
the node URL; the pins move. Owns: the fork branches; `Ideil/Project/BlueprintManifest.lean` /
`BlueprintAnchors.lean`; it does not touch `RunWebJump` / `RunWebTab` while TR3 runs. Acceptance: both test sites
built on the fork; a WebKit check (Playwright's WebKit or IDEiL's web view) that a node with LaTeX shows both
columns and one without shows Lean only, in both themes; the fork suites at their baselines.

**BP3 — Auto-blueprint extractor.** The extractor of AUTO-BLUEPRINT §2 as a request of the **supervised worker**
(never the editor's process: loading the environment runs the project's `initialize` code), allowed only for a
trusted folder through TR6's chokepoint: own declarations, kinds, modules, lines, docstrings, sorry flags, axioms and
dependency edges, `.ilean` references; per-module JSON cached by the `.olean` hash in the cache directory with an
`IDEIL_AUTOBP` override (test default off, home-guard coverage); unbuilt modules reported; other toolchains through
a `lean --run` script under the project's toolchain. Owns: `Ideil/Engine/Protocol.lean` (new request block),
`EngineMain.lean`, `Ideil/Project/AutoBlueprint*.lean` (new). Acceptance: the extraction of Rokicki and Noperthedron
matches the research's counts (81 / 232 and 180 / 489 declarations / edges) or the difference is explained; a
fixture with sorries, axioms and `module` files; restricted mode refuses it (test).

**BP4 — Generated site.** From BP3's data: the dependency graph (module clusters above about 300 nodes, ego view,
layout computed at generation time), node pages reusing BP2's component (Lean column always), API pages per module
from docstrings, search, freshness with the existing stale banner; served by `Ideil.Project.Serve`; *Blueprint: Open*
on a project without a blueprint offers it. Acceptance: generated sites for both test projects and for a project
with no blueprint (the PNT copy if SC1's agent left it, else a fixture), opened in IDEiL's web tab by a GUI script;
freshness after an edit and build.

**BP5 — LaTeX column for generated sites.** From a blueprint manifest, from leanblueprint TeX (`\lean{…}`,
`\uses{…}` scanned), or from math in the docstring; rendered by the site's KaTeX until TX7 lands. Acceptance: a
leanblueprint fixture and a docstring-math fixture show the column; nodes without LaTeX stay Lean only.

**BP6 — Scaffold (Create from Code).** Writes a verso-blueprint package next to the user's library (never inside
it) from the same structure: lakefile requiring the project by path and the fork pin, one chapter per module or
chosen cluster, nodes with `(lean := …)`, docstrings as statements, proof stubs, the summary pages; leanblueprint
statements carried over. Acceptance: the scaffold of a fixture builds with IDEiL's blueprint build and opens; the
user's files unchanged (hash before and after).

### 3.5 TeX — TexMath, a pure-Lean renderer at KaTeX parity

**The repository.** TexMath lives in its own repository, never inside IDEiL's tree, and nothing about it is
published:

1. TX1 creates it **locally**: `/Users/eric/Github/TexMath`, `git init`, Apache-2.0 `LICENSE`, KaTeX's MIT notice for
   the ported algorithms, tables and fonts (`LICENSE-KaTeX`), a `lakefile.lean` and `lean-toolchain` v4.35.0, and
   **no remote**. Agents commit there on branches and never push. Imports `Init` and `Std` only, so the UI core can
   use it.
2. A GitHub repository on Eric's account is created **only with his explicit go-ahead at that moment** (the
   overseer asks when TX3 is merged, or earlier if Eric wants the backup): then, and only then,
   `gh repo create eric-vergo/TexMath --private` and a push of the main branch. No public repository, no package
   registry entry, no mention in public forks until Eric decides.
3. IDEiL **requires** TexMath only from TX4 on: during development by path (`require texmath from
   "../TexMath"` resolves to the same sibling folder from the main checkout and from every
   `/Users/eric/Github/IDEIL-wt-*` worktree); once the private remote exists, by git at a pinned revision (Lake clones
   with Eric's own git credentials on this machine). The bundle build needs nothing else.
4. Work on TexMath runs in worktrees of that repository (`git -C /Users/eric/Github/TexMath worktree add -b
   wt-<pkg> ../TexMath-wt-<pkg>`); the agent's status file still lives in an IDEiL worktree
   (`docs/status/WP7-<pkg>.md`).

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| TX1 | TexMath repository, differential harness, parser and macro expander | M | open point 1 | ideil-worker | no | T1 |
| TX2 | Layout core I: symbols, fonts, spacing, styles, scripts, fractions, big operators | M | TX1 | ideil-worker | no | T2 |
| TX3 | Layout core II: accents, delimiters, `\sqrt`, colour, text, phantoms, kerns, rules | M | TX2 | ideil-worker | no | T2 |
| TX4 | Editor and Markdown-preview back end, replacing the bitmap path | M | TX3, FE11, FE12 | ideil-worker | no | T3 |
| TX5 | Layout rest: arrays and environments, stretchy pieces, the rest of the list | M | TX3 | ideil-worker | helper | T4 |
| TX6 | Math in hovers and the infoview | M | TX4, TX5 | ideil-worker | no | T4 |
| TX7 | Build-time HTML in the Verso forks | M | TX3, open point 2 | ideil-forks | no | T5 |
| TX8 | Remove the web-view math renderer | S | TX6, QA-TX | ideil-worker | yes | T6 |

**TX1 — Harness and parser (stage 1).** The differential harness from the spike (`docs/research/round7/b/texspike/`)
grown to the corpora (KaTeX's screenshotter cases and parse / error tests, the support table's examples, the 752
formulas of the two blueprint sites with their preludes, the `$…$` of Mathlib's docstrings in the test project's
packages, IDEiL's own manual and tests), run with KaTeX 0.19.1 in Node; expected values recorded into fixture files
so the Lean suite needs no browser; then the lexer, macro expander and parser of the whole function list with
KaTeX's exact error messages; the parity list generated from KaTeX's sources and gated. Needs KaTeX 0.19.1's source
and test corpus (open point 1). Acceptance: the parity report (accepted / rejected as KaTeX does / mismatched, per
corpus), mismatches 0 on acceptance and error messages; "no mismatch on a formula that matched before" as a gate.

**TX2 / TX3 — Layout core (stage 2).** Box-and-glue layout per KaTeX's rules (TeXbook Appendix G as KaTeX
implements it), fixed point at 2⁻¹⁶ em, KaTeX's metric tables generated, to a back-end-neutral display list
(positioned glyphs, rules, paths). TX2: symbols and all faces, spacing, styles and sizes, scripts, fractions and
`\binom` / `\genfrac`, big operators and limits. TX3: accents, `\left…\right` and sized delimiters, `\sqrt` as a
path, colour, `\text`, `\operatorname`, phantoms, kerns, rules. Acceptance: height, depth and width within 1e-3 em
of KaTeX on every formula the stage claims, per corpus, in the parity report; a worst-case formula (10 × 10 matrix
after TX5) lays out in ≤ 1 ms.

**TX4 — Editor back end (stage 3).** `prepareFrame` lays out each formula on screen synchronously (cached by
source, display, size), so `MathImg`'s pending state, placeholder phase and late re-layout go; `DisplayMap` keeps its
contract. Formulas are drawn with FE11's fractional glyph and rule operations through the existing C text path
(KaTeX faces loaded by raylib in C), or, where that is not enough, as bitmaps through the existing in-memory image
store; no new Objective-C. `IDEIL_MATH_ENGINE=lean|katex|auto` (auto: Lean when it accepts and supports the formula,
else today's path). Owns: **`Ideil/UI/MathImg.lean`**, **`Ideil/UI/DisplayMap.lean`**, the math part of
`prepareFrame`; it runs after FE12 so the editor tile is not shared. Acceptance: first formula after launch ≤ 30 ms,
a new formula ≤ 0.05 ms layout and drawn in the same frame, the keystroke frame with 420 formulas within one refresh
at the display's rate (8.3 ms at 120 Hz); 2× pixel comparisons against KaTeX in WebKit within tolerance on the
screenshot corpus; math goldens re-baselined once with the reason.

**TX5 — Layout rest (stage 4a).** Arrays and environments, stretchy arrows and braces, `\xrightarrow`, `\cancel`,
`\boxed`, `\tag`, `CD`, the rest of the parity list. TexMath repository only, so it can run before TX4. Acceptance:
the parity report reaches the corpora in full, or the remaining rows are listed.

**TX6 — Hovers and the infoview (stage 4b).** `MathScan` over hover and infoview Markdown; formulas as inline boxes in
the line layout of `PxHover` / `PxInfoBody` (line height = max of text and formula), display formulas as blocks;
hit testing of links in hovers kept. Acceptance: a docstring with `$…$` renders in its hover and in the infoview
(stub + GUI script); clicks on hover links still land.

**TX7 — Build-time HTML in the forks (stage 5).** In the verso and verso-blueprint forks, math rendered at site build
time into KaTeX-compatible HTML, KaTeX's CSS and fonts only, no script; formulas TexMath rejects keep the client path
with an error class; blueprint preludes become the expander's macro environment. Because the forks are public and
TexMath is private, the branches stay local until Eric decides (open point 2). Acceptance: the manual and both test
sites build with no KaTeX script; a pixel comparison of a sample against today's pages.

**TX8 — Remove the web-view renderer (stage 6).** After TX6 and its QA pass: `c/ideil_gui_math.m`,
`vendor/katex/page.html`, `katex.min.js` and `MathImg`'s pending protocol removed; ledger and credits updated.
Acceptance: accept green; the bundle 600 KB smaller; one Objective-C file fewer in `docs/PURITY.md`.

### 3.6 Library — offline books

**Licence gating** (OFFLINE-LEARNING, decision 8; not legal advice — the release-rights audit has the last word):

| Item | Licence as the files say | Treatment this round |
|---|---|---|
| Theorem Proving in Lean 4 | Apache-2.0 (prose not stated separately: flagged for the audit) | **bundled**, built by IDEiL's Verso pipeline; licence text shipped; attribution in THIRD-PARTY, Credits, the licences chapter |
| Lean Language Reference (4.35.0) | Apache-2.0 (same flag) | **bundled**, same |
| Mathematics in Lean | Apache-2.0 (same flag) | **download Library**, first item; licence shown and accepted on Get; trust recorded on Get |
| Functional Programming in Lean | no `LICENSE`; README names CC BY 4.0 for the original, the FRO's changes unclear | **not offered** until its author confirms; a link at most |
| The Mechanics of Proof; Hitchhiker's Guide to Logical Verification | no licence file | **links only** |
| Games (Natural Number Game and others) | content mostly Apache / MIT; GameServer and lean4game GPL-3.0 | **user-download only**; nothing GPL in the bundle; the native player is not in this round (open point 7) |

Rules for every item: the source URL, the pinned commit or tag, the toolchain and the licence are recorded with
it; the UI says "Lean books (community)" and each book's own title and authors, never "official"; an item whose
licence is unclear is never bundled. The overseer's licence follow-up named in the P7 brief was not found in
`ROUND7-OPPORTUNITIES.md` at `ffad17ac`; the overseer adds it to the LB briefs.

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| LB1 | Build TPIL and the Reference (4.35.0) with IDEiL's Verso pipeline | M | open point 1 | ideil-forks | no | O3 |
| LB2 | Bundle the two books, with notices and a place in Help | S–M | LB1, PV3 | ideil-worker | helper | O3 |
| LB3 | Library page: Get, Update, Remove, licence gating, trust on Get | M | TR8 | ideil-worker | no | O1 |
| LB4 | Mathematics in Lean: book tab, exercises in the editor, solutions | M | LB3 | ideil-worker | no | O2 |

**LB1 — Build the books.** Shallow sources of TPIL and the Reference at their 4.35.0-compatible revisions (open
point 1), built with the forks' Verso and IDEiL's pipeline (`scripts/books-build.sh`, freshness reuse as for the
manual), loading nothing from the network; "Open in Scratchpad" on each code block (a fork feature or a build-time
link to IDEiL's `lean:` scheme). Built sizes measured and reported. Acceptance: both sites build offline; the
sizes; a code block opens in IDEiL's scratchpad (GUI script).

**LB2 — Bundle the books.** `bundle-app.sh` copies the built sites; Help ▸ Documentation's tab (and the FE14 button's
page) lists the manual and the two books; served multi-root by `Serve`; licence texts in the bundle and the notices in
THIRD-PARTY, Credits and the licences chapter. Owns: the books block of **`scripts/bundle-app.sh`** (after PV3).
Acceptance: the bundle opens each book offline in a web tab (accept's web flow extended); bundle size delta stated.

**LB3 — Library page.** A Library tab: items with title, authors, licence, source and size; **Get** (shows the
licence and asks for acceptance, fetches the pinned revision, records trust for the folder through TR7), **Update**
(the tag matching IDEiL's toolchain), **Remove**; caches under `~/Library/Caches/ideil/library` with an
`IDEIL_LIBRARY=<dir>|off` override (test default off, home-guard coverage); links-only items open in the browser.
Tests use a local `file://` git repository as the source, so no suite touches the network. Acceptance: stub and GUI
scripts for Get / Update / Remove on the local source; a refused licence fetches nothing; restricted mode until
trusted.

**LB4 — Mathematics in Lean.** The book's static HTML in a web tab, the exercise files opened as a project (it shares
IDEiL's Mathlib pin `56a00585`), "Show solution" opening the matching `solutions/` file beside the exercise.
Acceptance: on the local test source, open a chapter, open its exercise, show its solution (GUI script); the
real item fetched once by the overseer on Eric's word, not by a suite.

### 3.7 Provenance

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| PV1 | Excerpts from compiled modules and checked roles, behind a ratchet gate | M | — | ideil-docs | no | L1, L2 |
| PV2 | Architecture chapters migrated to excerpts and roles | M | PV1 | ideil-docs | helper | L3 |
| PV3 | Build manifests in the bundle; no home path; raylib pinned | M | TR9 | ideil-worker | no | R1, R2, S-13 |
| PV4 | Verify This Build, and a second-folder GUI rebuild check | S–M | PV3 | ideil-worker | no | R3, R4 |
| PV5 | The manual's source and issue link to the private repository | S | — | ideil-docs | yes | decision 14 |

**PV1 — Excerpts and checked roles.** `{declSource N}` and `{declSig N}` in `manual/Manual/Meta.lean` on SubVerso's
`highlighted` facet and `SubVerso.Module.Decl`: real definitions with hovers, regenerated at every docs build from the
code the build compiles (signature-only and fields-only elisions); `{file}` (a tracked path, linked into the shipped
source), `{env}` (an `IDEIL_*` of the registry), `{cfun}` (a C function in the ledger); a report of plain spans that
could be roles, with a **ratchet** (the count may only fall) in the `docs` gate. Owns: `manual/Manual/Meta.lean`, the
docs gate scripts. Acceptance: a renamed declaration, file, variable or C function fails the docs build; the ratchet
self-test.

**PV2 — Chapters migrated.** Every Architecture chapter shows its key types as excerpts (about 50–70 in all) and its
checkable spans as roles; the ratchet lowered with each chapter. Acceptance: the docs gate green; the ratchet's
number recorded per chapter.

**PV3 — Manifests and inputs.** `BUILD-INPUTS.json` (commit, tree, dirty flag, source hash, toolchain and hashes of
its key files, vendored dependencies, raylib version and hashes, compiler, linker and SDK, build settings) and
`BUILD-OUTPUTS.json` (executables hashed with the identity slot zeroed and the signature removed, every other bundle
file, the manual's tree hash) in every bundle; the identity's hash covers the input manifest;
`-ffile-prefix-map` for the toolchain path in the C shims and the Lean C compile (S-13); raylib pinned by version and
hash (the build fails on a different bottle). Owns: **`scripts/bundle-app.sh`**, **`scripts/identity.sh`**,
**`lakefile.lean`** compile flags. Acceptance: no `/Users/` string in any shipped binary; manifests present and valid;
the build refuses a mismatched raylib (test with a fake prefix).

**PV4 — Verify This Build.** In About (`Ideil/UI/RunHelp.lean`) and the manual's *This Build* page
(`manual/Manual/ThisBuild.lean`): re-hash the shipped source against its manifest, re-hash the running binaries
(slot zeroed, signature removed, on a copy) against `BUILD-OUTPUTS.json`, verify the signature, show the rebuild
recipe; in Lean. A QA check builds the GUI in a second folder with a scratch `HOME` and compares. Acceptance: "matches"
on a fresh bundle; a flipped byte in a copy is reported with the file; the two-folder GUI build identical or each
difference named.

**PV5 — Source and issue link.** `IDEIL_MANUAL_SOURCE_URL` and the manual's issue link point at the private
repository (the checkout's `origin` URL and its issues page); the page says the repository is private.
Acceptance: the docs build; the links on a built page.

### 3.8 Scale-test findings (placeholder)

`SCALE-PNT.md` (the scale test on PrimeNumberTheoremAnd, worktree `IDEIL-wt-r7s1`) is still being written; the
agent's status names early signals only (the supervised engine slower than `lean` on large files, with asynchronous
elaboration off; a project jump and Back re-elaborating the whole file; abbreviation expansion inside the search
box). They are not a catalogue and nothing here is planned on them.

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| SC1 | **Fold in the scale-test findings** | S | `SCALE-PNT.md` merged | ideil-research | no | Q-rows |

**SC1.** Read the failure catalogue; map each item to an existing package (as an added acceptance row) or a new fix
package (`FX-SCn`, sized, with owner files and acceptance) in this file, and say which wait for the full campaign.
Acceptance: every catalogue item has a home or a stated reason; PLAN-7 updated in one commit.

### 3.9 QA, review and fix packages

After each milestone: an **independent QA pass** (`ideil-qa`, a different agent from the one that built it) on a
pinned main commit, a **review** (`ideil-review`) of the milestone's diff, then a **fix package** (`ideil-worker`) for
what they found. QA writes `docs/qa/round8/PASS-<id>.md` and bug rows `QA10-<pass><nn>` in `docs/qa/BUGS.md`; a review
writes `docs/review/<id>.md`. Findings that are security matters in IDEiL's own code get SECURITY ids (section 5).

| Milestone | Merged before | QA | Review | Fix | What QA covers |
|---|---|---|---|---|---|
| Feel 1 | FE2, FE3, FE4–FE7, FE14 | QA-FE1 | RV-FE1 | FX-FE1 | M2, M3, M9, M10 on IDEiL against VS Code's numbers; wheel on every surface; hand-check list for Eric (wheel, trackpad, momentum) |
| Feel 2 | FE8–FE13 | QA-FE2 | RV-FE2 | FX-FE2 | M1 and M2 in full; layout on every resize path; sessions; the whole M-table against VS Code |
| Trust 1 | TR1–TR5 | QA-TR1 | RV-TR1 | FX-TR1 | each fix attacked as its finding describes; regressions on web tabs, git, logs |
| Trust 2 | TR6–TR10 | QA-TR2 | RV-TR2 | FX-TR2 | restricted and trusted flows in both UIs, migration, the product bundle, the fuzz stage |
| Proofs | TR11–TR13 | — | RV-PF | FX-PF | statements say what SECURITY / the code claim; axioms; no vacuous hypotheses |
| Engine | EN2–EN4 | QA-EN | RV-EN | FX-EN | 4.36 fixture journeys; limited-mode messages; 4.35 unchanged |
| Blueprint 1 | BP1, BP2 | QA-BP1 | — | FX-BP1 | both sites, both themes, in IDEiL's web view |
| Blueprint 2 | BP3–BP6 | QA-BP2 | RV-BP | FX-BP2 | auto-blueprint on built projects, trust refusal, freshness, scaffold |
| TeX | TX4, TX6 | QA-TX | RV-TX | FX-TX | math in editor, preview, hovers, infoview; parity report; pixel samples (TX1–TX3 and TX5 are reviewed through RV-TX's reading of the parity reports) |
| Library | LB1–LB4 | QA-LB | — | FX-LB | books offline, Library flows, licence gating |
| Provenance | PV1–PV5 | QA-PV | RV-PV | FX-PV | Verify This Build on a fresh bundle; ratchet; excerpt freshness |

Sizes: QA passes and reviews M, fix packages sized from the findings. Sonnet: no for QA and review.

### 3.10 Close

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| CL1 | Narrow umbrella imports with `lake shake`; rename round-numbered tests | M | every other code package | ideil-worker | helper | E12, K1 |
| CL2 | Final regression, report, hand-off | M | CL1 | ideil-qa | no | — |
| CL3 | Update `.claude/agents/*.md` and `docs/AGENT-RULES.md` with what the round changed | S | CL2 | ideil-docs | no | — |

**CL1** runs **solo** (no other slot active): it touches many imports and every test library. `lake shake` narrows
the umbrella imports; round-numbered test files and libraries (`LeanTests/R6*`, `R5*` and the like) get topical names,
with the lakefile, `feature-coverage` references and FEATURES rows updated; behaviour unchanged (goldens 0 px, TUI
scenarios byte-identical). Acceptance: accept green; the build's module count and a clean-build comparison reported.

**CL2**: the full acceptance on merged main (both builds), the fork suites, the journeys on Rokicki and
Noperthedron, the 4.36 fixture, the parity table against VS Code with every M-row, `docs/NIGHT-REPORT-7.md`,
`docs/HANDOFF.md`. No install unless Eric asks (section 5).

**CL3** is the round's last step: the agent definitions and `docs/AGENT-RULES.md` gain the new gates (parity, proofs,
fuzz, trust rows, product bundle, elan-default check, excerpt ratchet), the trust opt-in for test projects, the
product / test build, the no-new-Objective-C rule if it stays, the TexMath repository's rules; retired items removed.

**After the round, not inside it: the release-rights audit** (`RELEASE-RIGHTS.md`) is the gate before any public
release. It now also covers the two new MIT derivative works (the Code-OSS layout and scrolling logic, the KaTeX
port), the bundled books, the TexMath repository, and GMP / LGPL.

---

## 4. Order and concurrency

### 4.1 Dependency graph

```
Feel        FE1 ─┬─ FE4 ─────────────┐
                 ├─ FE5 ──────────┐  │
                 ├─ FE6           │  │
                 └─ FE2           │  │
            FE3 (VS Code numbers → FE2 targets)
            FE8 ───────────────── FE9 ─ FE10
                                   └─ FE11 (also TR4) ─ FE12 (also FE5) ─ FE13
            FE7, FE14 (free-standing)
Trust       TR1, TR2, TR3, TR4 (free-standing) ;  EN1 ─ TR5
            TR2 ─ TR6 ─ TR7 ─ TR8 ─ TR9 ─ TR14
            TR11 ─ TR12 (also TR1, TR2, TR3, TR6) ;  TR11 ─ TR13 (also FE5, FE8) ;  TR10 free-standing
Engine      EN1 ─ EN2 ─ EN3 ;  EN2 ─ EN4
Blueprint   BP1 ─ BP2 ─┐
            TR8 + FE7 ─ BP3 ─ BP4 ─ BP5 ;  BP4 ─ BP6
TeX         (open point 1) TX1 ─ TX2 ─ TX3 ─┬─ TX5 ─┐
                                            ├─ TX4 (also FE11, FE12) ─ TX6 ─ QA-TX ─ TX8
                                            └─ TX7 (open point 2)
Library     (open point 1) LB1 ─ LB2 (also PV3) ;  TR8 ─ LB3 ─ LB4
Provenance  PV1 ─ PV2 ;  TR9 ─ PV3 ─ PV4 ;  PV5 free-standing
Scale       SCALE-PNT.md ─ SC1
Close       everything ─ CL1 ─ CL2 ─ CL3
```

### 4.2 Hot files and who owns them

Two packages that own the same hot file never run at the same time. Beyond the ledgers of section 2:

| Hot file or area | Packages (in this order) |
|---|---|
| `IdeilGui/Loop.lean`, `c/ideil_gui.c`, `c/ideil_gui_input.c`, `c/ideil_gui_mbtn.c` | FE1 → FE6 (FE2 reads traces only) |
| `Ideil/UI/State/Layout.lean`, `Ideil/UI/Layout/*`, `Ideil/UI/PxFrame.lean` | FE4 → FE9 → FE10 → FE12 → FE13 → TX4 |
| `Ideil/UI/Reduce.lean` wheel arm, the `Run*` wheel arms | FE5 → FE13 |
| `Ideil/Term/Screen.lean`, `IdeilGui/Backend.lean`, `Raylib.lean`, `Stub.lean` | TR4 (one line) → FE11 → TX4 |
| `Ideil/Rt/IO.lean` | TR4 (`LineReader`) and FE7 (spawn): never concurrently |
| `c/ideil_sys.c`, `Engine/Supervised.lean` spawn | FE7 → BP3 |
| `Ideil/Project/Serve.lean`, `c/ideil_net.c` | TR1 → LB2 (multi-root listing) |
| `Ideil/Project/Git.lean`, `Workspace.lean`, `Ignore.lean` | TR2 → TR6 |
| `c/ideil_gui_webview*.m`, `RunWebTab.lean`, `RunWebJump.lean` | TR3 → BP2's IDEiL side → BP4 |
| `Ideil/UI/App/Files.lean` | TR4 → TR9 |
| `Ideil/UI/App/Jobs.lean`, `Ideil/UI/EngineBridge.lean` | TR6 → TR7 → BP3 (EN2 uses neither: its routing is in `Engines.lean`) |
| `Ideil/Engine/Client.lean`, `Ideil/Project/Engines.lean` | EN2 → EN3 → EN4 |
| `Ideil/Engine/Protocol.lean`, `EngineMain.lean` | FE7 (QoS message) → BP3 |
| `Ideil/UI/MathImg.lean`, `DisplayMap.lean` | TX4 → TX6 → TX8 |
| `PxSide.lean`, `PxWelcome.lean` | FE14 → FE9 |
| `scripts/bundle-app.sh`, `scripts/identity.sh`, `lakefile.lean` flags and targets | TR9 → PV3 → LB2 → TX8 |
| `scripts/accept.sh` structure | TR9 alone; others add rows in marked blocks (FE2, TR5, TR8) but not while TR9 runs |
| golden references | one re-baselining package at a time (FE9, FE14, TX4), each in one commit with the reason |
| `manual/Manual/Meta.lean`, docs gate scripts | PV1 → PV2; TR11 and EN4 add chapters through the chapter list only |
| the forks | one fork package at a time per fork (BP1, BP2, LB1, BP4–BP6, TX7) |
| the TexMath repository | TX1 → TX2 → TX3 → TX5 (TX4 and TX6 work in IDEiL) |

### 4.3 The first wave of five

| Slot | Package | Agent | Why first |
|---|---|---|---|
| 1 | **FE1** instrumentation | ideil-worker (Opus) | every Feel gate reads its trace |
| 2 | **TR1** server hardening | ideil-worker (Opus) | the most exposed finding; no overlap with Feel |
| 3 | **EN1** 4.36 toolchain and lean-beam probe | ideil-research (Opus) | unblocks EN2 and TR5; its downloads are allowed now |
| 4 | **BP1** black box | ideil-forks (Opus) | Eric's ask; small; opens the fork lane for BP2 |
| 5 | **FE3** VS Code harness | ideil-qa (Opus) | gives the targets before any Feel change lands; its download is allowed now |

No two of these share a file: FE1 owns the GUI loop's trace path, TR1 the server, EN1 a fixture and a decision file,
BP1 the fork and capture folder, FE3 `tests/parity/vscode/` and its scratch folder.

### 4.4 What each slot picks up next

Each slot has a lane; when its next package is blocked, it takes the first ready package of the shared queue below.
A QA pass, review or fix package of a finished milestone goes ahead of feature packages in whichever slot frees
first.

| Slot | Lane, in order |
|---|---|
| 1 — Feel frame path | FE1 → FE4 → FE5 → FE6 → FE9 → FE10 → FE11 → FE12 → FE13 |
| 2 — Trust | TR1 → TR2 → TR3 → TR4 → TR6 → TR7 → TR8 → TR9 → BP3 → LB3 → LB4 → TR14 |
| 3 — Engine, then TeX | EN1 → EN2 → EN3 → EN4 → TX1 → TX2 → TX3 → TX5 → TX4 → TX6 → TX8 |
| 4 — Forks | BP1 → BP2 → LB1 → BP4 → BP5 → BP6 → TX7 → LB2 |
| 5 — Measurement, pure code, proofs, provenance | FE3 → FE14 → FE8 → FE7 → FE2 → TR11 → TR10 → TR5 → TR12 → PV5 → PV1 → PV3 → PV4 → PV2 → TR13 → SC1 (when its input lands) |

**Shared queue** (by priority): the QA / RV / FX packages as milestones close; SC1; any lane package whose
dependencies are met. Concurrency checks the overseer makes before each dispatch: the hot-file table above; FE7 not
beside TR4; TR9 not beside a package adding `accept.sh` rows; TX4 only after FE12 merged; one golden re-baseline at a
time; one package per fork. CL1 waits until every other code package is merged and runs alone; CL2 and CL3 follow.

If open point 1 is not settled when slot 3 reaches TX1 or slot 4 reaches LB1, those slots take from the shared queue
and the TeX / Library lanes shift later; if open point 2 is "defer", TX7 drops out of slot 4.

---

## 5. Round rules that differ from or add to `docs/AGENT-RULES.md`

- **Budget**: five agents at a time, each allowed one subagent at a time; follow-on packages start as slots free.
  Every dispatch names its model (Opus by default, Sonnet where the table says yes or helper).
- **Records**: status `docs/status/WP7-<pkg>.md`, decisions `docs/decisions/WP7-<pkg>-<topic>.md`, night log
  `docs/NIGHT-LOG-7.md`, QA `docs/qa/round8/` with bug rows `QA10-<pass><nn>`, reviews `docs/review/<id>.md`, the
  report `docs/NIGHT-REPORT-7.md`. New test files get topical names (no round or package numbers; check
  `ls LeanTests` for collisions); scenario numbers continue from the highest in `tests/scenarios/`.
- **Allowed downloads, and nothing else large**: (1) the pinned VS Code `darwin-arm64` copy and the pinned lean4
  extension `.vsix` for FE3, into a scratch folder outside every checkout (recommended `/Users/eric/ideil-scratch/`, kept
  across reboots so it is fetched once), launched only with its own data and extensions folders and a scratch
  `HOME`; never the installed VS Code, its profile or its folders; (2) the 4.36 toolchain via `elan toolchain install`
  (EN1). The small 4.36 test project is made locally with that toolchain's `lake new`, not downloaded. Anything else
  (KaTeX source, book sources, Mathematics in Lean, a Mathlib cache, a scale-campaign project) waits for Eric's word
  (open point 1). Free disk below 100 GiB: stop and report.
- **Toolchains**: never `elan default`, never `elan override` outside a scratch folder, never a change to IDEiL's
  `lean-toolchain`, lakefiles or manifests toward 4.36; TR5's scratch `ELAN_HOME` is the only place a different default
  exists.
- **No new Objective-C** anywhere this round; existing Objective-C files may only lose lines or change a constant. New
  C stays within the 100-line rule and the ledger (open point 6).
- **Watch mode is on, for the golden suite only, at Eric's request.** Agents honour it (a golden run shows in the
  watch window), never turn it on or off, and expect the golden suite to run visibly.
- **Installs into `/Applications` only when Eric asks**, through the overseer; CL2 does not install by default.
- **The embargo**: the embargoed upstream matter is not written down anywhere — not in this repository, its
  commits, the forks, TexMath, issues or web searches. Fork work stays clear of the area it concerns unless the
  overseer clears it. Anything that might touch it goes to the overseer in one line.
- **No time estimates** of any kind in documents, status files, reports or hand-backs; relative size only.
- **Security findings in IDEiL's own code** are written up in `docs/research/round7/SECURITY.md` (or
  `HARDENING.md` for robustness): the next free id (S-16 onwards), severity, location, a PoC **as a description**
  (never an exploit kit), the fix, the test, and later "fixed in `<commit>`" and "proved by `<theorem>`". Commit
  subjects name the id, not the attack. A suspected flaw in a third-party tool or dependency is never written down: one
  line to the overseer in the hand-back, nothing else.
- **Workspace trust touches every suite.** From TR6 on, every new suite or fixture states its trust: the harness
  writes the fixture roots into the isolated `IDEIL_HOME`'s trust file through `IDEIL_TRUST=<file>` (the harness
  default is a file listing the suite's own `/tmp` copies, never "trust everything" in a product build); suites that
  test trust use an empty file. No suite trusts a folder outside `/tmp` or its fixtures. TR8 is the only package that
  migrates suites in bulk; later packages add their own fixtures to the list.
- **Product and test builds** (from TR9): suites run on the test build; product-only checks are static plus one
  launch under the GUI lock. A test hook added later exists in the test flavour only.
- **TexMath**: local repository without a remote until Eric's explicit go-ahead; agents never create a GitHub
  repository, never push TexMath, and never push a fork branch that depends on it until Eric decides (open point 2).
- **Code-OSS and KaTeX ports**: the credit goes in the module docstring's *References* and `docs/THIRD-PARTY.md`
  from the first commit (the four-line file header stays as the style gate wants it); logic is ported, not text.
- **QA passes** test a pinned main commit and report against it; merges may continue meanwhile. Real-input checks
  only under the GUI lock through the guarded tools; Eric's hand checks are listed in the pass file, not performed
  for him.

---

## 6. Verification for the round

### What "done" means per track

| Track | Done when |
|---|---|
| Feel | M1–M10 measured on IDEiL and VS Code on the same Mac, file and window; every IDEiL gate at or within its target in `accept.sh`; FX-FE2 merged; Eric's hand checks (wheel, trackpad, momentum, resize) listed with results |
| Trust | TR1–TR4 findings closed with tests; workspace trust on by default with the prompt; every suite migrated; the product bundle without hooks; TR12's theorems in the `proofs` stage; the fuzz stage green; SECURITY.md rows updated with "fixed in" and "proved by" |
| Engine | the 4.36 fixture has diagnostics, goals and every request lean-beam answers, through engine rows and a GUI script; older toolchains show the limited message; 4.35 unchanged; IDEiL's toolchain files untouched |
| Blueprint | the black box gone in IDEiL's web view; node pages on both real blueprints; any built project gets a generated site behind trust; the scaffold builds |
| TeX | TexMath parity reports at every stage; the editor, preview, hovers and infoview draw math without the web view (`auto`), within the performance budget; the web-view renderer removed; TX7 per open point 2 |
| Library | TPIL and the Reference open offline from the bundle; the Library page gets, updates and removes on a local source with licence gating and trust; Mathematics in Lean's flow works |
| Provenance | excerpts and checked roles in every Architecture chapter with the ratchet; manifests in the bundle; Verify This Build reports "matches"; the two-folder GUI rebuild compared; the source link points at the private repository |
| Close | imports narrowed and tests renamed with behaviour unchanged; CL2's full run green; the report and hand-off written; agent definitions and AGENT-RULES current |

### Additions to the acceptance scripts

| Where | Addition | Package |
|---|---|---|
| `accept.sh` | `parity` row (M1–M10; report-only, then failing per metric) | FE2 |
| `accept.sh` | trust rows: marker fixture restricted / trusted, `core.fsmonitor` fixture | TR8 |
| `accept.sh` | product bundle: static check + one locked launch; test bundle drives the suites | TR9 |
| `accept.sh` | `elan-default` row: suites under a scratch default | TR5 |
| `accept.sh` | Verify This Build on the fresh bundle; no `/Users/` in shipped binaries | PV3, PV4 |
| `accept.sh` | books open offline in the web flow | LB2 |
| `qa.sh` | `proofs` stage (build, axiom allow-list) | TR11 |
| `qa.sh` | `fuzz` stage (fixed seed, fixed count) | TR10 |
| `qa.sh` / docs gate | excerpt and role checks, ratchet | PV1 |
| engine suite | `beam436` rows; limited-mode rows on the 4.34.1 fixture | EN2–EN4 |
| TexMath | parity report and "no regression" gate in its own test run; IDEiL's math rows for `IDEIL_MATH_ENGINE` | TX1–TX4 |
| home guard | VS Code scratch copy leaves Eric's VS Code folders unchanged; library and auto-blueprint caches isolated | FE3, LB3, BP3 |

After the round, before any public release: the release-rights audit, then a decision on GMP / LGPL.

---

## 7. Risks and containment

| Risk | Containment |
|---|---|
| The point-first layout breaks many stub tests and every golden at once | FE8 lands the pure core with properties first; FE9 re-baselines goldens once in one commit; FE10 is separate; revert rather than patch on an unexplained diff |
| Momentum and precise scrolling without `NSEvent` flags feel wrong | the classifier is tested on recorded sequences; M2's distance gates hold regardless; Eric's hand check in QA-FE1; a later round can revisit the Objective-C rule with evidence |
| 120 Hz drawing raises idle or thermal load | display rate only while something moves; M9 idle gate stays; FE1's trace records frames drawn while idle |
| Workspace trust breaks suites or annoys on every project | behind a switch until TR8 migrates every suite; the migration of recent projects (open point 4); the marker fixture proves restricted mode runs nothing |
| A security fix regresses web tabs, blueprint jumps or git | each TR package keeps accept's web and git flows; QA-TR1 attacks and regresses both |
| Proofs drift from the code they are about | the `proofs` stage fails with the theorem's name; the author fixes proof or statement in the same commit |
| lean-beam's interfaces change (beta) | EN1's contract file pins the version; EN2 isolates Beam behind IDEiL's engine interface; older toolchains are unaffected |
| The 4.36 toolchain or Beam leaks into IDEiL's own build | toolchain files diffed in EN1–EN4 acceptance; TR5's scratch `ELAN_HOME` only |
| TexMath's long tail swallows a lane | stages ship one at a time behind `auto` with KaTeX as fallback; the parity report is the progress measure; TX8 only after QA-TX |
| TexMath leaks into public forks | TX7 branches stay local (open point 2); no remote without Eric's go-ahead |
| Auto-blueprint runs project code | only in the supervised worker, only for trusted folders, refused in restricted mode (test) |
| Book builds fail on the forks' Verso or are large | LB1 measures and reports sizes before LB2 bundles anything; a book that does not build stays out of the bundle |
| Library items bring licences IDEiL cannot honour | the gating table; nothing with an unclear licence bundled; the release audit after the round |
| Hot-file collisions between five slots | the ownership table in 4.2; append-only ledgers union-merged; the overseer's dispatch checks |
| Downloads on a metered connection | only the two allowed downloads; everything else waits for Eric (open point 1); no suite touches the network (Library tests use a local source) |
| The scale test changes priorities | SC1 maps its catalogue into packages when it lands; nothing in the first waves depends on it |
| Machine and owner safety | AGENT-RULES "Never" unchanged: no restart, shutdown, logout or sleep; no global input; hidden background instances; crash-dump guards; watch mode honoured |

---

## 8. Open points for Eric

Each is a choice; the recommended option is first.

1. **Small source fetches beyond the two allowed downloads** (KaTeX 0.19.1's source and test corpus for TX1; shallow
   sources of Theorem Proving in Lean and the Language Reference at their 4.35-compatible revisions for LB1; Mathematics
   in Lean once, for LB4's real check).
   - (a) **Allow these named shallow fetches** — recommended; TeX and Library start as soon as a slot reaches them.
   - (b) KaTeX now, the books later.
   - (c) None this round: TX1–TX8 and LB1–LB2, LB4 wait.
2. **TexMath and the public forks.** TX7 makes the verso and verso-blueprint forks depend on the private TexMath.
   - (a) **Develop and test TX7 locally; push and merge into `sbs` only when TexMath is made public** — recommended.
   - (b) Push the fork branches now (the forks then name a private repository and carry its glue code in public).
   - (c) Defer TX7 to a later round.
3. **Scroll position on resize, vertical half.** VS Code keeps both scroll positions on resize (the caret may leave
   the view); IDEiL today keeps the caret visible vertically.
   - (a) **VS Code's rule in both directions** — recommended (parity).
   - (b) VS Code's rule horizontally, IDEiL's caret-visible rule vertically.
4. **Workspace trust for the projects you already use.**
   - (a) **Trust your current recent projects once, by migration, with a notice** — recommended.
   - (b) Prompt for each of them on its next open, like any new folder.
5. **End-to-end (photon) latency measurement.** It needs a small screen-capture test tool, which would be new
   Objective-C or Swift outside the product.
   - (a) **App-level comparisons only this round (input dispatch to frame / swap on both apps), plus your hand
     check** — recommended.
   - (b) Allow a small capture tool in the test tooling only, never shipped.
6. **Scope of "no new Objective-C".**
   - (a) **No new Objective-C anywhere; new C allowed within the 100-line rule** (pacing, QoS, glyph drawing in C) —
     recommended.
   - (b) No new native code at all (C included): FE6, FE7 and TX4 then use only existing native entry points, and
     their targets may not all be reachable.
7. **Games in the Library.**
   - (a) **Links and user-download instructions only this round; the native game player in a later round** —
     recommended.
   - (b) Add the data-format check now (small), the player later.
   - (c) The native player this round (large; adds a lane).

---

## Inputs not available when this plan was written

- `SCALE-PNT.md` (`/Users/eric/Github/IDEIL-wt-r7s1/docs/research/round7/SCALE-PNT.md`) did not exist; SC1 is the
  placeholder.
- The overseer's licence follow-up named in the P7 brief is not in `ROUND7-OPPORTUNITIES.md` at `ffad17ac`; the
  Library gating above follows decision 8 and `OFFLINE-LEARNING.md`.
- Every number in the M-table's "today" column comes from the research documents (round 6 R, F-7, PERF-PARITY);
  none was re-measured for this plan.
