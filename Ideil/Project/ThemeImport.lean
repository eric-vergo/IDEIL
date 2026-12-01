/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Std.Data.HashMap
import Ideil.Rt.IO
import Ideil.UI.ThemeImportReport
import Ideil.UI.ThemeRules
import Ideil.Project.ThemeFile

/-!
# VS Code color themes: import and export

Preferences: Import VS Code Color Theme… reads a VS Code color theme file into a `ThemeSpec`.
Preferences: Export Color Theme for VS Code… writes one from the theme in use. Both go through the
map from slots to VS Code keys that `scripts/gen-theme-vscode.py` writes (`ThemeVsCode.keyMap`).
This is the map that generated the Dark 2026 preset.

## Import

A theme file is JSON with comments. IDEiL removes its comments and trailing commas, then parses it
(`parse`). It is data only. Nothing in it runs, and IDEiL treats it as untrusted:

* IDEiL refuses nesting deeper than `maxDepth` arrays and objects. It reads a number with an
  exponent, or longer than `maxNumber` characters, as `0` (no color theme uses one).
* IDEiL follows `include` (a base theme that the file extends) only inside the directory of the
  theme, at most `maxIncludes` files deep. It refuses an absolute path, a `~` path, any `..`
  component, and a path that is not a `.json` file. It also refuses any link in the path (on
  disk), and an include cycle.
* IDEiL refuses a file larger than `maxFileBytes`, and does not read past the limit.
* A damaged file gives one message (`load`, `ofTexts`: `Except String`).

The colors come from the `colors` of the theme. An included file comes first, and the colors of
the file that includes it win. These rules apply:

* Each slot gets the colors of its keys (`#RGB`, `#RGBA`, `#RRGGBB`, `#RRGGBBAA`).
* A color with alpha is blended with `ThemeVsCode.blend` over the surface of the slot. The surface
  is the value of its `base` key, which is itself blended onto the editor background.
* A token slot (`tm:<scopes>`) takes the `tokenColors` rule that best matches its scope stack below
  `source.lean4`. The match is by scope prefix, as in the TextMate match of VS Code. The most
  specific selector wins, and the later rule wins on a tie. The foreground and the font style are
  matched separately. When no rule matches, IDEiL tries the generic fallbacks of the slot
  (`KeyRow.tokenAlt`) in order.
* A key that the theme leaves unset leaves the color of the slot at `.default`. The terminal then
  keeps its own colors, and the owner probe of the designer still names the slot.
* A rule without a scope gives the colors of the editor when `colors` has none.

An `ideil` section (written by the export, ignored by VS Code) sets slot styles exactly
(`ThemeSpec.parseStyle?`) and the corner radius.

`ofTexts` is the full import, as a pure function of the text of the file and the texts of the
files that it includes. `load` reads the files (with the limits above) and calls it. The result is
the theme (complete: each slot listed, `.default` where unset), its mode and the counts
(`ThemeImportReport`). The name of the theme is the `name` of the file, cleaned as the theme file
cleans names (`ThemeFile.cleanName`). Else it is the name of the file.

## Export

`exportText sp` is a VS Code color theme file. It has these parts:

* `name`;
* `type` (`dark` or `light`, the mode of `sp`);
* `colors`: each plain key of the map, sorted by key. The value comes from the first slot in the
  order of the map that sets the key.
* `tokenColors`: one rule for each token scope stack, with its `fontStyle`.

Sometimes the VS Code keys cannot carry a slot exactly. Examples are two slots on one key with
different colors, an alpha key, a slot without a key, `reverse`, and a radius other than 6. Then
IDEiL writes the style of the slot to the `ideil` section. Thus an import of the export gives back
`sp` slot for slot, and a second export gives the same bytes. The colors stay those of the author
of the theme.
-/

namespace Ideil.Project.ThemeImport

open Lean (Json)
open Ideil.UI Ideil.Term

/-! ### Limits -/

/-- The largest theme file read, in bytes (each file of an `include` chain). -/
def maxFileBytes : Nat := 2 * 1024 * 1024

/-- The most files an `include` chain follows below the theme file itself. -/
def maxIncludes : Nat := 4

/-- The deepest nesting of arrays and objects read. -/
def maxDepth : Nat := 64

/-- The longest number read, in characters. A longer one, or one with an exponent, reads as `0`. -/
def maxNumber : Nat := 32

/-- The longest `include` path read, in characters. -/
def maxPath : Nat := 1024

/-! ### JSON with comments -/

/-- Where the comment scanner is. -/
inductive ScanState where
  /-- Outside strings and comments. -/
  | normal
  /-- Inside a string. -/
  | str
  /-- Inside a string, after a backslash. -/
  | esc
  /-- Inside a `//` comment. -/
  | line
  /-- Inside a `/* */` comment. -/
  | block
  /-- Inside a `/* */` comment, after a `*`. -/
  | blockStar
deriving BEq, Inhabited

/-- The comment scanner's state (`strip`). -/
structure Scan where
  /-- The text kept so far. -/
  out : String := ""
  /-- Where the scanner is. -/
  st : ScanState := .normal
  /-- A `/` seen outside strings, not yet known to start a comment. -/
  slash : Bool := false
  /-- A `,` held back until the next character that is not space or a comment shows if it is a
  trailing comma. -/
  comma : Bool := false
  /-- The number that is read now, held back until it ends. -/
  num : String := ""
  /-- The number that is read now has an exponent. -/
  numExp : Bool := false
  /-- The nesting depth of arrays and objects. -/
  depth : Nat := 0
  /-- True if the nesting went deeper than `maxDepth`. -/
  tooDeep : Bool := false
deriving Inhabited

namespace Scan

/-- The scanner with the held-back number written out: as read, or `0` when it is longer than
`maxNumber` or has an exponent. -/
def flushNum (s : Scan) : Scan :=
  if s.num.isEmpty then s else
  let n := if s.numExp || s.num.length > maxNumber then "0" else s.num
  { s with out := s.out ++ n, num := "", numExp := false }

/-- True if `c` continues a number. -/
def numChar (c : Char) : Bool :=
  c.isDigit || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E'

/-- One character outside strings and comments that is not a `/`. -/
def normalChar (s : Scan) (c : Char) : Scan :=
  -- inside a number
  if !s.num.isEmpty && numChar c then
    { s with num := s.num.push c, numExp := s.numExp || c == 'e' || c == 'E' } else
  let s := s.flushNum
  if c == ' ' || c == '\t' || c == '\n' || c == '\r' then
    if s.comma then s else { s with out := s.out.push c }
  else if c == ',' then
    { s with out := if s.comma then s.out.push ',' else s.out, comma := true }
  else if c == '}' || c == ']' then
    -- a trailing comma is dropped
    { s with out := s.out.push c, comma := false, depth := s.depth - 1 }
  else
    let s := if s.comma then { s with out := s.out.push ',', comma := false } else s
    if c == '-' || c.isDigit then { s with num := String.singleton c } else
    let s := if c == '{' || c == '[' then
        { s with depth := s.depth + 1, tooDeep := s.tooDeep || s.depth + 1 > maxDepth } else s
    { s with out := s.out.push c, st := if c == '"' then .str else .normal }

/-- One character. -/
def step (s : Scan) (c : Char) : Scan :=
  match s.st with
  | .str =>
    { s with out := s.out.push c,
             st := if c == '\\' then .esc else if c == '"' then .normal else .str }
  | .esc => { s with out := s.out.push c, st := .str }
  | .line => if c == '\n' then normalChar { s with st := .normal } c else s
  | .block => if c == '*' then { s with st := .blockStar } else s
  | .blockStar =>
    if c == '/' then { s with st := .normal }
    else if c == '*' then s else { s with st := .block }
  | .normal =>
    if s.slash then
      let s := { s with slash := false }
      if c == '/' then { s.flushNum with st := .line }
      else if c == '*' then { s.flushNum with st := .block }
      else normalChar (normalChar s '/') c
    else if c == '/' then { s with slash := true }
    else normalChar s c

end Scan

/-- The text of a JSON-with-comments file as plain JSON. Comments and trailing commas are removed,
and long numbers and numbers with an exponent read as `0`. The result is an error for an unclosed
comment, or for nesting deeper than `maxDepth`. A byte order mark at the start is skipped. -/
def strip (t : String) : Except String String :=
  let t := if t.startsWith "﻿" then (t.drop 1).toString else t
  let s := t.foldl Scan.step {}
  let s := if s.slash then Scan.normalChar { s with slash := false } '/' else s
  let s := s.flushNum
  let s := if s.comma then { s with out := s.out.push ',' } else s
  if s.tooDeep then .error s!"nested deeper than {maxDepth} levels"
  else if s.st == .block || s.st == .blockStar then .error "a comment is not closed"
  else .ok s.out

/-- A message from outside (that of a parser, a name from the file) as IDEiL shows it. It has no
control, direction-changing or invisible characters, and at most 120 characters. -/
def shown (m : String) : String :=
  let m := ThemeFile.cleanName m
  if m.length > 120 then (m.take 119).toString ++ "…" else m

/-- The JSON value of a JSON-with-comments text (`strip`, then `Json.parse`). -/
def parse (t : String) : Except String Json := do
  let s ← strip t
  match Json.parse s with
  | .ok j => .ok j
  | .error e => .error s!"not valid JSON ({shown e})"

/-! ### The theme file's contents -/

/-- A color as VS Code writes it, normalized: `#RRGGBB` or `#RRGGBBAA` in upper case (`#RGB` and
`#RGBA` expanded). The result is `none` for anything else. -/
def normHex? (v : String) : Option String :=
  match v.toList with
  | '#' :: cs =>
    if !cs.all Ideil.Core.Hex.isHexDigit then none else
    let cs := cs.map Char.toUpper
    match cs.length with
    | 3 | 4 => some ("#" ++ String.ofList (cs.flatMap fun c => [c, c]))
    | 6 | 8 => some ("#" ++ String.ofList cs)
    | _ => none
  | _ => none

/-- One `tokenColors` rule. -/
structure Rule where
  /-- Its selectors, each a list of scopes (an ancestor first). It is empty for a rule without a
  scope, which gives the colors of the editor. -/
  sels : Array (Array String) := #[]
  /-- True if the rule has a scope, but IDEiL did not read any of its selectors. -/
  hasScope : Bool := false
  /-- Its foreground, normalized (`normHex?`). -/
  fg? : Option String := none
  /-- Its background (a rule without a scope only), normalized. -/
  bg? : Option String := none
  /-- Its font style, as written. -/
  fontStyle? : Option String := none
deriving Repr, BEq, Inhabited

/-- One theme file's contents. -/
structure Doc where
  /-- `name`. -/
  name? : Option String := none
  /-- `type` (`dark`, `light`, `hc-black`, `hc-light`). -/
  kind? : Option String := none
  /-- `include`, as written. -/
  include? : Option String := none
  /-- `colors`: each key with its value (`none`: not a string). -/
  colors : Array (String × Option String) := #[]
  /-- `tokenColors` (as rules). -/
  rules : Array Rule := #[]
  /-- The entries of `tokenColors` that are not rules, and a `tokenColors` that names a file (a
  `.tmTheme`, which is not read). -/
  badRules : Nat := 0
  /-- The entries of `semanticTokenColors` (not read). -/
  semantic : Nat := 0
  /-- The slot styles of the `ideil` section: slot key and style text (`none`: not a string). -/
  styles : Array (String × Option String) := #[]
  /-- The `ideil` section's corner radius, as written (`none`: absent). -/
  radius? : Option Json := none
deriving Inhabited

/-- The selector text `t` as scopes, or `none` when it uses what this reader does not match
(exclusions `-`, groups, `|`, `&`). -/
def selector? (t : String) : Option (Array String) :=
  let parts := (t.split Char.isWhitespace).toList.map (·.toString) |>.filter (!·.isEmpty)
  if parts.isEmpty || parts.any (fun p => p.startsWith "-" || p.any fun c =>
    c == '(' || c == ')' || c == '|' || c == '&' || c == ',') then none
  else some parts.toArray

/-- The selectors of a rule's `scope` (a string of comma-separated selectors, or an array of
them). -/
def selectorsOf (j : Json) : Array (Array String) :=
  let one (s : String) : Array (Array String) :=
    ((s.splitOn ",").filterMap selector?).toArray
  match j with
  | .str s => one s
  | .arr xs => xs.flatMap fun x => match x with | .str s => one s | _ => #[]
  | _ => #[]

/-- A field of an object, `none` when absent or `null`. -/
def field? (j : Json) (k : String) : Option Json :=
  match j.getObjVal? k with
  | .ok v => if v.isNull then none else some v
  | .error _ => none

/-- A string field, `none` when absent or not a string. -/
def strField? (j : Json) (k : String) : Option String :=
  match field? j k with
  | some (.str s) => some s
  | _ => none

/-- The entries of an object field (empty when absent or not an object). -/
def entries (j : Json) (k : String) : Array (String × Json) :=
  match field? j k with
  | some (.obj kvs) => kvs.foldl (fun acc k v => acc.push (k, v)) #[]
  | _ => #[]

/-- A `tokenColors` entry as a rule (`none`: not a rule). -/
def ruleOf? (j : Json) : Option Rule := do
  let st ← field? j "settings"
  let fg? := (strField? st "foreground").bind normHex?
  let bg? := (strField? st "background").bind normHex?
  let fontStyle? := strField? st "fontStyle"
  match field? j "scope" with
  | some sc => some { sels := selectorsOf sc, hasScope := true, fg?, fontStyle? }
  | none => some { fg?, bg?, fontStyle? }

/-- The contents of the JSON value of a theme file. The result is an error when it is not an object.
-/
def docOf (j : Json) : Except String Doc := do
  let .obj _ := j | .error "not a colour theme (the file is not a JSON object)"
  let colors := (entries j "colors").map fun (k, v) =>
    (k, match v with | .str s => some s | _ => none)
  let (rules, badRules) : Array Rule × Nat := match field? j "tokenColors" with
    | some (.arr xs) => xs.foldl (init := (#[], 0)) fun (rs, b) x =>
        match ruleOf? x with | some r => (rs.push r, b) | none => (rs, b + 1)
    | some _ => (#[], 1)
    | none => (#[], 0)
  let semantic := (entries j "semanticTokenColors").size
  let ideil := (field? j "ideil").getD Json.null
  let styles := (entries ideil "styles").map fun (k, v) =>
    (k, match v with | .str s => some s | _ => none)
  return { name? := strField? j "name", kind? := strField? j "type",
           include? := strField? j "include", colors, rules, badRules, semantic, styles,
           radius? := field? ideil "radius" }

/-! ### Include paths -/

/-- An `include` path `inc` written in a file at directory `dir` (relative to the directory of the
theme, `""` for the theme itself). The result is the path of the file relative to the directory of
the theme. Else it is the reason why IDEiL refuses it (see the module doc). -/
def resolveInclude (dir inc : String) : Except String String := do
  let what := s!"include \"{shown inc}\""
  if inc.isEmpty || inc.length > maxPath || inc.any ThemeFile.hostileChar || inc.contains '\\' then
    .error s!"{what} is not a plain relative path"
  if inc.startsWith "/" || inc.startsWith "~" then .error s!"{what} is an absolute path"
  let comps := (inc.splitOn "/").filter fun c => !c.isEmpty && c != "."
  if comps.contains ".." then .error s!"{what} leaves the theme's folder"
  if comps.isEmpty || !inc.endsWith ".json" then .error s!"{what} is not a .json file"
  let base := (dir.splitOn "/").filter (!·.isEmpty)
  return "/".intercalate (base ++ comps)

/-- The directory of a path relative to the theme's directory (`""`: the theme's own). -/
def dirOf (rel : String) : String :=
  "/".intercalate ((rel.splitOn "/").dropLast)

/-- The theme file `main` and its `include` chain, the theme file first. The text of each included
file comes from `fetch`, with its path relative to the directory of the theme (`resolveInclude`).
IDEiL refuses a chain of more than `maxIncludes` files, and a cycle. The result also has the texts
fetched, by path. -/
def chain {m : Type → Type} [Monad m] (main : String)
    (fetch : String → ExceptT String m String) :
    ExceptT String m (Array Doc × Array (String × String)) := do
  let d ← liftExcept (parse main >>= docOf)
  let mut docs := #[d]
  let mut texts : Array (String × String) := #[]
  let mut seen : Array String := #[]
  let mut cur := d
  let mut dir := ""
  for _ in [0:maxIncludes + 1] do
    let some inc := cur.include? | return (docs, texts)
    if docs.size > maxIncludes then
      throw s!"includes nest deeper than {maxIncludes} files"
    let rel ← liftExcept (resolveInclude dir inc)
    if seen.contains rel then throw s!"include \"{shown rel}\" includes itself again (a cycle)"
    seen := seen.push rel
    let t ← fetch rel
    texts := texts.push (rel, t)
    let d ← liftExcept ((parse t >>= docOf).mapError fun e => s!"{shown rel}: {e}")
    docs := docs.push d
    cur := d
    dir := dirOf rel
  return (docs, texts)
where
  /-- An `Except` in `ExceptT`. -/
  liftExcept {α : Type} (e : Except String α) : ExceptT String m α :=
    match e with | .ok a => pure a | .error x => throw x

/-! ### The mapping -/

/-- A theme's merged contents (an `include` chain merged, the base first). -/
structure Merged where
  /-- The colors by key, valid ones only. -/
  colors : Std.HashMap String String := {}
  /-- Each `colors` entry (the key of a later file replaces that of an earlier file), and if its
  value is a color. -/
  keys : Std.HashMap String Bool := {}
  /-- The token rules, in order (an included file's first). -/
  rules : Array Rule := #[]
  /-- Entries that are not read at all (`Doc.badRules`, `Doc.semantic`). -/
  unread : Nat := 0
  /-- The `ideil` section's styles by slot key (`none`: not a string). -/
  styles : Std.HashMap String (Option String) := {}
  /-- The `ideil` radius. -/
  radius? : Option Json := none
  /-- The theme's name. -/
  name? : Option String := none
  /-- The theme's `type`. -/
  kind? : Option String := none
deriving Inhabited

/-- The chain merged. The base comes first, the colors and styles of each later file win, and the
rules stay in order. -/
def merge (docs : Array Doc) : Merged :=
  docs.reverse.foldl (init := {}) fun m d =>
    let m := d.colors.foldl (init := m) fun m (k, v?) =>
      match v?.bind normHex? with
      | some h => { m with colors := m.colors.insert k h, keys := m.keys.insert k true }
      | none => { m with colors := m.colors.erase k, keys := m.keys.insert k false }
    let m := d.styles.foldl (init := m) fun m (k, v) => { m with styles := m.styles.insert k v }
    { m with rules := m.rules ++ d.rules, unread := m.unread + d.badRules + d.semantic,
             radius? := d.radius?.orElse fun _ => m.radius?,
             name? := d.name?.orElse fun _ => m.name?, kind? := d.kind?.orElse fun _ => m.kind? }

/-- True if scope `sc` is the selector part `sel`, or is below it. -/
def scopeMatches (sel sc : String) : Bool := sc == sel || sc.startsWith (sel ++ ".")

/-- The specificity of selector `parts` on scope stack `stack` (the innermost scope last). It is the
depth of its last part and the number of ancestor parts. The result is `none` when it does not
match. Its last part must match the innermost scope, and its other parts must match ancestors in
order. -/
def specificity? (parts stack : Array String) : Option (Nat × Nat) := Id.run do
  let some last := parts.back? | return none
  let some inner := stack.back? | return none
  if !scopeMatches last inner then return none
  -- `i`: the scopes below the last one matched, searched from the innermost outwards
  let mut i := stack.size - 1
  for p in parts.pop.reverse do
    let mut found := false
    for _ in [0:i] do
      i := i - 1
      if scopeMatches p (stack.getD i "") then
        found := true
        break
    if !found then return none
  return some ((last.splitOn ".").length, parts.size - 1)

/-- The winning foreground and font style of the rules for scope stack `stack`, each with the index
of the rule that it came from. The winner is the matching selector of greatest specificity, and the
later rule on a tie. -/
def tokenOf (rules : Array Rule) (stack : Array String) :
    Option (String × Nat) × Option (String × Nat) := Id.run do
  let mut fg : Option (String × Nat × (Nat × Nat)) := none
  let mut fs : Option (String × Nat × (Nat × Nat)) := none
  let better (a b : Nat × Nat) : Bool := a.1 > b.1 || (a.1 == b.1 && a.2 ≥ b.2)
  for h : i in [0:rules.size] do
    let r := rules[i]
    for sel in r.sels do
      let some sp := specificity? sel stack | continue
      if let some c := r.fg? then
        if fg.all fun (_, _, b) => better sp b then fg := some (c, i, sp)
      if let some f := r.fontStyle? then
        if fs.all fun (_, _, b) => better sp b then fs := some (f, i, sp)
  return (fg.map fun (c, i, _) => (c, i), fs.map fun (f, i, _) => (f, i))

/-- The color of `#RRGGBB` (`.default` for anything else). -/
def colorOfHex (h : String) : Color :=
  match ThemeSpec.hexBytes? h with
  | some #[x, y, z] => .rgb x.toUInt8 y.toUInt8 z.toUInt8
  | _ => .default

/-- The mode of a theme's `type` (`light` and `hc-light` are light), else of its editor
background. -/
def modeOf (kind? : Option String) (editorBg? : Option String) : ThemeRules.ThemeMode :=
  match kind?.map String.toLower with
  | some k => if (k.splitOn "light").length > 1 then .light else .dark
  | none =>
    match editorBg?.bind ThemeSpec.hexBytes? with
    | some bs => if bs.getD 0 0 + bs.getD 1 0 + bs.getD 2 0 > 384 then .light else .dark
    | none => .dark

/-- What the mapping read: the theme, its mode and the counts of the entries used. -/
structure Mapped where
  /-- The theme (complete, with `.default` where the file sets nothing). -/
  spec : ThemeSpec
  /-- Its mode. -/
  mode : ThemeRules.ThemeMode
  /-- The entries the mapping used. -/
  read : Nat
  /-- The entries it did not use. -/
  ignored : Nat
  /-- The slots that got a color. -/
  slotsSet : Nat

/-- The value of the surface key `k`, blended onto the editor background `ebg`. When the theme has
no value, IDEiL uses the fallbacks of VS Code itself (`ThemeVsCode.nullFallbacks`). The result is
`ebg` when nothing is found. -/
def baseOf (plain : String → Option String) (ebg k : String) : Nat → String
  | 0 => ebg
  | fuel + 1 =>
    match plain k with
    | some h => ThemeVsCode.blend h ebg
    | none =>
      match (ThemeVsCode.nullFallbacks.find? (·.1 == k)).map (·.2) with
      | some k' => baseOf plain ebg k' fuel
      | none => ebg

/-- The winning foreground and font style of the first of the scope stacks `stacks` (each below
`source.lean4`) that a rule matches. -/
def tokenFor (rules : Array Rule) (stacks : Array String) :
    Option (String × Nat) × Option (String × Nat) := Id.run do
  for st in stacks do
    let stack := #["source.lean4"] ++ ((st.splitOn " ").filter (!·.isEmpty)).toArray
    let r := tokenOf rules stack
    if r.1.isSome || r.2.isSome then return r
  return (none, none)

/-- The color key that a mapping key reads (`lean4:<k>` and `alpha:<k>:<AA>` read `<k>`). The result
is `none` for none, and for a token key. -/
def colorKey? (k : String) : Option String :=
  if k.isEmpty || k.startsWith "tm:" then none
  else if k.startsWith "alpha:" then (k.splitOn ":")[1]?
  else if k.startsWith "lean4:" then some (k.drop 6).toString
  else some k

/-- The theme of merged contents `m` through the slot map (module doc), named `name`. -/
def mapTheme (m : Merged) (name : String) : Mapped := Id.run do
  let mut used : Std.HashSet String := {}
  let mut usedRules : Std.HashSet Nat := {}
  -- the rules without a scope give the editor's colours when `colors` has none
  let globalFg := m.rules.findSomeRev? fun r => if r.hasScope then none else r.fg?
  let globalBg := m.rules.findSomeRev? fun r => if r.hasScope then none else r.bg?
  let editorBg? := (m.colors.get? "editor.background").orElse fun _ => globalBg
  let mode := modeOf m.kind? editorBg?
  let dflt := if mode == .light then "#FFFFFF" else "#1E1E1E"
  let ebg := ((editorBg?.getD dflt).take 7).toString
  let plain (k : String) : Option String :=
    (m.colors.get? k).orElse fun _ =>
      if k == "editor.background" then globalBg else
      if k == "editor.foreground" then globalFg else none
  let mut out : Array (ThemeSlot × Style) := #[]
  let mut set := 0
  for kr in ThemeVsCode.keyMap do
    let base := baseOf plain ebg kr.base 5
    let mut flags := (kr.flags.splitOn " ").filter (!·.isEmpty)
    let mut cols : Array Color := #[]
    for (k, isFg) in #[(kr.fgKey, true), (kr.bgKey, false)] do
      let mut v? : Option String := none
      if k.startsWith "tm:" then
        let stacks := #[(k.drop 3).toString] ++ (if isFg then kr.tokenAlt else #[])
        let (fg?, fs?) := tokenFor m.rules stacks
        if let some (f, i) := fs? then
          usedRules := usedRules.insert i
          flags := flags ++ ((f.splitOn " ").filter fun w =>
            w == "bold" || w == "italic" || w == "underline")
        if let some (c, i) := fg? then
          usedRules := usedRules.insert i
          v? := some c
      else if let some key := colorKey? k then
        if let some h := plain key then
          used := used.insert key
          v? := some (if k.startsWith "alpha:" then
            (h.take 7).toString ++ ((k.splitOn ":")[2]?.getD "") else h)
      cols := cols.push ((v?.map fun h => colorOfHex (ThemeVsCode.blend h base)).getD .default)
    let fg := cols.getD 0 .default
    let bg := cols.getD 1 .default
    if fg != .default || bg != .default then set := set + 1
    out := out.push (kr.slot, { fg, bg, bold := flags.contains "bold",
                                italic := flags.contains "italic",
                                underline := flags.contains "underline" })
  -- the editor's colours from a rule without a scope
  if (m.colors.get? "editor.foreground").isNone && globalFg.isSome ||
      (m.colors.get? "editor.background").isNone && globalBg.isSome then
    for h : i in [0:m.rules.size] do
      if !m.rules[i].hasScope then usedRules := usedRules.insert i
  let mut sp : ThemeSpec := { name, radiusPx := 6, styles := ThemeSlot.all.map fun sl =>
    (sl, ((out.find? (·.1 == sl)).map (·.2)).getD {}) }
  -- the `ideil` section
  let mut good := 0
  for (k, v?) in m.styles.toArray do
    match ThemeSlot.ofKey? k, v?.bind ThemeSpec.parseStyle? with
    | some sl, some st =>
      let was := sp.get sl
      let had := was.fg != .default || was.bg != .default
      let has := st.fg != .default || st.bg != .default
      if !had && has then set := set + 1
      if had && !has then set := set - 1
      sp := sp.set sl st
      good := good + 1
    | _, _ => pure ()
  let mut radiusOk := false
  if let some (.num n) := m.radius? then
    if let some r := (toString n).toNat? then
      if r ≤ 64 then
        sp := { sp with radiusPx := r }
        radiusOk := true
  let colorKeys := m.keys.size
  let usedKeys := (m.keys.toArray.filter fun (k, ok) => ok && used.contains k).size
  let goodAll := good + (if radiusOk then 1 else 0)
  let read := usedKeys + usedRules.size + goodAll
  let ignored := (colorKeys - usedKeys) + (m.rules.size - usedRules.size) + m.unread +
    (m.styles.size + (if m.radius?.isSome then 1 else 0) - goodAll)
  return { spec := sp, mode, read, ignored, slotsSet := set }

/-- The import as a pure function. The inputs are these:

* the text `main` of the theme file;
* the texts of the files that it includes, by their paths relative to its directory (`incs`);
* its file name `file` (for the counts and a theme without a name).

The result is the theme, its mode and the counts, or the reason why the file cannot be read (see
the module doc). -/
def ofTexts (main : String) (incs : Array (String × String) := #[]) (file : String := "") :
    Except String (ThemeSpec × ThemeRules.ThemeMode × ThemeImportReport) := do
  let fetch (rel : String) : ExceptT String Id String :=
    match incs.find? (·.1 == rel) with
    | some (_, t) => pure t
    | none => throw s!"include \"{shown rel}\" was not found"
  let (docs, _) ← (chain main fetch).run
  let m := merge docs
  let stem := ((file.splitOn "/").getLast!.splitOn ".json").head!
  let n := ThemeFile.cleanName ((m.name?.map ThemeFile.cleanName).filter (!·.isEmpty) |>.getD stem)
  let name := if n.isEmpty then "Imported theme" else n
  let r := mapTheme m name
  let total := ThemeSlot.all.size
  return (r.spec, r.mode,
    { name, file := (file.splitOn "/").getLast!, included := docs.size - 1, keysRead := r.read,
      keysIgnored := r.ignored, slotsSet := r.slotsSet, slotsDefault := total - r.slotsSet,
      contrast := (ThemeRules.failures r.spec).size })

/-! ### Reading the files -/

/-- The text of the file `p` (`Ideil.Rt.IO.readUser`: opened without blocking, read only when it is
a regular file). The result is an error when it is not a plain file, is larger than `maxFileBytes`,
or is not UTF-8. IDEiL reads nothing past the limit. -/
def readCapped (p : System.FilePath) : IO (Except String String) := do
  match ← Ideil.Rt.IO.readUser p maxFileBytes with
  | .absent | .refused (.failed _) | .refused .badLink => return .error "it cannot be read"
  | .refused (.tooLarge ..) => return .error s!"it is larger than {maxFileBytes / 1048576} MiB"
  | .refused _ => return .error "it is not a file"
  | .ok b _ =>
    match String.fromUTF8? b with
    | some t => return .ok t
    | none => return .error "it is not UTF-8 text"

/-- The text of the included file `rel` (relative to the directory `dir` of the theme). IDEiL
refuses it when a component of its path is a link (it follows none), or when it cannot be read
(`readCapped`). -/
def readInclude (dir : System.FilePath) (rel : String) : IO (Except String String) := do
  let comps := rel.splitOn "/"
  let mut p := dir
  for c in comps do
    p := p / c
    let st ← try pure (some (← Ideil.Rt.IO.lstat p)) catch _ => pure none
    match st with
    | none => return .error s!"include \"{shown rel}\" was not found"
    | some st => if st.kind == .link then
        return .error s!"include \"{shown rel}\" goes through a link, which is not followed"
  match ← readCapped p with
  | .ok t => return .ok t
  | .error e => return .error s!"include \"{shown rel}\": {e}"

/-- Imports the VS Code color theme file `p` and the files that it includes (see the module doc).
The result is the theme, its mode and the counts, or the reason why it cannot be imported. -/
def load (p : System.FilePath) :
    IO (Except String (ThemeSpec × ThemeRules.ThemeMode × ThemeImportReport)) := do
  let main ← match ← readCapped p with
    | .ok t => pure t
    | .error e => return Except.error e
  let dir := p.parent.getD "."
  -- the include chain is read with the limits, then `ofTexts` maps it
  let fetch (rel : String) : ExceptT String IO String := ExceptT.mk (readInclude dir rel)
  match ← (chain main fetch).run with
  | .error e => return Except.error e
  | .ok (_, incs) => return ofTexts main incs (p.fileName.getD p.toString)

/-! ### Export -/

/-- `#RRGGBB` of a color (the 16 and 256 colors as xterm draws them). The result is `none` for
`.default`. -/
def hexOfColor (c : Color) : Option String :=
  let h (x : Nat × Nat × Nat) := Ideil.Core.Hex.rgbHexUpper x.1 x.2.1 x.2.2
  match c with
  | .default => none
  | .std n => some (h (Ansi.ansi16.getD (n % 8) (0, 0, 0)))
  | .bright n => some (h (Ansi.ansi16.getD (8 + n % 8) (0, 0, 0)))
  | .idx n => some (h (Ansi.idxRgb n))
  | .rgb r g b => some (Ideil.Core.Hex.rgbHexUpper r.toNat g.toNat b.toNat)

/-- A token rule of the export: its scope stack, foreground and font style. -/
structure TokenOut where
  /-- The scope stack (below `source.lean4`), as the selector. -/
  scope : String
  /-- The foreground (`none`: the rule sets only the font style). -/
  fg? : Option String
  /-- The font style (`""`: none). -/
  fontStyle : String
deriving BEq, Inhabited

/-- What the export writes before its `ideil` section: the colors by key and the token rules. -/
def vsCodePart (sp : ThemeSpec) : Array (String × String) × Array TokenOut := Id.run do
  let sp := sp.complete
  let mut colors : Std.HashMap String String := {}
  let mut order : Array String := #[]
  let mut toks : Array TokenOut := #[]
  for kr in ThemeVsCode.keyMap do
    let st := sp.get kr.slot
    for (k, c) in #[(kr.fgKey, st.fg), (kr.bgKey, st.bg)] do
      if k.isEmpty || k.startsWith "alpha:" then continue
      if k.startsWith "tm:" then
        let scope := (k.drop 3).toString
        if toks.any (·.scope == scope) then continue
        let fl := (if st.bold then ["bold"] else []) ++ (if st.italic then ["italic"] else []) ++
          (if st.underline then ["underline"] else [])
        let fg? := hexOfColor c
        if fg?.isNone && fl.isEmpty then continue
        toks := toks.push { scope, fg?, fontStyle := " ".intercalate fl }
        continue
      let key := if k.startsWith "lean4:" then (k.drop 6).toString else k
      if colors.contains key then continue
      if let some h := hexOfColor c then
        colors := colors.insert key h
        order := order.push key
  let sorted := order.qsort (· < ·)
  return (sorted.map fun k => (k, colors.getD k ""), toks)

/-- The merged contents an export's VS Code part reads back as. -/
def mergedOf (sp : ThemeSpec) (colors : Array (String × String)) (toks : Array TokenOut) :
    Merged :=
  { colors := colors.foldl (fun m (k, v) => m.insert k v) {},
    keys := colors.foldl (fun m (k, _) => m.insert k true) {},
    rules := toks.map fun t =>
      { sels := #[((t.scope.splitOn " ").filter (!·.isEmpty)).toArray], hasScope := true,
        fg? := t.fg?, fontStyle? := some t.fontStyle },
    name? := some sp.name,
    kind? := some (if ThemeRules.ThemeMode.light == modeOfSpec sp then "light" else "dark") }
where
  /-- The mode of a spec: light when its editor background is an explicit light color. -/
  modeOfSpec (sp : ThemeSpec) : ThemeRules.ThemeMode :=
    match (sp.get .editor).bg with
    | .rgb r g b => if r.toNat + g.toNat + b.toNat > 384 then .light else .dark
    | _ => .dark

/-- The slots whose style the VS Code part does not carry exactly, with their styles. -/
def ideilStyles (sp : ThemeSpec) : Array (ThemeSlot × Style) :=
  let sp := sp.complete
  let (colors, toks) := vsCodePart sp
  let back := (mapTheme (mergedOf sp colors toks) sp.name).spec
  ThemeSlot.all.filterMap fun sl =>
    let st := sp.get sl
    if back.get sl == st then none else some (sl, st)

/-- A JSON string literal. -/
def jstr (s : String) : String := Lean.Json.renderString s

/-- The VS Code color theme file of `sp` (see the module doc), deterministic and indented with two
spaces. -/
def exportText (sp : ThemeSpec) : String := Id.run do
  let sp := sp.complete
  let (colors, toks) := vsCodePart sp
  let mode := (mergedOf sp colors toks).kind?.getD "dark"
  let extra := ideilStyles sp
  let mut o : Array String := #["{", "  \"$schema\": \"vscode://schemas/color-theme\",",
    s!"  \"name\": {jstr sp.name},", s!"  \"type\": {jstr mode},", "  \"colors\": {"]
  for h : i in [0:colors.size] do
    let (k, v) := colors[i]
    o := o.push s!"    {jstr k}: {jstr v}{if i + 1 < colors.size then "," else ""}"
  o := o.push "  },"
  o := o.push "  \"tokenColors\": ["
  for h : i in [0:toks.size] do
    let t := toks[i]
    let fg := match t.fg? with
      | some c => #[s!"        \"foreground\": {jstr c},"]
      | none => #[]
    o := o ++ #["    {", s!"      \"scope\": {jstr t.scope},", "      \"settings\": {"] ++ fg ++
      #[s!"        \"fontStyle\": {jstr t.fontStyle}", "      }",
        s!"    }{if i + 1 < toks.size then "," else ""}"]
  let hasIdeil := !extra.isEmpty || sp.radiusPx != 6
  o := o.push s!"  ]{if hasIdeil then "," else ""}"
  if hasIdeil then
    o := o.push "  \"ideil\": {"
    let rad := if sp.radiusPx != 6 then #[s!"    \"radius\": {sp.radiusPx}"] else #[]
    let stl : Array String := if extra.isEmpty then #[] else
      #["    \"styles\": {"] ++ (extra.mapIdx fun i (sl, st) =>
        s!"      {jstr sl.key}: {jstr (ThemeSpec.styleStr st)}\
          {if i + 1 < extra.size then "," else ""}") ++ #["    }"]
    let parts := (if rad.isEmpty then #[] else
      #[rad[0]! ++ (if stl.isEmpty then "" else ",")]) ++ stl
    o := o ++ parts
    o := o.push "  }"
  o := o.push "}"
  return "\n".intercalate o.toList ++ "\n"

/-- What an export to a path did (`save`). -/
inductive ExportResult where
  /-- The file was written. The value is the message to show. -/
  | written (msg : String)
  /-- Nothing was written. The message gives the reason. -/
  | refused (msg : String)
  /-- A color theme is already at the path (`link`: the path is a symbolic link to one). Nothing was
  written, and IDEiL asks the user first (`save` again with `replace`). -/
  | ask (link : Bool)
  deriving Repr, BEq, Inhabited

/-- Writes the export of `sp` to `p`. IDEiL refuses it in these cases:

* `p` does not end in `.json`;
* `p` is the theme file in use (`ThemeFile.path`);
* `p` is an existing file that is not a color theme.

IDEiL replaces a file only when it is a color theme already, and only with `replace`. Else the
result is `ask`. The text is written to a new temporary file next to `p`, flushed and renamed over
it (`Rt.IO.writeDurable`). Thus a failed write leaves the old file complete. A symbolic link at
`p` is replaced by the new file, and the file that it refers to stays as it is. IDEiL takes a path
that was free only if it is still free (an exclusive rename). Thus it never replaces a file that was
put there in the meantime. -/
def save (sp : ThemeSpec) (p : System.FilePath) (replace : Bool := false) : IO ExportResult := do
  let name := p.fileName.getD p.toString
  if !p.toString.endsWith ".json" then
    return .refused s!"Not exported: {shown name} is not a .json file"
  if (← ThemeFile.path).any (·.toString == p.toString) then
    return .refused s!"Not exported: {shown name} is the theme file"
  let link ← Ideil.Rt.IO.isLink p
  let there ← Ideil.Rt.IO.fileExists p
  if there then
    match ← readCapped p with
    | .ok t =>
      match parse t >>= docOf with
      | .ok d => if d.colors.isEmpty && d.rules.isEmpty then
          return .refused s!"Not exported: {shown name} exists and is not a colour theme"
      | .error _ => return .refused s!"Not exported: {shown name} exists and is not a colour theme"
    | .error _ => return .refused s!"Not exported: {shown name} exists and cannot be read"
    unless replace do return .ask link
  try
    -- a path that was free takes the export only while it still is
    discard <| Ideil.Rt.IO.writeDurable p (exportText sp).toUTF8 (some (← ConfigDir.tempFor p))
      (exclusive := !there && !link)
    return .written <| s!"Exported for VS Code to {p}" ++
      (if link then " (the link there was replaced; the file it pointed to is unchanged)" else "")
  catch _ => return .refused s!"Not exported: could not write {p}"

end Ideil.Project.ThemeImport
