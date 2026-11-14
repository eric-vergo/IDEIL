# QA pass QA-EN of round 7: the engine track (EN2, EN3, EN4, EN9; FX14's refusal)

Build: `1e100b1b` (main), in the QA worktree `IDEIL-wt-qa`: `lake build --wfail` (886 jobs) and the test and product
executables (`ideil`, `ideil-gui`, `ideil-engine`, `ideil-engine-lib`, `ideil-engine-rt`, the test mains,
`ideil-product`, `ideil-gui-product`; 1311 jobs). Date: 2026-11-13/14. Display: hidden background instances only
(Retina 2x shots taken by the app); no real input, no lock taken, no window shown.

Method: the suites of the area (`tests/engine/run.sh`, lanes alone and the whole suite; `ideil-engine-test --external`,
`--shared-runtime`, `--embedded-refusal`; `gui-smoke.sh --flow nav_external`, `--flow other_toolchain`), then scripted
hidden GUI runs (`gui-drive.sh`, `probe` / `expect`) with an outside sampler of the GUI's process tree, kills of the
GUI's own `lean --server` / `lean --worker` by pid, and the terminal UI (test and product builds) through the pty
harness. Fixtures: APFS / plain copies of `tests/fixtures/beam436` (4.36.0-rc2, lean-beam), `oldtc` (4.34.1), `oldtc48`
(4.8.0) and variants made from it that build on 4.8.0 and 4.3.0, a 4.35.0 variant, 16,005-line files on the Beam and
4.34.1 routes, an APFS copy of `/tmp/rok5`. Projects without `lean-toolchain` under the real `~/.elan` (read only) and
under scratch elan homes of links (elan never run, its proxies off PATH). Nothing was downloaded. Scripts and probe
logs: `/tmp/ideil-qa/QA-EN/scripts`, `/tmp/ideil-qa/QA-EN/logs`; downscaled shots beside them.

## Verdict

Pass with defects. One P1, two P2, four P3. The engine suite fails 4 checks on main (all from QA10-QAEN-01 and -07).

| Id | Sev | Finding |
|---|---|---|
| QA10-QAEN-01 | P1 | A killed or crashed file worker on the external engine leaves the file marked checked (✓, 0 errors) and the infoview showing the old goals; nothing recovers until an edit, a build or Restart Engine (EN4 undid QA10-EN2-02's recovery) |
| QA10-QAEN-02 | P2 | With projects on different routes in one window, the route tag, kernel item and one-time banner are the previous external project's |
| QA10-QAEN-03 | P2 | Go to Definition into the toolchain's sources opens a trust prompt for the read-only file, which eats the next key (Go Back) |
| QA10-QAEN-04 | P3 | Rename on Lean 4.3.0 says "Nothing to rename" instead of the server-lacks note |
| QA10-QAEN-05 | P3 | An elan override recorded on a parent folder by its real path (`/private/tmp/…`) is missed for a project opened as `/tmp/…` |
| QA10-QAEN-06 | P3 | The launch-failure fallback message cuts dyld's reason at 160 characters inside the path, so the reason is lost |
| QA10-QAEN-07 | P3 | Engine-suite check `pool: Back shows the first file's diagnostics again` (lane oldtclsp) fails every run; the GUI shows no restart |

## Areas

| Area | Verdict |
|---|---|
| 4.36 / lean-beam journeys (hover, definition in-project and into the toolchain, references over files, completion, quick fix and `Try exact? here`, structured goals, scratchpad, workspace symbols, outline, kernel/check items, tag, banner) | pass, except QAEN-01 and -03 |
| Plain server 4.34.1, 4.8.0, 4.3.0 (same features; scratchpad refusal; rename lacking on 4.3.0) | pass, except QAEN-01, -03, -04 |
| Breaks: server killed idle / during a check (recovers once by itself); worker killed (QAEN-01); imports that fail to build (note, no restart, requests at once; a build or Restart Engine recovers once the import builds); syntax error at the top; 16k-line files; twenty tabs; quit with requests in flight (no process left, every run) | pass except QAEN-01 |
| Projects on different routes in one window | fail (QAEN-02) |
| No `lean-toolchain`: real default (`stable` → 4.35.0, own engine), `ELAN_TOOLCHAIN`, override (own folder, parent), `lean-toolchain` above, `beta` default (→ 4.36 Beam), default / override / `ELAN_TOOLCHAIN` not installed, no default, nightly channel not installed | pass except QAEN-05; nothing starts and one message where it should |
| Shared-runtime worker: default in the test build (GUI and terminal) and the product terminal build; Lake's 14 plugins of a Rokicki blueprint chapter mapped in `ideil-engine-rt`, 0 errors | pass |
| Fallbacks (scratch elan home with a copy of 4.35.0: library missing, byte changed; a copied bin folder: engine library truncated, launcher missing): built-in engine, one message, second file and Restart Engine work | pass (QAEN-06 cosmetic) |
| Embedded engine on the chapter (FX14) | pass: refusal within 60 s, as `engine error: … (Cmd-R restarts)` |
| 4.35 unchanged | pass: every 4.35 lane of the engine suite (435 of 439 checks pass; the 4 failures are external lanes) |
| Light theme, 640 × 420 and 2400 × 1400 points | pass |

## Measurements (build `1e100b1b`, hidden instances / terminal, M2 Ultra)

| What | Value | Load |
|---|---|---|
| `elab-parity.sh --runs 3 --kind external` 16,005-line file, Beam 4.36 | IDEiL 10.26 s (9.91-10.99) vs lean server-mode 10.27 s (9.15-10.55): ratio 1.00 (pairs 1.04); user+sys 1.74x; RSS 1.02 | 5.1-8.8 (last runs above 8: to re-measure) |
| same, 4.34.1 plain | 10.59 s (10.55-10.91) vs 9.80 s (9.68-9.81): 1.08 (pairs 1.08); user+sys 1.99x; RSS 1.00 | 5.5-7.3 |
| Start-up to ✓, terminal UI, 3 runs each (timing lock) | own 4.35 1.10 s (1.09-1.11); Beam 0.68 (0.68-0.71); 4.34.1 0.71 (0.69-0.72); 4.8.0 0.70 (0.68-0.71); 4.3.0 1.09 (1.08-1.10) | 4.2-5.1 |
| Children RSS after the check, small file | own 395 MB; Beam 710; 4.34.1 724; 4.8.0 400; 4.3.0 176 | 4.2-5.1 |
| Idle CPU, hidden GUI + server + worker, 20 s | Beam 0.09 s; 4.34.1 0.09 s | 3.9-4.9 |
| Rokicki `PartialSums.lean`, open to ✓ (whole run) | shared 33 s, built-in 38 s (one run each) | 4.6-7.7, not under the lock: indicative |

## Owner's hand checks

1. Product bundle default worker and fallback message (window needed).
2. Go to Definition into Lean's sources in the installed app (QAEN-03).
3. Two projects on different toolchains in one window (QAEN-02).

## Independent re-check (QA-EN re-verification, commit 1e100b1b, QA worktree IDEIL-wt-qa)

Re-checker: a second agent, not the finder and not a builder of the code. Same build (`1e100b1b`, main): nothing
rebuilt (`lake build --no-build ideil-gui ideil-engine ideil-engine-test ideil ideil-engine-rt`: "All targets
up-to-date (1011 jobs)"). Hidden instances only (`gui-drive.sh`, `IDEIL_GUI_BACKGROUND=1`), each flow under the GUI
lock and released after it; the engine lanes alone (`ENGINE_LANE=<lane> bash tests/engine/run.sh`); a scratch HOME for
every launch (through `gui-drive.sh` / `run.sh`, or `env -i HOME=/tmp/qaen-rc-h5` for the one probe run by hand); the
worker kills by pid, only `lean --worker` descendants of the run's own `ideil-gui` (found by the run's unique work
folder). Fixtures: fresh APFS copies under `/tmp/qaen-rc-*` of `tests/fixtures/{oldtc,beam436,oldtc48}` and a variant
of `oldtc48` with `Uses.lean` (`/tmp/ideil-qa/QA-EN/recheck/fixtures-src/p48`) on 4.35.0 / 4.8.0 / 4.3.0. Nothing was
downloaded: every toolchain used is installed, elan was never run (the scratch elan home of -05 holds links to the
installed toolchains, elan's proxies off PATH), the two 4.35.0 prebuilds ran that toolchain's `lake` by full path on
projects with no dependencies. No timing rows. Load 6-9 during the runs. Evidence (small shots, logs, scripts):
`/tmp/ideil-qa/QA-EN/recheck/`.

| id | reported | my verdict | my sev | times |
|---|---|---|---|---|
| QA10-QAEN-01 | P1 | CONFIRMED | P1 | GUI 4/4 (plain mid-check 2/2, Beam goals 2/2); engine lanes beam436, oldtclsp, oldtc48 3/3 each |
| QA10-QAEN-02 | P2 | CONFIRMED | P2 | 2/2 runs; every reading on an external tab wrong (6 of 6 per run), the 3 on the 4.35 tab right |
| QA10-QAEN-03 | P2 | CONFIRMED | P2 | 2/2 (own 4.35.0 route, plain 4.8.0 route) |
| QA10-QAEN-04 | P3 | CONFIRMED | P3 | 2/2 |
| QA10-QAEN-05 | P3 | CONFIRMED | P3 | probe 1/1 (+2 controls as reported), GUI 2/2, Build Project wrote 4.35.0 oleans |
| QA10-QAEN-06 | P3 | CONFIRMED | P3 | 1/1 (+ the launcher's full stderr) |
| QA10-QAEN-07 | P3 | CONFIRMED (cause corrected) | P3 | 3/3 lane runs |

- **01** observed: `Slow2.lean` = `#eval IO.sleep 8000` / `theorem wrong_after : 1 = 2 := rfl` in an `oldtc` copy;
  the worker killed while the status read `external ⟳ L1 [v4.34.1 · Lean server]`; 0.5 s later and for the remaining
  27 s the status read `external ✓ [v4.34.1 · Lean server]`, 0 errors 0 warnings, progress idle, the false theorem
  unmarked (`k1_plain_1/rc_k1_late_small.png`). Beam: goals at 10:3 (`n : Nat / h : 0 < n / ⊢ 0 < double n`), worker
  killed, the note "The Lean v4.36.0-rc2 worker for this file stopped with a fatal error (see the file's first
  error) …" (the file has no error: 1 diagnostic, the `sorry` warning), then at 6:3 (inside `double_add`) the
  infoview kept "Tactic state 1 goal … ⊢ 0 < double n" for 20 s with no stale mark
  (`k1_beam_1/rc_k1b_after_small.png`); an edit brought the right goal back (`a b : Nat / ⊢ double (a + b) = …`).
  Lanes: `killed workers #[…]: the goal request answered none after 0 ms`, then `FAIL … recovered: checked again,
  the goal is back: idle true none` in every run (`suite/`). Also seen, same event, plain variant 2/2: the
  automatic code-actions request in flight at the kill is blamed — "Code actions is off until the engine restarts: it
  crashed the Lean v4.34.1 worker for this file" (`Nav.ask` → `crashedDuring` → `switchOffCrashed`, Nav.lean:105-127).
  Read, not run: Lean's watchdog (4.34.1 `src/lean/Lean/Server/Watchdog.lean` around line 1539) answers every
  non-zero worker exit, a signal included, with `workerCrashed` errors to pending requests plus one `fatalError`
  progress, publishes no diagnostic, and restarts the worker only on `didChange`; IDEiL's `handleProgressOf`
  (External.lean:340-352) then sets `crashed`, `busy := false`, and `goalsAt` (605), `symbols` (674), `waitIdle`
  (686) and `Nav.ask` stop at once, so `callDoc`'s `recover`/`resend` (288-302) never runs. The module docstring's
  premise (lines 45-49: "a file worker that is killed … leaves no error and no notification") does not hold.
- **02** observed (process tree: one 4.36.0-rc2 and one 4.34.1 `lean --server` beside the shared-runtime worker,
  the right ones): after Open File… on Beam's `Uses.lean`: `external ✓`, `kernel: cpp (external)`, no tag; after
  Open File… on `oldtc`'s `Outline.lean` (4.34.1): `external ✓ [v4.36.0-rc2 · lean-beam]`, `kernel: cpp (Lean
  v4.36.0-rc2)` and the lean-beam banner (`twoproj_1/rc_2p_old_first_small.png`); Ctrl-2 (Beam) after Basic.lean:
  no tag; Ctrl-3 (4.34.1) after Beam: the Beam tag; Ctrl-2 (Beam) after 4.34.1: `[v4.34.1 · Lean server]` with the
  4.34.1 banner; Ctrl-3 after Basic.lean: no tag. Each external tab shows the previously shown document's project.
  Suspected (read): `poll` step 4c (Poll.lean:576-599) runs while the switch op is still in flight (`switching`,
  line 326) and reads `br.sh.project` before `switchOp` / `openOp` set the new project's info, then sets
  `projectShown := true`, so it never reads again; the snapshot that would restore an external tab's labels is stored
  and looked up under the document's key (Ops.lean:299-308, Poll.lean:307-312), while the external member's key is
  `project:<root>`, so it is never found.
- **03** observed: on both routes F12 on `Nat` (3:16) opened `…/toolchains/…/src/lean/Init/Prelude.lean` with
  `readonly true` and the infoview "(read-only file; no engine)", and within 1.5 s the modal "Trust this folder? …
  Lean file: /Users/eric/.elan/toolchains/…" (message "Trust Prelude.lean? Its code runs when IDEiL checks it") plus
  the banner "Restricted mode: … off for Prelude.lean" (`back435/rc_back_0_small.png`). Ctrl-- was swallowed (tab
  still Prelude.lean, overlay still the dialog); after Esc (Stay restricted) Ctrl-- returned to Uses.lean 3:16. Note:
  the own 4.35.0 route needs the project built first (else "imports not built … No definition found"); the run used
  a copy built with 4.35.0's `lake`. Suspected (read): `trustDocKey` (RunTrust.lean:42-44) does not exclude read-only
  tabs, while the bridge gives them no engine (`noEngineFor`, Ops.lean:255).
- **04** observed: Lean 4.3.0 copy, cursor 3:6 on `quad`, Rename Symbol, `quadz`, Enter: "Nothing to rename" at
  0.3 s, 1.8 s and 6.8 s; the line unchanged; hover afterwards answers (`rename43/rc_rename43_small.png`). Read:
  `unavailableUpdate` (Requests.lean:132-135) keeps `empty`'s `renameEdits := some (r.id, some #[])` (line 151) beside
  the message, and RunNav.lean:365 says "Nothing to rename" over it.
- **05** observed: scratch elan home (`ovrp/elan-settings.toml`: default `stable`, override
  `"/private/tmp/qaen-rc-ovrp" = "leanprover/lean4:v4.34.1"`); `ideil-engine-test --toolchain-route
  /tmp/qaen-rc-ovrp/p` → `route own`, `origin elan elan's default`; the same with `/private/tmp/qaen-rc-ovrp/p` →
  `route plain`, `elan's override for /private/tmp/qaen-rc-ovrp`; controls: override keyed `/tmp/qaen-rc-ovrp`, or
  keyed by the project folder's real path → `plain` 4.34.1. Hidden GUI on `/tmp/qaen-rc-ovrp/p/P/Basic.lean`:
  `supervised ✓`, worker on the scratch home's 4.35.0 `lib/lean`; Build Project → "exit 0, 0 errors" and
  `.lake/build/lib/lean/P/Basic.olean` carries `4.35.0`. (A first GUI run's build failed only because my project had
  no `P.lean`; fixed and run again.) Read: `forDirIn` (ElanToolchain.lean:204-208) maps only the key equal to the
  folder's own real path, and `pickFor` (172-181) walks up the path as given, comparing keys literally. elan's own
  lookup (as rustup's) canonicalises each ancestor before the lookup: read from its design, elan not run.
- **06** observed: `/tmp/qaen-rc-rt/{bin,lib}`, the engine library cut to 4096 bytes: the message "… the shared
  runtime did not load (ideil-engine-rt: cannot load dlopen(/private/tmp/qaen-rc-rt/lib/libideil_engine.dylib,
  0x000A): tried: '/private/tmp/qaen-rc-rt/lib/libideil_engine.dylib' (segm); using IDEiL's built-in engine …"; the
  launcher run by hand prints the reason "(segment '__TEXT' load command content extends beyond end of file)"
  (`fb_loadfail/launcher-stderr.txt`). Goals at 7:3 and Restart Engine worked afterwards. In a bundle the library is
  `…/IDEiL.app/Contents/Frameworks/libideil_engine.dylib`, a longer path, so the reason would always be cut there
  (inferred from `findShared`, not run).
- **07** observed: `FAIL pool: Back shows … 52 ms / 53 ms / 62 ms #[external ⟳, external ✓ [v4.34.1 · Lean server]]
  #[2]` in 3/3 runs. Cause (shown): the condition `!labBack.any (·.contains " L")` (ExternalProbe.lean:267), meant to
  catch a progress label such as `external ⟳ L2`, is true for the plain route's tag `[v4.34.1 · Lean server]` that
  EN4 added (`Limits.routeTag`, Limits.lean:136): Lean 4.35.0 evaluates `"external ✓ [v4.34.1 · Lean
  server]".contains " L"` to `true` (`suite/contains-eval.txt`). Every other term holds by the printed detail (back,
  52-62 ms ≤ 1500, no 0 in `#[2]`); the pid term is not printed, but the same switch in a hidden GUI (`pool/`) kept
  one `lean --server` (pid 90565) and both file workers, and Back showed PoolA's 2 diagnostics with no ` L` label.
  Not FX14's `restoreDoc` (an external document's snapshot is never found, see -02) and no user-facing effect found.

Side observation, seen once and not followed up (not a verdict): in the pool run, right after the click on
`PoolB.lean` (`def tb : Nat := "b"`, a type error) the label already read `external ✓` and `probe diags` gave 0
(`pool/gui.log`); the engine probe shows PoolB does get its error later, so this is at most a transient ✓.

Owner's hand checks (re-check):
1. QAEN-03 in the installed app: open a file of a trusted project, F12 on `Nat`, then Ctrl-- at once and again a
   second later. Expected: Prelude.lean opens read-only with no "Trust Prelude.lean?" dialog and Ctrl-- returns.
2. QAEN-02 with two real projects on different toolchains in one window: switch tabs and read the status bar's tag
   and kernel item after each switch.
3. QAEN-06 in the bundle: the fallback message's wording in the toast (a test bundle with a damaged
   `Contents/Frameworks/libideil_engine.dylib`, on a copy only).
