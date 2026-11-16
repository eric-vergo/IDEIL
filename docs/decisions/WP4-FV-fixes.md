# WP4-FV: fix pass for the real-input verification V (QA7-501..505)

Fix agent F-V, solo in the main checkout, on `8dba8a1` (V's `docs/qa/round5/VERIFY.md`,
`docs/qa/BUGS.md` section "Round 4: real-input verification (V)"). Fixes + tests: `977bd87`; docs in
the following commit. Rule: no behaviour change beyond the filed rows; every row has a regression check
(`LeanTests/SessionFolderRegressions.lean`, lib `FVR4Tests`, run by `ideil-gui-test`; `embeddedScratchGuardTests` in
`LeanTests/Engine.lean`; `tests/pty/test_fvr4.py`; `tests/pty/test_b6.py`'s embedded runaway test).

## QA7-502 (P2): the embedded engine's runaway scratch `#eval` — option (a), refuse

The brief offered (a) refuse code-running scratch commands with the embedded engine, or (b) an RSS
watchdog on the app's own process that marks the engine failed — "measure whether (b) actually stops
growth; if not, do (a)".

**Measured (b)'s best action** on the tip before the fix (TUI pty harness, `IDEIL_ENGINE=embedded`,
`/tmp/ideil-preflight-mathlib/PreflightMathlib.lean`, `ps -o rss=` every 0.27 s, own guard at 12 GB):
idle 826 MB; `#eval (List.range 100000000000).length` → 2.1, 3.5, 4.9, 6.3 GB; **Ctrl-R (engine
restart) at 1.19 s** → 8.2, 9.9, 11.5, 13.1 GB at 2.28 s (guard killed the app). A restart (or
`IO.cancel` / `cancelRec`, WP-08) cannot stop interpreted code that never polls cancellation, and Lean
has no thread kill, so a watchdog could only report while the app keeps growing until the OS kills it
(unsaved work lost). (b) does not stop growth → (a).

**Decision.** `Engine.guardEmbeddedScratch` (in `Ideil/Engine/Types.lean`) answers
`#eval is not available with the embedded engine (use the default supervised engine); #check/#print/#reduce work`
(`embeddedEvalRefusedMsg`, an error row at 0:0) without running anything when `scratchRunsCode` finds a
word starting with `#eval` (`#eval`, `#eval!`) or one of `run_cmd`, `run_elab`, `run_meta`, `#guard`
— the same in-process evaluation under other names (words split at whitespace and brackets, `--`
comments skipped; a string literal holding such a word is refused too, harmless). It wraps
`evalScratch` only where **the app** creates its embedded engine (`EngineBridge.createEngine .embedded`,
also the supervised → embedded fallback). Not changed: the engine CLI (`ideil-engine --engine embedded
--scratch`, a short-lived process; `tests/engine/run.sh` compares it with supervised), the supervised
worker (it runs the embedded engine inside the worker process, which F-2/F-3 replace), `#eval` in the
**file** with the embedded engine (WP-08's guard, unchanged). `IDEIL_SCRATCH_RSS_MB` stays
supervised-only.

Tests: engine unit (`QA7-502: …` ×5: the word rule, a runaway refused in < 500 ms, the message,
`#check`/`#reduce` still answer, the CLI's embedded engine keeps `#eval`); gui unit (the guard does not
call the evaluator); pty `test_b6.test_runaway_eval_refused_embedded_then_restart` (refusal row, RSS
414192 → 414480 kB two seconds later, `#check`, Ctrl-R, `#reduce 2+2` → `✓ 4`). B6's `#eval` pty test
and the `scratchpad_mouse` GUI script now run on the supervised engine (the default; their `#eval` rows
are the B6 behaviour that remains). Real check (same harness, after the fix): 826 → 827 MB for 6 s, row
`✗ #eval is not available with the embedded engine …`, `embedded ✓`.

## QA7-501 (P3): one session per folder, whatever its spelling

`Session.canonical root` = `IO.FS.realPath root` (or `root` as given when that fails); `fileFor` keys the
file on it, and `loadFrom` accepts a file whose `root =` line is another spelling of the same folder
(`canonical` of both equal). `sess.root` is still written as given. `IO.FS.realPath` is not in the
`Ideil.Rt.IO` shim (as for `EngineBridge`, `Types`, `Blueprint`): PURITY ledger row
`Ideil/Project/Session.lean | 1`. **Migrate nothing:** a session written before this under a
non-canonical spelling (`/tmp/rok4`, V's `5c52bdbb708bb648`) keeps its file, keyed on that spelling, and
is no longer found (it was the empty one in V's case; a symlinked project loses its pre-FV session once).
Tests: gui unit (`/tmp` and `/private/tmp`, a symlink and its target → one key; save under the link,
load under the target), W2 / F-1 tests write their fixture file under the canonical key (macOS temp dirs
are `/var/folders` → `/private/var/folders`), pty `test_fvr4` (A + B opened under `/tmp/…`, Ctrl-Q,
relaunch on `/private/tmp/…/A.lean`: both tabs; still one session file).

## QA7-503 (P3): middle-click on the unfocused group's tab — not reproduced

The middle press is already routed through C4's path: `tabStripMouse` declines (the cell is on
`tabBar2`), `splitMouse`'s press arm reaches `| _ => if other then refocus ()` for any button, which
focuses the other group and re-dispatches once, where `tabStripMouse` closes the tab. Checked three
ways on this tip: the reducer (three tabs in G1, and V's case with one tab per group: the split
joins), the real GUI with scripted events (`gui-drive.sh`, a, b; b moved to the side; middle press on
G1's a: closed, split joined), and **real input** on `dist/IDEIL.app` (Quartz other-mouse button 2 via
a scratch JXA helper, G2 focused, middle-click on G1's `b.lean`: closed, G1 focused). One cell does not
work: the first cell of G1's strip is also the sidebar border's hit cell (`Layout.hit` prefers
`sidebarBorder`), which my first unit attempt hit; a middle press there does nothing, as a left press
there starts a sidebar drag (by design, M2/U9). No code change; the checks pin the behaviour (left in
BUGS as "not reproduced" like F-3's QA7-310). V's miss is unexplained (possibly the strip's edge cell,
or a frame in which the press and release fell between two polls).

## QA7-504 (P3, tooling): `mac-menu-check.sh`'s sidebar step

The step removes stale `sidebar-{before,after}.png` first; after the menu click it checks each shot
with `[ -s ]`. A missing or empty shot prints `sidebar: SKIP (menu click ok, but no window shot: <files>
missing or empty; grant Screen Recording to prove the change)` and does not fail the run (the script
must pass on a machine without Screen Recording, as `qa`'s acceptance requires); two real shots still
`cmp` to PASS / FAIL; a failed menu click is still FAIL. **Decision: SKIP, not FAIL**, because the
missing permission is the machine's, not the app's; the output says which file is missing. Run on this
machine: `sidebar: SKIP (… /tmp/ideil-menu-shots/sidebar-before.png, …-after.png missing or empty …)`,
`mac-menu-check: PASS`.

## QA7-505 (P3): the status bar's file label slot

**Decision: pin the file label's width per layout** (the brief's first option) in the chrome bar
(`prefs.chrome.statusItems`, the GUI's clickable items). `View.chromeNameSlot` decides the label once
per frame from a reference bar: every right item dropped and the engine label (without its
`(pid N) rss=NM` tail) padded to `chromeEngineReserve` = 36 cells (`external ◦ L1 [v4.34.1]
(updating…)` is 35). The slot = the name as `statusPlain` shows it on that bar, truncated with `…` from
the left by the usual `shortenPath`, plus whether the tab counter `[i/n]` is kept (the counter flipped
too once the name stopped absorbing the change). `statusChrome` passes the slot to `statusPlain`
(`slot?`) and drops right items (Spaces, UTF-8, LF, `{} Lean 4`) to fit, as before; only when nothing
fits with the slot does it fall back to the pre-FV rule (a label longer than the reserve). So the
label, the counter, `Ln …` and the engine label's start do not move as the engine text changes; the
items after the engine label still move with its own length (unavoidable without a fixed engine slot).
Consequence: at widths where the long label used to fit only in the short-engine frames, it is now
always shortened (120 columns: `…/Defs.lean` in every frame; 140 / 160: `RokickiConstant/Defs.lean`).
The plain (terminal) bar is unchanged (its rule is QA1-08's; its items are clickable since M2 but not
filed). Not addressed: a change in the kernel / check label lengths can still move the slot (they are
part of the reference). Tests: gui unit at 120 / 140 / 160 columns with `external ✓`, `external ◦ L1
[v4.34.1]` and `… (updating…)`: one label spelling per width, the hit table identical up to the engine
item's first `| external ✓ |` cells, those cells `.engine` in every frame.
