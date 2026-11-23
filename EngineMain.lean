/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine
import Ideil.Project.Engines
import Ideil.Kernel.Verify
import Ideil.Engine.Embedded.Status
import Ideil.Core.Version
import Ideil.Rt.Qos
import Ideil.Project.AutoBlueprint
import Ideil.Project.CodeSite
import Ideil.Project.Scaffold

/-!
# The `ideil-engine` tool

The `ideil-engine` executable. With `--serve` it is the supervised engine's worker
(`Ideil.Engine.Worker`: newline-delimited JSON on stdin/stdout, see `Ideil.Engine.Protocol`).
Otherwise it runs one query against a file through an `Ideil.Engine.Engine`, without any UI,
and prints the answer in a stable text form that `tests/engine/run.sh` diffs against expected
output.

    ideil-engine [--engine E] [--timeout MS] [--verbose] --diags FILE
    ideil-engine [--engine E] [--timeout MS] --goals L:C FILE
    ideil-engine [--engine E] [--timeout MS] --hover L:C FILE
    ideil-engine [--engine E] [--timeout MS] --goals-structured L:C FILE [--width W] [--spans]
    ideil-engine [--engine E] [--timeout MS] --def L:C FILE
    ideil-engine [--engine E] [--timeout MS] --refs L:C FILE
    ideil-engine [--engine E] [--timeout MS] --rename L:C NEW FILE
    ideil-engine [--engine E] [--timeout MS] --symbols FILE
    ideil-engine [--engine E] [--timeout MS] --tokens FILE
    ideil-engine [--engine E] [--timeout MS] --complete L:C FILE [--top N]
    ideil-engine [--engine E] [--timeout MS] --decl-status FILE
    ideil-engine [--engine E] [--timeout MS] --audit FILE
    ideil-engine [--engine E] [--timeout MS] --hover-goal L:C G t|h<i>|v<i> LINE:COL FILE
    ideil-engine [--engine E] [--timeout MS] --code-actions L:C FILE
    ideil-engine [--engine E] [--timeout MS] --scratch TEXT FILE
    ideil-engine [--engine E] [--timeout MS] --scenario FILE
    ideil-engine [--engine embedded|supervised] [--checker con-leche|off] --check FILE
    ideil-engine [--engine E] --header-cycles N FILE
    ideil-engine [--engine supervised] [--timeout MS] --watch N FILE [--then FILE2]
    ideil-engine --export FILE
    ideil-engine --check-export EXPORT NAMES
    ideil-engine --auto-blueprint DIR [--force] [--compat] [--dump FILE]
    ideil-engine --code-site DIR [--force]
    ideil-engine --create-blueprint DIR [--folder NAME]
    ideil-engine --runtime-pins
    ideil-engine --runtime-check [DIR]
    ideil-engine --serve [--search-path P]* [--dynlib D]* [--src-root R]* [--interp]
                         [--goal-timeout MS]

`E` is `embedded` (the default), `supervised` or `external`. `--engine supervised` runs the
embedded engine in a worker process (`Ideil.Engine.Supervised`): the shared-runtime worker
`ideil-engine-rt` beside this executable, or `ideil-engine --serve` itself
(`Ideil.Engine.SharedRuntime.workerCommand`; a fallback's one-time message is printed as
`engine note: …`); its output is the embedded engine's. `--runtime-pins` prints the runtime
libraries IDEiL was built against, `--runtime-check` checks the installed ones against them
(twice, the second from the kept verdict, with the time each took). The engine is created by
`Ideil.Project.Engines`, as in the editor: inside a Lake workspace the external server runs in
the root with the project's toolchain and the embedded engine gets Lake's search path; outside
one, the server runs next to the file and the embedded engine uses the sysroot.

## Re-check and memory modes

`--check` elaborates FILE, exports the file's own constants and runs con-leche on them; it
prints the verdict line and exits 0 accepted, 1 rejected, 2 declined, 3 no answer, an error or no
checker, 4 a timeout (`Ideil.Kernel.Verify.Verdict.exitCode`; the rule is
`Ideil.Kernel.Verify.judge`). When Lake gave no answer for FILE the re-check gives no verdict (the
`project:` lines on standard error say why; `--check` exits 3, `--export` 2). `--export` prints
the NDJSON that `--check` would check (always the in-process embedded engine: it needs the
environment in this process). `--check` goes through `Engine.verify`, so `--engine supervised`
runs it in the worker; any other engine name uses the in-process embedded engine.
`--check-export EXPORT NAMES` judges an export another program wrote (the proofs gate's, made with
the toolchain's `leanexport`) by the same rule: `NAMES` lists the constants it must hold, one
printed name per line; it prints the verdict line and exits as `--check` does
(`Ideil.Kernel.Verify.checkExport`).

`--header-cycles N` (the memory check) opens FILE, then N times comments out or restores its
first `import` line and waits for idle, printing
`cycle i: parentRss=<MB> workerPid=<pid> workerRss=<MB>` (`ps`; `-` without a worker).
`--watch N FILE [--then FILE2]` (the watchdog test) opens FILE, waits for idle (at most the
timeout, then goes on), replaces the text by FILE2's if given (after `IDEIL_WATCH_THEN_MS`
ms, default 0, and with `IDEIL_WATCH_THEN_LINE=L` once the engine is busy at line L or later),
and prints every 250 ms for N seconds
`t=<ms> pid=<worker pid> busy=<bool> cpu=<worker CPU ms> note=<one-shot note or ->`.
`--then FILE2` with any other query opens FILE, waits for idle, opens FILE2 in the same
engine (as a tab switch does) and answers the query for FILE2. `--scenario` runs a fixed
sequence (an edit, its revert, a header change, its revert, a restart) and prints the state
after each step.

## Auto-blueprint

`--auto-blueprint DIR` runs `Ideil.Project.AutoBlueprint.run` on the project at `DIR` (a worker
started for it, or the project's toolchain's `lean --run`; workspace trust applies, and the cache
of `IDEIL_AUTOBP`) and prints

    root: <root>
    route: worker (shared runtime, N plugins) | worker (built-in) | lean --run (<toolchain>) | cache
    modules: N (extracted E, cached C); documents D; skipped S; unbuilt U
    declarations: X; edges: Y (statement A, proof B); sorry-here K; depends-on-sorry L
    data: <cache folder> | memory
    timing: import I ms; extract X ms; total T ms

then one `skipped: <module> (<reason>)` and one `unbuilt: <module>` line each. `--force` reads
every module again; `--compat` adds `compat: declarations P; edges Q`, the first research
experiment's counts over the modules read; `--dump FILE` writes every module's data as one JSON
array. Exit codes: 0 done, 2 failed, 3 refused by workspace trust (`message:` says why).

`--code-site DIR [--force]` generates the project's blueprint site from its code
(`Ideil.Project.CodeSite.generate`, the auto-blueprint data above plus the informal statements) and
prints

    message: <the message line>
    statements: blueprint M; tex T; attribute A; docstring D; none N
    site: <the site's pages>

(`site:` only when one was generated). The counts are those of the data, also when no generator is
found. Exit codes as for `--auto-blueprint`.

`--create-blueprint DIR [--folder NAME]` writes a Verso blueprint for the project at `DIR` into a
new folder beside its library from its generated site's data (`Ideil.Project.Scaffold.create`,
**Blueprint: Create from Code**) and prints `created: <folder>` and `message: <the message line>`;
when the folder exists it writes nothing and prints `exists: <folder>` and `free: <a free name>`
(exit 4). Exit 0 created, 3 refused by workspace trust, 2 refused otherwise.

## Output of the queries

`--hover` prints the hovered range `L:C-L:C`, the signature lines, a `---`
line and the docstring lines (or `none`). `--goals-structured` prints, per goal,
`case name` (if any), one line per hypothesis bundle `names : type` (or
`names : type := value`) with an ` [inst]` suffix for instances, then the
`⊢ type` line; a `[+] ` / `[-] ` prefix marks hypotheses and goals that are
new in / gone after the tactic; goals are separated by `---`, term goals start
with an `expected type: L:C-L:C` line; an `accomplished` line follows when there are no
goals and the enclosing declaration carries Lean's `goalsAccomplished`.
With `--spans` every hypothesis/target line is followed by one indented
`  @<k>: s-e kind[(name)] …` line per printed line `k` of the type (`@v<k>:` for a
`let` value); `k`, `s`, `e` are 0-based codepoints into the type text, `[s, e)`.
`--hover-goal` prints the kind and name of the term at `LINE:COL` (0-based, as in the `@<k>`
lines) of part `t` (the target), `h<i>` (hypothesis bundle `i`) or `v<i>` (its `let` value) of
goal `G`, its type, `---`, its docstring and a `def <location>` line (or `none`).

`--def` prints one line per target, `<path> L:C-L:C sel L:C-L:C [module] [fallback]`
(the module when the target is in another file; `fallback` for the elaborator
fallback), with the toolchain directory written `$SYSROOT`, the workspace root
`$ROOT` and the file's directory `$DIR` (in that order of preference), so the
output does not depend on the machine; a module whose source was not found has
an empty path. `--refs` prints one `L:C-L:C` range per line, `--rename` one
`L:C-L:C -> text` edit per line (descending), `--symbols` one
`<2*depth spaces>name kind L:C-L:C` line per outline entry; each prints `none`
when there is nothing. `--tokens` prints one `L:C+len kind` line per semantic
token (length in codepoints), then `covered=<line> complete=<bool>` (`covered`
0-based, as in `Tokens.coveredThroughLine`). `--complete` prints
`incomplete=<bool>`, then `label<TAB>kind<TAB>detail` for the first N items
(`--top N`, default 20; these are also the resolved ones). `--decl-status` prints one
`L:C-L:C sel L:C-L:C <kind> <name> <status>[ kernel=<state>][ axioms=a,b][ consts=x,y]
[ unjudged=k,…]` line per declaration (`kernel=` only when it ran; `unjudged=` names what the
re-check leaves out of it: `unsafe`, `partial`, `example`), then `covered=<line> complete=<bool>`.
`--audit` prints `name<TAB>kind<TAB>line<TAB>sorry=<bool><TAB>axioms=a,b<TAB>type`
per constant of the file (1-based line, type newlines as `⏎`).
`--code-actions` prints `title<TAB>kind<TAB>preferred=<bool>[<TAB>unavailable: why]` per
action at the cursor, then `  L:C-L:C -> text` per edit (descending), or `none`.
`--scratch TEXT` elaborates TEXT (`#eval`, `#check`, … ; real newlines separate the
commands) after FILE's last command (`Engine.evalScratch`) and prints one `L:C severity: message`
line per message (1-based positions in TEXT, newlines in the message as `⏎`), or `none`.
With `--engine external` the features only IDEiL's own engines have (`--decl-status`, `--audit`,
`--hover-goal`) print `unavailable` and exit 0; the others ask the project's
language server (hover, definition, references, rename, tokens, completion, code actions,
symbols, and the scratchpad on lean-beam), and one its server does not answer prints
`unavailable: <why>` and exits 0.

Positions are 1-based (line and codepoint column) on the command line and in
the output. Exit codes: 0 success, 1 usage error, 2 engine failure/timeout, 3 answered, but
without the project's settings: Lake gave no answer for the file (its lookup failed, took too
long, or named imports that are not built), which two `project:` lines on standard error say.
-/

open Ideil.Engine

/-- The parsed command line (everything but `--serve`). -/
structure Args where
  /-- `--engine`: `embedded`, `supervised` or `external`. -/
  engine : String := "embedded"
  /-- `--timeout`: the goal timeout and the wait for idle (ms). -/
  timeoutMs : Nat := 60000
  /-- `--diags`: print the diagnostics. -/
  diags : Bool := false
  /-- `--goals L:C`: print the plain goals there. -/
  goals? : Option Pos := none
  /-- The file the query is about. -/
  file? : Option System.FilePath := none
  /-- `--verbose`: timings and the engine's label on stderr. -/
  verbose : Bool := false
  /-- `--scenario`: run the edit / header change / restart sequence. -/
  scenario : Bool := false
  /-- `--check`: run `checker` on the file's exported constants. -/
  check : Bool := false
  /-- `--checker`: the external checker for `--check`. -/
  checker : Ideil.Kernel.Verify.Checker := .conLeche
  /-- `--export`: print the NDJSON export. -/
  exportOnly : Bool := false
  /-- `--hover L:C`. -/
  hover? : Option Pos := none
  /-- `--goals-structured L:C`. -/
  goals2? : Option Pos := none
  /-- `--width`: the width structured goals are printed at (at least 10). -/
  width : Nat := 120
  /-- `--spans`: print the spans of structured goals. -/
  spans : Bool := false
  /-- `--def L:C`. -/
  def? : Option Pos := none
  /-- `--refs L:C`. -/
  refs? : Option Pos := none
  /-- `--rename L:C NEW`. -/
  rename? : Option (Pos × String) := none
  /-- `--symbols`. -/
  symbols : Bool := false
  /-- `--tokens`. -/
  tokens : Bool := false
  /-- `--complete L:C`. -/
  complete? : Option Pos := none
  /-- `--top`: how many completion items are resolved and printed. -/
  top : Nat := 20
  /-- `--decl-status`. -/
  declStatus : Bool := false
  /-- `--audit`. -/
  audit : Bool := false
  /-- `--header-cycles N`. -/
  headerCycles? : Option Nat := none
  /-- `--watch N`: seconds to watch the worker. -/
  watch? : Option Nat := none
  /-- `--then FILE2`: the second file (see the module docstring). -/
  then? : Option System.FilePath := none
  /-- `--hover-goal L:C G P LINE:COL`: position, goal index, part, line and column. -/
  hoverGoal? : Option (Pos × Nat × GoalPart × Nat × Nat) := none
  /-- `--code-actions L:C`. -/
  codeActions? : Option Pos := none
  /-- `--scratch TEXT`. -/
  scratch? : Option String := none

/-- The usage text printed on a usage error: every mode of the module docstring's list. -/
def usage : String :=
  "usage: ideil-engine [--engine embedded|supervised|external] [--timeout MS] [--verbose] \
   (--diags FILE | --goals L:C FILE | --hover L:C FILE | \
   --goals-structured L:C FILE [--width W] [--spans] | --def L:C FILE | --refs L:C FILE | \
   --rename L:C NEW FILE | --symbols FILE | --tokens FILE | --complete L:C FILE [--top N] | \
   --decl-status FILE | --audit FILE | --hover-goal L:C G t|h<i>|v<i> LINE:COL FILE | \
   --code-actions L:C FILE | --scratch TEXT FILE | --scenario FILE | --check FILE | \
   --header-cycles N FILE | --watch N FILE) [--then FILE2] \
   [--checker con-leche|off]\n\
   \x20      ideil-engine --export FILE\n\
   \x20      ideil-engine --check-export EXPORT NAMES\n\
   \x20      ideil-engine --auto-blueprint DIR [--force] [--compat] [--dump FILE]\n\
   \x20      ideil-engine --code-site DIR [--force]\n\
   \x20      ideil-engine --create-blueprint DIR [--folder NAME]\n\
   \x20      ideil-engine --runtime-pins | --runtime-check [DIR]\n\
   \x20      ideil-engine --serve [--search-path P]* [--dynlib D]* [--src-root R]* \
   [--interp] [--goal-timeout MS]"

/-- A 1-based `L:C` as a 0-based `Pos`; `none` unless both are numbers ≥ 1. -/
def parsePos (s : String) : Option Pos := do
  match s.splitOn ":" with
  | [l, c] =>
    let l ← l.toNat?
    let c ← c.toNat?
    guard (l ≥ 1 && c ≥ 1)
    return ⟨l - 1, c - 1⟩
  | _ => none

/-- A goal part: `t` | `h<i>` | `v<i>`. -/
def parseGoalPart? (s : String) : Option GoalPart :=
  if s == "t" then some .target
  else if s.startsWith "h" then (s.drop 1).toString.toNat?.map .hyp
  else if s.startsWith "v" then (s.drop 1).toString.toNat?.map .value
  else none

/-- `LINE:COL`, 0-based codepoints into the part's printed text (the `@<k>: s-e`
coordinates of `--goals-structured --spans`). -/
def parseLineCol? (s : String) : Option (Nat × Nat) := do
  match s.splitOn ":" with
  | [l, c] => return (← l.toNat?, ← c.toNat?)
  | _ => none

/-- `a` updated by the arguments; an error names the first bad one. -/
partial def parseArgs (a : Args) : List String → Except String Args
  | [] => .ok a
  | "--engine" :: e :: rest =>
    if e == "embedded" || e == "external" || e == "supervised" then
      parseArgs { a with engine := e } rest
    else .error s!"unknown engine '{e}'"
  | "--timeout" :: t :: rest =>
    match t.toNat? with
    | some n => parseArgs { a with timeoutMs := n } rest
    | none => .error s!"bad timeout '{t}'"
  | "--verbose" :: rest => parseArgs { a with verbose := true } rest
  | "--scenario" :: f :: rest => parseArgs { a with scenario := true, file? := some f } rest
  | "--check" :: f :: rest => parseArgs { a with check := true, file? := some f } rest
  | "--export" :: f :: rest => parseArgs { a with exportOnly := true, file? := some f } rest
  | "--checker" :: c :: rest =>
    match Ideil.Kernel.Verify.Checker.parse? c with
    | some ch => parseArgs { a with checker := ch } rest
    | none => .error s!"unknown checker '{c}'"
  | "--diags" :: f :: rest => parseArgs { a with diags := true, file? := some f } rest
  | "--goals" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with goals? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--hover" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with hover? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--goals-structured" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with goals2? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--def" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with def? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--refs" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with refs? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--rename" :: p :: n :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with rename? := some (pos, n), file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--symbols" :: f :: rest => parseArgs { a with symbols := true, file? := some f } rest
  | "--tokens" :: f :: rest => parseArgs { a with tokens := true, file? := some f } rest
  | "--decl-status" :: f :: rest =>
    parseArgs { a with declStatus := true, file? := some f } rest
  | "--audit" :: f :: rest => parseArgs { a with audit := true, file? := some f } rest
  | "--watch" :: n :: f :: rest =>
    match n.toNat? with
    | some k => parseArgs { a with watch? := some k, file? := some f } rest
    | none => .error s!"bad --watch '{n}'"
  | "--then" :: f :: rest => parseArgs { a with then? := some f } rest
  | "--header-cycles" :: n :: f :: rest =>
    match n.toNat? with
    | some k => parseArgs { a with headerCycles? := some k, file? := some f } rest
    | none => .error s!"bad --header-cycles '{n}'"
  | "--complete" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with complete? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--top" :: n :: rest =>
    match n.toNat? with
    | some k => parseArgs { a with top := k } rest
    | none => .error s!"bad --top '{n}'"
  | "--hover-goal" :: p :: g :: part :: lc :: f :: rest =>
    match parsePos p, g.toNat?, parseGoalPart? part, parseLineCol? lc with
    | some pos, some gi, some gp, some (l, c) =>
      parseArgs { a with hoverGoal? := some (pos, gi, gp, l, c), file? := some f } rest
    | _, _, _, _ =>
      .error s!"bad --hover-goal arguments (expected L:C G t|h<i>|v<i> LINE:COL FILE)"
  | "--spans" :: rest => parseArgs { a with spans := true } rest
  | "--code-actions" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with codeActions? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--scratch" :: t :: f :: rest => parseArgs { a with scratch? := some t, file? := some f } rest
  | "--width" :: w :: rest =>
    match w.toNat? with
    | some n =>
      if n ≥ 10 then parseArgs { a with width := n } rest else .error s!"bad width '{w}'"
    | none => .error s!"bad width '{w}'"
  | x :: _ => .error s!"unexpected argument '{x}'"

/-- `p` as 1-based `L:C`. -/
def fmtPos (p : Pos) : String := s!"{p.line + 1}:{p.col + 1}"

/-- `L:C-L:C severity: message`, newlines in the message as `⏎`. -/
def fmtDiag (d : Diagnostic) : String :=
  let msg := d.message.replace "\n" "⏎"
  s!"{fmtPos d.range.start}-{fmtPos d.range.stop} {d.severity}: {msg}"

/-- `r` as 1-based `L:C-L:C`. -/
def fmtRange (r : Range) : String := s!"{fmtPos r.start}-{fmtPos r.stop}"

/-- `--hover`'s output (see the module docstring). -/
def fmtHover (h : HoverInfo) : String :=
  "\n".intercalate ([fmtRange h.range] ++ (if h.signature.isEmpty then [] else [h.signature]) ++
    ["---"] ++ (if h.doc.isEmpty then [] else [h.doc]))

/-- The `[+] ` / `[-] ` prefix of an inserted / removed hypothesis or goal. -/
def marks (ins rem : Bool) : String :=
  if ins then "[+] " else if rem then "[-] " else ""

/-- A span kind as `kind[(name)]`. -/
def fmtSpanKind : SpanKind → String
  | .const n => s!"const({n})"
  | .local => "local"
  | .keyword => "keyword"
  | .sort => "sort"
  | .literal => "literal"
  | .mvar => "mvar"
  | .other => "other"

/-- One `  @<k>: s-e kind …` line per printed line (`pre` = `""` for types, `"v"` for
values); `k`, `s`, `e` are 0-based codepoints into the type/value string, `[s, e)`. -/
def fmtSpans (pre : String) (lines : Array (Array Span)) : Array String :=
  lines.mapIdx fun k sps =>
    s!"  @{pre}{k}:" ++
      String.join (sps.toList.map fun sp => s!" {sp.start}-{sp.stop} {fmtSpanKind sp.kind}")

/-- One structured goal as `--goals-structured` prints it. -/
def fmtGoal (g : Goal) (spans := false) : String := Id.run do
  let mut ls : Array String := #[]
  if let some n := g.userName? then ls := ls.push s!"case {n}"
  for h in g.hyps do
    let names := " ".intercalate (h.names.toList.filter (· != "[anonymous]"))
    let v := match h.value? with | some v => s!" := {v}" | none => ""
    let inst := if h.isInstance then " [inst]" else ""
    ls := ls.push s!"{marks h.isInserted h.isRemoved}{names} : {h.type}{v}{inst}"
    if spans then ls := ls ++ fmtSpans "" h.typeSpans ++ fmtSpans "v" h.valueSpans
  ls := ls.push s!"{marks g.isInserted g.isRemoved}{g.goalPrefix}{g.type}"
  if spans then ls := ls ++ fmtSpans "" g.typeSpans
  return "\n".intercalate ls.toList

/-- `--goals-structured`'s output (see the module docstring). -/
def fmtStructuredGoals (gs : StructuredGoals) (spans := false) : String :=
  let body := if gs.goals.isEmpty then "no goals" else
    "\n---\n".intercalate (gs.goals.map (fmtGoal · spans)).toList
  let body := if gs.accomplished then body ++ "\naccomplished" else body
  if gs.isTermGoal then
    let r := match gs.termRange? with | some r => s!" {fmtRange r}" | none => ""
    s!"expected type:{r}\n{body}"
  else body

/-- `path` with the first matching prefix of `subst` (`(dir, "$NAME")`) replaced. -/
def substPath (subst : List (String × String)) (path : String) : String :=
  match subst.find? fun (dir, _) => path.startsWith (dir ++ "/") with
  | some (dir, name) => name ++ (path.drop dir.length).toString
  | none => path

/-- A definition target as `--def` prints it, paths substituted by `subst`. -/
def fmtLocation (subst : List (String × String)) (l : Location) : String :=
  let m := match l.module? with | some m => s!" {m}" | none => ""
  let fb := if l.isFallback then " fallback" else ""
  s!"{substPath subst l.path.toString} {fmtRange l.range} sel {fmtRange l.selection}{m}{fb}"

/-- An outline entry as `--symbols` prints it. -/
def fmtSymbol (s : Symbol) : String :=
  "".pushn ' ' (2 * s.depth) ++ s!"{s.name} {s.kind.name} {fmtRange s.range}"

/-- A semantic token as `--tokens` prints it. -/
def fmtToken (t : Token) : String :=
  s!"{t.line + 1}:{t.col + 1}+{t.len} {t.kind.name}"

/-- A completion kind as this tool prints it: Lean's theorems and constants are their own kinds
for the UI's icons, this tool's output (the `tests/engine` goldens) calls them `other`. -/
def completionKindName : CompletionKind → String
  | .theorem | .constant => "other"
  | k => k.name

/-- A completion item as `--complete` prints it. -/
def fmtCompletion (c : CompletionItem) : String :=
  s!"{c.label}\t{completionKindName c.kind}\t{(c.detail?.getD "").replace "\n" "⏎"}"

/-- An unjudged kind as `--decl-status` prints it: `unsafe`, `partial`, `example`, `discarded`,
`unseen`. -/
def unjudgedName : Ideil.Kernel.Verify.UnjudgedKind → String
  | .unsafeDecl => "unsafe" | .partialImpl => "partial" | .exampleCmd => "example"
  | .discardedDecl => "discarded" | .unseenCmd => "unseen"

/-- A declaration's status as `--decl-status` prints it. -/
def fmtDeclStatus (d : DeclStatus) : String :=
  let names (ns : Array Lean.Name) := ",".intercalate (ns.map toString).toList
  let kernel :=
    if d.kernel == .notRun then "" else s!" kernel={Embedded.KernelState.name d.kernel}"
  let axioms := if d.axioms.isEmpty then "" else s!" axioms={names d.axioms}"
  let consts := if d.constants.isEmpty then "" else s!" consts={names d.constants}"
  let unjudged := if d.unjudged.isEmpty then ""
    else s!" unjudged={",".intercalate (d.unjudged.map unjudgedName).toList}"
  s!"{fmtRange d.range} sel {fmtRange d.selection} {Embedded.DeclKind.name d.kind} {d.name} \
    {Embedded.DeclState.name d.status}{kernel}{axioms}{consts}{unjudged}"

/-- An audit entry: `name<TAB>kind<TAB>line<TAB>sorry=<bool><TAB>axioms=a,b<TAB>type` (1-based line,
newlines in the type as `⏎`). -/
def fmtAuditDecl (d : AuditDecl) : String :=
  let axioms := ",".intercalate (d.axioms.map toString).toList
  s!"{d.name}\t{Embedded.DeclKind.name d.kind}\t{d.line + 1}\tsorry={d.hasSorry}\taxioms={axioms}\t\
    {d.typeText.replace "\n" "⏎"}"

/-- Prints each line, or `none` when there are none. -/
def printLines (ls : Array String) : IO Unit :=
  if ls.isEmpty then IO.println "none" else for l in ls do IO.println l

/-- Edit / header change / restart sequence, printing engine-independent lines. -/
def scenario (eng : Engine) (a : Args) (text : String) : IO Bool := do
  let step (name : String) : IO Bool := do
    let t0 ← IO.monoMsNow
    let idle ← eng.waitIdle a.timeoutMs
    let ds ← eng.diagnostics
    let st ← eng.status
    if a.verbose then IO.eprintln s!"[{st.label}] {name}: {(← IO.monoMsNow) - t0}ms"
    IO.println s!"{name}: idle={idle} busy={st.busy} diags={ds.size} error={st.lastError.isSome}"
    for d in ds do IO.println s!"  {fmtDiag d}"
    return idle && st.lastError.isNone
  let mut ok ← step "open"
  eng.update 1 (text ++ "\nexample : 2 + 2 = 5 := by decide\n")
  ok := ok && (← step "edit (v1)")
  eng.update 2 text
  ok := ok && (← step "revert (v2)")
  eng.update 3 ("import Init.Data.List.Basic\n" ++ text)
  ok := ok && (← step "header change (v3)")
  eng.update 4 text
  ok := ok && (← step "header revert (v4)")
  eng.restart
  ok := ok && (← step "restart")
  return ok

/-- The line on standard error when Lake gave no answer for the file (the `project:` line before
it says why): the answers were made without the project's settings, or, for the re-check, no
verdict is given. -/
def noProjectNote : String :=
  "project: the project's settings (Lake's options for this file) were not applied"

/-- The exit code of a query that was answered without the project's settings. -/
def noProjectCode : UInt32 := 3

/-- The permit of a file named on `ideil-engine`'s command line: the user asked for this file to
be elaborated, as running `lean` on it would (`Ideil.Rt.Permit.ofInvocation`); no folder the
editor opened is involved. -/
def cliPermit (file : System.FilePath) : IO (Ideil.Rt.Permit .engine) :=
  Ideil.Rt.Permit.ofInvocation .engine s!"{file}, named on the command line"

/-- `--check` and `--export`. The in-process embedded engine unless `--engine supervised` (then
`verify` runs in the worker; `--export` needs the environment here and stays embedded). -/
def runKernel (a : Args) (file : System.FilePath) : IO UInt32 := do
  let text ← IO.FS.readFile file
  let t0 ← IO.monoMsNow
  let (eng, info) ← if a.engine == "supervised" && !a.exportOnly then
      Ideil.Project.createSupervised (← cliPermit file) file (goalTimeoutMs := a.timeoutMs)
        (interp := false)
    else
      Ideil.Project.createEmbedded (← cliPermit file) file (goalTimeoutMs := a.timeoutMs)
  let finish (code : UInt32) : IO UInt32 := do
    eng.shutdown
    return code
  -- no verdict about a file whose project settings are not known: a checker's acceptance of
  -- what was elaborated without them would read as the project's
  if let some w := info.warning? then
    IO.eprintln s!"project: {w}"
    IO.eprintln noProjectNote
    return ← finish (if a.check then 3 else 2)
  eng.openDoc file text
  unless ← eng.waitIdle a.timeoutMs do
    IO.eprintln s!"engine timeout after {a.timeoutMs} ms"
    return ← finish 2
  let t1 ← IO.monoMsNow
  if a.verbose then
    let n := match ← eng.elabResult with | some r => s!"{r.commands.size}" | none => "?"
    IO.eprintln s!"elaborated in {t1 - t0} ms, {n} commands"
  if a.exportOnly then
    let some r ← eng.elabResult
      | IO.eprintln "engine produced no environment"; return ← finish 2
    let env := r.finalEnv
    IO.print (← Ideil.Kernel.Verify.exportNdjson env (Ideil.Kernel.Verify.judgedConstants env))
    return ← finish 0
  let some v ← eng.verify a.checker 30000
    | IO.eprintln "engine produced no environment"; return ← finish 2
  IO.println v.line
  finish v.exitCode

/-- RSS of `pid` in MB (`ps -o rss=`); `none` when `ps` fails or the process is gone. -/
def rssMb? (pid : Nat) : IO (Option Nat) :=
  return (← Ideil.Rt.Proc.psSample pid 5000).map (·.1 / 1024)

/-- The worker pid in a supervised label (`supervised (pid 123) rss=80M`). -/
def labelPid? (label : String) : Option Nat :=
  match label.splitOn "(pid " with
  | _ :: rest :: _ => (String.ofList (rest.toList.takeWhile Char.isDigit)).toNat?
  | _ => none

/-- `text` with its first `import` line commented out (`-- `), or restored when it already is. -/
def toggleImport (text : String) : String := Id.run do
  let ls := text.splitOn "\n"
  let some i := ls.findIdx? fun l => l.startsWith "import " || l.startsWith "-- import "
    | return text
  let l := ls[i]!
  let l' := if l.startsWith "-- " then (l.drop 3).toString else "-- " ++ l
  return "\n".intercalate (ls.set i l')

/-- `--watch N FILE [--then FILE2]`, the watchdog test of `tests/engine/run.sh`. -/
def watch (eng : Engine) (a : Args) (n : Nat) : IO UInt32 := do
  let _ ← eng.waitIdle a.timeoutMs
  if let some f := a.then? then
    -- `IDEIL_WATCH_THEN_LINE`: the update waits (at most 60 s) until the engine is busy at that
    -- 1-based line of FILE or later, so a test of a runaway command knows the command runs
    if let some l := (← IO.getEnv "IDEIL_WATCH_THEN_LINE").bind String.toNat? then
      let deadline := (← IO.monoMsNow) + 60000
      repeat
        let st ← eng.status
        if (st.busy && st.progressLine.any (· + 1 ≥ l)) || (← IO.monoMsNow) ≥ deadline then break
        IO.sleep 50
    -- `IDEIL_WATCH_THEN_MS` waits before the update, so the watchdog has taken its baseline on
    -- FILE first
    let d := ((← IO.getEnv "IDEIL_WATCH_THEN_MS").bind String.toNat?).getD 0
    if d > 0 then IO.sleep d.toUInt32
    eng.update 1 (← IO.FS.readFile f)
  let t0 ← IO.monoMsNow
  for _ in [0:n * 4] do
    IO.sleep 250
    let st ← eng.status
    let pid := labelPid? st.label
    let cpu ← match pid with
      | some p => do
        pure (((← Ideil.Rt.Proc.psSample p).bind (·.2)).map toString |>.getD "-")
      | none => pure "-"
    let pidText := (pid.map toString).getD "-"
    IO.println
      s!"t={(← IO.monoMsNow) - t0} pid={pidText} busy={st.busy} cpu={cpu} \
        note={st.note?.getD "-"}"
    (← IO.getStdout).flush
  eng.shutdown
  return 0

/-- `--header-cycles N FILE`, the memory check of `tests/engine/run.sh`. Every header
change imports again; the supervised engine does it in a new worker, so the parent's RSS
stays flat. Exit 2 when a cycle does not reach idle. -/
def headerCycles (eng : Engine) (a : Args) (n : Nat) (text : String) : IO UInt32 := do
  let me := (← IO.Process.getPID).toNat
  let mut text := text
  let mut ok := true
  for i in [1:n + 1] do
    text := toggleImport text
    eng.update i text
    let idle ← eng.waitIdle a.timeoutMs
    ok := ok && idle
    let st ← eng.status
    let parent := match ← rssMb? me with | some m => toString m | none => "-"
    let (pid, wrss) ← match labelPid? st.label with
      | some p => pure (toString p, match ← rssMb? p with | some m => toString m | none => "-")
      | none => pure ("-", "-")
    IO.println s!"cycle {i}: parentRss={parent} workerPid={pid} workerRss={wrss}"
  eng.shutdown
  return if ok then 0 else 2

/-- Runs the query `a` against `file` and prints the answer; the exit code. -/
def run (a : Args) (file : System.FilePath) : IO UInt32 := do
  if a.check || a.exportOnly then return ← runKernel a file
  -- the features only IDEiL's own engines have (`Engine.External.Limits.ownEngineOnly`); the
  -- external engine answers the others through its server
  let ownOnly := a.declStatus || a.audit || a.hoverGoal?.isSome
  let feature := a.hover?.isSome || a.goals2?.isSome || a.def?.isSome || a.refs?.isSome ||
    a.rename?.isSome || a.tokens || a.complete?.isSome || ownOnly || a.codeActions?.isSome ||
    a.scratch?.isSome
  if a.engine == "external" && ownOnly then
    IO.println "unavailable"
    return 0
  let text ← IO.FS.readFile file
  let t0 ← IO.monoMsNow
  -- inside a Lake workspace the external server runs in the root with the project's toolchain,
  -- and the embedded engine gets Lake's search path; outside one, the server runs next to the
  -- file and embedded uses the sysroot
  let (eng, info) ← if a.engine == "external" then
      Ideil.Project.createExternal (← cliPermit file) file (goalTimeoutMs := a.timeoutMs)
    else if a.engine == "supervised" then
      -- same as embedded, in a worker; the tool's embedded engine has no `#eval` display
      Ideil.Project.createSupervised (← cliPermit file) file (goalTimeoutMs := a.timeoutMs)
        (interp := false)
    else
      Ideil.Project.createEmbedded (← cliPermit file) file (goalTimeoutMs := a.timeoutMs)
  if a.verbose then
    if let some ws := info.ws? then
      IO.eprintln s!"[project] {ws.name} at {ws.root} toolchain={ws.toolchain?.getD "-"}"
  if let some w := info.warning? then
    IO.eprintln s!"project: {w}"
    IO.eprintln noProjectNote
  try
    eng.openDoc file text
    if let some n := a.watch? then return ← watch eng a n
    let idle ← eng.waitIdle a.timeoutMs
    let t1 ← IO.monoMsNow
    let st ← eng.status
    -- the one-shot note (the built-in engine taking over from the shared-runtime worker, ...)
    if let some n := st.note? then IO.eprintln s!"engine note: {n}"
    if a.verbose then
      IO.eprintln s!"[{st.label}] idle={idle} elapsed={t1 - t0}ms lastError={st.lastError}"
    if let some e := st.lastError then
      IO.eprintln s!"engine error: {e}"
      eng.shutdown
      return 2
    unless idle do
      IO.eprintln s!"engine timeout after {a.timeoutMs} ms"
      eng.shutdown
      return 2
    -- `--then FILE2` without `--watch` opens FILE2 next in the same engine (a tab
    -- switch: the supervised engine respawns its worker with the search path computed for FILE)
    -- and every query below is about FILE2
    let file ← match a.then?, a.watch? with
      | some f2, none => do
        eng.openDoc f2 (← IO.FS.readFile f2)
        unless ← eng.waitIdle a.timeoutMs do
          IO.eprintln s!"engine timeout after {a.timeoutMs} ms (second file)"
          eng.shutdown
          return 2
        pure f2
      | _, _ => pure file
    if let some n := a.headerCycles? then return ← headerCycles eng a n text
    if a.scenario then
      let ok ← scenario eng a text
      eng.shutdown
      return if ok then 0 else 2
    if a.diags then
      for d in ← eng.diagnostics do
        IO.println (fmtDiag d)
    if let some pos := a.goals? then
      match ← eng.goalsAt pos with
      | none => IO.println "none"
      | some g =>
        if g.goals.isEmpty then IO.println "no goals"
        else IO.println ("\n---\n".intercalate g.goals.toList)
      if let some e := (← eng.status).lastError then
        IO.eprintln s!"engine error: {e}"
        eng.shutdown
        return 2
    if let some pos := a.hover? then
      match ← eng.hoverAt pos with
      | none => IO.println "none"
      | some h => IO.println (fmtHover h)
    if let some pos := a.goals2? then
      match ← eng.goalsStructuredAt pos a.width a.spans with
      | none => IO.println "none"
      | some gs => IO.println (fmtStructuredGoals gs a.spans)
    if let some pos := a.def? then
      let sys ← Ideil.Rt.sysroot
      let dir ← Ideil.Project.fileDir file
      let rootSubst := match info.ws? with
        | some ws => [(ws.root.toString, "$ROOT")]
        | none => []
      -- Lake prints real paths (`/private/tmp/…` for `/tmp/…` on macOS): match both spellings
      let withReal (ps : List (String × String)) : IO (List (String × String)) :=
        ps.flatMapM fun (d, n) => do
          let r : System.FilePath ← (IO.FS.realPath d <|> pure d)
          return if r.toString == d then [(d, n)] else [(d, n), (r.toString, n)]
      let subst ← withReal ([(sys.toString, "$SYSROOT")] ++ rootSubst ++ [(dir.toString, "$DIR")])
      let absolute (l : Location) : IO Location := do
        if l.path.toString.isEmpty || l.path.isAbsolute then return l
        return { l with path := ← Ideil.Project.absolutize l.path }
      let locs ← (← eng.definitionAt pos).mapM absolute
      printLines (locs.map (fmtLocation subst))
    if let some pos := a.refs? then
      printLines ((← eng.referencesAt pos).map fmtRange)
    if let some (pos, new) := a.rename? then
      match ← eng.renameAt pos new with
      | none => IO.println "none"
      | some es => printLines (es.map fun e => s!"{fmtRange e.range} -> {e.newText}")
    if a.symbols then
      printLines ((← eng.symbols).map fmtSymbol)
    if a.tokens then
      match ← eng.semanticTokens with
      | none => IO.println "none"
      | some ts =>
        for t in ts.tokens do IO.println (fmtToken t)
        IO.println s!"covered={ts.coveredThroughLine} complete={ts.complete}"
    if let some pos := a.complete? then
      match ← eng.completionsAt pos (resolveTop := a.top) with
      | none => IO.println "none"
      | some cs =>
        IO.println s!"incomplete={cs.isIncomplete}"
        for c in cs.items.extract 0 a.top do IO.println (fmtCompletion c)
    if a.declStatus then
      -- generated names can embed the document URI (outside a package): print it as `$URI`
      let uri := toString (← pathToUri file)
      match ← eng.declStatus with
      | none => IO.println "none"
      | some ds =>
        for d in ds.decls do IO.println ((fmtDeclStatus d).replace uri "$URI")
        IO.println s!"covered={ds.coveredThroughLine} complete={ds.complete}"
    if a.audit then
      let uri := toString (← pathToUri file)
      match ← eng.auditDecls with
      | none => IO.println "none"
      | some ds => printLines (ds.map fun d => (fmtAuditDecl d).replace uri "$URI")
    if let some (pos, g, part, l, c) := a.hoverGoal? then
      match ← eng.hoverGoalTerm pos g part l c a.width with
      | none => IO.println "none"
      | some h =>
        let sys ← Ideil.Rt.sysroot
        let dir ← Ideil.Project.fileDir file
        let rootSubst := match info.ws? with
          | some ws => [(ws.root.toString, "$ROOT")]
          | none => []
        let withReal (ps : List (String × String)) : IO (List (String × String)) :=
          ps.flatMapM fun (d, n) => do
            let r : System.FilePath ← (IO.FS.realPath d <|> pure d)
            return if r.toString == d then [(d, n)] else [(d, n), (r.toString, n)]
        let subst ←
          withReal ([(sys.toString, "$SYSROOT")] ++ rootSubst ++ [(dir.toString, "$DIR")])
        IO.println (h.kind ++ (h.name?.map (" " ++ ·)).getD "")
        IO.println h.typeText
        IO.println "---"
        if let some d := h.doc? then IO.println d.trimAscii.toString
        if let some l := h.defOf? then
          let l ← if l.path.toString.isEmpty || l.path.isAbsolute then pure l
            else pure { l with path := ← Ideil.Project.absolutize l.path }
          IO.println s!"def {fmtLocation subst l}"
    if let some pos := a.codeActions? then
      let cas ← eng.codeActionsAt ⟨pos, pos⟩
      if cas.isEmpty then IO.println "none"
      for ca in cas do
        let un := (ca.unavailable?.map (s!"\tunavailable: " ++ ·)).getD ""
        IO.println s!"{ca.title}\t{ca.kind?.getD "-"}\tpreferred={ca.isPreferred}{un}"
        for e in ca.edits do IO.println s!"  {fmtRange e.range} -> {e.newText.replace "\n" "⏎"}"
    if let some t := a.scratch? then
      let ds ← eng.evalScratch t
      printLines (ds.map fun d =>
        s!"{fmtPos d.range.start} {d.severity}: {d.message.replace "\n" "⏎"}")
    if feature then
      if let some e := (← eng.status).lastError then
        IO.eprintln s!"engine error: {e}"
        eng.shutdown
        return 2
    eng.shutdown
    return if info.warning?.isSome then noProjectCode else 0
  catch e =>
    -- a feature the project's server does not answer: its message, not a failure
    let some why := Ideil.Engine.External.Limits.unavailableText? e | throw e
    IO.println s!"unavailable: {why}"
    eng.shutdown
    return 0

/-- The worker's answer to `Req.autoBlueprint` (`Ideil.Project.AutoBlueprintCore.extract`), the
request `Worker.serve` hands to its caller; `none` for every other request. `plugins` (the
worker's `--plugin` arguments) are loaded first, as the import of Lean's server loads them, when
this process can host them (`Embedded.takePlugins`: the shared-runtime worker), so the
precompiled packages' initialisers and elaborators run natively. -/
def autoBlueprintHandler (permit : Ideil.Rt.Permit .engine)
    (plugins : Array System.FilePath := #[]) : Protocol.Req → Option (IO Protocol.Resp)
  | .autoBlueprint modules own out compat => some do
    let ps ← Ideil.Engine.Embedded.takePlugins plugins
    unless ps.isEmpty do
      unsafe Lean.enableInitializersExecution
      Lean.withImporting do
        for p in ps do permit.loadPlugin p
    let req : Ideil.Project.AutoBlueprintCore.Request :=
      { modules, own, out := out.toString, compat }
    let r ← unsafe Ideil.Project.AutoBlueprintCore.extract req
    let n := r.modules.foldl (· + ·.nodes.size) 0
    return .autoBlueprint r.modules.size n r.importMs r.extractMs
  | _ => none

/-- `--auto-blueprint DIR [--force] [--compat] [--dump FILE]` (see the module docstring). -/
def autoBlueprint (args : List String) : IO UInt32 := do
  let rec parse (dir? : Option String) (o : Ideil.Project.AutoBlueprint.Options)
      (dump? : Option String) : List String →
      Except String (Option String × Ideil.Project.AutoBlueprint.Options × Option String)
    | [] => .ok (dir?, o, dump?)
    | "--force" :: rest => parse dir? { o with force := true } dump? rest
    | "--compat" :: rest => parse dir? { o with compat := true } dump? rest
    | "--dump" :: f :: rest => parse dir? o (some f) rest
    | x :: rest => if dir?.isNone && !x.startsWith "--" then parse (some x) o dump? rest
      else .error s!"unexpected argument '{x}'"
  let parsed := parse none {} none args
  let .ok (some dir, opts, dump?) := parsed
    | if let .error e := parsed then IO.eprintln e
      IO.eprintln usage
      return 1
  let (s, entries) ← Ideil.Project.AutoBlueprint.run dir opts
  IO.println s!"root: {s.root}"
  if s.refused then
    IO.println s!"message: {s.message}"
    return 3
  IO.println s!"route: {s.route}"
  IO.println s!"modules: {s.extracted + s.cached} (extracted {s.extracted}, cached {s.cached}); \
    documents {s.documents.size}; skipped {s.skipped.size}; unbuilt {s.unbuilt.size}"
  IO.println s!"declarations: {s.declarations}; edges: {s.statementEdges + s.proofEdges} \
    (statement {s.statementEdges}, proof {s.proofEdges}); sorry-here {s.sorryHere}; \
    depends-on-sorry {s.dependsOnSorry}"
  IO.println s!"data: {(s.dir.map toString).getD "memory"}"
  if opts.compat then
    let cs := entries.filterMap (·.data.compat)
    let d := cs.foldl (· + ·.declarations.size) 0
    let e := cs.foldl (· + ·.edges.size) 0
    IO.println s!"compat: declarations {d}; edges {e}"
  IO.println s!"timing: import {s.importMs} ms; extract {s.extractMs} ms; total {s.totalMs} ms"
  for (m, why) in s.skipped do IO.println s!"skipped: {m} ({why})"
  for m in s.unbuilt do IO.println s!"unbuilt: {m}"
  if let some f := dump? then
    Ideil.Rt.IO.writeFile f (Lean.toJson entries).compress
  unless s.ok do
    IO.println s!"message: {s.message}"
    return 2
  return 0

/-- `--code-site DIR [--force]`: the generated blueprint site of the project at `DIR`
(`Ideil.Project.CodeSite.generate`): the message line, where the data and the site are, and how
many declarations got an informal statement from each source; while another generation of the
project runs, a line on standard error says for whom it waits. Exit 0 when the site was
generated, 3 when workspace trust refused it, 2 otherwise. -/
def codeSite (args : List String) : IO UInt32 := do
  let (dir?, force) := args.foldl (init := (none, false)) fun (d, f) a =>
    if a == "--force" then (d, true) else if d.isNone && !a.startsWith "--" then (some a, f)
    else (d, f)
  let some dir := dir? | IO.eprintln "usage: ideil-engine --code-site DIR [--force]"; return 1
  -- another running generation of the project: say for whom this one waits, then wait
  let r ← Ideil.Project.CodeSite.generate dir force (onBusy := fun o => do
    IO.eprintln s!"waiting for another generation of this site \
      ({(o.map (·.describe)).getD "another process"})"
    pure true)
  IO.println s!"message: {r.message}"
  let c := r.counts
  IO.println s!"statements: blueprint {c.manifest}; tex {c.tex}; attribute {c.attr}; \
    docstring {c.docstring}; none {c.missing}"
  if let some d := r.dir? then IO.println s!"site: {d}"
  return if r.refused then 3 else if r.ok then 0 else 2

/-- `--create-blueprint DIR [--folder NAME]`: the blueprint written from the project's generated
site (`Ideil.Project.Scaffold.create`); see the module docstring for the output and exit codes.
Workspace trust is checked first, as for the command. -/
def createBlueprint (args : List String) : IO UInt32 := do
  let (dir?, folder?) := args.foldl (init := ((none : Option String), (none : Option String)))
    fun (d, f) a => if d.isNone && !a.startsWith "--" then (some a, f) else (d, f)
  let folder? := match args.dropWhile (· != "--folder") with
    | _ :: n :: _ => some n
    | _ => folder?
  let some dir := dir? | IO.eprintln "usage: ideil-engine --create-blueprint DIR [--folder NAME]"
                         return 1
  unless (← Ideil.Project.Trust.forWorkspace dir).permits Ideil.UI.Effect.blueprint do
    IO.println s!"message: {Ideil.UI.Trust.refusal .blueprint}"
    return 3
  match ← Ideil.Project.Scaffold.create dir folder? with
  | .created d m => IO.println s!"created: {d}"; IO.println s!"message: {m}"; return 0
  | .ask d free => IO.println s!"exists: {d}"; IO.println s!"free: {free}"; return 4
  | .refused m => IO.println s!"message: {m}"; return 2

/-- `ideil-engine --serve …`, the supervised engine's worker. Never returns: it ends
the process (exit 0 on `shutdown`/EOF, 3 for the test build's fault `worker-exit-on-goals`). Its
threads run
at user-initiated's priority, or utility's once the parent parks it (`Ideil.Rt.Qos`). -/
def serve (args : List String) : IO UInt32 := do
  match Ideil.Engine.Worker.parseArgs {} args with
  | .error e =>
    IO.eprintln e
    return 1
  | .ok wa =>
    -- before `hello`: the parent sends the park signals only after it
    Ideil.Rt.Qos.keepWorkerClass
    -- a worker's permit is its start: the supervisor that started it held the folder's permit
    -- (`Supervised.State.gate`); the worker reads no trust store of its own
    let permit ← Ideil.Rt.Permit.ofInvocation .engine "a worker started by its supervisor"
    Ideil.Engine.Worker.serve permit wa (← IO.Process.getPID).toNat
      (fun c => IO.Process.exit c) (extra := autoBlueprintHandler permit wa.plugins)
    return 0

/-- `--runtime-pins`: the runtime libraries IDEiL was built against, one `<name> <bytes>
<sha256>` line each (`SharedRuntime.buildPins`). -/
def runtimePins : IO UInt32 := do
  for p in Ideil.Engine.SharedRuntime.buildPins do IO.println s!"{p.name} {p.bytes} {p.sha256}"
  return 0

/-- `--runtime-check [DIR]`: the shared-runtime worker's check of the toolchain's runtime
libraries in `DIR` (default: IDEiL's toolchain's `lib/lean`), made twice as a supervisor makes
it (the second answered from the kept verdict): `verdict=<ok|missing|mismatch> hashed=<bool>
ms=<elapsed>` per check, then the reason. Exit 0 when the libraries match, 1 otherwise. -/
def runtimeCheck (dir? : Option String) : IO UInt32 := do
  let dir ← match dir? with
    | some d => pure (System.FilePath.mk d)
    | none => pure ((← Ideil.Rt.sysroot) / "lib" / "lean")
  let mut last := Ideil.Engine.SharedRuntime.Verdict.ok
  for _ in [0:2] do
    let t0 ← IO.monoNanosNow
    let (v, hashed) ← Ideil.Engine.SharedRuntime.check dir
    let us := ((← IO.monoNanosNow) - t0) / 1000
    let name := match v with | .ok => "ok" | .missing _ => "missing" | .mismatch .. => "mismatch"
    IO.println s!"verdict={name} hashed={hashed} ms={us / 1000}.{us % 1000 / 100}"
    last := v
  if let some why := last.why? then IO.println why
  return if last == .ok then 0 else 1

/-- `--check-export EXPORT NAMES`: the export `EXPORT` another program wrote, judged by the
re-check's rule for the constants `NAMES` lists (one printed name per line,
`Ideil.Kernel.Verify.checkExport`); the verdict line, and the exit code of `--check`. -/
def checkExport (file names : System.FilePath) : IO UInt32 := do
  let want := ((← Ideil.Rt.IO.readFile names).splitOn "\n").toArray.filter (!·.isEmpty)
  let v ← Ideil.Kernel.Verify.checkExport file want
  IO.println v.line
  return v.exitCode

/-- The engine program's entry: `--serve` runs the worker, anything else one query (`run`). The
roots call it: `EngineProductMain.lean` (the `ideil-engine` that ships) and `EngineTestMain.lean`
(`ideil-engine-hooks`, with the test hooks installed first). -/
def engineMain (args : List String) : IO UInt32 := do
  -- the build identity (`Ideil.versionLine`) and the usage text, on stdout
  if args == ["--version"] then IO.println s!"IDEiL {Ideil.versionLine}"; return 0
  if args == ["--help"] then IO.println usage; return 0
  if let "--serve" :: rest := args then return ← serve rest
  -- a failure of a folder command is reported like a query's: one line, exit status 2
  let guarded (act : IO UInt32) : IO UInt32 := do
    try act
    catch e =>
      IO.eprintln s!"engine failure: {e}"
      return 2
  if let "--auto-blueprint" :: rest := args then return ← guarded (autoBlueprint rest)
  if let "--code-site" :: rest := args then return ← guarded (codeSite rest)
  if let "--create-blueprint" :: rest := args then return ← guarded (createBlueprint rest)
  if args == ["--runtime-pins"] then return ← runtimePins
  if let "--runtime-check" :: rest := args then return ← guarded (runtimeCheck rest.head?)
  if let ["--check-export", file, names] := args then return ← guarded (checkExport file names)
  match parseArgs {} args with
  | .error e =>
    IO.eprintln e
    IO.eprintln usage
    return 1
  | .ok a =>
    let some file := a.file? | IO.eprintln usage; return 1
    try
      run a file
    catch e =>
      IO.eprintln s!"engine failure: {e}"
      return 2
