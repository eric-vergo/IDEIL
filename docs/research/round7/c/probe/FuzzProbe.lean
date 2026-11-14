/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Vt
import Ideil.Term.Input
import Ideil.UI.Markdown
import Ideil.Core.Regex
import Ideil.Core.Url
import Ideil.Lang.TexUnicode
import Ideil.Lang.MathScan
import Ideil.Lang.Scan
import Ideil.Project.Ignore
import Ideil.Project.Serve
import Ideil.UI.Git
import Ideil.UI.Image
import Ideil.UI.ThemeSpec
import Ideil.UI.SessionText
import Ideil.UI.Config
import Ideil.UI.RunWebJump

/-!
# Fuzz probe

A throwaway random-input harness over IDEiL's pure parsers; not product code.
`lake exe fuzz-probe [iterations] [seed]`; a Lean `get!`/`[i]!` out of range prints `PANIC` on
stderr (count them with `2>&1 | grep -c PANIC`), a property failure prints
`FAIL <module> <input>`, and every module prints its time.
-/

open Ideil

/-- xorshift64*: fast, reproducible. -/
structure Rng where
  s : UInt64

def Rng.next (r : Rng) : UInt64 × Rng :=
  let x := r.s
  let x := x ^^^ (x >>> 12)
  let x := x ^^^ (x <<< 25)
  let x := x ^^^ (x >>> 27)
  (x * 2685821657736338717, ⟨x⟩)

def Rng.below (r : Rng) (n : Nat) : Nat × Rng :=
  let (v, r) := r.next
  ((v >>> 11).toNat % (max n 1), r)

/-- A random string over `alpha` (chars) of length < `maxLen`. -/
def Rng.str (r : Rng) (alpha : Array Char) (maxLen : Nat) : String × Rng := Id.run do
  let (n, r) := r.below maxLen
  let mut r := r
  let mut s := ""
  for _ in [0:n] do
    let (i, r') := r.below alpha.size
    r := r'
    s := s.push alpha[i]!
  return (s, r)

def Rng.bytes (r : Rng) (alpha : Array UInt8) (maxLen : Nat) : ByteArray × Rng := Id.run do
  let (n, r) := r.below maxLen
  let mut r := r
  let mut b := ByteArray.empty
  for _ in [0:n] do
    let (i, r') := r.below alpha.size
    r := r'
    b := b.push alpha[i]!
  return (b, r)

def chars (s : String) : Array Char := s.toList.toArray

def esc (s : String) : String := s.quote

def timed (name : String) (act : IO Nat) : IO Unit := do
  let t0 ← IO.monoMsNow
  let fails ← act
  IO.println s!"{name}: {(← IO.monoMsNow) - t0} ms, {fails} property failures"
  (← IO.getStdout).flush

def main (args : List String) : IO Unit := do
  let n := (args.headD "2000").toNat!
  let seed := (args.getD 1 "88172645463325252").toNat!
  let mut r : Rng := ⟨seed.toUInt64⟩
  -- 1. VT emulator: random escape-heavy bytes; chunked feed vs whole feed (rendered rows).
  let vtAlpha : Array UInt8 := #[0x1b, 0x1b, 0x1b, 0x5b, 0x5b, 0x5d, 0x3b, 0x3b, 0x3f, 0x30, 0x31,
    0x32, 0x35, 0x39, 0x07, 0x5c, 0x0a, 0x0d, 0x08, 0x09, 0x41, 0x48, 0x4a, 0x4b, 0x6d, 0x68, 0x6c,
    0x72, 0x50, 0x40, 0x4c, 0x4d, 0x53, 0x54, 0x58, 0x63, 0x6e, 0x74, 0x61, 0xe2, 0x82, 0xac, 0xf0,
    0x9f, 0x98, 0x80, 0xc3, 0xff, 0x00, 0x20, 0x7e]
  let mut rv := r
  let t0 ← IO.monoMsNow
  let mut vtFails := 0
  for _ in [0:n] do
    let (b, r') := rv.bytes vtAlpha 400
    rv := r'
    let whole := (Term.Vt.VtScreen.new 20 6).feed b
    -- feed in chunks of 3
    let mut v := Term.Vt.VtScreen.new 20 6
    let mut i := 0
    while i < b.size do
      v := v.feed (b.extract i (i + 3))
      i := i + 3
    if whole.grid.map (·.map (·.ch)) != v.grid.map (·.map (·.ch)) then
      vtFails := vtFails + 1
      if vtFails ≤ 3 then IO.println s!"FAIL vt-chunk {b.toList}"
  IO.println s!"vt (feed whole vs 3-byte chunks): {(← IO.monoMsNow) - t0} ms, {vtFails} failures"
  r := rv
  -- 2. Terminal input decoder.
  timed "term-input" do
    let mut r := r
    let mut acc : Nat := 0
    for _ in [0:n] do
      let (s, r') := r.str (chars "\x1b[O;0123456789~ABCDHFPQRSu<Mm~\x7f\t\r abc") 40
      r := r'
      acc := acc + (Term.Input.decodeString s).size
    IO.println s!"  (keys decoded {acc})"
    return 0
  -- 3. Markdown block parser.
  timed "markdown" do
    let mut r := r
    let mut acc : Nat := 0
    for _ in [0:n] do
      let (s, r') := r.str (chars "#*_-+>`~[]()!|:\\<>&;x1. \n\n\t$") 300
      r := r'
      let bs := UI.Markdown.parse ((s.splitOn "\n").toArray)
      acc := acc + bs.size
    return 0
  -- 4. Regex: random patterns, random lines; spans inside the line.
  timed "regex" do
    let mut r := r
    let mut acc : Nat := 0
    let mut fails := 0
    for _ in [0:n] do
      let (p, r1) := r.str (chars "ab.()|*+?[]^$\\{}-,0123wsdbB") 24
      let (l, r2) := r1.str (chars "abab0123 -_\t") 60
      r := r2
      match Core.Regex.compile p true with
      | .error _ => pure ()
      | .ok re =>
        for m in Core.Regex.allMatches re l do
          if m.stop > l.length || m.stop < m.start then
            fails := fails + 1
            if fails ≤ 3 then IO.println s!"FAIL regex {esc p} {esc l}"
    return fails
  -- 5. Percent-decoding: decode ∘ encodeSegment = id.
  timed "url-roundtrip" do
    let mut r := r
    let mut acc : Nat := 0
    let mut fails := 0
    for _ in [0:n] do
      let (s, r') := r.str (chars "a/%. -~é€😀?#\x00\\") 20
      r := r'
      if Core.Url.percentDecode (Project.Serve.encodeSegment s) != some s then
        fails := fails + 1
        if fails ≤ 3 then IO.println s!"FAIL url {esc s}"
    return fails
  -- 6. Static server path resolution: no `..`, no `/`, no NUL, no empty segment survives.
  timed "serve-resolve" do
    let mut r := r
    let mut acc : Nat := 0
    let mut fails := 0
    for _ in [0:n * 5] do
      let (s, r') := r.str (chars "/./..%2e%2E%2f%2F%5c%00%25a?#\\") 30
      r := r'
      match Project.Serve.resolvePath s with
      | .file segs | .dir segs _ =>
        if segs.any (fun x => x == ".." || x == "." || x.isEmpty || x.contains '/' ||
            x.contains '\\' || x.contains '\x00') then
          fails := fails + 1
          if fails ≤ 3 then IO.println s!"FAIL serve {esc s}"
      | _ => pure ()
    return fails
  -- 7. Range header: the span is inside the file.
  timed "serve-range" do
    let mut r := r
    let mut acc : Nat := 0
    let mut fails := 0
    for _ in [0:n * 5] do
      let (s, r1) := r.str (chars "0123456789- ,") 12
      let (size, r2) := r1.below 50
      r := r2
      match Project.Serve.parseRange ("bytes=" ++ s) size with
      | some (some (a, b)) =>
        if !(a ≤ b && b < size) then
          fails := fails + 1
          if fails ≤ 3 then IO.println s!"FAIL range {esc s} size {size}"
      | _ => pure ()
    return fails
  -- 8. TeX approximation and math spans.
  timed "tex-unicode" do
    let mut r := r
    let mut acc : Nat := 0
    for _ in [0:n] do
      let (s, r') := r.str (chars "\\{}^_ab\\alpha\\frac\\mathbb{R}\\sqrt[]()") 80
      r := r'
      acc := acc + (Lang.TexUnicode.approx s).length
    IO.println s!"  (chars out {acc})"
    return 0
  timed "math-scan" do
    let mut r := r
    let mut acc : Nat := 0
    let mut fails := 0
    for _ in [0:n] do
      let (s, r') := r.str (chars "$\\()[]`-/!*\n a") 200
      r := r'
      let lines := (s.splitOn "\n").toArray
      for k in [Lang.MathScan.DocLang.lean, .markdown, .verso] do
        let sp := Lang.MathScan.scanLines k lines
        if sp.size != lines.size then fails := fails + 1
    return fails
  -- 9. Lexers: spans in bounds, ordered, non-overlapping.
  timed "lexers" do
    let mut r := r
    let mut acc : Nat := 0
    let mut fails := 0
    for _ in [0:n] do
      let (s, r') := r.str (chars "/-!-/\"'`#[]{}()$:=. a1\\\n\t«»") 200
      r := r'
      let lines := (s.splitOn "\n").toArray
      for lang in [Lang.Lang.lean, .markdown, .toml, .json, .yaml, .shell, .python] do
        let mut st : Lang.Scan.LineState := default
        for line in lines do
          let (spans, st') := Lang.Scan.scanLine lang st line
          st := st'
          let mut last := 0
          for sp in spans do
            if sp.start < last || sp.stop < sp.start || sp.stop > line.length then
              fails := fails + 1
              if fails ≤ 3 then
                IO.println s!"FAIL lex {repr lang} {esc line} {sp.start}-{sp.stop}"
            last := sp.stop
    return fails
  -- 10. git output parsers, config / session / theme files, image sniffing, web jumps.
  timed "git-parsers" do
    let mut r := r
    let mut acc : Nat := 0
    for _ in [0:n] do
      let (s, r') :=
        r.str (chars "## main...origin/main [ahead 1]\x00 M ?? R  a -> b\n@@ -1,2 +3,4 @@+-") 200
      r := r'
      acc := acc + (UI.Git.parseStatus s).2.size + (UI.Git.parseHunks s).size
    IO.println s!"  (entries {acc})"
    return 0
  timed "config-session-theme" do
    let mut r := r
    let mut acc : Nat := 0
    for _ in [0:n] do
      let (s, r') := r.str (chars "= \n#tabwindowactive0123456789xa.:;,/#ff00ffbold") 200
      r := r'
      acc := acc + (repr (UI.UIConfig.ofText s)).pretty.length +
        (if (UI.Session.ofText s).isSome then 1 else 0) +
        (repr (UI.ThemeSpec.ofText s)).pretty.length % 7
    IO.println s!"  (checksum {acc})"
    return 0
  timed "image-probe" do
    let mut r := r
    let mut acc : Nat := 0
    for _ in [0:n] do
      let (b, r') := r.bytes #[0x89, 0x50, 0x4e, 0x47, 0xff, 0xd8, 0xc0, 0xc2, 0x00, 0x01, 0x47,
        0x49, 0x46, 0x42, 0x4d, 0x0d, 0x0a, 0x1a] 64
      r := r'
      acc := acc + (if (UI.Image.probe? b).isSome then 1 else 0)
    IO.println s!"  (images recognised {acc})"
    return 0
  timed "web-jump" do
    let mut r := r
    let mut acc : Nat := 0
    for _ in [0:n] do
      let (s, r') := r.str (chars "lean:source/decl/ideil:%2e%2f../a.lean:12:3-4") 50
      r := r'
      acc := acc + (if (UI.RunWebJump.parse? s).isSome then 1 else 0)
    IO.println s!"  (jumps parsed {acc})"
    return 0
  -- 11. Pathological cases, timed one by one.
  for k in [6, 8, 10, 11, 12, 13] do
    let t0 ← IO.monoMsNow
    let pat := (String.join (List.replicate k "*a")) ++ "*b"
    let s := String.ofList (List.replicate (2 * k) 'a')
    let res := Project.Ignore.globName pat.toList s.toList
    IO.println s!"ignore-glob {k} stars vs {2 * k} chars: {res}, {(← IO.monoMsNow) - t0} ms"
    (← IO.getStdout).flush
  for d in [1000, 10000, 100000] do
    let t0 ← IO.monoMsNow
    let pat := String.ofList (List.replicate d '(') ++ "a" ++ String.ofList (List.replicate d ')')
    match Core.Regex.compile pat true with
    | .ok _ => IO.println s!"regex nesting {d}: compiled, {(← IO.monoMsNow) - t0} ms"
    | .error e => IO.println s!"regex nesting {d}: error {e}, {(← IO.monoMsNow) - t0} ms"
  let t0 ← IO.monoMsNow
  let re := Core.Regex.compile "(a*)*b" true
  match re with
  | .ok re =>
    let line := String.ofList (List.replicate 5000 'a')
    let ms := Core.Regex.allMatches re line
    IO.println s!"regex (a*)*b on 5000 a: {ms.size} matches, {(← IO.monoMsNow) - t0} ms"
  | .error e => IO.println s!"regex (a*)*b: {e}"
