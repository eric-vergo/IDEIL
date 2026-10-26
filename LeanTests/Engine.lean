import Lean
import Ideil.Engine.Embedded.Status
import Ideil.Kernel.Verify
import Ideil.Engine.Protocol

/-!
`ideil-engine-test`: unit tests of the embedded engine's pure helpers that need `Lean.*`
(so they cannot live in `LeanTests/Unit.lean`): `classify`, `declsOfStx` on parsed
commands, `tagOf` on hand-built messages (WP3-E1a); worker protocol JSON round trips,
`WireTokens`, `importKey` (WP3-E4a). Run: `lake exe ideil-engine-test`.
-/

open Lean Ideil.Engine Ideil.Engine.Embedded

structure Result where
  passed : Nat := 0
  failed : Nat := 0

def check (r : IO.Ref Result) (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
  if ok then r.modify fun x => { x with passed := x.passed + 1 }
  else
    r.modify fun x => { x with failed := x.failed + 1 }
    IO.eprintln s!"FAIL: {name}{if detail.isEmpty then "" else s!" ({detail})"}"

def diag (sev : Severity) (tag? : Option DiagTag := none) : Diagnostic :=
  { range := ⟨⟨0, 0⟩, ⟨0, 1⟩⟩, severity := sev, message := "m", tag? }

def classifyTests (r : IO.Ref Result) : IO Unit := do
  let err := diag .error
  let warn := diag .warning
  let sorryW := diag .warning (some .hasSorry)
  let acc := diag .info (some .goalsAccomplished)
  check r "classify: unfinished is pending" (classify false #[err] #[] #[] == .pending)
  check r "classify: error beats sorry" (classify true #[sorryW, err] #[] #[] == .error)
  check r "classify: hasSorry warning is sorry" (classify true #[sorryW] #[acc] #[] == .sorry)
  check r "classify: transitive sorryAx is sorry" (classify true #[] #[acc] #[``sorryAx] == .sorry)
  check r "classify: plain warning" (classify true #[warn] #[acc] #[``propext] == .warning)
  check r "classify: goalsAccomplished" (classify true #[diag .info] #[acc] #[``propext] == .accomplished)
  check r "classify: nothing is ok" (classify true #[] #[] #[] == .ok)
  check r "classify: DeclState order is worst first" (compare DeclState.pending DeclState.ok == .lt)

def parseCmd (env : Environment) (src : String) : Except String Syntax :=
  Parser.runParserCategory env `command src

def declsTests (r : IO.Ref Result) (env : Environment) : IO Unit := do
  let mutualSrc := "mutual\n  def isEven : Nat → Bool | 0 => true | n + 1 => isOdd n\n  \
    def isOdd : Nat → Bool | 0 => false | n + 1 => isEven n\nend"
  match parseCmd env mutualSrc with
  | .error e => check r "declsOfStx: mutual parses" false e
  | .ok stx =>
    let ds := declsOfStx mutualSrc.toFileMap stx
    check r "declsOfStx: mutual gives two members" (ds.map (·.name) == #["isEven", "isOdd"])
      (toString (repr ds))
    check r "declsOfStx: mutual members are definitions"
      (ds.all (·.kind == .definition))
    check r "declsOfStx: member ranges" (ds.map (·.range.start) == #[⟨1, 2⟩, ⟨2, 2⟩])
      (toString (repr (ds.map (·.range))))
    check r "declsOfStx: member selection" (ds.map (·.selection) == #[⟨⟨1, 6⟩, ⟨1, 12⟩⟩, ⟨⟨2, 6⟩, ⟨2, 11⟩⟩])
      (toString (repr (ds.map (·.selection))))
  let instSrc := "instance : Inhabited Unit := ⟨()⟩"
  match parseCmd env instSrc with
  | .error e => check r "declsOfStx: instance parses" false e
  | .ok stx =>
    let ds := declsOfStx instSrc.toFileMap stx
    check r "declsOfStx: anonymous instance name"
      (ds.map (·.name) == #["instance : Inhabited Unit"]) (toString (repr ds))
    check r "declsOfStx: instance kind" (ds.map (·.kind) == #[.instance])
  let namedSrc := "instance instFoo : Inhabited Nat := ⟨0⟩"
  match parseCmd env namedSrc with
  | .error e => check r "declsOfStx: named instance parses" false e
  | .ok stx =>
    let ds := declsOfStx namedSrc.toFileMap stx
    check r "declsOfStx: named instance" (ds.map (·.name) == #["instFoo"]) (toString (repr ds))
  let exSrc := "example : 1 = 1 := rfl"
  match parseCmd env exSrc with
  | .error e => check r "declsOfStx: example parses" false e
  | .ok stx =>
    let ds := declsOfStx exSrc.toFileMap stx
    check r "declsOfStx: example" (ds.map (fun d => (d.name, d.kind)) == #[("example", .example)])
  match parseCmd env "#check Nat" with
  | .error e => check r "declsOfStx: #check parses" false e
  | .ok stx => check r "declsOfStx: #check has no declaration" (declsOfStx "#check Nat".toFileMap stx).isEmpty

def msg (data : MessageData) (severity := MessageSeverity.warning) : Message :=
  { fileName := "<test>", pos := ⟨1, 0⟩, data, severity }

def tagTests (r : IO.Ref Result) : IO Unit := do
  check r "tagOf: hasSorry" (tagOf (msg (.tagged `hasSorry m!"declaration uses `sorry`")) == some .hasSorry)
  check r "tagOf: goalsAccomplished"
    (tagOf (msg (.tagged `goalsAccomplished m!"Goals accomplished!") .information) == some .goalsAccomplished)
  check r "tagOf: unsolved goals"
    (tagOf (msg (.tagged `Tactic.unsolvedGoals m!"unsolved goals") .error) == some .unsolvedGoals)
  check r "tagOf: unused variable"
    (tagOf (msg (.tagged Linter.linter.unusedVariables.name m!"unused")) == some .unusedVariable)
  check r "tagOf: deprecated" (tagOf (msg (.tagged ``Linter.deprecatedAttr m!"deprecated")) == some .deprecated)
  check r "tagOf: nested tag found" (tagOf (msg (m!"a" ++ .tagged `hasSorry m!"b")) == some .hasSorry)
  check r "tagOf: goalsAccomplished beats hasSorry"
    (tagOf (msg (.tagged `hasSorry (.tagged `goalsAccomplished m!"x"))) == some .goalsAccomplished)
  check r "tagOf: untagged" (tagOf (msg m!"plain")).isNone

/-- WP3-E1b: the declaration a con-leche reject/decline names. -/
def failingDeclTests (r : IO.Ref Result) : IO Unit := do
  let p := Ideil.Kernel.Verify.parseFailingDecl?
  check r "parseFailingDecl?: theorem" (p "con-leche: not implemented yet: use of the sorryAx axiom in value of bad [at theorem bad, fold position 302] (--verified) t=0.1s" == some `bad)
  check r "parseFailingDecl?: dotted name, def" (p "con-leche: invalid: type mismatch [at def Foo.bar, fold position 3] (--verified)" == some `Foo.bar)
  check r "parseFailingDecl?: second line" (p "progress 10\ncon-leche: declined: x [at axiom evil, fold position 1]\n" == some `evil)
  check r "parseFailingDecl?: no tag" (p "con-leche: accepted 26 declarations (--verified)").isNone
  check r "parseFailingDecl?: malformed tag" (p "error [at , x]").isNone
/-! ## E4a: worker protocol -/

section Protocol
open Ideil.Engine.Protocol

def roundTrip {α : Type} [ToJson α] [FromJson α] [BEq α] (a : α) : Bool :=
  let line := encodeLine a
  !line.contains '\n' && (decodeLine (α := α) line).toOption == some a

def rg (l c l' c' : Nat) : Range := ⟨⟨l, c⟩, ⟨l', c'⟩⟩

def protocolTests (r : IO.Ref Result) : IO Unit := do
  let p : Pos := ⟨3, 4⟩
  let reqs : List Req := [
    .openDoc "/tmp/a b/ö.lean" "theorem t : 1 = 1 := rfl\n-- \"quoted\" \t tab\n",
    .update 7 "x\r\ny", .goalsAt p, .waitIdle 60000, .restart, .shutdown, .hoverAt p,
    .definitionAt p, .completionsAt p 200 20, .semanticTokens, .symbols, .referencesAt p,
    .renameAt p "y'", .goalsStructuredAt p 80 true, .declStatus,
    .auditDecls, .kernelCheck, .verify .conLeche 30000, .verify .leanchecker 0, .verify .off 5]
  for q in reqs do
    check r s!"Req round trip: {repr q}" (roundTrip q) (encodeLine q)
    check r s!"ReqMsg round trip: {repr q}" (roundTrip ({ id := 42, req := q } : ReqMsg))
  let diag : Diagnostic := { range := rg 0 1 2 3, severity := .warning, message := "a\nb", tag? := some .hasSorry }
  let hyp : Hyp := { names := #["h", "h'"], type := "p ∧ q", value? := some "⟨hp, hq⟩", isInserted := true }
  let goal : Goal := { userName? := some "succ", hyps := #[hyp], type := "q ∧ p", isRemoved := true }
  let loc : Location := { path := "/x/Init/Prelude.lean", range := rg 1 0 9 0, selection := rg 1 4 1 7,
                          module? := some `Init.Prelude, isFallback := true }
  let item : CompletionItem := { label := "succ", kind := .function, detail? := some "Nat → Nat",
                                 replace? := some (rg 1 1 1 3), sortText? := some "0" }
  let decl : DeclStatus := {
    name := "t", constants := #[`t], kind := .«theorem», range := rg 0 0 1 0
    selection := rg 0 8 0 9, status := .«sorry», kernel := .verified, axioms := #[``sorryAx] }
  let ds : DeclStatuses := { decls := #[decl], version := 3, coveredThroughLine := 5, complete := true }
  let toks : Tokens := {
    tokens := #[⟨0, 0, 7, .keyword⟩, ⟨0, 8, 1, .function⟩, ⟨2, 3, 5, .sorryLike⟩,
      ⟨4, 0, 2, .«variable»⟩, ⟨5, 1, 1, .property⟩, ⟨6, 0, 3, .other⟩]
    version := 2, coveredThroughLine := 7, complete := false }
  let audit : AuditDecl := { name := `Foo.«bad name», kind := .«theorem», line := 4,
                             typeText := "∀ n, n = n", hasSorry := true, axioms := #[``sorryAx, ``propext] }
  let route : Ideil.Kernel.Route.Outcome :=
    { checked := 7, commands := 3, ms := 40, okLines := #[0, 4],
      errors := #[{ line := 9, message := "lean4lean: (kernel) \"bad\"" }] }
  let verdict : Ideil.Kernel.Verify.Verdict :=
    { outcome := .declined, code := some 4294967295, reason := "use of sorryAx", ms := 3,
      exportBytes := 1024, exportMs := 1, checker := .conLeche, failingDecl? := some `Foo.bad }
  let resps : List Resp := [
    .unit, .bool true, .bool false, .goals none, .goals (some { goals := #["⊢ 1 = 1"], isTermGoal := true }),
    .hover none, .hover (some { signature := "Nat.succ : Nat → Nat", doc := "doc", range := rg 1 2 1 6 }),
    .locations #[], .locations #[loc, { loc with module? := none, path := "" }],
    .completions none, .completions (some { items := #[item, { label := "x", kind := .keyword }], isIncomplete := true }),
    .tokens none, .tokens (some (WireTokens.ofTokens toks)),
    .symbols #[{ name := "Foo", kind := .«namespace», range := rg 0 0 9 0, selection := rg 0 10 0 13, depth := 0 }],
    .ranges #[rg 1 1 1 2, rg 3 0 3 4], .edits none, .edits (some #[{ range := rg 1 1 1 2, newText := "y" }]),
    .structured none,
    .structured (some { goals := #[goal], isTermGoal := true, termRange? := some (rg 1 1 1 5), accomplished := true }),
    .declStatus none, .declStatus (some ds), .error "boom",
    -- E4b
    .audit none, .audit (some #[]), .audit (some #[audit, { audit with hasSorry := false, axioms := #[] }]),
    .kernel none, .kernel (some {}), .kernel (some route),
    .verdict none, .verdict (some { outcome := .accepted, code := some 0, accepted := 26, ms := 12 }),
    .verdict (some verdict), .verdict (some { verdict with outcome := .timeout, code := none, checker := .leanchecker })]
  for x in resps do
    check r s!"Resp round trip: {repr x}" (roundTrip x) (encodeLine x)
    check r s!"Msg.resp round trip: {repr x}" (roundTrip (Msg.resp 9 x))
  let st : EngineStatus := { busy := true, progressLine := some 12, lastError := some "x", label := "embedded",
                             note? := some "worker restarted at 4100 MB" }
  let notes : List Notify := [.status 3 st, .status 0 { st with progressLine := none, lastError := none, note? := none },
    .diagnostics 1 2 #[diag, { diag with tag? := none, severity := .error }], .diagnostics 0 0 #[], .hello 1234]
  for n in notes do
    check r s!"Notify round trip: {repr n}" (roundTrip n) (encodeLine n)
    check r s!"Msg.notify round trip: {repr n}" (roundTrip (Msg.notify n))
  check r "WireTokens ↔ Tokens" ((WireTokens.ofTokens toks).toTokens == toks)
  check r "WireTokens: four numbers per token" ((WireTokens.ofTokens toks).data.size == 4 * toks.tokens.size)
  check r "WireTokens: empty" ((WireTokens.ofTokens { toks with tokens := #[] }).toTokens == { toks with tokens := #[] })
  -- importKey
  let k := importKey
  check r "importKey: no header" (k "theorem t : True := trivial\n" == "")
  check r "importKey: comments and layout ignored"
    (k "-- c\n/- block /- nested -/ -/\nimport  A.B   -- tail\nimport C\ntheorem t := 1" ==
     k "import A.B\n\nimport C\n/-- doc -/\ndef x := 1")
  check r "importKey: words" (k "import A.B\nimport C\ntheorem t := 1" == "import A.B import C") (k "import A.B\nimport C\ntheorem t := 1")
  check r "importKey: stops at the first command" (k "import A\nopen B\nimport C" == "import A")
  check r "importKey: several modules on one line" (k "import A B\ndef x := 1" == "import A B")
  check r "importKey: public import differs from import" (k "module\npublic import A\n" != k "module\nimport A\n")
  check r "importKey: public import words" (k "module\n\npublic import A.B\nimport all C\n" == "module public import A.B import all C")
    (k "module\n\npublic import A.B\nimport all C\n")
  check r "importKey: commented-out import" (k "-- import A\ndef x := 1" == "")
  check r "importKey: changed module" (k "import A\n" != k "import A.B\n")
  check r "importKey: edit below the header" (k "import A\ndef x := 1" == k "import A\ndef x := 2")

end Protocol

def main : IO UInt32 := do
  Lean.initSearchPath (← Lean.findSysroot)
  unsafe Lean.enableInitializersExecution
  let env ← importModules #[{ module := `Init }] {} (loadExts := true)
  let r ← IO.mkRef ({} : Result)
  classifyTests r
  declsTests r env
  tagTests r
  failingDeclTests r
  protocolTests r
  let res ← r.get
  IO.println s!"engine-unit: {res.passed} passed, {res.failed} failed"
  return if res.failed == 0 then 0 else 1
