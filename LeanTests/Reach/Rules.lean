/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Reach.Graph

/-!
# The rules of the reach gate

What the gate asks of the built environment (`LeanTests/Reach.lean` runs it, `Allow.lean` holds
the lists it is checked against).

A **class** is a set of primitives: constants of the toolchain or of IDEiL through which one kind
of effect happens (a process starts, native code is loaded, compiled modules are imported, text
is elaborated, a constant is evaluated, a file is opened, a folder is listed). For each class the
gate finds every declaration outside the toolchain's library from which a primitive is reachable
along the references the compiler follows, and requires each to be one of:

* a **gate**: a declaration with a parameter of type `Ideil.Rt.Permit`, of any effect, used
  or not (only for the classes that run a folder's code). Nothing is followed beyond a gate:
  whoever calls it must hand it a permit, and a permit comes only from the trust decision or
  from a declaration the `mint` class lists;
* a **listed** declaration (`Entry`), with its kind and reason. A *sealed* kind says the
  declaration is safe to call from anywhere (it runs one of IDEiL's own tools by full path, it
  is a bounded reader), so nothing is followed beyond it: its callers are not examined, and
  that it is safe whatever arguments it is given is a reading of the code, which the
  reason records. A declaration that takes the program or the folder to run in from its caller
  is listed as open instead. An *open* kind (`primitive`, `inner`)
  says only that the declaration itself may refer to the primitive: every declaration that
  refers to it is checked in turn.

So "every start goes through a permit" means exactly this: on every chain of references from a
declaration of IDEiL to a start primitive there is a gate or a sealed declaration, or every
declaration on the chain is listed. It does not mean that every declaration which can lead to
a start is examined: what lies behind a gate or a sealed declaration is not.

## What the gate does not see

* A function value handed on (a field, a closure, a table of handlers): the declaration that
  *mentions* the primitive or the listed function is the one checked, not the one that later
  calls the value. Inside the toolchain, elaborators and attribute handlers are found through
  tables, so the entry points of elaboration are named as primitives of their own (`elab`)
  instead of being found from the evaluator.
* What a gate or a sealed declaration does with its permit or its arguments: that a function
  with a `Permit .git` parameter starts git, and for the folder the permit was asked for, is
  read in its code, not checked here; a function that takes a permit and ignores it is a gate
  all the same.
* The primitives are lists of names and C symbols. A reference to a listed primitive is found
  in any spelling; an effect reached through a constant that is on no list is not found. For
  the makers of a permit the list is: the constructor, `ofInvocation`,
  `installTrustDecision`, the trust mode's override, `unsafeCast`, `sorryAx`, `lcProof`,
  `lcAny`, `lcUnreachable`, and any declaration that returns a permit and is unsafe, opaque,
  bound to C or replaced when compiled.
* Compiled C: see `CObjects.lean`.
-/

open Lean

namespace LeanTests.Reach

/-- The kind of a listed declaration. -/
inductive Kind where
  /-- The binding of a primitive or its plain wrapper; every user is checked. -/
  | primitive
  /-- A step between a primitive and the declarations that use it safely; every user is
  checked. -/
  | inner
  /-- One of IDEiL's own programs or a system tool, the program fixed in the declaration, on
  IDEiL's own files or on a path that is only data to it. Sealed. -/
  | own
  /-- The user's own action on what they chose (their shell, a URL, the bin). Sealed. -/
  | user
  /-- Runs only while IDEiL itself is compiled, never in a shipped program. Sealed. -/
  | build
  /-- Works in the environment of an engine that exists only behind a permit. Sealed. -/
  | engine
  /-- A reader with its bounds (a regular file, opened without blocking, a size cap), or the one
  tree walk. Sealed. -/
  | bounded
  /-- A fixed number of listings or reads, never recursive (checked). Sealed. -/
  | flat
  /-- A walk or read with rules of its own, given in the reason. Sealed. -/
  | ownRules
  /-- An open for writing, or a removal. Sealed. -/
  | write
  /-- Read by the test build only (a test hook). Sealed. -/
  | test
  /-- The entry of a program IDEiL starts behind a permit, or code of a package that IDEiL never
  calls; not called in IDEiL's own processes. Sealed. -/
  | worker
  /-- Refers to the primitive without its effect on a folder's content, as the reason says.
  Sealed. -/
  | noEffect
  /-- One of the engine bridge's own steps that write an engine's record or make the board the
  tabs read, or the sample board of a scene no engine checks, as the reason says. Sealed. -/
  | verdict
deriving BEq, Repr, Inhabited

/-- Whether nothing is followed beyond a declaration of this kind. -/
def Kind.sealed : Kind → Bool
  | .primitive | .inner => false
  | _ => true

/-- A listed declaration: where it is written, its name, its kind and why it may. -/
structure Entry where
  /-- The module that declares it. -/
  module : Name
  /-- Its name as written (a private declaration by its user name). -/
  decl : Name
  /-- Its kind. -/
  kind : Kind
  /-- Why it may refer to the primitive. -/
  why : String

/-- A class of primitives and its list. -/
structure Class where
  /-- The class's name in reports and on the command line. -/
  name : String
  /-- What a declaration that reaches a primitive of the class does, for the report. -/
  what : String
  /-- Primitives by name (absent from every environment checked: the list is stale). -/
  prims : Array Name
  /-- Types whose constructors are primitives. -/
  ctorsOf : Array Name := #[]
  /-- Primitives by the C symbol an `@[extern]` binds: every constant bound to one. -/
  syms : Array String
  /-- Constants of the toolchain that reach a primitive without the class's effect (a write,
  for the read class): nothing is followed beyond them. -/
  cuts : Array Name := #[]
  /-- Whether only references written in IDEiL's own declarations count: nothing is followed
  through the toolchain's library (for a primitive the library itself uses everywhere). -/
  direct : Bool := false
  /-- Whether a declaration with a `Permit` parameter is a gate for this class. -/
  permit : Bool
  /-- The listed declarations. -/
  allow : Array Entry

/-- Whether `ci` takes a `Permit`: one of its parameters has a type headed by
`Ideil.Rt.Permit`. -/
def takesPermit (ci : ConstantInfo) : Bool := Id.run do
  let mut t := ci.type
  while t.isForall do
    if t.bindingDomain!.getAppFn.isConstOf `Ideil.Rt.Permit then return true
    t := t.bindingBody!
  return false

/-- Whether a constant marks its declaration as recursive: the unsafe twin of a `partial def`
or of a recursion by well-founded order, a recursor, `brecOn`, a fixpoint, or a `repeat` loop. -/
def recursionMark (n : Name) : Bool :=
  match n with
  | .str _ s => s == "_unsafe_rec" || s == "brecOn" || s == "rec" || s == "recOn" ||
      s == "below" || n == ``WellFounded.fix || n == ``WellFounded.Nat.fix ||
      (`Lean.Loop).isPrefixOf n
  | _ => false

/-- One finding of a class in one environment, before it is held against the lists. -/
structure Finding where
  /-- The class's name. -/
  cls : String
  /-- The module of the owning declaration. -/
  module : Name
  /-- The owning declaration, by its user name. -/
  decl : Name
  /-- `gate`, `sealed`, `open` (listed with that kind) or `unlisted`. -/
  state : String
  /-- Whether a constant of the declaration carries a `recursionMark`. -/
  recursive : Bool
  /-- One chain of references to a primitive. -/
  path : List Name
deriving Inhabited

/-- The findings of class `c` in `w`: every declaration outside the toolchain from which a
primitive of `c` is reachable without passing a gate, a sealed declaration or a cut, once per
declaration; a gate or sealed declaration that refers to a reaching constant is among them. Also
the primitives of `c.prims` that `w` does not hold. -/
def findings (w : World) (users : Std.HashMap Name (Array Name)) (own : Std.HashMap Name Name)
    (c : Class) : Array Finding × Array Name := Id.run do
  let key := fun (n : Name) =>
    let o := own.getD n n
    (w.moduleOf o, (privateToUserName o).eraseMacroScopes)
  let listed : Std.HashMap (Name × Name) Kind :=
    c.allow.foldl (fun m e => m.insert (e.module, e.decl) e.kind) {}
  let mut prims := c.prims.filter w.env.contains
  for t in c.ctorsOf do
    if let some (.inductInfo v) := w.env.find? t then prims := prims ++ v.ctors.toArray
  for (n, _) in w.env.constants.map₁ do
    if let some s := w.externOf n then
      if c.syms.contains s then prims := prims.push n
  let isPrim : Std.HashSet Name := prims.foldl (·.insert ·) {}
  let cuts : Std.HashSet Name := c.cuts.foldl (·.insert ·) {}
  let stateOf := fun (n : Name) =>
    if !w.isSubject n then "" else
    match listed[key n]? with
    | some k => if k.sealed then "sealed" else "open"
    | none =>
      -- a helper written inside a gate (a matcher, an `unsafe` block) is part of the gate
      if c.permit && ((w.env.find? n).any takesPermit ||
          (w.env.find? (own.getD n n)).any takesPermit) then "gate" else "unlisted"
  let barrier := fun (n : Name) =>
    cuts.contains n || (c.direct && !w.isSubject n) ||
      (!isPrim.contains n && (stateOf n == "sealed" || stateOf n == "gate"))
  let via := World.reach users prims barrier
  -- the recursion marks, per owning declaration
  let mut marked : Std.HashSet (Name × Name) := {}
  for (n, ci) in w.env.constants.map₁ do
    if w.isSubject n then
      let partialDef := ci matches .opaqueInfo _ && w.implBy.contains n
      if partialDef || (w.uses ci).any recursionMark then marked := marked.insert (key n)
  let mut seen : Std.HashMap (Name × Name) Finding := {}
  for (n, _) in via do
    unless w.isSubject n do continue
    let k := key n
    let st := stateOf n
    -- a declaration is reported once; of its constants the least permissive state wins
    let rank := fun (s : String) => if s == "unlisted" then 3 else if s == "open" then 2 else
      if s == "sealed" then 1 else 0
    let better : Bool := match seen[k]? with
      | some f => decide (rank st > rank f.state)
      | none => true
    if better then
      seen := seen.insert k { cls := c.name, module := k.1, decl := k.2, state := st,
                              recursive := marked.contains k, path := World.pathOf via n }
  return (seen.toArray.map (·.2), c.prims.filter (!w.env.contains ·))

end LeanTests.Reach
