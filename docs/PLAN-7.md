# IDEiL round 7: feel parity, trust, and reach

**Approved by the owner on 2026-11-12.** The owner answered the plan's last open points on 2026-11-12
(decisions 32–35), took decisions 36–49 later the same day (web tabs, git, testing, the node view, LeAnTeX
names, the wheel, parallel agents) and decisions 50–93 during the run (recovery, the engine, trust, the
proofs, scrolling, the theme designer, the stats page, the disk image, the books, the toolchain); he also
added features during the run, which section 3.12 specifies. Section 8 lists what is still to be put to
him. The approved overseer plan is `~/.claude/plans/federated-baking-widget.md` (its
sections "IDEiL Round 7 — plan for approval" and "Round 7 — decisions from the down-select", items 1–30); this file
is the executable version, written from main `ffad17ac` on the research of `docs/research/round7/` (starting point
`ROUND7-OPPORTUNITIES.md`) and brought in line with the owner's final answers and the first scale-test findings
(section 3.8). Every package is meant to be runnable by an agent that has this file, `docs/AGENT-RULES.md`, the code
and the documents it names. Where this file and the decisions disagree, **the decisions win** and the overseer is
told; where `ROUND7-OPPORTUNITIES.md` recommends something the decisions changed (lean-beam instead of plain LSP, a
first-open prompt, test hooks this round, books bundled, no new Objective-C), this file follows the decisions.

The standing rules are `docs/AGENT-RULES.md`; section 5 lists only what this round adds or changes. File and line
references are from `ffad17ac`; lines drift, re-check before editing.

Sizes are relative: **S** small, **M** medium, **L** large. There are no time estimates in this document.

---

## 1. Goals and the decisions

**Goal.** Eric: "Deep on all three. We are building world class software that will be scrutinized by experts."
The three are **Feel** (VS Code parity in layout, scrolling, pacing and latency, measured against a real VS Code),
**Trust** (opening a project no longer runs its code unasked; the known findings fixed and the fixes proved) and
**Reach** (lean-beam for new toolchains, blueprints for every project, a Lean TeX renderer, offline books,
provenance a reader can check). The budget began as "You can have new agents run after the others complete. The
budget is for agents at a single time" — five agents at once, each with one subagent; the owner's number now is
**at most six package agents at once** (2026-11-13; decision 49's row), and a package runs when its dependencies are
merged, its hot files are free and a place under the cap is open (section 4).

### The decisions, compactly (1–22 from the down-select, 23–35 the answers to the plan's open points, 36–49 taken after the plan was written, 50–104 taken during the run)

Where a later decision replaces an earlier one, the earlier row is rewritten to today's meaning and names the
decision that replaced it.

| # | Decision | What it means here |
|---|---|---|
| 1 | Shape: deep on all three | every track below has full depth; nothing is a token package |
| 2 | Agents at a time: five, each with a subagent, at first; replaced by decision 49 and then by the owner's cap of six (decision 49's row) | section 4 |
| 3 | Point-first layout for the GUI only, ported from VS Code's splitview (MIT, credited in THIRD-PARTY and module docstrings); the terminal keeps cells | FE8–FE10 |
| 4 | Workspace trust: a prompt on first open (Trust / Restricted for each new folder) | TR6–TR8 |
| 5 | VS Code scroll and pacing defaults (50 pt a notch, Option × 5, smooth scrolling off, 120 Hz while moving, idle at zero CPU), **but no new Objective-C**; trackpad momentum may stay approximate | FE5, FE6, FE12; section 3.1 "Without new Objective-C" |
| 6 | External engine via the FRO's lean-beam for 4.36+ toolchains. Its second half ("older toolchains stay limited") is **replaced by decision 75**: older toolchains go through plain `lean --server` with the same client | EN1–EN4 |
| 7 | Toolchain bump to 4.36 only after 4.36.0 stable, String-ordering audit first; for lean-beam work now, install the 4.36 toolchain via elan plus a small non-Mathlib 4.36 test project | EN1; nothing bumps IDEiL's own toolchain |
| 8 | Bundle the Apache-licensed books; the rest via a download Library, Mathematics in Lean first; FPIL waits on the author; Mechanics of Proof and the Hitchhiker's Guide are links; games are links (narrowed by 31). **Narrowed by decision 86 for this round**: only the Language Reference is bundled; Theorem Proving in Lean is a Library link until a revision matching IDEiL's Lean version exists | LB1–LB4; section 3.6 licence table |
| 9 | The TeX renderer in its own private repository (named by 27) | TX1–TX9; section 3.5 "The repository" |
| 10 | Tooling stays Python and shell; no porting of gates or generators | no G-packages |
| 11 | GMP / LGPL left to the release audit | out |
| 12 | The pinned VS Code copy may be fetched now (scratch folder, own data dirs, never the installed one); the full scale campaign waits | FE3; the PrimeNumberTheoremAnd test is folded in (section 3.8) and re-run by SC1 |
| 13 | Narrow umbrella imports (`lake shake`) and rename round-numbered tests, both as the last package | CL1 |
| 14 | The manual's source / issue link points at the private repository | PV5 |
| 15 | Separate product build (no test hooks) and test build this round; acceptance tests both | TR9 |
| 16 | Queued behind their dependencies: auto-blueprint (after trust), offline library + bundled books, docs tied to code + Verify This Build. Not selected: Linux builds (deferred with Windows) | BP3–BP6, LB, PV |
| 17 | Tests independent of `elan default` (every test names its toolchain) | TR5 |
| 18 | Round-6 leftovers, all three: Welcome logo above the title; keep Verso's light / dark control; workers detach from a hosting terminal's crash reporter in the product | FE14, BP2, FE7 |
| 19 | The black box: Eric opened the graph directly (not from search), so not the `?terms=` bar; reproduce in IDEiL's own web view and fix | BP1 |
| 20 | Theme fold: not ready; Eric will say when | out until he says |
| 21 | Installs into `/Applications` on request only | section 5 |
| 22 | Watch mode on, golden suite only (toggled by the overseer at his request) | section 5 |
| 23 | Native code: no new Objective-C; new plain C is allowed (100-line rule, ledger) | FE6, FE7, TX4; section 5 |
| 24 | Allowed fetches besides the VS Code copy and the 4.36 toolchain with its small non-Mathlib project: KaTeX 0.19.1 source with its test corpus; shallow sources of Theorem Proving in Lean and the Language Reference (report to the overseer first if a fetch exceeds about 500 MB); Mathematics in Lean once. Nothing else large | TX1, LB1, LB4; section 5 |
| 25 | Resize: VS Code's rule in both directions (scroll kept and clamped; the caret may leave the view) | FE4 |
| 26 | Workspace trust and existing recent projects: **no migration** — each prompts on its next open | TR7 |
| 27 | The renderer and its repository are named **LeAnTeX**: a private repository `eric-vergo/LeAnTeX`, created by the TX1 agent with `gh repo create --private` (approved), required by IDEiL as a dependency | TX1–TX9; section 3.5 |
| 28 | LeAnTeX is made public **after the end-of-round review**, not early (the owner, 2026-11-12, replacing "public once the parser and layout core pass the differential tests"); the overseer asks him at that point; the MIT notices for the KaTeX-derived parts are in place first; until then TX7's fork work stays on local branches and nothing public names LeAnTeX | TX7; section 3.5 |
| 29 | Latency: gates use the app's own traces; the owner confirms feel by hand; no capture tool | FE1–FE3, FE6 |
| 30 | The plan is approved (2026-11-12) | this file |
| 31 | Games: links only this round | LB3 |
| 32 | Document workers: every open tab keeps its worker until the tab closes (as Lean's server under VS Code does) | EN6 |
| 33 | Worker memory: no budget. Memory grows with the number of open tabs (a worker on a large Mathlib file measured 3–4 GB in SCALE-PNT); EN6 shows per-worker and total worker memory in the status bar, and SC1 reports memory with 5, 10 and 20 files open | EN6, EN7, SC1; section 7 |
| 34 | Search and picker inputs take text as typed, as in VS Code; abbreviations expand only in the editor | FE15 |
| 35 | The first wave is confirmed as written: FE1, TR1, EN5, BP1, FE3 | section 4.3 |
| 36 | Web tabs, IDEiL's own sites: the toolbar shows just the page path; there is no Copy Link action; the limits stay (a link acts within 2 s of a press, one action per press, at most 3 browser opens per tab in 10 s) | TR3 (merged: the toolbar shows the page path); FU1 for decision 47 |
| 37 | Git filters defined by the opened repository stay switched off for IDEiL's automatic git calls, in a trusted folder as in a restricted one | TR2's flags; TR6 |
| 38 | Full submodule status is shown in trusted folders only | TR6, TR7 |
| 39 | A test-scheduler package was started and cancelled; nothing of it is merged, and the foreground slot for real-input and visible suites is unchanged (`scripts/gui-lock.sh`, `docs/QA-GUI.md`) | section 5 |
| 40 | Per package the gate was the build with `--wfail` (test executables included), the package's own tests and `bash scripts/qa.sh --quick` ending `QA PASS`; `bash scripts/accept.sh` is not run per package. **Replaced by decision 94** (the light gate) from 2026-11-13 16:00 | section 2, section 5 |
| 41 | At a landing only the build on main is checked | section 5 "Landing" |
| 42 | The full acceptance runs once, on main, as a batch at the end of the round; from TR9 on it covers the product build and the test build | sections 2 and 3.9 |
| 43 | The independent QA passes and the reviews also run once per track; fix packages follow them. **Changed by decision 99**: they run beside the remaining packages as soon as a track is finished | section 3.9, 3.13 |
| 44 | The dependency-graph node view stays a panel over the graph: no split view, no page per node | BP2 |
| 45 | *Reveal in Blueprint* keeps opening the chapter page | BP2 |
| 46 | LeAnTeX: Lake package `leantex`, namespace `LeAnTeX`; the Noperthedron formula corpus stays local and uncommitted; the Rokicki corpus keeps its attribution | TX1–TX9; section 3.5 |
| 47 | Web tabs, display: the path shown for IDEiL's own sites is percent-decoded (shown raw when decoding would give control or direction-changing characters); status messages show the site path too | TR3 (the toolbar, merged), FU1 (percent-decoding, the status messages) |
| 48 | Wheel: over an unfocused editor group the wheel scrolls that group without moving focus; on image tabs it zooms; Shift-wheel scrolls sideways; Option-wheel is five times faster, in the terminal too; the trackpad factor is 1.25; the scroll constants are not user settings. **Decision 83 replaces it for one setting**: smooth scrolling, off by default | FU1 (merged); FE17 |
| 49 | Parallel agents: the cap was lifted on 2026-11-12, then **set by the owner to at most six package agents at once** (2026-11-13: "Let's bring it down to six"); landings by the integrator and read-only design runs do not count; scheduling follows the dependency graph (4.1), the hot-file table (4.2) and that cap. On 2026-11-14 about 11:50 the owner asked to finish "with fewer agents while still delegating everything": at most **four** at once from then on (the overseer's reading, told to him) | section 4, section 5 |
| 50 | Clean-up of the owner's home approved and done: the stray harness preference file deleted, `~/ideil-scratch` gone (its KaTeX checkout moved to LeAnTeX's git-ignored `.cache/katex-0.19.1`, where the tools look by default) | section 5 (no scratch folder in the home) |
| 51 | Old `<file>.ideil-recover` copies beside files stay ignored (not read once) | TR4 |
| 52 | Recovery copies also when there is no settings folder: in the per-user temp folder, never the shared `/tmp` ("wait, i changed my mind; lets do recovery copies") | TR4b |
| 53 | Recovery like VS Code: copies flushed to the disk as they are written (power-cut safe) and restored automatically on the next start after a crash or a restart; unsaved files reopen with their content and a notice on each tab, never-saved scratch buffers included | TR15 |
| 54 | Without a settings folder the copies stay in the per-user temp folder and cover crashes only | TR4b, TR15 |
| 55 | The elaboration target ("within 1.1 × of `lean`") is measured against `lean` run with the language server's options, which is what VS Code runs ("VS Code's mode"); against plain `lean` the figure is reported beside it | EN5, EN7 (`scripts/elab-parity.sh --gate`), FE2's M11 row |
| 56 | Lake lookup: reused across files — the first file of a project pays `lake setup-file`; later tabs start from the remembered project-wide path while the per-file check runs behind | EN5b |
| 57 | Proofs are strict: the three standard axioms only (`propext`, `Classical.choice`, `Quot.sound`); no `native_decide`, no `bv_decide`, no marked exceptions | TR11's allow-list, TR12, TR13 |
| 58 | The proofs chapter is its own part, "Proved Properties", after the API Reference, with live statements (the manual build depends on `proofs/`); every public theorem is listed and helpers are private | TR11, TR12, TR13 |
| 59 | LeAnTeX: the layout fixtures (about 13 MB) stay committed; the LICENSE appendix keeps the Apache template line; its own fixed dash pattern; unknown colour names are passed through; the other defaults (scaled points, glyph advances from the fonts, optional line width for display-mode tags) stand | TX2, TX5 (merged) |
| 60 | Manual source links point at the exact commit of the build when it is known, else `main`; the footer says the repository is private; the Credits wording for the KaTeX fonts stands | PV3, PV5 (merged) |
| 61 | Attributes: strings inside `@[…]` keep the attribute colour; every comment kind inside gets the comment colour; no separate preview setting for docstrings inside attributes | TX9 (merged) |
| 62 | The engine keeps `Elab.inServer` on (the same rules as VS Code's server) | EN5 (merged) |
| 63 | Test gates: a defect the fuzzer finds in another package's file is recorded and marked known-open, and the stage stays green until the fix lands; fuzz seed 7 with 2,000 inputs per target; a child's output line over 16 MiB is cut with a marker | TR10, TR4 (merged) |
| 64 | FU1's defaults stand: Option-wheel is five times faster also in full-screen terminal programs; messages about IDEiL's own sites show the site path, never the token; the shown location decodes path and fragment only; external addresses are shown raw | FU1 (merged) |
| 65 | Clean-up approved and done: the crash reports and the one crash-reporter bookkeeping file left by FE3's VS Code test copy deleted; the preference file shared with the owner's VS Code left untouched | FE3 |
| 66 | Workspace trust checks the folder where the code runs: the Lake root (engine, builds) or the repository top (git); the prompt names that folder (stricter than VS Code) | TR6, TR7 (merged) |
| 67 | A trusted folder covers every folder below it, as in VS Code | TR6 (merged) |
| 68 | Built sites from an untrusted folder are refused until it is trusted ("Refuse until trusted"); TR6's "allow viewing" is replaced | TR7 (merged); every flow that opens a project's site grants trust first |
| 69 | In restricted mode, Delete to the Trash, opening a link in the browser and the terminal's viewer window keep working; with trust switched off, git status keeps ignoring submodule changes (decision 38) | TR6, TR7 (merged) |
| 70 | Theme designer layout: **"Preview first"** (layout study variant 3, "For the color selection, variant 3 looks great"), chosen against the study's recommendation (Top tabs): a large preview of the whole app in the middle, a narrow list of the current page on the left, the selected value's card in the list column, a tray of seeds and the ladder along the bottom | TH5, TH6, TH15; `docs/research/round7/THEME-DESIGNER.md` |
| 71 | The preview is drawn by the app's own drawing code from a sample state, so it cannot drift; pointing works on everything the app draws; the contrast check measures the pairs the app really draws. The owner accepted that the designer's interface arrives late in the round | TH13, TH14, TH5, TH15 |
| 72 | Preview content: built-in sample scenes only, the same for everyone and repeatable in tests, never the user's own window | TH13 |
| 73 | Designer extras: a count of contrast problems on each page tab, and in a value's card its contrast against every surface it is drawn on | TH5, TH6 |
| 74 | Designer keys: `f` fixes the selected failure, `a` fixes all on the page, `F` runs Fit to theme | TH5, TH5b, TH7 |
| 75 | Older toolchains are no longer limited ("Let's revert that decision"): projects on a toolchain older than 4.36 (other than the pinned 4.35.0, which keeps IDEiL's own engines) get hover, definition, references, completion and the other requests Lean's server answers through plain `lean --server`, with the same client as the lean-beam route and without Beam's extras; a request an old server does not answer switches that feature off with a message; a clear message only for what IDEiL's own engines alone offer (kernel check, verify, declaration status); tested on toolchains already installed (4.34.1 the main fixture, much older ones as sanity checks), no downloads. Replaces the second half of decision 6 | EN2, EN3 (merged), EN4 |
| 76 | Narrow windows follow VS Code ("Let's duplicate vscode behavior"): the root row is laid out by the Code-OSS rule (panes overflow and are clipped, nothing is hidden automatically), the editor-group split stays proportional, and VS Code is followed wherever it has an equivalent; the infoview keeps the plan's table (no snap) | FE9, FE10 (merged) |
| 77 | Engine worker: **"Ship it, verified, with fallback"** — the supervised worker runs on the installed 4.35.0 toolchain's shared runtime (as `lean` and VS Code's server do), so it loads the plugin libraries of projects with precompiled modules; it is the default; before it starts, the toolchain's runtime libraries are checked against the hashes recorded at build time, and on a mismatch or a missing library IDEiL falls back to the built-in engine with a clear one-time message | EN9 (merged) |
| 78 | Scrolling details FE12 and FE13 left different from VS Code: **"All as VS Code"** — observed in VS Code first, then matched: the partly visible row under the last whole row is shown at rest; a press on a partly visible row reveals it; the completion list, the build output and the Library list scroll by points; the Welcome page's margin and the infoview's position across goal updates follow VS Code; every golden is re-baselined once | FE13b |
| 79 | The documentation package DOC4 runs now | DOC4 |
| 80 | Quitting with unsaved changes: **"As VS Code: no prompt"** — Quit (the menu, the key, macOS restarting) writes the recovery copies durably and exits; the next start restores every unsaved buffer with a notice on its tab; closing a single tab still asks; one setting brings the question on quit back | TR15 |
| 81 | The theme designer's colour-blindness view: **none this round** — no matrices are derived or added; the Check page says the view is not available | TH17 dropped; TH7 builds no simulation code |
| 82 | Terminal presets that use the terminal's own colours: **"Ask the terminal"** — the standard colour queries at start-up with a short time limit; replies are untrusted input parsed with bounds; terminals that do not answer stay "not measurable" | TH16 |
| 83 | Smooth scrolling: **"Build it, off by default"** — one setting, as VS Code's `editor.smoothScrolling` (off unless switched on; wheel notches ease). Replaces decision 48 for this one setting | FE17 |
| 84 | The workspace scan (Go to File, Find and Replace in Files, the sorry scan) and symbolic links: **"Inside the workspace only"** — links whose resolved targets stay inside the workspace are followed, with loop detection; nothing outside the workspace is listed, searched or rewritten (VS Code follows all links) | FX8 |
| 85 | The two layout differences FE9 left: **"Match VS Code in both"** — a divider drag is measured from the point where the pointer was pressed; the bottom panel's automatic height is a third of the window. Built with decision 78, so the goldens change once | FE13b |
| 86 | Theorem Proving in Lean in the bundle: **"Leave TPIL out for now"** — only the Lean Language Reference is bundled; TPIL is a link in the Library until a revision matching IDEiL's Lean version exists (it has no 4.35.0 revision; three Type Classes examples do not elaborate on 4.35.0). Narrows decision 8 | LB2, LB3's catalogue |
| 87 | A site path shown in a web tab's toolbar or in a message falls back to its raw, encoded form also when the decoded text contains invisible formatting characters (zero-width space U+200B, word joiner U+2060, byte-order mark U+FEFF and their kin), not only control and bidirectional characters | FX8 |
| 88 | A Lake project with no `lean-toolchain` file uses **elan's default toolchain, as VS Code and the command line do**; IDEiL reads the default and never changes it; when it is not IDEiL's own version the project runs through the external engine route and the status item names the toolchain. Replaces EN2's default (IDEiL's own toolchain by full path) | EN4 |
| 89 | The verso-blueprint fork's old feature worktrees whose branches are fully merged into `sbs` are removed, each checked first (merged, no uncommitted files); unmerged ones stay and are reported; the artifact cache stays. Done by the overseer while no fork package runs | between BP4 and BP5 |
| 90 | Delete dialogs in the Explorer: VS Code's wording and a Retry button on a failed permanent delete, with **Cancel selected** (the destructive button is never pre-selected: a deliberate difference from VS Code, for safety) | FX8 |
| 91 | Frame rate on battery: **no cap, as VS Code** (macOS's Low Power Mode lowers the display rate system-wide); nothing is built | — |
| 92 | raylib stays the graphics library ("nevermind, lets just use raylib"); nothing is ported; the pin stays strict as PV3 built it, and its mismatch message says what was expected, what was found and how to update the pin | FX8 (the message) |
| 93 | `scripts/bootstrap.sh` installs the pinned toolchain and leaves the machine's default toolchain alone; it prints how to set the default for those who want it | FX8 |
| 94 | Per-package gate: **"Build + own tests only"** (2026-11-13 16:00, after "it feels like we are burning a ton of time on testing this round"): a package builds with warnings as errors, runs its own tests and the fast static checks; it does not run `qa.sh --quick`. A sentinel agent runs the quick gate on main after every few landings, off the critical path, and what it finds becomes fix packages; the end batch stays. Replaces decision 40 | section 5 "Gate per package"; 3.13 |
| 95 | Agents no longer build the parent commit to show that their new tests fail there; timing runs, repeat runs and planted faults stay where a brief asks for them | section 5 |
| 96 | "please go ahead": the disk-image packages DM1, DM2 and DM3 run | 3.12 |
| 97 | Local Time Machine snapshots: "Yes, and again when needed": the overseer may thin local snapshots whenever free disk falls below 150 GiB, reporting each time; nothing else on the system is touched | section 5 |
| 98 | "Ok, 6 more full test runs is way too much. Please add a note to do a time spent analysis at the end of this round.": the sentinel runs at most once more; the end batch's acceptance is the final check; a time-spent analysis of the round (time and tokens per package and in total, before and after decision 94, with recommendations) is a required deliverable at the end | 3.13; CL2 |
| 99 | Speed-ups, all four chosen (2026-11-13 19:50): reviews and QA of finished tracks start at once, beside the remaining packages, inside the cap; two acceptance runs, not four; documentation once, at the end (packages write a "Docs to write" list; one documentation package writes them; the documentation checks may be red on main until then); package agents at high reasoning effort, reviewers and verifiers at max | 3.13 |
| 100 | PV2, CL1, TX7, LB4 and BP6 move to the start of round 8 (briefs kept, nothing dropped); FE18, TH18 and TH10 stay in round 7 | 3.14 |
| 101 | "Yes, add the rule": this session's Workflow launches are allowed by a rule in the repository's git-ignored `.claude/settings.local.json` | — |
| 102 | The built Language Reference: "Reuse the built copy" (2026-11-14, after the reboot wiped `/tmp`): an APFS copy of the Reference from acceptance run 1b's bundle to `/tmp/lb2-books/site/reference`; no download | 3.13 |
| 103 | The VS Code test copy: "Not now": it is not downloaded again; packages work from the recorded figures | 3.13 |
| 104 | Round 8's rules (2026-11-14 13:30): three Opus agents at once, each with one Sonnet subagent; agents take several tasks per batch, with one gate at the end of a batch (build, own tests, fast static checks); the time-spent analysis's recommendations apply; the owner starts round 8 after round 7 completes | 3.14 |

**Implied and uncontested:** the fix-regardless security set (SECURITY S-2 to S-6, S-8, S-9, S-11; HARDENING's
linear glob and input caps); QoS classes for IDEiL's processes; the Documentation button; the node page for real
blueprints now; credit Code-OSS; the last step of the round updates `.claude/agents/` and `docs/AGENT-RULES.md`. The
scale-test packages of section 3.8 (EN5–EN8, FE15, FE16, BP7, TX9) fix what the PrimeNumberTheoremAnd test measured
and serve the decided goal of performance parity; they add no new scope.

### Explicitly out of round 7

- Linux and Windows builds (and the `Platform` record work that would start them).
- Porting tooling (gates, generators, the acceptance runner) to Lean.
- The 4.36 toolchain bump for IDEiL itself, before 4.36.0 stable and the String-ordering audit.
- The full scale campaign (FLT, Sphere Eversion, Mathlib, other-toolchain projects) until the connection allows;
  only the PrimeNumberTheoremAnd test is folded in (section 3.8) and re-run at the end (SC1).
- The native game player and any game data in the bundle: games are links only (decision 31).
- The theme fold until Eric says so.
- The theme designer's colour-blindness view (decision 81): no matrices, no simulation code.
- Theorem Proving in Lean in the bundle, until a revision matching IDEiL's Lean version exists (decision 86); it
  is a link in the Library.
- A frame-rate cap on battery (decision 91): none, as in VS Code.
- Any port of raylib or GLFW, a renderer in Lean or a vendored copy of raylib: raylib stays the graphics library
  (decision 92).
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
- **After**: packages that must be merged first. **From**: the candidate id in `ROUND7-OPPORTUNITIES.md` §4, or a
  catalogue id of `SCALE-PNT.md` (SCALE-PNT-n).

Shared ledgers that many packages append to (one marked block per package, union-merged by the overseer, as in
round 6): `docs/FEATURES.md`, `docs/PURITY.md`, `docs/THIRD-PARTY.md`, `mac/Credits.html`, `lakefile.lean` rows,
`scripts/qa.sh` stages, `scripts/accept.sh` rows, `Ideil/UI/Commands.lean`, `KeyMap.lean`, `State.lean` fields,
`AppMsg.lean`, `manual/Manual.lean` chapter list, `docs/qa/BUGS.md`, `docs/NIGHT-LOG-7.md`.

Common acceptance for an IDEiL package (decisions 40 to 43) is the **quick gate** on the branch with main merged
in: `lake build --wfail` including the test executables, the package's own tests and evidence as its block below
states them (each fix with a test that fails on the parent commit and passes on the branch), and
`bash scripts/qa.sh --quick` ending `QA PASS`. No package runs `bash scripts/accept.sh`. Where a block below names an
`accept.sh` row or flow, the package adds the row and runs its own scripts or tests for it; the full `accept.sh` run
is the end batch of section 3.9, once on main, and from TR9 on it covers the product build and the test build.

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
| M11 elaboration of a large file (scale test) | 3.3–3.4 × `lake env lean` on large files (62–69 s against 17.6–21 s; 29 s against 8.8 s); 1.04–1.21 × on Rokicki's files of at most 300 lines | ≤ 1.1 × `lake env lean` (SCALE-TESTING §1's budget) on EN5's large reference files and ≤ 1.2 × on its small ones, same diagnostics at the same positions; first full diagnostics ≤ VS Code's on the same file (FE3) |
| M12 return to an elaborated file (scale test) | a tab or group switch, and Back after a jump into another project file, re-elaborate the whole file (in the test: 24 s for a jump target, then 60 s again on Back) | ≤ 1 s to the finished state, no re-elaboration, while the file's worker is kept (EN6) |

M11 and M12 come from the PrimeNumberTheoremAnd test (section 3.8), not from `PERF-PARITY.md`; they are
prerequisites for parity on any real project, because every other row is measured with a file that is checked.
Their gates are measured on a copy of `/tmp/pnt7` by EN5's script and EN6's scripts, and FE2 reports them as rows.

**Without new Objective-C (decisions 5 and 23), and what it costs.** No new Objective-C is written anywhere this round;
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
- *LeAnTeX glyphs* are drawn through the existing C text path (`c/ideil_gui_uitext.c`) or as bitmaps through the
  existing in-memory image store; no CoreText additions.

New plain C is allowed (decision 23): every new file under 100 lines, in the lakefile's object table and the ledger.

Latency (decision 29): every latency gate reads IDEiL's own traces (FE1) and, for the VS Code column, its own
tracing (FE3); there is no screen-capture tool; the owner confirms the feel by hand on a build the overseer names.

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
| FE15 | Search box and pickers at scale: input as typed, streamed results, VS Code's cap, Go to File race | M | FE5 | ideil-worker | helper | SCALE-PNT-7, 10, 11 |
| FE16 | Go to Symbol in Workspace | M | EN8 | ideil-worker | no | SCALE-PNT-10 |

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
FE9). M11 and M12 are reported as rows from EN5's and EN6's scripts when a copy of `/tmp/pnt7` exists (they are not
`accept.sh` gates, because `/tmp` does not survive a reboot). Two harness faults the scale test found are fixed
here: scripted runs request a frame on every loop while steps remain (`IdeilGui/Script.lean`, `frameWanted`), which
distorts idle-CPU numbers — a script step `idle <ms>` stops those requests while it runs, and M9 is measured only
inside such a step or after the script ends; and `qa2_cpu.sh` reads a stale pid file when a run name is reused — the
pid file is written per launch and checked against the live process. Owns: `scripts/parity.sh`, `tests/parity/`
(new), the `parity` block of **`scripts/accept.sh`**, the `frameWanted` block of **`IdeilGui/Script.lean`** (before
TR9), `docs/qa/round7/tools/qa2_cpu.sh`. Acceptance: the table on today's main with every metric filled or marked "probe missing" with
the reason; the gate's self-test fails a planted regression; idle CPU inside an `idle` step of a scripted instance
within 0.2 % of a core of a script-less instance; a reused run name reads the new pid (test).

**FE3 — VS Code side-by-side harness.** The only large download of the Feel track: a pinned VS Code `darwin-arm64`
zip and a pinned lean4 extension `.vsix`, into a scratch folder outside every checkout (section 5), launched with
`--user-data-dir`, `--extensions-dir`, `--disable-workspace-trust`, `--skip-welcome`, `--remote-debugging-port` and a
scratch `HOME`, under `crashpad-off`, never `/Applications/Visual Studio Code.app` and never Eric's profile. A home
guard row checks `~/Library/Application Support/Code` and `~/.vscode` before and after. The driver uses the
installed Playwright (Electron over CDP) from `tests/harness/node_modules`: wheel events with pixel deltas, key
events, Tracing for frame and input events, `ps` for memory and CPU, the same files and window size as FE2. There is
no capture tool (decision 29): comparisons are app-level (input dispatch to frame or swap) on both sides, and the
owner confirms the feel by hand. When a copy of `/tmp/pnt7` exists, M11's VS Code column (time to the first full
diagnostics of EN5's reference files under the lean4 extension) and M8 with those files open are measured too. Output: `docs/qa/round8/parity/VSCODE.md` with each M-row's VS Code number, which become FE2's targets.
Owns: `tests/parity/vscode/`, the scratch folder. Acceptance: every M-row has a VS Code number or a stated reason;
the home guard is clean; nothing written under Eric's VS Code folders.

**FE4 — Keep scroll on resize.** `State.resize` (`Ideil/UI/State/Layout.lean`, `resize` around L244) stops resetting
`scrollCol` to 0 and stops calling `ensureVisible`; both scroll positions are kept and clamped to the new maximum,
as VS Code does, **in both directions** (decision 25): the caret may leave the view on a resize and is not brought
back. The clamp needs "the widest visible line", computed cheaply from the lines on screen; the docstring's old
intent (text that fits after the window grew is shown from its start) is kept by that clamp. Live frames
(`IdeilGui/Loop.lean` `liveResize`) go through the same path. Owns: **`Ideil/UI/State/Layout.lean`** (`resize`,
`ensureVisible`). Acceptance: stub checks (1000 → 990 → 1000 pt with the caret at column 200 leaves `scrollCol`
unchanged; a height shrink with the caret on the last visible row leaves `scrollLine` unchanged and the caret below
the view; clamp at the new maximum in both axes); M1's text-x row passes for scroll; the goldens unchanged.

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
a worker whose file stops being active is told to lower its own class over its protocol (EN6 then keeps such
workers alive at the lower class instead of replacing them). In the same spawn call,
**product workers detach from a hosting terminal's crash reporter** (exception ports reset, as
`scripts/crashpad_off.py` does for the tests), so running IDEiL from a terminal inside VS Code cannot fill Eric's
disk. Owns: **`c/ideil_sys.c`**, the spawn block of **`Ideil/Rt/IO.lean`** (never concurrently with TR4, which owns
its `LineReader` block), the spawn sites in `Ideil/Engine/Supervised.lean` and `Ideil/Project/Build.lean`.
Acceptance: M10 — goal latency beside 24 default-QoS burners ≤ 1.2 × idle (the probe of FE2, five runs, median;
re-measured after EN5, because asynchronous elaboration changes how many threads the worker keeps busy);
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
references. Narrow windows follow VS Code (decision 76): the root row uses the Code-OSS rule, so panes overflow
and are clipped and nothing is hidden automatically (`layoutFit` is not used); the editor-group split stays
proportional; the infoview keeps the part table above (no snap). The two details FE9 left as before — a divider
drag measured from the divider instead of the press point, and the bottom panel's automatic height capped at 10
rows instead of a third of the window — follow VS Code through FE13b (decision 85). Acceptance: M1 in full (text x
0 pt, side bar constant until the editor reaches 220 pt, then shrinks to 170 and snaps); the full stub suite green;
FE2's M1 gate switched on; one golden commit.

**FE10 — Terminal layout and sessions.** The terminal runs the same `SplitView` in cell units, so `computeBase` and
the GUI path collapse into one; sessions store pane sizes in points (cells derived) and the split as a ratio, with
a reader for old session files. Owns: `Ideil/UI/Layout/Cells.lean`, **`Ideil/UI/Session.lean`**,
**`Ideil/UI/SessionText.lean`**. Acceptance: pty suite byte-identical where the layout is unchanged (differences
listed and justified); old session files load; the dead cell-first code removed.

**FE11 — Sub-point primitive.** Designed once for pixel scrolling and LeAnTeX: a fractional origin per tile and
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
offset (stub); goldens unchanged at offset 0. Where FE12 kept a behaviour that differs from VS Code (the space
under the last whole row left empty at rest; a press on a partly shown row does not scroll), FE13b matches VS Code
(decision 78).

**FE13 — Pixel scrolling in panes and lists.** The same for the tree, panel lists, quick pick, hover and the
infoview. Acceptance: M2's rows for each surface. The smooth-scroll setting is not part of FE13: it is FE17's
(decision 83); the lists FE13 left on whole rows (completion, build output, the Library list), the Welcome page's
margin and the infoview's offset across goal updates follow VS Code through FE13b (decision 78).

**FE14 — Documentation button and Welcome logo.** An activity-bar item beside Blueprint (`Ideil/UI/PxSide.lean`
`Item`, `actionAt?`) with its own codicon (Blueprint already uses `book`), opening or focusing the manual's web tab
(API search from there); the Welcome page's mark moved above the title (`PxWelcome.lean`, the cell Welcome
equivalent). Owns: `PxSide.lean`, `PxWelcome.lean`, the Welcome golden (one commit, reason stated). Acceptance: a
stub and a mouse-only GUI script open the docs by the button; FEATURES rows; the Welcome golden re-baselined once.

**FE15 — Search box and pickers at scale (SCALE-PNT-7, -10, -11).** Three faults the scale test measured on a
233-module project. (1) The Unicode-abbreviation input rewrites a Find in Files query (`\chapter` → `χapter`: 0 hits,
no hint; the truth is 10 hits in `blueprint/src/blueprint.tex`); the treatment is decision 34: search
and picker inputs take text as typed, as in VS Code, and abbreviations expand only in the editor. (2) Results are not streamed — the first hit appears only when
the search finishes — and the cap is 2,000 hits (`Ideil/UI/Search.lean` `cap`): results arrive in batches per
frame while the search runs, the tab counter grows, and the cap becomes VS Code's `search.maxResults` default of
20,000 with a "results cut at 20,000" row. (3) In Go to File, a query and Enter arriving in the same frame close the
picker without opening anything: the reducer applies the query before Enter acts, so Enter opens the top match of
the query as typed. Owns: **`Ideil/UI/RunSearch.lean`**, **`Ideil/UI/Search.lean`**, the query and accept arms of
**`Ideil/UI/RunPick.lean`** and `Ideil/UI/QuickPick.lean` (after FE5, which owns their wheel arms). Acceptance, on a
copy of `/tmp/pnt7`, against `docs/research/round7/s1/search_truth.py`: `\chapter` finds 10 hits in 1 file (inputs take text as typed); `^theorem\s` (regular expression) reports all 3,954 hits in 195 files, not 2,000; the first
hit of a whole-project `simp` search (9,636 hits) is drawn before the search has done a tenth of its files (trace);
a script that types a Go to File query and Enter in one frame opens the file in 10 runs of 10; the counts of every
other query of `search.txt` unchanged.

**FE16 — Go to Symbol in Workspace (SCALE-PNT-10).** VS Code's workspace symbol search (its `Cmd-T`): a picker
over every declaration of the project, from the `.ilean` files of built modules through EN8's reader, merged with
the open documents' live outlines; fuzzy match as Go to File's; Enter opens the declaration at its line; unbuilt
modules named in a row ("12 modules not built: their symbols are missing"). Owns: `Ideil/UI/RunSymbols.lean` (new),
the command and key rows. Acceptance, on a copy of `/tmp/pnt7`: a query for a declaration in a file that was never
opened lands on its line; results for a query within 200 ms once the index is loaded, with the load time reported;
the missing-modules row matches `unbuilt-modules.txt`; a stub test on a small fixture; FEATURES row.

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
| TR7 | Trust prompt and banner; recent projects prompt on next open | M | TR6 | ideil-worker | no | S-1 |
| TR8 | Every suite migrated; marker fixtures; trust switched on | M | TR7 | ideil-worker | helper | S-1 |
| TR9 | Product build without test hooks, and a test build | M | TR8 | ideil-worker | no | S-12 |
| TR10 | Fuzz stage | M | — | ideil-worker | helper | H3 |
| TR11 | `proofs/` package, `qa.sh` stage, axiom allow-list, "Proved properties" chapter | S–M | — | ideil-worker | no | V1, V6, V7 |
| TR12 | Security proof tranche | M | TR1, TR2, TR3, TR6, TR11 | ideil-worker | no | V2, V5 |
| TR13 | First general proof tranche (strict axioms, decision 57) | M | TR11, FE5, FE8, TR12, FX2 | ideil-worker | no | V3, V4 |
| TR14 | Visible bidirectional and invisible characters | S–M | — | ideil-worker | no | S-10 |

**TR1 — Site server hardening (S-2, S-3).** `Serve.respond` takes its file system as a record (`stat`,
`realpath`, `read`) so a model can stand in for the disk; the real path of every file must lie inside the root's
real path (the `within` that `BlueprintAnchors.resolveSource` uses); `Host` must be `127.0.0.1:<port>` or
`localhost:<port>`; a foreign `Origin` or `Sec-Fetch-Site: cross-site` is refused; a per-run random path token
prefixes every URL IDEiL opens; at most 32 connections with a whole-request deadline. Owns: **`Ideil/Project/Serve.lean`**,
`c/ideil_net.c`, the URL construction in `RunWebTab.lean` / `RunDocs.lean`. Acceptance: unit tests — a link to a
file outside the root → 403; a foreign `Host` → refused; the 33rd connection refused; the token required; the
existing four `..` encodings still 403; manual and blueprint tabs still load (the web flow, in the end batch).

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
still work (the package's scripted web flow; `accept.sh`'s in the end batch).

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
three suites green under the scratch default; the check added to `accept.sh` as a row (run in the end batch).

**TR6 — Workspace trust: model, store, chokepoint, restricted mode (S-1).** A trust record per folder in
`IDEIL_HOME/trust` (canonical real paths; loose files per file), with an `IDEIL_TRUST=<file>|off` override for tests
(and the harness default). One pure predicate `allowed : Trust → Cmd → Bool` applied **where every subprocess starts**:
the job interpreter (`Ideil/UI/App/Jobs.lean`) and the engine bridge's start path (`Ideil/UI/EngineBridge.lean`).
Restricted mode keeps the tree, editor, lexer highlighting, search, Markdown, images and the text outline; Lake,
engine, git and blueprint builds are off; the terminal stays (the user's own action), and so do Delete to the
Trash, opening a link in the browser and the terminal's viewer window (decision 69). The folder checked is the one
where the code runs, the Lake root or the repository top, and a trusted folder covers every folder below it
(decisions 66 and 67). A built site from an untrusted folder is refused until the folder is trusted (decision 68,
"Refuse until trusted", built by TR7; TR6 itself landed with "allow viewing"). In this package the switch defaults
to "everything trusted", so behaviour is unchanged until TR8. Owns: **`Ideil/UI/App/Jobs.lean`**,
**`Ideil/UI/EngineBridge.lean`** (start path), `Ideil/Project/Trust.lean` (new). Acceptance: unit tests of the
predicate over every `Cmd`; with the switch on in a test, the marker fixture (a lakefile that writes a marker when
elaborated) leaves no marker after open, tree, search and preview, and no `lake`, `git` or worker process is
started (process list); trusted mode writes it.

**TR7 — Trust prompt and banner.** On the first open of a folder that is not trusted, a dialog drawn by
IDEiL (no new Objective-C): "This folder can run code when IDEiL checks it" with **Trust** and **Stay restricted**;
the restricted state shown by a banner with a Trust action; loose files the same per file; the terminal UI asks in
its message line. Trust starts the engine and git at once. **No migration** (decision 26): projects already in the
recent list are treated like any new folder and each prompts on its next open; nothing writes a trust record
without an answer. The prompt names the folder whose code would run (decision 66). Every blueprint entry point
of an untrusted folder leads to the prompt instead of serving its site (decision 68, in the pure model as
`Effect.site`). The prompt also gates a Library "Get" (LB3). Owns: the dialog and banner surfaces, `RunWorkspace`
open path. Acceptance: mouse-only GUI script and pty scenario for both answers; a scratch home whose recent list
names a project prompts on that project's next open and has no trust record before the answer; stub tests for each
state.

**TR8 — Every suite migrated; marker fixtures; trust on.** The harness opts test projects in: the isolated
`IDEIL_HOME` of every suite gets a trust file listing its fixture roots (written by the suite's set-up, the
`IDEIL_TRUST` override), so suites behave as today; suites that test trust use an empty file. Covers the unit and
stub mains, the pty harness, `gui-drive.sh` and the GUI scripts, the engine suite, `accept.sh`'s journeys and
`mac-smoke.sh`. Then the default switches to "ask". Owns: test set-up code across `LeanTests/`, `tests/`, `scripts/`
(sweep; Sonnet helper for the mechanical part). Acceptance: the quick gate green with trust on, and `accept.sh`
green with trust on in the end batch; the marker and
`core.fsmonitor` fixtures as `accept.sh` rows (restricted: nothing runs; trusted: marker written); a count of suites
migrated equal to the count of suites.

**TR9 — Product build without test hooks, and a test build (S-12, decision 15).** Two flavours from one tree: the
**product** honours none of `IDEIL_GUI_SCRIPT`, `IDEIL_GUI_INJECT`, `IDEIL_OPEN_URL`, `IDEIL_SHELL`, the background
and trust-all test values, and does not link the inject objects; the **test** build honours them and shows "test
mode" in the title when any is set. `bundle-app.sh` builds the product by default and the test flavour with
`--test`. The design (a build flag through the lakefile, two targets, or a generated flavour module) is the
package's decision file. Owns: **`lakefile.lean`** targets and flags, **`scripts/bundle-app.sh`**,
**`scripts/accept.sh`** (structure), `IdeilGui/Script.lean`, the hook reads in `UI/App/Files.lean` and
`UI/App/Terminal.lean`. Acceptance: `accept.sh` (run in the end batch) runs the suites on the test build and checks
the product statically (no hook names in the binary's strings, inject objects not linked) and with one launch under the GUI lock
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
every edit, `Rect` facts and the split helpers, the GUI's packed mouse and key words over a Lean model of the
packer; and the feel code as it arrives: the wheel accumulator never loses distance (FE5), `SplitView`'s
properties (FE8). The proofs are strict (decision 57): the three standard axioms only, so **no `bv_decide`** and no
`native_decide`; the packed words are proved by `decide` on a finite model where it terminates or by bit-vector
lemmas by hand, or the package states exactly what could not be proved and why. Statements first, proofs second;
each theorem is about the definition the product calls, with a test or `#guard` showing its hypotheses can be
met. Every public theorem appears in the "Proved Properties" part (decision 58). Batteries in the proofs package
only if `String.splitOn` facts need it. After TR12 (both write the proofs package) and FX2 (the edit path it
proves things about). Acceptance: as TR12.

**TR14 — Visible bidirectional and invisible characters (S-10).** Bidi overrides (U+202A–202E, U+2066–2069),
zero-width and similar characters (U+200B–200F, U+FEFF) drawn as visible markers in both UIs, as VS Code's
`editor.unicodeHighlight` does, with a Problems row per file. It runs after TR9.
Acceptance: a Trojan-Source fixture shows the markers in both UIs and one Problems row; goldens unchanged.

### 3.3 Engine — elaboration parity, kept workers, and lean-beam for 4.36+

Projects on 4.36 or newer get hover, definition, references, completion and goals through the FRO's lean-beam;
4.35 projects keep IDEiL's own engines; projects on older toolchains get the same requests through plain
`lean --server`, with the same client and without Beam's extras (decision 75), and a clear message only for what
IDEiL's own engines alone offer. A Lake project with no `lean-toolchain` uses elan's default toolchain, read and
never changed (decision 88). **Nothing bumps IDEiL's own toolchain**: `lean-toolchain`, the lakefiles, the
manifests and the forks stay on 4.35.0.

**Engine parity first (SCALE-PNT-1 to -4, -9).** The PrimeNumberTheoremAnd test showed that on a real 4.35 project
IDEiL's own engine is the largest gap to VS Code: elaboration of large files takes 3.3–3.4 × `lake env lean`, and
one engine for the whole app re-elaborates a file on every tab or group switch and on Back after a jump. Every
project today is on 4.35 or older, so lean-beam (4.36+ only) does not close this gap; EN5–EN8 do, on IDEiL's own
engines, and they are prerequisites for "performance parity": M5–M8, M10, M11 and M12 are only meaningful once a
file is elaborated as fast as `lean` and stays elaborated. How they relate to the rest:

- *lean-beam (EN1–EN4).* Beam runs Lean's own server, which already elaborates asynchronously and keeps one worker
  per open file. EN5's measurement script and gate are reused by EN2 on `beam436` (Beam within the same budget), and
  EN6's document pool is the interface EN2 plugs into: a Beam project is one pool member per project (Beam manages its
  file workers itself), an IDEiL-engine project one per document. EN5–EN8 do not wait for EN1–EN4, nor the reverse.
- *QoS (FE7).* EN5 turns on asynchronous elaboration, which spreads a file's work over many threads; FE7's classes
  apply per process, so the active file's worker gets user-initiated and EN6's kept, inactive workers are lowered to
  utility by FE7's protocol message, so a kept worker never competes with the visible one. FE7's M10 gate is
  re-measured after EN5. EN6 follows FE7 (it owns the spawn sites EN6 builds on).

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| EN1 | 4.36 toolchain, test project and lean-beam probe | S | — | ideil-research | no | E5 / decision 6 |
| EN2 | One LSP client for lean-beam and plain `lean --server`: lifecycle, diagnostics, goals, routing | M | EN1 | ideil-worker | no | decisions 6, 75 |
| EN3 | Navigation and completion on both external routes | M | EN2 | ideil-worker | no | decisions 6, 75 |
| EN4 | Older toolchains through plain `lean --server`: hardening, messages, projects without `lean-toolchain` | S | EN3 | ideil-worker | yes | decisions 75, 88 |
| EN5 | Elaboration parity with `lean`, as a measured gate | M | — | ideil-worker | no | SCALE-PNT-1 |
| EN6 | Per-document workers kept for every open tab, with their memory shown | L | EN5, FE7 | ideil-worker | no | SCALE-PNT-2, -9 |
| EN7 | Worker memory within reach of `lean` | M | EN5 | ideil-worker | no | SCALE-PNT-3 |
| EN8 | Find All References: never "none" while checking; project-wide from `.ilean` | M | — | ideil-worker | no | SCALE-PNT-4 |

All four acceptances are measured on an APFS copy of `/tmp/pnt7` (PrimeNumberTheoremAnd at `938912b`, toolchain
4.35.0, built, kept on disk; section 5 "The scale fixture"), never on `/tmp/pnt7` itself, with the machine's load
average recorded beside every timing.

**EN1 — 4.36 toolchain, test project, lean-beam probe.** Install the newest 4.36 toolchain that ships lean-beam
(4.36.0 if stable by then, else the newest release candidate) with `elan toolchain install` — **never `elan default`,
never an override in Eric's folders**. Commit a small non-Mathlib fixture `tests/fixtures/beam436/` (`lean-toolchain`,
`lakefile.toml`, a few modules with a theorem, a `sorry`, an error, cross-module references) created with that
toolchain's `lake new`, copied to `/tmp` for runs. Probe lean-beam: how it starts (daemon, CLI, LSP plugin), which
requests it answers (diagnostics, goals, hover, definition, references, completion, code actions), its framing and
error behaviour, start-up and per-request latency, memory. Output: `docs/decisions/WP7-EN1-lean-beam.md` with the
interface contract EN2 implements, and what Beam does not answer (EN3 then reports those as limits, it does not
invent them). Acceptance: the decision file with measured numbers; no change to IDEiL's toolchain files (diff).

**EN2 — One LSP client, two external routes.** One client (`Ideil/Engine/External.lean`) implementing IDEiL's
engine interface over Lean's language server, for two routes (decision 75): lean-beam's plugin for projects whose
toolchain is 4.36 or newer (`Ideil/Engine/Beam.lean`), and plain `lean --server` for older toolchains other than
the pinned 4.35.0. Start in the project with its toolchain (trusted folders only, through TR6's chokepoint),
restart, diagnostics, goals, progress, shutdown; the QoS class of FE7; the `Content-Length` cap of H2 in
`Engine/Client.lean`. Routing in `Ideil/Project/Engines.lean`: 4.35 → today's engines, ≥ 4.36 → Beam, older →
plain `lean --server`. EN2 took IDEiL's own toolchain for a project with no `lean-toolchain`; decision 88 replaces
that with elan's default (EN4). Owns:
`Ideil/Engine/Beam*.lean` (new), **`Ideil/Engine/Client.lean`**, **`Ideil/Project/Engines.lean`**. If EN6 is merged
first, Beam projects enter its document pool as one member per project; otherwise EN6 adds them. Acceptance:
engine-suite rows on `beam436` (diagnostics, goals at a position, restart after a kill); elaboration of the
fixture's largest module within 1.2 × `lean` by EN5's script (the fixture is small); the 4.35 rows unchanged.

**EN3 — Navigation and completion on both external routes.** Hover, go to definition, find references,
completion (and rename / code actions where the server has them), wired to the same UI paths the embedded engine
uses, on the Beam route and on the plain route (decision 75). Acceptance: engine rows and one GUI script on
`beam436` and on an older installed toolchain for each request the server answers; the ones it does not answer
listed in the decision file and shown as unavailable, not as errors.

**EN4 — Older toolchains through plain `lean --server`, and projects without `lean-toolchain`.** Decision 75
replaced the "limited mode": EN2 and EN3 give older toolchains the language server's requests. What remains: (1)
hardening of the older route, request by request against EN3's table of what each server answers (4.36 with Beam,
4.34.1, 4.8.0, 4.3.0): a request an old server does not answer switches that feature off once with a clear note,
never an error dialog or a hang; a server that exits or crashes on a request leaves the editor usable and says
what happened; (2) the wording in one place (`Ideil/Engine/External/Limits.lean`), with a clear message only for
what IDEiL's own engines alone offer (kernel check, verify, declaration status and the other embedded-only
features) and a status-bar item naming the toolchain; (3) decision 88: a Lake project with no `lean-toolchain`
uses elan's default toolchain, which IDEiL reads and never changes; when it is not 4.35.0 the project takes the
external route; (4) a user-guide section "Toolchains and engines". Tested on toolchains already installed (4.34.1 the
main fixture, 4.8.0 and 4.3.0 as sanity checks); no downloads. Acceptance: stub, engine and pty checks on those
fixtures (a missing method, a crashing worker, a project without `lean-toolchain` under a scratch `ELAN_HOME`
whose default is not 4.35.0); the manual section builds; FEATURES row.

**EN5 — Elaboration parity with `lean` (SCALE-PNT-1, high).** The embedded engine, and so the supervised
worker, elaborates with `Elab.async` off unless `IDEIL_ELAB_ASYNC=1` (`Ideil/Engine/Embedded.lean` `elabOpts`; the
choice dates from `docs/decisions/WP-02-embedded-setup.md`, for deterministic snapshot trees and message order).
Measured: 62–69 s against 17.6–21 s for `lake env lean` on `IEANTN/ZetaAppendix.lean`, 29 s against 8.8 s on
`Wiener.lean`; with `IDEIL_ELAB_ASYNC=1` still 1.75 × (31.1 s against 17.8 s) with very high system time (99 s
against 50 s for `lean`); on Rokicki's files of at most 300 lines 1.04–1.21 ×. The package: (1) asynchronous elaboration on by default, as
in the language server, with the tests that relied on snapshot or message order rewritten to compare by position
(the old order stays available behind `IDEIL_ELAB_ASYNC=0` for a test that needs it); (2) find and remove the rest of
the gap — compare every option and environment setting with `lean`'s and the server's (thread pool size, the
`Task` priority of the elaboration, `Elab.inServer`, info-tree and snapshot reporting work, the worker's own polling
and progress traffic), with `sample` / `/usr/bin/time` profiles in the decision file; (3) a script
`scripts/elab-parity.sh` (from `docs/research/round7/s1/ref.sh`) that runs `lake env lean <file>` and
`ideil-engine --engine supervised --diags <file>` three times each on the reference files and prints the medians,
ratios, user and system times and the diagnostic positions. Reference files (paths in the project):
`ZetaConj.lean`, `Mathlib/Analysis/SpecialFunctions/Gamma/StripBounds.lean`, `Wiener.lean`, `IEANTN/Erdos392.lean`,
`IEANTN/ZetaAppendix.lean`, `IEANTN/CH2/CH2_part1.lean`. Owns: **`Ideil/Engine/Embedded.lean`** (`elabOpts`, the
reporting loop), the option and thread set-up of **`Ideil/Engine/Worker.lean`**, `scripts/elab-parity.sh` (new),
`docs/decisions/WP7-EN5-elab-parity.md`. Acceptance: on the copy, `Wiener.lean`, `IEANTN/Erdos392.lean` and `IEANTN/ZetaAppendix.lean` ≤ 1.1 ×
`lean`'s median wall time (SCALE-TESTING §1's budget) and the three smaller reference files ≤ 1.2 ×; user + system time ≤ 1.3 × `lean`'s on `ZetaAppendix.lean`; the same diagnostics at the same positions as
`lean` (16 errors on `ZetaAppendix.lean`); the engine suite and the stub suite green; M11's row in FE2's table.
The ratio's yardstick is `lean` run with the language server's options, as VS Code runs it (decision 55); the
figure against plain `lean` is reported beside it. `Elab.inServer` stays on (decision 62).

**EN6 — Per-document workers kept across switches (SCALE-PNT-2 and -9, high and low).** Today the app owns one
engine (`Ideil/UI/EngineBridge.lean`: "Owns one `Ideil.Engine.Engine`") and the supervised engine respawns its
worker for a second document (`Ideil/Engine/Supervised.lean`, `openDoc`). Measured: every switch to another project
file — a tab, the other editor group, Go to Definition into the project and Back — re-elaborates from scratch (in
the jump test: 24 s for the target `ZetaBounds.lean`, then 60 s again for `ZetaAppendix.lean` on Back); 20 files
opened in turn started 23 workers, never more than one live; with Wiener in the second group, focus back to the
first ended Wiener's worker. (Dependency files such as Mathlib's open read-only with no engine and keep the
current worker; that stays.) The package, SCALE-PNT's second recommendation: a document pool
(`Ideil/Engine/Pool.lean`, new) behind IDEiL's engine interface — one worker per open file, created on open,
routed to by path on every request, so a switch, a jump and Back, or focus moving between split groups reach the
worker that already holds the elaborated file; a worker whose document stops being visible is *parked*: lowered to
utility QoS (FE7's message) and kept; every open tab keeps its worker until the tab is closed, and closing a tab
stops its worker (decision 32). There is **no memory budget** (decision 33): nothing stops or evicts a worker to save
memory, so total memory grows with the number of open tabs, and a worker on a large Mathlib file measured 3–4 GB in
SCALE-PNT. The package therefore shows the memory where the user can see it: the status bar's engine item shows the
total resident size of all workers, and its hover (and, in the terminal UI, the same status line's expanded text)
lists each worker's file and resident size, sampled on a timer slower than the frame loop (the engine item is in
`Ideil/UI/EngineBridge.lean`, which EN6 already owns). A worker that dies is
replaced for its document only, and (SCALE-PNT-9) its document keeps its last diagnostics, marked stale, until the
new worker reports, with a status message that the worker stopped and was restarted — today the status bar shows
0 errors / 0 warnings for the whole re-elaboration and nothing says the worker died (the 1.4 s respawn and the kept
unsaved edit stay as they are). The existing `IDEIL_EMBEDDED_MAX_IMPORTS` switch to the external engine stays per
worker. Trust: the pool's spawn path is the engine start path TR6 guards; EN6 and TR6 never run at the same time,
and whichever lands second keeps the chokepoint on the pool's spawn. Owns: **`Ideil/UI/EngineBridge.lean`**,
**`Ideil/Engine/Supervised.lean`** (document lifecycle, after FE7's spawn change), `Ideil/Engine/Pool.lean`. Acceptance, on the copy, with the scale test's GUI scripts (`docs/research/round7/s1/steps/`,
re-pointed): after `ZetaAppendix.lean` is checked, jump to `ZetaBounds.lean`, wait for it, Back —
`ZetaAppendix.lean` shows its finished state within 1 s and no worker elaborates it again (today 60 s); a switch
between two checked tabs within 1 s (today a full re-elaboration); two split groups with different files keep both
workers through ten focus changes; the 20-file script starts exactly one worker per opened file and no respawn,
and the status bar's per-worker and total memory agree with `ps` sampling within 5 %, with 20 workers listed; a SIGKILL of the worker 20 s into a re-elaboration
(`s1/steps/restart.txt`) keeps the 16 / 9 diagnostics marked stale, says the worker was restarted, and respawns
within 2 s with the unsaved edit kept; the engine, stub and pty suites green; M12's row in FE2's table.

**EN7 — Worker memory within reach of `lean` (SCALE-PNT-3, medium).** The yardstick for memory and wall time is
`lean` run with the language server's options plus the project's own options (decision 55); EN7 switches
`scripts/elab-parity.sh` and its `--gate` to it and makes the gate check memory too. The supervised worker's peak memory is
34–38 % above `lean`'s on the same file (`Wiener.lean` 3.07 GB against 2.30 GB, `ZetaAppendix.lean` 3.83 GB against
2.87 GB). EN6 keeps several workers alive, and with no budget each one's size sets how fast total memory grows with the open tabs. The package measures
where the difference is (info trees kept for goals — `internal.cmdlineSnapshots` is off on purpose — the request
state and caches of `Ideil/Engine/Embedded/*`, reporting buffers, the kernel route), removes what is not needed for
hover, goals and references, and records the rest with numbers in `docs/decisions/WP7-EN7-worker-memory.md`. After
EN5 (asynchronous elaboration changes the profile). Owns: `Ideil/Engine/Embedded/*.lean` (request state), the
memory-related part of **`Ideil/Engine/Embedded.lean`** (after EN5). Acceptance, on the copy: peak RSS ≤ 1.1 ×
`lean`'s (SCALE-TESTING §1's budget of 10 %) on `Wiener.lean`, `IEANTN/Erdos392.lean` and `IEANTN/ZetaAppendix.lean`, and the resident size once the
file is checked reported; goals, hover and references unchanged (engine suite).

**EN8 — Find All References (SCALE-PNT-4, medium).** During a re-elaboration Find All References says "No
references found" (`Ideil/UI/RunNav.lean`, the `.references` arm), and references are searched only within the
current file. The package: while the file is not yet checked up to the position, the request waits for that
snapshot (with "Finding references when the file is checked…" in the status) instead of answering empty; then the
live result of the current file is merged with the uses in every other built module, read from the project's and
the packages' `.ilean` files by a reader `Ideil/Project/Ilean.lean` (new; FE16 and BP3 reuse it), grouped by file in
the References list, files edited since their build marked stale. Owns: the references arm of
**`Ideil/UI/RunNav.lean`** (never beside FE5 or FE13, which own its wheel arm), `Ideil/Project/Ilean.lean`, the
references panel rows. Acceptance, on the copy: for three declarations used across files (chosen by the agent and
counted from the `.ilean` files by a script committed with the package), every use in a built module is listed with
the right file and line; a request made during re-elaboration returns the full list once the file is checked, never
"No references found" (stub test with a slow fake engine, and a GUI script on the copy); the in-file rows unchanged.

### 3.4 Blueprint

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| BP1 | The black box on the dependency graph, reproduced in IDEiL's web view and fixed | S | — | ideil-forks | no | P3 |
| BP2 | Node page for real blueprints: LaTeX beside Lean, Lean always | M | BP1 | ideil-forks | no | P2 |
| BP3 | Auto-blueprint extractor in the supervised worker, behind trust | M | TR8, FE7 | ideil-worker | no | B1 |
| BP4 | Generated blueprint site for any built project | M | BP2, BP3 | ideil-forks | no | B2 |
| BP5 | LaTeX column for generated sites | M | BP4, BP7 | ideil-forks | no | B3 |
| BP6 | Scaffold a real verso-blueprint package from code | M | BP4 | ideil-forks | helper | B4 |
| BP7 | Recognise leanblueprint folders; honest build and import messages | S–M | TR2 | ideil-worker | yes | SCALE-PNT-6, -8 |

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
`\uses{…}` scanned, in the folder BP7 recognises), or from math in the docstring; rendered by the site's KaTeX until
TX7 lands. Acceptance: a leanblueprint fixture and a docstring-math fixture show the column; nodes without LaTeX
stay Lean only; on a copy of `/tmp/pnt7` the column shows the statements of its `blueprint/src/` TeX.

**BP7 — leanblueprint folders and honest messages (SCALE-PNT-6 and -8).** Belongs with the node-page work:
before a LaTeX column (BP5) or a generated site (BP4) can use a project's LaTeX blueprint, IDEiL has to recognise
it. Today any `blueprint/` folder counts as a Verso blueprint (`Ideil/Project/Workspace.lean`, the blueprint
detection), so on PrimeNumberTheoremAnd's leanblueprint folder Build runs `lake exe vbp` and fails with "unknown
executable vbp", and the status reads "exit 1 … 0 errors". The package: (1) a `blueprint/` folder is a Verso
blueprint only with `BlueprintMain.lean` / `VbpMain.lean` or a manifest naming `VersoBlueprint`; a folder with
leanblueprint's layout (`src/web.tex`, `src/plastex.cfg` or `src/content.tex`; `\lean{…}` macros) is recorded as a LaTeX blueprint —
Blueprint ▸ Build then says "This project has a LaTeX blueprint (leanblueprint); IDEiL does not build it" and, once
BP4 lands, offers the generated site, whose LaTeX column BP5 fills from that TeX; (2) a failing build whose output
has no parsed error shows its last error line instead of "0 errors" (`Ideil/Project/Build.lean`, the status line);
(3) the "imports not built: run build (F7)" warning (`Ideil/Project/Setup.lean`) names the first missing module and,
when that module is outside the default target, says `lake build <Module>` instead of F7, which would not build it.
Owns: the blueprint detection of **`Ideil/Project/Workspace.lean`** (after TR2, never beside TR6), the status line of
`Ideil/Project/Build.lean` (never beside FE7, which owns its spawn site), `Ideil/Project/Setup.lean`. Acceptance, on a
copy of `/tmp/pnt7`: Blueprint ▸ Build starts no `lake` process and shows the leanblueprint message; opening a file
that imports one of the modules of `docs/research/round7/s1/unbuilt-modules.txt` names that module and the
`lake build` command; a fixture whose `lake build` fails without a Lean error shows its error line; Rokicki and
Noperthedron still detected and built as Verso blueprints; stub tests for the three detections.

**BP6 — Scaffold (Create from Code).** Writes a verso-blueprint package next to the user's library (never inside
it) from the same structure: lakefile requiring the project by path and the fork pin, one chapter per module or
chosen cluster, nodes with `(lean := …)`, docstrings as statements, proof stubs, the summary pages; leanblueprint
statements carried over. Acceptance: the scaffold of a fixture builds with IDEiL's blueprint build and opens; the
user's files unchanged (hash before and after).

### 3.5 TeX — LeAnTeX, a pure-Lean renderer at KaTeX parity

**The repository** (decisions 27 and 28). The renderer is named **LeAnTeX** and lives in its own repository, never
inside IDEiL's tree:

1. TX1 creates it: `gh repo create eric-vergo/LeAnTeX --private` (approved by the owner; the only repository an
   agent creates this round), cloned to `/Users/eric/Github/LeAnTeX`, with an Apache-2.0 `LICENSE`, KaTeX's MIT notice
   for the ported algorithms, tables and fonts (`LICENSE-KaTeX`, and a *References* line in each derived module's
   docstring), a `lakefile.lean` (package `leantex`, library `LeAnTeX`) and `lean-toolchain` v4.35.0. It imports
   `Init` and `Std` only, so the UI core can use it. Agents commit on branches in worktrees of that repository and
   never push; the overseer merges into its main and pushes to the private remote, as for IDEiL.
2. IDEiL **requires** LeAnTeX as a dependency from TX4 on: during development by path (`require leantex from
   "../LeAnTeX"` resolves to the same sibling folder from the main checkout and from every
   `/Users/eric/Github/IDEIL-wt-*` worktree); on merged main by git at a pinned revision of the private remote (Lake
   clones with Eric's own git credentials on this machine). The bundle build needs nothing else.
3. **Made public after the end-of-round review** (decision 28 as the owner changed it). The parser and the layout
   core pass the differential tests: TX1 parsed 12,272 of 12,272 corpus formulas as KaTeX does; TX2 delivered the
   layout scope of TX3 as well; TX5 (LeAnTeX `370b7f8`) lays out all 11,242 formulas it claims as KaTeX does, none
   differing, and carries the notices check (every KaTeX-derived module names its source; `LICENSE-KaTeX` covers
   them). TX3 did not run as a separate package. The overseer puts the publication to the owner after the
   end-of-round review; only on his word does the repository become public, and no agent changes its visibility.
   Public forks may then depend on it, and TX7's branches are pushed and merged into `sbs`. Until then, fork work
   for build-time HTML stays on local branches, and nothing public names LeAnTeX.
4. Work on LeAnTeX runs in worktrees of that repository (`git -C /Users/eric/Github/LeAnTeX worktree add -b
   wt-<pkg> ../LeAnTeX-wt-<pkg>`); the agent's status file still lives in an IDEiL worktree
   (`docs/status/WP7-<pkg>.md`).

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| TX1 | LeAnTeX repository, differential harness, parser and macro expander | M | — | ideil-worker | no | T1 |
| TX2 | Layout core I: symbols, fonts, spacing, styles, scripts, fractions, big operators | M | TX1 | ideil-worker | no | T2 |
| TX3 | Layout core II: accents, delimiters, `\sqrt`, colour, text, phantoms, kerns, rules (delivered by TX2; its notices check by TX5) | M | TX2 | ideil-worker | no | T2 |
| TX4 | Editor and Markdown-preview back end, replacing the bitmap path; paths drawn by a real renderer | M | TX5, FE11, FE12, FE13 | ideil-worker | no | T3 |
| TX5 | Layout rest: arrays and environments, stretchy pieces, the rest of the list | M | TX3 | ideil-worker | helper | T4 |
| TX6 | Math in hovers and the infoview; a per-document layout cache | M | TX4, TX5 | ideil-worker | no | T4 |
| TX7 | Build-time HTML in the Verso forks (pushed only once LeAnTeX is public) | M | TX3 | ideil-forks | no | T5 |
| TX8 | Remove the web-view math renderer | S | TX6, QA-TX, DM3 | ideil-worker | yes | T6 |
| TX9 | Math preview in docstrings inside attributes | S | — | ideil-worker | no | SCALE-PNT-5 |

**TX1 — Harness and parser (stage 1).** The differential harness from the spike (`docs/research/round7/b/texspike/`)
grown to the corpora (KaTeX's screenshotter cases and parse / error tests, the support table's examples, the 752
formulas of the two blueprint sites with their preludes, the `$…$` of Mathlib's docstrings in the test project's
packages, IDEiL's own manual and tests), run with KaTeX 0.19.1 in Node; expected values recorded into fixture files
so the Lean suite needs no browser; then the lexer, macro expander and parser of the whole function list with
KaTeX's exact error messages; the parity list generated from KaTeX's sources and gated. Fetches KaTeX 0.19.1's
source and test corpus (allowed, decision 24) into a scratch folder outside every checkout; only the expected
values and the cases' text enter the LeAnTeX repository. Acceptance: the private repository exists with its
licence files; the parity report (accepted / rejected as KaTeX does / mismatched, per
corpus), mismatches 0 on acceptance and error messages; "no mismatch on a formula that matched before" as a gate.

**TX2 / TX3 — Layout core (stage 2).** Box-and-glue layout per KaTeX's rules (TeXbook Appendix G as KaTeX
implements it), fixed point at 2⁻¹⁶ em, KaTeX's metric tables generated, to a back-end-neutral display list
(positioned glyphs, rules, paths). TX2: symbols and all faces, spacing, styles and sizes, scripts, fractions and
`\binom` / `\genfrac`, big operators and limits. TX3: accents, `\left…\right` and sized delimiters, `\sqrt` as a
path, colour, `\text`, `\operatorname`, phantoms, kerns, rules. Acceptance: height, depth and width within 1e-3 em
of KaTeX on every formula the stage claims, per corpus, in the parity report; a worst-case formula (10 × 10 matrix
after TX5) lays out in ≤ 1 ms. The notices check (every KaTeX-derived module names its source in *References* and
`LICENSE-KaTeX` covers them) is carried by TX5 because TX2 delivered TX3's layout scope (section 3.5); the package
that finished it (TX5, merged) made nothing public; the publication question comes after the end-of-round review
(section 3.5, point 3).

**TX4 — Editor back end (stage 3).** `prepareFrame` lays out each formula on screen synchronously (cached by
source, display, size), so `MathImg`'s pending state, placeholder phase and late re-layout go; `DisplayMap` keeps its
contract. Formulas are drawn with FE11's fractional glyph and rule operations through the existing C text path
(KaTeX faces loaded by raylib in C); no new Objective-C. FE11's operations have no path: the display list's `path`
items (the surd of a square root, stacked and stretchy delimiters, stretchy accents and arrows, braces, the strokes
of `\cancel`) are **drawn by a real renderer, never approximated** — either an anti-aliased scanline rasteriser in
Lean filling the path at device-pixel scale into the existing in-memory image store (cached by path, size and
colour, drawn with FE11's sub-point `tile`), or a path operation in new plain C under the 100-line rule; the
package measures both where it is cheap to, chooses, and records why. Whichever it chooses passes the pixel
comparison against KaTeX in WebKit on formulas that exercise every path kind, at 1× and 2×. While a theme is
edited, a formula keeps its previous picture until the one for the new ink colour is ready (the theme designer's
question 3). `IDEIL_MATH_ENGINE=lean|katex|auto` (auto: Lean when it accepts and supports the formula,
else today's path). Owns: **`Ideil/UI/MathImg.lean`**, **`Ideil/UI/DisplayMap.lean`**, the math part of
`prepareFrame`; it runs after FE12 so the editor tile is not shared. Acceptance: first formula after launch ≤ 30 ms,
a new formula ≤ 0.05 ms layout and drawn in the same frame, the keystroke frame with 420 formulas within one refresh
at the display's rate (8.3 ms at 120 Hz); 2× pixel comparisons against KaTeX in WebKit within tolerance on the
screenshot corpus; math goldens re-baselined once with the reason.

**TX5 — Layout rest (stage 4a).** Arrays and environments, stretchy arrows and braces, `\xrightarrow`, `\cancel`,
`\boxed`, `\tag`, `CD`, the rest of the parity list. LeAnTeX repository only, so it can run before TX4. Acceptance:
the parity report reaches the corpora in full, or the remaining rows are listed.

**TX6 — Hovers and the infoview (stage 4b).** `MathScan` over hover and infoview Markdown; formulas as inline boxes in
the line layout of `PxHover` / `PxInfoBody` (line height = max of text and formula), display formulas as blocks;
hit testing of links in hovers kept. The infoview, the hover and the Markdown preview lay out their whole content
on every frame today (`Infoview.buildAll`, `layoutLines`; found by FE13: with a 6,000-element `#eval` result or a
900-item preview only about 10 to 80 of roughly 270 frames moved the view while scrolling): TX6 adds a
per-document layout cache, keyed by content version, width and font metrics and invalidated by an edit, a resize,
a theme or zoom change. Acceptance: a docstring with `$…$` renders in its hover and in the infoview (stub + GUI
script); clicks on hover links still land; a property test that a cached layout equals a fresh one; the feel
runner's M2 on the infoview, the hover and the Markdown preview at 110 frames per second or more while moving, at
the load reported, with VS Code's column beside it.

**TX7 — Build-time HTML in the forks (stage 5).** In the verso and verso-blueprint forks, math rendered at site build
time into KaTeX-compatible HTML, KaTeX's CSS and fonts only, no script; formulas LeAnTeX rejects keep the client path
with an error class; blueprint preludes become the expander's macro environment. The forks are public, so the
branches stay local until LeAnTeX is public (decision 28); then they are pushed to `origin` and merged into `sbs`,
requiring LeAnTeX by git at a pinned revision. Acceptance: the manual and both test sites build with no KaTeX
script; a pixel comparison of a sample against today's pages; no pushed fork branch names LeAnTeX before it is
public.

**TX9 — Math preview in docstrings inside attributes (SCALE-PNT-5).** The lexer makes a whole `@[…]` one
`attribute` span (`Ideil/Lang/Lex.lean`, the attribute scan and its continuation state), so the math preview never
sees a docstring inside it — LeanArchitect's `@[blueprint (statement := /-- … -/)]`, 1,598 of them in 54 files of
PrimeNumberTheoremAnd, most of its mathematics — and does not colour it as a comment either. The attribute scan emits a nested `docComment` token for each `/-- … -/` inside the brackets
(over several lines too), coloured as a comment, and the math scanner (`MathScan.commentRegions`) treats it as any
docstring; highlighting of the rest of the attribute is unchanged. It lands on today's KaTeX path and LeAnTeX's back end inherits it. Owns: **`Ideil/Lang/Lex.lean`** (the
attribute scan). Acceptance: `docs/research/round7/s1/math_attr_repro.txt` as a stub test (theorems `d` and `e`
preview their formulas); on a copy of `/tmp/pnt7`, a count over the project of docstrings inside attributes that the
math scanner sees equals the 1,598 found by the scale test (or the difference explained); TR10's lexer properties
(spans in bounds and ordered) green if TR10 is merged, else a property test in the package; goldens unchanged.

**TX8 — Remove the web-view renderer (stage 6).** After TX6 and QA-TX, the TeX track's pass in the end-of-round
batch (section 3.9), and after DM3, the last package before it on `scripts/bundle-app.sh`: `c/ideil_gui_math.m`,
`vendor/katex/page.html`, `katex.min.js` and `MathImg`'s pending protocol removed; ledger and credits updated.
Acceptance: build and quick gate green; the bundle 600 KB smaller; one Objective-C file fewer in `docs/PURITY.md`.

### 3.6 Library — offline books

**Licence gating** (OFFLINE-LEARNING, decision 8; not legal advice — the release-rights audit has the last word):

| Item | Licence as the files say | Treatment this round |
|---|---|---|
| Theorem Proving in Lean 4 | Apache-2.0 at repository level; the prose is not stated separately | treated as Apache-2.0; built by LB1 with IDEiL's Verso pipeline, but **not bundled this round** (decision 86: it has no 4.35.0 revision and three Type Classes examples do not elaborate on 4.35.0): a link in the Library until a matching revision exists; listed for the release-rights audit |
| Lean Language Reference (4.35.0) | Apache-2.0 at repository level; the prose is not stated separately | treated as Apache-2.0 with notices: **bundled**, built by IDEiL's Verso pipeline; licence text shipped; attribution in THIRD-PARTY, Credits, the licences chapter; listed for the release-rights audit |
| Mathematics in Lean | same | same: **download Library**, first item; licence shown and accepted on Get; trust recorded on Get; listed for the audit |
| Metaprogramming in Lean 4 | same | treated as Apache-2.0; **link only** this round (not among the decided items); listed for the audit |
| Functional Programming in Lean | the original is CC BY 4.0 (Microsoft, 2023); the later modifications carry a copyright line for the Lean FRO and no stated licence; the published site shows no licence | **not bundled and not offered for download** until its author answers (the owner asks); a link only |
| The Mechanics of Proof | site footer "All rights reserved"; no licence file | **link only** |
| Hitchhiker's Guide to Logical Verification | no licence | **link only** |
| Formalising Mathematics 2026 | an MIT file naming an unrelated holder: unclear | **link only** |
| Games (Natural Number Game and others); lean4game and GameServer | lean4game and GameServer GPL-3.0; game content mostly Apache / MIT | **links only this round** (decision 31); lean4game and GameServer **never in the bundle**; no native player this round |

Rules for every item: the source URL, the pinned commit or tag, the toolchain and the licence are recorded with
it; the UI says "Lean books (community)" and each book's own title and authors, never "official"; an item whose
licence is unclear is never bundled or offered for download. Every item above is a row of the release-rights audit
after the round, with its licence as found here.

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| LB1 | Build TPIL and the Reference (4.35.0) with IDEiL's Verso pipeline | M | — | ideil-forks | no | O3 |
| LB2 | Bundle the Language Reference, with notices and a place in Help; the Library catalogue | S–M | LB1, LB3, PV3, TR9, EN9 | ideil-worker | helper | O3 |
| LB3 | Library page: Get, Update, Remove, licence gating, trust on Get | M | TR8 | ideil-worker | no | O1 |
| LB4 | Mathematics in Lean: book tab, exercises in the editor, solutions | M | LB3 | ideil-worker | no | O2 |

**LB1 — Build the books.** Shallow sources of TPIL and the Reference at their 4.35.0-compatible revisions (allowed,
decision 24; if a fetch would exceed about 500 MB, stop before it and report to the overseer), built with the forks' Verso and IDEiL's pipeline (`scripts/books-build.sh`, freshness reuse as for the
manual), loading nothing from the network; "Open in Scratchpad" on each code block (a fork feature or a build-time
link to IDEiL's `lean:` scheme). Built sizes measured and reported. Acceptance: both sites build offline; the
sizes; a code block opens in IDEiL's scratchpad (GUI script).

**LB2 — Bundle the Language Reference.** Decision 86: only the Lean Language Reference is bundled; Theorem Proving
in Lean becomes a link row of the Library catalogue until a revision matching IDEiL's Lean version exists.
`bundle-app.sh` copies the built Reference site (built by `scripts/books-build.sh` with no network at build time)
and LB3's catalogue (`mac/library/catalogue.txt`; without it the product's Library says "No Library catalogue in
this build"); Help ▸ Documentation's tab (and the FE14 button's page) lists the manual and the Reference; served
multi-root by `Serve`; licence texts in the bundle and the notices in THIRD-PARTY, Credits and the licences chapter,
saying that the book is Apache-2.0 at repository level and the prose is not licensed separately (the audit's row).
Nothing else from the licence table enters the bundle. `BUILD-OUTPUTS.json` (PV3) is written after the last change
to any bundle file and before signing; EN9's block in the script is kept. Owns: the books block of
**`scripts/bundle-app.sh`** (after PV3 and EN9).
Acceptance: the bundle opens the Reference offline in a web tab (the web flow extended; run in the end batch); the
Library shows Theorem Proving in Lean as a link; the product's Library has its catalogue; bundle size delta stated.

**LB3 — Library page.** A Library tab: items with title, authors, licence, source and size; **Get** (shows the
licence and asks for acceptance, fetches the pinned revision, records trust for the folder through TR7), **Update**
(the tag matching IDEiL's toolchain), **Remove**; caches under `~/Library/Caches/ideil/library` with an
`IDEIL_LIBRARY=<dir>|off` override (test default off, home-guard coverage); links-only items open in the browser.
The catalogue follows the licence table: Mathematics in Lean has Get; Functional Programming in Lean is a link with
"waiting for its author's licence answer" and no Get; The Mechanics of Proof, the Hitchhiker's Guide, Formalising
Mathematics 2026 and Metaprogramming in Lean 4 are links; games are links only (decision 31), with no Get and no
GPL code fetched or run by IDEiL. The catalogue is data in the bundle, so a later answer from an author changes a
row, not code. Tests use a local `file://` git repository as the source, so no suite touches the network.
Acceptance: stub and GUI scripts for Get / Update / Remove on the local source; a refused licence fetches nothing;
restricted mode until trusted; a stub test that no link-only row offers Get.

**LB4 — Mathematics in Lean.** The book's static HTML in a web tab, the exercise files opened as a project (it shares
IDEiL's Mathlib pin `56a00585`), "Show solution" opening the matching `solutions/` file beside the exercise.
Acceptance: on the local test source, open a chapter, open its exercise, show its solution (GUI script); the
real item fetched once (allowed, decision 24) by this package's agent for one hand-run check, never by a suite;
its licence notice (Apache-2.0 at repository level) shown on Get.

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
hash (the build fails on a different bottle). The bundle's copy of the manual links its Source links to the exact
commit of the build when it is known (`blob/<commit>`; a dirty tree keeps `main`), a local docs build to `main`
(decision 60). Owns: **`scripts/bundle-app.sh`**, **`scripts/identity.sh`**,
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

### 3.8 Scale-test findings (PrimeNumberTheoremAnd)

`docs/research/round7/SCALE-PNT.md` ran IDEiL on PrimeNumberTheoremAnd (`/tmp/pnt7`: shallow clone at `938912b`,
toolchain 4.35.0, Mathlib `56a00585`, 233 modules and 172,000 lines, 103 modules in the default target; built,
kept on disk), with timings against `lake env lean` and scripted GUI runs on hidden background instances; evidence
under `docs/research/round7/s1/`. Everything interactive met its budget at this size (goals, hover and definition
0.2–0.25 s, Find in Files 0.6 s and correct on ten kinds of query, 17–20 ms frames while typing during elaboration,
a 10-minute soak without memory growth). Its failure catalogue, with the document's ids and ranks, and where each
item goes:

| Id | Rank | Finding | Home |
|---|---|---|---|
| SCALE-PNT-1 | high | Elaboration 3.3–3.4 × `lean` on large files (budget 1.1 ×): ZetaAppendix 62–69 s against 18–21 s, Wiener 29 s against 9 s; `Elab.async` off unless `IDEIL_ELAB_ASYNC=1`; with it on still 1.75 × with high system time | **EN5**; M11 |
| SCALE-PNT-2 | high | Any switch to another project file re-elaborates from scratch: tabs, the other group, Go to Definition into the project and Back (24 s + 60 s); one engine per app | **EN6**; M12; decisions 32–33 |
| SCALE-PNT-3 | medium | Worker RSS 34–38 % above `lean` on large files (budget 10 %) | **EN7**; M8 |
| SCALE-PNT-4 | medium | Find All References during a re-elaboration: "No references found"; also file-local only | **EN8** |
| SCALE-PNT-5 | medium | Math preview never renders docstrings inside an attribute: 1,598 `statement` / `proof` docstrings in 54 files; the same text is not coloured as a comment either | **TX9** |
| SCALE-PNT-6 | medium | A LaTeX (leanblueprint) `blueprint/` folder is taken for a Verso blueprint: Blueprint ▸ Build → `unknown executable vbp`, "exit 1 … 0 errors", "rebuild failed: stale all" | **BP7** |
| SCALE-PNT-7 | medium | Unicode abbreviations rewrite the Find in Files query: `\chapter` → `χapter`, 0 hits, no hint | **FE15**; decision 34 |
| SCALE-PNT-8 | low–medium | "imports not built: run build (F7)" when the import is outside the default target: F7 builds the default target, reports success, the error stays | **BP7** |
| SCALE-PNT-9 | low | Diagnostics vanish (0 / 0) while a respawned worker re-elaborates; the worker's death is not mentioned (respawn 1.4 s, unsaved edit kept) | **EN6** |
| SCALE-PNT-10 | low | No workspace symbol search; search results not streamed (first hit = all); cap 2,000 | **FE16** (symbols), **FE15** (streaming, cap) |
| SCALE-PNT-11 | low | Go to File: the query and Enter in the same frame close the picker without opening anything | **FE15** |
| SCALE-PNT-12 | — (project) | 104 of 233 modules do not build on the pinned Mathlib, outside the default target | none in IDEiL: the project's own breakage; BP7's message names such a module |
| harness notes | — | Scripted instances draw every frame while steps remain (idle CPU read 25 % until the scripts ended); `qa2_cpu.sh` reads a stale pid file when a run name is reused | **FE2** |

SCALE-PNT's top recommendations are followed: `Elab.async` on and the remaining 1.75 × found (EN5, M), a worker per
open tab, kept until the tab closes and with no memory budget (EN6, L), and the full campaign only after those two (it stays out of this round,
section 1; nothing in the catalogue waits for it). Code locations in the specs are from the test's main and drift;
re-check before editing.

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| SC1 | Scale re-run on PrimeNumberTheoremAnd: the same scripts against this catalogue | M | EN5–EN8, FE15, FE16, BP7, TX9 | ideil-qa | no | SCALE-PNT §5 |

**SC1 — Scale re-run.** The QA pass of the "Scale" milestone (section 3.9). On a fresh APFS copy of `/tmp/pnt7`,
with merged main: `scripts/elab-parity.sh` on EN5's reference files, the scale test's GUI scripts (open, navigate,
jump and Back, 20 files, typing, search, Blueprint ▸ Build, math), memory and idle-CPU sampling, with worker memory (per worker and total, from `ps` and the status bar's figures) reported with 5, 10 and 20 files open (decision 33); each catalogue row
re-measured and marked fixed, improved (with the number) or open. Output `docs/qa/round8/PASS-SC1.md`, bug rows for
what regressed. Acceptance: every row has a new number or a stated reason; M11 and M12 at their targets, or
FX-SC opened with the gap.

### 3.9 QA, review and fix packages

These run **once, as a batch after the last feature package** (decisions 42 and 43), not after each milestone, in
this order:

1. The **full acceptance** (`bash scripts/accept.sh`) on main, for the product build and for the test build, with
   `ACCEPT PASS` on each.
2. One **independent QA pass** per track (`ideil-qa`, a different agent from the one that built it) on a pinned main
   commit. SC1, the scale re-run, is the Scale track's pass and runs on a quiet machine; so do the timing rows of the
   other passes.
3. The independent **reviews** (`ideil-review`) of each track's diff.
4. The **fix packages** (`ideil-worker`) for what the passes and reviews found.
5. Then TX8 (it needs QA-TX's verdict), CL1, CL2 and CL3 (section 3.10).

QA writes `docs/qa/round8/PASS-<id>.md` and bug rows `QA10-<pass><nn>` in `docs/qa/BUGS.md`; a review writes
`docs/review/<id>.md`. Findings that are security matters in IDEiL's own code get SECURITY ids (section 5). The table
names, per track, the packages it covers and what its pass attacks.

| Track | Covers | QA | Review | Fix | What QA covers |
|---|---|---|---|---|---|
| Feel 1 | FE2, FE3, FE4–FE7, FE14 | QA-FE1 | RV-FE1 | FX-FE1 | M2, M3, M9, M10 on IDEiL against VS Code's numbers; wheel on every surface; hand-check list for Eric (wheel, trackpad, momentum) |
| Feel 2 | FE8–FE13, FE9b, FE13b, FE17, FX2, FX3, FX7 | QA-FE2 | RV-FE2 | FX-FE2 | M1 and M2 in full; layout on every resize path; sessions; the partly visible row, divider drags and panel height as VS Code; smooth scrolling off and on; very large files (keys, open, far jumps); M7; the whole M-table against VS Code |
| Trust 1 | TR1–TR5 | QA-TR1 | RV-TR1 | FX-TR1 | each fix attacked as its finding describes; regressions on web tabs, git, logs |
| Trust 2 | TR6–TR10, TR4b, TR15, FX5, FX8 | QA-TR2 | RV-TR2 | FX-TR2 | restricted and trusted flows in both UIs, recent projects prompting on next open, sites refused until trusted, the product bundle, the fuzz stage; recovery after a kill and a simulated restart, quit without a prompt; deletes and workspace search around symbolic links; invisible characters in shown names |
| Proofs | TR11–TR13 | — | RV-PF | FX-PF | statements say what SECURITY / the code claim; axioms; no vacuous hypotheses |
| Engine | EN2–EN4, EN9 | QA-EN | RV-EN | FX-EN | 4.36 fixture journeys; the plain `lean --server` route on the installed older toolchains and its messages; a project without `lean-toolchain` on elan's default; the shared-runtime worker and its fallback; 4.35 unchanged |
| Scale | EN5–EN8, EN5b, FE15, FE16, BP7, TX9 | SC1 | RV-SC | FX-SC | the PrimeNumberTheoremAnd catalogue re-measured (section 3.8): M11, M12, worker memory, references, search, blueprint detection, attribute math |
| Blueprint 1 | BP1, BP2 | QA-BP1 | — | FX-BP1 | both sites, both themes, in IDEiL's web view |
| Blueprint 2 | BP3–BP6 | QA-BP2 | RV-BP | FX-BP2 | auto-blueprint on built projects, trust refusal, freshness, scaffold |
| Stats | BP8–BP11, BP13, BP16 | QA-BP3 | RV-BP | FX-BP3 | the Project Stats page on both test sites and a generated site, both themes, narrow widths, the headline's verdicts, the opt-out, freshness |
| Theme | TH1–TH9, TH12–TH16, TH10 | QA-TH | RV-TH | FX-TH | the designer in the terminal and the GUI (preview, pointing, pages, card, tray, Check, Fix, import and export, pair, the terminal query), its timing budgets on a quiet machine, the presets unchanged |
| Disk image | DM1–DM3, LG1 | DM4 | — | FX-DM | the built image read back independently; the owner's hand check |
| TeX | TX4, TX6 | QA-TX | RV-TX | FX-TX | math in editor, preview, hovers, infoview; parity report; pixel samples (TX1–TX3 and TX5 are reviewed through RV-TX's reading of the parity reports) |
| Library | LB1–LB4 | QA-LB | — | FX-LB | books offline, Library flows, licence gating |
| Provenance | PV1–PV5 | QA-PV | RV-PV | FX-PV | Verify This Build on a fresh bundle; ratchet; excerpt freshness |

Sizes: QA passes and reviews M, fix packages sized from the findings. Sonnet: no for QA and review. A track whose
packages are not all merged by the batch is covered by a later pass or left out of the round, and CL2 says which.

### 3.10 Close

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| CL1 | Narrow umbrella imports with `lake shake`; rename round-numbered tests | M | every other code package and the fix packages | ideil-worker | helper | E12, K1 |
| CL2 | Final regression, report, hand-off | M | CL1 | ideil-qa | no | — |
| CL3 | Update `.claude/agents/*.md` and `docs/AGENT-RULES.md` with what the round changed | S | CL2 | ideil-docs | no | — |

**CL1** runs **alone** (no other package active): it touches many imports and every test library. `lake shake` narrows
the umbrella imports; round-numbered test files and libraries (`LeanTests/R6*`, `R5*` and the like) get topical names,
with the lakefile, `feature-coverage` references and FEATURES rows updated; behaviour unchanged (goldens 0 px, TUI
scenarios byte-identical). Acceptance: quick gate green and the golden suite at 0 px; the build's module count and
a clean-build comparison reported.

**CL2**: the full acceptance on merged main (both builds), the fork suites, the journeys on Rokicki and
Noperthedron, the 4.36 fixture, the parity table against VS Code with every M-row, `docs/NIGHT-REPORT-7.md`,
`docs/HANDOFF.md`. No install unless Eric asks (section 5). **As run**: the final acceptance (run 2) and the
quiet-machine measurements ran before it as an agent of their own; CL2 fixed what that run found, wrote the
records, the time-spent report, the owner's list, the round's report and the hand-off (section 3.13).

**CL3** is the round's last step: the agent definitions and `docs/AGENT-RULES.md` gain the new gates (parity, proofs,
fuzz, trust rows, product bundle, elan-default check, excerpt ratchet), the trust opt-in for test projects, the
product / test build, the no-new-Objective-C rule if it stays, the LeAnTeX repository's rules (and whether it is
public by then), the scale fixture and `scripts/elab-parity.sh`; retired items removed.

**After the round, not inside it: the release-rights audit** (`RELEASE-RIGHTS.md`) is the gate before any public
release. It now also covers the two new MIT derivative works (the Code-OSS layout and scrolling logic, the KaTeX
port), the bundled books and every row of the Library licence table (section 3.6), the LeAnTeX repository, and GMP /
LGPL.

### 3.11 Small packages

Packages added after the plan was written and before the run, each from an owner decision of section 1; the
packages added during the run are in section 3.12.

| Id | Package | Size | After | Agent | Sonnet | From |
|---|---|---|---|---|---|---|
| FU1 | The wheel choices and the web-tab display rules | S | FE5, TR3 | ideil-worker | no | decisions 47, 48 |
| DOC1 | Bring PLAN-7, AGENT-RULES and PLAN-6's test-project recipe in line with later decisions | S | — | ideil-docs | yes | decisions 36–49 |
| DOC2 | Correct IDEiL's third-party notices: the KaTeX fonts state the SIL Open Font License 1.1, not MIT | S | — | ideil-docs | yes | licence check |
| DOC3 | Plan upkeep: the VS Code scratch folder location and what changed since DOC1 | S | DOC1 | ideil-docs | yes | owner's rules |

**FU1 — Wheel choices and web-tab display.** FE5's wheel path (`Ideil/UI/Wheel.lean` and the wheel arms) and TR3's
location display (`WebLocation` in `Ideil/UI/WebPolicy.lean`) did not apply every choice the owner took afterwards;
FE15 covers none of them. Wheel (decision 48): over an unfocused editor group the wheel scrolls that group and does not
move focus; on an image tab the wheel zooms; Shift-wheel scrolls sideways; Option-wheel is five times faster, in the
terminal too; the trackpad factor is 1.25; the constants are fixed in code and not user settings. Web tabs (decision
47): for IDEiL's own sites the toolbar shows just the page path, percent-decoded for display and shown raw when
decoding would produce control or direction-changing characters; status messages show the site path too; there is no
Copy Link action; the limits of TR3 stay unchanged (a link acts within 2 s of a press, one action per press, at most 3
browser opens per tab in 10 s). Owns: the wheel arms FE5 changed, `Ideil/UI/WebPolicy.lean`, the status messages of
`RunWebTab.lean`. Acceptance: stub checks for each wheel choice (unfocused group scrolls and focus stays; image zoom;
Option × 5 in the terminal; the 1.25 factor) and for the display (decoding, the raw fallback, the status text); the
limits' existing tests unchanged; quick gate.

**DOC1 — Documents.** This file, `docs/AGENT-RULES.md` and the test-project recipe of `docs/PLAN-6.md` brought in line
with decisions 36 to 49. Documentation only. Acceptance: `brand-check`, `style-check`, the purity ledger and the quick
gate.

**DOC2 — Notices.** The KaTeX font files state the SIL Open Font License 1.1, not MIT; `docs/THIRD-PARTY.md` and
`vendor/licenses/` are corrected to say so. Documentation only.

**DOC3 — Plan upkeep.** The scratch folder of section 5 moved out of the owner's home directory, AGENT-RULES lost its
exception for named folders, and section 3.5 records the state of TX2 and TX3. Documentation only. Acceptance:
`brand-check`, `style-check` and the purity ledger.

### 3.12 Additions during the round

The owner added features during the run, and his decisions 52 to 93 created packages the plan did not have.
They are part of the round. Each block gives the package's state: **merged** (with what it delivered, from its
status file `docs/status/WP7-<id>.md`), **running**, **queued** or **dropped**; a package that is not merged
has its spec, what it owns, what must be merged first and its acceptance. The common acceptance of section 2
applies to every one (build with `--wfail` and the test executables, the package's own tests with each fix
failing on the parent, `bash scripts/qa.sh --quick`). The owner's requests, in his words:

- "wait, i changed my mind; lets do recovery copies" and "is there a way to cover machine restarts as well
  (like VSCode)?" (decisions 52 to 54, 80): TR4b, TR15.
- "for versoblueprint, please add a project stats page with all the canonical things one would like to see
  when looking at a repo for the first time": the stats packages; design record
  `docs/research/round7/STATS-PAGE.md`.
- "let's also punch up the theme design feature. rather than have allt he colors listed in a single blob, lets
  have dedicated tabs where colors are grouped and decided in a coherent and principled way": the theme
  packages; design record `docs/research/round7/THEME-DESIGNER.md`.
- "I'd also like to tweak the logo in two ways: add a gradient to the turnstile, and change the angle of both
  gradients. (rotate around center)… the background colors are perfect and the plan is to keep the turnstile
  gold, but go from dark to light": LG1.
- "can we make this look like it does on other class-a software by having a background and two large
  icons?" (the disk image's window): DM1 to DM4; design record `docs/research/round7/DMG-WINDOW.md`.

Every package below runs on `ideil-worker` with Opus unless the table says otherwise.

| Id | Package | Size | After | Agent | Sonnet | State |
|---|---|---|---|---|---|---|
| TR4b | Recovery copies without a settings folder, in the per-user temp folder | S | TR4 | ideil-worker | no | merged |
| TR15 | Recovery like VS Code: durable copies, automatic restore, quit without a save prompt | L | TR4b, TR8, FE7, FE10, FX2 | ideil-worker | no | merged |
| EN5b | Lake search path reused across a project's files | M | EN5, FE7 | ideil-worker | no | merged |
| EN9 | The engine worker on the toolchain's shared runtime, verified, with fallback | M | EN7, TR9, PV3 | ideil-worker | no | merged |
| FE9b | Embeds in `PxFrame.screen` | S | FE9 | ideil-worker | no | merged |
| FE13b | Scrolling and layout details as VS Code (decisions 78, 85) | M | FE9, FE10, FE12, FE13, LB3 | ideil-worker | no | merged |
| FE17 | Smooth scrolling, one setting, off by default (decision 83) | S | FE13b | ideil-worker | no | merged |
| LG1 | The tuned logo: a turnstile gradient, both angles | S | FE14 | ideil-worker | no | merged |
| FX1 | The fuzz stage's web-location oracle (decision 64) | S | FU1, TR10 | ideil-worker | no | merged |
| FX2 | Keystrokes and open time in very large files | M | FE2 | ideil-worker | no | merged |
| FX3 | Goals after a cursor move (M7), the second read at open, smoke flows without assertions | M | FE2, FX2 | ideil-worker | no | merged |
| FX4 | The node view's flow: site copies kept fresh | S | BP13 | ideil-worker | no | merged |
| FX5 | Deletes and tree walks never follow a link out | M | LB3 | ideil-worker | no | merged |
| FX6 | Gate limits, duplicate scenario numbers, the pool-bridge check | S | TR14, EN6, TH5 | ideil-worker | yes | merged |
| FX7 | Far jumps in very large files: background lexing, outline off the main thread | L | FX2, FE12, TX9 | ideil-worker | no | merged |
| FX8 | Links in workspace search, invisible characters in shown names, delete dialogs, bootstrap, the raylib pin's message | M | FX5, TR14, FU1, FX1, PV3 | ideil-worker | no | merged |
| FX9 | Gate speed: timing checks in their own stage, the stub suite in shards | M | FX6, FX2, TH14, TH6 | ideil-worker | no | merged |
| BP8 | Axioms per declaration; the node view's Axioms row | M | BP2 | ideil-forks | no | merged |
| BP9 | Project statistics captured with the render model (no git) | L | BP8 | ideil-forks | no | merged |
| BP10 | The headline from the project's Comparator challenge | S | BP9 | ideil-forks | no | merged |
| BP11 | One shared set of status tokens; the graph on tokens | S | BP10 | ideil-forks | no | merged |
| BP13 | The Project Stats page on every site, in the left bar; the pins | M | BP11 | ideil-forks | no | merged |
| BP16 | Documentation of the Project Stats page | S | BP13 | ideil-docs | no | merged |
| TH0 | Theme designer: three layouts drawn and judged (read-only design run; TH0b and TH0c its architecture and experiments) | — | — | design run | no | done |
| TH1 | Colour core: OKLab, OKLCH, gamut mapping, WCAG contrast, the lightness solver | M | — | ideil-worker | no | merged |
| TH2 | Slot metadata: page, heading, paints, surfaces, where each slot is drawn | M | — | ideil-worker | no | merged |
| TH3 | Rules, recipe, derive and Fit; IDEiL Dark and IDEiL Light | L | TH1, TH2 | ideil-worker | no | merged |
| TH4 | The recipe in `theme.conf` (`#@` lines) | S | TH3, TR10 | ideil-worker | no | merged |
| TH13 | Scene library | M | FE9, TH2 | ideil-worker | no | merged |
| TH14 | Paint provenance | L | TH1, TH2, TH13 | ideil-worker | no | merged |
| TH5 | The "Preview first" designer in cells | L | TH3, TH4, TH13, TH14, FU1, FE9b | ideil-worker | no | merged |
| TH5b | The recipe saved, loaded and prepared in a job; Fix on both sides | M | TH5, TH4, TH3 | ideil-worker | no | merged |
| TH6 | The designer's pixel chrome | L | TH5, FE12, FE14 | ideil-worker | no | merged |
| TH15 | The GUI preview compositor | L | TH6, TH14, TH5, FE6, FE9b, FE11, FE12, FE13 | ideil-worker | no | merged |
| TH7 | The Check page | M | TH3, TH5, TH5b, TH6, TH14, FE12 | ideil-worker | no | merged |
| TH16 | Ask the terminal for its colours (decision 82) | M | TH14, TH5 | ideil-worker | no | merged |
| TH8 | VS Code theme import and export | L | TH3, TH4, TH5, TH5b, TR10 | ideil-worker | no | merged |
| TH9 | Light and dark pair; follow the macOS appearance | M | TH5, TH15, FE6 | ideil-worker | no | merged |
| TH12 | Draw the 41 slots nothing paints | L | TH15 and the Feel pixel chain | ideil-worker | no | merged |
| TH10 | Theme designer documentation and screenshots | M | TH7, TH8, TH9, TH12, TH15 | ideil-docs | no | written by DOC5 and DOC6 |
| TH17 | Colour-blindness matrices | S | — | — | — | dropped (decision 81) |
| DM1 | The disk image's layout file and an independent reader | M | — | ideil-worker | no | merged |
| DM2 | The Blueprint disk-image art | S | — (reads LG1's icon settings) | ideil-worker | no | merged |
| DM3 | A designed HFS+ disk image in `bundle-app.sh` | M | DM1, DM2, EN9, LB2; before TX8 | ideil-worker | no | merged |
| DM4 | Independent re-check of the image; the owner's hand check | S | DM3 | ideil-worker | no | covered by the QA pass QA-BN (the owner's hand check open) |
| DOC4 | Design records of the additions; this plan brought up to date | M | DOC3 | ideil-docs | yes | merged |

#### Recovery

**TR4b — merged.** With no settings folder, recovery copies go to the per-user temp folder (never the shared
`/tmp`): folder 0700, files 0600, planted links refused; the test harnesses give such launches their own
`TMPDIR`. Crash only (decision 54).

**TR15 — Recovery like VS Code (merged).** *Spec* (decisions 53 and 80): (1) durable copies: written to a
temporary name, flushed to the disk itself (`fcntl(F_FULLFSYNC)` on macOS), renamed into place, the folder entry
flushed; the flush in a **new plain C file** (not `c/ideil_sys.c`; the 100-line rule) behind one Lean function;
copies written by the job runner, never on the main thread, soon after an edit and coalesced (the delay chosen by
measurement and recorded); TR4's safety rules for copies kept; (2) automatic restore on the start after a crash, a
power cut or a forced restart: every unsaved buffer reopens with its content, in its tab position, marked
modified, with a notice on the tab saying it was restored and from when; never-saved buffers too; a copy is
removed when its buffer is saved, reverted or closed; a copy whose file changed on disk restores as the unsaved
content and says so; a copy read back is untrusted input (header, path, size and encoding validated; a fuzz
target); (3) quitting (the menu, the key, macOS restarting) writes the copies durably and exits **without a save
prompt**, as VS Code's `files.hotExit: onExit`; closing a single tab with unsaved changes still asks; one setting
brings back the question on quit. The restore hook is `State.applySession` (FE10's note). *Owns:* the new C file and
its ledger row, the recovery paths of `Ideil/UI/App/Files.lean` (after TR9), the restore in
`Ideil/UI/Session.lean`, the quit path, tests. *Acceptance:* a keystroke's main-thread cost unchanged (FX2's
large-file check); a killed process and a simulated restart restore every unsaved buffer with its notice;
quit writes copies and asks nothing by default, and asks with the setting; a single tab still asks; the fuzz
target; stub, pty and hidden GUI checks written for workspace trust on.

#### Engine

**EN5b — merged.** A later file of a project starts its engine 20–43 ms after the open (before: 5 to 60 s under
load) from the remembered project-wide search path; the per-file Lake check runs behind at utility class with a
30 s timeout; a differing late answer restarts that file's engine once with a message; projects with
precompiled libraries keep the full lookup; trust respected (`LeanTests/LakeReuse.lean`). It found that engines
never loaded Lake's plugin libraries (QA10-EN5b-02), which EN7 traced and EN9 fixed.

**EN9 — merged** (decision 77). The supervised engine runs IDEiL's engine on the installed 4.35.0 toolchain's
shared runtime by default and loads Lake's plugins as Lean's server does: a small plain-C launcher
(`ideil-engine-rt`) loads the toolchain's five runtime libraries by absolute path, then the engine library; their
sizes and SHA-256 are compiled in and checked before a start (re-checked only when a library's path, size or time
changes); a missing or different library, or a failed load, falls back to the built-in engine with a one-time
message. A blueprint chapter (PartialSums, load 9–20): 8.61 s against `lean` with its 14 plugins 7.44 s (1.16×);
the built-in worker 25.99 s (3.35×); same diagnostics. Engine suite 403/0 on the new worker. Not met under load,
before or after: the 1.1× wall-time gate of `scripts/elab-parity.sh` (memory 1.00×), for the end batch. Open:
QA10-EN9-01 (an interpreted elaborator calling a function only compiled code defines aborts the process; contained
by the supervised default).

#### Feel

**FE9b — merged.** `PxFrame.screen` takes `(embeds : Array Embed := #[])`: host tiles cut around the embed, its
op runs spliced around the `.tiles` marker in their own clips, its tiles re-based; with no embeds every frame is
unchanged (33 digests identical); `LeanTests/PxEmbed.lean`.

**FE13b — Scrolling and layout details as VS Code (merged).** *Spec* (decisions 78 and 85): first observe the
pinned VS Code copy through FE3's harness and record each case in `docs/decisions/WP7-FE13b-vscode-scrolling.md`,
then build what was observed (VS Code wins where it differs from this list): the partly visible row under the
last whole row shown at rest in the editor and every surface FE13 converted; a press on a partly visible row puts
the caret or selection there and scrolls it into view; the completion list, the build output and the Library list
scroll by points (the terminal panel and the menus as VS Code does them); the Welcome page's margin scrolls with
its rows and the infoview keeps its point position across goal updates; a divider drag is measured from the press
point for every divider; the bottom panel's automatic height is a third of the window, a height set by hand kept.
*Owns:* the pixel-scroll code of FE12 and FE13, the three lists, the split views' sash handling, the panel's
automatic height, the goldens (one re-baseline, in one commit, with the reason), the hit digests. The theme
designer's list is TH15's. *Acceptance:* each observed case as a stub test; click tests at every part-row offset;
one golden commit.

**FE17 — Smooth scrolling (merged).** *Spec* (decision 83): one setting, as VS Code's `editor.smoothScrolling`:
off unless switched on; when on, wheel notches ease (VS Code's 125 ms ease-out, retargeting on a new notch) as a
pure function on the scroll path FE12, FE13 and FE13b leave; which inputs VS Code eases is observed first and
matched; the setting is the only scroll setting (decision 48 holds for the rest). *Owns:* the easing module, the
setting's row, its tests. *Acceptance:* off by default (stub test); with it on, the distance of every M2 row
unchanged at the end of the ease, the ease's curve and retargeting checked by stub tests; FE2's M2 rows still pass.

#### Logo

**LG1 — merged.** The owner's tuned logo is the shipped icon: `scripts/mac-icon.py` variant `ideil` gains the
turnstile's own gradient (extent 512, stroke 77, angle 198°, stops `#FFD98A` to `#D9952B`; the background as
before, at 18°), matching the tuner's drawing to one level inside the tile; `mac/IDEiL.icns`, `mac/logo.png` and
every place the mark is drawn regenerated; golden `v3_0_empty` re-baselined; new qa stage `icon-sync`
(`mac-icon.py --check`); the settings importable for other generators (`IDEIL_BACKGROUND`, `IDEIL_TURNSTILE`);
evidence and a contact sheet in `docs/qa/round8/logo/`. Weakest turnstile-on-background contrast 2.6 : 1, as the
owner chose (shipped before: 4.6 : 1). The manual's Welcome screenshots still show the old mark (a docs-shots
run, with TH10's screenshots).

#### Fixes found during the run

**FX1 — merged.** The `fuzz` stage was red on main: TR10's web-location oracle expected raw or fully decoded
paths, while decision 64 keeps the escapes of `/ ? # %`. The check now carries its own reference decoder of
decision 64 and a separate safety check; six planted bugs caught; the failing input kept as a regression case;
the implementation unchanged.

**FX2 — merged.** QA10-FE203 closed: a key at the end of the 500,001-line file costs 4.9–5.1 ms median, p95
6.3–6.9 ms (parent 34–36 / 131–133; budget 8; VS Code 5 key to swap), opening it 95–115 ms (parent 264; VS Code
113), load 14–15. Five causes fixed (scroll-bar sums over every line, the outline every 250 ms, per-line caches
compared and copied whole, the GUI serialising the buffer per edit, the open path splitting the text three
times); QA10-FX201 fixed (new fuzz target `edit-caches`). Its rules are in section 5.

**FX3 — Goals after a cursor move, the second read at open, smoke flows (merged).** *Spec:* M7: the goals update
about 197 ms after a cursor move against 91 ms in VS Code on the same file, a constant that looks like a fixed
delay: find with traces where the time goes, remove what is not needed and reach VS Code's figure or better
without a request for every intermediate position (a newer position replaces a waiting one; read and state VS
Code's Lean extension's debounce); QA10-FX204: the engine guard reads and decodes an opened file a second time
(20–30 ms of the 500,000-line open): hand the engine the text the editor holds, without making the buffer shared
between threads on every key; give the three GUI smoke flows without assertions (`scratchpad`, `sorry_tracker`,
`menus` in `scripts/gui-smoke.sh`) a check each. *Owns:* the infoview's goal-request path, the parity runner's M7
row, tests; not the theme designer's files, the pixel-scrolling code or the engine worker. *Acceptance:* M7 before
and after under the timing lock with the load; the M7 row a failing-mode gate at a justified tolerance; a stub
test pinning the request timing (a move, a burst, a held key); no new slow frame in the parity run.

**FX4 — merged.** No product regression: the failing step of `t1b.sh nodeview` came from test data (a pin move
left `lake-manifest.json` newer than the built shared sites). `tests/gui/site-copy.sh` (copy, fresh stamp, trust
file) for every flow that copies a built site; `LeanTests/WebJumpTrust.lean` (14 checks). Open: a web tab keeps the
page declarations it read until it navigates (to BP5/BP6 or a late fix).

**FX5 — merged.** QA10-LB301 (P1) fixed: a permanent delete never follows a symbolic link (lstat on every entry,
one new C wrapper); the Trash fallback asks as VS Code does, with Cancel selected; four more unsafe walks fixed,
among them QA10-FX501 (P1: the workspace scan hung on a link cycle and listed, searched and rewrote files outside
the workspace through links); 14 checks (9 fail on the parent). Since then the workspace scan follows no link;
FX8 builds decision 84.

**FX6 — merged** (Sonnet). Gate limits raised with measurements (`gui-test`, `gui-test-home` 120 → 300 s;
`engine-unit` 120 → 360 s; `th-provenance` 300 → 600 s); ten consecutive runs of those stages without a retry;
`113_bidi_markers` renumbered and the pty stage fails on a duplicate scenario number (two older pairs tolerated);
the pool-bridge check polls while it waits; the gate's prebuild builds the product executables. `ok(retried)`
now means a check failed once, not a stage short of time.

**FX7 — merged.** Far jumps in the 500,001-line file take one ordinary frame (load 7–8): the slowest frame of
C-End 1,163 → 2.6 ms, Go to Line 887 → 2.7 ms, the scroll-bar thumb to the end 1,185 → 3.9 ms (VS Code 12 and
9 ms); a frame lexes at most 1,000 lines, lines beyond are coloured from a guess and a background task lexes the
rest (1.2 s at load 6–12), edits during it rebased; the outline merge of files over 10,000 lines runs in a task;
QA10-FX203 and QA10-FX205 closed. Not fully held: keys typed while the background task runs cost 0.4–0.7 ms more
in the median (end batch, quiet machine).

**FX8 — Small safety and VS Code parity fixes (merged).** *Spec*, one commit per item: (1) decision 84: the
workspace scan follows a link whose fully resolved target stays inside the workspace (a linked folder searched,
a linked file listed once), with loop detection and one visit per real location; nothing outside is listed,
searched or rewritten; Replace in Files re-checks the real path immediately before it writes; the permanent delete
keeps FX5's rule; (2) decision 87: the shown site path falls back to raw also on invisible formatting characters
(the fuzz oracle and its cases updated), and file names and other untrusted texts drawn by the pixel chrome (tabs,
Explorer, Problems, title bar, breadcrumbs) show TR14's markers through one shared function; (3) decision 90:
VS Code's wording for the permanent-delete dialogs, Retry on a failed permanent delete, Cancel selected; (4)
decision 93: `scripts/bootstrap.sh` installs the pinned toolchain, leaves the default alone and prints how to set
it; (5) decision 92: the raylib pin's mismatch message names what was expected, what was found and how to update
the pin. *Owns:* the workspace walk, `Ideil/UI/WebPolicy.lean`, the pixel chrome's name drawing, the delete
dialogs, `scripts/bootstrap.sh`, the pin check's message. *Acceptance:* tests for each item (links in and out, a
cycle, a chain, a link to an ancestor, a swap before the write, FX5's 14 checks; a file named with U+202E in the
GUI; the dialogs' wording and default; the bootstrap under a scratch `ELAN_HOME`; the pin message on a fake
prefix).

**FX9 — Gate speed (merged).** *Spec:* measure the stub suite per test module alone and beside another gate,
which checks wait on tasks or measure time, what `gui-test-home` needs; then restructure without dropping or
weakening a check: timing and large-file checks in one serial stage under the timing lock that reports "not
comparable" above a stated load; HOME-dependent checks once in their own stage; the pure checks in shards chosen
by a selector, so a new test module lands in a shard without a hand-edited list; `scripts/par.py` starts no more
stages than the machine can run. *Owns:* `scripts/qa.sh` stage structure, `scripts/par.py`, the stub suite's
entry points (`LeanTests/Gui.lean`'s `main` has reached Lean's recursion limit). *Acceptance:* the same number of
checks before and after (every moved check listed); the quick gate's wall time alone and beside one other gate,
before and after, ten runs side by side with no stage retried; a planted failing check in each shard and in the
timing stage fails the gate with its name; `qa-retry-selftest` green.

#### The Project Stats page

All six packages are merged; `docs/research/round7/STATS-PAGE.md` has their specs and what each delivered. In
short: axioms per declaration for every node, in four classes, filling the node view's Axioms row (BP8);
project statistics captured with the render model, no git, with a written JSON schema (BP9); the headline card
from the project's Comparator challenge, none without one (BP10); fifteen shared status tokens in light and dark,
the graph on them (BP11); the page appended to every site's table of contents, so it is in the left bar, with an
opt-out, and the test projects' pins moved to verso-blueprint `2aabae89` (BP13); the guide's and the architecture
chapter's sections (BP16). The fork work is on `sbs` and pushed to the owner's fork only. The discovery's BP12,
BP14 and BP15 are dropped (no git on the page, no IDEiL menu entry). Follow-ups went to BP4 (merged): the site
fingerprint leaves out the files the page reads; `vbp build` does not pass `--no-stats-page`; generated sites get
the page.

#### The theme designer

The design record is `docs/research/round7/THEME-DESIGNER.md`: a preface with the owner's request, the three
models and the three layouts, his choices and where the code departs, then the architecture record with its
section numbers unchanged; package briefs cite it by section. The packages' specifications are its section 11 and
the changes of its section 12, as changed by decisions 81 and 82; the code wins where it departs.

*Merged.* **TH1**: `Ideil/Core/Color.lean`, OKLab and OKLCH (CSS Color 4's published values to 1e-4), gamut
mapping inside sRGB, WCAG contrast, `solveL` deciding on the rounded 8-bit colour; no colour-blindness matrices.
**TH2**: `ThemeSlot` metadata (seven real pages, headings, paints, surfaces, where each slot is drawn per front
end, exactly the 41 known undrawn slots). **TH3**: `Ideil/UI/ThemeRules.lean` and `ThemeRecipe.lean` (seeds, the
neutral ladder, a 188-row rule table, `derive`, `fit`, `fixPair`, the `#@` printer and parser), IDEiL Dark and
IDEiL Light (the default stays Dark 2026); Fit then derive reproduces all eight presets exactly. **TH4**: the
recipe saved as `#@` lines after the unchanged slot lines (`Ideil/Project/ThemeFile.lean`); a hand-edited slot
line wins as an override; hostile `#@` lines rejected one by one. **TH13**: the ten scenes (`Ideil/UI/Scene/*`),
re-measured on FE9's layout. **TH14**: paint provenance (`Ideil/UI/Paint/*`, `Ideil/UI/ThemePalette.lean`), qa
stage `th-provenance`, real render with value probe and decode 3.59 ms median at load 12. **TH5**: the "Preview
first" designer in cells in every front end (pills with ✗ counts, list and card, the preview of the scenes by the
app's own code with the selection's reach underlined, probe line, tray, hint row; two background jobs; no toasts);
a seed nudge 1.21 ms median at load 14 against the 4 ms budget. **TH5b**: the recipe saved and loaded through a
third background job, edits during the wait queued and applied, Fix on both sides of a surface, `a` bound; every
designer key and click 1.3–4.7 ms median, worst p95 4.9 ms at load 10.8 (slightly over 4 ms on the slowest key:
end-batch re-measure). **TH6**: the designer's pixel layer in the GUI (pills with ●N and ✗N, rows, the card with
OKLCH strips, the tray's chips and ladder, the hint row, hover frames, the `themeslot` probe key and `theme.*`
targets; the list scrolls by points); seed nudge with re-score of 587 pairs 1.96 / 2.15 ms at load 12. Until TH15
lands the GUI designer shows the terminal rendition and **must not be released**.

**TH15 — The GUI preview compositor (merged).** *Spec* (record section 11, TH15): `Draw.frame` (the whole window
as a pure function) and `Draw.designerEmbed`; `screenOf := Draw.frame` and `kick` in `liveResize`; the GUI preview
becomes the scene composed by `render` and `PxFrame.screen` at the preview's point size, resolved with the scene's
own palette and embedded through FE9b's `embeds`, its ops moved by FE11's `ChromeOp.translate`; pointing by points,
outlines as 1-point strokes, the "terminal rendition" caption dropped; the pure cap test (under 3,000 ops, 48 KiB
of text, 48 tiles). There is no colour-blindness view (decision 81): the mechanism is proved instead (a second
palette changes the preview, never a host pixel). *Owns:* new `Ideil/UI/Draw/{Frame,Embed}.lean`,
`IdeilGui/Loop.lean` (`screenOf`, `kick` in `liveResize`), the GUI rendition in `ThemePreview`, `PxThemeSample`'s
outlines, the designer's list scrolling under FE13b's rules, a designer golden, digest row 25,
`tests/gui/theme_mouse.txt`. *Acceptance:* an embedded scene equals the scene composed alone and translated; guard:
`Draw.frame` without the designer equals the old `screenOf` on every digest scene; decode, inclusion and reach on
the composed GUI scenes; the caps; a hidden `gui-drive.sh` run on Dark+ GUI (`move @theme.preview:status`, `expect
chrome ~ chrome.titleBar`, click, `expect themeslot = chrome.titleBar`); the designer golden in its own commit; the
compiled timing.

**TH7 — The Check page (merged).** *Spec* (record TH7 with decision 81): measured and declared pairs below target,
worst first, each with its place, before and after, and Fix (TH5b's `fixPairIn`: lightness of the foreground
only, never a pin; a `.default` owner becomes an override and the card says so first); `a`, `F`, `q` (depth: the
terminal rendition at 256 or 16 colours in every front end, the 16-colour border swap labelled); derived pairs as
information rows; pairs in the terminal's own colours as one summary row, or "measured against your terminal's
colours" once TH16 has landed; no colour-blindness view, no simulation code, the key says the view is not
available. *Owns:* new `ThemeEditor/Check.lean`, new `Ideil/UI/ThemeCheck.lean`, `LeanTests/ThCheck.lean`, a theme
check scenario, the Check page's pixel rows in `PxThemeEd`, the hint rows. *Acceptance:* the Check list equals the
sorted failing measured pairs plus the declared ones; `a` on a page leaves no failure on Dark 2026 without moving
pins, except pairs no single lightness can fix, listed with the reason; Fix on a reverse-video pair changes the
measured pair; a pty scenario at 16 colours sees the fallback labelled; in the GUI `q` shows the terminal rendition
with its caption; IDEiL Dark and IDEiL Light have no measured failure (blocking); the VS Code presets are reported,
never changed; a hidden GUI run walks the page by mouse.

**TH16 — Ask the terminal for its colours (merged;** decision 82). *Spec:* at start-up the terminal shell asks
for the default foreground and background (OSC 10, 11) and the 16 palette entries (OSC 4) with a short time
limit; replies are parsed by the input parser, bounded in length, the standard `rgb:` forms only, anything else
dropped; a reply changes nothing but the stored colours; replies never reach the editor, a dialog, the find widget
or the terminal panel as typed text, also when split or late; nothing is left for the shell to read after exit;
nothing is sent when the output is not a terminal; multiplexers decided with evidence. `Pair.ratio` takes the
colours for the `termDefault` and `termAnsi` sides. *Owns:* new `Ideil/Term/ColorQuery.lean`, the terminal shell's
start-up, the input parser's OSC reply arm, `LeanTests/ThTermColors.lean`, the pair scoring's terminal sides.
*Acceptance:* a pty test with a fake terminal that answers gives measured ratios for dark16; one that does not
answer leaves "not measurable" and start-up is not delayed beyond the limit (measured); the typed-text cases; a fuzz
target for the reply parser; the theme chapter says what is asked and when.

**TH8 — VS Code theme import and export (merged).** *Spec:* "Preferences: Import VS Code Color Theme…" reads a
VS Code theme file (JSON with comments) as untrusted data: `include` followed only inside the theme's own folder,
at most four levels, a size cap, no absolute path, no `..`, no link out; `#RRGGBBAA` blended over the slot's
surface; `tokenColors` matched by scope prefix; keys the theme leaves unset stay `.default`; then Fit, with the
counts reported; the import is a pure function, so the designer previews the imported theme before Accept;
"Export Color Theme for VS Code…" writes `colors` and `tokenColors`; both respect `IDEIL_THEME=off`. Parsing in the
Project layer (`Ideil/Project/ThemeImport.lean`; the UI core may not import `Lean.*`); the key map emitted by
`scripts/gen-theme-vscode.py` into `Ideil/UI/ThemeVsCode.lean`; fixtures synthetic or from VS Code's vendored MIT
data. *Owns:* those files, the menu and palette entries, `LeanTests/ThImport.lean`. *Acceptance:* Dark 2026
exported and imported gives the same theme slot for slot; `theme-sync` passes with the regenerated file; a fuzz
target for hostile input.

**TH9 — Light and dark pair; follow macOS (merged).** *Spec* (first study, record section 12): the Mode switch
(Dark, Light) changes the edited and the live mode; the Pair view and the `P` key show two previews of the same
scene, one per mode, each resolved with its own palette (in the GUI through TH15, in the terminal two cell
copies); generating the other mode re-solves lightness against that mode's background with the same targets and
copies pinned colours (`ThemeRecipe.pair`); following the macOS appearance applies the matching mode. No new
Objective-C: a read of the system appearance, if needed, is new plain C. *Owns:* the designer's Mode, Follow macOS
and Pair controls, `RunTheme.lean`'s pick entries, the appearance follow in `IdeilGui/Loop.lean`. *Acceptance:* a
generated light mode meets every target the dark one meets; a GUI script flips the mode and checks the light flag
and the web tabs' appearance through the app's own path, never by changing macOS settings.

**TH12 — Draw the 41 slots nothing paints (merged).** *Spec* (record section 12): after TH15 and the Feel
pixel chain; each slot it draws changes its reach in `ThemeSlot.info`, loses "Not drawn yet." and leaves the list
in `docs/THEMES.md` in the same commit (TH2's checks force it), and gains a scene region; a `peek` scene with a
peek view; the terminal panel's slots in the `terminal` scene. New painters take colours only from `Theme` fields
and branch on slot identity, never on colour equality, on whether a colour is `.rgb`, or on a light or dark test.
*Owns:* the painters it changes, `ThemeSlot.lean`'s reach rows, the scenes, `docs/THEMES.md`'s list. *Acceptance:*
the reach partition test (8.2.1) with every drawn slot moved; the goldens re-baselined by the one-at-a-time rule.

**TH10 — Theme designer documentation (written by DOC5 and DOC6).** *Spec:* the current truth in the user guide's themes chapter and
the architecture chapter: seeds, rule tiers and their targets, overrides, pins and links, Fit, the Check page, the
pair, import and export, the `#@` format; the outside sources (WCAG 2.2, CSS Color 4, OKLab, VS Code's theme
colour reference); the screenshots regenerated from the built app with `scripts/docs-shots.sh`, LG1's Welcome
shots with them; FEATURES rows. *Acceptance:* the docs gate; the brand gate; an independent check of the pages
against a built app. (The discovery's TH11, the agent refresh, is part of CL3.)

**TH17 — dropped** (decision 81).

#### The disk image

`docs/research/round7/DMG-WINDOW.md` has the request, the technique, the three designs and the chosen one
(Blueprint), every decision and the four packages' specs, owned files and acceptance. In short: **DM1** writes the
volume's `.DS_Store` and the background alias with our own Python standard-library writer and reads them back with
an independent reader (`scripts/dmg-layout.py`); **DM2** draws the Blueprint art from `scripts/mac-icon.py`'s
settings as LG1 left them, with the version and architecture as arguments, and commits a default render with a
drift test (`scripts/dmg-art.py`, `mac/dmg-background{,@2x}.png`); **DM3** builds an HFS+ image with the layout in
`scripts/bundle-app.sh`'s `--dmg` block after EN9 and LB2 and before TX8, and extends the read-only self-check;
**DM4** is an independent re-check of the built image and the owner's numbered hand check. Finder is never
scripted.

#### This documentation

**DOC4 — merged.** Writes `docs/research/round7/THEME-DESIGNER.md` (with the chosen mock-up beside it),
`STATS-PAGE.md` and `DMG-WINDOW.md`, and brings this file up to date (decisions 50 to 93, the blocks those
decisions changed, this section, the graph and the hot files, the round rules, the state). Documentation only.
Acceptance: `brand-check`, `style-check` and the purity ledger.

### 3.13 The end of the round: the light gate, reviews, QA passes, fix packages and documentation

This section is the record of the round's second half, written at its end from the status files
(`docs/status/WP7-<ID>.md`), the review and QA records (`docs/review/round7/`, `docs/qa/round8/passes/`) and
the overseer's run log; where they differ, the repository wins. Every package below landed on main through the
integrator; each status file has its gate line, its measurements with the load at the time and what it did not
verify.

**How the round ran after decision 94.** From 2026-11-13 16:00 a package ran the light gate: the build with
warnings as errors (the test executables included), its own tests and the fast static checks (`style`, `brand`,
`purity`, `layer`, the local headers, `walk-check`, `gui-flow-check`, and the suite and theme checks when it
touched what they cover); no `qa.sh --quick`, no proof on the parent commit. A sentinel agent ran the quick gate
on main after every few landings (eight runs; the last on `02d86e10`, decision 98), and what it found became fix
packages (FX12, FX15). From 2026-11-13 evening (decision 99) the reviews and QA passes of finished tracks ran
beside the packages, documentation was written once at the end (each package's status file ends with a "Docs
to write" list), and two acceptance runs replaced four. On 2026-11-14 the account's weekly limit stopped the
running agents at about 08:55, the machine rebooted at 10:02 (`/tmp` was wiped: the test projects, the built
Reference, the ledgers; they were restored from the overseer's copies and recreated without large downloads,
decisions 102 and 103), and the network dropped from about 10:30 to 11:40; nothing landed half-done. From about
11:50 at most four agents ran at once (decision 49's row).

**Feature packages the owner added late.** **FE18 — merged**: the OUTLINE section, the Key Reference and the
Scratchpad scroll by points, as the panes do (`LeanTests/OutlineHelpScratch.lean`). **TH18 — merged**: the theme
designer inside its budgets, its header at narrow widths (items dropped and shortened in a fixed order), the
filter and the Contrast control. **BP4b — merged**: the parts of BP4's generated site still missing (the graph
laid out when the site is generated, a declaration's neighbourhood view, highlighted sources with hovers,
search entries, the headline compared as on a Verso site). **BP4c — merged**: the
blueprint generator shipped in the app (`libideil_vbp.dylib`, built offline by `scripts/generator-build.sh`, run by
`ideil-engine-rt` after the runtime check).

**Fix packages found during the run.** **FX10 — merged**: coverage lines for BP7's rows. **FX11 — merged**: test
and gate hygiene; two checks thought flaky were product defects (a bracketed paste the terminal UI ended on a pause
of 50 ms; a child git started while the Library's Cancel listed its children), fixed in the product. **FX12 — merged**: the sentinel's TH16 and menu-id findings. **FX13 — merged**: GUI
flows that cannot fail (`scripts/gui-flow-check.py`, stage `gui-flows`), named targets with offsets, new probes,
the quit key from a dialog, the frame loop woken by an engine answer. **FX14 — merged**: open defects no package
owned (among them a linear Markdown tokenizer). **FX15 — merged** (Sonnet): the sentinel's last four findings.
**FX16a — merged**: main green for the acceptance and the small Trust and web items of QA-TR1 (a pressed `mailto:`
link, Manage Trust's list, the web queue's flood test, `docs-shots.sh --list`). **FX16b — merged**: small visible
defects (a track press jumps there, the OUTLINE no longer follows the cursor, the narrow find widget, the cursor
line's outline off the text, other spaces as `␣`, C1 controls as U+FFFD).

**The reviews** (`docs/review/round7/`, index `README.md`), each two reviewers and a verifier told to refute:

| Review | Head | Verdicts | Confirmed | Fixed by |
|---|---|---|---|---|
| RV-FE1 | `c838533c` | sound with changes | AB1 (P2) | FX-FE1a |
| RV-FE2 | `62907642` | sound with changes (both) | A1, B1, B2 (P2) | FX-FE2 |
| RV-TR1 | `1e100b1b` | sound with changes (both) | A1 (P1), A2–A4 (P2) | FX-TR1 |
| RV-TR2 | `4f24d848` | not sound; sound with changes | A1, A2 (P1), A3, A5–A7, B3, B4 (P2) | FX-TR2a, FX-TR2b |
| RV-PF | `52c59dee` | sound with changes (both) | A1–A3, B2, B3 (P2) | FX-PF |
| RV-EN | `9511aa0f` | sound with changes (both) | A1, A2 (P1), A3–A7, B1 (P2) | FX-ENa, FX-ENb |
| RV-SC | `2afb5fbd` | sound with changes (both) | A1, B1 (P1), A2, B2, B3 (P2) | FX-SC |
| RV-BP | `6588a273` | sound with changes (both) | A1–A3 (P2); the second report and the verdicts are held by the owner | FX-BP, FX-TR2b |
| RV-TH | `31a5740b` | sound with changes | AB1–AB3 (P2) | FX-THa, FX-THb |
| RV-TX | `0e2d422a` | sound with changes | AB1, AB2 (P1), AB3, AB4 (P2) | FX-TX2 |
| RV-PV | `91db8396` | sound with changes | AB1 (P1) | FX-PV |

**The QA passes** (`docs/qa/round8/passes/`, index `README.md`), each re-checked by a second agent:

| Pass | Head | Verdict | Defects | Fixed by |
|---|---|---|---|---|
| QA-FE1 | `9e5ab6b3` | pass with defects | 3 × P2, 4 × P3 (one a recorded design) | FX-FE1a, FX-FE1b, FX-FE1c |
| QA-FE2 | `f5a895b5` | pass with defects | 5 × P2, 4 × P3 | FX-FE2b, FX-FE2c, FX-ACC |
| QA-TR1 | `9dc814c1` | pass with defects | 6 × P3 | FX16a, FX16b |
| QA-TR2 | `3e0ddb44` | fail | 1 × P1, 1 × P2, 6 × P3 (the pass file is held by the owner) | FX-TR2b, FX-TR2c |
| QA-EN | `1e100b1b` | pass with defects | 1 × P1, 2 × P2, 4 × P3 | FX-ENb |
| QA-BP | `4bdc1d2c` | pass with defects | 5 × P2, 4 × P3 (the pass file is held by the owner) | FX-BP2 |
| QA-TH | `91db8396` | pass with defects | 3 × P2, 6 × P3 | FX-THa, FX-THb |
| QA-TX | `4f24d848` | pass with defects | 4 × P2, 3 × P3 | FX-TX |
| QA-BN | `91db8396` | pass with defects | 2 × P2, 4 × P3 | FX-BN, FX-ACC |

SC1, the scale re-run, and DM4, the image's own re-check, did not run as packages: the Scale track was reviewed
(RV-SC) and fixed (FX-SC), and QA-BN re-read the built disk image with macOS's tools and a reader of its own; the
quiet-machine measurements and the owner's hand checks are left to the close (CL2).

**The fix packages of the reviews and passes.** **FX-TR1 — merged**: a page's links act by where the page comes
from (Open in Scratchpad only on the bundled books, and its code runs only from Run), only http, https and mailto
open outside, the server's head limits and `nosniff`, git paths literal and git's environment cleared, the stderr
logs created new in the private folder, engine messages cut and never lost, the suites' set-up failing closed.
**FX-TR2a — merged**: unsaved work is never lost without a word (copies read back, a quit asking when a copy failed,
a delete of an unsaved file asking as VS Code does, the fuzz oracles reached). **FX-TR2b — merged**: the app's
launch never asks elan in the opened folder (SECURITY S-16), no walk enters `.git` or follows a link into it (S-17),
one walker for every tree walk (`scripts/walk-check.py`), the programs and the trust store as test hooks.
**FX-TR2c — merged**: QA-TR2's defects (trust asked at every engine start and restart, the banner readable in every
preset, names with every marker, the close button with a dialog up). **FX-ENa — merged**: which program runs for
which project (route `own` by full path, `missing` outside the project, Lake only under the project's toolchain,
elan's short forms), control files read bounded before trust, no `DYLD_` variable for the launcher. **FX-ENb —
merged**: the external engine after a worker stops (started again, `✗ stopped` never shown as checked, crash
switch-off per file, a server that stops reading), each tab's own route, Lean's sources without a trust question.
**FX-SC — merged**: a kept tab always shows its own text's results, Stop Trusting stops every kept worker, the JSON
nesting cap, workspace symbols marked when edited since their build. **FX-FE2 — merged**: what is drawn and what a
press reads stay the same (panel lists in normal form, eases owned by one surface and document, job numbers for the
catch-up, sub-point bounds). **FX-FE2b — merged**: scroll bars dragged and pressed in points, a press on a scrolled
list keeps it, presses before wheel events in a batch. **FX-FE2c — merged**: goals while the file is checked, the
find bar in very large documents in the background, Replace All of every match, keystrokes in a large file of
declarations. **FX-FE1a — merged**: a child gets only its three descriptors, a build ends with the editor, the VS
Code harness's fences, the spawn-class checks refusing a raised nice level, the parity rows M1, M3, M10. **FX-FE1b —
merged**: smart case by the matcher's own capitals, the editor's scroll kept by commands that leave the caret, the
wheel during a drag selection, Go to Symbol in Workspace in the frame after its answer. **FX-FE1c — merged**: very
long lines (drawn to 10,000 characters with VS Code's marker, not coloured from 20,000, quoted rows read only what
they show). **FX-THa — merged**: the theme designer's behaviour (the proofs about the Fix the app runs, pins and
links as undo steps, the filter, the reach with followers, readable control text, the slow keys in background
jobs). **FX-THb — merged**: the designer's files and the terminal's input (string sequences never typed, settings
files read bounded and written durably, Export asking before it replaces and never writing through a link, Save
Theme with the recipe, the digest line). **FX-TX — merged**: QA-TX's seven defects and a parity check independent
of the KaTeX web view. **FX-TX2 — merged**: what a formula may cost (bounds on sizes, source, macros, extent,
items, rows and hover operations; the mask store's caps and eviction). **FX-BP — merged**: RV-BP's findings on
IDEiL's side (one project root for every lookup, the statements' sources in the freshness record, the challenge
built before the generator, a content policy for served pages). **FX-BP2 — merged**: QA-BP's defects (a generation
lock the system releases, the Comparator challenge left out, the policy for the head's scripts only, names without
tag-like sequences, a saved statements source checked; fork pins at `0d3ba8fd`). **FX-BN — merged**: QA-BN's defects
(Verify This Build's three checks of the terminal editor and its safe output, dialogs that wrap and scroll, the disk
image built without mounting under `/Volumes`, the Library's catalogue error and unsaved tabs named in Update).
**FX-PV — merged**: RV-PV's finding (a trailing slash on `--verify-build`), the Library's Trash wording, partial
folders and records, one filter read for every git call, the excerpt check against Lean's recorded ranges.
**FX-ACC — merged**: what acceptance run 1 found (the frame digests re-recorded after the cursor line's outline
changed, a `default` edge resolved, stale checks). **FX-PF — merged**: the proofs gate replays the built proofs
through the pinned toolchain's kernel checker and refuses planted faults, the theorems are restated about what the
product calls, and the round's small leftovers.

**The acceptance runs** (`docs/qa/round8/accept/`): run 1 on `f5a895b5`, `ACCEPT FAIL (5 of 16 checks failed: qa
engine docs-bundle th-provenance elan-default)`, each failure re-run alone and classified (stale tests and
recorded digests, one product defect, the documentation coverage owed), fixed by FX-ACC; run 1b on `94a73b00`, the
bundle checks run 1 could not reach, `ACCEPT FAIL (2 of 12 checks failed: bundle-test mac-locked)` (a stale books
flow, a fixture whose script the content policy no longer runs), fixed by FX-ACC and FX-BN. **Run 2, the final run**
on `b15e8c45` on a quiet machine: `ACCEPT FAIL (2 of 24 checks not passed: 2 failed (gui-smoke mac-locked))`, both
one stale fixture (the `ownsrc` flow pinned a line of `Ideil/Core/Buffer.lean` that a later change moved), fixed by
CL2; its figures of record (parity at both display scales, elaboration parity 0.86–0.99 × on the three large files,
the designer's budgets, the two-folder rebuild identical) and the scale re-measure (`docs/qa/round8/PASS-SC1.md`, in
part) followed it.

**The closing re-check** (QA-CLOSE, on `a20bda25`): every confirmed finding of the reviews and QA passes re-run on the
final head and found closed; four new defects (the stub suite red on main, a trust table missing job kinds, a
display formula vanishing once its first row scrolled out of the preview, a test module in no gate), fixed by
**FX-END — merged**, which also measured the keystroke frame at both display scales (about 10.7 ms whole frame on a
small file with the chrome on, against 8).

**The close.** **CL2 — this package**: the stale fixture fixed and the flow gate refusing a pinned line of IDEiL's own
source, the "Python quit unexpectedly" dialogs of test runs removed (a test's own crashing child is answered by a
handler of its own, `crashpad_off.QuietCrashes`), the engine item's stale check mark in the first frame after a tab
switch fixed, FX-END's manual passages, the acceptance and SC1 records, the time-spent report
(`docs/TIME-SPENT-ROUND-7.md`, final figures), the owner's list of defaults (`docs/qa/round8/OWNER-LIST.md`),
`docs/NIGHT-REPORT-7.md` and `docs/HANDOFF.md`.

**This documentation.** **DOC5 — merged**: the first documentation pass (the "Docs to write" lists up to FX-TR2c,
the theme designer's documentation, the screenshots but the blueprint ones). **DOC5b, DOC5c, DOC5d — merged**
(Sonnet): the manual kept building on main after landings that removed what it named (API pages regenerated, one
name replaced per chapter, the recursion limit for pages of large types). **DOC6 — this pass**: every remaining
"Docs to write" list, SECURITY's rows for what the reviews and passes confirmed, the stale screenshots, this
record, the review and QA records in the repository, and the agent definitions and `docs/AGENT-RULES.md` (the
plan's CL3).

### 3.14 Carried to round 8

Moved by the owner (decision 100), first in round 8, their briefs kept: **PV2** (the manual's plain spans to
checked roles), **CL1** (import narrowing and test renames), **TX7** (build-time HTML in the forks), **LB4** (the
one fetch of Mathematics in Lean and its pin), **BP6** (Create from Code).

Round 8's rules (decision 104): three Opus agents at once, each with one Sonnet subagent; several tasks per batch
with one gate at the end of a batch; the time-spent analysis's recommendations (a sentinel every three or four
landings, no re-gate after a clean merge, generated registries instead of appended lists, one documentation rule,
load-proof gates first, a token budget tracked). The fork work: agents prepare every `sbs` change of subverso,
verso and verso-blueprint as reviewable branches and open the pull requests inside the owner's forks only, at the
start of round 8, before the blueprint UI's polish.

Candidates collected during the run (nothing here is decided):

- Math: read a project's own TeX prelude for the editor, hovers and the infoview (136 of the 146 formulas the
  preview rejects in the two test blueprints use the project's macros; bounds and trust apply); the math scanner
  pairs `$` across a closing `$` after a space or across a line break and reads code in comments (seven cases);
  a large negative kern is capped from above only (LeAnTeX).
- Theme: 17 colour slots wait for features IDEiL lacks (peek view, sticky scroll, code lens, rulers, symbol
  occurrences, dropdowns, the notification centre's header, hint diagnostics, ignored files in the tree); the
  designer's slowest frames in the real app (`z` after `m`, a new scene, a job's answer frame) above the 4 ms rule.
- Quitting at log-out: a proper answer to macOS's quit request needs a few lines of Objective-C (the round's rule
  allowed none).
- Proofs: `putSorted` sorted, `link?` acyclic, `translate` composition up to "draws the same", the split view's
  resize and sash rules; every response of the site server carries the content policy.
- Verify This Build: per-file hashes of the manual so that the changed page is named; what a match should claim
  with a Developer ID signature (the release audit).
- Search and navigation: a locale-aware tie-break and a 200 ms wait before searching, as VS Code; Find in Files as
  you type (VS Code's default; IDEiL searches on Enter); Go to File on a file open in the other group (VS Code opens
  it in the active group); build output shown at once rather than on the next background frame.
- Feel, observed without a VS Code record: Page Down from the top moves the view one row; a maximised panel keeps
  its height when the window grows; the infoview's width changes by a few points across zoom levels; config saves
  cost about 10 ms each on the main thread since the durable writer (move them to a job); the OUTLINE section's
  wheel position is global, not per document.
- Blueprint: the memory a regeneration of a large generated site costs (the server reads a requested file whole and
  copies it; the graph page fetches its data again); a `vbp` crash seen in a crash report during the Blueprint
  QA's runs, to be traced to its input.
- Open defects left by FX13: a press on the infoview's "All messages" heading in the GUI (did not reproduce in 17
  runs since), the find widget past a narrow group, a press on the status bar's middle not closing an input prompt.
- Tests on a quiet machine: TH18's timing rows, the 50,000-line first frame, FX16b's embed row, FX7's keys during
  the background lexing, and the end batch's list in section 6.
- The forks' own tests: two `SorryImport` tests of verso-blueprint need GNU coreutils and bash 4 or later first on
  `PATH`.
- Performance, from the final measurements: the whole-frame keystroke with the chrome on (about 10.7 ms on a small
  file against 8; a quarter of the Lean side is the named-targets file written on every changed frame, in the
  product too); typing on a 2,000,000-character line (about 29 ms a key); the first key of an undo step in a
  500,001-line file (11–13 ms); the parity rows reported as misses (M3 medians and woken input, M5, M6 at the file's
  start, M9, M10, M11 on small files).
- SC1's rest on a quiet machine (`docs/qa/round8/PASS-SC1.md` names what was not re-measured).
- The Markdown preview re-lays its rows every frame while its width differs by one column from the text area's.
- A pressed `mailto:` link reloads the tab's page first (a one-condition Objective-C change: the owner's call).
- Fork follow-ups: the contents backdrop's click bound from the page's script file (the content policy blocks the
  inline handler); a `vbp code-site` option for the reason a headline was not compared.
- The crash reports that children IDEiL starts itself leave in the user's DiagnosticReports during the suites (a
  test-build switch in the C spawn would let a test's own handler answer them).
- The research probes under `docs/research/round7/c/probe/` have 15 style violations: move them out or fix them.
- The owner's list of the round's defaults (`docs/qa/round8/OWNER-LIST.md`) and the hand checks of
  `docs/NIGHT-REPORT-7.md` (g).


---

## 4. Order and concurrency

### 4.1 Dependency graph

```
Feel        FE1 ─┬─ FE4 ─────────────┐
                 ├─ FE5 ──────────┐  │
                 ├─ FE6           │  │
                 └─ FE2 ─ FX2 ─┬─ FX7 (also FE12, TX9)
                               └─ FX3
            FE3 (VS Code numbers → FE2 targets)
            FE8 ───────────────── FE9 ─ FE9b ─ FE10
                                   └─ FE11 (also TR4) ─ FE12 (also FE5, FE10) ─ FE13
            FE9, FE10, FE12, FE13, LB3 ─ FE13b ─ FE17
            FE7, FE14 (free-standing) ;  FE5 ─ FE15 ;  EN8 ─ FE16 ;  FE14 ─ LG1
Trust       TR1, TR2, TR3, TR4 (free-standing) ;  EN1 ─ TR5 (after TR8: both sweep test set-up)
            TR2 ─ TR6 ─ TR7 ─ TR8 ─ TR9 ─ TR14 ;  TR4 ─ TR4b
            TR4b, TR8, FE7, FE10, FX2 ─ TR15
            TR11 ─ TR12 (also TR1, TR2, TR3, TR6) ─ TR13 (also TR11, FE5, FE8, FX2) ;  TR10 free-standing
            LB3 ─ FX5 ─ FX8 (also TR14, FU1, FX1, PV3) ;  BP13 ─ FX4
Engine      EN5 ─┬─ EN7 ─ EN9 (also TR9, PV3)
                 └─ EN5b (also FE7) ─ EN6 (also FE7, TR7; never beside TR6)
            EN8 free-standing
            EN1 ─ EN2 ─ EN3 ─ EN4
Blueprint   BP1 ─ BP2 ─┬─ BP8 ─ BP9 ─ BP10 ─ BP11 ─ BP13 ─ BP16      (one fork package at a time)
                       └─ BP4 (also BP3, after the stats chain) ─ BP5 (also BP7) ;  BP4 ─ BP6
            TR8 + FE7 ─ BP3 ;  TR2, EN9 ─ BP7
TeX         TX1 ─ TX2 ─ TX3 ─ TX5 ─┬─ TX4 (also FE11, FE12, FE13) ─ TX6 ─ QA-TX ─ TX8 (also DM3)
                                   └─ TX7 (local branches until the owner makes LeAnTeX public)
            TX9 free-standing
Library     LB1 ─ LB2 (also LB3, PV3, TR9, EN9) ;  TR8 ─ LB3 ─ LB4
Provenance  PV1 ─ PV2 ;  TR9 ─ PV3 ─ PV4 ;  PV5 free-standing
Theme       TH1 ∥ TH2 ─ TH3 ─ TH4 (also TR10)
            FE9, TH2 ─ TH13 ─ TH14 (also TH1)
            TH3, TH4, TH13, TH14, FU1, FE9b ─ TH5 ─ TH5b
            TH5, FE12, FE14 ─ TH6 ─ TH15 (also TH14, FE6, FE9b, FE11, FE13) ─┬─ TH9 (also FE6)
                                                                            └─ TH12
            TH6, TH5b, TH14, FE12 ─ TH7 ;  TH5b, TR10 ─ TH8 ;  TH14, TH5 ─ TH16
            TH7, TH8, TH9, TH12, TH15 ─ TH10 ;  TH17 dropped
Disk image  DM1 ∥ DM2 (after LG1) ─ DM3 (also EN9, LB2; before TX8) ─ DM4
Small       FE5, TR3 ─ FU1 ─ FX1 ;  DOC1 ─ DOC3 ─ DOC4 ;  DOC2 free-standing ;  FX6, FX2, TH14, TH6 ─ FX9
Scale       EN5–EN8, EN5b, FE15, FE16, BP7, TX9 ─ SC1 ─ RV-SC ─ FX-SC
Batch       last feature package ─ full acceptance ─ QA per track (SC1 on a quiet machine) ─ reviews ─ fix packages
Close       batch and fixes ─ TX8 ─ CL1 ─ CL2 ─ CL3
```

### 4.2 Hot files and who owns them

Two packages that own the same hot file never run at the same time. Beyond the ledgers of section 2:

| Hot file or area | Packages (in this order) |
|---|---|
| `IdeilGui/Loop.lean`, `c/ideil_gui.c`, `c/ideil_gui_input.c`, `c/ideil_gui_mbtn.c` | FE1 → FE6 (FE2 reads traces only); `Loop.lean` then TH15 (`screenOf`, `kick` in `liveResize`) → TH9 (appearance follow) |
| `Ideil/UI/State/Layout.lean`, `Ideil/UI/Layout/*`, `Ideil/UI/PxFrame.lean` (the PxFrame chain) | FE4 → FE9 → FE9b → FE10 → FE12 → FE13, then FE13b and TX4; every later package keeps FE9b's `LeanTests/PxEmbed.lean` green |
| `Ideil/UI/Reduce.lean` wheel arm, the `Run*` wheel arms | FE5 → FU1 → FE13 → FE13b → FE17; the theme designer's mouse and wheel arms: TH5 and FE13 one at a time, then TH15 (the designer's list under FE13b's rules) |
| `Ideil/Term/Screen.lean`, `IdeilGui/Backend.lean`, `Raylib.lean`, `Stub.lean` | TR4 (one line) → FE11 → TX4 |
| `Ideil/Rt/IO.lean` | TR4 (`LineReader`) and FE7 (spawn): never concurrently |
| `c/ideil_sys.c`, `Engine/Supervised.lean` | FE7 (spawn) → EN6 (document lifecycle) → BP3 |
| `Ideil/Engine/Embedded.lean`, `Embedded/*`, `Engine/Worker.lean` | EN5 → EN7 → EN9 |
| `Ideil/UI/RunNav.lean` | FE5 (wheel arm), EN8 (references arm), FE13: one at a time |
| `Ideil/UI/RunSearch.lean`, `Search.lean`, `RunPick.lean`, `QuickPick.lean` | FE5 (wheel arms) → FE15 → FE13 (pixel lists) |
| `Ideil/Project/Ilean.lean` (new) | EN8 → FE16; BP3 reads it |
| `Ideil/Lang/Lex.lean` | TX9 alone (TR10 tests it, does not edit it) |
| `Ideil/Project/Setup.lean` | FE7 (spawn site) → EN5b → EN7 → EN9, then BP7 (the import warning) |
| `Ideil/Project/Build.lean` | FE7 (spawn site) and BP7 (status line): one at a time |
| `IdeilGui/Script.lean` | FE2 (`idle` step) → TR9 |
| `Ideil/Project/Serve.lean`, `c/ideil_net.c` | TR1 → LB2 (multi-root listing) |
| the workspace walk (Go to File, Find and Replace in Files, the sorry scan), `Rt.IO.removeAll` | FX5 → FX8 |
| `Ideil/Project/Git.lean`, `Workspace.lean`, `Ignore.lean` | TR2 → TR6 and BP7 (`Workspace.lean` blueprint detection), one at a time |
| `c/ideil_gui_webview*.m`, `RunWebTab.lean`, `RunWebJump.lean`, `WebPolicy.lean` | TR3 → FU1 → BP2's IDEiL side → BP4; `WebPolicy.lean` also FX1 (the fuzz oracle only) → FX8 |
| `Ideil/UI/App/Files.lean` | TR4 → TR4b → TR9 → FX2 (the `recoveryWrites` task chain) → TR15 |
| `Ideil/UI/Session.lean`, `Ideil/UI/SessionText.lean` | FE10 → TR15 (the restore hook) |
| `Ideil/UI/App/Jobs.lean`, `Ideil/UI/EngineBridge.lean` | EN6 (`EngineBridge.lean`) and TR6, never concurrently (EN6 first if both are ready) → TR7 → BP3 (EN2 uses neither: its routing is in `Engines.lean`); `App/Jobs.lean` then LB3 (a marked block) → TH5 (two runner arms; never beside EN6, TR6, TR7 or BP3) → TH5b (the recipe job) → TR15 (recovery writes) |
| `Ideil/Engine/Client.lean`, `Ideil/Engine/External*`, `Ideil/Project/Engines.lean` | EN2 → EN3 → EN4 |
| `Ideil/Engine/Protocol.lean`, `EngineMain.lean` | FE7 (QoS message) → BP3 |
| `Ideil/UI/MathImg.lean`, `DisplayMap.lean` | TX4 → TX6 → TX8 |
| `PxSide.lean`, `PxWelcome.lean` | FE14 → FE9 |
| `scripts/bundle-app.sh`, `scripts/identity.sh`, `lakefile.lean` flags and targets | TR9 → PV3 → EN9 → LB2 → DM3, then TX8 (after the end batch's QA); each writes `BUILD-OUTPUTS.json` after its last bundle change and before signing (PV3) |
| `scripts/accept.sh` structure | TR9 alone; others add rows in marked blocks (FE2, TR5, TR8) but not while TR9 runs; no package runs the script (section 2) |
| golden references, `tests/b5/hit-digests.txt` | one re-baselining package at a time (FE9, FE14, LG1, FE13b, TX4, TH15, TH12), each in one commit with the reason; when two branches both change them, whoever merges second regenerates them (`IDEIL_B5_HIT_UPDATE=1` for the digests) and states the reason |
| the copies of `/tmp/pnt7` | one per package (`/tmp/pnt7-<pkg>`); timing runs take the machine-wide timing lock (section 5); EN5, EN6, EN7 and SC1 report the load average, and SC1 and the batch re-measure on a quiet machine |
| `manual/Manual/Meta.lean`, docs gate scripts | PV1 → PV2; TR11 and EN4 add chapters through the chapter list only |
| `proofs/` (the proofs package) | TR11 → TR12 → TR13 |
| `scripts/qa.sh` stage structure, `scripts/par.py`, the stub suite's entry points (`LeanTests/Gui.lean`) | FX6 → FX9; other packages add stages and test modules in marked blocks, not while FX9 runs |
| `scripts/mac-icon.py`, `mac/IDEiL.icns`, `mac/logo.png` | LG1 (merged); DM2 imports the settings, never writes these files |
| the theme designer: `ThemeEditor/*`, `ColorPicker.lean`, `RunTheme.lean`, `ThemePreview/*` | TH5 → TH5b; then TH7, TH8, TH9 and TH16 each own their named parts (the Check page, import and export, the pair, the terminal query) and merge on the shared modules; TH15 owns the GUI rendition in `ThemePreview` |
| `PxThemeEd.lean`, `PxPicker.lean`, `PxThemeSample.lean`, `PxTargets.lean` (theme targets) | TH6 → TH7 (the Check page's rows) and TH15 (`PxThemeSample`'s outlines), one at a time |
| `Ideil/UI/ThemeSlot.lean` reach rows, the painters of the 41 undrawn slots | TH12 last, after TH15 and the PxFrame chain |
| the forks | one fork package at a time per fork (BP1, BP2, LB1, the stats chain BP8 → BP9 → BP10 → BP11 → BP13, BP4, BP5, BP6, TX7); the clean-up of merged fork worktrees (decision 89) runs while no fork package runs, between BP4 and BP5 |
| the shared test sites `/tmp/rok5`, `/tmp/noper5` | read only; a flow that copies a built site uses `tests/gui/site-copy.sh`; a pin move (BP13, BP4…) swaps the rebuilt copies in one step |
| the LeAnTeX repository | TX1 → TX2 → TX3 → TX5 (TX4, TX6 and TX9 work in IDEiL) |

### 4.3 Scheduling: by dependency, hot files and the cap

A package starts when every package in its *After* column is merged, no running package owns a hot file it owns
(section 4.2) and fewer than six package agents are running (decision 49's row: the owner's number, 2026-11-13).
Every agent working in a worktree counts, also one that only waits on its gate or is in rework; landings by the
integrator and read-only design runs do not. Among the packages that may start, the one on the longest remaining
chain goes first. The first wave of decision 35 orders nothing any more.

### 4.4 Checks before each dispatch

The hot-file checks stay, made before each dispatch: the hot-file table above; FE7 not beside TR4; EN6 not beside TR6;
TR5 not beside TR8 (both sweep test set-up); TR9 not beside a package adding `accept.sh` rows; TX4 only after FE13 is
merged; TH5 not beside FE13, EN6, TR6, TR7 or BP3; FX9 not beside a package adding a `qa.sh` stage; one golden
re-baseline at a time; one package per fork; timing runs only under the machine-wide timing lock of section 5; the notes
earlier packages left for the package in their hand-backs go into its brief. CL1 waits until every other code
package and the fix packages are merged and runs alone; CL2 and CL3 follow. The QA, review and fix packages run as the
batch of section 3.9, not as packages dispatched as milestones close.

The overseer asks the owner whether to make LeAnTeX public after the end-of-round review (decision 28; section 3.5,
point 3); until he says yes, TX7 is developed on local branches only, and nothing waits for it.

---

## 5. Round rules that differ from or add to `docs/AGENT-RULES.md`

- **Budget**: at most six package agents at once (the owner's number, 2026-11-13; decision 49's row); landings by the
  integrator and read-only design runs do not count. Each agent may run one subagent at a time; a package starts
  when its dependencies are merged, its hot files are free and a place is open (section 4.3). Every dispatch names
  its model (Opus by default, Sonnet where the table says yes or helper).
- **Gate slots**: a heavy gate (`bash scripts/qa.sh --quick`, `scripts/docs-build.sh` or any other full manual
  build) takes a machine-wide slot first, `python3 -I /tmp/ideil-gate-slot.py take <ID>` (it waits; exit status 3
  means still waiting: run it again), and gives it back with `python3 -I /tmp/ideil-gate-slot.py free <ID>` when the
  gate ends, also when it fails. The helper has five slot names; since 2026-11-13 it lets at most two gates run at
  once (three side by side timed each other out). If the helper is missing (it lives in `/tmp`), the agent says so
  and goes on without it.
- **Processes**: never kill processes selected by a name pattern (`pkill`, `killall`, `pgrep -f … | xargs kill`):
  other agents and the owner run their own `lean`, `lake`, `ideil-engine` and `ideil-gui`. Kill only process ids
  you started (record `$!`, or match your own worktree or scratch path and check the parent).
- **Waiting**: prefer a background command's completion notice. A waiting loop is bounded (`for i in $(seq 1 120);
  do …; sleep 15; done`, never an open `until`), waits on a file or an exit marker and never on `pgrep -f <text>`
  (the loop's own command line contains the text, so it never ends), one waiter per command; every background
  shell an agent started is stopped before it returns.
- **Starting a gate**: `qa.sh` and the test executables run as ordinary commands of the agent's shell (in the
  background if long), never from a shell detached with `&` or `nohup`: a detached shell runs at a lower scheduling
  class and the engine suite's scheduling-priority checks (`SpawnClass`, the pool bridge) then fail.
- **Failures that come from main**: a gate stage that fails every time in code the package did not touch (it came
  with main) is reported with its exact failure line and does not block the package, which returns done; "blocked"
  is only for what stops the package's own work. A stage that fails once under load, is unrelated and passes when
  re-run alone is reported, not chased. In `qa.sh`'s summary `ok(retried)` means a check failed once and passed on
  its retry, not a stage short of time (FX6).
- **Gate stages added during the round**: `proofs` (TR11), `fuzz` with `fuzz-build` (TR10; `ideil-fuzz`,
  `scripts/fuzz-long.sh`, regression cases in `tests/fixtures/fuzz/`, `open-` cases are known defects),
  `icon-sync` (LG1), `trust-suites` (TR8), `toolchain-suites` (TR5), `auto-blueprint` (BP3), `provenance` (PV3),
  `th-provenance` (TH14). FX9 restructures the stub suite's stages without dropping a check.
- **Test set-up facts**: workspace trust is on by default, and every suite gets it from the harness
  (`scripts/home-isolate.sh`, `home_isolate.py`, the Lean test mains): a test through the existing harnesses needs
  nothing, a restricted case names its own `IDEIL_TRUST` file, and a test that opens a project's site trusts it first
  (decision 68). Tests take their toolchain from the checkout's `lean-toolchain` through `scripts/env.sh`; nothing
  asks elan for its default. A GUI flow that copies a built site uses `tests/gui/site-copy.sh`. A new test hook
  goes only into the test build (`Ideil.Rt.TestBuild`, `Ideil.Rt.TestHooks`). Scenario numbers in
  `tests/scenarios/` are unique (the pty stage fails on a duplicate).
- **Large files** (FX2's rules): no per-frame work linear in the line count; never `==` on line arrays (use
  `Ideil.Core.sameLines` or `LineDiff`); never write per-line cache arrays unconditionally (GUI state is shared
  between threads, so a write copies the array); a task captures only what it needs; `sample` stalls a GUI instance
  for about 700 ms when it attaches.
- **Gate per package** (decisions 40 and 41): `lake build --wfail` including the test executables, the package's own
  tests and evidence (a fix comes with a test that fails on the parent commit and passes on the branch) and
  `bash scripts/qa.sh --quick` ending `QA PASS`. Nobody runs `bash scripts/accept.sh` per package; the result lists
  the acceptance checks that were not run. A test stage that fails under load, is unrelated to the change and
  passes when re-run alone is reported, not chased.
- **Landing**: package agents never push and never merge main themselves. When a package's gate has passed and main is
  merged into its branch (conflicts resolved by the package: in shared ledgers both sides' rows are kept, generated
  files regenerated with `python3 -I scripts/purity-doc.py chapter` and `bash scripts/api-coverage.sh --update`), a
  separate integrator agent lands the branch on main under the merge lock `/tmp/ideil-merge.lock`, checks that the
  build on main passes, pushes, writes the marker `/tmp/ideil-merged/<ID>` and removes the worktree. Only that build is
  checked at a landing; the full acceptance waits for the end batch (section 3.9). A package whose precondition
  packages have no marker returns "blocked" and names them.
- **Defaults for open product choices**: a product-visible choice the spec leaves open does not stop the package. It
  takes the option that matches VS Code, the plan's recommendation and the owner's recorded decisions, records it in
  its decision file under "Defaults taken, pending the owner's review", and lists it in its result; the overseer
  collects these for the owner at the end of the round.
- **Shared machine**: with many packages running, builds are `LEAN_NUM_THREADS=8 lake build ...` outside timing
  measurements, and a timing measurement takes the machine-wide lock `/tmp/ideil-timing.lock` (AGENT-RULES "Gates")
  and reports the load average beside its numbers; the end batch re-measures on a quiet machine. Logs and scratch
  files carry the package id (`/tmp/<pkg>-...`).
- **Records**: status `docs/status/WP7-<pkg>.md`, decisions `docs/decisions/WP7-<pkg>-<topic>.md`, night log
  `docs/NIGHT-LOG-7.md`, QA `docs/qa/round8/` with bug rows `QA10-<pass><nn>`, reviews `docs/review/<id>.md`, the
  report `docs/NIGHT-REPORT-7.md`. New test files get topical names (no round or package numbers; check
  `ls LeanTests` for collisions); scenario numbers continue from the highest in `tests/scenarios/`.
- **Allowed downloads, and nothing else large**: (1) the pinned VS Code `darwin-arm64` copy and the pinned lean4
  extension `.vsix` for FE3, into a scratch folder outside every checkout and outside the owner's home directory: `/tmp/ideil-vscode`,
  overridable by `VSCODE_SCRATCH`. A reboot wipes it; FE3's fetch-and-verify script re-creates it from the pinned URL
  and SHA-256. The copy is launched only with its own data and extensions folders and a scratch
  `HOME`; never the installed VS Code, its profile or its folders; (2) the 4.36 toolchain via `elan toolchain install`
  (EN1), with a small non-Mathlib test project made locally with that toolchain's `lake new`; (3) KaTeX 0.19.1's
  source with its test corpus (TX1); (4) shallow sources of Theorem Proving in Lean and the Language Reference (LB1)
  — if a fetch would exceed about 500 MB, stop before it and report to the overseer; (5) Mathematics in Lean, once
  (LB4) (decision 24). Fetched sources go into scratch folders outside every checkout. Nothing else large: no
  Mathlib cache, no scale-campaign project. Free disk below 100 GiB: stop and report.
- **The scale fixture**: `/tmp/pnt7` (PrimeNumberTheoremAnd at `938912b`, built; recipe in
  `docs/research/round7/SCALE-PNT.md` §1) stays on disk and is never written to: each package runs on its own APFS
  copy (`cp -c -R /tmp/pnt7 /tmp/pnt7-<pkg>`), with `~/.elan/bin/lake` only, never `lake update`, and deletes its copy
  when done. A reboot wipes `/tmp`: if `/tmp/pnt7` is gone, stop and tell the overseer before re-creating it (its
  three small package fetches need his word).
- **Toolchains**: never `elan default`, never `elan override` outside a scratch folder, never a change to IDEiL's
  `lean-toolchain`, lakefiles or manifests toward 4.36; TR5's scratch `ELAN_HOME` is the only place a different default
  exists.
- **No new Objective-C** anywhere this round; existing Objective-C files may only lose lines or change a constant. New
  plain C is allowed within the 100-line rule, the lakefile's object table and the ledger (decision 23).
- **Watch mode is on, for the golden suite only, at Eric's request.** Agents honour it (a golden run shows in the
  watch window), never turn it on or off, and expect the golden suite to run visibly.
- **Installs into `/Applications` only when Eric asks**, through the overseer; CL2 does not install by default.
- **The embargo**: the embargoed upstream matter is not written down anywhere — not in this repository, its
  commits, the forks, LeAnTeX, issues or web searches. Fork work stays clear of the area it concerns unless the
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
  launch under the GUI lock. A test hook added later exists in the test flavour only. The end batch runs the full
  acceptance on both builds.
- **LeAnTeX** (decisions 27 and 28): the private repository `eric-vergo/LeAnTeX` is created by TX1 with
  `gh repo create --private` (approved; no other agent creates a repository). Agents commit on branches in its
  worktrees and never push it; the overseer merges and pushes to the private remote. Making it public is the owner's
  call, asked by the overseer after the end-of-round review (decision 28), with the KaTeX MIT notices in place
  first; no agent changes its visibility. Until it is public, no fork branch that depends on it is pushed and
  nothing public names it.
- **Code-OSS and KaTeX ports**: the credit goes in the module docstring's *References* and `docs/THIRD-PARTY.md`
  from the first commit (the four-line file header stays as the style gate wants it); logic is ported, not text.
- **Latency** (decision 29): gates read the app's own traces; no screen-capture tool is built; the owner's hand
  check confirms the feel.
- **QA passes** run once per track in the end batch (section 3.9), on a pinned main commit, and report against it.
  Real-input checks only under the GUI lock through the guarded tools; Eric's hand checks are listed in the pass
  file, not performed for him. The foreground slot for real-input and visible suites is the GUI lock, unchanged
  (decision 39).

---

## 6. Verification for the round

### What "done" means per track

Each row is judged in the end batch (section 3.9): the full acceptance on main for the product and the test build,
then one QA pass per track and the reviews, then the fix packages. A package's own gate is the quick gate of
section 2.

| Track | Done when | Merged and measured so far (source; load at the time) |
|---|---|---|
| Feel | M1–M12 measured on IDEiL and VS Code on the same Mac, file and window; every IDEiL gate at or within its target in `accept.sh`; FE13b and FE17 merged; FX-FE2 merged; Eric's hand checks (wheel, trackpad, momentum, resize, smooth scrolling) listed with results | Merged: FE1–FE15, FE9b, FU1, FX2, FX7. FE2's table (`WP7-FE2.md`, shared machine): launch 324–536 ms (VS Code 800), M3 median 4.1–8.0 ms, M12 0 re-elaborations, idle CPU 0.9 %; M2's distance rows and M1's text x (0 pt, FE9 and FE10) are failing-mode gates. Frames: 110–118 a second back to back (FE6, load 3–18), 117.5–118.8 while panes scroll (FE13, load 25–41), 99 against 110 while the editor scrolls (FE12, not met). Large files (500,001 lines): a key 4.9–5.1 ms median, open 95–115 ms (FX2, load 14–15); far jumps 2.6–3.9 ms (FX7, load 7–8). Open: M7 197 ms against VS Code's 91 (FX3); M5 13.0 s against 7.8 s on PartialSums (FE2, before EN9 made the shared-runtime worker the default) |
| Trust | TR1–TR4 findings closed with tests; workspace trust on by default with the prompt; every suite migrated; the product bundle without hooks; TR12's theorems in the `proofs` stage; the fuzz stage green; recovery like VS Code (TR15); SECURITY.md rows updated with "fixed in" and "proved by" | Merged: TR1–TR11, TR14, TR4b, FX5. Trust on by default since TR8, every suite through one set-up; the product build has none of the 16 hook names (TR9); fuzz 35 targets at seed 7 (TR10, FX1). Open: TR12, TR13, TR15, FX8 |
| Engine | elaboration within 1.1 × `lean` (run with the language server's options, decision 55) on the large PrimeNumberTheoremAnd files (M11) and worker memory within 1.1 × (EN5, EN7); a worker per open file kept for every open tab, its memory shown (M12, EN6); references never "none" while checking and project-wide (EN8); the 4.36 fixture has diagnostics, goals and every request lean-beam answers; older toolchains get the language server's requests through plain `lean --server` with clear messages for what only IDEiL's engines offer (EN4); a project without `lean-toolchain` on elan's default; the shared-runtime worker with its fallback (EN9); 4.35 unchanged; IDEiL's toolchain files untouched | Merged: EN1, EN2, EN3, EN5, EN5b, EN6, EN7, EN8, EN9. Large files 1.0–1.1 × `lean` with the server's options, 0.99–1.25 × plain `lean` (EN5's decision file, campaign 2, load 2.5–20.9); worker memory 1.00 × and wall 0.78–1.05 × against `lean` with the server's and the project's options on Wiener, Erdos392, ZetaAppendix (EN7, load 13–45); Back to a checked file 0.3 s, tab switches 150–220 ms (EN6, load 8.9–11.4 for the jump run); a blueprint chapter 1.16 × `lean` with its plugins (EN9, load 9–20); a later file's engine starts 20–43 ms after the open (EN5b); external routes: engine lanes beam436, 4.34.1, 4.8.0 and 4.3.0 green (EN2, EN3). Not met under load: the 1.1 × wall-time gate of `elab-parity.sh` (EN7, EN9); EN2's 1.2 × on the tiny 4.36 fixture (2.2 ×, the server's fixed start cost). Open: EN4 |
| Scale | SC1's re-run marks every SCALE-PNT row fixed, improved with its number, or open with a reason; FX-SC merged | FX-SC merged. SC1 in part after the final acceptance (`docs/qa/round8/PASS-SC1.md`, load 1.5–11): elaboration 0.86–0.99 × `lean` with the server's options on the three large files, memory 1.00 ×; Back to a checked file 0.25 s with the same worker; workspace symbols load 0.9 s warm, 2.1 s cold, queries 5–93 ms; 7.3 / 14.2 / 29.9 GB with 5 / 10 / 20 tabs (decision 33); the rest of the catalogue not re-measured |
| Blueprint | the black box gone in IDEiL's web view; node pages on both real blueprints; any built project gets a generated site behind trust; the scaffold builds; the Project Stats page on every site | Merged: BP1, BP2, BP3, the stats chain (BP8–BP11, BP13, BP16). Extraction reproduces the research's counts (81 / 232 Rokicki, 180 / 489 Noperthedron in the compatible view; BP3); the stats page on both test sites (BP13). Running: BP4. Open: BP5, BP6, BP7 |
| TeX | LeAnTeX parity reports at every stage; the editor, preview, hovers and infoview draw math without the web view (`auto`), within the performance budget, paths by a real renderer; docstrings inside attributes previewed (TX9); the web-view renderer removed; TX7 pushed if the owner made LeAnTeX public, else on local branches | Merged: TX1, TX2 (with TX3's layout scope), TX5, TX9; all 11,242 claimed formulas laid out as KaTeX does (TX5). Running: TX4. Open: TX6, TX7, TX8 |
| Library | the Reference opens offline from the bundle; Theorem Proving in Lean a Library link (decision 86); the Library page gets, updates and removes on a local source with licence gating and trust; Mathematics in Lean's flow works | Merged: LB1 (both books build offline: Reference 235 pages, TPIL 15), LB3. Open: LB2, LB4 |
| Provenance | excerpts and checked roles in every Architecture chapter with the ratchet; manifests in the bundle; Verify This Build reports "matches"; the two-folder GUI rebuild compared; the source link points at the private repository at the build's commit | Merged: PV1, PV3, PV5. Open: PV2, PV4 |
| Theme | the "Preview first" designer in both UIs with the preview drawn by the app's own code (TH15); the Check page; VS Code import and export; the light and dark pair following macOS; the terminal asked for its colours; the 41 slots drawn; designer timing within section 10 of the record on a quiet machine; the docs and screenshots | Merged: TH1–TH6, TH5b, TH13, TH14. Provenance 3.59 ms median (TH14, load 12); a seed nudge 1.21 ms (TH5, load 14), 1.96 ms with 587 pairs re-scored in the GUI (TH6, load 12); designer keys 1.3–4.7 ms median, worst p95 4.9 ms against 4 ms (TH5b, load 10.8). Running: TH15. Open: TH7, TH8, TH9, TH12, TH16, TH10 |
| Disk image | the image opens in the Blueprint window; read back independently (DM4); the owner's hand check | Open: DM1–DM4 |
| Close | imports narrowed and tests renamed with behaviour unchanged; CL2's full run green; the report and hand-off written; agent definitions and AGENT-RULES current | CL1 moved to round 8 (decision 100); CL3 done by DOC6; the final acceptance 22 of 24, its one stale fixture fixed by CL2 and the GUI smoke suite then green (92 / 0); `docs/NIGHT-REPORT-7.md`, `docs/HANDOFF.md`, `docs/TIME-SPENT-ROUND-7.md` written (CL2) |

Every timing above was taken on the shared machine at the load shown. The end batch re-measures on a quiet
machine at least: M10 and M11, the 1.1 × gate of `elab-parity.sh` on the three large files, M5 in the GUI with the
shared-runtime worker, FE12's frames while scrolling, FX7's keys during the background lexing, TH5b's slowest key,
TH14's provenance p95 inside the gate, EN2's 1.2 × on a larger 4.36 module, and every timing row of SC1.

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
| `qa.sh` | `fuzz` stage (fixed seed, fixed count) with `fuzz-build` | TR10 |
| `qa.sh` | `icon-sync` (`mac-icon.py --check`) | LG1 |
| `qa.sh` | `trust-suites`, `toolchain-suites` (every suite's trust and toolchain set-up) | TR8, TR5 |
| `qa.sh` | `auto-blueprint` (the extractor on its fixture) | BP3 |
| `qa.sh` / `accept.sh` | `provenance` (the manifests without building a bundle) | PV3 |
| `qa.sh` / `accept.sh` | `th-provenance` (the theme designer's provenance; quick-gate presets, the full matrix in `accept.sh`) | TH14 |
| `accept.sh` | `product-static`, `product-launch`; `trust-marker`, `trust-fsmonitor`; `elan-default` | TR9, TR8, TR5 |
| `bundle-app.sh --dmg` | the read-back of the designed disk image | DM3 |
| `qa.sh` / docs gate | excerpt and role checks, ratchet | PV1 |
| engine suite | `beam436` rows; lanes for the plain `lean --server` route on the installed 4.34.1, 4.8.0 and 4.3.0 toolchains | EN2–EN4 |
| LeAnTeX | parity report and "no regression" gate in its own test run; IDEiL's math rows for `IDEIL_MATH_ENGINE` | TX1–TX4 |
| engine suite | a worker kept across a tab switch and Back on a small fixture; stale diagnostics kept after a worker kill | EN6 |
| `scripts/elab-parity.sh` | M11 on a copy of `/tmp/pnt7` (not in `accept.sh`: `/tmp` does not survive a reboot); run by EN5, EN7, SC1 and CL2 | EN5 |
| home guard | VS Code scratch copy leaves Eric's VS Code folders unchanged; library and auto-blueprint caches isolated | FE3, LB3, BP3 |

After the round, before any public release: the release-rights audit, then a decision on GMP / LGPL.

---

## 7. Risks and containment

| Risk | Containment |
|---|---|
| The point-first layout breaks many stub tests and every golden at once | FE8 lands the pure core with properties first; FE9 re-baselines goldens once in one commit; FE10 is separate; revert rather than patch on an unexplained diff |
| Momentum and precise scrolling without `NSEvent` flags feel wrong | the classifier is tested on recorded sequences; M2's distance gates hold regardless; Eric's hand check in QA-FE1; a later round can revisit the Objective-C rule with evidence |
| 120 Hz drawing raises idle or thermal load | display rate only while something moves; M9 idle gate stays; FE1's trace records frames drawn while idle |
| Workspace trust breaks suites or annoys on every project | behind a switch until TR8 migrates every suite; recent projects prompt once each on their next open, no migration (decision 26); the marker fixture proves restricted mode runs nothing |
| A security fix regresses web tabs, blueprint jumps or git | each TR package keeps the web and git flows working in its own scripted runs; the end batch's acceptance and QA-TR1 attack and regress both |
| Proofs drift from the code they are about | the `proofs` stage fails with the theorem's name; the author fixes proof or statement in the same commit |
| lean-beam's interfaces change (beta) | EN1's contract file pins the version; EN2 isolates Beam behind IDEiL's engine interface; older toolchains are unaffected |
| The 4.36 toolchain or Beam leaks into IDEiL's own build | toolchain files diffed in EN1–EN4 acceptance; TR5's scratch `ELAN_HOME` only |
| LeAnTeX's long tail swallows a lane | stages ship one at a time behind `auto` with KaTeX as fallback; the parity report is the progress measure; TX8 only after QA-TX |
| LeAnTeX reaches the public before it is ready, or without its notices | TX7 branches stay local until the owner makes it public; the notices check (carried by TX5) has passed; the owner decides after the end-of-round review; no agent changes its visibility |
| Auto-blueprint runs project code | only in the supervised worker, only for trusted folders, refused in restricted mode (test) |
| Book builds fail on the forks' Verso or are large | LB1 measures and reports sizes before LB2 bundles anything; a book that does not build stays out of the bundle |
| Library items bring licences IDEiL cannot honour | the gating table; nothing with an unclear licence bundled; the release audit after the round |
| Hot-file collisions between parallel packages | the ownership table in 4.2; append-only ledgers union-merged by each package when it merges main; the overseer's dispatch checks |
| A defect that only the full acceptance would catch lands on main | the per-package quick gate and the build check at each landing; the end batch runs the full acceptance, QA and reviews, and fix packages follow it |
| Downloads on a metered connection | only the fetches of decision 24; a book fetch above about 500 MB stops for the overseer; no suite touches the network (Library tests use a local source) |
| Asynchronous elaboration breaks tests or behaviour that relied on message order (WP-02's reason) | tests compare by position; `IDEIL_ELAB_ASYNC=0` keeps the old order for a test that needs it; EN5's decision file records each change |
| Kept workers exhaust memory (3–4.5 GB each on PrimeNumberTheoremAnd) | accepted by the owner (decisions 32–33): no budget, a worker per open tab until the tab closes, so memory grows with the open tabs; parked workers at utility QoS, EN7 shrinking each worker, per-worker and total memory shown in the status bar (EN6), SC1 reporting memory with 5, 10 and 20 files open, M8 against VS Code |
| EN6 and TR6 both change the engine start path | never concurrently; the second keeps the chokepoint on the pool's spawn, with TR6's tests in its acceptance |
| The scale fixture is lost on a reboot, or timings are disturbed by other agents' load | copies only, never the original; recreating it waits for the overseer; the machine-wide timing lock; load average recorded beside every timing; SC1 and the batch re-measure on a quiet machine |
| Gates slow down and time out when many run side by side (load 60–100) | at most two heavy gates at once through the gate slots; `ok(retried)` reports a check that failed once; a stage that fails under load and passes alone is reported, not chased; FX9 restructures the stub suite; the end batch re-measures timings on a quiet machine |
| The GUI theme designer on main shows the terminal rendition until TH15 lands | it is not released before TH15; the hand check of the designer waits for TH15 |
| A wrong byte in the disk image's layout file fails silently (Finder shows a plain window) | DM1's independent reader, DM3's read-back inside the build, DM4's separate re-check, and the owner's look, since no agent opens Finder |
| Recovery without a save prompt on quit loses work if a copy is not durable | TR15 flushes each copy to the disk before renaming it, restores after a simulated restart in its tests, and keeps the question on quit behind one setting |
| An engine worker on the toolchain's shared runtime meets a changed or missing library | EN9 checks sizes and hashes before every start and falls back to the built-in engine with a one-time message |
| Machine and owner safety | AGENT-RULES "Never" unchanged: no restart, shutdown, logout or sleep; no global input; hidden background instances; crash-dump guards; watch mode honoured |

---

## 8. Open points for Eric

No open point blocks a package. To be put to the owner later:

- **The defaults agents took**: every package lists the product-visible choices it made by the rule of section 5
  ("Defaults taken, pending the owner's review" in its decision file). The owner said on 2026-11-13: "let's go
  through the list after the first round of QA", so the overseer brings them to him through the choice UI after the
  end batch's first QA round, with what QA found.
- **LeAnTeX's publication**: after the end-of-round review (decision 28).
- **By eye**: LG1's small icon sizes (the turnstile's stroke, 77 pixels of the 1,024-pixel canvas, is 1.2 and 2.4 pixels
  wide at 16 and 32 pixels); the
  disk-image window (DM4's hand check); the dark graph colours of the stats page's shared tokens (BP11).
- **The hand-test list** at the end of the round; installs only on his request.
- **After the round**: the release-rights audit.

---

## Inputs and their state

- `docs/research/round7/SCALE-PNT.md` is on main; section 3.8 uses its ids (SCALE-PNT-1 to -12) and wording, with
  evidence under `docs/research/round7/s1/`.
- The design records of the additions are on main: `docs/research/round7/THEME-DESIGNER.md` (with the chosen
  mock-up in `docs/research/round7/theme-designer/`), `STATS-PAGE.md` and `DMG-WINDOW.md`.
- The Library licence follow-up is in section 3.6 and the LB specs.
- Every number in the M-table's "today" column comes from the research documents (round 6 R, F-7, PERF-PARITY,
  SCALE-PNT); the figures measured since are in section 6 with their status files and loads.
- LeAnTeX: TX1, TX2 and TX5 are merged in its repository (head `370b7f8`), TX3's scope was covered by TX2 and TX5;
  the repository stays private until the owner decides after the end-of-round review.
- **Merged on main at the end of the round** (each with `docs/status/WP7-<ID>.md` and the marker
  `/tmp/ideil-merged/<ID>`; 143 before DOC6 and FX-END): BP1, BP2, BP3, BP4, BP4b, BP4c, BP5, BP7, BP8, BP9,
  BP10, BP11, BP13, BP16, DM1, DM2, DM3, DOC1, DOC2, DOC3, DOC4, DOC5, DOC5b, DOC5c, DOC5d, EN1, EN2, EN3, EN4, EN5,
  EN5b, EN6, EN7, EN8, EN9, FE1, FE2, FE3, FE4, FE5, FE6, FE7, FE8, FE9, FE9b, FE10, FE11, FE12, FE13, FE13b, FE14,
  FE15, FE16, FE17, FE18, FU1, FX1, FX2, FX3, FX4, FX5, FX6, FX7, FX8, FX9, FX10, FX11, FX12, FX13, FX14, FX15, FX16a,
  FX16b, FX-ACC, FX-BN, FX-BP, FX-BP2, FX-ENa, FX-ENb, FX-FE1a, FX-FE1b, FX-FE1c, FX-FE2, FX-FE2b, FX-FE2c, FX-PF,
  FX-PV, FX-SC, FX-THa, FX-THb, FX-TR1, FX-TR2a, FX-TR2b, FX-TR2c, FX-TX, FX-TX2, LB1, LB2, LB3, LG1, P7, P7b, P7c,
  PV1, PV3, PV4, PV5, TH1, TH2, TH3, TH4, TH5, TH5b, TH6, TH7, TH8, TH9, TH12, TH13, TH14, TH15, TH16, TH18, TR1, TR2,
  TR3, TR4, TR4b, TR5, TR6, TR7, TR8, TR9, TR10, TR11, TR12, TR13, TR14, TR15, TX4, TX6, TX8, TX9.
- **At the close**: DOC6 and FX-END (145 markers in all), then the closing re-check, the
  final acceptance run with its quiet-machine measurements, and CL2, which closed the round
  (`docs/status/WP7-CL2.md`). LeAnTeX's TX1, TX2 (with TX3's scope) and TX5 are merged in its own repository.
- **Moved to round 8** (decision 100): PV2, CL1, TX7, LB4, BP6 (section 3.14). **Covered otherwise**: SC1 and DM4
  (section 3.13). **Dropped**: TH17 (decision 81); the stats discovery's BP12, BP14, BP15. CL3 was done by DOC6.
- The test projects `/tmp/rok5`, `/tmp/noper5`, `/tmp/pnt7` and `/tmp/ideil-preflight-mathlib` are recreated from
  `docs/PLAN-6.md` "Test projects" (and `SCALE-PNT.md` §1 for `/tmp/pnt7`); a restart wipes them. The two blueprint
  sites are at verso-blueprint `2aabae89` since BP13.
