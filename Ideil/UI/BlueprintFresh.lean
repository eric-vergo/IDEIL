/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Blueprint freshness: the reducer's data

What the pure reducer keeps about whether the built blueprint site is up to date. The
fingerprint itself (hashing the sources, the cache file) is `Ideil/Project/BlueprintCache.lean`;
the reducer only asks (`AppJob.blueprintCheck`) and hears a `BlueprintVerdict` back
(`AppMsg.blueprintChecked`), and the engine bridge reports each finished blueprint build
(`BlueprintFinished`: exit code, the pages whose bytes changed). The behaviour is in
`Ideil/UI/RunBlueprintFresh.lean`; this file holds the types and the pure debounce / queue rules
(time injected: the reducer's `nowMs`), so `State` can hold them and the tests can drive them.

## References

* `docs/design/site-server.md`: the freshness design.
-/

namespace Ideil.UI

/-- What a freshness check found (`Project.BlueprintCache.check`). -/
inductive BlueprintVerdict where
  /-- No built site (`<outDir>/index.html` missing). -/
  | missing
  /-- The site was built from the current inputs. `adopted`: there was no record of IDEiL's
  own build, but the site is newer than every input (built outside IDEiL), so it was taken. -/
  | fresh (adopted : Bool)
  /-- Inputs changed since the site was built: the chapter modules affected (`all`: a global
  input changed, or nothing is known about the build), and why in a few words. -/
  | stale (chapters : Array String) (all : Bool) (why : String)
  /-- The check itself failed (no workspace, unreadable files): treated as unknown. -/
  | failed (err : String)
deriving Repr, BEq, Inhabited

/-- Why a check was asked: what its verdict leads to (`RunBlueprintFresh.checkedMsg`). -/
inductive CheckWhy where
  /-- Blueprint: Open (and the other site opens): the site is already being shown; stale →
  a background rebuild. -/
  | opened
  /-- Rebuild on save (debounced) or after a build that had a save queued: stale → rebuild. -/
  | auto
deriving Repr, BEq, Inhabited

/-- Whether the blueprint site shown is up to date (`BlueprintState.freshness`; the status item,
the banner on the blueprint tabs). -/
inductive Freshness where
  /-- No verdict: none yet, the check failed, or no site is built. Shown as "freshness unknown"
  (the status item, a `?` badge, the banner), never as `fresh` is. -/
  | unknown
  /-- The site was built from the current inputs. -/
  | fresh
  /-- Inputs changed since the build: the chapter modules affected. -/
  | stale (chapters : Array String)
  /-- A rebuild runs (the last stale chapters stay in `BpAuto.stale`). -/
  | building
deriving Repr, BEq, Inhabited

/-- A finished blueprint build as the engine bridge saw it (`BlueprintUpdate.finished?`). -/
structure BlueprintFinished where
  /-- Counts the bridge's blueprint runs (the reducer acts once per run). -/
  seq : Nat
  /-- The build's exit code (0: success). -/
  exit : UInt32
  /-- Site pages (relative to the site directory, `Ch/index.html`) whose bytes changed, or that
  were added or removed, between the build's start and its end. -/
  pages : Array String := #[]
  /-- The fingerprint taken at the build's start was recorded as the site's (exit 0). -/
  committed : Bool := false
  /-- No `vbp` ran: Blueprint: Build found the site up to date (the fingerprint matched). -/
  skipped : Bool := false
deriving Repr, BEq, Inhabited

/-- Rebuild-on-save and build-queue bookkeeping (pure). -/
structure BpAuto where
  /-- The `blueprintAutoRebuild` setting (UI config; default on). -/
  enabled : Bool := true
  /-- A save was seen: check (and rebuild when stale) at this `nowMs` (2 s after the last save). -/
  due? : Option Nat := none
  /-- A check was wanted while a build ran: check again when it ends (one queued, never two). -/
  queued : Bool := false
  /-- Rebuild (force) while a build ran: build again when it ends. -/
  queuedForce : Bool := false
  /-- A check is out (its verdict not back yet). -/
  checking : Bool := false
  /-- The last `BlueprintFinished.seq` acted on. -/
  seenSeq : Nat := 0
  /-- The chapters of the last stale verdict (shown while rebuilding). -/
  stale : Array String := #[]
  /-- The last stale verdict affected every chapter. -/
  allStale : Bool := false
  /-- The last rebuild failed with this exit code (the site shown is older than the sources). -/
  failedExit? : Option UInt32 := none
  /-- The current build was started by the freshness rules in the background (no Build panel
  pop-up). -/
  background : Bool := false
  /-- Web tabs reloaded after a build whose scroll position is restored on their next load. -/
  restore : Array Nat := #[]
  /-- The last `.lean` document a `prepare` hint was sent to the blueprint session for (one per
  switch of the active document; a finished build clears it). -/
  preparedPath : String := ""
deriving Repr, BEq, Inhabited

namespace BpAuto

/-- The rebuild-on-save debounce. -/
def debounceMs : Nat := 2000

/-- A save happened at `now` (`relevant`: a file that can feed the blueprint, `.lean` or a Lake
file): the check is (re)scheduled `debounceMs` later. Off: nothing. -/
def noteSave (a : BpAuto) (now : Nat) (relevant : Bool) : BpAuto :=
  if a.enabled && relevant then { a with due? := some (now + debounceMs) } else a

/-- The tick at `now`: `true` when the debounced check fires now. While a build runs (or a check
is out) the due check becomes the queued one (`queued`), run when the build ends. -/
def tick (a : BpAuto) (now : Nat) (building : Bool) : BpAuto × Bool :=
  match a.due? with
  | none => (a, false)
  | some t =>
    if now < t then (a, false)
    else if building || a.checking then ({ a with due? := none, queued := true }, false)
    else ({ a with due? := none, checking := true }, true)

/-- What to do when a build ended. -/
inductive AfterBuild where
  /-- Nothing was queued. -/
  | nothing
  /-- A save came in during the build: check again (and rebuild when stale). -/
  | check
  /-- Rebuild (force) was asked during the build. -/
  | force
deriving Repr, BEq, Inhabited

/-- The build ended (`cancelled`: by Build: Cancel, which also drops the queue). -/
def buildEnded (a : BpAuto) (cancelled : Bool) : BpAuto × AfterBuild :=
  let a' := { a with queued := false, queuedForce := false, background := false }
  if cancelled then (a', .nothing)
  else if a.queuedForce then (a', .force)
  else if a.queued then ({ a' with checking := true }, .check)
  else (a', .nothing)

end BpAuto

/-- The short name of a chapter module (`Chapters.Cayley` → `Cayley`). -/
def chapterShort (m : String) : String := (m.splitOn ".").getLastD m

/-- `Cayley, Main`, at most `n` names then `+k`; `all` when every chapter is affected. -/
def staleLabel (chapters : Array String) (all : Bool) (n : Nat := 2) : String :=
  if all || chapters.isEmpty then "all" else
  let names := chapters.map chapterShort
  let shown := ", ".intercalate (names.extract 0 n).toList
  if names.size > n then s!"{shown} +{names.size - n}" else shown

/-- Why a generated site is out of date (`Ideil.Project.CodeSite.check`), as data: whether such a
site may be served is decided from the constructor (`SiteStale.unserved`), never from its words. -/
inductive SiteStale where
  /-- No cache folder for the project's site. -/
  | noFolder
  /-- No site was generated yet. -/
  | notGenerated
  /-- The site has no record of the generation that wrote it (or one of another format). -/
  | noRecord
  /-- The set of the project's built modules changed. -/
  | modulesChanged
  /-- Modules were built again (`names`: up to three, and how many more). -/
  | rebuilt (names : String)
  /-- The README, the licence or the Lean files changed. -/
  | inputsChanged
  /-- A file the informal statements were read from changed (`file`: its name). -/
  | statementsChanged (file : String)
  /-- Another generator wrote the site (an update of the app, the project's VersoBlueprint
  rebuilt). -/
  | generatorChanged
  /-- The check itself failed (`why`). -/
  | checkFailed (why : String)
deriving Repr, BEq, Inhabited

/-- The words of a stale site's reason, as the message and the banner say them. -/
def SiteStale.text : SiteStale → String
  | .noFolder => "no cache folder"
  | .notGenerated => "not generated yet"
  | .noRecord => "no record of the last generation"
  | .modulesChanged => "the built modules changed"
  | .rebuilt names => s!"rebuilt: {names}"
  | .inputsChanged => "the README, licence or Lean files changed"
  | .statementsChanged file => s!"the informal statements' source changed: {file}"
  | .generatorChanged => "the site generator changed"
  | .checkFailed why => why

/-- Whether a site out of date for this reason is shown only after it is generated again: one
without a record, or one another generator wrote. Such a site's words, marks and colours come from
a generator whose rules for "proved" may not be the current one's (an earlier generator's kernel
replay), so it is not served while the new generation runs; any other stale site is. -/
def SiteStale.unserved : SiteStale → Bool
  | .noRecord | .generatorChanged => true
  | _ => false

/-- Whose rules the marks of a served blueprint site follow, as the site's own record says
(`ofStatsPage`): those of the generator with the two-checker replay, or not known. Read when the
site is served, from the generator's Project Stats page (its `data-bp-schema-version`), never
from a sentence. A generator that writes a false record is not detected: the record is the
generator's own word. -/
inductive SiteMarks where
  /-- The Project Stats page has the schema of the generator with the two-checker replay (7,
  whose replay record names its checkers): a "proved" of the site needs both `con-leche` and
  `con-ron` to accept. -/
  | twoChecker
  /-- Not known (`why`: no Project Stats page, one that states no schema, another schema): the
  site's marks are its generator's own, possibly with one checker or none behind a "proved". -/
  | unknown (why : String)
deriving Repr, BEq, Inhabited

namespace SiteMarks

/-- The schema of the Project Stats page that the generator with the two-checker replay
writes. -/
def twoCheckerSchema : Nat := 7

/-- The value of the first `data-bp-schema-version="N"` attribute of `html`, when it has one. -/
def schemaOf? (html : String) : Option Nat :=
  match html.splitOn "data-bp-schema-version=\"" with
  | _ :: rest :: _ => ((rest.splitOn "\"").headD "").toNat?
  | _ => none

/-- What the Project Stats page `html` (`none`: there is none) says of the site's marks: the
schema of the generator with the two-checker replay, or why not known. -/
def ofStatsPage (html? : Option String) : SiteMarks :=
  match html? with
  | none => .unknown "it has no Project Stats page"
  | some html =>
    match schemaOf? html with
    | none => .unknown "its Project Stats page states no schema"
    | some n =>
      if n == twoCheckerSchema then .twoChecker
      else .unknown s!"its Project Stats page has schema {n}, not the two-checker replay's \
        {twoCheckerSchema}"

/-- The frame line of a web tab on a site with these marks (`none` for `twoChecker`). -/
def note? : SiteMarks → Option String
  | .twoChecker => none
  | .unknown why => some s!"This site's marks come from the project's own generator ({why}); \
      IDEiL has not checked them"

end SiteMarks

end Ideil.UI
