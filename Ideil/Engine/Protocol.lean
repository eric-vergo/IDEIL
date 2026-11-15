/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Ideil.Engine.Types

/-!
# Worker protocol

The wire format between the supervised engine and its worker process.
`ideil-engine --serve` (`Ideil.Engine.Worker`) runs the embedded engine in a child process;
`Ideil.Engine.Supervised` drives it. One JSON object per line (`Json.compress` never emits a
newline) over `Ideil.Rt.IO` pipes:

* parent → child `{"id":n,"req":<Req>}`;
* child → parent `{"id":n,"resp":<Resp>}` and unsolicited `{"notify":<Notify>}`.

## Main definitions

* `Req`, `Resp`, `Notify`: the requests, their answers and the worker's unsolicited pushes.
* `ReqMsg`, `Msg`: one line in each direction; `encodeLine`, `decodeLine`.
* `WireTokens`: semantic tokens flattened to numbers.
* `importKey`: the import header with comments and layout dropped, which decides when the
  supervised engine replaces its worker.

## Implementation notes

Every `Engine` field is one `Req` constructor answered by one `Resp` constructor: a new field
adds one of each, one case in `Worker.query` (or `Worker.serve` for a mutation) and one line in
`Supervised`. `Req.autoBlueprint` is the one request that is not an `Engine` field: the worker
answers it through the handler its caller passes to `Worker.serve` (`EngineMain`), since the
extractor sits in the Project layer, and `Ideil.Project.AutoBlueprint` sends it to a worker it
starts for that request alone. `status` and `diagnostics` are not requested: the worker pushes them
(`Notify.status`, `Notify.diagnostics`) and the parent mirrors them in refs, so they stay
non-blocking.

`seq` in the notifications is the number of mutations (`openDoc`, `update`) the worker had
applied when it read the state; the parent drops pushes older than its last
mutation, so a stale `busy = false` never overwrites the `busy = true` it set on `update`.

The JSON of `Req`, `Resp` and `Notify` is the derived `ToJson` / `FromJson`, so renaming a
constructor or a parameter changes the wire format.
-/

namespace Ideil.Engine.Protocol

open Lean

/-- A request from the supervised engine to its worker: one constructor per `Engine` field
except `status` and `diagnostics` (pushed as `Notify`) and `restart` (the supervised engine
restarts by replacing the worker: an imported environment is never freed inside a process). The
worker runs the mutations `openDoc` and `update` in order on its reader thread and answers
`Resp.unit`; `shutdown` is answered, then ends the worker; every other request is a query, run
on a thread of its own. -/
inductive Req where
  /-- `Engine.openDoc`; answered by `Resp.unit`. -/
  | openDoc (path : System.FilePath) (text : String)
  /-- `Engine.update`; answered by `Resp.unit`. -/
  | update (version : Nat) (text : String)
  /-- `Engine.goalsAt`; answered by `Resp.goals`. -/
  | goalsAt (pos : Pos)
  /-- `Engine.waitIdle`; answered by `Resp.bool`. -/
  | waitIdle (timeoutMs : Nat)
  /-- Shut the worker's engine down and exit with code 0, after answering `Resp.unit`. -/
  | shutdown
  /-- `Engine.hoverAt`; answered by `Resp.hover`. -/
  | hoverAt (pos : Pos)
  /-- `Engine.definitionAt`; answered by `Resp.locations`. -/
  | definitionAt (pos : Pos)
  /-- `Engine.completionsAt`; answered by `Resp.completions`. -/
  | completionsAt (pos : Pos) (maxItems resolveTop : Nat)
  /-- `Engine.semanticTokens`; answered by `Resp.tokens`. -/
  | semanticTokens
  /-- `Engine.symbols`; answered by `Resp.symbols`. -/
  | symbols
  /-- `Engine.referencesAt`; answered by `Resp.ranges`. -/
  | referencesAt (pos : Pos)
  /-- `Engine.renameAt`; answered by `Resp.edits`. -/
  | renameAt (pos : Pos) (newName : String)
  /-- `Engine.goalsStructuredAt … (spans := spans)`; answered by `Resp.structured`. -/
  | goalsStructuredAt (pos : Pos) (width : Nat) (spans : Bool)
  /-- `Engine.declStatus`; answered by `Resp.declStatus`. -/
  | declStatus
  /-- `Engine.auditDecls`; answered by `Resp.audit`. -/
  | auditDecls
  /-- `Engine.kernelCheck`; answered by `Resp.kernel`. -/
  | kernelCheck
  /-- `Engine.verify`; answered by `Resp.verdict`. -/
  | verify (checker : Ideil.Kernel.Verify.Checker) (timeoutMs : Nat)
  /-- `Engine.hoverGoalTerm`; answered by `Resp.goalHover`. -/
  | hoverGoalTerm (pos : Pos) (goalIdx : Nat) (part : GoalPart) (line col width : Nat)
  /-- `Engine.codeActionsAt`; answered by `Resp.codeActions`. -/
  | codeActionsAt (range : Range)
  /-- `Engine.evalScratch`; answered by `Resp.scratch`. -/
  | evalScratch (text : String)
  /-- `Engine.inputs`; answered by `Resp.inputs`. -/
  | inputs
  /-- Not an `Engine` field: the auto-blueprint extraction (`Ideil.Project.AutoBlueprintCore`),
  sent to a worker started for it alone. Imports `modules` (running their initialisers), reads
  their declarations, with `own` the project's modules (edges and ownership), and writes the
  result to `out`; `compat` adds the research experiment's view. Answered by
  `Resp.autoBlueprint`, or `Resp.error` by a worker that cannot extract. -/
  | autoBlueprint (modules own : Array Lean.Name) (out : System.FilePath) (compat : Bool)
  deriving BEq, Repr, Inhabited, ToJson, FromJson

/-- Semantic tokens flattened to `[line, col, len, kindIdx]*` (a `Token` object per entry is
about five times larger on the wire). -/
structure WireTokens where
  /-- Four numbers per token: line, column, length (codepoints) and the index of its kind in
  `tokenKinds`. -/
  data : Array Nat
  /-- `Tokens.version`. -/
  version : Nat
  /-- `Tokens.coveredThroughLine`. -/
  coveredThroughLine : Nat
  /-- `Tokens.complete`. -/
  complete : Bool
  deriving BEq, Repr, Inhabited, ToJson, FromJson

/-- The token kinds in wire order: a kind's number on the wire is its index here. -/
def tokenKinds : Array TokenKind :=
  #[.keyword, .variable, .property, .function, .sorryLike, .other]

/-- `k`'s number on the wire (its index in `tokenKinds`; `other`'s for a kind not listed). -/
def TokenKind.idx (k : TokenKind) : Nat := (tokenKinds.idxOf? k).getD (tokenKinds.size - 1)

/-- `t` flattened for the wire. -/
def WireTokens.ofTokens (t : Tokens) : WireTokens :=
  { data := t.tokens.foldl (init := Array.mkEmpty (4 * t.tokens.size)) fun a k =>
      a.push k.line |>.push k.col |>.push k.len |>.push (TokenKind.idx k.kind)
    version := t.version, coveredThroughLine := t.coveredThroughLine, complete := t.complete }

/-- The tokens back from the wire; an unknown kind number reads as `other`. -/
def WireTokens.toTokens (w : WireTokens) : Tokens := Id.run do
  let mut ts : Array Token := Array.mkEmpty (w.data.size / 4)
  for i in [0:w.data.size / 4] do
    let b := 4 * i
    ts := ts.push { line := w.data[b]!, col := w.data[b+1]!, len := w.data[b+2]!,
                    kind := tokenKinds.getD w.data[b+3]! .other }
  return { tokens := ts, version := w.version, coveredThroughLine := w.coveredThroughLine,
           complete := w.complete }

/-- The worker's answer to one `Req`: the value the embedded engine's field returned. -/
inductive Resp where
  /-- A mutation or `shutdown` was carried out. -/
  | unit
  /-- `waitIdle`'s answer. -/
  | bool (b : Bool)
  /-- `goalsAt`'s answer. -/
  | goals (g : Option Goals)
  /-- `hoverAt`'s answer. -/
  | hover (h : Option HoverInfo)
  /-- `definitionAt`'s answer. -/
  | locations (ls : Array Location)
  /-- `completionsAt`'s answer. -/
  | completions (c : Option Completions)
  /-- `semanticTokens`' answer, flattened. -/
  | tokens (t : Option WireTokens)
  /-- `symbols`' answer. -/
  | symbols (ss : Array Symbol)
  /-- `referencesAt`'s answer. -/
  | ranges (rs : Array Range)
  /-- `renameAt`'s answer. -/
  | edits (es : Option (Array TextEdit))
  /-- `goalsStructuredAt`'s answer. -/
  | structured (g : Option StructuredGoals)
  /-- `declStatus`' answer. -/
  | declStatus (d : Option DeclStatuses)
  /-- The request threw (the exception's text), or was not a query where one was expected. -/
  | error (message : String)
  /-- `auditDecls`' answer. -/
  | audit (a : Option (Array AuditDecl))
  /-- `kernelCheck`'s answer. -/
  | kernel (o : Option Ideil.Kernel.Route.Outcome)
  /-- `verify`'s answer. -/
  | verdict (v : Option Ideil.Kernel.Verify.Verdict)
  /-- `hoverGoalTerm`'s answer. -/
  | goalHover (h : Option GoalTermHover)
  /-- `codeActionsAt`'s answer. -/
  | codeActions (cas : Array CodeAction)
  /-- `evalScratch`'s answer. -/
  | scratch (ds : Array Diagnostic)
  /-- `inputs`' answer. -/
  | inputs (i : InputsState)
  /-- `Req.autoBlueprint`'s answer: the result is in the request's file; the counts and timings
  (ms) of the extraction. -/
  | autoBlueprint (modules declarations importMs extractMs : Nat)
  deriving BEq, Repr, Inhabited, ToJson, FromJson

/-- A push from the worker, not asked for. `seq` is the number of mutations the worker had
applied when it read the state. -/
inductive Notify where
  /-- Whenever `busy`/`progressLine`/`lastError` (or `seq`) change; polled every 50 ms. -/
  | status (seq : Nat) (s : EngineStatus)
  /-- Whenever the diagnostics (or `seq`) change; at most 10/s while busy. -/
  | diagnostics (seq : Nat) (ds : Array Diagnostic)
  /-- The worker's first line, sent once its engine exists: it is up and responding, with its
  process id. -/
  | hello (pid : Nat)
  deriving BEq, Repr, Inhabited, ToJson, FromJson

/-- Parent → child line. -/
structure ReqMsg where
  /-- The request id, echoed by the answer's `Msg.resp`. -/
  id : Nat
  /-- The request. -/
  req : Req
  deriving BEq, Repr, Inhabited, ToJson, FromJson

/-- Child → parent line. -/
inductive Msg where
  /-- The answer `r` to request `id` (`{"id":n,"resp":…}`). -/
  | resp (id : Nat) (r : Resp)
  /-- A push (`{"notify":…}`). -/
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

/-- One line parsed as JSON and decoded as an `α`. -/
def decodeLine {α : Type} [FromJson α] (s : String) : Except String α := do
  fromJson? (← Json.parse s)

/-! ### Header key (respawn policy) -/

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

private def headerWords : List String :=
  ["module", "prelude", "public", "private", "meta", "import", "all"]

private def isNameChar (c : Char) : Bool :=
  c.isAlphanum || c == '_' || c == '.' || c == '\'' || c == '«' || c == '»' || c == '!' || c == '?'
    || c.val > 127

private partial def importWords (s : List Char) (afterImport : Bool) (acc : Array String) :
    Array String :=
  let (s, nl) := skipWsComments s
  let afterImport := afterImport && !nl
  let w := s.takeWhile isNameChar
  if w.isEmpty then acc else
  let ws := String.ofList w
  let rest := s.drop w.length
  if headerWords.contains ws then
    importWords rest (ws == "import" || (afterImport && ws == "all")) (acc.push ws)
  else if afterImport then importWords rest true (acc.push ws)
  else acc

/-- The header's words (`module`, `public import A.B`, …) with comments and layout dropped:
two texts with the same key import the same modules. Module names are taken from the rest
of each `import` line; the key ends at the first other token. -/
def importKey (text : String) : String :=
  " ".intercalate (importWords text.toList false #[]).toList

end Ideil.Engine.Protocol
