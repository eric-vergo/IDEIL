/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import LeanExport.Basic
import Ideil.Kernel.Types
import Ideil.Kernel.CheckerPins
import Ideil.Rt.IO
import Ideil.Rt.SharedRuntime
import Ideil.Rt.Sysroot
import Ideil.Rt.TestHooks

/-!
# On-save verified re-check

Exports the constants the file itself defines (the exporter closes the set under dependencies;
never the whole import closure, see `docs/design/second-checker.md`) as NDJSON with
`LeanExport`, writes it into a fresh private folder, reads it back, and runs
`con-leche --verified --jobs=N FILE` on it. `check` never throws; every outcome is a `Verdict`,
decided by `judge`:

* exit 0 is an acceptance only when the checker's output has its line
  `con-leche: accepted N declarations` with `N` at least the number of declarations IDEiL
  wrote, counted as con-leche counts them (`Census.declarations`: one per declaration record, the
  quotient package's `quot` records together one), and IDEiL confirmed before the run that the
  file read back holds a record of every declaration of the file it means to judge and ends with
  a complete last line (con-leche accepts an empty file, a file with only the metadata line and a
  file cut at a line boundary, with exit 0 and a smaller count);
* exit 1 is a rejection only with the checker's rejection wording (`invalid:`); exit 1 with
  anything else (an uncaught exception, such as a missing file) is an error;
* exit 2 is a decline (a use of `sorryAx`, another axiom it does not take);
* exit 3 is no answer (a usage or parse error, its fuel ran out), never a rejection;
* anything else, an incomplete export and an exception while exporting are errors.

A verdict is taken only from the checker program IDEiL was built with (`checkerPins`: its size
and sha256, recorded at build time). The program is read once, its bytes are compared with the
pin, and those same bytes are written into the run's private folder (mode 0700) and run from
there (`stageChecker`): what runs is what was compared. A program that differs gives
`unavailable` with the reason, which the editor shows as "no second checker" and never as a
tick.
-/

namespace Ideil.Kernel.Verify

open Lean

-- `Checker`, `Outcome`, `Verdict`: `Ideil/Kernel/Types.lean` (serialised by the worker).

namespace Checker

/-- The checker's executable name (`off` for none). -/
def name : Checker → String
  | .conLeche => "con-leche"
  | .off => "off"

/-- The checker named `s`, `none` for an unknown name. -/
def parse? : String → Option Checker
  | "con-leche" => some .conLeche
  | "off" => some .off
  | _ => none

end Checker

/-- The constants added after the imports: the file's own declarations
(including auxiliary ones such as `match_1` and equation lemmas). -/
def localConstants (env : Environment) : Array Name :=
  env.constants.foldStage2 (fun acc n _ => acc.push n) #[]

/-- Whether constant `ci` is one the re-check leaves out: an unsafe one (the exporter writes none)
or a `partial` definition (such as the `_unsafe_rec` helper the compiler adds beside a recursive
definition). Lean's kernel lets no safe declaration use either, so no theorem rests on them. -/
def notJudged (ci : ConstantInfo) : Bool :=
  ci.isUnsafe || match ci with
    | .defnInfo d => d.safety == .partial
    | _ => false

/-- Whether `n` is the compiler's copy of a safe definition: `X._unsafe_rec` beside a definition
`X` of `safe` safety (structural or well-founded recursion adds one). Its equations are those of
`X`, which the re-check judges; the copy is only what compiled code runs. The helper of a
`partial def` is not one: `X` is then an opaque constant and the helper holds the only body. -/
def compilerCopy (env : Environment) (n : Name) : Bool :=
  match n with
  | .str p "_unsafe_rec" =>
    match env.find? p with
    | some (.defnInfo d) => d.safety == .safe
    | _ => false
  | _ => false

/-- Why the re-check leaves the file's own constant `n` (with info `ci`) out, as the editor names
it (`UnjudgedKind`); `none` when the re-check judges it (`notJudged` is false) or it is the
compiler's copy of a judged definition (`compilerCopy`). -/
def unjudgedKind? (env : Environment) (n : Name) (ci : ConstantInfo) : Option UnjudgedKind :=
  if !notJudged ci || compilerCopy env n then none
  else if ci.isUnsafe then some .unsafeDecl
  else some .partialImpl

/-- The constants of `names` (constants of the file, of one command) the re-check leaves out
(`unjudgedKind?`), each given to the declaration it belongs to: the longest of `owners` (the
command's user-facing constants) that is a prefix of its name, else itself. One entry per such
declaration, `unsafeDecl` when any of its left-out constants is unsafe. -/
def unjudgedOf (env : Environment) (names owners : Array Name) :
    Array (Name × UnjudgedKind) := Id.run do
  let mut out : Array (Name × UnjudgedKind) := #[]
  for n in names do
    let some ci := env.find? n | continue
    let some k := unjudgedKind? env n ci | continue
    let longest : Option Name := owners.foldl (init := none) fun best o =>
      if !o.isPrefixOf n then best
      else match best with
        | some b => if o.getNumParts > b.getNumParts then some o else best
        | none => some o
    let root := longest.getD n
    match out.findIdx? (·.1 == root) with
    | some i =>
      out := out.modify i fun (r, k0) => (r, if k0 == .unsafeDecl then k0 else k)
    | none => out := out.push (root, k)
  return out

/-- The file's own constants the re-check judges: `localConstants` without the ones it leaves
out (`notJudged`). -/
def judgedConstants (env : Environment) : Array Name :=
  env.constants.foldStage2 (fun acc n ci => if notJudged ci then acc else acc.push n) #[]

/-- `LeanExport.dumpEnv env (some names)`, but with small initial hash maps:
`dumpEnv`'s default state preallocates room for ten million expressions (sized
for whole-library exports), which alone costs about 0.4 s per call. -/
def dumpConstants (env : Environment) (names : Array Name) : IO Unit := do
  let st : LeanExport.State := {
    visitedNames := (Std.HashMap.emptyWithCapacity 4096).insert .anonymous 0
    visitedLevels := (Std.HashMap.emptyWithCapacity 256).insert .zero 0
    visitedExprs := Std.HashMap.emptyWithCapacity 16384
    noMDataExprs := Std.HashMap.emptyWithCapacity 1024 }
  let act : LeanExport.M Unit := do
    LeanExport.initState env
    LeanExport.dumpMetadata
    for c in names do
      modify fun st => { st with noMDataExprs := {} }
      LeanExport.dumpConstant c
  let _ ← StateT.run (ReaderT.run act { env }) st

/-- NDJSON for `names` and their dependency closure. The exporter prints with
`IO.println`; the output is captured on this thread only. -/
def exportNdjson (env : Environment) (names : Array Name) : IO String := do
  let (out, _) ← IO.FS.withIsolatedStreams (isolateStderr := false) (dumpConstants env names)
  return out

/-! ### What the export file holds -/

/-- What an export file holds, as IDEiL reads it back before the checker runs. -/
structure Census where
  /-- The declaration records (`def`, `thm`, `opaque`, `axiom`, `inductive`, `quot` lines). -/
  records : Nat := 0
  /-- Of `records`, the `quot` records (the exporter writes one per constant of the quotient
  package: `Quot`, `Quot.mk`, `Quot.lift`, `Quot.ind`). -/
  quotRecords : Nat := 0
  /-- Whether a `quot` record of kind `type` (the record of `Quot` itself) is among them. -/
  quotType : Bool := false
  /-- Of `records`, the `axiom` records of `Quot.sound` and `sorryAx`. -/
  builtinAxioms : Nat := 0
  /-- The constants the declaration records name (an inductive record names its types,
  constructors and recursors). -/
  declared : Std.HashSet Name := {}
  /-- Whether the file is not empty, ends with a newline, and its last line is a JSON object. -/
  complete : Bool := false
  /-- Why the file could not be read as an export (a line that is not JSON where one is needed,
  a name record that refers to a name not yet given), if so. -/
  problem? : Option String := none
deriving Inhabited

/-- The declarations of the export as con-leche counts them in its verdict line ("the stream's
accepted declaration records", its `--help` says, a copy of a record of its built-in prelude
counted): one per declaration record, except that

* the `quot` records are one declaration together, counted when the record of `Quot` itself is
  among them: con-leche installs the quotient package as one block of its prelude and drops the
  export's copy of it;
* the `axiom` records of `Quot.sound` (part of that block) and `sorryAx` (which it tolerates and
  never takes as a declaration of the file) are not counted.

Each exception was measured on the con-leche and con-ron of Lean 4.36.0, on exports with and
without each record (`docs/design/second-checker.md`, "The count"). -/
def Census.declarations (c : Census) : Nat :=
  c.records - c.quotRecords + (if c.quotType then 1 else 0) - c.builtinAxioms

/-- The keys of a declaration record. -/
def declKeys : Array String := #["def", "thm", "opaque", "axiom", "inductive", "quot"]

/-- The name `j` (a name index of the export) stands for in `names`. -/
private def nameAt (names : Std.HashMap Nat Name) (j : Json) : Option Name := do
  let i ← (j.getNat?).toOption
  if i == 0 then return .anonymous else names[i]?

/-- The names a declaration record `body` (the value of its key `k`) declares. -/
private def declNames (names : Std.HashMap Nat Name) (k : String) (body : Json) :
    Option (Array Name) := do
  if k == "inductive" then
    let mut out := #[]
    for part in ["types", "ctors", "recs"] do
      let some (.arr xs) := (body.getObjVal? part).toOption | none
      for x in xs do
        out := out.push (← nameAt names (← (x.getObjVal? "name").toOption))
    return out
  return #[← nameAt names (← (body.getObjVal? "name").toOption)]

/-- What export text `nd` holds (`Census`). Only the name records, the declaration records and the
last line are parsed; expression and level records are passed over by their first key. -/
def census (nd : String) : Census := Id.run do
  let lines := nd.splitOn "\n"
  -- a complete file ends with a newline: the text after the last newline is empty
  let complete0 := !nd.isEmpty && nd.endsWith "\n"
  let body := if complete0 then lines.dropLast else lines
  let mut names : Std.HashMap Nat Name := {}
  let mut out : Census := {}
  for l in body do
    if l.startsWith "{\"in\":" then
      let some o := (Json.parse l).toOption
        | return { out with problem? := some "a name record is not JSON" }
      let some i := ((o.getObjVal? "in").bind (·.getNat?)).toOption
        | return { out with problem? := some "a name record has no index" }
      let n? : Option Name :=
        match (o.getObjVal? "str").toOption, (o.getObjVal? "num").toOption with
          | some s, _ => do
            let p ← nameAt names (← (s.getObjVal? "pre").toOption)
            return .str p (← (s.getObjVal? "str" >>= (·.getStr?)).toOption)
          | none, some n => do
            let p ← nameAt names (← (n.getObjVal? "pre").toOption)
            return .num p (← (n.getObjVal? "i" >>= (·.getNat?)).toOption)
          | none, none => none
      let some n := n? | return { out with problem? := some s!"name record {i} is not well formed" }
      names := names.insert i n
    else
      let some k := declKeys.find? fun k => l.startsWith s!"\{\"{k}\":" | continue
      let some o := (Json.parse l).toOption
        | return { out with problem? := some s!"a {k} record is not JSON" }
      let some b := (o.getObjVal? k).toOption
        | return { out with problem? := some s!"a {k} record has no body" }
      let some ns := declNames names k b
        | return { out with problem? := some s!"a {k} record names an unknown name" }
      let isQuot := k == "quot"
      let quotType := isQuot && (b.getObjValAs? String "kind").toOption == some "type"
      let builtin := k == "axiom" && ns.any fun n => n == ``Quot.sound || n == ``sorryAx
      out := { out with records := out.records + 1,
                        quotRecords := out.quotRecords + if isQuot then 1 else 0,
                        quotType := out.quotType || quotType,
                        builtinAxioms := out.builtinAxioms + if builtin then 1 else 0,
                        declared := ns.foldl (·.insert ·) out.declared }
  -- the last line is a whole JSON object
  let lastOk := match body.getLast? with
    | some l => (Json.parse l).toOption.any fun | .obj _ => true | _ => false
    | none => false
  return { out with complete := complete0 && lastOk }

/-- Why the export with census `c` does not cover the constants `judged` (the file's own, safe
ones): it is not complete, cannot be read, or lacks a record of one of them. `none` when it
covers them all. -/
def coverageProblem? (c : Census) (judged : Array Name) : Option String :=
  if let some p := c.problem? then some s!"the export could not be read back: {p}"
  else if !c.complete then some "the export file does not end with a complete line"
  else match judged.find? (!c.declared.contains ·) with
    | some n => some s!"the export holds no record of {n}"
    | none => none

/-- `coverageProblem?` for constants given by their printed names (`Name.toString`, as a list of
names written by another program gives them). -/
def coverageProblemNamed? (c : Census) (names : Array String) : Option String :=
  if let some p := c.problem? then some s!"the export could not be read back: {p}"
  else if !c.complete then some "the export file does not end with a complete line"
  else
    let declared : Std.HashSet String := c.declared.fold (init := {}) fun s n => s.insert n.toString
    match names.find? (!declared.contains ·) with
    | some n => some s!"the export holds no record of {n}"
    | none => none

/-! ### The checker program -/

/-- Path of a bundled checker: the sysroot's `bin`; in the test build the toolchain hook's `bin`
when it is set (`Ideil.Rt.TestHooks.Hook.toolchain`: the product runs no checker an environment
variable names, since its answer is shown as a verified check). -/
def checkerPath (exe : String) : IO System.FilePath := do
  if let some tc ← Ideil.Rt.TestHooks.get .toolchain then
    return (tc : System.FilePath) / "bin" / exe
  return (← Ideil.Rt.sysroot) / "bin" / exe

/-- Why the bytes `b`, read from `path`, are not the checker `exe` IDEiL was built with (the size
and sha256 of `pins`, default `checkerPins`), or `none` when they are. -/
def pinMismatch? (exe : String) (path : System.FilePath) (b : ByteArray)
    (pins : Array CheckerPin := checkerPins) : Option String :=
  match pins.find? (·.name == exe) with
  | none => some s!"this build of IDEiL recorded no {exe} to compare {path} with"
  | some pin =>
    let differs := s!"{path} is not the {exe} this IDEiL was built with"
    if b.size != pin.bytes then some s!"{differs} ({b.size} bytes, the build's has {pin.bytes})"
    else if Ideil.Rt.sha256Bytes b != pin.sha256 then some s!"{differs} (its sha256 differs)"
    else none

/-- The program to run as the checker `exe` in the private folder `dir` (mode 0700), or why there
is none. The program at `checkerPath exe` is read once; when its bytes are the pinned ones
(`pinMismatch?`) those same bytes are written to `dir/exe`, made executable for this user only,
and that copy is what runs: a program put in the toolchain's place after the comparison is never
run. In the test build with the toolchain hook set the program is the hook's stand-in, run where
it is and not compared. -/
def stageChecker (exe : String) (dir : System.FilePath)
    (pins : Array CheckerPin := checkerPins) : IO (Except String System.FilePath) := do
  let path ← checkerPath exe
  if (← Ideil.Rt.TestHooks.get .toolchain).isSome then
    return if ← Ideil.Rt.IO.fileExists path then .ok path else .error s!"{exe} not found"
  let some pin := pins.find? (·.name == exe)
    | return .error s!"this build of IDEiL recorded no {exe} to compare {path} with"
  -- (read with a limit of one byte more than the pin's size: a larger program is refused unread)
  let b ← match ← Ideil.Rt.IO.readUser path (pin.bytes + 1) with
    | .ok b _ => pure b
    | .absent => return .error s!"{exe} not found"
    | .refused (.tooLarge size _) =>
      return .error s!"{path} is not the {exe} this IDEiL was built with ({size} bytes, the \
        build's has {pin.bytes})"
    | .refused r => return .error s!"{path} {r.text}"
  if let some why := pinMismatch? exe path b pins then return .error why
  let copy := dir / exe
  try
    Ideil.Rt.IO.withFd (Ideil.Rt.IO.Fd.openPrivate copy) (·.writeAll b)
    IO.setAccessRights copy { user := { read := true, write := true, execution := true } }
  catch e => return .error s!"the checker could not be staged: {e}"
  return .ok copy

/-- The worker count passed as `--jobs`: half the hardware threads `hw`, at most 8 and at least
2. -/
def jobsFor (hw : Nat) : Nat := max 2 (min 8 (hw / 2))

/-- `jobsFor` of this machine's hardware threads. -/
def jobs : Nat := jobsFor (System.Platform.Internal.getHardwareConcurrency ()).toNat

/-! ### The rule -/

private def clip (s : String) (n : Nat := 160) : String :=
  if s.length ≤ n then s else (s.take n).toString ++ "…"

/-- The count of con-leche's verdict line `con-leche: accepted N declarations …` in `out`: the
line must start with exactly that and `N` be a decimal numeral; `none` without such a line. -/
def parseAccepted? (out : String) : Option Nat := do
  let pre := "con-leche: accepted "
  let line ← (out.splitOn "\n").find? (·.startsWith pre)
  let rest := (line.drop pre.length).toString
  let (n, tail) := match rest.splitOn " " with
    | n :: tail => (n, tail)
    | [] => ("", [])
  if !(tail.head? == some "declarations") then none
  n.toNat?

/-- Whether `l` is one of the checker's informational lines (its progress heartbeat, `--progress`),
which never carry a verdict's reason. -/
def informational (l : String) : Bool :=
  ["con-leche: parse done", "con-leche: install ", "con-leche: check ", "con-leche: done:",
    "progress"].any (l.startsWith ·)

/-- Whether line `l` carries the checker's rejection wording. -/
def rejectionLine (l : String) : Bool := l.startsWith "con-leche: invalid: "

/-- Whether line `l` carries the checker's decline wording: `declined: REASON`, `not implemented
yet: REASON`, or the summary of a run that skipped the declarations resting on an axiom it
tolerates (`sorryAx`): `declined (N declarations checked, K skipped for tolerated axioms)
(--verified): K via sorryAx; first skipped: NAMES`. -/
def declineLine (l : String) : Bool :=
  l.startsWith "con-leche: declined: " || l.startsWith "con-leche: declined (" ||
    l.startsWith "con-leche: not implemented yet: "

/-- `s` with the macro scopes of every name in it erased, as `Name.eraseMacroScopes` erases them:
each `._@.` up to the end of the `._hyg.N` that follows it is dropped (`hid._@.M._hyg.3` ↦ `hid`;
the main module there can be a file's address). Text without a whole such tail is kept as it is. -/
partial def eraseMacroScopesIn (s : String) : String :=
  match s.splitOn "._@." with
  | [] | [_] => s
  | head :: rest =>
    let tail := "._@.".intercalate rest
    match tail.splitOn "._hyg." with
    | [] | [_] => s
    | _ :: after =>
      let after := "._hyg.".intercalate after
      -- the scopes: numbers separated by dots
      let cs := after.toList
      let isScope (c : Char) := c.isDigit || c == '.'
      let n := (cs.takeWhile isScope).length
      -- a trailing dot belongs to the text after the name
      let n := if n > 0 && cs[n - 1]? == some '.' then n - 1 else n
      if n == 0 || !(cs.headD ' ').isDigit then s
      else head ++ eraseMacroScopesIn (String.ofList (cs.drop n))

/-- The reason in line `l`: a `con-leche: ` prefix, its location and mode tail
(` [at theorem bad, …] (--verified) t=0.1s`) and the verdict word (`declined: `, `invalid: `,
`internal error: `) dropped, and every name in it shown with its macro scopes erased
(`eraseMacroScopesIn`). The summary of skipped declarations (`declineLine`) becomes its detail
followed by its counts: `1 via sorryAx; first skipped: bad (295 declarations checked, 1 skipped
for tolerated axioms)`. -/
def reasonOf (l : String) : String :=
  let l := l.trimAscii.toString
  let l := if l.startsWith "con-leche: " then (l.drop "con-leche: ".length).toString else l
  let l := match l.splitOn ") (--verified): " with
    | [head, detail] =>
      if head.startsWith "declined (" then
        s!"{detail} ({(head.drop "declined (".length).toString})"
      else l
    | _ => l
  let l := match l.splitOn " [at " with
    | head :: _ :: _ => head
    | _ => l
  let l := match l.splitOn " (--verified)" with
    | head :: _ :: _ => head
    | _ => l
  let l := ["declined: ", "invalid: ", "internal error: "].foldl (init := l) fun l p =>
    if l.startsWith p then (l.drop p.length).toString else l
  clip (eraseMacroScopesIn l)

/-- The reason of a run that ended with exit code `code`, from its standard error `err` and output
`out`: the first line that carries the wording the code calls for (a rejection for 1, a decline
for 2), else the first line that is neither informational (`informational`) nor a verdict line of
an acceptance, standard error first. -/
def parseReason (code : UInt32) (out err : String) : String :=
  let lines := ((err.splitOn "\n") ++ (out.splitOn "\n")).map (·.trimAscii.toString)
    |>.filter (!·.isEmpty)
  let wanted := lines.find? fun l => (code == 1 && rejectionLine l) || (code == 2 && declineLine l)
  let any := lines.find? fun l => !informational l && !l.startsWith "con-leche: accepted "
  reasonOf ((wanted <|> any).getD "")

/-- The declaration con-leche names in its location tag:
`… [at theorem bad, fold position 302] …` ↦ `bad` (`Foo.bar` for a dotted name); without a tag,
the first it names as skipped (`… first skipped: second, first` ↦ `second`). -/
def parseFailingDecl? (out : String) : Option Name := do
  let rest ← match out.splitOn "[at " with
    | _ :: r :: _ => some r
    | _ =>
      match out.splitOn "first skipped: " with
      | _ :: r :: _ =>
        let w := ((r.splitOn "\n").head?.getD "").takeWhile fun c =>
          !(c == ',' || c == ')' || c.isWhitespace)
        let n := w.toString.toName
        if n.isAnonymous then none else return n
      | _ => none
  let tag := ((rest.splitOn ",").head?.getD "").splitOn "]" |>.head?.getD ""
  let words := (tag.splitOn " ").filter (!·.isEmpty)
  let w ← match words with
    | [_kind, name] => some name
    | _ => none
  let n := w.toName
  if n.isAnonymous then none else some n

/-- **The rule of the re-check's verdict.** What a con-leche run on an export of `records`
declarations (`Census.declarations`, con-leche's unit of count), covering the `judged` constants
of the file (`coverageProblem?` found nothing), says: exit code `code?` (`none`: killed at the
time limit), output `out` and standard error `err`. Decided by the exit code first and the
wording second: 0 with the verdict line's count at least `records` accepts, 0 without it or
with a rejection, decline or failure in its output is an error; 1 with the rejection wording
rejects, 1 without it is an error; 2 declines; 3 is no answer; anything else is an error. -/
def judge (records judged : Nat) (code? : Option UInt32) (out err : String) : Verdict :=
  let base : Verdict := { outcome := .error, code := code?, records, judged }
  match code? with
  | none => { base with outcome := .timeout }
  | some 0 =>
    -- an exit 0 whose output also rejects, declines or failed says two things: no acceptance
    let all := ((err ++ "\n" ++ out).splitOn "\n").map (·.trimAscii.toString)
    if let some l := all.find? fun l =>
        rejectionLine l || declineLine l || l.startsWith "uncaught exception" ||
          l.startsWith "con-leche: internal error" then
      { base with reason := s!"con-leche exited 0 but also said: {reasonOf l}" }
    else
    match parseAccepted? out with
    | some n =>
      if n ≥ records then { base with outcome := .accepted, accepted := n }
      else { base with accepted := n,
                       reason := s!"con-leche said it accepted {n} declarations of the \
                         {records} written" }
    | none => { base with reason := "con-leche exited 0 without its verdict line" }
  | some 1 =>
    let all := err ++ "\n" ++ out
    if ((all.splitOn "\n").map (·.trimAscii.toString)).any rejectionLine then
      { base with outcome := .rejected, reason := parseReason 1 out err,
                  failingDecl? := parseFailingDecl? all }
    else { base with reason := parseReason 1 out err }
  | some 2 =>
    { base with outcome := .declined, reason := parseReason 2 out err,
                failingDecl? := parseFailingDecl? (err ++ "\n" ++ out) }
  | some 3 => { base with outcome := .noAnswer, reason := parseReason 3 out err }
  | some c => { base with reason := s!"exit code {c}: {parseReason c out err}" }

/-- Runs `cmd args` with a timeout; `none` on timeout (the child is killed). Every `DYLD_` variable
of this process is unset for the child (as `Ideil.Engine.SharedRuntime.loaderEnv` does for the
worker): the dynamic loader would otherwise load other libraries into the checker. -/
def runWithTimeout (cmd : String) (args : Array String) (timeoutMs : Nat) :
    IO (Option (UInt32 × String × String)) := do
  let env := (← Ideil.Rt.IO.environ).filterMap fun (k, _) =>
    if k.startsWith "DYLD_" then some (k, none) else none
  let some o ← Ideil.Rt.IO.runUngated { cmd, args, env } (timeoutMs? := some timeoutMs)
    | return none
  return some (o.exitCode, o.stdout, o.stderr)

/-- Runs `checker` on the NDJSON file `file` in the private folder `dir`, written with `records`
declarations (`Census.declarations`) covering `judged` constants, and judges the run (`judge`).
No verdict is taken from a program that is not the one IDEiL was built with (`stageChecker`): the
outcome is then `unavailable` with the reason. -/
def runChecker (checker : Checker) (dir file : System.FilePath) (records judged : Nat)
    (timeoutMs : Nat := 30000) : IO Verdict := do
  let exe := checker.name
  let path ← match ← stageChecker exe dir with
    | .ok p => pure p
    | .error why => return { outcome := .unavailable, reason := why, checker, records, judged }
  let r ← runWithTimeout path.toString #["--verified", s!"--jobs={jobs}", file.toString] timeoutMs
  let v := match r with
    | some (code, out, err) => judge records judged (some code) out err
    | none => judge records judged none "" ""
  return { v with checker }

/-- The re-check of an export another program wrote (`file`) of the constants printed in `names`
(the proofs gate's: `scripts/proofs-check.sh`), by the rule of the editor's re-check: the file is
read and its census taken (`census`, `coverageProblemNamed?`) before con-leche runs on it, from a
private copy (`runChecker`, with its folder made here), with the time limit `timeoutMs`. -/
def checkExport (file : System.FilePath) (names : Array String) (timeoutMs : Nat := 600000) :
    IO Verdict := do
  let t0 ← Ideil.Rt.IO.monoMs
  try
    let nd ← Ideil.Rt.IO.readFile file
    let c := census nd
    if let some why := coverageProblemNamed? c names then
      return { outcome := .error, reason := why, records := c.declarations, judged := names.size,
               exportBytes := nd.utf8ByteSize }
    let dir ← Ideil.Rt.IO.createTempDir (mode := 0o700)
    let v ← tryFinally (runChecker .conLeche dir file c.declarations names.size timeoutMs)
      (try Ideil.Rt.IO.removeAll dir catch _ => pure ())
    return { v with ms := (← Ideil.Rt.IO.monoMs) - t0, exportBytes := nd.utf8ByteSize }
  catch e =>
    return { outcome := .error, reason := clip (toString e), ms := (← Ideil.Rt.IO.monoMs) - t0 }

/-- Why there is nothing to check: the file declares no constant the re-check judges. -/
def nothingToCheck : String := "the file declares no constant for the re-check to check"

/-- The re-check of export text `nd` of the constants `names` in the private folder `dir`
(`check`'s middle; `t0`: when the export started). -/
private def inDir (checker : Checker) (timeoutMs : Nat) (dir : System.FilePath) (nd : String)
    (names : Array Name) (t0 : Nat) : IO Verdict := do
  let file := dir / "check.ndjson"
  Ideil.Rt.IO.writePrivate file nd
  let c := census (← Ideil.Rt.IO.readFile file)
  let t1 ← Ideil.Rt.IO.monoMs
  let v ← match coverageProblem? c names with
    | some why => pure { outcome := .error, reason := why, checker, records := c.declarations,
                         judged := names.size }
    | none => runChecker checker dir file c.declarations names.size timeoutMs
  return { v with exportBytes := nd.utf8ByteSize, exportMs := t1 - t0 }

/-- Export the file's constants from `env` and check them: the export is written into a fresh
private folder, read back and confirmed to cover the file's own constants (`census`,
`coverageProblem?`) before the checker runs. -/
def check (checker : Checker) (env : Environment) (timeoutMs : Nat := 30000) :
    IO Verdict := do
  if checker == .off then return { outcome := .unavailable, checker }
  let t0 ← Ideil.Rt.IO.monoMs
  try
    let names := judgedConstants env
    if names.isEmpty then
      return { outcome := .unavailable, reason := nothingToCheck, checker }
    let nd ← exportNdjson env names
    let dir ← Ideil.Rt.IO.createTempDir (mode := 0o700)
    let v ← tryFinally (inDir checker timeoutMs dir nd names t0)
      (try Ideil.Rt.IO.removeAll dir catch _ => pure ())
    return { v with ms := (← Ideil.Rt.IO.monoMs) - t0 }
  catch e =>
    return { outcome := .error, reason := clip (toString e), checker,
             ms := (← Ideil.Rt.IO.monoMs) - t0 }

/-- Whether a checker's reason for declining is that the file uses `sorry`: the checker names
the axiom a `sorry` elaborates to. -/
def declinedForSorry (reason : String) : Bool :=
  (reason.splitOn "sorryAx").length > 1

/-- The badge of a file the checker declined because it uses `sorry`. The checker's own words
("not implemented yet: use of the sorryAx axiom") read as a limit of the checker; what the user
needs to know is that nothing was re-checked, and why. -/
def sorryLabel : String := "check: skipped: the file uses sorry"

/-- The words of a run that gave no answer (exit 3), for the badge and the marks: never a
rejection. -/
def noAnswerWords (reason : String) : String := s!"con-leche gave no answer: {reason}"

/-- How the editor names an item the re-check does not judge, with its line (1-based). -/
def Unjudged.text (u : Unjudged) : String :=
  match u.kind with
  | .unsafeDecl => s!"`unsafe` {u.name} (line {u.line + 1})"
  | .partialImpl => s!"`partial` {u.name} (line {u.line + 1})"
  | .exampleCmd => s!"an `example` (line {u.line + 1})"
  | .discardedDecl =>
    if u.name.isEmpty then s!"a declaration whose constant was not kept (line {u.line + 1})"
    else s!"{u.name}, whose constant was not kept (line {u.line + 1})"
  | .unseenCmd => s!"a command with no record of what it elaborated (line {u.line + 1})"

/-- The status-bar badge. It says what the checker did: `✓` with a count when it accepted that
many declarations and the file holds nothing it does not judge; `partly judged:` with the counts,
and no tick, when it accepted what it was given and the file holds items it does not judge
(`Verdict.unjudged`); for a decline that nothing was re-checked. -/
def Verdict.label (v : Verdict) : String :=
  match v.outcome with
  | .accepted =>
    if v.unjudged.isEmpty then s!"check: {v.checker.name} ✓ {v.accepted} ({v.ms} ms)"
    else s!"check: partly judged: {v.checker.name} accepted {v.judgedDecls}, \
      {v.unjudged.size} not judged ({v.ms} ms)"
  | .declined =>
    if declinedForSorry v.reason then sorryLabel else s!"check: declined: {v.reason}"
  | .rejected => s!"check: rejected: {v.reason}"
  | .noAnswer => s!"check: no answer: {v.reason}"
  | .error => if v.reason.isEmpty then "check: error" else s!"check: error: {v.reason}"
  | .timeout => "check: timeout"
  | .unavailable => if v.checker == .off then "check: off" else s!"check: n/a ({v.reason})"

/-- The CLI verdict line (`ideil-engine --check`). -/
def Verdict.line (v : Verdict) : String :=
  let base := match v.outcome with
    | .accepted => s!"{v.checker.name}: accepted {v.accepted} declarations"
    | .declined => s!"{v.checker.name}: declined: {v.reason}"
    | .rejected => s!"{v.checker.name}: rejected: {v.reason}"
    | .noAnswer => s!"{v.checker.name}: no answer: {v.reason}"
    | .error => s!"{v.checker.name}: error: {v.reason}"
    | .timeout => s!"{v.checker.name}: timeout"
    | .unavailable => s!"{v.checker.name}: unavailable: {v.reason}"
  let notJudged := if v.unjudged.isEmpty then ""
    else s!"; not judged: {", ".intercalate (v.unjudged.map (·.text)).toList}"
  s!"{base} ({v.ms} ms, {v.records} records, {v.judged} judged, export {v.exportBytes} bytes in \
    {v.exportMs} ms){notJudged}"

/-- Exit code for the CLI: 0 accepted, 1 rejected, 2 declined, 3 no answer, an error or no
checker, 4 a timeout. -/
def Verdict.exitCode (v : Verdict) : UInt32 :=
  match v.outcome with
  | .accepted => 0
  | .rejected => 1
  | .declined => 2
  | .timeout => 4
  | .noAnswer | .error | .unavailable => 3

end Ideil.Kernel.Verify
