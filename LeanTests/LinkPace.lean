/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Pace
import LeanTests.Support.Units

/-!
# The display link's refreshes, driven without a link (`ideil-native-test`)

The native side of the display link's pace (`c/ideil_gui_refresh.c`) is driven here through a test
object (`c/ideil_gui_refreshtest.c`) with the rules of `IdeilGui.Pace.Rules`: ticks, the waits of
frames, and the close of the window. No link and no window take part; the program's stand-in
counts the starts of a stopped link (`c/ideil_native_alone.c`). It checks:

1. the pause: the link goes on while a frame waited in the last `pause` refreshes, stops at the
   tick after them, and the next wait starts it once; another `pause` moves the stop;
2. the order of the two threads that a stop must survive: the link's thread has seen no recent
   wait and decided to stop, and a frame's wait runs before the stop is set (the hook of the test
   object runs it there). Either the tick then lets the link go on or that wait starts it again:
   never a stopped link while a frame waits;
3. the phase: a wait after a tick of the last `window` refreshes ends at that tick's time plus whole
   periods, and a wait after an older tick waits for a tick;
4. the cap: a wait for a tick that does not come ends after `capPermille` thousandths of a refresh,
   and not later than half a refresh after it (`loadBoundCheck`: a wall-time bound);
5. the close: after `ideil_gui_pace_closing` a tick stops the link without a trace, and a wait does
   not start it again.

The window's close cannot be undone, so the close is the last check.
-/

namespace LinkPaceTest

open IdeilGui LeanTests.Support

/-- Gives the rules to the refreshes (`ideil_gui_link_rules`). -/
@[extern "ideil_linktest_rules"] opaque setRules (pause window cap : UInt32) : IO Unit
/-- The uptime clock now, in ns: the clock of the ticks. -/
@[extern "ideil_linktest_now"] opaque now : IO UInt64
/-- A tick at `up` of period `p`: 2 the link goes on, 1 it stops, 0 it stops at the close. -/
@[extern "ideil_linktest_tick"] opaque tick (up p : UInt64) : IO UInt8
/-- A frame's wait without its sleep: 1 when the link was stopped and the wait starts it. -/
@[extern "ideil_linktest_want"] opaque want : IO UInt8
/-- Arms the hook: at the next tick that decides to stop, a frame's wait runs before the stop is
set. -/
@[extern "ideil_linktest_arm"] opaque arm : IO Unit
/-- What the armed wait said: 0 it did not run, 1 it did not start the link, 2 it did. -/
@[extern "ideil_linktest_between"] opaque between : IO UInt8
/-- A frame's whole wait from now with refreshes `iv` ns apart: the refresh it ended on (0: it timed
out) and its length in ns. -/
@[extern "ideil_linktest_wait"] opaque wait (iv : UInt64) : IO (Array UInt64)
/-- The close of the window (`ideil_gui_pace_closing`). -/
@[extern "ideil_linktest_close"] opaque close : IO Unit
/-- The starts of a stopped link so far (the program's stand-in for `ideil_gui_link_resume`). -/
@[extern "ideil_linktest_resumes"] opaque resumes : IO UInt32

/-- One refresh at 60 Hz, in ns. -/
def period : UInt64 := 16666667

/-- Gives `r` to the refreshes. -/
def useRules (r : Pace.Rules) : IO Unit := do
  let (p, w, c) := r.words
  setRules p w c

/-- Ticks `n` times one period apart from `up`; the answers in order. -/
def ticks (up : UInt64) (n : Nat) : IO (Array UInt8) := do
  let mut a := #[]
  for i in [0:n] do
    a := a.push (← tick (up + i.toUInt64 * period) period)
  return a

/-- Check 1: with `pause`, after a wait the link goes on for `pause` ticks and stops at the next
one; the wait after that starts it, exactly once. -/
def pauseCount (ck : String → Bool → String → IO Unit) (pause : Nat) : IO Unit := do
  useRules { pause }
  let _ ← want
  let got ← ticks (← now) (pause + 1)
  let w1 ← want
  let w2 ← want
  let ok := got == (List.replicate pause (2 : UInt8) ++ [1]).toArray && w1 == 1 && w2 == 0
  ck s!"pause {pause}: the link goes on {pause} refreshes after a wait, stops, and the next wait \
    starts it once" ok s!"ticks {got}, waits {w1} {w2}"

/-- Check 2: a frame's wait between the tick's decision to stop and its stop flag. -/
def lateWait (ck : String → Bool → String → IO Unit) : IO Unit := do
  let rules : Pace.Rules := {}
  useRules rules
  let _ ← want
  let t0 ← now
  let before ← ticks t0 rules.pause
  arm
  let stop ← tick (t0 + rules.pause.toUInt64 * period) period
  let b ← between
  ck "a wait while the tick decides to stop: the link goes on, or that wait starts it again"
    (before.all (· == 2) && b != 0 && (stop == 2 || b == 2))
    s!"ticks before {before}, the stopping tick {stop}, the wait inside it {b}"
  -- the link runs: the next wait does not start it again
  let w ← want
  ck "after it the link runs, and a wait does not start it" (stop != 2 || w == 0) s!"{stop} {w}"

/-- Check 3: the phase of a recent tick, and the wait for a tick after an old one. -/
def phase (ck : String → Bool → String → IO Unit) : IO Unit := do
  let rules : Pace.Rules := {}
  useRules rules
  let _ ← want
  let t ← now
  let up := t - period / 4
  let _ ← tick up period
  let r ← wait period
  -- the next refresh, or a later one when this thread was stopped for most of a refresh
  ck "phase: a wait a quarter refresh after a tick ends at a refresh of the tick's phase"
    (r[0]! > up && (r[0]! - up) % period == 0) s!"tick {up}, ended at {r[0]!} after {r[1]!} ns"
  let back := (rules.window.toUInt64 + 1) * period
  let t ← now
  useRules { rules with window := rules.window + 4 }
  let _ ← tick (t - back) period
  let r ← wait period
  ck s!"phase: with a window of {rules.window + 4} refreshes a tick {rules.window + 1} refreshes \
    old still gives the phase" (r[0]! > t && (r[0]! - (t - back)) % period == 0)
    s!"ended at {r[0]!}, tick {t - back}"

/-- Check 4: the cap of a wait for a tick that does not come, for the default rules and one other
cap. -/
def cap (ck : String → Bool → String → IO Unit) (capPermille : Nat) : IO Unit := do
  let rules : Pace.Rules := { capPermille }
  useRules rules
  let _ ← want
  let t ← now
  -- ticks that stop the link, the last older than the window: the wait starts the link and waits
  -- for its next tick, which does not come
  let got ← ticks (t - (rules.window + 2 + rules.pause).toUInt64 * period) (rules.pause + 1)
  let r0 ← resumes
  let r ← wait period
  let r1 ← resumes
  let capNs := period * capPermille.toUInt64 / 1000
  let ok := got.back? == some 1 && r1 == r0 + 1 && r[0]! == 0 && r[1]! ≥ capNs
  ck s!"cap {capPermille}: a wait for a tick that does not come starts the stopped link once, \
    times out, and not before the cap" ok
    s!"ticks {got}, starts {r0} to {r1}, ended at {r[0]!} after {r[1]!} ns, cap {capNs}"
  loadBoundCheck ck s!"cap {capPermille}: that wait ends within half a refresh after the cap"
    (r[1]! ≤ capNs + period / 2) s!"{r[1]!} ns, cap {capNs}"

/-- Check 5: the close. -/
def closing (ck : String → Bool → String → IO Unit) : IO Unit := do
  useRules {}
  let _ ← want
  close
  let k ← tick (← now) period
  let w ← want
  ck "close: a tick stops the link without a trace, and a wait does not start it" (k == 0 && w == 0)
    s!"tick {k}, wait {w}"

/-- The pause is at least 1: `pause := 0` gives the words of `pause := 1`. -/
def pauseFloor (ck : String → Bool → String → IO Unit) : IO Unit :=
  ck "pause 0: the words are those of pause 1"
    (({ pause := 0 } : Pace.Rules).words == ({ pause := 1 } : Pace.Rules).words)
    s!"{({ pause := 0 } : Pace.Rules).words} against {({ pause := 1 } : Pace.Rules).words}"

/-- The five checks in order (the close last), after the pause's floor. -/
def run (ck : String → Bool → String → IO Unit) : IO Unit := do
  pauseFloor ck
  pauseCount ck ({} : Pace.Rules).pause
  pauseCount ck 5
  lateWait ck
  phase ck
  cap ck ({} : Pace.Rules).capPermille
  cap ck 3000
  closing ck

end LinkPaceTest
