# Time spent in round 7, compared with rounds 1–6

**Was the slowdown the owner perceived real? Yes by the calendar and by effort, no per package or per landed
change.** Round 7 ran 53.1 hours of work window, the longest round, and took about 2.4 times round 6's agent
effort per line of hand-written code. But it landed 144 packages against round 6's 47, at 2.71 landings an hour
against 1.16, and its median coding package (95 minutes) was in line with rounds 5 and 6. It felt long because it
was three times bigger, its scope grew during the run, it ran over two nights, and four interruptions cost about
three hours of calendar.

Round 7's figures are **final: as of 14 Nov 2026 18:13 EST**, after the final acceptance run, with only this
report's own package (CL2) still running and not landed. All times are the owner's local clock: EDT in October,
EST in November. The tables the figures come from are in `docs/qa/round8/time/` (the analysis's `data/` folder;
the report names them `time/<table>.csv`).

## Summary

| | Round 7 | Round 6 |
|---|---|---|
| Work window | 53.1 h (12 Nov 13:05 to 14 Nov 18:13) | 40.6 h |
| Packages landed | 144 (plus 11 reviews, nine QA passes and the closing re-check, 3 acceptance runs, 8 sentinel runs) | 47 |
| Landings per hour of the window | 2.71 | 1.16 |
| Median coding package | 95 min | 82 min |
| Agent-hours (all agents but the overseer) / agents at once on average | 318.3 h / 6.0 | 84.6 h / 2.1 |
| Package-hours per 1,000 hand-written lines | 2.33 | 0.96 |
| Share of agent time verifying (builds, tests, gates, manual builds) | 44 % | 33 % |
| Output tokens, agents + overseer / cache-read tokens | 36.0 M / 12.6 B | 9.5 M / 4.0 B |

**What mattered most.** (1) Scope: 144 landings, three times round 6's product code added and 4.7 times its test
checks, plus the proofs package. (2) Verification inside packages: 140.7 agent-hours (44 %); the light gate of
13 Nov 16:00 cut a package's median from 109 to 59 minutes and raised the landing rate from 3.49 to 5.25 an
hour, the best stretch of the round. (3) The uncapped phase: about 25 agents gave the same landing rate as six
(3.56 against 3.49 an hour) at 2.7 times the agent time per landing. (4) The end batch: reviews, QA passes and
their 23 fix packages took 68.3 agent-hours and found 75 confirmed serious (P1/P2) defects, 12 of them P1.
(5) Interruptions: the power loss, the account's weekly limit, the reboot and the network outage cost 2.8 hours of
calendar with one landing, plus 10.4 blocked agent-hours.

**Recommendations for round 8** (section 10): keep the cap of about six agents with every agent counted, the
light gate from the first package, and reviews and QA beside the packages; restore the sentinel to every three or
four landings; do not re-gate after a clean merge; generate the appended registries instead of appending to them;
pick one documentation rule; make the gates load-proof before the round starts; and track the token budget, not
only the number of agents. The owner's round-8 rules (decision 104 of `docs/PLAN-7.md`) take these up.

The scripts that compute every figure are kept outside the repository (section 12).

**Terms used below.**
- A **package** is one unit of work given to one agent. Its **landing** is the moment its branch is on main.
- An **agent-hour** is one agent running for one hour. Six agents running for an hour make six agent-hours.
- A **gate** is the scripted check a branch has to pass. The **quick gate** is `qa.sh --quick` (about 6–20
  minutes of machine time in round 7). The **light gate** of 13 Nov 16:00 is the build, the package's own tests
  and the fast static checks, without the quick gate.
- The **sentinel** was a Sonnet agent that ran the quick gate on main after every few landings.
- An **integrator** is the agent that landed a finished branch under the merge lock.
- **Load** is the machine's load average: the number of processes that are running or waiting for a core. The
  Mac has 24 cores.
- **Tokens** are the units the model reads and writes. **Output tokens** are what the agents wrote, thinking
  included. **Cache-read tokens** are context the model re-read from its prompt cache on every turn. Both count
  against the account's limit.

## 1. Verdict: was the slowdown real?

**It was real by the calendar and by effort. It was not real per package or per landed change, where round 7
was faster than every round since round 2. Round 7 felt long because it was about three times bigger than
round 6 and ran over two nights.** In more detail:

| Measure | Round 7 against earlier rounds | Real slowdown? |
|---|---|---|
| Calendar length | 53.1 h of work window. Round 6 took 40.6 h, round 5 29.3 h, round 4 25.6 h, round 3 23.1 h, rounds 1–2 about 5.5 h each. When the owner said "much much longer" (13 Nov 19:50), round 7 had run 30.8 h, already longer than all of round 5. | **Yes**, the longest round |
| Packages landed | 144, against 47 (R6), 23 (R5), 29 (R4), 36 (R3) | It was bigger |
| Landings per hour of the work window | **2.71** against 1.16 (R6), 0.79 (R5), 1.13 (R4), 1.56 (R3), 3.96 (R2), 2.88 (R1) | **No**: about 2.5 times round 6's rate |
| Hand-written lines changed per hour (code, tests, proofs, scripts) | **2,457** against 2,063 (R6), 988 (R5), 945 (R4), 951 (R3), about 3,200 (R1, R2) | **No** |
| When round 7 matched earlier rounds' whole output | It passed round 5's package count about 10 h in, round 6's (47) 15.1 h in, and at the owner's remark (30.8 h) it had 102 landings | **No** |
| Median duration of a coding package | 95 min, against 82 (R6), 118 (R5), 61 (R4), 27 (R3), 18 (R2), 18 (R1) | **No** compared with R5–R6. **Yes since round 4** compared with rounds 1–3: packages became 3–6 times longer |
| Agent effort per unit of change | 2.33 package-hours per 1,000 hand-written lines, against 0.96 (R6), 1.50 (R5), 1.27 (R4), 1.03 (R3), 0.4 (R1, R2). Output tokens per 1,000 lines: 260k against 109k (R6) and 167k (R5) | **Yes**: about 2.4 times round 6's effort for each line |
| Share of agent time spent verifying (builds, tests, gates, the manual build) | 44 % against 33 % (R6), 29 % (R5), 23 % (second half of R4) | **Yes**, and highest in the first half of round 7 (58–62 % of package time) |

So round 7 bought speed with parallelism: it averaged 6.0 agents at once against 2.1 in round 6. It paid for
that with more effort per landed change. Rounds 1–2 remain the fastest per package, because their packages
were smaller and their checks lighter. Per-package durations have stayed at 1.5–2 h since round 5, so round 7
did not make them longer.

Within round 7 the owner's two remarks match the data:

- **"Burning a ton of time on testing" (13 Nov 16:00).** Packages started under the full per-package gate
  spent 58 % (cap six) to 62 % (no cap) of their agent time building, testing and gating.
- **"Much much longer" (13 Nov 19:50).** This came at the round's fastest stretch. Under the light gate, main
  was taking 5.25 landings an hour (16:00–20:00), the best rate of the round. The calendar was long because the
  scope kept growing: the owner added features during the run (PLAN-7 §3.12).

## 2. Sources and how reliable they are

| Source | What it gives | Rounds | Reliability |
|---|---|---|---|
| `git log` of main (`claude/ideil-research-scope-az6yia`), commit times, `git diff --numstat` between round boundary commits | Commits, lines changed by area, scope snapshots (FEATURES rows, Lean lines, test checks, theorems, manual lines) | 1–7 | Exact for what git records. Lines include merged branch work. Generated API pages are counted separately. `docs/` includes QA evidence (81k lines in round 7 alone) |
| Package tables of `docs/NIGHT-REPORT.md`, `-2`, `-3`, `-4` | Minutes per package from dispatch to merge | 1–4 | As written by each round's report agent. Round 1's early packages ran in a cloud container and their start times are approximate (the report says so) |
| Agent transcripts under `~/.claude/projects/-Users-eric-Github-IDEIL/1b450261-…/subagents/` (619 agents) and the main session transcript | Per agent: start, end, model, tokens, tool calls, the time of every tool call | **4 (second half, from 9 Nov 01:14), 5, 6, 7** | Exact timestamps. **Rounds 1–3 and the first half of round 4 have no transcripts**: that session's files are gone. Only git and the reports remain for them |
| Workflow journals (`wf_*/journal.jsonl`) | Labels (package and role) and results of every round-7 workflow agent, including 132 integrator landings | 7 | Exact |
| RUN LOG at the end of `~/.claude/plans/federated-baking-widget.md` | Landings, the owner's decisions, heartbeats with load, gate durations quoted in seconds, incidents | 7 | Written by the overseer. Its stamps from 12 Nov about 20:30 to about 22:30 ran two hours fast (the log says so), so this report times events from transcripts and git where it can |
| `keep/review`, `keep/qa`, `keep/accept` result files | Findings by severity, the verifier's verdicts, acceptance tables | 7 | As written by the agents and their independent re-checkers |

How each figure was made:

- **Agent "alive" time** runs from the agent's first record to its last, cut wherever there was a gap of more
  than 30 minutes with no tool call open.
- **Tokens** were counted once per model message (a message's usage is repeated on each of its records).
- **Package duration** in rounds 5–7 is the length of the union of the package's agents' alive time, so the
  gaps of stopped-and-relaunched packages are left out. Rounds 1–4 use the reports' dispatch-to-merge minutes.
  On the 15 round-4 packages that appear in both sources, the two agree to within 10 minutes (for example B2: 100
  in the report against 106.6 in the transcript, M2 102 against 99.2, F-2 106 against 105.3, R 80 against 75.1).

**Time by kind of activity is a heuristic.** Every Bash command was sorted by keyword rules (`scripts/classify.py`)
into one of these classes: build, test, gate, docs build, measuring, waiting for a lock or gate place, waiting on
a background job, git, edit, read, other. Time between a tool result and the next model reply counts as "model".
I checked the rules by hand on random samples of commands, drawn so that longer commands were more likely to be
picked:

- A second sample of 50, drawn after the first fixes: 9 wrong at the level of single classes (18 %) and 5 wrong
  at the level of the groups used in the tables (10 %).
- A third sample of 30, drawn after the final fixes: 5 wrong (17 %), 3 at group level (10 %).

Most errors confuse "build" with "test", which share a group, or a poll loop of an unnamed background job with
"test". **Read the time-share figures as ±10 points.**

**Machines and models differ.** Round 1 started in a 4-core cloud container. Rounds 1 to the first half of
round 4 ran on an M4 Pro (24 GB). From 8 Nov 22:30 everything ran on an M2 Ultra (24 cores, 64 GB). Agents were
Opus in two parallel slots in rounds 1–3, Fable 5.1 then Opus in round 4, and Opus with Sonnet helpers from
round 5 on. The overseer was Fable. Comparisons between rounds 1–4 and rounds 5–7 are therefore rough.

## 3. The rounds side by side

`time/rounds_compare.csv`, `time/rounds_git.csv`, `time/package_duration_stats.csv`.

| | R1 | R2 | R3 | R4 | R5 | R6 | R7 |
|---|---|---|---|---|---|---|---|
| Work window, hours | 5.6 | 5.3 | 23.1 | 25.6 (two parts) | 29.3 | 40.6 | 53.1 |
| Clock hours with a commit | 7 | 6 | 24 | 26 | 26 | 37 | 51 |
| Packages | 16 | 21 | 36 | 29 | 23 | 47 | 144 landed (+11 reviews, nine QA passes and the closing re-check, 3 acceptance runs, 8 sentinel runs) |
| Packages per window hour | 2.88 | 3.96 | 1.56 | 1.13 | 0.79 | 1.16 | 2.71 |
| Code lines changed (Lean, C) | 6,894 | 12,802 | 14,130 | 14,413 | 18,481 | 48,940 | 58,438 |
| Test lines changed | 10,061 | 3,749 | 7,032 | 9,418 | 8,436 | 26,341 | 57,267 |
| Proof lines changed | – | – | – | – | – | – | 6,668 |
| Code + tests + proofs + scripts, per window hour | 3,212 | 3,180 | 951 | 945 | 988 | 2,063 | 2,457 |
| Docs and manual lines changed | 7,852 | 5,093 | 8,057 | 9,070 | 8,417 | 41,256 | 171,582 |
| Product Lean lines added | 5,953 | 10,779 | 12,264 | 12,673 | 10,771 | 14,817 | **44,033** |
| Test checks added (`check` lines and `def test_`) | 123 | 490 | 937 | 1,296 | 523 | 437 | **2,069** |
| Theorems and lemmas added (every `theorem` or `lemma` line, private helpers included) | 0 | 0 | 1 | 0 | 0 | 2 | **299** |
| FEATURES rows added | – | – | – | – | 655 (file created) | 76 | **281** |
| Package-hours (sum of package durations) | 6.5 | 7.8 | 22.6 | 30.7 | 43.4 | 80.1 | 303.8 |
| Package-hours per 1,000 hand-written lines | 0.37 | 0.46 | 1.03 | 1.27 | 1.50 | 0.96 | 2.33 |
| Agent-hours from transcripts (all agents but the overseer) | – | – | – | 18.4 (second half only) | 46.2 | 84.6 | 318.3 |
| Mean agents running at once (agent-hours ÷ window) | about 1.2 | about 1.5 | about 1.0 | – | 1.6 | 2.1 | 6.0 |
| Landings per agent-hour | – | – | – | – | 0.50 | 0.56 | 0.45 |
| Output tokens, agents / overseer | – | – | – | 0.80 M / 0.16 M | 4.81 M / 0.21 M | 9.10 M / 0.42 M | **34.0 M / 2.08 M** |
| Cache-read tokens, agents + overseer | – | – | – | 0.52 B | 2.54 B | 4.04 B | **12.6 B** |

Notes:

- The work windows leave out the owner's review gaps between rounds. Round 4's window is its two parts on two
  machines (27 Oct 15:55 to 28 Oct 00:45 and 8 Nov 22:30 to 9 Nov 15:15).
- Round 7's docs lines are mostly QA evidence (`docs/qa/round8`, 106k lines), the manual's chapters (22k),
  research (20k), decisions (11.8k), status files (10.1k) and reviews (5.8k). Generated API pages (11.7k lines in
  round 7, 19.4k in round 6) are not in any line figure above.
- The proofs package's gate counts **152 public theorems in 33 modules** (`scripts/proofs-check.sh`); the row
  above counts every `theorem` and `lemma` line, private helpers and test examples included.

**Package durations (minutes).** Rounds 1–4 come from the reports. Rounds 5–7 come from transcripts and count
only packages that could be identified.

| Round | Coding: n / median / 90th percentile / longest | Fix packages: n / median | QA and reviews: n / median |
|---|---|---|---|
| R1 | 12 / 18 / 28 / 50 | 1 / 32 | 2 / 52 |
| R2 | 17 / 18 / 35 / 36 | 2 / 36 | 1 / 21 |
| R3 | 22 / 27 / 52 / 54 | 6 / 50 | 7 / 43 |
| R4 | 18 / 61 / 95 / 102 | 5 / 63 | 5 / 36 |
| R5 | 16 / 118 / 231 / 359 | 2 / 128 | 2 / 101 |
| R6 | 39 / 82 / 178 / 212 | 8 / 125 | 3 / 60 |
| R7 | 95 / 95 / 272 / 471 | 40 / 82 | 21 / 94 |

**Since when are packages slow?** Packages grew longer at round 3, again at round 4 and again at round 5. That
is when the gates grew: the GUI suites, goldens and the acceptance script came in rounds 3–4, and the docs gate
in round 6. Round 7's median is in line with rounds 5–6. Its long tail comes from three things:

- **Packages that ran into the power loss:** EN5 (471 min) and FE3 (468 min) were blocked for 311 minutes each.
- **Packages started under no cap:** LB1 (401 min) and TR14 (353 min).
- **Measuring packages:** FX9 (274 min, the gate re-design) and BP4 (285 min).

## 4. Where round 7's time and tokens went

**By kind of activity**, for all agents except the overseer (`time/rounds_time_shares.csv`; ±10 points, see
section 2):

| Activity | R4 (second half) | R5 | R6 | R7 hours | R7 share |
|---|---|---|---|---|---|
| Verification: builds, tests, gates, manual builds | 23 % | 29 % | 33 % | 140.7 | **44 %** |
| Model: reading results, thinking, writing | 38 % | 30 % | 35 % | 106.9 | 33 % |
| Waiting: merge lock, gate places, GUI lock, background jobs | 9 % | 16 % | 12 % | 25.0 | 8 % |
| Blocked by the power loss (EN5's and FE3's waits, 12 Nov 18:04–23:15) | – | – | – | 10.4 | 3 % |
| Measuring: timing runs, VS Code parity, frame traces | 0 % | 1 % | 2 % | 6.8 | 2 % |
| Git, merging, worktree set-up | 0 % | 1 % | 2 % | 8.3 | 3 % |
| Editing and reading files by tool | 3 % | 2 % | 3 % | 8.3 | 3 % |
| Other tools | 2 % | 2 % | 3 % | 10.4 | 3 % |
| Idle between turns (gaps under 30 min) | 26 % | 19 % | 11 % | 4.6 | 2 % |

Rounds 4–6 ran agents through the Agent tool, which ended a turn while a background job ran; that shows up as
idle time. Round 7's workflow agents waited inside a tool call instead, so the same wait shows up as waiting or
verification.

**By kind of work**, round 7 (`time/packages_r5_r7.csv`, `time/r7_mechanisms.csv`):

| Work | Agent-hours | Output tokens |
|---|---|---|
| Coding packages (95 landed, plus stopped attempts) | 197.4 | 15.6 M |
| Fix packages (40: the sentinel's, the reviews', QA's, acceptance) | 62.2 | 8.1 M |
| QA passes (nine, each with an independent re-check, and the closing re-check) | 17.9 | 2.9 M |
| Reviews (11, two reviewers and a verifier each, or one with both lenses) | 15.5 | 4.5 M |
| Integrators (132 landings) | 8.3 | (small) |
| Design workflows (theme designer layouts and architecture, stats page, disk image) | 5.9 | 1.5 M |
| Research and planning (12 Nov 13:05–15:27) | 4.0 | 0.9 M |
| Documentation repairs (DOC5, 5b, 5c, 5d) | 3.0 | 0.4 M |
| The documentation pass (DOC6) | 1.3 | 0.3 M |
| Acceptance runs (run 1, run 1b, run 2) | 3.9 | 0.2 M |
| Sentinel (8 runs, Sonnet) | 1.9 | 0.03 M |
| Overseer (main session, 1,490 model messages) | – | 2.1 M (811 M cache-read) |

The overseer's output tokens grew five-fold from round 6 (0.42 M) to round 7 (2.08 M). Each of its turns
re-reads a very long context: 811 M cache-read tokens in round 7.

**Time from a worker's finish to its landing** was short: a median of 2.5–3.2 min in every phase for packages
landed at the first attempt. **Rework** (an integrator's merge conflict sent back to the worker) hit 10
packages and cost 323 worker minutes. Every case was a conflict in an append-only list: the test registry,
`LeanTests/Gui.lean`, ledgers, `manual/coverage.tsv` or the hit-digest file. EN2 needed three rework rounds,
FE8 and BP3 two each.

## 5. Round 7 by phase

`time/r7_phases_full.csv`, `time/r7_package_phase_stats.csv`. A package belongs to the phase in which it
started. Shares are of the package agents' own time.

| Phase | Window | Hours | Landings | Landings / h | Agents running (mean / max) | Agent-h per landing | Median package busy time (min) | Verification share | Model share | Mean load (5-min) |
|---|---|---|---|---|---|---|---|---|---|---|
| P0 research and plan | 12 Nov 13:05–15:27 | 2.4 | 0 | – | 1.9 / 5 | – | – | – | – | – |
| P1 first packages, Agent tool | 15:27–19:32 | 4.1 | 10 | 2.45 | 5.1 / 7 | 2.0 | 69 | 15 % | 21 % | – |
| P2 goal run, no cap (about 25) | 19:32–23:45 | 4.2 | 15 | 3.56 | **17.6 / 25** | **4.9** | **129** | **62 %** | 14 % | **80–105** (RUN LOG text) |
| P3 cap about ten | 23:45–00:15 | 0.5 | 2 | 4.0 | 12.1 / 13 | 3.0 | 40 | 77 % | 12 % | – |
| P4 cap six, full gate per package | 13 Nov 00:15–16:00 | 15.8 | 55 | 3.49 | 6.4 / 15 | 1.8 | 109 | 58 % | 28 % | 25.9 |
| P5 light gate and sentinel | 16:00–20:00 | 4.0 | 21 | **5.25** | 6.5 / 8 | **1.2** | **59** | 44 % | 44 % | 21.3 |
| P6 decisions 99–101 | 20:00–05:20 | 9.3 | 26 | 2.79 | 6.1 / 8 | 2.1 | 80 | 42 % | 48 % | 11.1 |
| P7 end batch from acceptance run 1 | 14 Nov 05:20–08:55 | 3.6 | 7 | 1.95 | 6.1 / 12 | 3.0 | 80 | 43 % | 44 % | 14.0 |
| P8 interruptions | 08:55–11:42 | 2.8 | 1 | 0.36 | 1.1 / 9 | – | – | – | – | – |
| P9 cap four, the end | 11:42–18:13 | 6.5 | 7 | 1.07 | 1.9 / 5 | 1.7 | 77 | 24 % | 67 % | 7 |

Notes:

- The "max" counts include integrators, which overlap their worker for a minute or two, and the design runs and
  the sentinel, which did not count toward the cap until 13 Nov 20:00.
- With these counted, the package side was above six in 11 % of P4's minutes and in about half of P5's
  (sentinel).
- P6's landing rate is lower than P5's because 10 reviews, 7 QA passes and acceptance run 1 took slots inside
  the six. Its agent time per landing includes them.

**Gate run lengths quoted in the RUN LOG** (`time/r7_gate_runs.csv`):

- In P4, quick gates took 163 to 1,028 s (median 450 s). Five of the 17 quoted runs needed stages re-run alone
  because they had failed under load only. TH5b's gate took 1,340 s.
- In P2 the RUN LOG reports gates that never gave a single QA PASS line under load 70–105. Its header puts the
  quick gates at "3–6× slower" than on a quiet machine.
- After FX9 split the stub suite into four shards (17:04), the sentinel's quick gate took 354–768 s with nothing
  retried. On the old gate the same run had taken 1,221 s.

## 6. The owner's interventions: before and after

| Intervention | Before | After | Reading |
|---|---|---|---|
| **Cap about ten, then six** (12 Nov ~23:45; 13 Nov 00:15), after about 25 agents had oversubscribed the 24 cores | P2: 17.6 agents, 3.56 landings/h, 4.9 agent-h per landing, median package 129 min, 62 % verification, 13 % waiting, load 80–105 | P4: 6.4 agents, 3.49 landings/h, 1.8 agent-h per landing, median 109 min, 58 % verification, 9 % waiting, load about 26 | **Same landing rate with a third of the agents.** The extra 19 agents of P2 bought no throughput. They made every gate slower and cost about 2.7 times the agent time per landing |
| **Light gate plus sentinel** (decisions 94–95, 13 Nov 16:00; it reached running packages through the gate-slot notice at 16:04) | P4: median package 109 min, mean 118 agent-min per package, 58 % verification, 3.49 landings/h | P5: median 59 min, 66 agent-min, 44 % verification, **5.25 landings/h** | **The most effective change of the round.** Cost: 8 regressions reached main in 26 landings (section 7.2), all in tests or the manual, none in product behaviour |
| **Sentinel cut to one more run** (13 Nov 19:40) | 7 runs in 3 h 20 min | 1 run (22:52) in the remaining 9 h | The sentinel was cheap (section 7.2). Cutting it moved the detection of four regressions from sentinel runs to acceptance run 1, which found 9 failures needing FX-ACC (63 min) |
| **Decisions 99–101** (13 Nov 19:50): reviews and QA beside packages, two acceptance runs instead of four, docs once at the end, workers at high effort | P5: 59 min median, 189k output tokens per package, 44 % model share | P6: 80 min median, 201k tokens per package, 48 % model share, 2.79 landings/h with 10 reviews, 7 QA passes and acceptance run 1 in the same slots | **Not separable in the data.** P6's packages were mostly fix packages from reviews (a different mix), so the effort change shows no measurable drop in tokens. Starting reviews early moved 31.7 agent-h of review and QA into the night instead of after it. Docs at the end cut manual-build time inside packages from 5.7 to 0.9 min per package, but broke the manual build four times (section 7.4) |
| **Cap four** (14 Nov 11:50) | – | P9: 1.9 agents on average (5 at most), 7 landings in 6.5 h, 1.7 agent-h per landing | Not comparable: the end of the round ran mostly one package at a time (the last fix packages, the documentation pass, the closing re-check, the final acceptance run) |

## 7. The quality mechanisms: cost and yield

### 7.1 Full gate per package (P1–P4)

Packages started in P2 spent 1,292 min in whole-gate runs, plus 829 min in other tests, 275 in builds and 374
in manual builds. That is 62 % of their 4,476 agent-minutes, or 43 min of gate per package.

Packages started in P4 spent 1,055 min in gate runs (22 min per package; 58 % with the other verification). The
package script also re-gated every branch on the merged head. The overseer recorded that this was stricter than
the owner's batch-testing rule (decisions 40–43; RUN LOG 13 Nov 16:03).

What it caught: the RUN LOG records gates failing from load more often than from real defects. Even under full
gates main went red once: at 00:00 on 13 Nov the fuzz stage failed because two packages had made conflicting
decisions, and FX1 fixed it in 40 min.

### 7.2 Sentinel runs and the light gate

The sentinel ran 8 times (16:04–22:52), Sonnet, **115.8 agent-minutes and 34k output tokens in all**. Its quick
gate took 354–1,221 s of machine time per run.

| Run | Result |
|---|---|
| 1, 3, 5, 6, 7 | Passed |
| 2 | 1 real failure (BP7's coverage lines) |
| 4 | 2 failures (TH9's regex and quoted menu ids) |
| 8 | 4 failures (stale scene digests, a pinned message, a fixed wheel count, a quoted menu id) |

Under the light gate 26 packages landed and **8 regressions** reached main. Seven were found by the sentinel and
one by the next package. None was a defect in product behaviour; all were stale digests, pinned texts or quoted
ids in tests and one manual chapter.

The repairs FX10, FX12 and FX15 took **25.5 min in all** (Sonnet). The digest file went to FX11, a larger
test-hygiene package (97 min) that also found two "flaky" checks to be real product defects.

Against this, the light gate saved about 50 minutes per package (median 109 → 59). **The sentinel was the
cheapest check of the round**: about 15 minutes of one Sonnet agent per run.

### 7.3 Reviews and QA passes

`time/r7_reviews_qa.csv`.

| | Runs | Agent-hours | Output tokens | Confirmed P1 | Confirmed P2 | Confirmed P3 | Not confirmed (refuted, duplicate, not reproduced) |
|---|---|---|---|---|---|---|---|
| Reviews | 11 | 15.5 | 4.50 M | 10 | 37 | (132 minor, unverified) | 12 |
| QA passes (nine, and the closing re-check) | 10 | 17.9 | 2.86 M | 2 | 26 | 40 | 4 |

**75 confirmed P1/P2 findings for 33.3 agent-hours: about 27 agent-minutes and 98k output tokens per serious
finding.** They included:

- **Data loss:** the quit data loss (RV-TR2 A2).
- **Security boundaries:** the folder-launch stub (QA-TR2-01) and a web page filling the Scratchpad (RV-TR1 A1).
- **Wrong builds:** a build with the wrong compiler (RV-EN A1).
- **Wrong results shown as right:** RV-BP B5, RV-SC A1/A2, RV-PV AB1 and QA-EN-01.

The per-package gates were not built to find any of these. They took **23 fix packages: 34.9 agent-hours and
5.2 M output tokens**. Reviews were token-heavy (409k per review); QA passes cost 286k per pass.

### 7.4 Acceptance runs and documentation at the end

**Acceptance.**

- Run 1 (14 Nov 05:18): 97 agent-min and a 52-min wall. It found 9 real failures: 7 stale tests or broken
  checks, 1 tool defect, 1 small product defect.
- Run 1b: 38 agent-min. It found 2 failures (the known stale books flow and one stale fixture).
- FX-ACC repaired all nine in 63 min.
- Run 2, the final run (14 Nov 16:07): 99 agent-min and a 36-min wall, then the quiet-machine measurements. 22 of
  24 checks passed; both failures were one stale fixture (a GUI flow pinning a line number of a source file
  another package had changed), repaired by CL2 with a flow-gate rule so that it cannot recur.

**Documentation once at the end** (decision 99): packages stopped writing manual chapters, API pages and coverage
rows. The documentation checks then went red on main **four times**, and DOC5, DOC5b, DOC5c and DOC5d repaired the
manual build: **97 busy minutes and 233k output tokens in all**. By comparison, packages started in P4 had spent
268 manual-build minutes (5.7 per package), and packages started in P6 spent 22 (0.9 per package).

### 7.5 Design and research runs

Six read-only design workflows (theme-designer layouts and architecture, the stats page, the disk image) took 5.9
agent-hours and 1.5 M tokens. They gave the owner the variants he chose from (decisions 70–74). Research and
planning before the first package took 2.4 h of calendar.

## 8. Interruptions

**Power loss, 12 Nov about 18:05.**
- /tmp was wiped. T7 (Sonnet) rebuilt the test projects in 20 min.
- EN5's and FE3's measurement waits had started at 18:04 and stayed blocked on killed jobs until the overseer
  cleared stale waiting loops at 23:15. That is **10.4 agent-hours (3 % of round 7)** and about 5 hours of delay
  for two long chains: FE2 waited on FE3; EN5b and EN7 waited on EN5.

**Account weekly limit, 14 Nov 08:55.**
- Six agents died mid-work: FX-FE2c after 88 min, FX-FE1b 61, FX-FE2b 54, DOC5d 17, RV-PF's verifier 9, FX-FE1c 7.
- Their commits survived in the worktrees, but their working context was lost.

**Reboot at 10:02 and network outage 10:30–11:40.**
- The reboot wiped /tmp again: test projects, markers, the gate helper and the pinned VS Code copy, which was not
  fetched again.
- The relaunched agents died again after about **109 agent-minutes** of work, about 170k output tokens.
- Two Sonnet agents (31 min) rebuilt the test projects.
- **2.8 hours of calendar (08:55–11:42) gave one landing.** At the rate of the hours before, that is about seven
  landings' worth of time.

**Smaller process incidents.**
- A message sent to a workflow agent started a duplicate FE9 worker: 160 min of Fable and 366k tokens.
- 14 stale waiting loops had to be found and stopped.
- Four launches were refused by the permission check (DOC4, FE13b, DM1, TR13) and waited for the owner's
  go-ahead or a rule (decision 101).
- New launches were held between 14:54 and 15:22 on 13 Nov, while free disk fell, until the owner thinned the
  local snapshots.

## 9. What mattered most (sizes)

1. **Scope.** 144 landings against 47 in round 6, with 3 times the product code added and 4.7 times the test
   checks, plus the proofs package (152 public theorems). At round 7's measured rate the round passed round 6's whole output 15 hours in.
   This is the main reason the round was long.
2. **Verification inside packages.** 140.7 agent-hours (44 %) went to builds, tests, gates and manual builds.
   Whole-gate runs inside packages alone took 39 agent-hours in P2–P4. The light gate cut a package's median
   duration from 109 to 59 min.
3. **Oversubscription in the uncapped phase.** 17.6 agents averaged 3.56 landings an hour. Six agents averaged
   3.49. Each P2 landing cost 4.9 agent-hours against 1.8. The load of 80–105 slowed every gate by 3–6 times and
   produced load-only failures that had to be re-run.
4. **The end batch and the interruptions.** Reviews, QA and their 23 fix packages took 68.3 agent-hours, a fifth
   of the round. They were well spent: 75 confirmed P1/P2 findings, 12 of them P1. The power loss, the account
   limit, the reboot and the network outage together cost 2.8 hours of calendar with one landing, plus 10.4
   blocked agent-hours.

## 10. Recommendations for round 8's rules

Each item is tied to a number above.

**Keep**

1. **Cap of about six agents, every agent counted.** Six gave the same landing rate as about 25 (3.49 against
   3.56 per hour) at 37 % of the agent time per landing (1.8 against 4.9 agent-h). Load stayed near 26 instead of
   80–105.
2. **The light gate per package, from the first package.** The median package was 59 min under it and 109 under
   the full gate; the landing rate was 5.25 against 3.49 per hour.
3. **Reviews and QA beside packages, as soon as a track is complete.** They found 75 confirmed P1/P2 issues for
   33.3 agent-hours. Their fixes landed within the round.
4. **Bounded waits and no SendMessage to workflow agents.** The power-loss waits blocked for 311 min each, and the
   FE9 duplicate cost 160 min.

**Change**

5. **Restore the sentinel to every three or four landings, one run at a time, on Sonnet.** A run cost about 15
   agent-minutes. Seven of the eight regressions were found by sentinel runs and repaired in 25.5 min.
   Acceptance run 1, after the cadence cut, found 9 more failures and needed a 63-min repair.
6. **Do not re-gate on the merged head when the branch's gate passed and the merge was clean.** In P4 that
   second gate was part of the 22 min of gate per package and of most load-only retries. Re-gate only after a
   conflict.
7. **Remove append conflicts.** All 10 rework rounds (323 min) came from append-only lists. Generate the test
   registry and ledgers the way FX9 generated the stub-suite units, or give each package its own file.
8. **Pick one documentation rule.** Docs once at the end saved package time but broke the manual four times
   (97 min of repair). Either make the documentation checks advisory on main until the documentation package
   runs once, or let packages keep their own docs.
9. **Load-proof gates before the round starts.** FX9's sharded stub suite cut the quick gate from 1,221 to
   354 s, and FX6 raised the limits. Both landed a day into round 7, after hundreds of load-only retries.
10. **Watch the token budget, not only the agent count.** Round 7 used 36 M output tokens and 12.6 B cache-read
    tokens, 3.8 and 3.1 times round 6. The weekly limit was hit with 2.8 hours of work lost. Reviews (409k per
    review) and the overseer's long context (811 M cache-read tokens) are the large items to plan for.
11. **Measure the effort change like for like.** Whether high instead of max effort saves tokens cannot be told
    from round 7's data, because the package mix changed at the same moment (189k against 201k tokens per
    package). Run it on comparable packages if it matters.

## 11. What the data cannot say

- **Rounds 1–3 and the first half of round 4** have no transcripts, so there are no agent-hours or tokens for
  them. Their effort figure is the sum of package durations from the reports, and it leaves out helper agents.
- **Machine load** in round 7 is known only at the heartbeats from 13 Nov 01:25 on. For P2 there is only the
  RUN LOG's text (load 80–105, 70–88, 75–84).
- **Background shells** (`run_in_background`) are not visible as such. Their time is counted where an agent
  polled them, so a job nobody polled does not appear.
- **What the package gates caught** is not recorded systematically. The RUN LOG names their load-only failures
  more often than real catches.

## 12. The scripts and re-running them

The figures above come from `bash /tmp/ideil-time/scripts/run_all.sh "2026-11-14 18:13"`, which re-reads every
source and rewrites `data/*.csv` (here `docs/qa/round8/time/`) and `work/summary.json` as of the given time (EST).
The scripts are not in this repository: they are kept in `/tmp/ideil-time/scripts/` (wiped by a restart) and in
the overseer's session folder (`~/.claude/projects/-Users-eric-Github-IDEIL/<session>/keep/time/scripts/`), and
read the session's transcripts, which live only there. The scripts:

- `extract_transcripts.py` streams the transcripts line by line.
- `git_rounds.py` reads git, read-only.
- `parse_reports.py` reads the round reports.
- `analyze.py` builds the per-agent, per-package and per-phase tables.
- `compare.py` builds the cross-round, mechanism and review tables.
- `gate_runs.py`, `interventions.py` and `shares.py` build the gate, before/after and time-share tables.
- `classify.py` holds the activity rules; `rounds.py` holds the round and phase boundaries.

Two things need updating by hand at the round's end:

- the `R7` end in `rounds.py` and the last phase if the cap changes again;
- `EXTRA_R7_LANDINGS` in `compare.py`, if a package lands outside the integrator workflow.

Each script has a header and a docstring for every function; committed to the repository, each would need a row
in the `purity` ledger.

## Not verified

- **No figure here was re-checked by a second agent.** The classification of tool calls was checked by hand on
  80 sampled commands, with about 10 % error at the level of the tables' groups. The individual figures were not
  checked against the transcripts by anyone else.
- **Package counts for rounds 5 and 6** (23 and 47) are status-file counts, not landings counted from git. Round
  6's report speaks of 43 packages. Rounds 5–6 durations cover only packages whose agents carry an id (21 and 51
  rows).
- **Round 7's landings** are the 132 integrator results in the journals plus 12 others. Ten of those are early
  packages, timed by their last commit on main because they were fast-forwarded. Two (TX2 and TX5) landed in the
  LeAnTeX repository and are timed from the RUN LOG or the agent's end. H1, F-9 and F-10 left no commit under
  their id and are not counted.
- **Lines changed** come from `git diff` between boundary commits. They count every line a round touched,
  including formatting passes such as round 6's style work.
- **Test checks** count `check` lines in `LeanTests` plus `def test_` in `tests/`. That is a rough proxy that
  misses scenario files and shell tests.
- **Output tokens include thinking tokens** as recorded. No money cost was computed.
- **The power-loss reclassification** treats only tool calls that were open across 18:05 on 12 Nov and lasted
  over an hour as blocked. Other effects of the power loss are not separated out.
- **Load figures for P2** are quoted from the RUN LOG's text and were not measured here.
- **"Since when"** for per-package duration rests on report minutes for rounds 1–4. Those were measured from
  dispatch, which some reports note was logged late, so their minutes may be slightly low.
