/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Nav
import Ideil.Lang.Scan
import Ideil.UI.OutlineLean

/-!
# Outline of a file without an engine

`Outline.symbols lang lines` calculates the OUTLINE and breadcrumbs symbols for languages that have
no engine. It is pure. `RunChrome.kick` fills `EditorDoc.symbols` with them:

* Markdown: ATX headings outside fenced blocks (`kind := "heading"`, `depth := level - 1`). The
  range goes to the line before the next heading of the same or a higher level.
* TOML: `[a.b]` and `[[require]]` tables (`kind := "table"`, the depth is the number of dots).
* Python: `def` and `class` (the depth comes from the indentation).
* Shell: `name()` and `function name` (`kind := "function"`).
* YAML: top-level keys (`kind := "key"`).
* Lean (`Ideil/UI/OutlineLean.lean`): namespaces, sections and declarations. IDEiL shows them until
  the answer of the engine replaces them.

JSON and plain text give `#[]`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Lang Ideil.Lang.ScanUtil

namespace Outline

private def lineEnd (lines : Array String) (l : Nat) : Pos := ⟨l, (lines.getD l "").length⟩

private def indentOf (s : String) : Nat := skipWs (chars s) 0

/-- Closes the ranges. Symbol `i` ends before the first later symbol `j` with `stop i j`, or at the
last line. -/
private def closeRanges (lines : Array String) (xs : Array UISymbol)
    (stop : UISymbol → UISymbol → Bool) : Array UISymbol := Id.run do
  let last := lines.size - min lines.size 1
  let mut out := xs
  for i in [0:xs.size] do
    let x := xs[i]!
    let mut e := lineEnd lines last
    for j in [i+1:xs.size] do
      let y := xs[j]!
      if stop x y then
        let l := y.range.1.line - min y.range.1.line 1
        e := lineEnd lines (max l x.range.1.line)
        break
    out := out.set! i { x with range := (x.range.1, e) }
  return out

private def markdown (lines : Array String) : Array UISymbol := Id.run do
  let mut st := MarkdownLex.State.text
  let mut out : Array UISymbol := #[]
  for l in [0:lines.size] do
    let line := lines[l]!
    let inText := st == .text
    st := (MarkdownLex.scanLine st line).2
    if !inText then continue
    let cs := chars line
    let i := skipWs cs 0
    if i ≥ 4 || at? cs i != '#' then continue
    let mut j := i
    while j < cs.size && cs[j]! == '#' do j := j + 1
    let level := j - i
    if level > 6 || (j < cs.size && !isWs cs[j]!) then continue
    let a := skipWs cs j
    -- drop a closing `###` run and trailing blanks
    let mut b := cs.size
    while b > a && isWs cs[b-1]! do b := b - 1
    let mut h := b
    while h > a && cs[h-1]! == '#' do h := h - 1
    if h < b && (h == a || isWs cs[h-1]!) then
      b := h
      while b > a && isWs cs[b-1]! do b := b - 1
    let name := strOf cs a b
    out := out.push { name := if name.isEmpty then "(empty heading)" else name, kind := "heading",
                      selection := (⟨l, a⟩, ⟨l, b⟩), depth := level - 1, range := (⟨l, i⟩, ⟨l, i⟩) }
  return closeRanges lines out fun x y => y.depth ≤ x.depth

private def toml (lines : Array String) : Array UISymbol := Id.run do
  let mut st := TomlLex.State.normal
  let mut out : Array UISymbol := #[]
  for l in [0:lines.size] do
    let line := lines[l]!
    let inText := st == .normal
    st := (TomlLex.scanLine st line).2
    if !inText then continue
    let cs := chars line
    let i := skipWs cs 0
    if at? cs i != '[' then continue
    let dbl := at? cs (i+1) == '['
    let a := if dbl then i + 2 else i + 1
    let close := if dbl then "]]" else "]"
    let some e := findSeq cs a close | continue
    let name := (strOf cs a e).trimAscii.toString
    let depth := (name.splitOn ".").length - 1
    out := out.push { name, kind := "table", selection := (⟨l, a⟩, ⟨l, e⟩), depth,
                      range := (⟨l, i⟩, ⟨l, i⟩) }
  return closeRanges lines out fun _ _ => true

private def python (lines : Array String) : Array UISymbol := Id.run do
  let mut st := PythonLex.State.normal
  let mut out : Array UISymbol := #[]
  let mut stack : Array Nat := #[]   -- indents of the enclosing symbols
  let mut indents : Array Nat := #[]
  for l in [0:lines.size] do
    let line := lines[l]!
    let inText := st == .normal
    st := (PythonLex.scanLine st line).2
    if !inText then continue
    let cs := chars line
    let i := skipWs cs 0
    if i ≥ cs.size || cs[i]! == '#' then continue
    while stack.size > 0 && stack.back! ≥ i do stack := stack.pop
    let kw := if matchAt cs i "def " then some ("function", 4)
      else if matchAt cs i "async def " then some ("function", 10)
      else if matchAt cs i "class " then some ("class", 6)
      else none
    let some (kind, k) := kw | continue
    let a := skipWs cs (i + k)
    let b := idEnd cs a
    if b == a then continue
    out := out.push { name := strOf cs a b, kind, selection := (⟨l, a⟩, ⟨l, b⟩),
                      depth := stack.size, range := (⟨l, i⟩, ⟨l, i⟩) }
    indents := indents.push i
    stack := stack.push i
  -- a symbol ends before the next non-blank line indented no deeper than it
  let mut res := out
  for n in [0:out.size] do
    let x := out[n]!
    let ind := indents[n]!
    let mut e := x.range.1.line
    let mut l := x.range.1.line + 1
    while l < lines.size do
      let t := lines[l]!
      let ti := indentOf t
      if ti < t.length && ti ≤ ind then break
      if ti < t.length then e := l
      l := l + 1
    res := res.set! n { x with range := (x.range.1, lineEnd lines e) }
  return res

private def shell (lines : Array String) : Array UISymbol := Id.run do
  let mut out : Array UISymbol := #[]
  for l in [0:lines.size] do
    let cs := chars lines[l]!
    let i := skipWs cs 0
    let a := if matchAt cs i "function " then skipWs cs (i + 9) else i
    if !isIdStart (at? cs a) then continue
    let b := idEnd cs a (fun d => d == '-')
    let isFn := a != i || matchAt cs (skipWs cs b) "()"
    if !isFn then continue
    out := out.push { name := strOf cs a b, kind := "function", selection := (⟨l, a⟩, ⟨l, b⟩),
                      depth := 0, range := (⟨l, i⟩, ⟨l, i⟩) }
  return closeRanges lines out fun _ _ => true

private def yaml (lines : Array String) : Array UISymbol := Id.run do
  let mut st := YamlLex.State.normal
  let mut out : Array UISymbol := #[]
  for l in [0:lines.size] do
    let line := lines[l]!
    let (sp, st') := YamlLex.scanLine st line
    st := st'
    match sp[0]? with
    | some x =>
      if x.start == 0 && x.kind == .property then
        let cs := chars line
        out := out.push { name := strOf cs x.start x.stop, kind := "key",
                          selection := (⟨l, x.start⟩, ⟨l, x.stop⟩), depth := 0,
                          range := (⟨l, 0⟩, ⟨l, 0⟩) }
    | none => pure ()
  return closeRanges lines out fun _ _ => true

/-- The outline of `lines` in `lang` (`#[]` for JSON and plain text). -/
def symbols (lang : Lang) (lines : Array String) : Array UISymbol :=
  match lang with
  | .markdown => markdown lines
  | .toml => toml lines
  | .python => python lines
  | .shell => shell lines
  | .yaml => yaml lines
  | .lean => leanSymbols lines
  | _ => #[]

/-- Above this many lines, IDEiL calculates the syntactic outline of a Lean file, and its merge with
the outline of the engine, in a task. A scan of such a file takes longer than a frame. -/
def bigLines : Nat := 10000

/-- Above this many bytes of text, IDEiL also calculates the syntactic outline of a Lean file and
its merge in a task. This applies for all line counts. The scan reads each byte of a line that holds
code. A code line of a million characters takes some milliseconds. This limit is about what
`bigLines` lines of usual length hold. -/
def bigBytes : Nat := 500000

/-- True if a Lean file of `lines` gets its syntactic outline and its merge from a task. This is
true when it has more than `bigLines` lines, or more than `bigBytes` bytes. The byte count stops
when it passes the limit, so it reads at most `bigLines` stored sizes. -/
def isBig (lines : Array String) : Bool := Id.run do
  if lines.size > bigLines then return true
  let mut n := 0
  for l in lines do
    n := n + l.utf8ByteSize
    if n > bigBytes then return true
  return false

/-- What a Lean tab shows for a non-empty outline `eng` of the engine. These are the rows of the
engine, and the declarations that only the syntactic scanner finds (`mergeLean`). The rows of the
scanner are `syn?` (the syntactic outline on the screen, when it is for this text), or a scan of
`lines`. For an answer to an older text (`current = false`), the tab shows only the rows that the
current text still has (`reanchorLean`). -/
def engineMerge (eng : Array UISymbol) (syn? : Option (Array UISymbol)) (current : Bool)
    (lines : Array String) : Array UISymbol :=
  let syn := syn?.getD (leanSymbols lines)
  if current then mergeLean eng syn else reanchorLean eng syn lines

end Outline

end Ideil.UI
