/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Types

/-!
# Document pool

The engines the editor keeps alive, one per open document: every open tab keeps its worker until
the tab is closed, and nothing stops or evicts a worker to save memory. A switch to another tab,
a jump into another file of the project and Back, or focus moving between the editor groups reach
the engine that already holds the elaborated file, so nothing is elaborated again.

A pool is plain data: an array of members, each an `Engine` under a key with the caller's own
state `σ` beside it (the editor keeps the document's project, the text the engine holds and the
per-document view state there). The functions here only decide; the caller runs the engine calls
they name (`setParked`, `shutdown`) where its threading allows.

## Main definitions

* `Sharing`, `keyFor`: how a member is keyed: one per document (IDEiL's own supervised engine), or
  one per project (an engine that manages its files' workers itself, as Lean's server does).
* `Member`, `Pool`: the members and their lookup, insertion and removal.
* `Pool.unheld`, `Pool.levelChanges`: the members no open tab holds any more (their engines are
  shut down), and the members whose parked level must change because their document became
  visible or stopped being visible.
* `Usage`, `Pool.usage`, `totalMb`: each member's resident memory (`Engine.memoryMb`) and the sum,
  which the status bar shows.
* `shutdownAll`: shuts several engines down side by side, bounded by a deadline.

## Implementation notes

Keys are absolute paths as strings: the same file reached through two tabs (one in each editor
group) is one member. A member's `parked` flag is the level last sent to its engine, so a level
is sent once per change and not on every tick.
-/

namespace Ideil.Engine

/-- How an engine kind enters the pool. -/
inductive Sharing where
  /-- One member per document: IDEiL's own supervised engine, a worker process per file. -/
  | perDocument
  /-- One member per project: an engine that keeps a worker per open file itself (Lean's server,
  lean-beam), re-pointed at each of the project's documents in turn. -/
  | perProject
deriving BEq, Repr, Inhabited

/-- The pool key of document `doc` (absolute) whose Lake workspace is `root?`: the document itself,
or for a per-project engine its workspace root (the document when it is in no workspace). -/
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
  /-- The level last sent with `Engine.setParked` (a new engine starts active). -/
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

/-- Whether a member is kept under `key`. -/
def contains (p : Pool σ) (key : String) : Bool :=
  p.members.any (·.key == key)

/-- The number of members. -/
def size (p : Pool σ) : Nat := p.members.size

/-- The keys, in the order the members were added. -/
def keys (p : Pool σ) : Array String := p.members.map (·.key)

/-- `p` with `m` added; a member already under `m.key` is replaced and returned (its engine is the
caller's to shut down). -/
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

/-- Whether one of `docs` (absolute paths) uses the member under `key`: a per-document key is one
of them; a per-project key (`keyFor .perProject`) covers its root's documents, the root itself
included (a loose file's key is the file). -/
def covers (key : String) (docs : Array String) : Bool :=
  if key.startsWith "project:" then
    let root := (key.drop 8).toString
    docs.any fun d => d == root || d.startsWith (root ++ "/")
  else docs.contains key

/-- Whether one of `docs` uses the member under `key` in pool `p` (`covers`), a document of a
nested project counting only for the innermost per-project member whose root holds it: a Lake
project inside another one (a blueprint folder, examples) has a member of its own, and the outer
project's server is not kept for it. -/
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

/-- The keys of the members that no open document holds: `held` are the keys of every open tab
that would use an engine (both editor groups), and a per-project member is held while one of its
project's own documents is (`coversIn`). Their engines are shut down. -/
def unheld (p : Pool σ) (held : Array String) : Array String :=
  (p.members.filter (!p.coversIn ·.key held)).map (·.key)

/-- The members whose level must change: a member that covers one of `visible` (the documents
shown in an editor group; `coversIn`) is made active, every other one is parked. Each pair is a key
and the level to send; members already at their level are left out. -/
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
  /-- Whether it is parked. -/
  parked : Bool
deriving BEq, Repr, Inhabited

/-- Each member's memory (`Engine.memoryMb`, the engine's last sample: no process is started
here). -/
def Pool.usage {σ : Type} (p : Pool σ) : IO (Array Pool.Usage) :=
  p.members.mapM fun m => do return { key := m.key, mb? := ← m.engine.memoryMb, parked := m.parked }

/-- The memory of all members (MB), counting the sampled ones; `none` when none is sampled yet. -/
def Pool.totalMb (us : Array Pool.Usage) : Option Nat :=
  let known := us.filterMap (·.mb?)
  if known.isEmpty then none else some (known.foldl (· + ·) 0)

/-- Shuts `engines` down side by side (each `Engine.shutdown` on its own task) and waits until all
are done or `deadlineMs` has passed; an engine that throws counts as done. -/
def shutdownAll (engines : Array Engine) (deadlineMs : Nat := 3000) : IO Unit := do
  if engines.isEmpty then return
  let tasks ← engines.mapM fun e =>
    IO.asTask (prio := .dedicated) (try e.shutdown catch _ => pure ())
  let stop := (← IO.monoMsNow) + deadlineMs
  for t in tasks do
    while !(← IO.hasFinished t) && (← IO.monoMsNow) < stop do
      IO.sleep 10

end Ideil.Engine
