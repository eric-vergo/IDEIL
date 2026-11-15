/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support

/-!
# Smart case and the capitals outside ASCII

Run from `LeanTests/Gui.lean`'s `main`. Smart case (a capital in the query makes the search
case-sensitive) and the case-insensitive matcher must agree on what a capital is, or a query
whose only capitals are Greek, Cyrillic or Latin-1 is searched folded and Replace in Files
rewrites the lowercase letters too. The rule is `Ideil.Core.isCapital`: a character that the
matcher's folding (`Ideil.Core.foldCase`, Unicode simple case folding) changes.

1. The rule over every character: each one `foldCase` changes makes a one-character query
   case-sensitive, literal and as a pattern; its folded form and every character `foldCase` leaves
   alone (`𝔸`, `ℝ`, `İ`, `ı`, `ß`) do not; the count is the generated table's and above 1000; a
   capital inside an escape (`Γ`) does not count.
2. Characters without case here are matched exactly: `ℝ`, `𝔸`; Cyrillic `Д` is exact and `д`
   finds both.
3. The find bar (`Find.searchCut`, with and without `.*`) and the project search
   (`Search.inLines`): `Γ` in `-- Γ and γ` is one hit, `γ` two.
4. A property: for random queries and lines over ASCII, Latin-1 and Greek letters, a query that
   holds a capital by the rule finds only text equal to it, literal and as a pattern; a query
   without one finds text equal to it up to folding. The alphabet holds Latin-1, Greek, Cyrillic,
   Armenian, Georgian and fullwidth letters.
5. Find in Files and Replace in Files through the shared loop (`App.applyEvents` and its jobs) on
   a fixture with Greek, Latin-1 and Cyrillic pairs: the counts are the case-sensitive ones and the
   replaced files have only the capitals changed; a lowercase query replaces both cases.
6. Per script (`fold:` checks): Greek, Cyrillic, Armenian, Georgian, fullwidth, Turkish, sharp s,
   Kelvin sign and final sigma, a character class `[а-я]`, and the pickers' fuzzy scorer.
-/

namespace LeanTests.SmartCase

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check keys typed withRtTempDir)

/-- Smart case for a one-character query, literal and as a pattern. -/
def caseOf (c : Char) : Bool × Bool :=
  (({ text := c.toString } : SearchQuery).caseOn,
   ({ text := c.toString, regex := true } : SearchQuery).caseOn)

/-- 1. The rule over every character. -/
def ruleChecks (check : Check) : IO Unit := do
  let mut capitals := 0
  let mut bad : Array Nat := #[]
  for v in [0:0x110000] do
    if v ≥ 0xD800 && v ≤ 0xDFFF then continue
    let c := Char.ofNat v
    let cap := foldCase c != c
    if cap then
      capitals := capitals + 1
      -- the capital makes it case-sensitive; its folded form does not, and is no capital
      let low := foldCase c
      if caseOf c != (true, true) || caseOf low != (false, false) || isCapital low ||
          foldCase low != low then bad := bad.push v
    else if caseOf c != (false, false) then bad := bad.push v
  check "smart case: every character the folding changes is a capital, and only those"
    (bad.isEmpty && capitals == CaseFold.mappingCount && capitals > 1000)
    s!"{capitals} capitals (table {CaseFold.mappingCount}); wrong: {bad.toList.take 20}"
  check "smart case: Ω, É, Γ (pattern) are capitals; ω, é are not"
    (caseOf 'Ω' == (true, true) && caseOf 'É' == (true, true) && caseOf 'ω' == (false, false) &&
      caseOf 'é' == (false, false)) ""
  check "smart case: 𝔸, ℝ, İ, ı, ß have no case; Д is a capital and д is not"
    (caseOf '𝔸' == (false, false) && caseOf 'ℝ' == (false, false) &&
      caseOf 'İ' == (false, false) && caseOf 'ı' == (false, false) &&
      caseOf 'ß' == (false, false) && caseOf 'Д' == (true, true) && caseOf 'д' == (false, false))
    ""
  check "smart case: a capital inside an escape does not count (\\u0393, \\x41)"
    (!({ text := "\\u0393x", regex := true } : SearchQuery).caseOn &&
      !({ text := "\\x41", regex := true } : SearchQuery).caseOn &&
      ({ text := "\\u0393Γ", regex := true } : SearchQuery).caseOn) ""

/-- The matched texts of `q` in `lines`. -/
def found (lines : Array String) (q : SearchQuery) : Array String :=
  (Find.searchCut lines q 1000).hits.map fun (a, b) =>
    String.ofList ((lines[a.line]!.toList.drop a.col).take (b.col - a.col))

/-- 2. and 3. Exact matches without case; the find bar and the project search. -/
def matchChecks (check : Check) : IO Unit := do
  let ls := #["ℝ r R ℝ 𝔸 𝕒 Д д"]
  check "smart case: ℝ and 𝔸 are matched exactly; Д exactly, д with its capital"
    (found ls "ℝ" == #["ℝ", "ℝ"] && found ls "𝔸" == #["𝔸"] && found ls "Д" == #["Д"] &&
      found ls "д" == #["Д", "д"]) s!"{found ls "ℝ"} {found ls "Д"} {found ls "д"}"
  let g := #["-- Γ and γ"]
  for rx in [false, true] do
    let tag := if rx then "pattern" else "literal"
    check s!"smart case ({tag}): Γ finds Γ only, γ finds both"
      (found g { text := "Γ", regex := rx } == #["Γ"] &&
        found g { text := "γ", regex := rx } == #["Γ", "γ"])
      s!"{found g { text := "Γ", regex := rx }}"
    let (hs, _) := Search.inLines "/w/a.lean" g { text := "Γ", regex := rx }
    check s!"smart case ({tag}): the project search finds Γ once in `-- Γ and γ`" (hs.size == 1)
      s!"{hs.size}"
  -- the find bar, from the keys
  let s : State := { docs := #[{ buf := Buffer.ofString "-- Γ and γ\n-- É é Ω ω",
                                 doc := { path := "/w/f.lean" } }], cols := 100, rows := 24 }
  let hits (s : State) : Nat := (s.find?.map (·.hits.size)).getD 0
  let f := typed (keys s [.ctrl 'f']).1 "Γ"
  check "smart case: the find bar counts Γ once" (hits f == 1) s!"{hits f}"
  let (fr, _) := LeanTests.Support.cmd f .findToggleRegex
  check "smart case: the find bar with .* on counts Γ once" (hits fr == 1) s!"{hits fr}"
  let fe := typed (keys s [.ctrl 'f']).1 "É"
  check "smart case: the find bar counts É once" (hits fe == 1) s!"{hits fe}"

/-- A small generator (a linear congruential one; the test is repeatable). -/
def nextRand (x : Nat) : Nat := (x * 1103515245 + 12345) % 2147483648

/-- 4. The property over random queries and lines. -/
def propertyChecks (check : Check) : IO Unit := do
  let pool := ("aAbBéÉøØγΓδΔωΩσΣςµßÿдДжЖԱաႠⴀＡａİı".toList ++ ['\u212A']).toArray
  let mut seed := 7
  let mut bad : Array String := #[]
  let mut withCap := 0
  for _ in [0:600] do
    let mut line := ""
    for _ in [0:24] do
      seed := nextRand seed
      line := line.push pool[(seed / 65536) % pool.size]!
    seed := nextRand seed
    let qlen := 1 + (seed / 65536) % 3
    let mut q := ""
    for _ in [0:qlen] do
      seed := nextRand seed
      q := q.push pool[(seed / 65536) % pool.size]!
    let cap := q.any isCapital
    if cap then withCap := withCap + 1
    for rx in [false, true] do
      for t in found #[line] { text := q, regex := rx } do
        let ok := if cap then t == q else t.map foldCase == q.map foldCase
        if !ok then bad := bad.push s!"{q} in {line}: {t}"
  check "smart case: with a capital no hit differs from the query in case (600 random queries)"
    (bad.isEmpty && withCap > 100) s!"{withCap} with a capital; {bad.toList.take 5}"

/-- Apply events through the shared loop, then its jobs' answers until none is left (10 s). -/
def drive (sh : Shell) (evs : Array Event) : IO Shell := do
  let mut sh ← applyEvents {} {} sh evs
  let t0 ← IO.monoMsNow
  repeat
    let (sh', es) ← drainJobs sh
    sh ← applyEvents {} {} sh' es
    if (sh.jobs.isEmpty && es.isEmpty) || (← IO.monoMsNow) > t0 + 10000 then break
    IO.sleep 5
  return sh

/-- Key events for typing `t`. -/
def typing (t : String) : Array Event := t.toList.toArray.map fun c => .key (.char c) {}

/-- 5. Find in Files and Replace in Files through the shared loop. -/
def flowChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let a := root / "a.lean"
  let b := root / "b.txt"
  IO.FS.writeFile a "-- Γ and γ\n-- Ω ω Δ δ\n"
  IO.FS.writeFile b "É é Γγ ΓΓ\n"
  let o := root / "open.lean"
  IO.FS.writeFile o "-- γ only\n"
  let s : State := { docs := #[{ buf := Buffer.ofString "-- γ only", doc := { path := o } }],
                     cols := 120, rows := 30, tree := FileTree.ofRoot root.toString "/" }
  let sh ← drive { st := s } #[.app (.command .findInFiles)]
  let sh ← drive sh (typing "Γ" ++ #[.key .enter {}])
  let n := sh.st.panel.search.hits.size
  check "smart case: Find in Files for Γ counts the capitals only (4)" (n == 4)
    s!"{n} {sh.st.panel.search.hits.map (·.text)}"
  let sh ← drive { st := s } #[.app (.command .findInFiles)]
  let sh ← drive sh (typing "γ" ++ #[.key .enter {}])
  let n := sh.st.panel.search.hits.size
  check "smart case: Find in Files for γ (no capital) counts both cases (7)" (n == 7) s!"{n}"
  -- Replace in Files Γ → G, then É → E: the lowercase letters stay
  for (q, r) in [("Γ", "G"), ("É", "E")] do
    let sh ← drive { st := s } #[.app (.command .replaceInFiles)]
    let sh ← drive sh (typing q ++ #[.key .enter {}])
    let sh ← drive sh (typing r ++ #[.key .enter {}])
    let _ ← drive sh #[.key .enter {}]
    pure ()
  let ta ← IO.FS.readFile a
  let tb ← IO.FS.readFile b
  let to ← IO.FS.readFile o
  check "smart case: Replace in Files changed only the capitals"
    (ta == "-- G and γ\n-- Ω ω Δ δ\n" && tb == "E é Gγ GG\n" && to == "-- γ only\n")
    s!"{ta.quote} {tb.quote} {to.quote}"

/-- Hits of `q` in the one line `l`, as texts. -/
def foundIn (l : String) (q : SearchQuery) : Array String := found #[l] q

/-- One script's pair: a capital finds only itself, its lowercase finds both, in the find bar
literally and as a pattern and in the project search. -/
def pairCheck (check : Check) (name : String) (cap low : Char) : IO Unit := do
  let line := s!"-- {cap} and {low}"
  for rx in [false, true] do
    let tag := if rx then "pattern" else "literal"
    let a := foundIn line { text := cap.toString, regex := rx }
    let b := foundIn line { text := low.toString, regex := rx }
    check s!"smart case: fold: {name} ({tag}): {cap} finds {cap} only, {low} finds both"
      (a == #[cap.toString] && b == #[cap.toString, low.toString]) s!"{a} {b}"
    let (hs, _) := Search.inLines "/w/a.lean" #[line] { text := cap.toString, regex := rx }
    check s!"smart case: fold: {name} ({tag}): the project search finds {cap} once"
      (hs.size == 1) s!"{hs.size}"

/-- 6. The scripts, the special cases of simple folding, a class and the fuzzy scorer. -/
def foldChecks (check : Check) : IO Unit := do
  pairCheck check "Cyrillic" 'Д' 'д'
  pairCheck check "Armenian" 'Ա' 'ա'
  pairCheck check "Georgian" 'Ⴀ' 'ⴀ'
  pairCheck check "Georgian Mtavruli" '\u1C90' 'ა'
  pairCheck check "fullwidth" 'Ａ' 'ａ'
  pairCheck check "Greek" 'Γ' 'γ'
  let tr := "I i İ ı"
  let tq := fun (t : String) => foundIn tr { text := t }
  check "smart case: fold: Turkish: i finds I and i only, not İ or ı"
    (tq "i" == #["I", "i"] && tq "I" == #["I"] && tq "İ" == #["İ"] && tq "ı" == #["ı"])
    s!"{tq "i"} {tq "I"} {tq "İ"} {tq "ı"}"
  let ss := "ẞ ß ss SS"
  let sa := fun (t : String) => foundIn ss { text := t }
  check "smart case: fold: sharp s: ß and ẞ match each other, ss matches neither"
    (sa "ß" == #["ẞ", "ß"] && sa "ẞ" == #["ẞ"] && sa "ss" == #["ss", "SS"] &&
      foundIn "ß" { text := "ss" } == #[] && foundIn "ẞ" { text := "ss" } == #[])
    s!"{sa "ß"} {sa "ẞ"} {sa "ss"}"
  let kk := "K k \u212A"
  let ka := fun (t : String) => foundIn kk { text := t }
  check "smart case: fold: Kelvin sign: k finds K, k and the Kelvin sign, which finds itself only"
    (ka "k" == #["K", "k", "\u212A"] && ka "\u212A" == #["\u212A"] && ka "K" == #["K"]) s!"{ka "k"}"
  let sg := "Σ σ ς"
  let sga := fun (t : String) => foundIn sg { text := t }
  check "smart case: fold: final sigma: σ finds all three, ς and Σ only themselves"
    (sga "σ" == #["Σ", "σ", "ς"] && sga "ς" == #["ς"] && sga "Σ" == #["Σ"]) s!"{sga "σ"}"
  let cls := foundIn "Д д x ж Ж" { text := "[а-я]", regex := true }
  check "smart case: fold: the class [а-я] matches Д case-insensitively"
    (cls == #["Д", "д", "ж", "Ж"]) s!"{cls}"
  check "smart case: fold: a negated class [^а-я] skips both cases"
    (foundIn "Д д x" { text := "[^а-я ]", regex := true } == #["x"]) ""
  check "smart case: fold: the fuzzy scorer matches д against Д"
    ((FuzzyScore.score? "д" "Д").isSome && (FuzzyScore.score? "Д" "д").isSome) ""

/-- Find in Files and Replace in Files of Cyrillic text (7): a capital query replaces only that
capital, a lowercase query both cases. -/
def cyrillicFlowChecks (check : Check) : IO Unit := do
  for (q, r, want) in [("Д", "D", "D д Dд\n"), ("д", "x", "x x xx\n")] do
    withRtTempDir fun root => do
      let a := root / "c.txt"
      IO.FS.writeFile a "Д д Дд\n"
      let d : Document := { path := root / "o.lean" }
      let s : State := { docs := #[{ buf := Buffer.ofString "", doc := d }], cols := 120,
                         rows := 30, tree := FileTree.ofRoot root.toString "/" }
      let sh ← drive { st := s } #[.app (.command .findInFiles)]
      let sh ← drive sh (typing q ++ #[.key .enter {}])
      let n := sh.st.panel.search.hits.size
      let cnt := if q == "Д" then 2 else 4
      check s!"smart case: fold: Find in Files for {q} in `Д д Дд` counts {cnt}" (n == cnt)
        s!"{n}"
      let sh ← drive { st := s } #[.app (.command .replaceInFiles)]
      let sh ← drive sh (typing q ++ #[.key .enter {}])
      let sh ← drive sh (typing r ++ #[.key .enter {}])
      let _ ← drive sh #[.key .enter {}]
      let t ← IO.FS.readFile a
      check s!"smart case: fold: Replace in Files {q} → {r} rewrites only what the case matched"
        (t == want) s!"{t.quote}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  ruleChecks check
  matchChecks check
  propertyChecks check
  flowChecks check
  foldChecks check
  cyrillicFlowChecks check

end LeanTests.SmartCase
