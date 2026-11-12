/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App.Commands

/-!
# Shell loop

The loop both shells run: `applyEvents` (a tick, then the events, through `update` and
`runCmds`), `afterTick` (tell the engine about an edit, refresh the recovery copy, poll the
hooks), `drainJobs`, `tickOnce` (one iteration: read, events, jobs, the terminal panel, tick,
present) and `runWith`, which iterates it until quit. `stampClicks` counts double and triple
clicks.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- Fill in `Mouse.clicks` for a press from the previous press's time and cell. -/
def stampClicks (sh : Shell) (now : Nat) (m : Mouse) : Shell × Mouse :=
  if m.kind != .press then (sh, m) else
  let n := match sh.lastClick with
    | some (t, c, r, k) =>
      if now ≤ t + multiClickMs && c == m.col && r == m.row && k < 3 then k + 1 else 1
    | none => 1
  ({ sh with lastClick := some (now, m.col, m.row, n) }, { m with clicks := n })

/-- Feed one tick's events through the reducer and run their commands: a `.tick` with the
shell clock first, then `evs`. Stops at quit (`sh.quit`). -/
def applyEvents (hooks : Hooks) (pf : Platform) (sh : Shell) (evs : Array Event) : IO Shell := do
  let now ← IO.monoMsNow
  let mut sh := sh
  for e in #[Event.tick now] ++ evs do
    let e ← match e with
      | .mouse m =>
        let (sh', m') := stampClicks sh now m
        sh := sh'
        pure (Event.mouse m')
      | e => pure e
    match e with
    | .tick _ => pure ()
    | .resize .. => sh := { sh with prev := none, needFrame := true }
    | _ => sh := { sh with needFrame := true }
    let (st, cmds) := update sh.st e
    -- round 4 C2: a Markdown preview re-renders on the tick its debounce ends
    if e matches .tick _ && sh.st.allDocs.any (·.md.dueAt.isSome) then sh := { sh with needFrame := true }
    sh ← runCmds hooks pf { sh with st } cmds
    if sh.quit then break
    -- F (QA6-502): the window came back to the front: every tab is compared with the disk
    if e matches .focus true then sh ← checkDisk hooks sh true false
  return sh

/-- After a tick's events: tell the engine about an edit (and refresh the crash-recovery
copy), then poll the hooks, at most every `pollMs` (0 = every tick). -/
def afterTick (hooks : Hooks) (pf : Platform) (sh : Shell) (pollMs : Nat := 0) : IO Shell := do
  let mut sh := sh
  if sh.changed then
    hooks.onDocChanged sh.st
    -- what the crash handler writes if the process dies before the next save
    -- (`IDEIL_RECOVERY=off`: the test harness, which kills apps on repo fixtures)
    if sh.st.dirty && (← IO.getEnv "IDEIL_RECOVERY") != some "off" then
      unless sh.st.readOnly || sh.st.cur.untitled do pf.setRecovery (recoveryPath sh.st.doc.path).toString (diskText sh.st)
      -- WP2-P8: and the shell's own copy, `recoveryMs` after the last dirty edit
      sh := { sh with recoverDue := some ((← IO.monoMsNow) + sh.recoveryMs) }
    sh := { sh with changed := false }
  let now ← IO.monoMsNow
  sh ← syncRecovery sh now
  -- F (QA6-502): the active tab changed, or `RunDisk.pollMs` passed: compare it with the disk
  if sh.diskCheckFor != (sh.st.active, sh.st.doc.path.toString) || now ≥ sh.diskCheckAt + RunDisk.pollMs then
    sh ← checkDisk hooks sh false false
  if pollMs == 0 || now ≥ sh.lastPoll + pollMs then
    sh := { sh with lastPoll := now }
    for u in ← hooks.poll sh.st do
      sh := { sh with st := sh.st.applyEngineUpdate u, needFrame := true }
  return sh

/-- P6: the answers of the finished `Cmd.io` jobs (the shared loop's inbox). -/
def drainJobs (sh : Shell) : IO (Shell × Array Event) := do
  if sh.jobs.isEmpty then return (sh, #[])
  let mut done : Array Event := #[]
  let mut rest := #[]
  for t in sh.jobs do
    if ← IO.hasFinished t then
      match t.get with
      | .ok e => done := done.push e
      | .error _ => pure ()
    else rest := rest.push t
  return ({ sh with jobs := rest }, done)

/-- One iteration of a shell: read, `applyEvents` (input, then finished jobs), `afterTick`,
present. `none` on quit. -/
def tickOnce (hooks : Hooks) (pf : Platform) (readInput : Shell → IO (Array Event))
    (present : Shell → IO Shell) (pollMs : Nat) (sh : Shell) : IO (Option Shell) := do
  let evs ← readInput sh
  let (sh, done) ← drainJobs sh
  let (sh, termEvs) ← drainTerminal sh  -- WP3-T3: shell output, after the jobs' answers
  let sh ← applyEvents hooks pf sh (evs ++ done ++ termEvs)
  if sh.quit then
    -- WP3-T3: the shell ends with the app (SIGHUP, then SIGKILL after 100 ms)
    discard <| closeTerminal sh
    -- WP2-P8: a clean quit leaves no recovery copy behind (the user chose to quit)
    discard <| clearRecovery sh (all := true)
    return none
  let sh ← afterTick hooks pf sh pollMs
  -- P3: lex the visible rows, bracket pair, semantic overlay (the only place that lexes)
  return some (← present { sh with st := sh.st.prepareFrame })

/-- Iterate `tickOnce` until quit. A `repeat` loop, so a long session does not grow the stack. -/
def runWith (hooks : Hooks) (pf : Platform) (initial : State) (readInput : Shell → IO (Array Event))
    (present : Shell → IO Shell) (pollMs : Nat := 0) : IO Unit := do
  let mut sh : Shell := { st := initial, recentOn := true }
  repeat
    match ← tickOnce hooks pf readInput present pollMs sh with
    | some sh' => sh := sh'
    | none => break

end Ideil.UI
