/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Types

/-!
# Document pool

The engines that the editor keeps alive, one for each open document. Each open tab keeps its worker
until the tab is closed. Nothing stops or evicts a worker to save memory. Some actions get to the
engine that already holds the elaborated file. These actions are:

* a change to a different tab
* a jump into a different file of the project, and Back
* a move of the focus between the editor groups.

Thus, nothing is elaborated again.

A pool is plain data: an array of members. Each member is an `Engine` under a key, with the own
state `σ` of the caller next to it. (The editor keeps the project of the document, the text that the
engine holds, and the view state of each document there.) The functions here only decide. The caller
runs the engine calls that they name (`setParked`, `shutdown`) where its threads permit.

## Main definitions

* `Sharing`, `keyFor`: how a member gets its key. There is one member for each document (the own
  supervised engine of IDEiL), or one for each project. The second case is for an engine that
  manages the workers of its files itself, as the server of Lean does.
* `Member`, `Pool`: the members, and their lookup, insertion and removal.
* `Pool.unheld`, `Pool.levelChanges`: the members that no open tab holds now (their engines are shut
  down). Also the members whose parked level must change, because their document became visible or
  stopped being visible.
* `Usage`, `Pool.usage`, `totalMb`: the resident memory of each member (`Engine.memoryMb`) and the
  sum, which the status bar shows.
* `shutdownAll`: shuts down more than one engine at the same time, with a deadline.

## Implementation notes

Keys are absolute paths as strings. Thus, the same file reached through two tabs (one in each editor
group) is one member. The `parked` flag of a member is the level last sent to its engine. Thus, a
level is sent one time for each change, and not on each tick.
-/

namespace Ideil.Engine

/-- How an engine kind enters the pool. -/
inductive Sharing where
  /-- One member per document: IDEiL's own supervised engine, a worker process per file. -/
  | perDocument
  /-- One member for each project: an engine that keeps a worker for each open file itself (the
  server of Lean, lean-beam). The engine is pointed at each of the documents of the project in turn.
  -/
  | perProject
deriving BEq, Repr, Inhabited

/-- The pool key of the document `doc` (absolute) whose Lake workspace is `root?`. This is the
document itself or, for an engine for each project, its workspace root (the document when it is in
no workspace). -/
def keyFor (sharing : Sharing) (doc : System.FilePath) (root? : Option System.FilePath) :
    String :=
  match sharing with
  | .perDocument => doc.toString
  | .perProject => "project:" ++ (root?.getD doc).toString

/-- One kept engine: its key (`keyFor`), the engine, the caller's state, and the level last sent
to it. -/
structure Pool.Member (σ : Type) where
  /-- The pool key (`keyFor`). -/
  key : String
  /-- The engine. -/
  engine : Engine
  /-- The caller's state for this member. -/
  state : σ
  /-- True if the level last sent with `Engine.setParked` is parked (a new engine starts active). -/
  parked : Bool := false

/-- The kept engines, at most one per key. -/
structure Pool (σ : Type) where
  /-- The members, in the order they were added. -/
  members : Array (Pool.Member σ) := #[]

namespace Pool

variable {σ : Type}

/-- The empty pool. -/
instance : Inhabited (Pool σ) := ⟨{}⟩

/-- The member under `key`. -/
def find? (p : Pool σ) (key : String) : Option (Member σ) :=
  p.members.find? (·.key == key)

/-- True if a member is kept under `key`. -/
def contains (p : Pool σ) (key : String) : Bool :=
  p.members.any (·.key == key)

/-- The number of members. -/
def size (p : Pool σ) : Nat := p.members.size

/-- The keys, in the order the members were added. -/
def keys (p : Pool σ) : Array String := p.members.map (·.key)

/-- `p` with `m` added. A member that is already under `m.key` is replaced and returned (the caller
must shut down its engine). -/
def insert (p : Pool σ) (m : Member σ) : Pool σ × Option (Member σ) :=
  match p.members.findIdx? (·.key == m.key) with
  | some i => ({ members := p.members.set! i m }, p.members[i]?)
  | none => ({ members := p.members.push m }, none)

/-- `p` without the member under `key`, and that member (its engine is the caller's to shut
down). -/
def erase (p : Pool σ) (key : String) : Pool σ × Option (Member σ) :=
  ({ members := p.members.filter (·.key != key) }, p.find? key)

/-- `p` with `f` applied to the state of the member under `key` (unchanged when there is none). -/
def modifyState (p : Pool σ) (key : String) (f : σ → σ) : Pool σ :=
  { members := p.members.map fun m => if m.key == key then { m with state := f m.state } else m }

/-- True if one of `docs` (absolute paths) uses the member under `key`.

* A key for each document is one of them.
* A key for each project (`keyFor .perProject`) covers the documents of its root, the root itself
  included. (The key of a loose file is the file.) -/
def covers (key : String) (docs : Array String) : Bool :=
  if key.startsWith "project:" then
    let root := (key.drop 8).toString
    docs.any fun d => d == root || d.startsWith (root ++ "/")
  else docs.contains key

/-- True if one of `docs` uses the member under `key` in pool `p` (`covers`). A document of a nested
project counts only for the innermost member for each project whose root holds it. A Lake project in
a different project (a blueprint folder, examples) has its own member. The server of the outer
project is not kept for it. -/
def coversIn (p : Pool σ) (key : String) (docs : Array String) : Bool :=
  if !key.startsWith "project:" then covers key docs else
  let root := (key.drop 8).toString
  let inner := p.members.filterMap fun m =>
    if m.key.startsWith "project:" && m.key != key then
      let r := (m.key.drop 8).toString
      if r.startsWith (root ++ "/") then some r else none
    else none
  docs.any fun d =>
    (d == root || d.startsWith (root ++ "/")) &&
      !inner.any fun r => d == r || d.startsWith (r ++ "/")

/-- The keys of the members that no open document holds. `held` are the keys of each open tab that
uses an engine (in both editor groups). A member for each project is held while one of the own
documents of its project is held (`coversIn`). The engines of these members are shut down. -/
def unheld (p : Pool σ) (held : Array String) : Array String :=
  (p.members.filter (!p.coversIn ·.key held)).map (·.key)

/-- The members whose level must change. A member that covers one of `visible` (the documents shown
in an editor group, `coversIn`) is made active, and each other member is parked. Each pair is a key
and the level to send. The function leaves out members that are already at their level. -/
def levelChanges (p : Pool σ) (visible : Array String) : Array (String × Bool) :=
  p.members.filterMap fun m =>
    let parked := !p.coversIn m.key visible
    if parked == m.parked then none else some (m.key, parked)

/-- `p` with the member under `key` recorded at level `parked`. -/
def setLevel (p : Pool σ) (key : String) (parked : Bool) : Pool σ :=
  { members := p.members.map fun m => if m.key == key then { m with parked } else m }

end Pool

/-- One member's memory, as the status bar lists it. -/
structure Pool.Usage where
  /-- The member's key (`keyFor`). -/
  key : String
  /-- Its resident memory in MB (`none`: not sampled yet). -/
  mb? : Option Nat
  /-- True if the member is parked. -/
  parked : Bool
deriving BEq, Repr, Inhabited

/-- Each member's memory (`Engine.memoryMb`, the engine's last sample: no process is started
here). -/
def Pool.usage {σ : Type} (p : Pool σ) : IO (Array Pool.Usage) :=
  p.members.mapM fun m => do return { key := m.key, mb? := ← m.engine.memoryMb, parked := m.parked }

/-- The memory of all members (MB), with the sampled members counted. The result is `none` when no
member is sampled yet. -/
def Pool.totalMb (us : Array Pool.Usage) : Option Nat :=
  let known := us.filterMap (·.mb?)
  if known.isEmpty then none else some (known.foldl (· + ·) 0)

/-- Shuts down `engines` at the same time (each `Engine.shutdown` on its own task), and waits until
all are done or `deadlineMs` passed. An engine that throws counts as done. -/
def shutdownAll (engines : Array Engine) (deadlineMs : Nat := 3000) : IO Unit := do
  if engines.isEmpty then return
  let tasks ← engines.mapM fun e =>
    IO.asTask (prio := .dedicated) (try e.shutdown catch _ => pure ())
  let stop := (← IO.monoMsNow) + deadlineMs
  for t in tasks do
    while !(← IO.hasFinished t) && (← IO.monoMsNow) < stop do
      IO.sleep 10

end Ideil.Engine
