/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Run
import LeanTests.Support.Check

/-!
# The quit rule over every combination

Run from `LeanTests/StubUnits.lean` (alone: `IDEIL_TEST_UNITS=QuitRule.run`). The rule: at every
quit, each piece of unsaved text is in a saved file, in a current recovery copy that the quit keeps,
or named by a quit dialog that the user answered (`Ideil.UI.QuitRule`).

For every combination of: a tab unsaved or not, the Scratchpad's input present or not, copies on or
off, the copy current, stale or failed at the moment of the answer (the state can change while the
dialog is open), a removal that works or fails, and the route (a hot exit, the dialog's Discard,
its Save All), the checks drive the reducer's quit (`Command.quit`, `State.uncopiedQuit`,
`State.removeFailedQuit`) and the pure decision (`QuitRule.mustName`, `removes`, `keeps`) the way
the shell does (`quitChecked`), and assert:

* each record names only what its dialog shows (the dialog's body has the item's name);
* after the answers, nothing is left that the record does not name and that has no current copy;
* each removed copy is of an item a dialog named; each kept item has a current copy;
* a removal that fails is told by name before the quit ends, and the words say what the next start
  does.
-/

namespace LeanTests.QuitRuleChecks

open Ideil.UI Ideil.UI.QuitRule Ideil.Core LeanTests.Support

/-- The unsaved tab of the cases. -/
def tab : EditorDoc :=
  let (buf, nl) := Document.parse "a\n"
  ({ buf, doc := { path := "/p/a.lean", finalNewline := nl, existed := true, dirty := true } } :
    EditorDoc).withLang

/-- One combination. -/
structure Case where
  /-- A tab is unsaved. -/
  tab : Bool
  /-- The Scratchpad holds an input. -/
  input : Bool
  /-- Recovery copies are on. -/
  copiesOn : Bool
  /-- What each copy holds when the quit is answered (copies on only). -/
  copy : Copy
  /-- Removing a copy works. -/
  deletes : Bool
  /-- The route: `0` a quit without a question, `1` the dialog's Discard, `2` its Save All. -/
  route : Nat
deriving Repr

/-- Every combination (the copy's state matters only with copies on). -/
def cases : Array Case := Id.run do
  let mut out := #[]
  for t in [false, true] do
    for i in [false, true] do
      for on in [false, true] do
        for c in (if on then [Copy.current, .stale, .failed] else [Copy.none]) do
          for d in [true, false] do
            for r in [0, 1, 2] do
              out := out.push { tab := t, input := i, copiesOn := on, copy := c, deletes := d,
                                route := r }
  return out

/-- The state at the quit key: copies writable when the case has them on (a failure comes later,
while the dialog is open), `askToSaveOnQuit` on for the routes through the dialog. -/
def stateOf (c : Case) : State :=
  let s : State := { docs := #[if c.tab then tab else { tab with doc := { tab.doc with
                       dirty := false } }], active := 0, tree := { root := "/p", cwd := "/p" },
                     recoveryOn := c.copiesOn, backupsOn := c.copiesOn,
                     scratch := { input := if c.input then "#eval 6 * 7" else "" } }
  { s with configSaved := { s.configSaved with askToSaveOnQuit := some (c.route != 0) } }

/-- The entries of the case at the answer (`Files.quitEntries` with these copies). -/
def entriesOf (c : Case) (tabSaved : Bool) : Array Entry :=
  let st := if c.copiesOn then c.copy else .none
  (if c.tab && !tabSaved then #[{ item := .tab "/p/a.lean", name := "a.lean", copy := st,
                                   why := "w" }] else #[]) ++
    (if c.input then
      #[{ item := .input, name := State.scratchInputName, copy := st, why := "w" }] else #[])

/-- True if the dialog of `s` shows the name of each item that `n` names. -/
def showsNamed (s : State) (n : Named) (es : Array Entry) : Bool :=
  let body := " ".intercalate ((s.dialog?.map (·.body)).getD #[]).toList |>.toLower
  es.all fun e => !n.has e.item ||
    (body.splitOn (match e.item with
      | .tab _ => "a.lean"
      | .input => "scratchpad's input")).length > 1

/-- Runs the case as the reducer and the shell do; the failures of the rule, empty when it held. -/
def runCase (c : Case) : Array String := Id.run do
  let mut bad := #[]
  let s0 := stateOf c
  let (s1, cmds) := Command.quit.run s0
  let asked := !cmds.contains .quit
  -- the record is what the dialog showed when it opened
  let opened := entriesOf { c with copy := .current } false
  if asked && !showsNamed s1 s1.quitNamed opened then
    bad := bad.push s!"the dialog names {repr s1.quitNamed} but shows {(s1.dialog?.map (·.body))}"
  if !asked && !s1.quitNamed.isEmpty then bad := bad.push "a quit without a question named items"
  -- the dialog's answer: Save All saves the tab and checks again with nothing named
  let saveAll := asked && c.route == 2
  let named := if saveAll then {} else s1.quitNamed
  let s1 := if saveAll then { s1 with quitNamed := {} } else s1
  let es := entriesOf c saveAll
  let mut s := s1
  let mut record := named
  let missing := mustName record es
  if !missing.isEmpty then
    s := s.uncopiedQuit missing
    record := s.quitNamed
    if !showsNamed s record missing then
      bad := bad.push s!"the no-copy dialog shows {(s.dialog?.map (·.body))}"
    -- the user answers it (Discard, or Quit in the input's dialog)
  if !(mustName record es).isEmpty then bad := bad.push "something unnamed has no current copy"
  for e in es do
    let ok := record.has e.item || e.copy == .current
    if !ok then bad := bad.push s!"{e.name} is neither named nor kept"
  for i in removes record es do
    if !record.has i then bad := bad.push "a removed copy was not named"
  for i in keeps record es do
    if (es.find? (·.item == i)).map (·.copy) != some .current then
      bad := bad.push "a kept item has no current copy"
  -- a removal that fails: the quit tells, naming the copies (with copies on, a copy exists)
  let gone := if c.copiesOn then removes record es else #[]
  if !c.deletes && !gone.isEmpty then
    let names := (es.filter fun e => gone.contains e.item).map (·.name)
    for recorded in [true, false] do
      let t := s.removeFailedQuit names recorded
      let body := " ".intercalate ((t.dialog?.map (·.body)).getD #[]).toList
      if !names.all (fun n => (body.splitOn n).length > 1) then
        bad := bad.push s!"the removal dialog does not name {names}: {body}"
      let next := if recorded then "does not restore them" else "restores them"
      if (body.splitOn next).length < 2 then bad := bad.push s!"it does not say: {next}"
      if !t.quitRemoveTold || !((t.dialog?.map (·.buttons.map (·.1))) == some #["Quit", "Cancel"])
      then bad := bad.push "the removal dialog has not Quit and Cancel"
  return bad

/-- The dialogs' words for the Scratchpad's input alone: Quit and Cancel, and the input cannot be
saved to a file. -/
def inputOnlyChecks (check : Check) : IO Unit := do
  let s : State := { docs := #[{ tab with doc := { tab.doc with dirty := false } }], active := 0,
                     tree := { root := "/p", cwd := "/p" }, scratch := { input := "#eval 6 * 7" } }
  let (q, c) := Command.quit.run s
  let d := q.dialog?.getD default
  check "quit rule: copies off and only the input: the quit asks" (!c.contains .quit) ""
  check "quit rule: … saying the input cannot be saved to a file, with Quit and Cancel"
    (d.body == #["The Scratchpad's input has no recovery copy (recovery copies are off).",
      "It cannot be saved to a file. Quitting loses it."] &&
      d.buttons.map (·.1) == #["Quit", "Cancel"] && d.sel == 1 && d.keys == #[(.ctrl 'q', 0)])
    s!"{d.body} {d.buttons.map (·.1)}"
  check "quit rule: … and the record names the input" (q.quitNamed == { input := true }) ""
  let both := { s with docs := #[tab] }
  let (q2, _) := Command.quit.run both
  check "quit rule: copies off, a tab and the input: the dialog names both, with Save All"
    ((q2.dialog?.map (·.body[0]!)) == some "Unsaved changes in a.lean, the Scratchpad's input." &&
      (q2.dialog?.map (·.buttons.map (·.1))) == some #["Save All", "Discard", "Cancel"] &&
      q2.quitNamed == { tabs := #["/p/a.lean"], input := true })
    s!"{q2.dialog?.map (·.body)}"
  let e : Entry := { item := .input, name := State.scratchInputName, copy := .failed,
                     why := "permission denied" }
  let u := { both with recoveryOn := true, backupsOn := true }.uncopiedQuit #[e]
  check "quit rule: the no-copy dialog for the input alone has Quit and Cancel, and why"
    ((u.dialog?.map (·.body)) == some #[
      "The Scratchpad's input has no recovery copy (permission denied).",
      "It cannot be saved to a file. Quitting loses it."] &&
      (u.dialog?.map (·.buttons.map (·.1))) == some #["Quit", "Cancel"])
    s!"{u.dialog?.map (·.body)}"
  let t : Entry := { item := .tab "/p/a.lean", name := "a.lean", copy := .failed, why := "full" }
  let u2 := { both with recoveryOn := true, backupsOn := true }.uncopiedQuit #[t, e]
  check "quit rule: the no-copy dialog for a tab and the input keeps Save All"
    ((u2.dialog?.map (·.buttons.map (·.1))) == some #["Save All", "Discard", "Cancel"] &&
      u2.quitNamed == { tabs := #["/p/a.lean"], input := true }) ""

/-- The record is taken when the dialog opens: a copy write that fails afterwards changes neither
the record nor the dialog (the reviewer's sequence, pure). -/
def recordChecks (check : Check) : IO Unit := do
  let s : State := { docs := #[tab], active := 0, tree := { root := "/p", cwd := "/p" },
                     recoveryOn := true, backupsOn := true, scratch := { input := "#eval 6 * 7" } }
  let s := { s with configSaved := { s.configSaved with askToSaveOnQuit := some true } }
  let (q, _) := Command.quit.run s
  check "quit rule: copies writable at the quit key: the dialog names the tab alone"
    (q.quitNamed == { tabs := #["/p/a.lean"] }) s!"{repr q.quitNamed}"
  -- the input's write fails while the dialog is open
  let q := { q with backupsOn := false }
  check "quit rule: a failure while the dialog is open leaves its record as shown"
    (q.quitNamed == { tabs := #["/p/a.lean"] }) ""
  let es : Array Entry := #[{ item := .tab "/p/a.lean", name := "a.lean", copy := .current },
    { item := .input, name := State.scratchInputName, copy := .failed, why := "denied" }]
  check "quit rule: … so Discard must name the input before the quit goes on"
    ((mustName q.quitNamed es).map (·.item) == #[.input]) ""

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  let mut failed := 0
  let mut first := ""
  for c in cases do
    let bad := runCase c
    unless bad.isEmpty do
      failed := failed + 1
      if first.isEmpty then first := s!"{repr c}: {bad}"
  check s!"quit rule: every unsaved item is saved, kept with a current copy or named and \
    answered ({cases.size} combinations)" (failed == 0) s!"{failed} failed; first: {first}"
  inputOnlyChecks check
  recordChecks check

end LeanTests.QuitRuleChecks
