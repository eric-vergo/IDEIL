/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.LineDiff
import Ideil.Engine.Types
import Ideil.Project.ConfigDir
import Ideil.Project.Workspace
import Ideil.UI.EngineReport

/-!
# What an engine says of the documents it holds

The engine-side record of every verdict: a `Guard` travels with each engine the bridge uses and
holds, per document the engine has open, the one statement the bridge last made of it (`Said`: for
which tab, which generation of its text and which lines, in which run of the engine, of which
finished version). Nothing else in the editor keeps a verdict: the tabs' marks are derived from
these records each time the bridge publishes them (`EngineBridge.publish`), and a record that is
gone is a mark that is gone.

**The record cannot outlive what it is about.** The bridge never holds an engine without its
guard: `Guard.wrap` returns the engine with every operation that changes what it holds going
through the guard first. `openDoc`, `update`, `restart`, `closeDoc` and `shutdown` drop the
statements of the documents they touch before the engine sees the call, and move the guard's
serial number; `Guard.say` records a statement only for the document the engine is pointed at and
only when the serial is still the one the bridge read before it looked at the engine's status. So
a statement on record is always of the text the engine holds now, whoever handed it over, and of
an engine that was not shut down. That the engine still runs, and runs the same process, is read
from the engine itself when the record is published (`EngineBridge.liveVerdict`).

The fields of `Guard` are private to this module: its functions are the only writers.

## Main definitions

* `Said`: one statement.
* `Guard`, `Guard.wrap`: the record and the engine wrapped with it.
* `Guard.say`, `Guard.qualify`: the two ways the bridge writes a statement (its status step; an
  answer that the inputs or the project's settings changed).
* `Guard.saidOf`, `Guard.claims`, `Guard.serialOf`, `Guard.tokenOf`: the readers.
* `docIdentity`: the identity of a document, computed from the disk when it is asked for.
-/

namespace Ideil.UI

namespace EngineBridge

/-- The identity of the document at `path`, read from the disk now: its absolute path with every
symbolic link resolved (`ConfigDir.canonicalPath`; for a file that does not exist, its nearest
existing folder's real path followed by the rest), so `/tmp/p` and `/private/tmp/p`, a path
through a linked folder and the two letter cases of a name on a volume that ignores case are one
document. Never kept beyond the moment it is used for, except by `Shared.keys`, which is
refreshed on every round the tabs are held against the engines. -/
def docIdentity (path : System.FilePath) : IO String := do
  Project.ConfigDir.canonicalPath (← Project.absolutize path)

/-- One statement of an engine about one document it holds. -/
structure Said where
  /-- The tab whose text the engine was handed (`EditorDoc.uid`). -/
  uid : Nat
  /-- The engine, kernel and re-check items, each with the generation of that tab's text. -/
  verdict : DocVerdict
  /-- The engine's own run number when this was said (`Engine.EngineStatus.run`): a statement
  of a process the engine has since replaced is none. -/
  run : Nat
  /-- The version the engine stated as finished when this was said
  (`Engine.EngineStatus.finished`; `none` for a statement that claims no finished check). -/
  version : Option Nat
  /-- The lines of the text the engine was handed (the tab's own array at the hand-over,
  `Local.sentLines`): the statement is of exactly this text, and of a tab only while its lines
  are these (`Ideil.Core.sameLines`: the same object, or equal). -/
  lines : Array String
deriving Inhabited

/-- Whether two statements say the same of the same text: the lines compared as objects first
(`Ideil.Core.sameLines`), so the statement made again on every poll costs one pointer
comparison. -/
def Said.same (a b : Said) : Bool :=
  a.uid == b.uid && a.verdict == b.verdict && a.run == b.run && a.version == b.version &&
    Ideil.Core.sameLines a.lines b.lines

/-- The record that travels with one engine (`Guard.wrap`). -/
structure Guard where
  private mk ::
  /-- Moved by every operation that changes what the engine holds. -/
  private serial : Nat
  /-- The identity (`docIdentity`) of the document the engine is pointed at. -/
  private current : Option String
  /-- The statements, by document identity. -/
  private said : Array (String × Said)
  /-- The engine was shut down. -/
  private gone : Bool
  /-- The engine holds one document at a time (an `openDoc` replaces it): a hand-over of any
  document drops every statement. -/
  private single : Bool
  /-- What the engine was created for, as one number (the project's settings, `settingsToken`):
  compared with the present one on every round of questions about the inputs. -/
  private token : UInt64
  /-- The version counter of all the bridge's records (`Shared.rev`): moved with every change of
  this one, so what was built from the records is known to be out of date. -/
  private rev : IO.Ref Nat

namespace Guard

private def touch (g : IO.Ref Guard) (f : Guard → Guard) : IO Unit := do
  let rev ← g.modifyGet fun x => let y := f x; (y.rev, { y with serial := y.serial + 1 })
  rev.modify (· + 1)

/-- Engine `e` with its record: every `openDoc`, `update`, `restart`, `closeDoc` and `shutdown`
of the engine returned first drops the statements of the documents it touches (all of them for
an engine that holds one document at a time, `single`) and moves the serial number, then calls
`e`. `token`: what the engine was created for (`tokenOf`); `rev`: the bridge's version counter;
`holding`: the document `e` already has open, for an engine taken over with it. The bridge uses
the returned engine and never `e`. -/
def wrap (single : Bool) (rev : IO.Ref Nat) (token : UInt64) (e : Engine.Engine)
    (holding : Option System.FilePath := none) : IO (Engine.Engine × IO.Ref Guard) := do
  let current ← holding.mapM docIdentity
  let g ← IO.mkRef ({ serial := 0, current, said := #[], gone := false, single, token, rev } :
    Guard)
  let drop (x : Guard) (k? : Option String) : Array (String × Said) :=
    if x.single then #[] else x.said.filter (some ·.1 != k?)
  let eng : Engine.Engine := { e with
    openDoc := fun p t => do
      let k ← docIdentity p
      touch g fun x => { x with current := some k, said := drop x (some k) }
      e.openDoc p t
    update := fun v t => do
      touch g fun x => { x with said := drop x x.current }
      e.update v t
    restart := do
      touch g fun x => { x with said := #[] }
      e.restart
    closeDoc := fun p => do
      let k ← docIdentity p
      touch g fun x =>
        { x with said := x.said.filter (·.1 != k),
                 current := if x.current == some k then none else x.current }
      e.closeDoc p
    shutdown := do
      touch g fun x => { x with said := #[], gone := true, current := none }
      e.shutdown }
  return (eng, g)

/-- The serial number now: read before the engine's status, and handed to `say`. -/
def serialOf (g : IO.Ref Guard) : IO Nat := return (← g.get).serial

/-- What the engine was created for (`wrap`). -/
def tokenOf (g : IO.Ref Guard) : IO UInt64 := return (← g.get).token

/-- Records `sd` as what the engine says of document `key` (its identity now, `docIdentity`).
Refused, and nothing changes, when the engine was shut down, is pointed at another document
(a link on the tab's path was given another target since the engine opened it), or was handed
something since `serial` was read. Whether it is on record afterwards. -/
def say (g : IO.Ref Guard) (key : String) (serial : Nat) (sd : Said) : IO Bool := do
  let (ok, changed, rev) ← g.modifyGet fun x =>
    if x.gone || x.serial != serial || x.current != some key then ((false, false, x.rev), x)
    else if x.said.any (fun (k, o) => k == key && o.same sd) then ((true, false, x.rev), x)
    else ((true, true, x.rev), { x with said := (x.said.filter (·.1 != key)).push (key, sd) })
  if changed then rev.modify (· + 1)
  return ok

/-- Every statement of the engine (of document `key?` alone when given) that claims something of
a check now says `unconfirmed why` in its engine item, at the generation it named: an answer that
the inputs or the project's settings behind it changed. -/
def qualify (g : IO.Ref Guard) (why : String) (key? : Option String := none) : IO Unit := do
  let rev ← g.modifyGet fun x =>
    (x.rev, { x with said := x.said.map fun (k, sd) =>
      if (key?.any (· != k)) then (k, sd) else
      match sd.verdict.engine with
      | some (.ready, n) | some (.busy, n) | some (.noProject _, n) =>
        (k, { sd with verdict := { sd.verdict with engine := some (.unconfirmed why, n) } })
      | _ => (k, sd) })
  rev.modify (· + 1)

/-- What the engine says of document `key`, if anything. -/
def saidOf (g : IO.Ref Guard) (key : String) : IO (Option Said) :=
  return ((← g.get).said.find? (·.1 == key)).map (·.2)

/-- Whether a statement of the engine claims a finished check (`ready`, or finished without the
project's settings): what a question about its inputs can confirm or take back. -/
def claims (g : IO.Ref Guard) : IO Bool :=
  return (← g.get).said.any fun (_, sd) =>
    match sd.verdict.engine with
    | some (.ready, _) | some (.noProject _, _) => true
    | _ => false

/-- Whether the engine is pointed at document `key`. -/
def pointsAt (g : IO.Ref Guard) (key : String) : IO Bool :=
  return (← g.get).current == some key

end Guard

end EngineBridge

end Ideil.UI
