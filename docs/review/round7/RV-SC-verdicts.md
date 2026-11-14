## RV-SC batch 1 — verifier's verdicts (EN5, EN5b, EN6, EN7, EN8, FE15, FE16, BP7, TX9 at 2afb5fbd)

Ran on `/Users/eric/Github/IDEIL-wt-qa` at `9dc814c1` (a descendant of 2afb5fbd; `git diff 2afb5fbd 9dc814c1` over
`Ideil/UI/EngineBridge*`, `Ideil/Engine/Pool.lean` and `Ideil/UI/RunTrust.lean` is empty; `Ideil/Engine/Supervised.lean`
differs only by the lost-messages diagnostic in its reader). Every run went through `/tmp/rev-rv-sc-vrun.sh`
(`scripts/crashpad-off.sh`, then `scripts/home-isolate.sh`: a fresh scratch HOME, removed afterwards, the real ELAN_HOME;
the script refuses to run unless `lake` and `lean` are the 4.35.0 toolchain's own binaries) as
`lake env lean --load-dynlib=.lake/build/lib/libideil_engine.dylib <scratch file>`. Nothing was downloaded; no build,
no GUI. B3 ran real `ideil-engine` workers (the copy's `.lake/build/bin` on PATH, `IDEIL_WORKER_RUNTIME=builtin`) and
con-leche from the toolchain, with a stand-in `lake`; `onQuit` stopped them and none was left. Scratch:
`/tmp/rev-rv-sc-vrun.sh`, `/tmp/rev-rv-sc-v-{a1,a2,b1,b2,b3}/`, `/tmp/rev-rv-sc-src/` (the reviewed sources).
Third parties: nothing to report.

| id | verdict | severity | fix |
|---|---|---|---|
| A1 | CONFIRMED (ran) | P1 | small |
| B1 | CONFIRMED (ran; respawn after a stop read) | P1 | small |
| A2 | CONFIRMED (ran the Markdown-tab case; the other-workspace case read) | P2 | small |
| A3 | REFUTED: duplicate of B1 | - | - |
| B2 | CONFIRMED (ran; the external member a stand-in) | P2 | small |
| B3 | CONFIRMED (ran, real workers) | P3 | small |

### A1 — CONFIRMED (ran), P1, small
Read: `noteText` has two callers (Ops.lean:135 `openOp`, :186 the pooled `switchOp`); the debounced update
(Poll.lean:400) and the restart's ride-along update (:368) send without recording, against `DocMember.text`'s own
docstring ("The text last handed to the engine (`openDoc` or `update`)", Types.lean:214). Step 0 (Poll.lean:315) and
`switchOp` (Ops.lean:184) compare the buffer with that value. `onDocSwitched` clears `pending` (Ops.lean:319) and
`restoreDoc` (Poll.lean:117-125) does not carry it back. `checkDisk` (App/Files.lean:440-474) reloads hidden unmodified
tabs when the window regains focus (App/Loop.lean:73-74) and calls `onDocChanged` only for the active tab (:473); a
tab switch emits no `.docChanged`. When the reload happens at the switch itself (a change made in the integrated
terminal: `afterTick` runs `checkDisk` for the new active tab before `poll`), step 0's `pending := false`
(Poll.lean:317) wipes that mark as well.
Ran (`/tmp/rev-rv-sc-v-a1/A1.lean`; A's member inserted as `openOp` leaves it; the stand-in engine reports one error
exactly when it holds the edited text). Three cases: (1) edit sent, undo and switch within the debounce, return;
(2) edit sent, tab hidden, reloaded to the opened text with no hook call, return; (3) the same with the reload at the
switch followed by `onDocChanged`. All three end with the engine log `#[update v1 "example : 1 = 2 := rfl\n\n"]`,
buffer `"example : 1 = 1 := rfl\n"`, and the bar showing 1 error with `supervised ✓`. In the reverse case (the opened
text has the error, the edit fixed it) the file is shown clean. `restoreKernel` also brings back the kernel marks of
the other text (`sameText` true).
Severity P1: the diagnostics, goals, declaration marks and an on-save check of another text are shown as the file's;
case (2) is the ordinary workflow of discarding a saved change with git while another tab is shown.
Fix: record the text after every `update` handed to a pooled engine (Poll.lean:368 and :400, inside the op after the
call), so the return compares with what the engine holds. Test: a pool test with a stand-in: edit sent, undo, switch
within the debounce, return → an update with the buffer's text; hidden-tab reload to the opened text, return → an
update; both checking that the diagnostics shown are the buffer's.

### B1 — CONFIRMED (ran), P1, small
Read: `docKey` is `realOr (absolutize p)` (Ops.lean:79-80, Config.lean:260-261), so a file that no longer exists keys
as its unresolved path. `openEngineDocs` recomputes every tab's key (Poll.lean:188-201) and `poolUpkeep` closes the
unheld members (:214) every 250 ms. `RunDisk.decide` keeps a missing file's tab (`none => .keep`, RunDisk.lean:50-58),
so the tab still counts as holding an engine. `closeMember` detaches only when `docKey` of `engineDoc` equals the key
(Ops.lean:213-214), recomputed the same unstable way. In `Supervised`: `shutdown` sets `stopped` and clears the
connection (Supervised.lean:432-441); `mutate` returns when there is no connection (:305-307); `status` then reports
busy=false, no error and no pid (:750-775), while `diagnostics` keeps the last list. `respawn` (:365-371), reached from
`openDoc` (:732), a header-changing `update` (:738-740) and `restart` (:794), never looks at `stopped`, and the
watchdog has returned (:598). `onQuit` treats the still-tagged engine as pooled (Ops.lean:380-385), so only `killAll`
reaches it.
Ran (`/tmp/rev-rv-sc-v-b1/B1.lean`; the tab names `/tmp/rev-rv-sc-v-b1/w/A.lean`, the member is keyed as `openOp` keys
it; the stand-in is modelled on the Supervised behaviour above). Member key `/private/tmp/…/A.lean`; after `rm`,
`docKey` gives `/tmp/…/A.lean`. After the upkeep: engine set true, stopped true, pool `#[]`, tag still supervised.
File restored: still no member, same engine. An edit: labels `supervised ⟳, supervised ✓`, log
`update v1 dropped (stopped)`. Restart Engine reaches the stopped engine (`restart (stopped: true)`). At quit the active
engine is treated as pooled, so `onQuit` does not shut it down. The external route (didClose for a tab still open,
Poll.lean:216-221) was read only.
Severity P1: the bar shows ✓ and the old diagnostics while no edit is checked; Restart or a header edit then runs a
worker that no lifecycle rule reaches until quit. The trigger needs a path through a symbolic link (/tmp,
/var/folders, a linked project folder) and the active file missing for about a quarter of a second (a git checkout of
a branch without it, git stash, a move).
Fix: one stable key per document, either `docKey` resolving the parent folder and appending the name when the file
itself is missing, or the key kept with the tab or member from its creation. `closeMember` should detach when the
member's engine is the active one, by a key stored with the active engine rather than recomputed. `Supervised.respawn`
(and so `openDoc` and `restart`) should refuse once `stopped` is set. Test: DocumentPool's bridge part on an
unresolved `/tmp` path: delete A.lean, poll past `upkeepMs`, restore it, edit → the member is kept and the edit reaches
a live worker (⟳, then ✓ with the new diagnostics); plus a unit check that a stopped supervised engine does not
respawn.

### A2 — CONFIRMED (ran the Markdown-tab case; the other-workspace case read), P2, small
Read: `trustRevokedMsg` (RunTrust.lean:143-164) only issues `Cmd.restartEngine`, which runs `hooks.onRestart`
(App/Commands.lean:165), which sets `restartAt := some now` (Ops.lean:361-363). With a no-engine tab active, `poll`
returns at Poll.lean:275-292, before step 1. The next `onDocSwitched` resets `restartAt := none` (Ops.lean:325) and
closes only the shown document's per-document member (:311). When step 1 does run, it closes the members whose
`state.root` equals the active file's workspace root (Poll.lean:333-336), so another Lake workspace under the same
trusted folder, and loose files (root `none`), keep theirs. FX-TR2c's default 2 also removes a parent folder's record,
which restricts every folder under it at once. `openEngineDocs.need` ignores trust, so `poolUpkeep` keeps all of them
held, and a per-project (external) member is never closed by the per-document key at :311. The docstring of
`trustRevokedMsg` ("the tab's engine and the folder's kept engines stop") and the FX-TR2c decision ("the workspace's
engines stop") both state what the code does not do. Not recorded in BUGS.md or in FX-TR2c's status.
Ran (`/tmp/rev-rv-sc-v-a2/A2.lean`; a folder with a lakefile, kept members for A.lean and C.lean, README.md active;
trust switched from off to a store with no record, then `onRestart`). `engineAllowed` is false; after 10 polls the log
is empty, both members are kept and `restartAt` is still pending. After a switch to C, `restartAt` is cleared and only
`C shutdown` is logged; A's member stays.
Severity P2: new elaboration is refused by the gate (`createEngine`, the wrapped `openDoc`/`update`/`restart`, the
worker gate). What keeps running is an elaboration already in flight in a kept worker, plus the workers' memory, until
each tab is shown or closed. That falls short of what revocation promises.
Fix: on revocation, sweep the pool from the bridge whatever the active tab is. Close every member (per-document and
per-project) whose document `engineAllowed` now refuses, for example in `onRestart`, or in `poll` before the
no-engine return when `restartAt` is set, and do not let `onDocSwitched` drop that sweep. Test: a stand-in pool with
members in two Lake workspaces under one trusted parent and a loose file, a Markdown tab active; revoke and call
`onRestart` → every member is shut down and the Markdown tab is untouched.

### A3 — REFUTED: duplicate of B1
Same root cause (`docKey` recomputed through `realPath`, falling back to the unresolved path for a missing file, and
`closeMember` detaching by the same recomputed key) and the same consequence (a stopped worker kept active, edits
dropped, ✓ shown, Restart respawning a worker outside the pool). Judged under B1.

### B2 — CONFIRMED (ran; the external member a stand-in), P2, small
Read: the external member's key is `project:<root>` (Pool.lean:52-56) and the supervised member's key is the document
(Ops.lean:166). Step 0 filters out a kept member of another kind (Poll.lean:310), `switchOp` falls through on a kind
mismatch (Ops.lean:168), `openOp` replaces only a member under the same key (Ops.lean:126-131), and nothing closes the
old kind's member. `poolUpkeep` holds and levels members by key coverage (Poll.lean:214, 222-225; Pool.lean:115-133),
so the old member stays held while the tab is open and is made active whenever the tab is shown. The kind is decided
afresh on every switch: `engineWorkspace?` and `find?` re-read `lean-toolchain` (Setup.lean:278-286,
Workspace.lean:132-160), and `guardEngine`'s line and `#eval` guards also apply to the supervised kind
(Config.lean:116-147).
Ran (`/tmp/rev-rv-sc-v-b2/B2.lean` with `IDEIL_EMBEDDED_MAX_LINES=2`; A grows from 1 to 3 lines while it has its
supervised member; the external member, which `openOp` would create here by starting a Lean server, is put under
`poolKey .external` before the return). After the return the pool holds both, `kind=supervised parked=false` and
`kind=external parked=false`; log `… ext parked false, ext openDoc 33, sup parked false`. With A hidden both are
parked; only closing A's tab logs `ext shutdown, sup shutdown`.
Severity P2: after a toolchain bump (`lake update` moving `lean-toolchain` off 4.35.0), every tab of the project keeps
a supervised worker of 1-4 GB beside Lean's server, active while shown, until the tab closes. Restart Engine reaches
only the new engine.
Fix: when a document's engine kind changes, close its member of the other kind (in `switchOp` before creating the new
engine, or in step 0), or compute `held` per (key, the kind the tab uses now). Test: a pool test with a stand-in: a
supervised member, a kind change on the switch (the lines guard) → the supervised member is shut down and gone from
the pool.

### B3 — CONFIRMED (ran, real workers), P3, small
Read: step 1b's `.restart` (Poll.lean:380-391) resets only `pending`, `version`, `switchEpoch` and `sentLines`.
`openCheckDone`, `checkWanted`, `lastCheckLabel` and `kernelLabelSent` are reset only by `onDocSwitched`
(Ops.lean:319-330) and `restoreDoc` (Poll.lean:120-125), and the automatic check runs only while `!openCheckDone`
(Poll.lean:519-523). Nothing in the bridge waits for the pending Lake check before that check: the bridge reads
`ProjectInfo.check?` only in step 1b. The restart test runs with `checker := .off` (LakeReuse.lean:303).
Ran (`/tmp/rev-rv-sc-v-b3/B3.lean`; the test's stand-in `lake` with a longer hold; the record made from A.lean with
options `{}`; B.lean is `def f (x : α) : α := x`; B's own answer is `{"autoImplicit": false}`; real `ideil-engine`
workers; the default checker). The record start gave `check: -`, `check: running`, then `check: con-leche ✓ 1 (32 ms)`
at 3.7 s. After the release: `project: engine restarted: this file's Lake options differ from its quick start's`. The
new engine shows 2 errors ("Unknown identifier `α` … the `autoImplicit` option is set to `false`") with the label
`supervised ✓`, and no check label is sent after the restart, so the bar keeps `check: con-leche ✓`; `openCheckDone`
is true and `lastCheckLabel` is the old verdict.
Severity P3: the diagnostics shown are the new engine's, and the check item shows the last check, which already
outlives edits by design. The cost is a skipped after-open check and a stale ✓ after a rare restart (the late answer
arriving after the first elaboration and its check, with other options or roots).
Fix: in that branch, reset the check bookkeeping as `onDocSwitched` does (`openCheckDone`, `checkWanted`,
`lastCheckLabel`, `kernelLabelSent`, so `check: -` is sent again). Test: LakeReuse's restart with the checker on and
the answer released after the first check: `check: -` is sent again after the restart, and a new check runs once the
new engine is idle and clean.
