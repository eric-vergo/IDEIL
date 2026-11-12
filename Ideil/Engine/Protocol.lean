/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Ideil.Engine.Types

/-!
# Worker protocol (E4a, docs/plan3/engine.md §5.1)

`ideil-engine --serve` (`Ideil.Engine.Worker`) runs the embedded engine in a child process;
`Ideil.Engine.Supervised` drives it. One JSON object per line (`Json.compress` never emits a
newline) over `Ideil.Rt.IO` pipes:

* parent → child `{"id":n,"req":<Req>}`;
* child → parent `{"id":n,"resp":<Resp>}` and unsolicited `{"notify":<Notify>}`.

Every `Engine` field is one `Req` constructor answered by one `Resp` constructor (the
"engine field checklist": a new field adds one of each, one `Worker.handle` case and one
`Supervised` line). `status` and `diagnostics` are not requested: the worker pushes them
(`Notify.status`, `Notify.diagnostics`) and the parent mirrors them in refs, so they stay
non-blocking.

`seq` in the notifications is the number of mutations (`openDoc`, `update`, `restart`) the
worker had applied when it read the state; the parent drops pushes older than its last
mutation, so a stale `busy = false` never overwrites the `busy = true` it set on `update`.
-/

namespace Ideil.Engine.Protocol

open Lean

inductive Req where
  | openDoc (path : System.FilePath) (text : String)
  | update (version : Nat) (text : String)
  | goalsAt (pos : Pos)
  | waitIdle (timeoutMs : Nat)
  | restart
  | shutdown
  | hoverAt (pos : Pos)
  | definitionAt (pos : Pos)
  | completionsAt (pos : Pos) (maxItems resolveTop : Nat)
  | semanticTokens
  | symbols
  | referencesAt (pos : Pos)
  | renameAt (pos : Pos) (newName : String)
  /-- `spans`: E2a's `Engine.goalsStructuredAt … (spans := true)`. -/
  | goalsStructuredAt (pos : Pos) (width : Nat) (spans : Bool)
  | declStatus
  -- E4b
  | auditDecls
  | kernelCheck
  | verify (checker : Ideil.Kernel.Verify.Checker) (timeoutMs : Nat)
  -- E2b
  | hoverGoalTerm (pos : Pos) (goalIdx : Nat) (part : GoalPart) (line col width : Nat)
  -- E3
  | codeActionsAt (range : Range)
  -- B6
  | evalScratch (text : String)
  deriving BEq, Repr, Inhabited, ToJson, FromJson

/-- Semantic tokens flattened to `[line, col, len, kindIdx]*` (a `Token` object per entry is
about five times larger on the wire). -/
structure WireTokens where
  data : Array Nat
  version : Nat
  coveredThroughLine : Nat
  complete : Bool
  deriving BEq, Repr, Inhabited, ToJson, FromJson

def tokenKinds : Array TokenKind := #[.keyword, .variable, .property, .function, .sorryLike, .other]

def TokenKind.idx (k : TokenKind) : Nat := (tokenKinds.idxOf? k).getD (tokenKinds.size - 1)

def WireTokens.ofTokens (t : Tokens) : WireTokens :=
  { data := t.tokens.foldl (init := Array.mkEmpty (4 * t.tokens.size)) fun a k =>
      a.push k.line |>.push k.col |>.push k.len |>.push (TokenKind.idx k.kind)
    version := t.version, coveredThroughLine := t.coveredThroughLine, complete := t.complete }

def WireTokens.toTokens (w : WireTokens) : Tokens := Id.run do
  let mut ts : Array Token := Array.mkEmpty (w.data.size / 4)
  for i in [0:w.data.size / 4] do
    let b := 4 * i
    ts := ts.push { line := w.data[b]!, col := w.data[b+1]!, len := w.data[b+2]!,
                    kind := tokenKinds.getD w.data[b+3]! .other }
  return { tokens := ts, version := w.version, coveredThroughLine := w.coveredThroughLine,
           complete := w.complete }

inductive Resp where
  | unit
  | bool (b : Bool)
  | goals (g : Option Goals)
  | hover (h : Option HoverInfo)
  | locations (ls : Array Location)
  | completions (c : Option Completions)
  | tokens (t : Option WireTokens)
  | symbols (ss : Array Symbol)
  | ranges (rs : Array Range)
  | edits (es : Option (Array TextEdit))
  | structured (g : Option StructuredGoals)
  | declStatus (d : Option DeclStatuses)
  | error (message : String)
  -- E4b
  | audit (a : Option (Array AuditDecl))
  | kernel (o : Option Ideil.Kernel.Route.Outcome)
  | verdict (v : Option Ideil.Kernel.Verify.Verdict)
  -- E2b
  | goalHover (h : Option GoalTermHover)
  -- E3
  | codeActions (cas : Array CodeAction)
  -- B6
  | scratch (ds : Array Diagnostic)
  deriving BEq, Repr, Inhabited, ToJson, FromJson

inductive Notify where
  /-- Whenever `busy`/`progressLine`/`lastError` (or `seq`) change; polled every 50 ms. -/
  | status (seq : Nat) (s : EngineStatus)
  /-- Whenever the diagnostics (or `seq`) change; at most 10/s while busy. -/
  | diagnostics (seq rev : Nat) (ds : Array Diagnostic)
  | hello (pid : Nat)
  deriving BEq, Repr, Inhabited, ToJson, FromJson

/-- Parent → child line. -/
structure ReqMsg where
  id : Nat
  req : Req
  deriving BEq, Repr, Inhabited, ToJson, FromJson

/-- Child → parent line. -/
inductive Msg where
  | resp (id : Nat) (r : Resp)
  | notify (n : Notify)
  deriving BEq, Repr, Inhabited

instance : ToJson Msg where
  toJson
    | .resp id r => Json.mkObj [("id", toJson id), ("resp", toJson r)]
    | .notify n => Json.mkObj [("notify", toJson n)]

instance : FromJson Msg where
  fromJson? j := do
    if let .ok n := j.getObjValAs? Notify "notify" then return .notify n
    return .resp (← j.getObjValAs? Nat "id") (← j.getObjValAs? Resp "resp")

/-- One line, without the trailing newline. -/
def encodeLine {α : Type} [ToJson α] (a : α) : String := (toJson a).compress

def decodeLine {α : Type} [FromJson α] (s : String) : Except String α := do
  fromJson? (← Json.parse s)

/-! ## Header key (respawn policy) -/

/-- Skips the rest of a nested block comment (its opener already consumed). -/
private partial def skipBlock (depth : Nat) : List Char → List Char × Bool
  | '-' :: '/' :: rest => if depth ≤ 1 then (rest, false) else skipBlock (depth - 1) rest
  | '/' :: '-' :: rest => skipBlock (depth + 1) rest
  | '\n' :: rest => ((skipBlock depth rest).1, true)
  | _ :: rest => skipBlock depth rest
  | [] => ([], false)

/-- Drops whitespace and comments; also says whether a newline was crossed. -/
private partial def skipWsComments (s : List Char) (nl : Bool := false) : List Char × Bool :=
  match s with
  | '-' :: '-' :: rest => skipWsComments (rest.dropWhile (· != '\n')) nl
  | '/' :: '-' :: rest =>
    let (r, n) := skipBlock 1 rest
    skipWsComments r (nl || n)
  | c :: rest => if c.isWhitespace then skipWsComments rest (nl || c == '\n') else (s, nl)
  | [] => ([], nl)

private def headerWords : List String := ["module", "prelude", "public", "private", "meta", "import", "all"]

private def isNameChar (c : Char) : Bool :=
  c.isAlphanum || c == '_' || c == '.' || c == '\'' || c == '«' || c == '»' || c == '!' || c == '?'
    || c.val > 127

private partial def importWords (s : List Char) (afterImport : Bool) (acc : Array String) : Array String :=
  let (s, nl) := skipWsComments s
  let afterImport := afterImport && !nl
  let w := s.takeWhile isNameChar
  if w.isEmpty then acc else
  let ws := String.ofList w
  let rest := s.drop w.length
  if headerWords.contains ws then importWords rest (ws == "import" || (afterImport && ws == "all")) (acc.push ws)
  else if afterImport then importWords rest true (acc.push ws)
  else acc

/-- The header's words (`module`, `public import A.B`, …) with comments and layout dropped:
two texts with the same key import the same modules. Module names are taken from the rest
of each `import` line; the key ends at the first other token. -/
def importKey (text : String) : String :=
  " ".intercalate (importWords text.toList false #[]).toList

end Ideil.Engine.Protocol
