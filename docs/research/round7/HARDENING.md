# Hardening: fuzzing, sanitizers, limits and recovery for IDEiL's own code

Research document of round 7, exploration agent C (robustness), 2026-11-12, on main `fb090bb9`
(worktree `wt-r7c`). Companion documents: [`docs/SECURITY.md`](../../SECURITY.md) (what an attacker can do;
this file is about what bad input can do by accident or on purpose to stability),
[`PROVABLE-PROPERTIES.md`](PROVABLE-PROPERTIES.md) (properties stated as theorems; several fuzz
oracles below are the same properties tested instead of proved). Evidence and harnesses:
[`c/probe/`](c/probe/) (a Lake package that requires IDEiL by path; `lake build` there builds the
probes against this worktree's library, the app build is untouched).

## Summary for the owner

- **A quick throwaway fuzz found no crash.** 20,000 random inputs for each of 14 parsers (VT
  emulator, terminal input, Markdown, regex, percent-decoding, the static server's path and range
  parsing, TeX→Unicode, the math scanner, all seven lexers, git output, config / session / theme
  files, image sniffing, web jump URLs): **0 Lean panics** (no out-of-range `[i]!`), **0 property
  failures**, about 45 s in all (`c/fuzz-run.txt`). The parsers are well guarded already: caps on
  CSI parameters, OSC length, regex program size and step budget, diff size, image probe window.
- **One real algorithmic hazard: `.gitignore` globbing is exponential.**
  `Ideil/Project/Ignore.lean:33` `globName` backtracks on every `*`. Measured: a pattern
  `*a*a…*a*b` with 13 stars against a 26-letter name takes **435 ms**, ×4 per extra star (20 stars
  ≈ 7 minutes for one name). A repository's `.gitignore` is untrusted input and is matched against
  every file name of the tree scan. Fix: the standard two-pointer glob (linear) or memoisation —
  a 15-line change with a property test against the old definition on small inputs.
  **Fixed in `3a1b1478`, `617bacea`** (TR2): `globName` follows the set of reachable pattern
  positions (at most (|p|+1)·(|s|+1) steps; a star-free pattern compared place by place, a name
  refused at once by the pattern's last literal); the old definition kept as `globNameRef` with
  fuel. 20 stars: 1.5–8.5 µs. Test: `LeanTests/RepoHardening.lean` `globTiming`, `globAgrees`.
  Proved by: `IdeilProofs.Project.Ignore.globName_eq_ref` (agrees with the old definition on every
  pattern and name), `globStart_length`, `globStep_length` (one state of `p.length + 1` cells per
  character).
- **Unbounded reads from subprocesses**: `Rt/IO.lean:439` `LineReader.next` has no maximum line
  length and re-appends its buffer per read (quadratic on a long line); `Engine/Client.lean:56`
  trusts `Content-Length` with no cap. Inputs come from `lean`, `lake`, `git` — trusted programs,
  but run on untrusted projects (a `#eval IO.println (String.replicate 10^9 'x')` reaches it).
  **Fixed in `d1c9dee8`** (TR4): `LineReader` returns a line of more than `maxLine` bytes (16 MiB
  by default) as its first 16 MiB and ` [line truncated at 16 MiB]`, drops the rest of it, and
  appends each read in place, searching each byte once (`LineCut.find`); `readLspBody` refuses a
  `Content-Length` over `maxLspBodyBytes` (256 MiB) before reading the body. A 1 GiB line: 1.8 s
  (not read in 90 s before); a 15 MiB line: 84 ms (4.1 s before). Test:
  `LeanTests/LocalHardening.lean` `lineCap`, `lineLinear`, `lspCap`, `lineChecks`. Not capped: the
  length of an LSP header line (`getLine` of the external engine's stream). Proved by: — (the
  readers run in `IO` with `while` loops).
- **The static server starts one OS thread per connection with no cap** (measured: 500 idle
  connections → 504 threads; they go after the 10 s timeout). See `docs/SECURITY.md` S-3.
- **Nothing was fuzzed or property-tested** (`LeanTests/`, `tests/`: only the pty "monkey"
  and the deterministic VT chunk-split check). The recommended first step is a `LeanTests/Fuzz`
  library run by `qa.sh` with a fixed seed budget (≤ 20 s) and a nightly long run.
  **Done (TR10, H3)**: `ideil-fuzz` (`LeanTests/FuzzMain.lean`, `LeanTests/Fuzz/`), 35 targets with
  oracles over the rows of §1 and the parsers TR2, TR3, TR4 and FE5 added, shrinking, regression
  cases in `tests/fixtures/fuzz/`, 21 extreme inputs, the `fuzz` stage of `qa.sh` (seed 7, 2,000
  inputs a target) and `scripts/fuzz-long.sh`; the design in §3 as built, the findings in §2.1.
- **The C / Objective-C layer has never been built with sanitizers.** It is small (48 files, each
  < 100 lines, `docs/PURITY.md`) and mostly forwards to AppKit / raylib; the parts that index
  buffers are few (listed below). An ASan + UBSan build of `libideil_c` and the GUI objects is a
  lakefile flag away (design below); TSan matters for the main-thread hand-off and the run queue
  (`c/ideil_gui_main.c`, `c/ideil_gui_runq.c`, F-7's new code).

### Top three recommendations

1. **Fix the exponential glob and add input caps** (glob linear; `LineReader` max line 16 MiB
   with a truncation marker; LSP `Content-Length` ≤ 256 MiB; server: at most 32 connections, a
   whole-request deadline). One small package; each fix has a unit test with the pathological
   input above.
2. **Add `LeanTests/Fuzz`**: the harness of `c/probe/FuzzProbe.lean` grown into generators +
   oracles per parser (table below), run in `qa.sh` at a fixed seed for 20 s and nightly at random
   seeds for 10 min, failing inputs written to `tests/fixtures/fuzz/<module>/` as regression cases.
3. **Sanitizer builds of the C layer** (`IDEIL_SANITIZE=address,undefined` and `=thread` in the
   lakefile's `CFlags`), run over the stub-free parts of the GUI suite in background instances,
   plus a crash-recovery drill (kill -9 the engine worker, the GUI, `lean --server` mid-edit, and
   check the recovery copy and the respawn).

## 1. Inventory of parsers and decoders

Counts from the code (agent C and a collection pass, verified by spot checks): **74 `partial def`**
in `Ideil/` + `IdeilGui/` (75 with `EngineMain.lean`), **195 `while`/`repeat` loops in 66 files**,
**100 `@[extern]`** declarations (66 of them `IdeilGui/Raylib.lean`), **0** `implemented_by`,
**0** `panic!` / `unreachable!` / `assert!`, **415 lines with `[i]!`** indexing, 12 `get!` lines (8
real call sites). Every row's tests are names found by `grep` in `LeanTests/` and `tests/`.

Trust levels: **U** untrusted (a file in a repository someone else wrote, a web page, a local
network peer); **P** a trusted program run on untrusted input (`lean`, `lake`, `git` on an
opened project); **L** local, the user's own (typing, own config files, env); **I** IDEiL's own
output read back.

| # | Module (entry) | Input, source | Trust | Guards today | Tests today | Fuzz / property design (oracle) |
|---|---|---|---|---|---|---|
| 1 | `Engine/Client.lean` `lspFrame`, `readLspBody` :56, `readLoop` :82 | `lean --server` stdout (external engine) | P | none on header length; `Content-Length` ≤ 256 MiB (TR4) | `R6B3Client` (46 checks, python fake server) | frame generator (random header sets, split points, bodies); oracle: parse∘frame = id, any chunking gives the same messages; caps reject over-long |
| 2 | `Engine/External.lean` `fastProgressBytes?` :215, `handleBody` :272 | server message bodies | P | guarded `[i]!`; non-UTF-8 caught | `R6A3Find` | differential: fast path vs `Json.parse` on random progress bodies (must agree or fall back) |
| 3 | `Engine/Protocol.lean` `decodeLine` :217, `importKey` :263 (3 partial) | worker NDJSON (I); header of the opened `.lean` (U) | I / U | — | `Engine.lean` (23 hits) | `decodeLine ∘ encodeLine = id` on generated messages; `importKey` total on random headers (`/-` nesting) |
| 4 | `Rt/IO.lean` `LineReader.next` :439 | stdout of every child (worker, build, lake) | P | max line 16 MiB with a marker, linear append (TR4) | none by name | long-line and no-newline cases; oracle: lines = `splitOn "\n"` of the concatenation |
| 5 | `Lang/Lex.lean` `scanLine` :286 | buffer text | U | — | `Unit` (23), `R6F1Fixes` | **run in the probe**: spans in bounds, ordered, non-overlapping; add: incremental `rescanN` = full rescan after a random edit |
| 6 | `Lang/{Json,Markdown,Python,Shell,Toml,Yaml}Lex`, `Scan`, `ScanUtil` | buffer text | U | — | `C1Lang` (one sample file per language) | same oracle as 5 (**run in the probe**, 7 languages, 0 failures) |
| 7 | `Lang/MathScan.lean` `scanLines` :407 | comments, docstrings, Markdown | U | — | `R6M1Math`, `R6M2Math` | **run in the probe**; add: spans disjoint and inside their lines; scan is line-local up to the carried state |
| 8 | `Lang/TexUnicode.lean` `approx` :268 (3 partial) | TeX in opened files | U | no depth limit on `{` nesting | `R6M1Math` | **run in the probe**; add deep `{{{…}}}` (10⁵) for stack |
| 9 | `UI/Markdown.lean` `parse` :234, `decodeEntities` :99 | `.md` files | U | no size / nesting limit | `C2Markdown` (48 goldens) | **run in the probe**; add: block count ≤ line count, idempotent re-parse of rendered text where defined, 10⁵ nested `>` |
| 10 | `Core/Regex.lean` `compile` :512, `scan` :609 | find pattern (L) against buffer lines (U) | L / U | `maxProg` 50,000, `stepBudget` 2,000,000/line, 100,000 matches | `R6A3Regex` (21) | **run in the probe**: matches in bounds; nesting 10⁴ compiles in 4 ms, 10⁵ refused ("pattern too large"); add differential oracle vs a naive backtracking matcher on short inputs (agreement of the leftmost match) |
| 11 | `Core/Url.lean` `percentDecode`; `RunWebJump.pctDecode` :62 (a second decoder, different on bad input) | request paths, links | U | malformed → `none` / unchanged | `R6B2Helpers`, `B8Web` | **run in the probe**: decode ∘ `Serve.encodeSegment` = id over UTF-8 incl. NUL, `%`, emoji; unify the two decoders |
| 12 | `Project/Serve.lean` `parseRequest` :62, `resolvePath` :95, `parseRange` :108 | HTTP from any local process | U | `..`/NUL/`\` 403, 64 KiB head, 10 s socket timeouts | `B8Web`, `B7Ready` | **run in the probe**: no `..`, `.`, empty, `/`, `\`, NUL segment survives; ranges inside the file. `resolvePath` has no `..` is now **proved** (PROVABLE-PROPERTIES) |
| 13 | `Term/Vt.lean` `feed` :830, `oscDispatch` :715 | pty output of any program | U | CSI ≤ 16 params ≤ 65535; OSC ≤ 4096 bytes; scrollback 2000 | `Unit` + 15 pyte-derived fixtures, chunk-split equality | **run in the probe**: whole feed = 3-byte chunk feed on escape-heavy random bytes (grids compared); add size / alt-screen / scroll-region random walks with an invariant check (cursor inside the grid, every row `cols` wide) |
| 14 | `Term/Input.lean` `decodeString` :413, `Decoder.feed` | terminal stdin (keys, paste) | L | paste buffered; timeout flush | `Unit` (11) | **run in the probe**; add: encode∘decode = id for every key the encoder emits (`Term/Encode`) |
| 15 | `UI/Git.lean` `parseStatus` :133, `parseHunks` :163 | `git` output in the opened repo | P | guarded indexing | `Unit` | **run in the probe**; add: file names with newline / quote / non-UTF-8 bytes from a real `git` on a scratch repo |
| 16 | `Project/Ignore.lean` `parse` :42, `globName` :33 | the repo's `.gitignore` | U | ~~none: exponential~~ position-set matcher, at most (p + 1)·(s + 1) steps for lengths p, s (TR2) | `F3Round5` (2), `RepoHardening` | **timed in the probe** (table in §2); oracle for the fix: new = old on all patterns ≤ 6 chars × names ≤ 8 chars |
| 17 | `UI/Config.lean`, `UI/SessionText.lean`, `UI/ThemeSpec.lean`, `Project/ThemeFile.lean`, `Core/KeyValue` | own files (L), session (I) | L / I | values clamped; bad session file renamed `.bad` | `W2Session`, `V2Theme`, `Unit`, many | **run in the probe**; add print∘parse = id for `Session` and `UIConfig` (the writer exists) |
| 18 | `Project/Setup.lean` `parseSetupFile` :79; `Workspace.parseToolchain` :144, `parsePackageName` :83 | `lake setup-file` output (P); `lean-toolchain`, lakefile (U) | P / U | toolchain: one line, `[A-Za-z0-9._:/+-]`, ≤ 200 | `R6F6Fixes`; **`parsePackageName`: no test** | random toolchain strings: never a path outside `~/.elan/toolchains` (also reject `.` and `..` names, see SECURITY S-9) |
| 19 | `Project/Blueprint{Manifest,Anchors,Cache}.lean` | the built site's JSON and HTML (U: generated from the repo) | U | whole pages read | `B7Ready`, `B8Web`, `B9Fresh` | random HTML around `data-lean-decls="…"`; oracle: every name found is between quotes of that attribute |
| 20 | `Project/Build.lean` `parseOutput` :93, `parseResidentDone?` :332 | `lake` / `lean` output | P | — | `Unit`, `F2Round4`, `R6S5Resident` | random diagnostics lines incl. Windows paths, colons in file names |
| 21 | `Edit/Diff.lean` `diffWith` :139 | buffer vs file / HEAD | U | LCS cap 4,000,000 cells → positional | `Unit` (11) incl. the cap | apply(diff(a,b), a) = b on random line arrays |
| 22 | `UI/Image.lean` `probe?` :90 | first 128 KiB of an image file | U | explicit size checks; zero size rejected | `C3Image` (39) | **run in the probe**; decoding itself is raylib's bundled stb_image (`c/ideil_gui_image.c:38`): C, fuzzed upstream, not ours — sanitizer build covers our call |
| 23 | `UI/MathImg.lean` `parseLine` :88 | KaTeX renderer results (tab-separated) | I | — | `R6M2Math` | random lines; never an out-of-range key |
| 24 | `Kernel/Verify.lean` `parse?` :41 | external checker output | P | 30 s timeout | `Engine`, `Kernel` | random outputs |
| 25 | `IdeilGui/Script.lean` `parse` :259 | `IDEIL_GUI_SCRIPT` (developer hook) | L | parse error exits 1 | ~40 scripts | low value |
| 26 | `Rt/Interp/*` | Lean IR of the user's code | U | fuel 10⁷, depth 4000 | differential vs `evalConst`, 50 programs | grow the corpus; random IR is not meaningful |
| 27 | web event lines `kind\tid\targ` (`c/ideil_gui_webview.m`, parsed in `RunWebTab`) | page title / URLs (U) | U | queue capped at 64 events (silently drops) | `B8Web` | random titles with tabs / newlines; see SECURITY S-6 |

## 2. What the throwaway fuzz run found

Harness: [`c/probe/FuzzProbe.lean`](c/probe/FuzzProbe.lean) (xorshift generator, per-module
alphabets biased to each grammar's special characters, oracles as in the table). Run:

```sh
cd docs/research/round7/c/probe && lake build fuzz-probe
cd ../../../../.. && python3 -I scripts/crashpad_off.py \
  docs/research/round7/c/probe/.lake/build/bin/fuzz-probe 20000 7
```

A Lean out-of-range `[i]!` prints `Error: index out of bounds` plus a backtrace and goes on with
the default value (checked with `c/probe/OscProbe.lean`), so the run's stderr was searched for it.

| Module | Inputs | Time | Panics | Property failures |
|---|---|---|---|---|
| VT emulator (whole vs 3-byte chunks, ≤ 400 bytes, 20 × 6 grid) | 20,000 | 0.78 s | 0 | 0 |
| terminal input decoder | 20,000 | 0.07 s | 0 | — |
| Markdown block parser (≤ 300 chars) | 20,000 | 0.98 s | 0 | — |
| regex compile + all matches | 20,000 | 0.08 s | 0 | 0 (spans in bounds) |
| percent-decode ∘ encodeSegment | 20,000 | 0.05 s | 0 | 0 (identity) |
| server `resolvePath` | 100,000 | 0.07 s | 0 | 0 (no bad segment) |
| server `parseRange` | 100,000 | 0.04 s | 0 | 0 (span inside file) |
| TeX → Unicode | 20,000 | 0.09 s | 0 | — |
| math scanner (3 document kinds) | 20,000 | 1.33 s | 0 | 0 |
| 7 lexers via `Scan.scanLine` with carried state | 20,000 | 0.78 s | 0 | 0 (spans ordered, in bounds) |
| git status / hunks | 20,000 | 0.11 s | 0 | — |
| config + session + theme | 20,000 | 40 s (the harness prints `repr`) | 0 | — |
| image header probe | 20,000 | 0.02 s | 0 | — |
| web jump URLs | 20,000 | 0.02 s | 0 | — |

Pathological inputs, timed one by one:

| Input | Result |
|---|---|
| `.gitignore` glob `*a` × k + `*b` against `a` × 2k | k = 10: 7 ms; 11: 28 ms; 12: 109 ms; **13: 435 ms** (×4 per star) |
| regex `(` × 1,000 / 10,000 + `a` + `)` × same | compiles in 0 / 4 ms (no stack trouble) |
| regex nesting 100,000 | refused: "pattern too large" (34 ms) |
| regex `(a*)*b` against 5,000 × `a` | 0 matches in < 1 ms (the Pike VM: no backtracking blow-up) |
| VT `ESC ] 0 BEL` (OSC of digits only: `Vt.lean:724` reads `b.get! i` at `i = size`) | no effect, no message (a `ByteArray.get!` past the end returns 0 silently here); harmless, but worth a bounds check for clarity |

Caveats: the alphabets are small and the inputs short (≤ 400 bytes); a coverage-guided fuzzer
would go deeper. No timeouts other than the glob were seen at these sizes.

### 2.1 What the fuzz stage found (TR10)

Three defects, none a crash; an open one is marked known-open in the harness so the stage stays
green until it is fixed (rows in `docs/qa/BUGS.md`):

| Id | Where | Finding |
|---|---|---|
| QA10-TR10-01 | `Engine/Client.lean` `readLspBody` | a stream that ends on a header line of blanks without its newline throws instead of ending (`none`). Fixed (EN2): a last header line without its newline ends the reading; the stored case is replayed as a regression case |
| QA10-TR10-02 | `Lang/MarkdownLex.lean` `inlineToks` | quadratic in unmatched `[`, `![`, `<` on a line (20,000 `[`: 7.3 s); runs for the editor's Markdown highlighting too |
| QA10-TR10-03 | `Lang/TexUnicode.lean` `approx` | quadratic in the depth of unclosed `\frac{` / `\sqrt{` (50,000: 8.2 s) |

No target found a panic or a property failure elsewhere: at the stage's seed, in a run of
2,000 inputs a target, and in a long run of 21 rounds at random seeds with inputs four times as
long (2.28 million inputs).

## 3. A fuzz / property framework in Lean

**Where.** A new test library `LeanTests/Fuzz/*.lean` in the `test_libs` table, run by a new
executable `ideil-fuzz` (or a section of `ideil-test`) — pure Lean, no extra dependency.
Mathlib's `plausible` is *not* needed: the generators are 5–20 lines each and the shrinking that
matters (shortest failing byte string) is a simple loop (drop a chunk, keep if it still fails).

**Pieces.**
- `Gen α := StateM Rng α` with `bytes`, `stringOver alphabet`, `oneOf`, `listOf`, and grammar
  generators for the structured inputs (an LSP frame, a git porcelain record, a CSI / OSC
  sequence, a Markdown block, a regex AST printed to a pattern).
- `Prop`s as `α → Bool` oracles, from the table's last column: round trips (decode∘encode,
  parse∘print), differential (fast path vs reference, Pike VM vs a naive backtracker, `rescanN` vs
  a full rescan, chunked vs whole feed), invariants (spans ordered, cursor in range), resource
  bounds (steps ≤ k · input size, measured by a fuel counter where the code has one).
- A runner: `fuzz <module> --seed S --time T --max-len N`; on a failure it shrinks, prints the
  input as a Lean `ByteArray` literal and writes `tests/fixtures/fuzz/<module>/<hash>.bin`; every
  stored case is replayed by the ordinary unit run.
- Panic detection: run with `LEAN_ABORT_ON_PANIC=1` so an out-of-range index aborts instead of
  printing and continuing (under `scripts/crashpad_off.py`, so the abort writes no 1–2 GiB dump).

**Budget and where it runs.** `qa.sh` stage `fuzz`: fixed seed, 20 s in all (the run above did
14 modules × 20,000 in about 5 s without the slow `repr`), lock-free, parallel with the other
stages. A nightly (or `accept.sh --long`) run: random seeds, 10 minutes, longer inputs (64 KiB);
found cases come back as fixtures. Coverage feedback: none in Lean today; a cheap proxy is to log
which branch a grammar generator took and keep inputs that reach a new combination.

**C-level fuzzing.** For the C files that parse (few: `ideil_pty.c` poll sizes, `ideil_sys.c`
read / write offsets, `ideil_gui_imgmem.c` store, the event strings of the web views) libFuzzer is
available in Apple's clang (`-fsanitize=fuzzer,address`). A harness per entry point can live
under `tests/cfuzz/` and link the one C file plus a stub `lean.h` runtime; value is modest
because these functions hardly parse anything (the HTTP, VT and LSP parsing is all Lean).

## 4. Sanitizers for the C / Objective-C layer

Today every object is built `-O2 -fPIC -Werror` through `cObj` (lakefile header). Design:

- **ASan + UBSan**: `IDEIL_SANITIZE=address,undefined` adds
  `-fsanitize=address,undefined -fno-omit-frame-pointer -O1 -g` to `cObj` and to the GUI link
  (`moreLinkArgs`), into a separate build directory (`.lake/build-asan`, a Lake `buildDir`
  override) so the normal build is untouched. Lean's own runtime is not instrumented (it comes
  prebuilt with the toolchain), so ASan sees our C and the parts of raylib compiled in, not
  `lean_*` internals — which is what we want. Run: `qa.sh --sanitize` over the GUI stub tests, the
  pty suite and `gui-smoke` in background instances; ASan's report goes to
  `ASAN_OPTIONS=log_path=<out>/asan` (never a crash dump, and under `crashpad_off.py`).
- **TSan** (`=thread`, cannot combine with ASan): the threads that touch shared C state are the
  Lean thread and the main thread (`ideil_gui_main.c` jobs and `g_inner`), the run queue's lock
  (`ideil_gui_runq.c`), the web event queue (`@synchronized` in `ideil_gui_webview.m`), the math
  results, the inject follower. A TSan run of `a4_live_check.sh` (live resize, the newest
  concurrency) is the most valuable single check.
- **Static checks**: `clang --analyze` and `-Wall -Wextra -Wconversion` over `c/` (each file is
  short; expect a few `size_t`/`uint32_t` warnings, e.g. `ideil_sys_write`'s `size - off` that
  underflows if `off > size` — the Lean callers never pass that, unverified for every path).
- **Guard Malloc** (`DYLD_INSERT_LIBRARIES=/usr/lib/libgmalloc.dylib`) for a one-off run of the
  GUI stub suite: no rebuild needed.

## 5. Crash recovery, resource limits and watchdogs

What exists: the terminal editor's fatal-signal handler writes the recovery copy
(`c/ideil_term.c`), both UIs write `<file>.ideil-recover` 2 s after the last dirty edit
(`UI/App/Files.lean`), the supervised engine has a watchdog and respawn (`--watch` test), external
servers are respawned after a crash, subprocesses have timeouts (git 5 s, lake 30 s, checker 30 s),
the undo history has a line budget (2 M lines), the diff an LCS cap, the regex a step budget, the
image store 64 MB / 2048 entries, the VT scrollback 2000 lines.

Gaps and proposals:

| Gap | Proposal |
|---|---|
| no cap on lines read from a child, on LSP frames, on whole-file reads (`Serve.respond`, `BlueprintAnchors` read whole files) | caps as in recommendation 1; stream large static files in chunks |
| server threads unbounded | a connection semaphore (32), per-request deadline 10 s total |
| the GUI process has no memory watchdog (long-session memory 124 → 277 MB, NIGHT-REPORT-6 (f)) | log RSS every minute in the trace; a soft limit that drops caches (math bitmaps, highlight caches, closed tabs' undo) |
| a runaway `#eval` in the embedded engine shares the editor's process | already mitigated by the supervised worker; document that the embedded engine is for trusted code only, default to supervised for opened projects |
| `.ideil-recover` files are written next to the user's files (and into the repository) | write them under `IDEIL_HOME/recover/<hash of path>` (also a privacy issue: SECURITY S-11) |
| no drill for crash recovery | a test that `kill -9`s the GUI mid-edit (background instance) and checks the recovery copy on the next launch; same for the worker and `lean --server` |
| no hang detection on the UI thread | a main-thread heartbeat: if the Lean thread has not handed a frame in 2 s while input waits, log a sample of the thread (`IDEIL_GUI_TRACE`) — the evidence for future "it froze" reports |

## Not verified

- The fuzz run is short and grammar-biased; "no panic" holds for these inputs only.
- The 20-star glob figure (≈ 7 min) is extrapolated from the measured ×4 per star, not run.
- Whether real `git` or `lean` output can exceed a few MB on one line in practice (likely only
  with hostile `#eval` output) was not tested.
- The sanitizer and libFuzzer designs were not built; whether Lake's `buildDir` override isolates
  an ASan build cleanly is unverified.
- `ideil_sys_write`'s underflow was found by reading; the callers were not all checked.
