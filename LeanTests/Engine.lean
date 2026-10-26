import Lean
import Ideil.Engine.Embedded.Status
import Ideil.Kernel.Verify

/-!
`ideil-engine-test`: unit tests of the embedded engine's pure helpers that need `Lean.*`
(so they cannot live in `LeanTests/Unit.lean`): `classify`, `declsOfStx` on parsed
commands, `tagOf` on hand-built messages (WP3-E1a). Run: `lake exe ideil-engine-test`.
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

def main : IO UInt32 := do
  Lean.initSearchPath (← Lean.findSysroot)
  unsafe Lean.enableInitializersExecution
  let env ← importModules #[{ module := `Init }] {} (loadExts := true)
  let r ← IO.mkRef ({} : Result)
  classifyTests r
  declsTests r env
  tagTests r
  failingDeclTests r
  let res ← r.get
  IO.println s!"engine-unit: {res.passed} passed, {res.failed} failed"
  return if res.failed == 0 then 0 else 1
