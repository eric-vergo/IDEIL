/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.AbbrevTable

/-!
# TeX to Unicode approximation

`approx tex` changes a formula into one line of Unicode text. The terminal shows inline math in this
form. The GUI also uses it for an inline formula that is too tall to read in its row at 1×
(`docs/design/math-renderer.md`). The module is pure.

* Commands: the function uses a table specific to TeX first. Examples are `\colon` → `:`, `\to` →
  `→` and `\ldots` → `…`. Function names such as `\sin` → `sin`, and spacing commands → a space.
  Then, for keys made of letters, it uses the Lean input abbreviations (`Ideil.Lang.Abbrev.table`:
  `\alpha` → `α`, `\subseteq` → `⊆`, …). Unknown commands stay as `\cmd`.
* `^x`, `^{…}`, `_x` and `_{…}` become superscript or subscript characters when each character has
  one. If not, they become `^(…)` or `_(…)`.
* `\frac{a}{b}` → `a⁄b`, with parentheses around each part that is longer than one symbol.
* `\sqrt{x}` → `√x` (`\sqrt[3]{x}` → `∛x`, `\sqrt[n]{x}` → `ⁿ√x`), `\binom{n}{k}` → `C(n,k)` and
  `\pmod{n}` → ` (mod n)`.
* Accents are precomposed where Unicode has the letter (`\hat{a}` → `â`, `\bar{x}` → `x‾`, `\vec{v}`
  → `→v`).
* `\mathbb{R}` → `ℝ` and `\mathcal{C}` → `𝒞`.
* `\text`, `\mathrm`, `\operatorname`, `\mathbf` and the similar commands keep their argument.
* `\left` and `\right` are removed. Braces make groups, and each run of blanks becomes one space.
-/

namespace Ideil.Lang.TexUnicode

/-- The TeX names whose Unicode is different from the Lean abbreviations, or is not in them. -/
def texTable : Array (String × String) := #[
  ("colon", ":"), ("to", "→"), ("mapsto", "↦"), ("ldots", "…"), ("cdots", "⋯"), ("dots", "…"),
  ("vdots", "⋮"), ("ddots", "⋱"), ("cdot", "⋅"), ("quad", " "), ("qquad", " "), (",", " "),
  (";", " "), (":", " "), ("!", ""), (" ", " "), ("{", "{"), ("}", "}"), ("|", "‖"), ("\\", "; "),
  ("$", "$"), ("%", "%"), ("&", "&"), ("#", "#"), ("_", "_"), ("iff", "⟺"), ("implies", "⟹"),
  ("impliedby", "⟸"), ("le", "≤"), ("leq", "≤"), ("ge", "≥"), ("geq", "≥"), ("ne", "≠"),
  ("neq", "≠"), ("lbrace", "{"), ("rbrace", "}"), ("vert", "|"), ("Vert", "‖"), ("mid", "∣"),
  ("setminus", "∖"), ("emptyset", "∅"), ("varnothing", "∅"), ("infty", "∞"), ("sum", "∑"),
  ("prod", "∏"), ("int", "∫"), ("oint", "∮"), ("bigcup", "⋃"), ("bigcap", "⋂"), ("star", "⋆"),
  ("ast", "∗"), ("prime", "′"), ("hbar", "ℏ"), ("ell", "ℓ"), ("R", "ℝ"), ("N", "ℕ"), ("Z", "ℤ"),
  ("Q", "ℚ"), ("C", "ℂ"), ("epsilon", "ϵ"), ("varepsilon", "ε"), ("phi", "ϕ"), ("varphi", "φ"),
  ("lnot", "¬"), ("neg", "¬"), ("land", "∧"), ("lor", "∨"), ("wedge", "∧"), ("vee", "∨"),
  ("langle", "⟨"), ("rangle", "⟩"), ("lfloor", "⌊"), ("rfloor", "⌋"), ("lceil", "⌈"),
  ("rceil", "⌉"), ("approx", "≈"), ("equiv", "≡"), ("sim", "∼"), ("simeq", "≃"), ("cong", "≅"),
  ("pm", "±"), ("mp", "∓"), ("times", "×"), ("div", "÷"), ("circ", "∘"), ("bullet", "•"),
  ("in", "∈"), ("notin", "∉"), ("ni", "∋"), ("subset", "⊂"), ("supset", "⊃"), ("subseteq", "⊆"),
  ("supseteq", "⊇"), ("cup", "∪"), ("cap", "∩"), ("forall", "∀"), ("exists", "∃"),
  ("partial", "∂"), ("nabla", "∇"), ("rightarrow", "→"), ("leftarrow", "←"),
  ("Rightarrow", "⇒"), ("Leftarrow", "⇐"), ("leftrightarrow", "↔"), ("Leftrightarrow", "⇔"),
  ("longrightarrow", "⟶"), ("longmapsto", "⟼"), ("perp", "⊥"), ("top", "⊤"), ("bot", "⊥"),
  ("vdash", "⊢"), ("models", "⊨"), ("oplus", "⊕"), ("otimes", "⊗"), ("triangle", "△"),
  ("angle", "∠"), ("deg", "deg"), ("sin", "sin"), ("cos", "cos"), ("tan", "tan"), ("log", "log"),
  ("ln", "ln"), ("exp", "exp"), ("lim", "lim"), ("sup", "sup"), ("inf", "inf"), ("max", "max"),
  ("min", "min"), ("det", "det"), ("dim", "dim"), ("ker", "ker"), ("gcd", "gcd"), ("arg", "arg"),
  ("Pr", "Pr"), ("liminf", "lim inf"), ("limsup", "lim sup"), ("left", ""), ("right", ""),
  ("big", ""), ("Big", ""), ("bigl", ""), ("bigr", ""), ("Bigl", ""), ("Bigr", ""),
  ("displaystyle", ""), ("limits", ""), ("nolimits", ""), ("not", "¬")]

/-- Commands whose one argument is kept as it is (fonts, text). -/
def textCmds : Array String :=
  #["text", "mathrm", "operatorname", "mathbf", "mathit", "mathsf", "mathtt", "textbf", "textit",
    "textrm", "emph", "boldsymbol", "bm", "hat", "bar", "tilde", "vec", "overline", "widehat",
    "widetilde", "dot", "ddot", "underline", "mbox"]

private def lookupTex (k : String) : Option String :=
  (texTable.find? (·.1 == k)).map (·.2)

/-- The Lean input abbreviation for key `k` (binary search in the sorted table). The same search
as `Ideil.Edit.Abbrev.lowerBound`, kept here because `Lang` sits below `Edit`
(`scripts/layers.txt`). -/
private def lookupAbbrev (k : String) : Option String := Id.run do
  let t := Ideil.Lang.Abbrev.table
  let mut lo := 0
  let mut hi := t.size
  while lo < hi do
    let mid := (lo + hi) / 2
    if t[mid]!.1 < k then lo := mid + 1 else hi := mid
  match t[lo]? with
  | some (k', v, none) => if k' == k then some v else none
  | _ => none

/-- The Unicode of command `\k`, or none (kept as `\k`). -/
def command? (k : String) : Option String :=
  (lookupTex k).orElse fun _ =>
    if k.length ≥ 2 && k.all Char.isAlpha then lookupAbbrev k else none

private def supPairs : List (Char × Char) :=
  [('0', '⁰'), ('1', '¹'), ('2', '²'), ('3', '³'), ('4', '⁴'), ('5', '⁵'), ('6', '⁶'),
   ('7', '⁷'), ('8', '⁸'), ('9', '⁹'), ('+', '⁺'), ('-', '⁻'), ('−', '⁻'), ('=', '⁼'), ('(', '⁽'),
   (')', '⁾'), ('a', 'ᵃ'), ('b', 'ᵇ'), ('c', 'ᶜ'), ('d', 'ᵈ'), ('e', 'ᵉ'), ('f', 'ᶠ'), ('g', 'ᵍ'),
   ('h', 'ʰ'), ('i', 'ⁱ'), ('j', 'ʲ'), ('k', 'ᵏ'), ('l', 'ˡ'), ('m', 'ᵐ'), ('n', 'ⁿ'), ('o', 'ᵒ'),
   ('p', 'ᵖ'), ('r', 'ʳ'), ('s', 'ˢ'), ('t', 'ᵗ'), ('u', 'ᵘ'), ('v', 'ᵛ'), ('w', 'ʷ'), ('x', 'ˣ'),
   ('y', 'ʸ'), ('z', 'ᶻ'), ('T', 'ᵀ'), ('′', '′'), (' ', ' ')]

private def subPairs : List (Char × Char) :=
  [('0', '₀'), ('1', '₁'), ('2', '₂'), ('3', '₃'), ('4', '₄'), ('5', '₅'), ('6', '₆'),
   ('7', '₇'), ('8', '₈'), ('9', '₉'), ('+', '₊'), ('-', '₋'), ('−', '₋'), ('=', '₌'), ('(', '₍'),
   (')', '₎'), ('a', 'ₐ'), ('e', 'ₑ'), ('h', 'ₕ'), ('i', 'ᵢ'), ('j', 'ⱼ'), ('k', 'ₖ'), ('l', 'ₗ'),
   ('m', 'ₘ'), ('n', 'ₙ'), ('o', 'ₒ'), ('p', 'ₚ'), ('r', 'ᵣ'), ('s', 'ₛ'), ('t', 'ₜ'), ('u', 'ᵤ'),
   ('v', 'ᵥ'), ('x', 'ₓ'), (' ', ' ')]

/-- Every character of `s` through `m`, or none when one has no entry. -/
private def mapAll (m : List (Char × Char)) (s : String) : Option String :=
  s.toList.foldlM (init := "") fun acc c => (m.lookup c).map acc.push

/-- `^s` / `_s` with `s` already approximated. -/
def script (sup : Bool) (s : String) : String :=
  let s := s.trimAscii.toString
  match mapAll (if sup then supPairs else subPairs) s with
  | some t => t
  | none =>
    let mark := if sup then "^" else "_"
    if s.length == 1 then mark ++ s else mark ++ "(" ++ s ++ ")"

/-- `ℂ ℍ ℕ ℙ ℚ ℝ ℤ` and the other double-struck capitals, and `𝒜 …` for `\mathcal`. -/
def letterFont (bb : Bool) (c : Char) : Char :=
  if !(c.isUpper) then c else
  let specials : List (Char × Char) := if bb then
      [('C', 'ℂ'), ('H', 'ℍ'), ('N', 'ℕ'), ('P', 'ℙ'), ('Q', 'ℚ'), ('R', 'ℝ'), ('Z', 'ℤ')]
    else [('B', 'ℬ'), ('E', 'ℰ'), ('F', 'ℱ'), ('H', 'ℋ'), ('I', 'ℐ'), ('L', 'ℒ'), ('M', 'ℳ'),
      ('R', 'ℛ')]
  match specials.lookup c with
  | some d => d
  | none => Char.ofNat ((if bb then 0x1D538 else 0x1D49C) + (c.toNat - 'A'.toNat))

/-- One symbol, or a longer part that must have parentheses in `a⁄b` or `√x`. -/
private def atom (s : String) : String :=
  let s := s.trimAscii.toString
  if s.length ≤ 1 || s.all Char.isAlphanum then s else "(" ++ s ++ ")"

/-- Collapse blank runs to one space. -/
private def squash (s : String) : String := Id.run do
  let mut out := ""
  let mut blank := false
  for c in s.toList do
    if c == ' ' || c == '\t' || c == '\n' then
      if !blank then out := out.push ' '
      blank := true
    else
      out := out.push c; blank := false
  return out

/-- The accent commands and their precomposed letters (`\hat{a}` → `â`). A letter without a
precomposed form takes the fallback mark after it (`\hat{x}` → `x^`), because the terminal draws no
combining marks. -/
private def accents : List (String × List (Char × Char) × String) :=
  [("hat", [('a', 'â'), ('e', 'ê'), ('i', 'î'), ('o', 'ô'), ('u', 'û'), ('c', 'ĉ'), ('g', 'ĝ'),
     ('h', 'ĥ'), ('j', 'ĵ'), ('s', 'ŝ'), ('w', 'ŵ'), ('y', 'ŷ'), ('z', 'ẑ'), ('A', 'Â'), ('E', 'Ê'),
     ('I', 'Î'), ('O', 'Ô'), ('U', 'Û')], "^"),
   ("widehat", [], "^"),
   ("bar", [('a', 'ā'), ('e', 'ē'), ('i', 'ī'), ('o', 'ō'), ('u', 'ū'), ('y', 'ȳ'), ('g', 'ḡ'),
     ('A', 'Ā'), ('E', 'Ē'), ('I', 'Ī'), ('O', 'Ō'), ('U', 'Ū'), ('Y', 'Ȳ')], "‾"),
   ("overline", [], "‾"),
   ("tilde", [('a', 'ã'), ('e', 'ẽ'), ('i', 'ĩ'), ('n', 'ñ'), ('o', 'õ'), ('u', 'ũ'), ('v', 'ṽ'),
     ('y', 'ỹ'), ('A', 'Ã'), ('N', 'Ñ'), ('O', 'Õ')], "~"),
   ("widetilde", [], "~"),
   ("dot", [('a', 'ȧ'), ('b', 'ḃ'), ('c', 'ċ'), ('d', 'ḋ'), ('e', 'ė'), ('f', 'ḟ'), ('g', 'ġ'),
     ('h', 'ḣ'), ('m', 'ṁ'), ('n', 'ṅ'), ('o', 'ȯ'), ('p', 'ṗ'), ('r', 'ṙ'), ('s', 'ṡ'), ('t', 'ṫ'),
     ('w', 'ẇ'), ('x', 'ẋ'), ('y', 'ẏ'), ('z', 'ż')], "˙"),
   ("ddot", [('a', 'ä'), ('e', 'ë'), ('i', 'ï'), ('o', 'ö'), ('u', 'ü'), ('y', 'ÿ'), ('x', 'ẍ'),
     ('t', 'ẗ'), ('A', 'Ä'), ('O', 'Ö'), ('U', 'Ü')], "¨")]

/-- `\hat{a}` and the other accents on an approximated argument. The result is one precomposed
letter, or else the argument followed by the mark. The terminal cannot draw `\vec{v}` → `v⃗`, so the
result is `→v`. -/
private def accent (name a : String) : Option String :=
  if name == "vec" || name == "overrightarrow" then some ("→" ++ atom a) else
  match accents.find? (·.1 == name) with
  | none => none
  | some (_, pre, mark) =>
    match a.trimAscii.toString.toList with
    | [c] => some ((pre.lookup c).map String.singleton |>.getD (String.singleton c ++ mark))
    | _ => some (atom a ++ mark)

/-- Groups nested deeper than this are shown as their source. Each level copies what it approximated
into its own text. Thus, without a limit, nested groups (`\frac{\frac{…`) cost the square of their
length. -/
def maxDepth : Nat := 32

/-- The source of the group whose content starts at `i`, up to its closing `}` at depth 0, and the
index after it. A later step makes the blanks shorter. -/
def rawGroup (cs : Array Char) (i : Nat) : String × Nat := Id.run do
  let mut out := ""
  let mut depth := 0
  let mut i := i
  while i < cs.size do
    let c := cs[i]!
    if c == '}' then
      if depth == 0 then return (out, i + 1)
      depth := depth - 1
    if c == '{' then depth := depth + 1
    out := out.push c; i := i + 1
  return (out, i)

mutual

/-- Approximates `cs[i:]` up to a closing `}` at depth 0 (when `inGroup` is true). The result is the
text and the index after it. `d` is the nesting depth of the groups. Past `maxDepth`, a group is
shown as its source. -/
partial def go (cs : Array Char) (i : Nat) (inGroup : Bool) (d : Nat := 0) : String × Nat :=
    Id.run do
  if inGroup && d > maxDepth then return rawGroup cs i
  let mut out := ""
  let mut i := i
  while i < cs.size do
    let c := cs[i]!
    if c == '}' then
      if inGroup then return (out, i + 1)
      i := i + 1; continue
    if c == '{' then
      let (t, j) := go cs (i + 1) true (d + 1)
      out := out ++ t; i := j; continue
    if c == '^' || c == '_' then
      let (t, j) := arg cs (i + 1) d
      out := out ++ script (c == '^') t; i := j; continue
    if c == '\'' then out := out ++ "′"; i := i + 1; continue
    if c == '~' then out := out.push ' '; i := i + 1; continue
    if c == '&' then out := out.push ' '; i := i + 1; continue
    if c == '\\' then
      let (t, j) := cmd cs i d
      out := out ++ t; i := j; continue
    out := out.push c; i := i + 1
  return (out, i)

/-- One argument at `i` (after blanks): a group, a command or one character. `d` is as for `go`. -/
partial def arg (cs : Array Char) (i : Nat) (d : Nat) : String × Nat := Id.run do
  let mut i := i
  while i < cs.size && cs[i]! == ' ' do i := i + 1
  if i ≥ cs.size then return ("", i)
  let c := cs[i]!
  if c == '{' then return go cs (i + 1) true (d + 1)
  -- a command as an argument is a nesting level (`\frac\frac…`, `\sqrt\sqrt…`)
  if c == '\\' then return cmd cs i (d + 1)
  return (String.singleton c, i + 1)

/-- The command at `i` (the backslash) and its arguments. `d` is as for `go`. Past `maxDepth`, the
command is shown as its source, and the caller handles its arguments. -/
partial def cmd (cs : Array Char) (i : Nat) (d : Nat) : String × Nat := Id.run do
  let mut j := i + 1
  while j < cs.size && cs[j]!.isAlpha do j := j + 1
  if d > maxDepth then return (String.ofList (cs.extract i j).toList ++ " ", j)
  -- a one-character command such as `\,` or `\{`
  if j == i + 1 then
    if j ≥ cs.size then return ("\\", j)
    let k := String.singleton cs[j]!
    return ((command? k).getD k, j + 1)
  let name := String.ofList (cs.extract (i + 1) j).toList
  if name == "frac" || name == "dfrac" || name == "tfrac" then
    let (a, j1) := arg cs j d
    let (b, j2) := arg cs j1 d
    return (atom a ++ "⁄" ++ atom b, j2)
  if name == "sqrt" then
    -- `\sqrt[n]{x}`: `∛x`, `∜x`, else the index raised (`ⁿ√x`)
    let k := Id.run do
      let mut k := j
      while k < cs.size && cs[k]! == ' ' do k := k + 1
      return k
    if k < cs.size && cs[k]! == '[' then
      let e := Id.run do
        let mut e := k + 1
        while e < cs.size && cs[e]! != ']' do e := e + 1
        return e
      -- the index is a nesting level of its own: past `maxDepth` it is its source, so nested
      -- indices copy at most `maxDepth` times and recurse at most that deep
      let n := if d + 1 > maxDepth then String.ofList (cs.extract (k + 1) e).toList
        else (go (cs.extract (k + 1) e) 0 false (d + 1)).1
      let (a, j1) := arg cs (e + 1) d
      let n := n.trimAscii.toString
      let root := if n == "3" then "∛" else if n == "4" then "∜" else script true n ++ "√"
      return (root ++ atom a, j1)
    let (a, j1) := arg cs j d
    return ("√" ++ atom a, j1)
  if name == "binom" || name == "dbinom" || name == "tbinom" then
    let (a, j1) := arg cs j d
    let (b, j2) := arg cs j1 d
    return ("C(" ++ a.trimAscii.toString ++ "," ++ b.trimAscii.toString ++ ")", j2)
  if name == "pmod" then
    let (a, j1) := arg cs j d
    return (" (mod " ++ a.trimAscii.toString ++ ")", j1)
  if name == "bmod" || name == "mod" then return (" mod ", j)
  if (accents.any (·.1 == name)) || name == "vec" || name == "overrightarrow" then
    let (a, j1) := arg cs j d
    return ((accent name a).getD a, j1)
  if name == "mathbb" || name == "mathcal" || name == "mathscr" then
    let (a, j1) := arg cs j d
    return (String.ofList (a.toList.map (letterFont (name == "mathbb"))), j1)
  if textCmds.contains name then return arg cs j d
  if name == "begin" || name == "end" then
    let (_, j1) := arg cs j d
    return ("", j1)
  match command? name with
  | some t => return (t, j)
  | none => return ("\\" ++ name ++ " ", j)

end

/-- The one-line Unicode approximation of a TeX formula. -/
def approx (tex : String) : String :=
  (squash (go tex.toList.toArray 0 false).1).trimAscii.toString

end Ideil.Lang.TexUnicode
