/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.External
import Ideil.Engine.Embedded.CodeActions

/-!
# lean-beam over the external engine

lean-beam is the language server of Lean, with the plugin of Beam loaded. It is the `lean` of the
toolchain, started as `lean --server --plugin=<toolchain>/lib/lean-beam/libbeam_Beam_LSP.dylib
-Dexperimental.module=true`. IDEiL speaks LSP to it through the client of the external engine
(`Ideil.Engine.External`), as it speaks to plain `lean --server` on older toolchains. This module
holds the parts that belong to Beam:

* the toolchains that carry it: `leanVersion?` (the version that a toolchain name names) and
  `beamFrom` (4.36.0, the first release with Beam). Also `pluginPath` (the plugin in a toolchain
  directory);
* how the server starts with it: `serverArgs`;
* the requests of Beam on top of those of Lean (`extend`):
  * `$/lean/goalsPrev` gives the goals before the tactic at a position as structured hypotheses and
    targets (`goalsOfJson?`). The infoview shows them without a parse of the text of `plainGoal`.
    `$/lean/goalsAfter` marks what the tactic removes (`markRemoved`).
  * `$/lean/todo` lists the `sorry`s, and `$/lean/runAt` runs `exact?` at one of them without an
    edit of the file. This is the `Try exact? here` code action of IDEiL (`exactActionsAt`).
  * `$/lean/runAt` at the end of the document runs the commands of the scratchpad (`evalScratch`).

  The `runWith` and `releaseHandle` of Beam (which continue from a probe) and its checkpoint
  requests (`$/beam/saveArtifacts`, …) have no use in the editor.

The requests of Beam name the exact current version of the document. The server answers an old
version with `contentModified`, and `External.callDoc` tries again one time. Like each request about
the document, they answer nothing at once when its worker is reported stopped (`External.callDoc`).
Thus, a goals request never restarts a crashed worker.

## References

* `docs/design/engine-pool-and-lake.md`: how Beam was probed, what it answers, and the contract.
-/

namespace Ideil.Engine.Beam

open Lean

/-- The first Lean release whose toolchain includes Beam (4.36.0, and its release candidates rc2 and
later). -/
def beamFrom : Nat × Nat × Nat := (4, 36, 0)

/-- The numeric part of a version: `4.36.0-rc2` → `(4, 36, 0)`. -/
def parseVersion? (v : String) : Option (Nat × Nat × Nat) := do
  let v := if v.startsWith "v" then (v.drop 1).toString else v
  let core := (v.splitOn "-").headD v
  match core.splitOn "." with
  | [a, b, c] => return (← a.toNat?, ← b.toNat?, ← c.toNat?)
  | _ => none

/-- The Lean version that a toolchain name names (`leanprover/lean4:v4.36.0-rc2`, `v4.34.1`,
`4.8.0`). The result is `none` for a channel or a nightly (`stable`, `nightly-2026-11-01`) or for a
linked name. -/
def leanVersion? (toolchain : String) : Option (Nat × Nat × Nat) :=
  parseVersion? ((toolchain.splitOn ":").getLastD toolchain)

/-- True if version `v` is at least `w` (component by component). -/
def atLeast (v w : Nat × Nat × Nat) : Bool :=
  v.1 > w.1 || (v.1 == w.1 && (v.2.1 > w.2.1 || (v.2.1 == w.2.1 && v.2.2 ≥ w.2.2)))

/-- Where Beam's plugin lies in a toolchain directory (the parent of its `bin/`). -/
def pluginRel : System.FilePath := "lib" / "lean-beam" / "libbeam_Beam_LSP.dylib"

/-- The plugin of the toolchain whose `bin/` is `bin`, when it is there. -/
def pluginPath (bin : System.FilePath) : IO (Option System.FilePath) := do
  let some dir := bin.parent | return none
  let p := dir / pluginRel
  return if ← Ideil.Rt.IO.fileExists p then some p else none

/-- True if a toolchain named `toolchain` whose plugin is there gets Beam. That is, its version is
`beamFrom` or newer, or it names no version (a nightly or a linked toolchain that carries the
plugin). -/
def wants (toolchain : String) : Bool :=
  match leanVersion? toolchain with
  | some v => atLeast v beamFrom
  | none => true

/-- The arguments of the server after `--server` that load the plugin. Lean loads plugins only when
`experimental.module` is on. -/
def serverArgs (plugin : System.FilePath) : Array String :=
  #[s!"--plugin={plugin}", "-Dexperimental.module=true"]

/-- The label the engine shows for a server with Beam. -/
def label : String := "lean --server + beam"

/-- One hypothesis of Beam's goal answer: `{names, type, value?}`. -/
def hypOfJson? (j : Json) : Option Hyp := do
  let names ← (j.getObjValAs? (Array String) "names").toOption
  let type ← (j.getObjValAs? String "type").toOption
  return { names, type, value? := (j.getObjValAs? String "value").toOption }

/-- One goal of Beam's answer: `{goalPrefix, hyps, target, userName?}`. -/
def goalOfJson? (j : Json) : Option Goal := do
  let type ← (j.getObjValAs? String "target").toOption
  let hyps ← (j.getObjValAs? (Array Json) "hyps").toOption.getD #[] |>.mapM hypOfJson?
  return { type, hyps, goalPrefix := (j.getObjValAs? String "goalPrefix").toOption.getD "⊢ ",
           userName? := (j.getObjValAs? String "userName").toOption }

/-- The goals of a `$/lean/goalsPrev` or `$/lean/goalsAfter` answer (`{goals: [...]}`). The result
is `none` for all other values (`null` where there is no tactic). -/
def goalsOfJson? (j : Json) : Option StructuredGoals := do
  let gs ← (j.getObjValAs? (Array Json) "goals").toOption
  return { goals := ← gs.mapM goalOfJson? }

/-- `Engine.goalsStructuredAt` over Beam. It sends `$/lean/goalsPrev` at `pos` on the exact current
version. The answer is the goals before the tactic there, as the infoview shows them at the start of
a tactic. A timeout sends the document again. The result is `none` where Beam has no goals, also for
an empty list. The bridge then asks `goalsAt`, which tells a finished proof from the expected type
of a term. -/
def goalsPrev (st : External.State) (pos : Pos) : IO (Option StructuredGoals) := do
  let r ← External.callDoc st "$/lean/goalsPrev" (External.docVersionPosParams · pos)
    st.cfg.goalTimeoutMs (recover := true)
  return (r.result?.bind goalsOfJson?).filter (!·.goals.isEmpty)

/-- The goals of `before` (the goals of Beam before the tactic at the cursor), marked against
`after` (the goals after the tactic). The marks are those that the embedded engine gives when the
cursor is at the start of a tactic:

* when the tactic closes all goals, each goal is `isRemoved`;
* if not, a goal is matched by its case name (when both have one) or by its place. A hypothesis
  bundle is `isRemoved` when none of its names is left in the matched goal.

A goal with no match gets no mark, because the answers of Beam carry no link between the goals
before and after. -/
def markRemoved (before after : Array Goal) : Array Goal :=
  if after.isEmpty then before.map ({ · with isRemoved := true }) else
  before.mapIdx fun i g =>
    let byName := g.userName?.bind fun n => after.find? (·.userName? == some n)
    match byName.orElse fun _ => after[i]? with
    | none => g
    | some a =>
      let left := a.hyps.foldl (fun acc h => acc ++ h.names) #[]
      { g with hyps := g.hyps.map fun h =>
          if h.names.any left.contains then h else { h with isRemoved := true } }

/-- `$/lean/goalsAfter` at `pos`: the goals after the tactic there. The result is `none` for no
answer or no tactic, and an empty list when the tactic closes the goals. -/
def goalsAfter (st : External.State) (pos : Pos) : IO (Option StructuredGoals) := do
  let r ← External.callDoc st "$/lean/goalsAfter" (External.docVersionPosParams · pos)
    st.cfg.goalTimeoutMs
  return r.result?.bind goalsOfJson?

/-- `Engine.goalsStructuredAt` over Beam: `goalsPrev`, marked against `goalsAfter`
(`markRemoved`). -/
def goalsStructuredAt (st : External.State) (pos : Pos) : IO (Option StructuredGoals) := do
  let some g ← goalsPrev st pos | return none
  let some a ← goalsAfter st pos | return some g
  return some { g with goals := markRemoved g.goals a.goals }

/-! ### `todo` and `runAt`: `Try exact? here`, the scratchpad -/

/-- One `sorry` of Beam's `$/lean/todo` answer: its range and where `runAt` sees its goal. -/
structure SorrySite where
  /-- The `sorry`'s range. -/
  range : Range
  /-- Where `$/lean/runAt` runs a tactic in its place. -/
  runAt : Pos
  deriving Repr, Inhabited, BEq

/-- The `sorry` items of a `$/lean/todo` answer (`{items: [{kind, range, runAtPosition?}]}`),
in `text`. -/
def sorrySitesOfJson (text : FileMap) (j : Json) : Array SorrySite :=
  let items := (j.getObjValAs? (Array Json) "items").toOption.getD #[]
  items.filterMap fun x => do
    guard ((x.getObjValAs? String "kind").toOption == some "sorry")
    let r ← (x.getObjValAs? Lsp.Range "range").toOption
    let range := Range.ofLsp text r
    let at_ := ((x.getObjValAs? Lsp.Position "runAtPosition").toOption.map
      (Pos.ofLsp text)).getD range.start
    return { range, runAt := at_ }

/-- The current document's `sorry`s (`$/lean/todo`). -/
def sorrySites (st : External.State) : IO (Array SorrySite) := do
  let (r, d?) ← External.callDocWith st "$/lean/todo"
    (fun d => json% {textDocument: {uri: $(d.uri), version: $(d.version)}}) st.cfg.goalTimeoutMs
  let (some j, some d) := (r.result?, d?) | return #[]
  return sorrySitesOfJson d.text j

/-- `$/lean/runAt`: runs `text` (one command or tactic block) at `pos` of the current version,
without a change to the document. The result is the `messages` and `success` of the answer. -/
def runAt (st : External.State) (pos : Pos) (text : String) (timeoutMs : Nat) :
    IO External.Reply :=
  External.callDoc st "$/lean/runAt" (fun d =>
    json% {textDocument: {uri: $(d.uri), version: $(d.version)}, position: $(pos.toLsp d.text),
           text: $text}) timeoutMs

/-- The messages of a `runAt` answer as (severity, text). -/
def runMessages (j : Json) : Array (Severity × String) :=
  ((j.getObjValAs? (Array Json) "messages").toOption.getD #[]).filterMap fun m => do
    let text ← (m.getObjValAs? String "text").toOption
    let sev := match (m.getObjValAs? String "severity").toOption with
      | some "error" => Severity.error
      | some "warning" => .warning
      | _ => .info
    return (sev, text)

/-- The suggestions in `Try this:` messages. A suggestion is the text after `Try this:` on its line.
It is also each line after a `Try this:` or `Try these:` line that ends there (`exact?` gives
`Try this: [apply] exact h`). The function removes the `•` bullet and the `[apply]` marker. -/
def suggestionsOf (msgs : Array (Severity × String)) : Array String := Id.run do
  let mut out := #[]
  for (_, m) in msgs do
    let mut listed := false
    for l in m.splitOn "\n" do
      let l := l.trimAscii.toString
      let header := ["Try this:", "Try these:"].find? fun (h : String) => l.startsWith h
      let rest? := match header with
        | some h => some (l.drop h.length).toString
        | none => if listed then some l else none
      if header.isSome then listed := true
      if let some r := rest? then
        let r := r.trimAscii.toString
        let r := if r.startsWith "•" then (r.drop 1).trimAscii.toString else r
        let r := if r.startsWith "[apply]" then (r.drop "[apply]".length).trimAscii.toString else r
        unless r.isEmpty || out.contains r do out := out.push r
  return out

/-- `Try exact? here` over Beam, as the embedded engine gives it:

* on each `sorry` that meets `range`, only the action. When you select it, it asks again with the
  empty range at the `sorry`;
* for the empty range on a `sorry`, `runAt` runs `exact?` there (up to `exactTimeoutMs`). There is
  one action for each suggestion, which replaces the `sorry`. -/
def exactActionsAt (st : External.State) (range : Range) : IO (Array CodeAction) := do
  let mut out := #[]
  for site in ← sorrySites st do
    unless Embedded.rangesMeet site.range range do continue
    let inside := range.start == range.stop
    if !inside then
      out := out.push
        { title := Embedded.tryExactTitle, kind? := some "quickfix",
          runAt? := some site.range.start }
      continue
    match ← runAt st site.runAt "exact?" (exactTimeoutMs st.cfg.goalTimeoutMs) with
    | .ok j =>
      let found := suggestionsOf (runMessages j)
      if found.isEmpty then
        out := out.push { title := Embedded.tryExactTitle, kind? := some "quickfix",
                          unavailable? := some "exact? found nothing" }
      for t in found do
        out := out.push { title := s!"Try this: {t}", kind? := some "quickfix", isPreferred := true,
                          edits := #[{ range := site.range, newText := t }] }
    | .timeout => out := out.push { title := Embedded.tryExactTitle, kind? := some "quickfix",
                                    unavailable? := some "exact? timed out" }
    | .failed why => out := out.push { title := Embedded.tryExactTitle, kind? := some "quickfix",
                                       unavailable? := some why }
    | .error .. => out := out.push { title := Embedded.tryExactTitle, kind? := some "quickfix",
                                     unavailable? := some "the text changed" }
  return out

/-- The text of the scratchpad as top-level commands. Each command starts at a line that starts in
column 0 with something other than a comment line, and continues to the next such line. The result
is a list of (first line, text). -/
def scratchCommands (text : String) : Array (Nat × String) := Id.run do
  let mut out : Array (Nat × Array String) := #[]
  let lines := (text.splitOn "\n").toArray
  for h : i in [0:lines.size] do
    let l := lines[i]
    let starts := !l.isEmpty && !(l.front.isWhitespace) && !l.startsWith "--"
    if starts || out.isEmpty then
      if l.trimAscii.isEmpty && out.isEmpty then continue
      out := out.push (i, #[l])
    else
      out := out.modify (out.size - 1) fun (n, ls) => (n, ls.push l)
  return out.filterMap fun (n, ls) =>
    let t := "\n".intercalate ls.toList
    if t.trimAscii.isEmpty then none else some (n, t.trimAsciiEnd.toString)

/-- `Engine.evalScratch` over Beam. `runAt` runs each command of `text` (`scratchCommands`) at the
end of the current document. The commands do not see the declarations of each other. The messages of
a command become diagnostics on the first line of that command in `text`. -/
def evalScratch (st : External.State) (text : String) : IO (Array Diagnostic) := do
  let some d ← External.currentDoc? st | return #[scratchError scratchNotReadyMsg]
  let lastLine := d.raw.splitOn "\n"
  let eof : Pos := ⟨lastLine.length - 1, (lastLine.getLastD "").length⟩
  let bound := 2 * st.cfg.goalTimeoutMs
  let mut out := #[]
  for (line, cmd) in scratchCommands text do
    let firstLen := ((cmd.splitOn "\n").headD "").length
    let range : Range := ⟨⟨line, 0⟩, ⟨line, firstLen⟩⟩
    match ← runAt st eof cmd bound with
    | .ok j =>
      for (severity, message) in runMessages j do
        out := out.push { range, severity, message }
    | .timeout => out := out.push { range, severity := .error, message := scratchTimeoutMsg bound }
    | .error _ m => out := out.push { range, severity := .error, message := m }
    | .failed m => out := out.push { range, severity := .error, message := m }
  return out

/-- `eng` with the requests of Beam: structured goals, `Try exact? here` next to the code actions of
the server, and the scratchpad. `eng` is the external engine over a server with the plugin of Beam,
with the navigation requests of `Ideil.Engine.External.Nav`. -/
def extend (st : External.State) (eng : Engine) : Engine :=
  { eng with
    goalsStructuredAt := fun pos _ _ => goalsStructuredAt st pos
    codeActionsAt := fun range => do
      return (← eng.codeActionsAt range) ++ (← exactActionsAt st range)
    evalScratch := evalScratch st }

end Ideil.Engine.Beam
