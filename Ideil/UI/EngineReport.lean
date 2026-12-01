/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.HashMap

/-!
# What the engine reports about the active document

The status bar's engine and check items say in words what the engine side knows; the same facts
as data: `EngineRun` (is the document's worker checking, idle, stopped, or is there none) and
`CheckRun` (the verified re-check after a save, by con-leche). The engine bridge sends each with its
label (`EngineUpdate.engineRun`, `checkRun`), so the tabs' check state (`TabCheck`) and the status
bar's item colours read the data and never the label's text: one source for both.

`DocVerdict` is the two items of one document, each with the generation of the text it was said
of. It is never kept with a tab: `Board` is what the engines of the open documents say now, as the
engine bridge last published it, one row per tab under the path the tab names its file by and for
the tab that handed its engine the text (`Board.Row.uid`). A tab's marks are derived from its row
at the moment they are drawn (`Board.find?`, `State.verdictOf`); a tab that has another path, is
another tab, or holds another text than the row names has no verdict.
-/

namespace Ideil.UI

/-- What the active document's engine is doing. -/
inductive EngineRun where
  /-- No engine checks the file (the engine is off; not a Lean file; untitled; no toolchain). -/
  | none
  /-- The folder is in restricted mode: nothing is checked until it is trusted. -/
  | restricted
  /-- The file is being elaborated (or its engine starts, or what it shows is from before a
  restart until the worker is idle again). -/
  | busy
  /-- The engine that runs stated that it finished checking the text version the report names
  (`EngineUpdate.gen`), against build products it confirmed are the ones on disk (or does not
  track: the external engine). Never inferred from an engine that is merely not busy. -/
  | ready
  /-- The worker stopped or failed: the file is not checked until the engine restarts. -/
  | stopped
  /-- No statement of a running engine stands behind the document now (`why`: a build product it
  imported changed, its project's toolchain or lakefile changed, its engine does not state a
  finished check or began another run, its second check had not ended when its tab was hidden, no
  engine is kept for it, the engine holds another tab's text of the same file): the file is
  checked again when its tab is shown. -/
  | unconfirmed (why : String)
  /-- An engine is kept for the file and holds a text of it that it has made no statement of:
  the text was handed to it while its tab was not the shown one (a reload from the disk, Replace
  in Files). Not checked in this version until its tab is shown. Never the shown document's. -/
  | unread
  /-- The engine finished this text, against inputs it confirmed, while its tab was the followed
  one, and its tab is not the followed one now: nothing confirms it at this moment. Said of every
  tab but the followed one whose engine still holds that statement (`EngineBridge.publish`), and
  what `State.verdictOf` makes of a `ready` read for any tab but the followed one. Never a positive
  state: the rule of the tick starts from `ready`, which only the followed tab can have. -/
  | seen
  /-- The engine finished the text version the report names, but Lake gave no answer for the file
  (`why`: its lookup took too long, was stopped, failed, or reported imports that are not built),
  so the file was elaborated without the options the project sets for it, and possibly against
  other build products than Lake would name. What the engine found is shown, and none of it is
  the project's verdict: never a positive state. -/
  | noProject (why : String)
deriving Repr, BEq, Inhabited

/-- Why the re-check does not judge an item of a file (the engine's `UnjudgedKind`). -/
inductive UnjudgedKind where
  /-- An `unsafe` declaration: never in the export. -/
  | unsafeDecl
  /-- A `partial` definition: its body (the compiler's helper) is not in the export. -/
  | partialImpl
  /-- An `example`: it adds no constant, so nothing of it is in the export. -/
  | exampleCmd
  /-- A declaration whose constant did not stay in the environment: not in the export. -/
  | discardedDecl
  /-- A command of which Lean kept no record of what it elaborated. -/
  | unseenCmd
deriving Repr, BEq, Inhabited

/-- An item of a file the re-check does not judge (the engine's `Unjudged`). -/
structure UnjudgedItem where
  /-- Why it is not judged. -/
  kind : UnjudgedKind
  /-- The declaration's name as written (`example` for an example). -/
  name : String
  /-- 0-based line. -/
  line : Nat
deriving Repr, BEq, Inhabited

namespace UnjudgedKind

/-- What the gutter's press says of a declaration with such an item: none of the words "accepted",
"verified" or "proved", and only what is exactly true (with `set_option debug.skipKernelTC` not
even Lean's kernel sees a declaration). -/
def words : UnjudgedKind → String
  | .unsafeDecl => "an `unsafe` declaration is not in the export"
  | .partialImpl => "a `partial` definition's body is not in the export"
  | .exampleCmd => "an `example` is not in the export"
  | .discardedDecl => "a declaration whose constant was not kept is not in the export"
  | .unseenCmd => "Lean kept no record of what this command elaborated"

end UnjudgedKind

/-- How an item is named in the tab's words: `` `unsafe` ug (line 2) ``, `` an `example` (line
4) `` (lines 1-based). -/
def UnjudgedItem.text (u : UnjudgedItem) : String :=
  match u.kind with
  | .unsafeDecl => s!"`unsafe` {u.name} (line {u.line + 1})"
  | .partialImpl => s!"`partial` {u.name} (line {u.line + 1})"
  | .exampleCmd => s!"an `example` (line {u.line + 1})"
  | .discardedDecl =>
    if u.name.isEmpty then s!"a declaration whose constant was not kept (line {u.line + 1})"
    else s!"{u.name}, whose constant was not kept (line {u.line + 1})"
  | .unseenCmd => s!"a command with no record of what it elaborated (line {u.line + 1})"

/-- The verified re-check of the saved file (an export of the file's constants with everything
they use, checked by con-leche in a process of its own). -/
inductive CheckRun where
  /-- None asked for yet (`check: -`). -/
  | none
  /-- Switched off. -/
  | off
  /-- Asked for, waiting for the engine to be idle. -/
  | pending
  /-- Running. -/
  | running
  /-- The checker accepted every declaration, and the file holds nothing it does not judge. -/
  | accepted
  /-- The checker accepted every declaration it was given (`decls` of the file's declarations in
  full), and the file holds `items` it does not judge (`unsafe` declarations, `partial` bodies,
  `example`s): an acceptance of the judged part only, never the file's tick. -/
  | acceptedExcept (decls : Nat) (items : Array UnjudgedItem)
  /-- The checker declined to check (`why`: a `sorry`, an unsupported axiom). -/
  | declined (why : String)
  /-- The checker rejected the file (`why`). -/
  | rejected (why : String)
  /-- The check ended without a verdict (`why`: an error, a timeout). -/
  | failed (why : String)
  /-- con-leche gave no answer (exit 3: `why`, a usage or parse error, or its fuel ran out on a
  proof Lean's kernel accepted). Never a rejection, never an acceptance. -/
  | noAnswer (why : String)
  /-- No checker for this engine or toolchain (`why`). -/
  | unavailable (why : String)
deriving Repr, BEq, Inhabited

namespace CheckRun

/-- Whether the re-check's verdict is still to come. -/
def isPending : CheckRun → Bool
  | .pending | .running => true
  | _ => false

/-- Whether it is the re-check's verdict on one version of the text (accepted, declined, rejected,
failed, no answer), as against a state of the item (none asked for, switched off, waiting,
running, no checker). -/
def isVerdict : CheckRun → Bool
  | .accepted | .acceptedExcept .. | .declined _ | .rejected _ | .failed _ | .noAnswer _ => true
  | _ => false

/-- When the verified re-check runs, for the reasons a mark gives: after every save, and once
after the file is opened or its engine starts again when it has no errors; each time with its tab
shown and its engine at rest. -/
def recheckWhen : String :=
  "the re-check runs after a save, and after an open or an engine restart when the file has no \
    errors, with its tab shown"

/-- When the verified re-check runs again for a text it has a verdict of another version of. -/
def recheckAgain : String := "it runs again after a save or an engine restart"

/-- Why the re-check gave no acceptance although nothing went wrong (none asked for yet, switched
off, no checker on this route), if so: the file is then elaborated but not re-checked. -/
def notRun? : CheckRun → Option String
  | .none => some s!"not re-checked yet ({recheckWhen})"
  | .off => some "the re-check is switched off"
  | .unavailable why => some s!"no second checker on this route ({why})"
  | _ => Option.none

/-- The reason the re-check qualifies a clean file (declined, failed, no answer), if it does. -/
def qualifier? : CheckRun → Option String
  | .declined why => some s!"the verified re-check declined: {why}"
  | .failed why => some s!"the verified re-check ended without a verdict: {why}"
  | .noAnswer why => some s!"con-leche gave no answer: {why}"
  | _ => Option.none

end CheckRun

/-- What an engine says of one document's check: its engine and re-check items. Each item
carries the `EditorDoc.editGen` of the text it was said of: an item whose generation is not the
tab's present one describes another version of its text. The engine bridge keeps one beside each
engine for each document the engine holds and publishes them as the `Board`; a tab has the
verdict of its row and keeps none of its own. -/
structure DocVerdict where
  /-- The engine item (`EngineRun`) and the text generation it was reported at. -/
  engine : Option (EngineRun × Nat) := none
  /-- The re-check item (`CheckRun`) and the text generation it was reported at. -/
  check : Option (CheckRun × Nat) := none
  /-- The engine run the engine item was reported in (`EngineUpdate.run`: a number the bridge
  moves with every operation on the document's engine and every replaced worker). Declaration
  statuses count as current only when they name this same run (`UIDeclStatuses.run?`). -/
  run : Option Nat := none
  /-- The run in which the engine first stated a finished check of the tab's text that the bridge
  confirmed (`EngineRun.ready`) since the tab was last shown, its engine began another run, or what
  the engine said was taken back (`record`); `none` until then. While the engine checks the text
  again after an edit, a mark beside a declaration whose statuses were asked for in this run or a
  later one is the word of an engine that confirmed this visit (`confirmsStatuses`). Never set for
  a tab that is not the followed one (`notFollowed`). -/
  confirmed : Option Nat := none
deriving Repr, BEq, Inhabited

namespace DocVerdict

/-- `v` with the items of an engine report recorded: each item the report carries replaces the
one kept, at the text generation the report names (`gen?`, the generation of the text the engine
holds). An item that asserts something of one version of the text (`EngineRun.ready`, a
re-check's verdict) is recorded only with the generation the report names: without one it is
dropped, never stamped with whatever the document's text is by now (`fallback`, used for the
items that assert nothing of a version: busy, stopped, pending, switched off). With an engine item
the run it was reported in is recorded too (`run?`). The first `ready` of a known generation sets
the run of the confirmation (`confirmed`); `busy` keeps it (the engine checks an edit, or nothing
was reported); every other engine item clears it (the engine stopped, is not confirmed, is refused
by trust, is missing, or finished without the project's settings). -/
def record (v : DocVerdict) (gen? : Option Nat) (fallback : Nat) (e? : Option EngineRun)
    (c? : Option CheckRun) (run? : Option Nat := none) : DocVerdict :=
  let at_ {α : Type} (versioned : α → Bool) (x? : Option α) (old : Option (α × Nat)) :
      Option (α × Nat) :=
    match x?, gen? with
    | some x, some g => some (x, g)
    | some x, none => if versioned x then old else some (x, fallback)
    | none, _ => old
  { engine := at_ (· == .ready) e? v.engine
    check := at_ CheckRun.isVerdict c? v.check
    -- the run of the engine item: an item reported without one is of no known run
    run := if e?.isSome then run? else v.run
    confirmed := match e?, gen? with
      | some .ready, some _ => v.confirmed <|> run?
      | some .ready, none | some .busy, _ | none, _ => v.confirmed
      | some _, _ => none }

/-- Whether the engine item says that a running engine finished the text at generation `gen`,
against inputs it confirmed and with its project's settings (`EngineRun.ready`, reported for that
generation). Every positive statement about a document starts from this, and `ready` is read
only of the followed tab (`State.verdictOf`), so no other tab has a positive mark. -/
def finishedAt (v : DocVerdict) (gen : Nat) : Bool := v.engine == some (.ready, gen)

/-- Whether the re-check item `c?` is an acceptance of the text at generation `gen`, of a saved
buffer (`dirty`: it has unsaved changes). The item is one value: while a re-check is asked for or
runs it reads `pending` or `running`, so an acceptance here is one that no re-check of this text
is pending or in flight behind. -/
def checkAccepts (c? : Option (CheckRun × Nat)) (gen : Nat) (dirty : Bool) : Bool :=
  !dirty && c? == some (.accepted, gen)

/-- Whether the re-check item `c?` is an acceptance of what the re-check judged of the text at
generation `gen`, of a saved buffer: `checkAccepts`, or an acceptance of a file that holds items
the re-check does not judge (`CheckRun.acceptedExcept`). -/
def judgedAccepts (c? : Option (CheckRun × Nat)) (gen : Nat) (dirty : Bool) : Bool :=
  !dirty && match c? with
    | some (.accepted, g) | some (.acceptedExcept .., g) => g == gen
    | _ => false

/-- **The rule of the tick.** A second checker's acceptance may be shown for a document whose
text is at generation `gen` (`dirty`: it has unsaved changes) exactly when the engine item says a
running engine finished that generation against confirmed inputs and with the project's settings
(`finishedAt`), the buffer is saved, and the re-check item is `accepted` for that same generation
(`checkAccepts`), an acceptance of a file that holds nothing the re-check does not judge. The tab's
double tick, the status bar's `✓` and the words of the hovers that quote them read this one
function; the tick beside a declaration reads its weaker form for the judged part
(`judgedAccepted`), which holds whenever this does. -/
def recheckAccepted (v : DocVerdict) (gen : Nat) (dirty : Bool) : Bool :=
  v.finishedAt gen && checkAccepts v.check gen dirty

/-- **The rule of the judged part.** As the rule of the tick (`recheckAccepted`), with an
acceptance of what the re-check judged (`judgedAccepts`) in place of the whole file's: the tick
beside a declaration every constant of which was judged reads this, and so do the words and the
bar's counts of a file whose other items were not judged. Implied by `recheckAccepted`. -/
def judgedAccepted (v : DocVerdict) (gen : Nat) (dirty : Bool) : Bool :=
  v.finishedAt gen && judgedAccepts v.check gen dirty

/-- Whether declaration statuses asked for in engine run `run?` are the word of an engine that
confirmed the tab's present visit: the run of that confirmation is known and the statuses are of
it or of a later run of the same visit. The run is `confirmed`; a verdict whose engine item is
`ready` and that names none (one made by hand, as the Color Theme tab's sample) is confirmed in the
run of that item. Statuses of an earlier visit, of a run before a restart, or of an engine that has
confirmed nothing since the tab was shown are not. -/
def confirmsStatuses (v : DocVerdict) (run? : Option Nat) : Bool :=
  let at? := v.confirmed <|> match v.engine with
    | some (.ready, _) => v.run
    | _ => none
  match at?, run? with
  | some r, some q => r ≤ q
  | _, _ => false

/-- `v` as it reads for a tab that is not the followed one: an engine item `ready` is `seen`
(checked when its tab was last the followed one; not confirmed now), and no confirmation of a
visit stands (`confirmed`). Everything else as it is. -/
def notFollowed (v : DocVerdict) : DocVerdict :=
  let v := { v with confirmed := none }
  match v.engine with
  | some (.ready, n) => { v with engine := some (.seen, n) }
  | _ => v

end DocVerdict

/-- What the engines say of the open documents, as the engine bridge last published it: the
bridge builds it from the records it keeps beside each engine, never from what a tab showed
before, and the reducer replaces the board it holds as a whole (`EngineUpdate.board`). The only
values of this type are the empty board and what `Board.ofRows` makes of the bridge's rows. -/
structure Board where
  private mk ::
  /-- The rows, by the path a tab names its file by (`Document.path` as a string). -/
  private rows : Std.HashMap String (Nat × DocVerdict) := {}
deriving Inhabited

namespace Board

/-- One row of a board: what an engine says of the file a tab names by `path`. -/
structure Row where
  /-- The path the tab names its file by. -/
  path : String
  /-- The tab the statement is of (`EditorDoc.uid`): the one whose text the engine was handed.
  Another tab of the same path (closed and opened again) or of the same file under another name
  is not it. -/
  uid : Nat
  /-- What the engine says: its items, each with the generation of that tab's text it is of. -/
  verdict : DocVerdict
deriving Repr, BEq, Inhabited

/-- The board with no row: nothing is said of any document. -/
def empty : Board := ⟨{}⟩

/-- The board of `rows` (a later row of a path replaces an earlier one). The engine bridge's
publishing step is its one caller in the product (`LeanTests/Reach` holds the list). -/
def ofRows (rows : Array Row) : Board :=
  ⟨rows.foldl (init := {}) fun m r => m.insert r.path (r.uid, r.verdict)⟩

/-- What the board says of the tab `uid` whose file is named `path`: its row's verdict when the
row is of that same tab; `none` when the path has no row, the row is of another tab, or the tab
has no identity yet (`uid = 0`). One hash of the path. -/
def find? (b : Board) (path : String) (uid : Nat) : Option DocVerdict :=
  match b.rows[path]? with
  | some (u, v) => if u == uid && uid != 0 then some v else none
  | none => none

/-- The rows of the board, in no order. -/
def toRows (b : Board) : Array Row :=
  b.rows.fold (init := #[]) fun acc path (uid, verdict) => acc.push { path, uid, verdict }

end Board

end Ideil.UI
