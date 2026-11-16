/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.HashMap
import Std.Data.HashSet
import LeanTests.Support.Check
import LeanTests.Support.Units

/-!
# Every test entry point is run by a gate

Run from `LeanTests/Gui.lean`'s `main`. A test module's checks run only when a test main calls
them: a module whose `run` is called only under a selector (`IDEIL_<X>_ONLY=1`, an engine-suite
flag) passes when selected and is run by no gate, so a regression of what it pins goes unseen. This
check reads the sources under `LeanTests/` and fails, by name, on every **entry point** that no
main reaches:

* an entry point is a public `def` at the top level whose last name component is `run` or
  contains `timing` (any case), taking a check callback (`Check`, a `Result` counter or a
  `(passed, failed)` pair) and returning `IO Unit`;
* a main's **unit lines** are the lines of its body indented two spaces that are not a selector or
  a binding (not `if`, `let`, `match`, `return`, `for`, `unless`, `else`, nor a comment): the units
  of a `units% do` main (`LeanTests/Support/Units.lean`) and the default path of the engine suite;
* an entry point is **claimed** when a unit line names it, or names a declaration whose body names
  it, and so on: a name in a body is resolved as written (its full name, or its last two or more
  components) or, when bare, in the body's own namespace; a name in a comment names nothing;
* `gateSelectors` names the entry points a gate runs through a selector of its own (a stage of
  `scripts/qa.sh` or a row of `scripts/accept.sh`), each with that gate.

The reading is textual (a declaration starts at column 0; its body is what follows up to the next
line at column 0), which is how the test modules are written. A self-test runs the same reading
over a planted tree: a module run only under a selector is reported by name, one reached through
another module's `run` is not.
-/

namespace LeanTests.TestEntryPoints

open LeanTests.Support (Check)

/-- One top-level declaration of a test source: its full name, file and line, its signature (the
text before the first `:=`), the namespace it sits in, whether it is private, and the names its
text uses. -/
structure Decl where
  /-- The full name (`ThFixes.run`). -/
  name : String
  /-- The source file, relative to the checkout. -/
  file : String
  /-- The 1-based line of the `def`. -/
  line : Nat
  /-- The text before the first `:=` (the signature). -/
  sig : String
  /-- The namespace it was declared in (`""` at the root). -/
  ns : String
  /-- Declared `private`. -/
  priv : Bool
  /-- The names used in its text. -/
  uses : Array String

/-- Whether `c` may be part of a name as the test sources write them. -/
def nameChar (c : Char) : Bool := c.isAlphanum || c == '_' || c == '.' || c == '\'' || c == '!' ||
  c == '?'

/-- The names in `s`: maximal runs of `nameChar`, without leading or trailing dots, starting with
a letter or `_`. -/
def names (s : String) : Array String := Id.run do
  let mut out : Array String := #[]
  let mut cur : String := ""
  for c in s.toList ++ [' '] do
    if nameChar c then cur := cur.push c
    else
      let t := (cur.dropWhile (· == '.')).toString
      let t := (t.dropEndWhile (· == '.')).toString
      if t.front.isAlpha || t.front == '_' then out := out.push t
      cur := ""
  return out

/-- The words that start a main's line that is no unit line. -/
def notUnitWords : List String :=
  ["if", "let", "match", "return", "for", "unless", "else", "|", "have", "try", "catch",
   "finally"]

/-- `def` lines: the declared name after the modifiers, and whether it is private; `none` for any
other line. -/
def defLine? (l : String) : Option (String × Bool) := Id.run do
  let ws := (l.splitOn " ").filter (!·.isEmpty)
  let mods := ["private", "protected", "partial", "noncomputable", "unsafe", "nonrec"]
  let rest := ws.dropWhile fun w => mods.contains w || w.startsWith "@["
  match rest with
  | "def" :: n :: _ => return some (n, ws.contains "private")
  | _ => return none

/-- The top-level declarations of one source file `file` with text `text`, and the unit lines of
its `main` when it has one. -/
def parse (file text : String) : Array Decl × Array String := Id.run do
  let mut nss : List String := []
  let mut out : Array Decl := #[]
  let mut units : Array String := #[]
  let mut cur : Option (String × Bool × Nat × String) := none
  let mut buf : Array String := #[]
  let mut inMain := false
  let lines := text.splitOn "\n"
  let ns (l : List String) := ".".intercalate l.reverse
  let close (cur : Option (String × Bool × Nat × String)) (buf : Array String)
      (out : Array Decl) : Array Decl :=
    match cur with
    | some (n, p, ln, nsp) =>
      let body := "\n".intercalate buf.toList
      let sig := (body.splitOn ":=").headD body
      let full := if nsp.isEmpty then n else nsp ++ "." ++ n
      out.push { name := full, file, line := ln, sig, ns := nsp, priv := p, uses := names body }
    | none => out
  for h : i in [0:lines.length] do
    let l := lines[i]
    if l.isEmpty || l.startsWith " " || l.startsWith "--" then
      -- the code of the line, without its comment (a comment's words name nothing)
      let c := (l.splitOn "--").headD l
      if cur.isSome then buf := buf.push c
      if inMain && c.startsWith "  " && !c.startsWith "   " then
        let w := ((c.drop 2).toString.splitOn " ").headD ""
        if !notUnitWords.contains w && !w.isEmpty then units := units.push c
      continue
    -- a line at column 0 ends the declaration before it
    out := close cur buf out
    cur := none
    buf := #[]
    inMain := false
    if l.startsWith "namespace " then
      nss := ((l.drop 10).trimAscii.toString) :: nss
    else if l.startsWith "end " then
      let e := (l.drop 4).trimAscii.toString
      if nss.headD "" == e then nss := nss.tail
    else if let some (n, p) := defLine? l then
      cur := some (n, p, i + 1, ns nss)
      buf := #[l]
      inMain := n == "main"
  out := close cur buf out
  return (out, units)

/-- Whether `d` is an entry point: public, its last name component `run` or holding `timing`,
taking a check callback and returning `IO Unit`. -/
def Decl.isEntry (d : Decl) : Bool :=
  let last := ((d.name.splitOn ".").getLast?.getD d.name)
  let has (s t : String) := (s.splitOn t).length > 1
  !d.priv && (last == "run" || has last.toLower "timing") &&
    (has d.sig "Check" || has d.sig "Result" || has d.sig "(Nat × Nat)") && has d.sig "IO Unit"

/-- The keys a declaration is found by: its full name and every suffix of two or more
components. -/
def keys (n : String) : List String :=
  let ps := n.splitOn "."
  (List.range (max 1 (ps.length - 1))).map fun k => ".".intercalate (ps.drop k)

/-- The entry points of `files` (path and text) that no main's unit line reaches, minus those
in `allowed`: by name, with their file and line. -/
def unclaimed (files : Array (String × String)) (allowed : List String) :
    Array (String × String × Nat) := Id.run do
  let mut decls : Array Decl := #[]
  let mut roots : Array String := #[]
  for (f, t) in files do
    let (ds, us) := parse f t
    decls := decls ++ ds
    roots := roots ++ us.flatMap names
  let mut byKey : Std.HashMap String (Array Nat) := {}
  for h : i in [0:decls.size] do
    for k in keys decls[i].name do
      byKey := byKey.insert k ((byKey.getD k #[]).push i)
  -- the declarations a name in the body of a declaration in namespace `ns` may mean
  let resolve (ns : String) (t : String) : Array Nat :=
    if (t.splitOn ".").length > 1 then byKey.getD t #[]
    else if ns.isEmpty then byKey.getD t #[]
    else byKey.getD (ns ++ "." ++ t) #[]
  let mut seen : Std.HashSet Nat := {}
  -- a unit line's bare name means a declaration at the root (`coreChecks r`)
  let mut todo : Array Nat := roots.flatMap fun t => byKey.getD t #[]
  let mut fuel := decls.size + 1
  while fuel > 0 && !todo.isEmpty do
    fuel := fuel - 1
    let mut next : Array Nat := #[]
    for i in todo do
      if seen.contains i then continue
      seen := seen.insert i
      if let some d := decls[i]? then
        for t in d.uses do
          for j in resolve d.ns t do
            if !seen.contains j then next := next.push j
    todo := next
  let mut out : Array (String × String × Nat) := #[]
  for h : i in [0:decls.size] do
    let d := decls[i]
    if d.isEntry && !seen.contains i && !allowed.contains d.name then
      out := out.push (d.name, d.file, d.line)
  return out

/-- The entry points a gate runs through a selector of its own, each with that gate (none today:
every entry point is on a main's unit lines). A row must name an entry point that no unit line
reaches. -/
def gateSelectors : List (String × String) := []

/-- The `.lean` files under `dir`, with their paths as written from the checkout. -/
partial def sources (dir : System.FilePath) : IO (Array (String × String)) := do
  let mut out := #[]
  for e in ← dir.readDir do
    if ← e.path.isDir then out := out ++ (← sources e.path)
    else if e.path.extension == some "lean" then
      out := out.push (e.path.toString, ← IO.FS.readFile e.path)
  return out

/-- The planted tree of the self-test: a main with two unit lines (one with a comment naming what it
does not run), a module run through another module's `run`, a module run only under a selector, a
timing entry point no line names, and a private `run`. -/
def planted : Array (String × String) :=
  #[("T/Main.lean", "def main : IO UInt32 := units% do\n  let r ← IO.mkRef 0\n" ++
      "  if let some c ← onlyB r ck then return c\n  A.run ck  -- not B.run, nor main\n" ++
      "  coreChecks r\n  return 0\n" ++
      "def coreChecks (r : IO.Ref Result) : IO Unit := do\n  pure ()\n" ++
      "def onlyB (r : IO.Ref Result) (ck : Check) : IO (Option UInt32) := do\n  B.run ck\n" ++
      "  return none\n"),
    ("T/A.lean", "namespace A\n/-- doc -/\ndef run (ck : Check) : IO Unit := do\n  part ck\n" ++
      "  C.run ck\ndef part (ck : Check) : IO Unit := pure ()\nend A\n"),
    ("T/B.lean", "namespace B\ndef run (ck : Check) : IO Unit := do\n  pure ()\n" ++
      "def shellTiming (ck : Check) : IO Unit := do\n  pure ()\nend B\n"),
    ("T/C.lean", "namespace C\ndef run (ck : Check) : IO Unit := pure ()\n" ++
      "private def run2 (ck : Check) : IO Unit := pure ()\nend C\n")]

/-- Every check of this module: the planted tree, then the checkout's `LeanTests/`. -/
def run (check : Check) : IO Unit := do
  let p := (unclaimed planted []).map (·.1)
  check "test entry points: a module run only under a selector, or by no line, is named; one \
      run through another module's `run` is not"
    (p == #["B.run", "B.shellTiming"]) s!"{p}"
  let dir : System.FilePath := "LeanTests"
  unless ← dir.isDir do
    check "test entry points: the checkout's LeanTests/ is read" false
      s!"no {dir} under {← IO.currentDir}"
    return
  let files ← sources dir
  let found := unclaimed files (gateSelectors.map (·.1))
  let all := (unclaimed files []).map (·.1)
  let stale := gateSelectors.filter fun (n, _) => !all.contains n
  check "test entry points: every row of gateSelectors names an entry point no unit line reaches"
    stale.isEmpty s!"{stale}"
  check s!"test entry points: every run / timing entry point under LeanTests/ is run by a main's \
      unit lines ({files.size} files)"
    (found.isEmpty && files.size > 100)
    s!"run by no gate: {found.toList.map fun (n, f, l) => s!"{n} ({f}:{l})"}"

end LeanTests.TestEntryPoints
