/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Informal statements from TeX: leanblueprint's environments, macros and prose

A generated blueprint site shows the informal statement of a declaration next to its Lean side
(`Ideil.Project.CodeSiteStatements`). Two of the places where IDEiL finds a statement hold TeX:

* the chapters of a leanblueprint folder (`\begin{theorem}[Title] \label{…} \lean{Foo.bar}
  \uses{…} … \end{theorem}` followed by a `proof`);
* the docstrings of the `@[blueprint (statement := /-- … -/)]` attribute of LeanArchitect, which
  leanblueprint pastes into its TeX.

This module reads that TeX. It is pure. Each input is text of the project, and thus untrusted.

* `nodes`: the statement environments of a TeX text (`theoremEnvs` and the environments that the
  text declares with `\newtheorem`). Each has its title, label, `\lean{…}` names, `\uses{…}`
  labels, its statement and the `proof` that follows it.
* `prelude`: the macro definitions of the text (`\newcommand`, `\renewcommand`, `\providecommand`,
  `\DeclareMathOperator`, `\def`, `\let`) as KaTeX definitions. IDEiL puts them before each formula
  of the site. A `\def` replaces the `\R` of KaTeX itself, which `\newcommand` refuses.
* `toMarkdown`: TeX prose as Markdown with TeX math (`$…$`, `$$…$$`), the form that the site
  generator reads. It makes these changes:
  * formulas are kept as written (display environments such as `align*` are wrapped in `$$…$$`);
  * `\emph` and `\textbf` become emphasis, lists stay lists, and `\href` becomes a link;
  * references and citations become their keys;
  * each other command is dropped, and the text of its arguments is kept;
  * each ASCII punctuation character of the prose is escaped.

Nothing here runs or includes anything. `\input` is the task of the caller (`CodeSiteStatements`,
which follows it only inside the blueprint folder). The scans are linear, with bounded nesting
(`maxDepth`, and the fuel of `conv`) and bounded output (`maxChars`). A search that can run to
the end of the text from each position is bounded (`maxDefParams`). The comments (`%` to the end
of the line, not `\%`) are dropped first. Indexing is checked (`a[i]?`).

The scanners are `while` loops over an index that each pass makes larger. Thus each scanner ends
in the length of its input. The scanners are not in the structural form that `docs/STYLE.md`
("Pure code") asks of new pure code. A proof about them must have that form first.
-/

namespace Ideil.Project.CodeSiteTex

/-- The longest Markdown text that one statement can give. IDEiL cuts the rest. -/
def maxChars : Nat := 64 * 1024

/-- Braces nested deeper than this are read as plain text. -/
def maxDepth : Nat := 32

/-- At most this many mac definitions go into the prelude. -/
def maxMacros : Nat := 2000

/-- IDEiL looks for the parameter text of a `\def` (`#1#2…`, at most nine) in this many characters
after its name. A `\def` whose body does not start there is not included. -/
def maxDefParams : Nat := 40

/-- The environments leanblueprint's templates declare for statements. -/
def theoremEnvs : Array String :=
  #["theorem", "lemma", "proposition", "corollary", "definition", "sublemma", "remark",
    "conjecture", "example", "notation", "claim", "hypothesis", "assumption", "axiom",
    "question", "problem", "fact", "observation", "exercise"]

/-- The display environments that a formula can be written in outside `$…$`. -/
def mathEnvs : Array String :=
  #["equation", "equation*", "align", "align*", "alignat", "alignat*", "gather", "gather*",
    "multline", "multline*", "flalign", "flalign*", "eqnarray", "eqnarray*", "displaymath",
    "math", "split", "cases"]

/-- Commands of leanblueprint and LeanArchitect that carry metadata, not text: dropped with their
argument. -/
def metaCommands : Array String :=
  #["label", "lean", "uses", "proves", "discussion", "alsoIn", "inputleanmodule",
    "inputleannode", "index"]

/-- Metadata commands without an argument: dropped. -/
def metaFlags : Array String := #["leanok", "notready", "mathlibok", "footnotemark", "maketitle"]

/-! ### Scanning helpers over a character array -/

/-- The text with its comments removed (`%` to the end of the line, but `\%` is text). -/
def stripComments (text : String) : String := Id.run do
  let mut out := ""
  let mut inComment := false
  let mut prevBackslash := false
  for c in text.toList do
    if inComment then
      if c == '\n' then inComment := false; out := out.push c
      continue
    if c == '%' && !prevBackslash then inComment := true; continue
    out := out.push c
    prevBackslash := c == '\\' && !prevBackslash
  return out

/-- True if `c` is a TeX letter (command names are runs of them). -/
def isLetter (c : Char) : Bool := c.isAlpha || c == '@'

/-- The command name after the backslash at `i`, and the index after it. The name is a run of
letters (with a `*` at the end), or one other character. The result is `("", i + 1)` at the end. -/
def cmdAt (cs : Array Char) (i : Nat) : String × Nat := Id.run do
  let mut j := i + 1
  if h : j < cs.size then
    if !isLetter cs[j] then return (String.singleton cs[j], j + 1)
  else return ("", j)
  let mut name := ""
  while h : j < cs.size do
    if isLetter cs[j] then name := name.push cs[j]; j := j + 1 else break
  if h : j < cs.size then
    if cs[j] == '*' then name := name.push '*'; j := j + 1
  return (name, j)

/-- The index of the first character at or after `i` that is not white space. -/
def skipWs (cs : Array Char) (i : Nat) : Nat := Id.run do
  let mut j := i
  while h : j < cs.size do
    if cs[j].isWhitespace then j := j + 1 else break
  return j

/-- For each `{` of `cs` that is not escaped (`\{`), the index of the `}` that closes it. The value
is `cs.size` when no `}` closes it, and `0` at each other index. It is one pass, so that a read of
a group never scans the text again. -/
def closeTable (cs : Array Char) : Array Nat := Id.run do
  let mut out := Array.replicate cs.size 0
  let mut stack : Array Nat := #[]
  let mut j := 0
  while h : j < cs.size do
    let c := cs[j]
    if c == '\\' then j := j + 2; continue
    if c == '{' then stack := stack.push j
    else if c == '}' then
      if let some o := stack.back? then
        out := out.set! o j
        stack := stack.pop
    j := j + 1
  for o in stack do out := out.set! o cs.size
  return out

/-- A text to scan: its characters and their `closeTable`. -/
structure Src where
  /-- The characters. -/
  cs : Array Char
  /-- `closeTable cs`. -/
  close : Array Nat

/-- `s` ready to scan. -/
def Src.of (s : String) : Src := let cs := s.toList.toArray; { cs, close := closeTable cs }

/-- A `[…]` group longer than this is not an optional argument. -/
def maxOpt : Nat := 512

/-- The character of `cs` at `i` (`default` past the end: a checked read). -/
def chAt (cs : Array Char) (i : Nat) : Char := cs[i]?.getD default

/-- The text of `cs` from `i` to `j`. -/
def slice (cs : Array Char) (i j : Nat) : String := String.ofList (cs.extract i j).toList

/-- The `{…}` group at `i` (or, with `bracket`, the `[…]` group of at most `maxOpt` characters). The
result is the index of its first character inside and of its closing delimiter. It is `none` when
there is no group or the group does not close. -/
def groupR (t : Src) (i : Nat) (bracket := false) : Option (Nat × Nat) := Id.run do
  let some c := t.cs[i]? | return none
  if !bracket then
    if c != '{' then return none
    let e := (t.close[i]?.getD default)
    return if e < t.cs.size then some (i + 1, e) else none
  if c != '[' then return none
  let mut depth := 0
  let mut j := i
  while h : j < min t.cs.size (i + maxOpt) do
    let c := t.cs[j]
    if c == '\\' then j := j + 2; continue
    if c == '[' then depth := depth + 1
    else if c == ']' then
      depth := depth - 1
      if depth == 0 then return some (i + 1, j)
    j := j + 1
  return none

/-- The group at `i` (`groupR`) as its text and the index after it. -/
def groupAt (t : Src) (i : Nat) (bracket := false) : Option (String × Nat) :=
  (groupR t i bracket).map fun (a, e) => (slice t.cs a e, e + 1)

/-- A `{…}` argument after optional white space: its text and the index after it. -/
def argAt (t : Src) (i : Nat) : Option (String × Nat) := groupAt t (skipWs t.cs i)

/-- An optional `[…]` argument after optional white space: its text and the index after it, or
`(none, i)`. -/
def optAt (t : Src) (i : Nat) : Option String × Nat :=
  match groupAt t (skipWs t.cs i) (bracket := true) with
  | some (x, j) => (some x, j)
  | none => (none, i)

/-- True if `cs` holds `pat` at `i`. -/
def hasAt (cs : Array Char) (i : Nat) (pat : String) : Bool := Id.run do
  let ps := pat.toList.toArray
  if i + ps.size > cs.size then return false
  for k in [0:ps.size] do
    if chAt cs (i + k) != (ps[k]?.getD default) then return false
  return true

/-- The index of `pat` at or after `i` and before `stop` (a backslash escapes the character
after it), or `stop`. -/
def findFrom (cs : Array Char) (i : Nat) (pat : String) (stop : Nat := cs.size) : Nat := Id.run do
  let stop := min stop cs.size
  let mut j := i
  while j < stop do
    if hasAt cs j pat then return j
    if chAt cs j == '\\' && !pat.startsWith "\\" then j := j + 2 else j := j + 1
  return stop

/-- The index of the `\end{env}` that closes the `\begin{env}` whose body starts at `i`, before
`stop`. Nested environments of the same name are counted. Else the result is `stop`. -/
def endOf (cs : Array Char) (i : Nat) (env : String) (stop : Nat := cs.size) : Nat := Id.run do
  let stop := min stop cs.size
  let b := "\\begin{" ++ env ++ "}"
  let e := "\\end{" ++ env ++ "}"
  let mut depth := 1
  let mut j := i
  while j < stop do
    if hasAt cs j b then depth := depth + 1; j := j + b.length; continue
    if hasAt cs j e then
      depth := depth - 1
      if depth == 0 then return j
      j := j + e.length
      continue
    j := j + 1
  return stop

/-! ### Statement environments -/

/-- One statement environment of a leanblueprint chapter. -/
structure Node where
  /-- The environment (`theorem`, `lemma`, …). -/
  env : String
  /-- The optional argument of `\begin{env}[…]`. -/
  title : Option String := none
  /-- `\label{…}`. -/
  label : Option String := none
  /-- The Lean declarations of `\lean{a, b}`. -/
  lean : Array String := #[]
  /-- The labels of `\uses{…}` (statement and proof). -/
  uses : Array String := #[]
  /-- The statement's TeX, metadata commands removed. -/
  statement : String
  /-- The TeX of the `proof` environment right after it. -/
  proof : Option String := none
  deriving Repr, Inhabited, BEq

/-- The comma-separated names of a mac argument, trimmed, empty ones dropped. -/
def names (arg : String) : Array String :=
  ((arg.splitOn ",").map (·.trimAscii.toString)).toArray.filter (!·.isEmpty)

/-- `body` without the metadata commands (`metaCommands`) and what they said: the label, the
`\lean` names and the `\uses` labels. -/
def stripMeta (body : String) : String × Option String × Array String × Array String := Id.run do
  let t := Src.of body
  let cs := t.cs
  let mut out := ""
  let mut label := none
  let mut lean := #[]
  let mut uses := #[]
  let mut i := 0
  while h : i < cs.size do
    if cs[i] == '\\' then
      let (name, j) := cmdAt cs i
      if metaFlags.contains name then i := j; continue
      if metaCommands.contains name then
        match argAt t j with
        | some (a, k) =>
          if name == "label" then label := some a.trimAscii.toString
          else if name == "lean" then lean := lean ++ names a
          else if name == "uses" then uses := uses ++ names a
          i := k
        | none => i := j
        continue
      out := out ++ slice cs i j
      i := j
      continue
    out := out.push (chAt cs i)
    i := i + 1
  return (out, label, lean, uses)

/-- The environment names `text` declares with `\newtheorem{name}` (or `\newtheorem*`). -/
def declaredEnvs (text : String) : Array String := Id.run do
  let t := Src.of text
  let cs := t.cs
  let mut out := #[]
  let mut i := 0
  while i < cs.size do
    let j := findFrom cs i "\\newtheorem"
    if j ≥ cs.size then break
    let (_, k) := cmdAt cs j
    match argAt t k with
    | some (n, k') =>
      let n := n.trimAscii.toString
      if !n.isEmpty && !out.contains n then out := out.push n
      i := k'
    | none => i := k
  return out

/-- The statement environments of `text` (see the module docstring): those of `theoremEnvs`, of
`extra` and of `declaredEnvs text`. -/
def nodes (text : String) (extra : Array String := #[]) : Array Node := Id.run do
  let text := stripComments text
  let envs := theoremEnvs ++ extra ++ declaredEnvs text
  let t := Src.of text
  let cs := t.cs
  let mut out := #[]
  let mut i := 0
  while i < cs.size do
    let j := findFrom cs i "\\begin{"
    if j ≥ cs.size then break
    let some (env, k) := groupAt t (j + 6) | i := j + 7; continue
    let env := env.trimAscii.toString
    let base := if env.endsWith "*" then (env.dropEnd 1).toString else env
    unless envs.contains base do i := k; continue
    let (title, k) := optAt t k
    let stop := endOf cs k env
    let (statement, label, lean, uses) := stripMeta (slice cs k stop)
    let after := min cs.size (stop + ("\\end{" ++ env ++ "}").length)
    -- a proof right after the statement belongs to it
    let p := skipWs cs after
    let (proof, next, puses) :=
      if hasAt cs p "\\begin{proof}" then
        let b := p + "\\begin{proof}".length
        let (_, b) := optAt t b
        let e := endOf cs b "proof"
        let (ptext, _, _, pu) := stripMeta (slice cs b e)
        (some ptext, min cs.size (e + "\\end{proof}".length), pu)
      else (none, after, #[])
    out := out.push { env := base, title := title.map (·.trimAscii.toString), label, lean,
                      uses := uses ++ puses, statement, proof }
    i := next
  return out

/-! ### Macros -/

/-- True if `p` is a `\def` parameter text: `#1#2…` only. -/
def paramsOk (p : String) : Bool :=
  let cs := p.toList.toArray
  cs.size % 2 == 0 && (List.range (cs.size / 2)).all fun k =>
    chAt cs (2 * k) == '#' && (chAt cs (2 * k + 1)).isDigit

/-- The macro definitions of `text` as KaTeX definitions, one on each line, at most `maxMacros`:

* `\newcommand{\X}[n]{body}` (and `\renewcommand`, `\providecommand`, starred or not) as
  `\def\X#1…#n{body}`;
* `\DeclareMathOperator{\X}{op}` as `\def\X{\operatorname{op}}`;
* `\def` and `\let` as written.

A definition with a default for an optional argument is not included, because the `\def` of
KaTeX has no default. -/
def prelude (text : String) : Array String := Id.run do
  let t := Src.of (stripComments text)
  let cs := t.cs
  let mut out := #[]
  let mut i := 0
  while h : i < cs.size do
    if out.size ≥ maxMacros then break
    if cs[i] != '\\' then i := i + 1; continue
    let (name, j) := cmdAt cs i
    let base := if name.endsWith "*" then (name.dropEnd 1).toString else name
    if base == "newcommand" || base == "renewcommand" || base == "providecommand" then
      -- `{\X}` or `\X`
      let k := skipWs cs j
      let (mac, k) := match groupAt t k with
        | some (m, k') => (m.trimAscii.toString, k')
        | none =>
          if cs[k]? == some '\\' then
            let (n, k') := cmdAt cs k
            ("\\" ++ n, k')
          else ("", k)
      let (n?, k) := optAt t k
      let (dflt?, k) := optAt t k
      match argAt t k with
      | some (body, k') =>
        let n := (n?.bind (·.trimAscii.toString.toNat?)).getD 0
        if mac.startsWith "\\" && mac.length > 1 && dflt?.isNone && n ≤ 9 then
          let ps := String.join ((List.range n).map fun a => s!"#{a + 1}")
          out := out.push s!"\\def{mac}{ps}\{{body}}"
        i := k'
      | none => i := k
    else if base == "DeclareMathOperator" then
      let star := name.endsWith "*"
      match argAt t j with
      | some (mac, k) =>
        match argAt t k with
        | some (op, k') =>
          let mac := mac.trimAscii.toString
          if mac.startsWith "\\" && mac.length > 1 then
            out := out.push s!"\\def{mac}\{\\operatorname{if star then "*" else ""}\{{op}}}"
          i := k'
        | none => i := k
      | none => i := j
    else if base == "def" then
      let k := skipWs cs j
      if cs[k]? == some '\\' then
        let (m, k2) := cmdAt cs k
        -- the body's brace near the name only: a `\def` without one scans no further
        let b := findFrom cs k2 "{" (stop := k2 + maxDefParams)
        let params := (slice cs k2 b).trimAscii.toString
        match groupAt t b with
        | some (body, k3) =>
          if paramsOk params && !m.isEmpty then out := out.push s!"\\def\\{m}{params}\{{body}}"
          i := k3
        | none => i := k2
      else i := k
    else if base == "let" then
      let k := skipWs cs j
      if cs[k]? == some '\\' then
        let (a, k2) := cmdAt cs k
        let k3 := skipWs cs k2
        let k3 := if cs[k3]? == some '=' then skipWs cs (k3 + 1) else k3
        if cs[k3]? == some '\\' then
          let (b, k4) := cmdAt cs k3
          if !a.isEmpty && !b.isEmpty then out := out.push s!"\\let\\{a}\\{b}"
          i := k4
        else i := k3
      else i := k
    else i := j
  return out

/-! ### Prose to Markdown -/

/-- The ASCII punctuation to which a Markdown reader can give a meaning. It is escaped in prose. -/
def specials : List Char := ['\\', '`', '*', '_', '[', ']', '<', '>', '#', '!', '|', '~', '$',
  '&', '{', '}']

/-- `t` as Markdown text: every character of `specials` escaped. -/
def escapeText (t : String) : String :=
  t.foldl (init := "") fun acc c =>
    if specials.contains c then (acc.push '\\').push c else acc.push c

/-- A formula as written, cleaned for KaTeX and for the Markdown math span. These changes apply:

* there is no blank line in it, because a blank line ends the paragraph;
* there is no `\label`;
* there is no `$`. A Markdown math span takes no escapes, so even `\$` ends it. Thus a dollar
  sign, escaped or not, is written `\textdollar{}`. -/
def cleanMath (m : String) : String := Id.run do
  let (m, _, _, _) := stripMeta m
  let lines := (m.splitOn "\n").filter (!·.trimAscii.isEmpty)
  let cs := (" ".intercalate (lines.map (·.trimAscii.toString))).toList.toArray
  let mut out := ""
  let mut j := 0
  while h : j < cs.size do
    let c := cs[j]
    if c == '\\' && cs[j + 1]? == some '$' then out := out ++ "\\textdollar{}"; j := j + 2
    else if c == '\\' && j + 1 < cs.size then out := (out.push c).push (chAt cs (j + 1)); j := j + 2
    else if c == '$' then out := out ++ "\\textdollar{}"; j := j + 1
    else out := out.push c; j := j + 1
  return out

/-- The text styles whose argument becomes emphasis (`*`), strong emphasis (`**`) or code. -/
def emphCommands : Array String := #["emph", "textit", "textsl", "mathit"]

/-- See `emphCommands`. -/
def strongCommands : Array String := #["textbf", "bf", "bfseries"]

/-- References: shown as their key. -/
def refCommands : Array String :=
  #["ref", "cref", "Cref", "eqref", "autoref", "pageref", "nameref", "hyperref"]

/-- Commands that stand for one character or a short text. -/
def symbolOf? : String → Option String
  | "ldots" | "dots" | "textellipsis" => some "…"
  | "LaTeX" => some "LaTeX" | "TeX" => some "TeX"
  | "S" => some "§" | "P" => some "¶"
  | "textendash" => some "–" | "textemdash" => some "—"
  | "quad" | "qquad" | "," | ";" | " " | "enspace" | "thinspace" | "noindent" => some " "
  | "%" => some "%" | "&" => some "&" | "_" => some "_" | "#" => some "#" | "$" => some "$"
  | "{" => some "{" | "}" => some "}" | "textbackslash" => some "\\"
  | _ => none

/-- True if a link target is kept. Such a target is a web or mail address with no spaces. It also
has no characters that end a target or start a formula, a code span or an escape. -/
def safeUrl (url : String) : Bool :=
  let l := url.toLower
  (l.startsWith "http://" || l.startsWith "https://" || l.startsWith "mailto:") &&
  !url.toList.any fun c =>
    c.isWhitespace || c == '(' || c == ')' || c == '<' || c == '>' || c == '$' || c == '`' ||
      c == '[' || c == ']' || c == '\\' || c == '"'

/-- Accent commands: their argument is kept, the accent dropped. -/
def accents : Array String := #["'", "`", "\"", "^", "~", "=", ".", "c", "v", "u", "H", "k", "r"]

/-- The state of the prose conversion: the Markdown so far. -/
structure Out where
  /-- The Markdown text. -/
  text : String := ""
  /-- Its length in characters. -/
  chars : Nat := 0
  /-- True if there are only spaces after the last line break (or the start). -/
  atLineStart : Bool := true
  /-- True if there are only spaces and at least one digit after the last line break. -/
  digitsOnly : Bool := false
  /-- True if the conversion stopped at `maxChars`. -/
  full : Bool := false

/-- `o` with `s` added, unless it is full. If `o` ends with `$` and `s` starts with one, a space
goes between them. Thus no two pieces join into a `$$` delimiter. -/
def Out.add (o : Out) (s : String) : Out := Id.run do
  if o.full then return o
  let s := if o.text.endsWith "$" && s.startsWith "$" then " " ++ s else s
  let n := s.length
  if o.chars + n > maxChars then return { o with full := true }
  let mut atLineStart := o.atLineStart
  let mut digitsOnly := o.digitsOnly
  for c in s.toList do
    if c == '\n' then atLineStart := true; digitsOnly := false
    else if c == ' ' then pure ()
    else if c.isDigit then digitsOnly := atLineStart || digitsOnly; atLineStart := false
    else atLineStart := false; digitsOnly := false
  return { o with text := o.text ++ s, chars := o.chars + n, atLineStart, digitsOnly }

/-- `o` with a formula `m` (`display`: `$$…$$`, else `$…$`). It adds nothing for an empty formula.
-/
def Out.math (o : Out) (m : String) (display : Bool) : Out :=
  let m := m.trimAscii.toString
  if m.isEmpty then o else
  -- a lone backslash at the end is TeX's control space, not an escape of what follows
  let trailing := (m.toList.reverse.takeWhile (· == '\\')).length
  let m := if trailing % 2 == 1 then m ++ " " else m
  if display then o.add s!" $${m}$$ " else o.add s!"${m}$"

/-- True if the Markdown ends a paragraph or is empty (a list or a display can start). -/
def Out.atBreak (o : Out) : Bool := o.text.isEmpty || o.text.endsWith "\n\n"

/-- `o` with a paragraph break unless it has one. -/
def Out.para (o : Out) : Out :=
  if o.atBreak then o else if o.text.endsWith "\n" then o.add "\n" else o.add "\n\n"

/-- The Markdown of TeX prose `cs` from `i` to `stop` at nesting `depth` (see the module docstring).
`list` is the marker of the list that is read (`-` or `1.`), and `""` outside a list. Each nested
call takes one unit of `fuel`. Text nested deeper than that (lists, links and footnotes inside
each other) is kept as escaped text. -/
def conv (t : Src) (i stop : Nat) (depth : Nat) (o : Out) (list : String := "")
    (fuel : Nat := 2 * maxDepth) : Out := Id.run do
  let fuel + 1 := fuel | return o.add (escapeText (slice t.cs i (min stop t.cs.size)))
  let cs := t.cs
  let mut o := o
  let mut i := i
  while i < stop do
    if o.full then return o
    let c := chAt cs i
    if c == '$' then
      if cs[i + 1]? == some '$' then
        let e := findFrom cs (i + 2) "$$" stop
        o := o.math (cleanMath (slice cs (i + 2) (min e stop))) true
        i := e + 2
      else
        let e := findFrom cs (i + 1) "$" stop
        o := o.math (cleanMath (slice cs (i + 1) (min e stop))) false
        i := e + 1
      continue
    if c == '\\' then
      let (name, j) := cmdAt cs i
      if name == "[" || name == "(" then
        let close := if name == "[" then "\\]" else "\\)"
        let e := findFrom cs j close stop
        let m := cleanMath (slice cs j (min e stop))
        o := o.math m (name == "[")
        i := e + 2
        continue
      if name == "begin" then
        match groupAt t j with
        | some (env, k) =>
          let env := env.trimAscii.toString
          let e := endOf cs k env stop
          let after := min stop (e + ("\\end{" ++ env ++ "}").length)
          if mathEnvs.contains env then
            let body := cleanMath (slice cs k (min e stop))
            let m := if env == "displaymath" || env == "math" then body
              else s!"\\begin\{{env}}{body}\\end\{{env}}"
            o := o.math m true
          else if env == "itemize" || env == "enumerate" || env == "description" then
            o := conv t k (min e stop) (depth + 1) o.para
              (if env == "enumerate" then "1." else "-") (fuel := fuel)
            o := o.para
          else
            let (_, k) := optAt t k
            o := if depth < maxDepth then conv t k (min e stop) (depth + 1) o list (fuel := fuel)
              else o.add (escapeText (slice cs k (min e stop)))
          i := after
        | none => i := j
        continue
      if name == "item" then
        let (lbl, k) := optAt t j
        let marker := if list.isEmpty then "-" else list
        o := (o.para.add s!"{marker} ").add ((lbl.map fun l => escapeText l ++ " ").getD "")
        i := k
        continue
      if name == "\\" || name == "newline" || name == "par" then
        o := if name == "par" then o.para else o.add " "
        i := if name == "\\" then (optAt t j).2 else j
        continue
      if let some s := symbolOf? name then o := o.add (escapeText s); i := j; continue
      if metaFlags.contains name then i := j; continue
      if metaCommands.contains name then
        i := match argAt t j with | some (_, k) => k | none => j
        continue
      if name == "cite" || name == "citep" || name == "citet" then
        let (_, k) := optAt t j
        match argAt t k with
        | some (key, k') => o := o.add s!"\\[{escapeText key.trimAscii.toString}\\]"; i := k'
        | none => i := k
        continue
      if refCommands.contains name then
        let (_, k) := optAt t j
        match argAt t k with
        | some (key, k') => o := o.add (escapeText key.trimAscii.toString); i := k'
        | none => i := k
        continue
      if name == "href" then
        match argAt t j with
        | some (url, k) =>
          match argAt t k with
          | some (txt, k') =>
            let url := url.trimAscii.toString
            let inner := (conv (Src.of txt) 0 txt.length (depth + 1) {} (fuel := fuel)).text
            o := if !safeUrl url
              then o.add inner else o.add s!"[{inner}]({url})"
            i := k'
          | none => i := k
        | none => i := j
        continue
      if name == "url" then
        match argAt t j with
        | some (url, k) =>
          let url := url.trimAscii.toString
          o := if !safeUrl url
            then o.add (escapeText url) else o.add s!"[{escapeText url}]({url})"
          i := k
        | none => i := j
        continue
      if name == "footnote" then
        match argAt t j with
        | some (txt, k) =>
          o := (conv (Src.of txt) 0 txt.length (depth + 1) (o.add " (") (fuel := fuel)).add ")"
          i := k
        | none => i := j
        continue
      let wrap :=
        if emphCommands.contains name then "*" else if strongCommands.contains name then "**"
        else ""
      if name == "texttt" then
        match argAt t j with
        | some (txt, k) =>
          let t := txt.replace "`" "'"
          o := o.add s!"`{t}`"
          i := k
        | none => i := j
        continue
      -- accents, styles and unknown commands: their arguments' text
      let mut k := j
      if accents.contains name && cs[j]? != some '{' && j < stop then
        o := o.add (escapeText (String.singleton (chAt cs j)))
        k := j + 1
      let mut first := true
      while k < stop do
        match argAt t k with
        | some (txt, k') =>
          if depth < maxDepth then
            let inner := conv (Src.of txt) 0 txt.length (depth + 1) {} (fuel := fuel)
            let t := inner.text.trimAscii.toString
            if !t.isEmpty then
              o := o.add (if first && !wrap.isEmpty then wrap ++ t ++ wrap else t)
          else o := o.add (escapeText txt)
          first := false
          k := k'
          -- only styles and accents take one argument; other commands keep reading groups
          if !wrap.isEmpty || accents.contains name then break
        | none => break
      i := k
      continue
    if c == '{' then
      match groupAt t i with
      | some (txt, k) =>
        o := if depth < maxDepth then
            conv (Src.of txt) 0 txt.length (depth + 1) o list (fuel := fuel)
          else o.add (escapeText txt)
        i := min stop k
      | none => i := i + 1
      continue
    if c == '}' then i := i + 1; continue
    if c == '\n' then
      -- a blank line ends the paragraph; a single line break is a space
      let j := skipWs cs i
      let blank := ((slice cs i (min j stop)).toList.filter (· == '\n')).length > 1
      o := if blank && j < stop then o.para else o.add " "
      i := j
      continue
    if c == '~' then o := o.add " "; i := i + 1; continue
    if c == '-' && cs[i + 1]? == some '-' then
      if cs[i + 2]? == some '-' then
        o := o.add "—"
        i := i + 3
      else
        o := o.add "–"
        i := i + 2
      continue
    if c == '`' && cs[i + 1]? == some '`' then o := o.add "“"; i := i + 2; continue
    if c == '\'' && cs[i + 1]? == some '\'' then o := o.add "”"; i := i + 2; continue
    -- a line that starts with `-`, `+` or `12.` would be a list item
    if (c == '-' || c == '+') && o.atLineStart then o := o.add s!"\\{c}"; i := i + 1; continue
    if (c == '.' || c == ')') && o.digitsOnly then o := o.add s!"\\{c}"; i := i + 1; continue
    o := o.add (escapeText (String.singleton c))
    i := i + 1
  return o

/-- TeX prose as Markdown with TeX math (see the module docstring), at most `maxChars` long. -/
def toMarkdown (tex : String) : String :=
  let t := Src.of (stripComments tex)
  let o := conv t 0 t.cs.size 0 {}
  let paras := (o.text.splitOn "\n\n").map fun p =>
    -- runs of spaces inside a paragraph are one space, a list item a line
    "\n".intercalate ((p.splitOn "\n").map fun l =>
      " ".intercalate ((l.splitOn " ").filter (!·.isEmpty)))
  "\n\n".intercalate (paras.filter (!·.trimAscii.isEmpty))

end Ideil.Project.CodeSiteTex
