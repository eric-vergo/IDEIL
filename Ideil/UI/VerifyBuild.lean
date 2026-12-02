/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen

/-!
# Verify This Build: the report and its text

The types and the text of **Help: Verify This Build**. They are at the bottom of the UI core, so
that `AppMsg`, `AppJob` and `State` can name them.

* The shell does the check itself (it reads the two build manifests of the app, and hashes its
  files): `Ideil.Project.BuildVerify`.
* The reducer side (the dialog, its progress and Cancel) is `Ideil/UI/RunVerify.lean`.
* `ideil --verify-build` prints the same text (`Report.text`).

A report has one `Group` for each kind of file, in this order:

1. the source that the app includes;
2. the build record (`BUILD-INPUTS.json`);
3. the programs;
4. the other files;
5. the manual;
6. the terminal editor next to the app;
7. the signature.

Each group tells if it matches, and how many files it covers. When it is different, it tells its
first problem (a path and what is wrong with it). `Report.text` lists each problem.

The report says what the check can show (`scopeLine`): damage, and changes by anyone who does not
sign the app again. It cannot show a change by someone who can sign the app again, because the
signature is ad hoc.

The printed form is safe for a terminal. Each character of `Report.text` goes through the rule of
the terminal UI (`Ideil.Term.Screen.safeChar`). Thus a file name that the app holds cannot send a
control sequence (`safeLine`).

The runtime libraries of the Lean toolchain are not part of the app. The engine checks them against
the hashes recorded at build time, when it starts (`Ideil.Engine.SharedRuntime`). The report says so
in one line (`runtimeLine`).
-/

namespace Ideil.UI.VerifyBuild

/-- What a group's check found. -/
inductive Verdict where
  /-- Every file of the group is as the manifests record it. -/
  | matches
  /-- At least one problem. -/
  | differs
  /-- Not in this app (no manual, no terminal editor beside it): nothing to check. -/
  | absent
  /-- IDEiL cannot check it here (there is no `codesign` on this system). -/
  | notChecked
deriving Repr, BEq, Inhabited

/-- The word a report shows for `v`. -/
def Verdict.word : Verdict → String
  | .matches => "matches"
  | .differs => "differs"
  | .absent => "absent"
  | .notChecked => "not checked"

/-- One kind of file of the app and what its check found. -/
structure Group where
  /-- The group's name (`Source`, `Programs`, …). -/
  name : String
  /-- What the check found. -/
  verdict : Verdict
  /-- One line about the group: its file count, or what it records. -/
  detail : String
  /-- Its problems, each `<path>: <what is wrong>`, in path order (at most `maxProblems`). -/
  problems : Array String := #[]
  /-- How many problems there were (it is possible that this is more than `problems.size`). -/
  count : Nat := 0
deriving Repr, BEq, Inhabited

/-- The problems that a group keeps by name. It counts the others. -/
def maxProblems : Nat := 200

/-- Adds problem `p` to `g` (kept when there is room, and always counted). The group is then
different. -/
def Group.add (g : Group) (p : String) : Group :=
  { g with verdict := .differs, count := g.count + 1,
           problems := if g.problems.size < maxProblems then g.problems.push p else g.problems }

/-- The result of one check of an app. -/
structure Report where
  /-- The app that was checked (its path), `""` when none was found. -/
  app : String := ""
  /-- The build identity the app's `Info.plist` names, `""` when it names none. -/
  identity : String := ""
  /-- The groups, in report order. -/
  groups : Array Group := #[]
  /-- Why IDEiL checked nothing (no app, a damaged manifest), when that is so. -/
  error? : Option String := none
  /-- True if the check was cancelled before it ended. -/
  cancelled : Bool := false
deriving Repr, BEq, Inhabited

/-- The progress of a running check: the files and bytes done, of those to hash. -/
structure Progress where
  /-- Files hashed so far. -/
  done : Nat := 0
  /-- Files to hash. -/
  total : Nat := 0
  /-- Bytes hashed so far. -/
  bytesDone : Nat := 0
  /-- Bytes to hash (as the manifest records them). -/
  bytesTotal : Nat := 0
  /-- What IDEiL checks now (`the files`, `the signature`). -/
  phase : String := "the files"
deriving Repr, BEq, Inhabited

/-- The record of the reducer for the check: the id of the last check that started, and `true` if it
runs. -/
structure RunState where
  /-- The id of the last check. Each start takes the next id, and the answers of an older id are
  removed. -/
  run : Nat := 0
  /-- True if that check still runs. -/
  active : Bool := false
deriving Repr, BEq, Inhabited

/-- The dialog's title (also how the reducer knows its dialog is the one up). -/
def title : String := "Verify This Build"

/-- The line about the Lean toolchain's runtime, which is not part of the app. -/
def runtimeLine : String :=
  "The Lean toolchain's runtime is not in the app: the engine checks it each time it starts."

/-- What a match shows and what it does not: the signature is ad hoc, with no signer to check. -/
def scopeLine : String :=
  "It finds damage and any change made without signing again; the signature is ad hoc, so \
  someone who can change the app and sign it again can make it match."

/-- `l` as the terminal UI shows it (`Ideil.Term.Screen.safeChar` for each character). It has no
control character (C0, DEL, C1), and no bidirectional or invisible character. Thus a printed line
cannot move the cursor, change the title of the terminal, clear the screen or change the order of
what follows. -/
def safeLine (l : String) : String := l.map Ideil.Term.Screen.safeChar

/-- Where the manual says more (the toolchain check included). -/
def manualLine : String := "Details: Help ▸ Documentation ▸ This Build."

/-- `n` with a comma every three digits (`1,234,567`). -/
def commas (n : Nat) : String :=
  let s := toString n
  let cs := s.toList.reverse
  let rec go : List Char → Nat → List Char
    | [], _ => []
    | c :: rest, i => (if i > 0 && i % 3 == 0 then [',', c] else [c]) ++ go rest (i + 1)
  String.ofList (go cs 0).reverse

/-- `n` files, singular for one. -/
def files (n : Nat) : String := s!"{commas n} file{if n == 1 then "" else "s"}"

/-- Bytes as whole megabytes (10⁶ bytes), at least `0 MB`. -/
def mb (b : Nat) : String := s!"{commas (b / 1000000)} MB"

/-- `p` cut to at most `w` characters. It keeps its end (the file name), after a `…` at the start.
-/
def clip (p : String) (w : Nat) : String :=
  if p.length ≤ w then p else "…" ++ (p.drop (p.length - (w - min w 1))).toString

/-- `s` cut to at most `w` characters. It keeps its start, with a `…` at the end when it is cut. -/
def clipEnd (s : String) (w : Nat) : String :=
  if s.length ≤ w then s else (s.take (w - min w 1)).toString ++ "…"

/-- `s` as lines of at most `w` characters, broken between words (a word longer than `w` is cut
by `clip`). -/
def wrap (s : String) (w : Nat) : Array String := Id.run do
  let mut out := #[]
  let mut line := ""
  for word in (s.splitOn " ").filter (!·.isEmpty) do
    if line.isEmpty then line := word
    else if line.length + 1 + word.length ≤ w then line := line ++ " " ++ word
    else
      out := out.push (clip line w)
      line := word
  return out.push (clip line w)

namespace Report

/-- Every problem of every group. -/
def problemCount (r : Report) : Nat := r.groups.foldl (· + ·.count) 0

/-- True if the check ran to its end, and found nothing wrong. -/
def ok (r : Report) : Bool := r.error?.isNone && !r.cancelled && r.problemCount == 0

/-- The names of the groups that IDEiL cannot check here (`Verdict.notChecked`). -/
def unchecked (r : Report) : Array String :=
  (r.groups.filter (·.verdict == .notChecked)).map (·.name)

/-- The first line of the report: the verdict. A match with groups that IDEiL cannot check here
names those groups. IDEiL never says "matches" of what it did not check. -/
def headline (r : Report) : String :=
  if r.cancelled then "Verify This Build was cancelled; nothing was concluded."
  else match r.error? with
  | some e => s!"This build could not be verified: {e}"
  | none =>
    let n := r.problemCount
    let u := r.unchecked
    if n == 0 && !u.isEmpty then
      s!"This build matches its build manifests in what was checked; not checked here: \
        {", ".intercalate u.toList}."
    else if n == 0 then "This build matches its build manifests."
    else s!"This build differs from its build manifests: {commas n} problem\
      {if n == 1 then "" else "s"}."

/-- The message line's short form of the verdict. A match with groups not checked here says that
first ("1 not checked, the rest matches"), so a cut never leaves "matches" alone. -/
def short (r : Report) : String :=
  if r.cancelled then "Verify This Build: cancelled"
  else if r.error?.isSome then "Verify This Build: could not verify"
  else if r.ok && !r.unchecked.isEmpty then
    s!"Verify This Build: {commas r.unchecked.size} not checked, the rest matches"
  else if r.ok then "Verify This Build: matches"
  else s!"Verify This Build: differs ({commas r.problemCount})"

/-- A group's line: its name padded to a column, the verdict, the detail. -/
def groupLine (g : Group) : String :=
  let name := g.name ++ String.ofList (List.replicate (16 - min 16 g.name.length) ' ')
  let v := g.verdict.word
  s!"{name}{v}{String.ofList (List.replicate (12 - min 12 v.length) ' ')}{g.detail}"

/-- The character columns where `groupLine`'s verdict and detail start (the dialog's table
stops, `Dialog.stops`). -/
def groupStops : Array Nat := #[16, 28]

/-- The body of the dialog, each line at most `w` characters. It has the verdict, the identity, and
one line for each group (and under a group that is different, its first problem). Then come the
runtime line, and where to read more. -/
def lines (r : Report) (w : Nat := 76) : Array String := Id.run do
  let mut out := wrap r.headline w
  if !r.identity.isEmpty then out := out ++ wrap s!"Identity: {r.identity}" w
  if r.error?.isNone && !r.cancelled then
    out := out.push ""
    for g in r.groups do
      out := out.push (clipEnd (groupLine g) w)
      if let some p := g.problems[0]? then
        let more := if g.count > 1 then s!" (and {commas (g.count - 1)} more)" else ""
        out := out.push ("  first: " ++ clip s!"{p}{more}" (w - min w 9))
  return out.push "" ++ wrap scopeLine w ++ wrap runtimeLine w ++ wrap manualLine w

/-- The whole report as text (`ideil --verify-build`): the verdict, the app and its identity, and
each group with each problem that it kept. Then what a match shows, and the runtime line. Each line
is safe for a terminal (`safeLine`), because the paths, the path of the app and the identity come
from outside. -/
def text (r : Report) : String := Id.run do
  let mut out := #[r.headline]
  if !r.app.isEmpty then out := out.push s!"App: {r.app}"
  if !r.identity.isEmpty then out := out.push s!"Identity: {r.identity}"
  for g in r.groups do
    out := out.push (groupLine g)
    for p in g.problems do out := out.push s!"  {p}"
    if g.count > g.problems.size then
      out := out.push s!"  … and {commas (g.count - g.problems.size)} more"
  out := out.push scopeLine
  out := out.push runtimeLine
  return "\n".intercalate (out.map safeLine).toList

end Report

/-- The body of the dialog when the check runs, each line at most `w` characters. -/
def Progress.lines (p : Progress) (w : Nat := 76) : Array String :=
  #["Checking this app against its build manifests…",
    if p.total == 0 then "Reading the build manifests…"
    else if p.phase != "the files" then s!"Checking {p.phase}…"
    else clipEnd s!"Checking the files: {commas p.done} of {files p.total} · \
      {mb p.bytesDone} of {mb p.bytesTotal}" w,
    ""] ++ wrap runtimeLine w

end Ideil.UI.VerifyBuild
