/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen

/-!
# Verify This Build: the report and its text

The types and the text of **Help: Verify This Build**, at the bottom of the UI core so that
`AppMsg`, `AppJob` and `State` can name them. The check itself (reading the app's two build
manifests, hashing its files) is the shell's, `Ideil.Project.BuildVerify`; the reducer's side (the
dialog, its progress and Cancel) is `Ideil/UI/RunVerify.lean`; `ideil --verify-build` prints the
same text (`Report.text`).

A report has one `Group` per kind of file, in this order: the source the app ships, the build
record (`BUILD-INPUTS.json`), the programs, the other files, the manual, the terminal editor beside
the app and the signature. Each group says whether it matches, how many files it covers and, when
it differs, its first problem (a path and what is wrong with it); `Report.text` lists every
problem.

What the check can show is said in the report (`scopeLine`): damage, and changes by anyone who
does not sign the app again; not a change by someone who can sign it again, since the signature is
ad hoc. The printed form is safe for a terminal: every character of `Report.text` goes through the
terminal UI's rule (`Ideil.Term.Screen.safeChar`), so a file name the app holds cannot send a
control sequence (`safeLine`).

The Lean toolchain's runtime libraries are not part of the app: the engine checks them against the
hashes recorded at build time when it starts (`Ideil.Engine.SharedRuntime`), and the report says
so in one line (`runtimeLine`).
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
  /-- Could not be checked here (no `codesign` on this system). -/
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
  /-- How many problems there were (may exceed `problems.size`). -/
  count : Nat := 0
deriving Repr, BEq, Inhabited

/-- The problems a group keeps by name; the rest are counted. -/
def maxProblems : Nat := 200

/-- Add problem `p` to `g` (kept when there is room, always counted); the group then differs. -/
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
  /-- Why nothing could be checked (no app, a damaged manifest), when that is so. -/
  error? : Option String := none
  /-- The check was cancelled before it ended. -/
  cancelled : Bool := false
deriving Repr, BEq, Inhabited

/-- How far a running check is: files and bytes done of those to hash. -/
structure Progress where
  /-- Files hashed so far. -/
  done : Nat := 0
  /-- Files to hash. -/
  total : Nat := 0
  /-- Bytes hashed so far. -/
  bytesDone : Nat := 0
  /-- Bytes to hash (as the manifest records them). -/
  bytesTotal : Nat := 0
  /-- What is being checked now (`the files`, `the signature`). -/
  phase : String := "the files"
deriving Repr, BEq, Inhabited

/-- The reducer's record of the check: the id of the last one started, and whether it runs. -/
structure RunState where
  /-- The last check's id (each start takes the next one; answers of an older id are dropped). -/
  run : Nat := 0
  /-- Whether that check is still running. -/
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

/-- `l` as the terminal UI shows it (`Ideil.Term.Screen.safeChar` for every character): no
control character (C0, DEL, C1), no bidirectional or invisible character, so a printed line cannot
move the cursor, retitle the terminal, clear the screen or reorder what follows. -/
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

/-- `p` cut to at most `w` characters, keeping its end (the file name) after a leading `…`. -/
def clip (p : String) (w : Nat) : String :=
  if p.length ≤ w then p else "…" ++ (p.drop (p.length - (w - min w 1))).toString

/-- `s` cut to at most `w` characters, keeping its start, with a trailing `…` when cut. -/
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

/-- Whether the check ran to its end and found nothing wrong. -/
def ok (r : Report) : Bool := r.error?.isNone && !r.cancelled && r.problemCount == 0

/-- The names of the groups that could not be checked here (`Verdict.notChecked`). -/
def unchecked (r : Report) : Array String :=
  (r.groups.filter (·.verdict == .notChecked)).map (·.name)

/-- The report's first line: the verdict. A match with groups that could not be checked here
names them: "matches" is never said of what was not checked. -/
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

/-- The dialog's body, each line at most `w` characters: the verdict, the identity, one line per
group (and under a group that differs, its first problem), the runtime line, where to read more. -/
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

/-- The whole report as text (`ideil --verify-build`): the verdict, the app and its identity, every
group with every problem it kept, what a match shows and the runtime line; every line safe for a
terminal (`safeLine`: the paths, the app's path and the identity come from outside). -/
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

/-- The dialog's body while the check runs, each line at most `w` characters. -/
def Progress.lines (p : Progress) (w : Nat := 76) : Array String :=
  #["Checking this app against its build manifests…",
    if p.total == 0 then "Reading the build manifests…"
    else if p.phase != "the files" then s!"Checking {p.phase}…"
    else clipEnd s!"Checking the files: {commas p.done} of {files p.total} · \
      {mb p.bytesDone} of {mb p.bytesTotal}" w,
    ""] ++ wrap runtimeLine w

end Ideil.UI.VerifyBuild
