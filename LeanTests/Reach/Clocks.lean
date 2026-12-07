/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Reach.ClockPlants
import LeanTests.Reach.Graph

/-!
# The clock rule on the built environment

`lake exe ideil-reach clocks` checks the test modules as the compiler sees them. It imports the
environment that `lake build` wrote for each test program (and for the test modules that no
program imports), and it reads every constant that a module of `LeanTests` declares, other than
the support module of measured times (`LeanTests.Support.Timing`). A constant is a declaration
written in the source or one that the elaborator made from it: a `where` helper, a matcher, the
unsafe twin of a `partial def`, a declaration made by a macro, by an `elab` or by a command that
elaborates text held in a string. Each is the same reference in the environment, so no spelling
hides one.

The rule has five groups. Each finding names the declaration in the source that holds the
constant (`World.owners`).

* **private**: a constant refers to a private constant of the support module
  (`_private.LeanTests.Support.Timing.0.…`): the maps between a measured time and its number.
* **native**: a constant is `unsafe`, carries `@[implemented_by]`, `@[extern]` or `@[csimp]`
  data, or refers to one of `nativeEscapes` (`unsafeCast`, `ptrAddrUnsafe`, `lcProof`, the unsafe
  runs of `IO`, the evaluators of `Lean`). Such code can read any value past its type. A module
  that `scripts/native-allow.txt` names may hold it, but then no constant of that module refers to
  a constant whose type names a measured time (`measuredTypes`).
* **instance**: a constant whose type is an instance of a class for `Span`, `Stamp`, `SpanText`
  or `Note` (a local instance too).
* **clock**: a constant refers to a clock source (`ClockSources`), and the declaration that
  holds it has no row in `scripts/clock-allow.txt`.
* **timer**: a constant refers to a sleep or a timer of the toolchain (`IO.sleep` and the like),
  and the declaration that holds it has no row in `scripts/clock-allow.txt`. A sleep that runs
  beside other work (a task) is a clock without a clock read: a flag that the sleeping task sets
  tells whether the work took longer.

A row of `clock-allow.txt` that names no declaration with a clock or a timer is stale, and the
check fails on it; so does a row of `native-allow.txt` that names no module of `LeanTests`.

## The clock sources

`ClockSources.of` finds them in the environment; no name is written by hand except the C symbols
below.

* The toolchain's C functions that read a clock and give the reading back, by their symbols
  (`runtimeClockSymbols`), and the Lean constants bound to them (`@[extern]`). The list was made
  from the toolchain's own runtime: `objdump -d -r` of `lib/lean/libleanrt.a`,
  `lib/lean/libleancpp.a` and `lib/libuv.a`, the call graph read from the branch relocations, and
  every exported `lean_` function that calls a clock of the system (`clock_gettime`,
  `mach_absolute_time`, `gettimeofday`, `std::chrono` `now`, `uv_hrtime`, `uv_uptime`,
  `getrusage`, `stat`) directly or through one helper, each read and kept when the reading is
  given back to Lean code (the monotonic clock, the wall clock, the run's heartbeats, the
  file times, the time of an action written to standard error, the CPU times). The functions that
  use a clock only to bound a wait of their own (`lean_task_get`, `lean_io_wait`) give no reading
  and are not sources. `selftest` requires each symbol to be bound by a constant of the toolchain.
* The fields of a structure of the toolchain whose type is a file time (`IO.FS.SystemTime`):
  `IO.FS.Metadata.accessed` and `modified`.
* Every constant of the toolchain whose last name component starts with `now` and from which a
  source above is reachable (`Std.Time.Timestamp.now`, `Std.Time.PlainDateTime.now` and the like).
* IDEiL's own clocks: the constants bound to the C symbols of `c/` that read a clock
  (`ideilClockSymbols`), and, to a fixed point, every constant outside the toolchain and outside
  `LeanTests` whose value refers to a source and that gives back a reading (`givesReading`: a
  number or a time, under a monad): `Ideil.Rt.IO.monoMs`, `Recovery.nowSeconds`, the script
  driver's default `now` (which a call that leaves it out takes) and the like.

The sleeps and timers (`timerSymbols`, and the constants of the toolchain from which one is
reachable and whose last name component is `sleep`) are a group of their own.

## What it does not see

* What another program does: a test that starts a process (a shell, `date`, the product, `lean`)
  gets whatever that process prints, a time too; and the time of a whole process measured from
  outside it. `scripts/retry_rule.py` refuses the one exact form `cmd := "date"`.
* What a test reads back from a file it wrote, its own output or a log: the text of a `Note` goes
  to standard output (`say`) and to a check's detail, and a test that reads its own log reads
  them.
* A count kept by the test itself: how often its wait's condition was asked, how many times a
  loop ran. A loop that counts its own sleeps holds a reference to `IO.sleep` and needs a row.
* What a polymorphic function outside `LeanTests` does with a value: a function of IDEiL or of a
  package that is safe in its type and compiled from unsafe code could read a carrier. The
  toolchain's safe functions are parametric; the native code of IDEiL is the reach gate's
  (`LeanTests/Reach.lean`, the `implemented_by` and `extern` inventory).
* A wait of the support module (`waitUntil`) used as a timer: the work in a task, the wait, then
  the state read. That is the documented form of a wait for a state; a slow machine makes it
  fail as an ordinary check, which is never retried.
-/

open Lean

namespace LeanTests.Reach.Clocks

/-- The support module of measured times: its constants are not checked. -/
def supportModule : Name := `LeanTests.Support.Timing

/-- The prefix of every private constant of the support module. -/
def supportPrivate : Name := Name.mkNum (`_private ++ supportModule) 0

/-- The four types of a measured time and what is made from it. -/
def measuredTypes : Array Name :=
  #[`LeanTests.Support.Span, `LeanTests.Support.Stamp, `LeanTests.Support.SpanText,
    `LeanTests.Support.Note]

/-- The constants through which code reads a value past its type, or evaluates code it holds: a
reference to one is a **native** finding outside the modules of `native-allow.txt`. -/
def nativeEscapes : Array Name :=
  #[`unsafeCast, `ptrAddrUnsafe, `lcProof, `unsafeIO, `unsafeBaseIO, `unsafeEIO]

/-- The last name components of the evaluators of `Lean` (`Lean.Environment.evalConst`,
`Lean.Meta.evalExpr` and the like): each constant of the toolchain under `Lean` with one of these
names is a native escape too. -/
def evaluatorNames : Array String :=
  #["evalConst", "evalConstCheck", "evalExpr", "evalExpr'", "evalDecl", "evalTerm"]

/-- The C symbols of the toolchain's runtime that read a clock and give the reading back to Lean
code, each with what it reads (how the list was made: the module doc). -/
def runtimeClockSymbols : Array (String × String) :=
  #[("lean_io_mono_ms_now", "the monotonic clock, in milliseconds"),
    ("lean_io_mono_nanos_now", "the monotonic clock, in nanoseconds"),
    ("lean_get_current_time", "the wall clock (Std.Time)"),
    ("lean_io_get_num_heartbeats", "the heartbeats of the run so far (a measure of work done)"),
    ("lean_io_timeit", "the time of an action, written to standard error"),
    ("lean_uv_hrtime", "libuv's high-resolution clock"),
    ("lean_uv_uptime", "the time since the machine started"),
    ("lean_uv_getrusage", "the CPU times of the process")]

/-- The C symbols of the toolchain's runtime that sleep or run a timer. -/
def timerSymbols : Array (String × String) :=
  #[("lean_dbg_sleep", "a sleep (IO.sleep)"),
    ("lean_uv_timer_mk", "a libuv timer"),
    ("lean_uv_timer_next", "a libuv timer"),
    ("lean_uv_timer_reset", "a libuv timer")]

/-- The C symbols of `c/` that read a clock and give the reading back to Lean code, each with what
it reads. -/
def ideilClockSymbols : Array (String × String) :=
  #[("ideil_sys_mono_ns", "the monotonic clock (c/ideil_sys.c)"),
    ("ideil_proc_start_us", "when a process started (c/ideil_recdir.c)")]

/-- The clock sources and the timers of an environment (see the module doc), each with the
reason it is one. -/
structure ClockSources where
  /-- The clock sources. -/
  clocks : Std.HashMap Name String := {}
  /-- The sleeps and timers. -/
  timers : Std.HashMap Name String := {}
  /-- The evaluators found by name (`evaluatorNames`). -/
  evaluators : Array Name := #[]
  /-- The symbols of the three lists that no constant of the environment binds. -/
  unbound : Array String := #[]

/-- The constants of `w` bound (`@[extern]`) to one of `syms`, each with the symbol's reason, and
the symbols no constant binds. -/
def boundTo (w : World) (syms : Array (String × String)) : Std.HashMap Name String × Array String :=
  Id.run do
  let mut out : Std.HashMap Name String := {}
  for (n, _) in w.externs do
    if let some s := w.externOf n then
      if let some (_, why) := syms.find? (·.1 == s) then out := out.insert n s!"{s}: {why}"
  let bound := out.toArray.map fun (_, r) => (r.splitOn ":").headD ""
  return (out, (syms.map (·.1)).filter (!bound.contains ·))

/-- The types a clock's reading is given back as: numbers and the toolchain's times. -/
def readingTypes : Array Name :=
  #[`Nat, `Int, `UInt64, `Float, `IO.FS.SystemTime, `Std.Time.Timestamp,
    `Std.Time.PlainDateTime, `Std.Time.Duration]

/-- Whether a constant of type `ty` gives back a reading (`readingTypes`): its result, after its
parameters and under a monad (`IO`, `BaseIO`, `EIO` and the like: the last argument of the result's
application), is one of them. -/
def givesReading (ty : Expr) : Bool :=
  let body := ty.getForallBody
  let res := if body.getAppNumArgs > 0 && !readingTypes.any body.isConstOf then
    body.getAppArgs.back! else body
  readingTypes.any res.isConstOf

/-- Whether the module `m` is a test module: a module of `LeanTests`, or one of `extra` (the
planted modules of `selftest`). -/
def isTest (extra : Array Name) (m : Name) : Bool := (`LeanTests).isPrefixOf m || extra.contains m

/-- The clock sources and the timers of `w` (the module doc). -/
def ClockSources.of (w : World) (users : Std.HashMap Name (Array Name))
    (extra : Array Name := #[]) : ClockSources := Id.run do
  let (rt, rtMiss) := boundTo w runtimeClockSymbols
  let (own, ownMiss) := boundTo w ideilClockSymbols
  let (tm, tmMiss) := boundTo w timerSymbols
  let mut clocks := rt
  -- the fields whose type is a file time
  for (n, ci) in w.env.constants.map₁ do
    if w.isSubject n then continue
    if let some v := ci.value? then
      if ci.type.getForallBody.isConstOf `IO.FS.SystemTime && v.getLambdaBody.isProj then
        clocks := clocks.insert n "a file time"
  -- the toolchain's `now` functions from which a source is reachable
  let reached := World.reach users (clocks.toArray.map (·.1)) fun _ => false
  for (n, via) in reached do
    if !w.isSubject n && (n.components.getLast?.map (·.toString.startsWith "now")).getD false then
      unless clocks.contains n do clocks := clocks.insert n s!"reaches {via}"
  -- IDEiL's own clocks, and the constants outside the toolchain and the tests that refer to one
  for (n, why) in own do clocks := clocks.insert n why
  -- (to a fixed point: a wrapper of a wrapper)
  let mut more := true
  while more do
    more := false
    for (n, ci) in w.env.constants.map₁ do
      unless w.isSubject n && !isTest extra (w.moduleOf n) && !clocks.contains n &&
          givesReading ci.type do continue
      if ci matches .thmInfo _ then continue
      if let some s := (w.uses ci).find? clocks.contains then
        clocks := clocks.insert n s!"refers to {privateToUserName s}"
        more := true
  -- the sleeps: the timers' constants and the toolchain's `sleep` functions that reach one
  let mut timers := tm
  for (n, via) in World.reach users (tm.toArray.map (·.1)) (fun _ => false) do
    if !w.isSubject n && (n.components.getLast?.map (·.toString == "sleep")).getD false then
      unless timers.contains n do timers := timers.insert n s!"reaches {via}"
  let evaluators := (w.env.constants.map₁.toArray.map (·.1)).filter fun n =>
    !w.isSubject n && (`Lean).isPrefixOf n &&
      (n.components.getLast?.map (evaluatorNames.contains ·.toString)).getD false
  return { clocks, timers, evaluators, unbound := rtMiss ++ ownMiss ++ tmMiss }

/-- The classes of `w` (the names of every class declared in an imported module). -/
def classesOf (w : World) : Std.HashSet Name := Id.run do
  let mut out : Std.HashSet Name := {}
  for i in [0:w.env.header.moduleNames.size] do
    for e in classExtension.getModuleEntries w.env i do out := out.insert e.name
  return out

/-- Whether `e` names one of the measured types. -/
def mentionsMeasured (e : Expr) : Bool := e.getUsedConstants.any measuredTypes.contains

/-- Whether `n` (its constant `ci`) is the run-time form of the constructor index that Lean makes
for an inductive type `I` of the same module: `I.ctorIdx._impl`, unsafe, whose value is the object
tag of its argument (`fun x => getObjTagNat x`) and refers to nothing else than `getObjTagNat` and
`I`. Its argument is a value of `I`, never a measured time. -/
def ctorIdxImpl (w : World) (n : Name) (ci : ConstantInfo) : Bool :=
  match n with
  | .str (.str i "ctorIdx") "_impl" =>
    (w.env.find? i).any (· matches .inductInfo _) && w.moduleOf i == w.moduleOf n &&
      (ci.value?.any fun v =>
        v.getLambdaBody.getAppFn.isConstOf `getObjTagNat &&
          v.getUsedConstants.all fun c => c == `getObjTagNat || c == i)
  | _ => false

/-- One finding: the rule group, the module, the declaration that holds the constant (its name as
written), the constant, and what it refers to or is. -/
structure Finding where
  /-- `private`, `native`, `instance`, `clock` or `timer`. -/
  rule : String
  /-- The module that declares the constant. -/
  module : Name
  /-- The declaration of the source that holds the constant. -/
  decl : Name
  /-- The constant itself. -/
  const : Name
  /-- What it refers to or is. -/
  what : String

/-- The finding as one tab-separated line. -/
def Finding.line (f : Finding) : String :=
  s!"C\t{f.rule}\t{f.module}\t{f.decl}\t{(privateToUserName f.const).eraseMacroScopes}\t{f.what}"

/-- The findings of every constant that a module of `LeanTests` other than the support module
declares in `w`: the five rule groups of the module doc, before the allow-lists are read. The
**native** group's second half (a listed module that names a measured time) is found by
`measuredRefs`. -/
def findings (w : World) (src : ClockSources) (extra : Array Name := #[]) : Array Finding :=
  Id.run do
  let own := w.owners
  let classes := classesOf w
  let mut out := #[]
  -- the `@[csimp]` replacements a test module declares (the replaced constant may be anywhere)
  for i in [0:w.env.header.moduleNames.size] do
    let m := w.env.header.moduleNames[i]!
    unless isTest extra m && m != supportModule do continue
    for e in Compiler.CSimp.ext.ext.getModuleEntries w.env i do
      let e := match e with | .global e | .scoped _ e => e
      let decl := (privateToUserName (own.getD e.thmName e.thmName)).eraseMacroScopes
      let what := s!"replaces {e.fromDeclName} by {e.toDeclName} when compiled (csimp)"
      out := out.push { rule := "native", module := m, decl, const := e.thmName, what }
  for (n, ci) in w.env.constants.map₁ do
    let m := w.moduleOf n
    unless isTest extra m && m != supportModule do continue
    let decl := (privateToUserName (own.getD n n)).eraseMacroScopes
    let add := fun (out : Array Finding) (rule what : String) =>
      out.push { rule, module := m, decl, const := n, what }
    let uses := w.uses ci
    for u in uses do
      if supportPrivate.isPrefixOf u then
        out := add out "private" s!"refers to {privateToUserName u} (private to {supportModule})"
    if ci.isUnsafe && !ctorIdxImpl w n ci then out := add out "native" "is unsafe"
    if let some t := w.implBy[n]? then
      unless t == n ++ `_impl && ctorIdxImpl w t ((w.env.find? t).getD ci) do
        out := add out "native" s!"is implemented by {privateToUserName t}"
    if let some s := w.externOf n then out := add out "native" s!"is bound to C ({s})"
    if w.externs.contains n && (w.externOf n).isNone then out := add out "native" "is extern"
    for u in uses do
      if nativeEscapes.contains u || src.evaluators.contains u then
        out := add out "native" s!"refers to {u}"
    let body := ci.type.getForallBody
    if let .const cls _ := body.getAppFn then
      if classes.contains cls && body.getAppArgs.any mentionsMeasured then
        out := add out "instance" s!"is an instance of {cls} for a measured type"
    for u in uses do
      if let some why := src.clocks[u]? then
        out := add out "clock" s!"refers to {privateToUserName u} ({why})"
      if let some why := src.timers[u]? then
        out := add out "timer" s!"refers to {privateToUserName u} ({why})"
  return out

/-- The constants of the modules of `LeanTests` other than the support module that refer to a
constant whose type names a measured type (or whose own type names one), as `M <module>
<constant>` lines: a module of `native-allow.txt` may have none. -/
def measuredRefs (w : World) (extra : Array Name := #[]) : Array String := Id.run do
  let own := w.owners
  let mut out := #[]
  for (n, ci) in w.env.constants.map₁ do
    let m := w.moduleOf n
    unless isTest extra m && m != supportModule do continue
    let names := (w.uses ci).filter fun u =>
      measuredTypes.contains u || ((w.env.find? u).map (mentionsMeasured ·.type)).getD false
    if mentionsMeasured ci.type || !names.isEmpty then
      let decl := (privateToUserName (own.getD n n)).eraseMacroScopes
      out := out.push s!"M\t{m}\t{decl}\t{(names.map privateToUserName).toList.take 4}"
  return out

/-- The lines a child process prints for one environment: the findings, the measured references,
the modules of `LeanTests` it holds (`G <module>`), the clock sources and timers
(`S clock|timer <name> <why>`) and the unbound symbols (`U <symbol>`). -/
def lines (w : World) (extra : Array Name := #[]) : Array String :=
  let src := ClockSources.of w w.users extra
  (findings w src extra).map (·.line) ++ measuredRefs w extra ++
    ((w.env.header.moduleNames.filter (isTest extra ·)).map (s!"G\t{·}")) ++
    (src.clocks.toArray.map fun (n, why) => s!"S\tclock\t{privateToUserName n}\t{why}") ++
    (src.timers.toArray.map fun (n, why) => s!"S\ttimer\t{privateToUserName n}\t{why}") ++
    (src.evaluators.map (s!"S\teval\t{·}\t")) ++ src.unbound.map (s!"U\t{·}")

/-- The file of the module `m` (`LeanTests.Unit` is `LeanTests/Unit.lean`). -/
def fileOf (m : Name) : String := "/".intercalate (m.components.map (·.toString)) ++ ".lean"

/-- The rows of `scripts/clock-allow.txt` (`<file>\t<declaration>\t<reason>`; `#` comments and blank
lines skipped), and the rows that are not of that form or are given twice. -/
def readClockAllow (text : String) : Std.HashMap (String × String) String × Array String :=
  Id.run do
  let mut rows : Std.HashMap (String × String) String := {}
  let mut bad := #[]
  for l in text.splitOn "\n" do
    if l.trimAscii.isEmpty || l.startsWith "#" then continue
    match l.splitOn "\t" with
    | [f, d, why] =>
      if why.trimAscii.isEmpty then bad := bad.push s!"clock-allow.txt: a row without a reason: {l}"
      else if rows.contains (f, d) then bad := bad.push s!"clock-allow.txt: a row given twice: {l}"
      else rows := rows.insert (f, d) why
    | _ => bad := bad.push s!"clock-allow.txt: want <file>\t<declaration>\t<reason>: {l}"
  return (rows, bad)

/-- The rows of `scripts/native-allow.txt` (`<file>\t<reason>`), and the rows that are not of that
form or are given twice. -/
def readNativeAllow (text : String) : Std.HashMap String String × Array String := Id.run do
  let mut rows : Std.HashMap String String := {}
  let mut bad := #[]
  for l in text.splitOn "\n" do
    if l.trimAscii.isEmpty || l.startsWith "#" then continue
    match l.splitOn "\t" with
    | [f, why] =>
      if why.trimAscii.isEmpty then
        bad := bad.push s!"native-allow.txt: a row without a reason: {l}"
      else if rows.contains f then bad := bad.push s!"native-allow.txt: a file given twice: {l}"
      else rows := rows.insert f why
    | _ => bad := bad.push s!"native-allow.txt: want <file>\t<reason>: {l}"
  return (rows, bad)

/-- The problems of the merged lines `ls` of every environment (`lines`) against the allow-lists
`clock` and `native`, with the test modules that the source holds (`modules`; empty: not checked):

* every **private** and **instance** finding;
* a **native** finding in a module that `native` does not name, and a constant of a module it
  names that refers to a measured type;
* a **clock** or **timer** finding whose declaration (its file and name) `clock` does not name;
* a row of `clock` that names no declaration with a clock or a timer finding, a row of `native`
  whose module has no native finding (stale rows);
* a test module of the source that no environment held (not built, or not checked).

Returns the problems and the numbers of findings per group. -/
def problems (ls : Array String) (clock : Std.HashMap (String × String) String)
    (native : Std.HashMap String String) (modules : Array Name) :
    Array String × Std.HashMap String Nat := Id.run do
  let mut out := #[]
  let mut counts : Std.HashMap String Nat := {}
  let mut usedClock : Std.HashSet (String × String) := {}
  let mut usedNative : Std.HashSet String := {}
  let mut held : Std.HashSet Name := {}
  for l in ls do
    match l.splitOn "\t" with
    | ["C", rule, m, decl, c, what] =>
      counts := counts.insert rule (counts.getD rule 0 + 1)
      let f := fileOf m.toName
      let at_ := s!"{f}: {decl}" ++ (if c != decl then s!" ({c})" else "")
      match rule with
      | "native" =>
        if native.contains f then usedNative := usedNative.insert f
        else out := out.push s!"native: {at_} {what}: code that can read a value past its \
          type (a row in scripts/native-allow.txt names the module, which then names no \
          measured time)"
      | "clock" | "timer" =>
        if clock.contains (f, decl) then usedClock := usedClock.insert (f, decl)
        else out := out.push s!"{rule}: {at_} {what}: a {rule} outside the support module \
          (wait with waitUntil, measure through LeanTests.Support.Timing, or a row in \
          scripts/clock-allow.txt)"
      | _ => out := out.push s!"{rule}: {at_} {what}"
    | ["M", m, c, names] =>
      if native.contains (fileOf m.toName) then
        out := out.push s!"native: {fileOf m.toName}: {c} names a measured time {names} in a \
          module of scripts/native-allow.txt"
    | ["G", m] => held := held.insert m.toName
    | _ => pure ()
  for (k, _) in clock do
    unless usedClock.contains k do
      out := out.push s!"scripts/clock-allow.txt: {k.1} {k.2} has no clock and no timer \
        (a stale row)"
  for (f, _) in native do
    unless usedNative.contains f do
      out := out.push s!"scripts/native-allow.txt: {f} holds no native code (a stale row)"
  for m in modules do
    unless held.contains m do
      out := out.push s!"{fileOf m}: a test module that no environment checked (build \
        LeanTests first)"
  return (out.qsort (· < ·), counts)

/-- The test programs' roots: each module of `LeanTests` whose source declares `main` at the top
level (`files`, relative paths, with their text). -/
def rootsOf (files : Array (String × String)) : Array Name :=
  (files.filter fun (_, t) => (t.splitOn "\n").any fun l =>
    l.startsWith "def main " || l.startsWith "unsafe def main " ||
      l.startsWith "partial def main ").map (moduleOfFile ·.1)

/-- Runs this program on the modules `mods` (`--clocks-group`) and returns its lines. -/
def runGroup (mods : Array Name) : IO (Except String (Array String)) := do
  let out ← IO.Process.output
    { cmd := (← IO.appPath).toString, args := #["--clocks-group"] ++ mods.map (·.toString) }
  if out.exitCode != 0 then
    return .error s!"{mods[0]!}…: exit {out.exitCode}: {out.stderr.takeEnd 600}"
  return .ok ((out.stdout.splitOn "\n").toArray.filter (· != ""))

/-- `clocks`: the clock rule on the built environment of every test module. Each test program's
root is imported in a process of its own (each declares `main`), then the test modules that no
root imports, together. Prints each problem and the verdict; 0 when there is none. -/
def check : IO UInt32 := do
  let files : Array (String × String) ←
    (← leanFilesIn "LeanTests").mapM fun (f : String) => return (f, ← IO.FS.readFile ⟨f⟩)
  let modules := files.map (moduleOfFile ·.1)
  let unbuilt ← files.filterM fun (f, _) => do
    return !(← ((System.FilePath.mk ".lake/build/lib/lean" / f).withExtension "olean").pathExists)
  unless unbuilt.isEmpty do
    for (f, _) in unbuilt do IO.println s!"{f}: not built (build LeanTests first)"
    IO.println "ideil-reach: clocks FAIL (modules not built)"
    return 1
  let roots := rootsOf files
  let tasks ← roots.mapM fun r => IO.asTask (runGroup #[r])
  let mut ls : Array String := #[]
  let mut errs := #[]
  for t in tasks do
    match t.get with
    | .ok (.ok l) => ls := ls ++ l
    | .ok (.error e) => errs := errs.push e
    | .error e => errs := errs.push (toString e)
  let held : Std.HashSet Name := ls.foldl (fun h l => match l.splitOn "\t" with
    | ["G", m] => h.insert m.toName
    | _ => h) {}
  let rest := modules.filter (!held.contains ·)
  unless rest.isEmpty do
    match ← runGroup rest with
    | .ok l => ls := ls ++ l
    | .error e => errs := errs.push e
  let (clock, badClock) := readClockAllow (← IO.FS.readFile "scripts/clock-allow.txt")
  let (native, badNative) := readNativeAllow (← IO.FS.readFile "scripts/native-allow.txt")
  let uniq := (ls.foldl (fun (s : Std.HashSet String) l => s.insert l) {}).toArray
  let (ps, counts) := problems uniq clock native modules
  let all := errs ++ badClock ++ badNative ++ ps
  for p in all do IO.println p
  let per := ["private", "native", "instance", "clock", "timer"].map fun r =>
    s!"{r} {counts.getD r 0}"
  let verdict := if all.isEmpty then "PASS" else s!"FAIL ({all.size} problem(s))"
  IO.println s!"ideil-reach: clocks {verdict} \
    ({modules.size} test modules in {roots.size + (if rest.isEmpty then 0 else 1)} environments; \
    findings: {", ".intercalate per}; {clock.size} rows of clock-allow.txt, {native.size} of \
    native-allow.txt)"
  return if all.isEmpty then 0 else 1

/-- `clocks-selftest`: each plant of `ClockPlants.modules` compiled into a scratch folder against
the built tree, as a module of its own, and the modules imported as one environment whose test
modules they are. Every finding of `ClockPlants.expected` must be reported, the control module
must give no other, and every symbol of `runtimeClockSymbols`, `timerSymbols` and
`ideilClockSymbols` must be bound by a constant of that environment (which imports the toolchain's
`Std.Time` and libuv modules). 0 when all hold. -/
def selftest : IO UInt32 := do
  let sysroot ← findSysroot
  let dir ← IO.FS.createTempDir
  let mut ok := true
  try
    let path := ":".intercalate ((← searchPathRef.get).map (·.toString))
    let compile := fun (name src : String) => IO.asTask do
      IO.FS.writeFile (dir / s!"{name}.lean") src
      IO.Process.output {
        cmd := (sysroot / "bin" / "lean").toString
        args := #[s!"--root={dir}", "-o", (dir / s!"{name}.olean").toString,
          (dir / s!"{name}.lean").toString]
        env := #[("LEAN_PATH", some path)] }
    let tasks ← ClockPlants.modules.mapM fun (n, src) => compile n src
    for (t, (n, _)) in tasks.zip ClockPlants.modules do
      match t.get with
      | .ok out =>
        if out.exitCode != 0 then
          IO.println s!"  clocks-selftest: {n} does not compile:\n{out.stdout}{out.stderr}"
          ok := false
      | .error e =>
        IO.println s!"  clocks-selftest: {n}: {e}"
        ok := false
    unless ok do return 1
    searchPathRef.modify (dir :: ·)
    let names := ClockPlants.modules.map (·.1.toName)
    let w ← World.load sysroot names
    let ls := lines w names
    for l in ls do
      if l.startsWith "U\t" then
        IO.println s!"  clocks-selftest: the symbol {l.drop 2} is bound by no constant (a stale \
          symbol of the lists)"
        ok := false
    let (clock, _) := readClockAllow ClockPlants.clockRows
    let (native, _) := readNativeAllow ClockPlants.nativeRows
    let (ps, _) := problems ls clock native names
    for want in ClockPlants.expected do
      unless ps.any (·.startsWith want) do
        IO.println s!"  clocks-selftest: the plant `{want}` was not reported"
        ok := false
    -- (a problem is planted when its group, file and declaration are those of a plant)
    let key := fun (x : String) => match x.splitOn ": " with
      | r :: f :: d :: _ => s!"{r}: {f}: {(d.splitOn " ").headD ""}"
      | _ => x
    for p in ps do
      unless ClockPlants.expected.any fun e => p.startsWith e || key e == key p do
        IO.println s!"  clocks-selftest: an unplanted problem was reported: {p}"
        ok := false
  finally
    IO.FS.removeDirAll dir
  IO.println s!"ideil-reach: clocks-selftest {if ok then "PASS" else "FAIL"} \
    ({ClockPlants.expected.length} plants in {ClockPlants.modules.size} modules, one control)"
  return if ok then 0 else 1

end LeanTests.Reach.Clocks
