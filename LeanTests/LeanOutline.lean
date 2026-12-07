/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import Ideil.UI.EngineBridge
import Ideil.Engine.External
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Timing

/-!
# Lean outline

The Lean outline everywhere, run from `LeanTests/Gui.lean`'s `main`:

* the syntactic Lean scanner (`Outline.symbols .lean`): the engine's answer for
  `tests/engine/fixtures/features.lean` reproduced, nesting and `end` matching, modifiers and
  attributes, keywords inside comments / strings / doc comments, `mutual`, ranges and columns,
  and a 50k-line timing check;
* the external engine's `textDocument/documentSymbol` decoding (`External.symbolsOfJson`,
  hierarchical and flat);
* the state: the syntactic outline at once (also read-only and under the external engine), the
  engine request still made, replaced by a non-empty engine answer, kept on an empty one, no
  change on an equivalent one, Ctrl-T listing it before the answer, the OUTLINE texts;
* the merge (`Outline.mergeLean`): declarations only the scanner finds (inside
  `mutual`, Mathlib's `lemma`) stay when the engine's answer arrives, in source order, at the
  depth of the enclosing engine namespace / section, without duplicates; in the state and Ctrl-T.

See `docs/design/search-and-symbols.md`.
-/

namespace LeanOutline

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def linesOf (txt : String) : Array String :=
  let ls := (txt.splitOn "\n").toArray
  if ls.back? == some "" then ls.pop else ls

private def syms (txt : String) : Array UISymbol := Outline.symbols .lean (linesOf txt)

/-- `name kind depth` per symbol. -/
def shape (ss : Array UISymbol) : List (String × String × Nat) :=
  ss.toList.map fun x => (x.name, x.kind, x.depth)

/-- The symbol `k` lines further down (an engine answer for an older text). -/
def shiftLines (k : Nat) (x : UISymbol) : UISymbol :=
  let mv (p : Pos) : Pos := ⟨p.line + k, p.col⟩
  { x with selection := (mv x.selection.1, mv x.selection.2), range :=
             (mv x.range.1, mv x.range.2) }

/-- 1-based `L:C-L:C`, as `ideil-engine --symbols` prints ranges. -/
def fmtRange (r : Pos × Pos) : String :=
  s!"{r.1.line + 1}:{r.1.col + 1}-{r.2.line + 1}:{r.2.col + 1}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. the engine's answer for the engine fixture (tests/engine/fixtures/features.symbols.expected:
  -- `  name kind L:C-L:C`; names compared without the trailing blank of an instance signature)
  let feat ← IO.FS.readFile "tests/engine/fixtures/features.lean"
  let exp ← IO.FS.readFile "tests/engine/fixtures/features.symbols.expected"
  let mine := (Outline.symbols .lean (linesOf feat)).toList.map fun x =>
    s!"{"".pushn ' ' (2 * x.depth)}{x.name.trimAsciiEnd} {x.kind} {fmtRange x.range}"
  let theirs := (linesOf exp).toList.map fun l =>
    let ws := (l.splitOn " ").filter (· != "")
    let ind := (l.toList.takeWhile (· == ' ')).length
    s!"{"".pushn ' ' ind}{" ".intercalate (ws.take (ws.length - 2))} {ws.getD (ws.length - 2) ""} \
          {ws.getD (ws.length - 1) ""}"
  check "scanner: features.lean gives the engine's outline (names, kinds, depths, ranges)"
    (mine == theirs) s!"{mine}\nvs\n{theirs}"
  -- 2. nesting, named / anonymous sections, `end` matching
  let nest := syms
      "namespace A.B\ndef x := 1\nend A.B\nnamespace C\nsection\ntheorem t : True := \
            trivial\nend\nsection S\nnamespace D\ndef y := 2\nend D\nend S\nend C\ndef z := 3\n"
  check "scanner: namespace / section nesting and end matching"
    (shape nest == [("A.B", "namespace", 0), ("x", "declaration", 1), ("C", "namespace", 0),
      ("<section>", "section", 1), ("t", "declaration", 2), ("S", "namespace", 1),
      ("D", "namespace", 2),
      ("y", "declaration", 3), ("z", "declaration", 0)] &&
     (nest[0]!).range.2 == ⟨2, 7⟩ && (nest[2]!).range.2 == ⟨12, 5⟩ && (nest[3]!).range ==
     (⟨4, 0⟩, ⟨6, 3⟩))
    s!"{shape nest} {nest.map (fmtRange ·.range)}"
  let multi := syms "namespace A\nnamespace B\ndef x := 1\nend A.B\ndef y := 2\n"
  check "scanner: `end A.B` closes two namespaces"
    (shape multi ==
        [("A", "namespace", 0), ("B", "namespace", 1), ("x", "declaration", 2),
          ("y", "declaration", 0)] &&
     (multi[0]!).range.2 == ⟨3, 7⟩) s!"{shape multi}"
  let unclosed := syms "namespace Open\ndef a := 1\n\n-- trailing comment\n"
  check
      "scanner: an unclosed namespace runs to the end of the file, a declaration to its last \
            token"
    ((unclosed[0]!).range.2 == ⟨3, 19⟩ && (unclosed[1]!).range.2 == ⟨1, 10⟩)
        s!"{unclosed.map (fmtRange ·.range)}"
  -- 3. modifiers and attributes
  let mods := syms
      "private noncomputable def a := 1\n@[simp, reducible] protected abbrev b := 2\npartial def c \
            : Nat → Nat := c\nunsafe def d := 3\nscoped instance instE : Inhabited Nat := \
            ⟨0⟩\nclass inductive F | mk\ninstance (priority := low) instG : Inhabited Nat := \
            ⟨1⟩\nnonrec theorem h : True := trivial\nopaque o : Nat\naxiom ax : \
            False\nstructure St where\n  x : Nat\nclass Cl (α : Type) where\n  \
            op : α\ninductive Ind\n  | a | b\nlemma l : True := \
            trivial\nexample : True := trivial\ninstance : Inhabited \
            Bool where\n  default := true\ncoinductive Co : \
            Prop\n"
  check "scanner: declarations with modifiers / attributes, all keywords"
    (mods.map (·.name) ==
        #["a", "b", "c", "d", "instE", "F", "instG", "h", "o", "ax", "St", "Cl", "Ind", "l",
      "example", "instance : Inhabited \
            Bool ", "Co"] && mods.all (·.kind == "declaration") && mods.all (·.depth == 0))
    s!"{mods.map (·.name)}"
  check "scanner: the range starts at the first modifier / attribute, the selection is the name"
    ((mods[1]!).range.1 == ⟨1, 0⟩ && (mods[1]!).selection == (⟨1, 36⟩, ⟨1, 37⟩) &&
     (mods[14]!).selection == (⟨17, 0⟩, ⟨17, 7⟩)) s!"{repr (mods[1]!)}"
  let ns := syms "noncomputable section\ndef a := 1\nend\n@[expose] public section Pub\nend Pub\n"
  check "scanner: `noncomputable section`, `public section Name`"
    (shape ns == [("<section>", "section", 0), ("a", "declaration", 1), ("Pub", "namespace", 0)] &&
     (ns[0]!).range.1 == ⟨0, 0⟩ && (ns[2]!).range.1 == ⟨3, 0⟩) s!"{shape ns}"
  -- 4. comments, strings, doc comments
  let cs := syms
      ("-- def fake1 := 0\n/- def fake2 := 0 -/\n/- outer /- nested -/\ntheorem fake3 : True := \
            trivial\n-/\n" ++
    "/-- doc mentioning\ntheorem fake4 : True := trivial\n-/\ndef real1 : String :=\n  \"line \
          one\ndef fake5 := 0\"\n" ++
    "def real2 : Char := '\"'\ndef real3 := r#\"raw \"\ndef fake6\"#\ndef real4 := s!\"a{1}b\" -- \
          def fake7\n" ++
    "/-! module doc\ndef fake8 := 0 -/\ndef real5 := 1 /- def fake9 -/\n  def' := 2\n")
  check "scanner: keywords inside comments, strings, raw strings and doc comments are skipped"
    (cs.map (·.name) == #["real1", "real2", "real3", "real4", "real5"]) s!"{cs.map (·.name)}"
  check "scanner: a doc comment starts the range (multi-line)"
    ((cs[0]!).range.1 == ⟨5, 0⟩ && (cs[0]!).selection.1 == ⟨8, 4⟩ && (cs[0]!).range.2 == ⟨10, 15⟩)
    s!"{fmtRange (cs[0]!).range}"
  -- 5. mutual
  let mu := syms
      "namespace M\nmutual\n  def even : Nat → Bool\n    | 0 => true\n    | n+1 => odd n\n  def \
            odd : Nat → Bool\n    | 0 => false\n    | n+1 => even n\nend\ndef after := 1\nend M\n"
  check
      "scanner: mutual blocks list their declarations; their `end` does not close the namespace"
    (shape mu == [("M", "namespace", 0), ("even", "declaration", 1), ("odd", "declaration", 1),
          ("after", "declaration", 1)] &&
     (mu[0]!).range.2 == ⟨10, 5⟩ && (mu[1]!).range.2 == ⟨4, 18⟩)
     s!"{shape mu} {mu.map (fmtRange ·.range)}"
  -- 5b. merging the scanner's declarations into the engine's answer
  -- (the server lists nothing inside `mutual` and not Mathlib's `lemma`; the engine rows below
  -- are what Lean 4.36's server answers for these texts)
  let muEng := mu.filter fun x => x.name != "even" && x.name != "odd"
  let muM := Outline.mergeLean muEng mu
  check "merge: `mutual` declarations kept, in source order, depth from the enclosing namespace"
    (shape muM == shape mu && muM[1]! == mu[1]! && muM[2]! == mu[2]!) s!"{shape muM}"
  let lt := syms
      "namespace N\nlemma l1 : True := trivial\ntheorem t : True := trivial\nsection\n@[simp] \
            lemma l2 : 1 = 1 := rfl\nend\nend N\nlemma top : True := trivial\n"
  let ltEng := lt.filter (·.name != "l1") |>.filter (·.name != "l2") |>.filter (·.name != "top")
  let ltM := Outline.mergeLean ltEng lt
  check "merge: `lemma`s kept (inside a namespace, an anonymous section, and at the top level)"
    (shape ltEng == [("N", "namespace", 0), ("t", "declaration", 1), ("<section>", "section", 1)] &&
     shape ltM == [("N", "namespace", 0), ("l1", "declaration", 1), ("t", "declaration", 1),
       ("<section>", "section", 1),
      ("l2", "declaration", 2), ("top", "declaration", 0)]) s!"{shape ltM}"
  -- depth comes from the engine rows, not the scanner's: an engine namespace one level deeper
  let deeper := ltEng.map fun x => if x.name == "N" then x else { x with depth := x.depth + 1 }
  let deeper := #[{ (ltEng[0]!) with name := "Outer", range := (⟨0, 0⟩, ⟨8, 0⟩) }] ++
      deeper.map fun x => if x.name == "N" then { x with depth := 1 } else x
  check "merge: an added row's depth is one more than the innermost engine namespace / section"
    ((Outline.mergeLean deeper lt).toList.map (fun x => (x.name, x.depth)) ==
      [("Outer", 0), ("N", 1), ("l1", 2), ("t", 2), ("<section>", 2), ("l2", 3), ("top", 1)])
    s!"{(Outline.mergeLean deeper lt).toList.map (fun x => (x.name, x.depth))}"
  -- no duplicates: the same outline, an engine name printed differently on the same line, and a
  -- range that starts earlier (`open … in`, doc comments) all count as listed
  check "merge: an engine answer listing everything is kept as is"
      (Outline.mergeLean lt lt == lt) ""
  let renamed := mods.map fun x =>
      if x.name.startsWith "instance" then { x with name := "instance : Inhabited Bool" } else x
  check "merge: a declaration on the same name line is not added twice (instance names)"
    (Outline.mergeLean renamed mods == renamed) ""
  -- an answer for an older text: lines moved by one, matched by name only
  let shifted := lt.map (shiftLines 1)
  check "merge: an answer for an older text is matched by name (no duplicates when lines moved)"
    (Outline.mergeLean shifted lt (byLine := false) == shifted &&
     (Outline.mergeLean (shifted.filter (·.name != "l1")) lt (byLine := false)).size == lt.size) ""
  check "merge: an empty scanner outline or no extra rows leave the engine's rows unchanged"
    (Outline.mergeLean ltEng #[] == ltEng &&
     shape (Outline.mergeLean #[] lt) ==
     [("l1", "declaration", 0), ("t", "declaration", 0), ("l2", "declaration", 0),
       ("top", "declaration", 0)])
    s!"{shape (Outline.mergeLean #[] lt)}"
  -- 6. columns are codepoints; `open … in`, `#check` end a declaration; a tactic `open` does not
  let uc := syms
      "/-- α β γ -/ theorem t₁.α' : (0 : Nat) = 0 := rfl\nopen Nat in\ntheorem u : True := by\n  \
            open Nat in trivial\n#check u\n"
  check "scanner: codepoint columns, dotted unicode names, other commands end a declaration"
    (uc.map (·.name) == #["t₁.α'", "u"] && (uc[0]!).selection == (⟨0, 21⟩, ⟨0, 26⟩) &&
     (uc[0]!).range.2 == ⟨0, 49⟩ && (uc[1]!).range.2 == ⟨3, 21⟩) s!"{repr uc}"
  check "scanner: empty input, no commands"
      ((syms "").isEmpty && (syms "-- only a comment\n  x + y\n").isEmpty) ""
  -- The server's range of `u` starts at `open Nat in`
  let earlier := uc.map fun x =>
      if x.name == "u" then { x with range := (⟨1, 0⟩, x.range.2) } else x
  check "merge: an engine range starting at `open … in` still matches"
      (Outline.mergeLean earlier uc == earlier) ""
  -- 8. the external engine's answer decoding
  let fm := Lean.FileMap.ofString "namespace A\ndef x := 1\nend A\n"
  let hier := Lean.Json.parse
      "[{\"name\":\"A\",\"kind\":3,\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"li\
            ne\":2,\"character\":5}},\"selectionRange\":{\"start\":{\"line\":0,\"character\":10},\
                  \"end\":{\"line\":0,\"character\":11}},\"children\":[{\"name\":\"x\",\"kind\":6,\
                        \"range\":{\"start\":{\"line\":1,\"character\":0},\"end\":{\"line\":1,\"ch\
                              aracter\":10}},\"selectionRange\":{\"start\":{\"line\":1,\"character\
                                    \":4},\"end\":{\"line\":1,\"character\":5}}}]},{\"name\":\"<se\
                                          ction>\",\"kind\":3,\"range\":{\"start\":{\"line\":2,\"c\
                                                haracter\":0},\"end\":{\"line\":2,\"character\":5}\
                                                      },\"selectionRange\":{\"start\":{\"line\":2,\
                                                            \"character\":0},\"end\":{\"line\":2,\
                                                                  \"character\":5}}}]"
  let flat := Lean.Json.parse
      "[{\"name\":\"x\",\"kind\":12,\"location\":{\"uri\":\"file:///a.lean\",\"range\":{\"start\":\
            {\"line\":1,\"character\":0},\"end\":{\"line\":1,\"character\":10}}}},{\"name\":\"A\",\
                  \"kind\":3,\"location\":{\"uri\":\"file:///a.lean\",\"range\":{\"start\":{\"line\
                        \":0,\"character\":0},\"end\":{\"line\":2,\"character\":5}}}}]"
  let dec (j : Except String Lean.Json) := match j with
    | .ok j => (Ideil.Engine.External.symbolsOfJson fm j).toList.map fun x =>
      (x.name, EngineBridge.symbolKindName x.kind, x.depth, x.selection.start.col)
    | .error _ => []
  check "external: hierarchical DocumentSymbol[] (kinds and depths as the embedded engine)"
    (dec hier == [("A", "namespace", 0, 10), ("x", "declaration", 1, 4),
          ("<section>", "section", 0, 0)]) s!"{dec hier}"
  check "external: flat SymbolInformation[] (depth from range containment)"
    (dec flat == [("A", "namespace", 0, 0), ("x", "declaration", 1, 0)]) s!"{dec flat}"
  check "external: anything else is no outline"
    ((Ideil.Engine.External.symbolsOfJson fm Lean.Json.null).isEmpty) ""
  -- 9. the state
  let txt := "namespace Demo\n\ndef one : Nat := 1\n\ntheorem one_eq : one = 1 := rfl\n\nend Demo\n"
  let base : State :=
      { State.ofDoc { doc := { path := "/w/Demo.lean" }, buf :=
                        Buffer.ofString txt } 140 40 with isGui := true }
  let base := (base.withBar none).withChrome none
  let base := { base with prefs := { base.prefs with sidebar := true }, engineLabel :=
                            "external idle" }
  let scrText (s : State) : String :=
      "\n".intercalate ((List.range 40).map (render s 140 40).rowText)
  let has (s : State) (t : String) : Bool := ((scrText s).splitOn t).length > 1
  let (s1, _) := update base (.tick 1)
  check "state: the syntactic outline at once under the external engine, the request still made"
    (shape s1.cur.symbols ==
        [("Demo", "namespace", 0), ("one", "declaration", 1), ("one_eq", "declaration", 1)] &&
     s1.cur.symbolsSyn && s1.cur.symbolsGot.isNone && (s1.navReq?.map (·.kind)) == some .symbols &&
     has s1 "{} Demo" && has s1 "ƒ one_eq" && !has s1 "(symbols unavailable)")
    s!"{shape s1.cur.symbols} {s1.cur.symbolsGot} {repr (s1.navReq?.map (·.kind))}"
  let id := (s1.navReq?.map (·.id)).getD 0
  let (s2, _) := update (s1.applyEngineUpdate { symbols := some (id, #[]) }) (.tick 2)
  check "state: an empty engine answer (still elaborating) keeps the syntactic outline"
    (s2.cur.symbols == s1.cur.symbols && s2.cur.symbolsSyn && s2.cur.symbolsGot.isNone) ""
  let eng : Array UISymbol := s1.cur.symbols.map fun x =>
      { x with range := (x.range.1, ⟨x.range.2.line, x.range.2.col + 1⟩) }
  let (s3, _) := update (s2.applyEngineUpdate { symbols := some (id, eng) }) (.tick 3)
  check "state: an equivalent engine answer replaces it with the same rows (no flicker)"
    (s3.cur.symbols == eng && !s3.cur.symbolsSyn && s3.cur.symbolsGot == some s3.cur.editGen &&
     (List.range 40).all fun r => (render s3 140 40).rowText r == (render s2 140 40).rowText r) ""
  let other : Array UISymbol :=
      #[{ name := "fromEngine", kind := "declaration", selection := (⟨2, 4⟩, ⟨2, 7⟩), depth :=
            0, range := (⟨2, 0⟩, ⟨2, 18⟩) }]
  let (s3b, _) := update (s2.applyEngineUpdate { symbols := some (id, other) }) (.tick 3)
  -- The engine's rows win (`fromEngine` on `one`'s line), scanner-only declarations stay
  let otherM := other.push { (s1.cur.symbols[2]!) with depth := 0 }
  check
      "state: a different engine answer: its rows plus the declarations only the scanner found"
    (s3b.cur.symbols == otherM && !s3b.cur.symbolsSyn && has s3b "ƒ fromEngine" &&
        has s3b "ƒ one_eq")
    s!"{shape s3b.cur.symbols}"
  -- an edit after the engine answered: the engine's outline stays until the next answer, as far as
  -- the current text still has its rows (`fromEngine` above would go)
  let (s4, _) := update (s3.modifyDoc fun d => { d with editGen := d.editGen + 1 }) (.tick 4)
  check "state: after an edit the engine's outline stays (no syntactic flicker)"
    (s4.cur.symbols == eng && !s4.cur.symbolsSyn) s!"{shape s4.cur.symbols}"
  -- An answer without a declaration the scanner lists (a `lemma`, one inside `mutual`)
  -- keeps that row at the depth of the engine's namespace: the screen does not change
  let noLemma := eng.filter (·.name != "one_eq")
  let (s5, _) := update (s2.applyEngineUpdate { symbols := some (id, noLemma) }) (.tick 3)
  check "state: a declaration missing from the engine answer stays, nothing flickers"
    (shape s5.cur.symbols == shape s1.cur.symbols && !s5.cur.symbolsSyn &&
     (List.range 40).all fun r => (render s5 140 40).rowText r == (render s2 140 40).rowText r)
     s!"{shape s5.cur.symbols}"
  -- an answer to a request for an older text (lines moved): matched by name, no duplicate rows
  let moved := noLemma.map (shiftLines 3)
  let s2old := s2.modifyDoc fun d => { d with symbolsAsk := some (id, d.editGen + 7, 0) }
  let (s6, _) := update (s2old.applyEngineUpdate { symbols := some (id, moved) }) (.tick 3)
  check "state: an answer for an older text adds only names it lacks"
    ((s6.cur.symbols.map (·.name)).qsort (· < ·) == #["Demo", "one", "one_eq"])
        s!"{shape s6.cur.symbols}"
  -- read-only and engine off: the syntactic outline, no request
  let ro := base.modifyDoc fun d => { d with readOnly := true }
  check "state: read-only before the scan says (symbols unavailable)"
      (has ro "(symbols unavailable)") ""
  let (ro1, _) := update ro (.tick 1)
  check "state: read-only tab gets the syntactic outline, no engine request"
    (ro1.cur.symbols.size == 3 && ro1.navReq?.isNone && has ro1 "ƒ one" &&
        !has ro1 "(symbols unavailable)") ""
  let off := { base with engineLabel := "engine: off" }
  let (off1, _) := update off (.tick 1)
  check "state: engine off shows the syntactic outline"
      (off1.cur.symbols.size == 3 && has off1 "ƒ one") ""
  let emptyRo :=
      (({ State.ofDoc { doc := { path := "/w/E.lean" }, buf :=
                          Buffer.ofString "-- nothing\n" } 140 40 with isGui := true }.withBar
                          none).withChrome none)
  let emptyRo := { emptyRo with prefs := { emptyRo.prefs with sidebar := true } }.modifyDoc fun d =>
      { d with readOnly := true }
  let (er1, _) := update emptyRo (.tick 1)
  check "state: a read-only Lean tab without symbols says (no symbols)"
      (has er1 "(no symbols)" && !has er1 "unavailable") ""
  -- Ctrl-T lists the syntactic outline before the answer, and keeps it on an empty answer
  let ct := s1.openOutline
  let labels (s : State) : List String := match s.overlay with
    | some (.quickPick q) => q.filtered.toList.map fun (p : Nat × Nat) =>
                              ((q.items[p.1]?).map PickItem.label).getD ""
    | _ => []
  check "state: Ctrl-T lists the syntactic outline at once"
      (labels ct == ["Demo", "  one", "  one_eq"]) s!"{labels ct}"
  let ctId := (ct.navReq?.map (·.id)).getD 0
  let (ct2, _) := update (ct.applyEngineUpdate { symbols := some (ctId, #[]) }) (.tick 2)
  check "state: Ctrl-T keeps it on an empty answer" (labels ct2 == ["Demo", "  one", "  one_eq"])
      s!"{labels ct2}"
  let (ct3, _) := update (ct2.applyEngineUpdate { symbols := some (ctId, noLemma) }) (.tick 3)
  check "state: Ctrl-T lists the merged outline (a declaration the engine omits stays)"
    (labels ct3 == ["Demo", "  one", "  one_eq"]) s!"{labels ct3}"
  -- a large file is re-scanned at most every `synThrottleMs`
  let bigTxt := "\n".intercalate ((List.range 12000).map fun i => s!"def d{i} := {i}")
  let bigS : State :=
      { State.ofDoc { doc := { path := "/w/Big.lean" }, buf :=
                        Buffer.ofString bigTxt } 140 40 with isGui := true, nowMs := 1000 }
  let bigS := { (bigS.withBar none).withChrome none with
                 prefs := { bigS.prefs with sidebar := true } }
  let bigS := { bigS with prefs := { bigS.prefs with chrome := ChromePrefs.all true } }
  -- (in a task: the kick asks for it, the answer brings it)
  let job (cs : Array Cmd) : Option (System.FilePath × Nat × Array String × Nat) :=
    cs.findSome? fun | .io (.leanOutline p g j ls) => some (p, g, ls, j) | _ => none
  let answer (s : State) (cs : Array Cmd) : State := match job cs with
    | some (p, g, ls, j) => (update s (.app (.leanOutline p g j (Outline.symbols .lean ls)))).1
    | none => s
  let (b0, c0) := RunChrome.kick bigS
  check "state: a file over 10000 lines asks for its outline in a task, none computed in the \
      kick"
    ((job c0).map (·.2.1) == some 0 && b0.cur.symbols.isEmpty &&
      b0.cur.symbolsSynJob.map (·.2) == some 1000)
    s!"{c0.size} {b0.cur.symbolsSynJob}"
  let b1 := answer b0 c0
  let (b2, c2) := RunChrome.kick
      ({ b1 with nowMs := 1100 }.modifyDoc fun d => { d with editGen := d.editGen + 1 })
  let (b3', c3) := RunChrome.kick { b2 with nowMs := 1300 }
  let b3 := answer b3' c3
  check "state: a file over 10000 lines is re-scanned at most every 250 ms"
    (b1.cur.symbols.size == 12000 && b1.cur.symbolsSyn && b1.cur.symbolsSynJob.isNone &&
      (job c2).isNone && b2.cur.symbolsSynAt == some (0, 1000) &&
      (job c3).map (·.2.1) == some 1 && b3.cur.symbolsSynAt == some (1, 1300))
    s!"{b2.cur.symbolsSynAt} {b3.cur.symbolsSynAt}"
  -- one task at a time; an answer for another job (an earlier one, or another tab's) is dropped
  let (b4, c4) := RunChrome.kick
      ({ b3' with nowMs := 1600 }.modifyDoc fun d => { d with editGen := d.editGen + 1 })
  let waiting := b3'.cur.symbolsSynJob
  let j3 := (waiting.map (·.1)).getD 0
  let stale := (update b3' (.app (.leanOutline "/w/Big.lean" 1 (j3 - 1) #[]))).1
  let other := (update b3' (.app (.leanOutline "/w/Other.lean" 1 (j3 + 1) #[]))).1
  check "state: one outline task at a time; answers nobody waits for are dropped"
    ((job c4).isNone && waiting.map (·.2) == some 1300 && b4.cur.symbolsSynJob == waiting &&
      stale.cur.symbolsSynJob == waiting && other.cur.symbolsSynJob == waiting &&
      other.cur.symbols.size == 12000)
    s!"{c4.size} {b4.cur.symbolsSynJob} {stale.cur.symbolsSynJob}"
  -- a task whose answer never came is given up after `synJobLostMs`
  let (_, c5) := RunChrome.kick
      ({ b3' with nowMs := 1300 + RunChrome.synJobLostMs }.modifyDoc fun d =>
        { d with editGen := d.editGen + 1 })
  check "state: an outline task never answered is given up" ((job c5).map (·.2.1) == some 2)
    s!"{c5.size}"

/-- The scanner's time on 50k lines (the template of `50k first frame` in LeanTests/Unit.lean): a
timing unit, the timing stage of `scripts/qa.sh` runs it. -/
def timing (check : Check) : IO Unit := do
  let t ← LeanTests.Support.runtimeBit
  let tmpl : Array String := #[
    "theorem foo_bar (h h' : Nat) : h + h' = h' + h := by",
    "  simp [Nat.add_comm] -- done",
    "/-- A doc comment for the next definition. -/",
    "def value (n : Nat) : String := s!\"value {n} and {{esc}}\" ++ \"str\\n\"",
    "@[simp] lemma t₁ : (0x1F : Nat) = 31 := rfl",
    "",
    "example : ∀ x : Nat, x = x := fun x => rfl",
    "  have h : 1 + 1 = 2 := by decide"]
  let big := (Array.range (50000 + t)).map fun i => tmpl[i % tmpl.size]!
  -- CPU time, so a loaded machine does not fail it
  let (bs, ms, wall) ← LeanTests.Support.timedPure fun _ => Outline.symbols .lean big
  LeanTests.Support.say
    note!"syntactic Lean outline: 50k lines, {bs.size} symbols in {ms.msText} ms CPU \
    ({wall.msText} ms wall)"
  -- 150 ms: the bound for a full pass over 50k lines, measured on an Apple M2 Ultra
  LeanTests.Support.boundCheck check
      "scanner: 50k lines < 150 ms" ms (.ofMs 150) note!"CPU time; {wall.msText} ms wall"
    (strict := true)
  check "scanner: 50k lines give one symbol for every two lines" (bs.size == (big.size + 1) / 2)
    s!"{bs.size} symbols"

end LeanOutline
