/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Update
import Ideil.UI.View
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# The quit rule over every combination

Run from `LeanTests/StubUnits.lean` (alone: `IDEIL_TEST_UNITS=LeanTests.QuitRuleChecks.run`).
The rule: at every quit, each piece of unsaved text is in a saved file, in a current recovery copy
that the quit keeps, or named by a quit dialog that the user answered (`Ideil.UI.QuitRule`).

For every combination of: none, one or several unsaved tabs (up to six), the Scratchpad's input
present or not, copies on or off, each item's copy current, stale or failed at the moment of the
answer in several mixes (the state can change while the dialog is open), a removal that works or
fails, and the route (a hot exit, the dialog's Discard, its Save All), the checks drive the
reducer's quit (`Command.quit`, `State.uncopiedQuit`, `State.removeFailedQuit`) and the pure
decision (`QuitRule.mustName`, `removes`, `keeps`) the way the shell does (`quitChecked`), and
assert:

* each dialog lists every item its record names, each on a line of its own, the input first, the
  count said when it lists several, and no count that hides a name; the record is made from the
  listed items;
* a second quit key or a close request while the question is open answers nothing;
* after the answers, nothing is left that the record does not name and that has no current copy;
* each removed copy is of an item a dialog named; each kept item has a current copy; what is
  removed and what is kept split the items;
* a removal that fails is told by name before the quit ends, and the words say what the next start
  does.
-/

namespace LeanTests.QuitRuleChecks

open Ideil.UI Ideil.UI.QuitRule Ideil.Core LeanTests.Support

/-- The unsaved tab of the file `n` of the cases (`/p/<n>`). -/
def tabNamed (n : String) : EditorDoc :=
  let (buf, nl) := Document.parse "a\n"
  ({ buf, doc := { path := s!"/p/{n}", finalNewline := nl, savedFinalNewline := nl,
                    existed := true, dirty := true } } :
    EditorDoc).withLang

/-- The unsaved tab of the file at `path`. -/
def tabAt (path : String) : EditorDoc :=
  let (buf, nl) := Document.parse "a\n"
  ({ buf, doc := { path, finalNewline := nl, savedFinalNewline := nl, existed := true,
                    dirty := true } } :
    EditorDoc).withLang

/-- The unsaved tab of the single-tab cases. -/
def tab : EditorDoc := tabNamed "a.lean"

/-- The names of the `k` unsaved tabs of a case: `ta.lean`, `tb.lean`, … (letters, so a list of
them never holds a digit that a name could be mistaken for). -/
def tabNames (k : Nat) : Array String :=
  (Array.range k).map fun i => s!"t{Char.ofNat ('a'.toNat + i % 26)}{if i < 26 then "" else
    String.ofList (List.replicate (i / 26) 'z')}.lean"

/-- One combination. -/
structure Case where
  /-- How many tabs are unsaved. -/
  tabs : Nat
  /-- The Scratchpad holds an input. -/
  input : Bool
  /-- Recovery copies are on. -/
  copiesOn : Bool
  /-- What the copies hold when the quit is answered (copies on only), from the first item on:
  item `i` (the tabs, then the input) takes `pattern[i % pattern.size]`. -/
  pattern : Array Copy
  /-- Removing a copy works. -/
  deletes : Bool
  /-- The route: `0` a quit without a question, `1` the dialog's Discard, `2` its Save All. -/
  route : Nat
deriving Repr

/-- The patterns of copy states: all one state, and mixes that put a current copy beside a stale
and a failed one in each place. -/
def patterns : List (Array Copy) :=
  [#[.current], #[.stale], #[.failed], #[.current, .stale], #[.failed, .current],
   #[.current, .failed, .stale]]

/-- Every combination: 0, 1, 2, 3 and 6 unsaved tabs, the input or not, copies on or off, each copy
pattern (with copies on), a removal that works or fails, each route. -/
def cases : Array Case := Id.run do
  let mut out := #[]
  for t in [0, 1, 2, 3, 6] do
    for i in [false, true] do
      for on in [false, true] do
        for pat in (if on then patterns else [#[Copy.none]]) do
          for d in [true, false] do
            for r in [0, 1, 2] do
              out := out.push { tabs := t, input := i, copiesOn := on, pattern := pat,
                                deletes := d, route := r }
  return out

/-- The state at the quit key: copies writable when the case has them on (a failure comes later,
while the dialog is open), `askToSaveOnQuit` on for the routes through the dialog. A case without
an unsaved tab has one saved tab. -/
def stateOf (c : Case) : State :=
  let docs := if c.tabs == 0 then #[{ tab with doc := { tab.doc with dirty := false } }]
    else (tabNames c.tabs).map tabNamed
  let s : State := { docs, active := 0, tree := { root := "/p", cwd := "/p" },
                     recoveryOn := c.copiesOn, backupsOn := c.copiesOn,
                     scratch := { input := if c.input then "#eval 6 * 7" else "" } }
  { s with configSaved := { s.configSaved with askToSaveOnQuit := some (c.route != 0) } }

/-- The entries of the case at the answer (`Files.quitEntries` with these copies), the tabs first
as the shell lists them. With `tabsSaved` the tabs are saved (Save All) and only the input is
left. -/
def entriesOf (c : Case) (tabsSaved : Bool) : Array Entry :=
  let st (i : Nat) : Copy := if c.copiesOn then c.pattern[i % c.pattern.size]! else .none
  let tabs := if tabsSaved then #[] else (tabNames c.tabs).mapIdx fun i n =>
    ({ item := .tab s!"/p/{n}", name := n, copy := st i, why := "w" } : Entry)
  tabs ++ (if c.input then
      #[{ item := .input, name := State.scratchInputName, copy := st c.tabs, why := "w" }]
    else #[])

/-- The lines of the dialog of `s` that list items: every body line when one item is named (it is
in the lead line), else the lines indented by two blanks. -/
def listedLines (s : State) : Array String :=
  ((s.dialog?.map (·.body)).getD #[]).filter (·.startsWith "  ")

/-- True if the dialog of `s` lists each item that `n` names on a line of its own (or, for a single
item, names it in a line), lists nothing else, gives the count when it lists several, lists the
input first, and hides no item behind a count (`(+`). `es` gives the names. -/
def listsNamed (s : State) (n : Named) (es : Array Entry) : Array String := Id.run do
  let body := (s.dialog?.map (·.body)).getD #[]
  let named := es.filter (n.has ·.item)
  let mut bad := #[]
  if body.any (fun l => (l.splitOn "(+").length > 1) || (s.message.splitOn "(+").length > 1 then
    bad := bad.push "a count hides names"
  if named.size ≥ 2 then
    let listed := (listedLines s).map fun l => ((l.drop 2).toString.splitOn ":").headD ""
    let want := (QuitRule.listed named).map (·.name)
    if listed != want then bad := bad.push s!"lists {listed}, the record {want}"
    if !body.any (fun l => (l.splitOn s!"these {named.size} items").length > 1) then
      bad := bad.push "the count is not said"
  else if let some e := named[0]? then
    if !body.any (fun l => (l.toLower.splitOn e.name.toLower).length > 1) then
      bad := bad.push s!"no {e.name}"
  return bad

/-- Runs the case as the reducer and the shell do; the failures of the rule, empty when it held. -/
def runCase (c : Case) : Array String := Id.run do
  let mut bad := #[]
  let s0 := stateOf c
  let (s1, cmds) := Command.quit.run s0
  let asked := !cmds.contains .quit
  -- the record is what the dialog listed when it opened
  let opened := entriesOf c false
  if asked then
    bad := bad ++ listsNamed s1 s1.quitNamed opened
    -- the record is made from the listed items (`QuitRule.Named.ofItems`)
    if s1.quitNamed != QuitRule.Named.ofItems ((s1.quitItems).map (·.1)) then
      bad := bad.push "the record is not the listed items"
  if !asked && !s1.quitNamed.isEmpty then bad := bad.push "a quit without a question named items"
  -- a quit request while the question is open answers nothing
  if asked then
    let (_, again) := s1.updateKey (.ctrl 'q')
    if again.contains .quit then bad := bad.push "a second quit key answered the question"
    let (_, closed) := s1.update .closeRequest
    if closed.contains .quit then bad := bad.push "a close request answered the question"
  -- the dialog's answer: Save All saves the tabs and checks again with nothing named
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
    bad := bad ++ (listsNamed s (QuitRule.Named.ofItems (missing.map (·.item))) missing).map
      ("the no-copy dialog: " ++ ·)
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
  -- what is removed and what is kept split the items, with nothing twice
  let rs := removes record es
  let ks := keeps record es
  if rs.size + ks.size != es.size || rs.any ks.contains then
    bad := bad.push "removes and keeps do not split the items"
  -- a removal that fails: the quit tells, naming the copies (with copies on, a copy exists)
  let gone := if c.copiesOn then rs else #[]
  if !c.deletes && !gone.isEmpty then
    let names := (es.filter fun e => gone.contains e.item).map (·.name)
    for recorded in [true, false] do
      let t := s.removeFailedQuit names recorded
      let body := " ".intercalate ((t.dialog?.map (·.body)).getD #[]).toList
      if !names.all (fun n => (body.splitOn n).length > 1) then
        bad := bad.push s!"the removal dialog does not name {names}: {body}"
      if names.size ≥ 2 && (listedLines t).size != names.size then
        bad := bad.push s!"the removal dialog does not list each of {names}"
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
      d.buttons.map (·.1) == #["Quit", "Cancel"] && d.sel == 1 && d.keys.isEmpty)
    s!"{d.body} {d.buttons.map (·.1)}"
  check "quit rule: … and the record names the input" (q.quitNamed == { input := true }) ""
  let both := { s with docs := #[tab] }
  let (q2, _) := Command.quit.run both
  check "quit rule: copies off, a tab and the input: the dialog lists both, the input first"
    ((q2.dialog?.map (·.body)) == some #["Unsaved changes in these 2 items:",
        "  the Scratchpad's input", "  a.lean"] &&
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
  check "quit rule: the no-copy dialog for a tab and the input keeps Save All, and lists each \
      with why"
    ((u2.dialog?.map (·.buttons.map (·.1))) == some #["Save All", "Discard", "Cancel"] &&
      (u2.dialog?.map (·.body)) == some #["No recovery copy could be written for these 2 items:",
        "  the Scratchpad's input: permission denied", "  a.lean: full",
        "Your changes will be lost if you don't save them."] &&
      u2.quitNamed == { tabs := #["/p/a.lean"], input := true }) s!"{u2.dialog?.map (·.body)}"

/-- An unsaved file whose name is the Scratchpad's input's (`the Scratchpad's input`), as a user
meets it: Ctrl-Q asks as for any tab (`[Save All] [Discard] [Cancel]`, never the input's
`[Quit] [Cancel]`, which cannot save a file), the dialog and the message line name the file by a
label that is not the input's, the record names the tab and not the input, Ctrl-S saves before the
quit; with the input unsaved too, the two rows of the list differ. -/
def nameLikeInputChecks (check : Check) : IO Unit := do
  let path := s!"/w/{State.scratchInputName}"
  let s : State := { docs := #[tabAt path], active := 0, tree := { root := "/w", cwd := "/w" } }
  let (q, cq) := keys s [.ctrl 'q']
  let d := q.dialog?.getD default
  check "quit rule: an unsaved file named as the input: Ctrl-Q asks with Save All, Discard, Cancel"
    (!cq.contains .quit && d.buttons.map (·.1) == #["Save All", "Discard", "Cancel"])
    s!"{d.body} {d.buttons.map (·.1)}"
  check "quit rule: … the dialog and the message line name the file apart from the input"
    (d.body.any (fun l => (l.splitOn "w/the Scratchpad").length > 1) &&
      !d.body.any (fun l => l.trimAscii.toString == s!"{State.scratchInputName}." ||
        l == s!"Unsaved changes in {State.scratchInputName}.") &&
      (q.message.splitOn "cannot be saved").length == 1) s!"{d.body} / {q.message}"
  check "quit rule: … the record names the tab, not the input"
    (q.quitNamed == { tabs := #[path] }) s!"{repr q.quitNamed}"
  check "quit rule: … Ctrl-S saves, then quits when the save succeeded"
    ((keys q [.ctrl 's']).2 == #[.saveAll, .quitIfSaved]) s!"{repr (keys q [.ctrl 's']).2}"
  let both := { s with scratch := { input := "#eval 6 * 7" } }
  let (q2, _) := keys both [.ctrl 'q']
  let rows := (q2.dialog?.map (·.body)).getD #[]
  check "quit rule: … with the input unsaved too, its row and the file's differ"
    (rows.size == 3 && rows[1]? == some s!"  {State.scratchInputName}" && rows[2]? != rows[1]? &&
      q2.quitNamed == { tabs := #[path], input := true }) s!"{rows}"

/-- The record is taken when the dialog opens: a copy write that fails afterwards changes neither
the record nor the dialog (the sequence checked on the pure state). -/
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

/-- A list taller than the dialog can show says that it scrolls and how many items it holds; a
list that fits does not (`State.fitListHint`). -/
def scrollChecks (check : Check) : IO Unit := do
  let many : State := { docs := (tabNames 30).map tabNamed, active := 0, cols := 100, rows := 20,
                        tree := { root := "/p", cwd := "/p" }, scratch := { input := "#eval 1" } }
  let (q, _) := Command.quit.run many
  let q := q.fitListHint
  let body := (q.dialog?.map (·.body)).getD #[]
  check "quit rule: 30 tabs and the input in a 20-row terminal: every item listed, the input first"
    ((listedLines q).size == 31 && (listedLines q)[0]? == some "  the Scratchpad's input")
    s!"{(listedLines q).size} {(listedLines q)[0]?}"
  check "quit rule: … the lead line gives the count, and a line of its own says that it scrolls"
    (body[0]? == some "Unsaved changes in these 31 items:" &&
      (q.dialog?.map (·.hint)) == some "The list scrolls: Page Down.") s!"{body[0]?}"
  let (q2, _) := q.updateKey .pageDown
  check "quit rule: … Page Down scrolls it" ((q2.dialog?.map (·.scroll)).getD 0 > 0) ""
  let few : State := { many with docs := (tabNames 3).map tabNamed, rows := 40 }
  let (f, _) := Command.quit.run few
  let f := f.fitListHint
  check "quit rule: a list that fits does not say it scrolls"
    ((f.dialog?.map (·.body[0]!)) == some "Unsaved changes in these 4 items:" &&
      (f.dialog?.map (·.hint)) == some "") ""

/-- The rows of the terminal screen of `s`, as drawn. -/
def screenRows (s : State) : Array String :=
  let scr := Ideil.UI.render s s.cols s.rows
  (Array.range s.rows).map (Ideil.Term.Screen.rowText scr)

/-- The quit dialog of 40 unsaved tabs at the sizes a terminal can have (80 × 24, 60 × 16,
40 × 10): the hint that the list scrolls is drawn whole on a row of its own, inside the box, at the
first show and after Page Down; at a size that leaves no row for the list the dialog says so and
offers Cancel alone (Enter and Esc cancel, Ctrl-S and Tab do nothing). -/
def sizeChecks (check : Check) : IO Unit := do
  for (cols, rows) in #[(80, 24), (60, 16), (40, 10)] do
    let st : State := { docs := (tabNames 40).map tabNamed, active := 0, cols, rows,
                        tree := { root := "/p", cwd := "/p" } }
    let (q, _) := Command.quit.run st
    let q := q.fitListHint
    let hintShown (q : State) := (screenRows q).any fun r =>
      (r.splitOn "│ The list scrolls: Page Down.").length == 2
    check s!"quit dialog {cols}×{rows}: the scroll hint is drawn whole on its own row"
      (hintShown q) s!"{screenRows q}"
    let (q2, _) := q.updateKey .pageDown
    check s!"quit dialog {cols}×{rows}: … also after Page Down" (hintShown q2) s!"{screenRows q2}"
    -- Page Down through the whole list shows every item (a page is the rows the list has)
    let mut qp := q
    let mut seen : Array String := screenRows q
    for _ in [0:40] do
      qp := (qp.updateKey .pageDown).1
      seen := seen ++ screenRows qp
    let missing := (tabNames 40).filter fun n => !(seen.any fun r => (r.splitOn n).length > 1)
    check s!"quit dialog {cols}×{rows}: Page Down reaches every item, none skipped"
      missing.isEmpty s!"{missing}"
    check s!"quit dialog {cols}×{rows}: … and the buttons are drawn"
      ((screenRows q).any fun r => (r.splitOn "[Save All]").length == 2) s!"{screenRows q}"
  -- too small for one row of the list: said, Cancel alone
  let st : State := { docs := (tabNames 40).map tabNamed, active := 0, cols := 60, rows := 5,
                      tree := { root := "/p", cwd := "/p" } }
  let (q, _) := Command.quit.run st
  let q := q.fitListHint
  let rs := screenRows q
  check "quit dialog 60×5: too small to list the items, it says so and offers Cancel alone"
    ((rs.any fun r => (r.splitOn "Too small to list the items: enlarge the window").length == 2) &&
      (rs.any fun r => (r.splitOn "[Cancel]").length == 2) &&
      !(rs.any fun r => (r.splitOn "[Save All]").length == 2 ||
        (r.splitOn "[Discard]").length == 2)) s!"{rs}"
  let (qs, cs) := q.updateKey (.ctrl 's')
  let (qt, ct) := (q.updateKey .tab).1.updateKey .enter
  check "quit dialog 60×5: Ctrl-S saves nothing, Tab then Enter cancels (no Discard unseen)"
    (qs.quitDialogOpen && cs.isEmpty && !qt.quitDialogOpen && !ct.contains .quit &&
      !ct.contains .saveAll) s!"{repr cs} {repr ct}"
  let (qe, ce) := q.updateKey .esc
  check "quit dialog 60×5: Esc cancels" (!qe.quitDialogOpen && !ce.contains .quit) ""

/-- Two tabs of one file name in different folders are listed by the shortest end of their paths
that tells them apart, in the dialog and on the message line; a long name is shortened in the
middle with `…`. -/
def labelChecks (check : Check) : IO Unit := do
  check "labels: a.lean and sub/a.lean are told apart, others keep their name"
    (labels #["/p/a.lean", "/p/sub/a.lean", "/p/b.lean"] == #["p/a.lean", "sub/a.lean", "b.lean"])
    s!"{labels #["/p/a.lean", "/p/sub/a.lean", "/p/b.lean"]}"
  check "labels: the shortest end that differs, as deep as it must go"
    (labels #["/w/x/m/a.lean", "/w/y/m/a.lean"] == #["x/m/a.lean", "y/m/a.lean"]) ""
  let long := String.ofList (List.replicate 200 'L') ++ ".lean"
  let l := (labels #[s!"/p/{long}"])[0]!
  check "labels: a long name is shortened in the middle, its end kept"
    (widthOf l == labelMax && l.endsWith "LLL.lean" && (l.splitOn "…").length == 2) l
  let st : State := { docs := #[tabNamed "a.lean", tabNamed "sub/a.lean"], active := 0,
                      cols := 80, rows := 24, tree := { root := "/p", cwd := "/p" } }
  let (q, _) := Command.quit.run st
  let body := (q.dialog?.map (·.body)).getD #[]
  check "labels: the quit dialog and the message line tell the two a.lean apart"
    (body.contains "  p/a.lean" && body.contains "  sub/a.lean" &&
      (q.message.splitOn "p/a.lean, sub/a.lean").length == 2) s!"{body} {q.message}"

/-- The display columns of `t`, counted by the screen's own width table (`Term.listWidth`), not by
the label code's `widthOf`, so a check of the columns does not trust what it checks. -/
def cols (t : String) : Nat := Ideil.Term.listWidth t.toList

/-- A glyph list for the generated names of `labelProperty`: plain letters, a wide character, a
letter with a combining mark, `/` and `…`. -/
def pieces : Array String := #["a", "b", "d", "e", "漢", "字", "e\u0301", "/", "…", "x"]

/-- The `n`-th name of the generated family `seed`: a long shared start `P` and end `Q` (runs of
`pieces` without `/`, each wider than the half of `labelMax` that `shortenMiddle` keeps), one glyph
between them that differs from name to name (and a second one a few glyphs on for odd `n`), as a
path in a folder (`/w/P x Q/a.lean`) or, for every third family, an untitled name (`P x Q`), so
that `shortenMiddle` alone gives them all the same label. -/
def genName (seed n : Nat) : String := Id.run do
  let plain := pieces.filter (· != "/")
  let run (len off : Nat) : String := Id.run do
    let mut out := ""
    let mut x := seed * 7919 + off
    for _ in [0:len] do
      x := (x * 1103515245 + 12345) % 2147483648
      out := out ++ plain[(x / 65536) % plain.size]!
    return out
  let p := run (32 + seed % 40) 13
  let q := run (32 + (seed * 3) % 40) 29
  let mid := plain[n % plain.size]! ++ run (2 + seed % 3) 41 ++
    (if n % 2 == 1 then plain[(n + 3) % plain.size]! else "")
  return if seed % 3 == 2 then p ++ mid ++ q else s!"/w/{p}{mid}{q}/a.lean"

/-- True if `t` shows no glyph split: no zero-width character right after `…` or at its start
(each piece of a shortened name starts at a glyph). -/
def glyphsWhole (t : String) : Bool :=
  let cs := t.toList
  (cs.head?.all fun c => Ideil.Term.charWidth c != 0) &&
    (cs.zip cs.tail).all fun (a, b) => !(a == '…' && Ideil.Term.charWidth b == 0)

/-- The labels of many generated families of names (`genName`): distinct names always get
distinct labels, each at most `labelMax` display columns, none with a split glyph. The first
failure, if any. It takes `()`, so the program
computes it in the check that uses it and not when it starts. -/
def labelProperty (_ : Unit) : Option String := Id.run do
  for seed in [0:400] do
    let names := ((List.range (2 + seed % 5)).map (genName seed)).toArray
    let ls := labels names
    for i in [0:names.size] do
      if cols ls[i]! > labelMax || !glyphsWhole ls[i]! then
        return some s!"{names[i]!} → {ls[i]!} ({cols ls[i]!} columns)"
      for j in [0:names.size] do
        if i < j && names[i]! != names[j]! && ls[i]! == ls[j]! then
          return some s!"{names[i]!} and {names[j]!} both → {ls[i]!}"
  return none

/-- The labels where shortening made two of them equal, wide and combined characters, and the
narrow terminal: two paths that differ only inside the part `…` stands for, and two long untitled
names with the same start and end, get distinct labels that show the place where they differ; a
name of wide characters is shortened by display columns and keeps its end; a combining mark stays
with its base; a quit dialog too narrow for its buttons says so and offers Cancel alone. -/
def labelEdgeChecks (check : Check) : IO Unit := do
  let rep (c : Char) (k : Nat) := String.ofList (List.replicate k c)
  let p1 := s!"/w/{rep 'd' 40}1{rep 'e' 40}/a.lean"
  let p2 := s!"/w/{rep 'd' 40}2{rep 'e' 40}/a.lean"
  let l := labels #[p1, p2]
  check "labels: two paths that differ inside the shortened middle get distinct labels"
    (l[0]! != l[1]! && (l[0]!.splitOn "d1e").length == 2 && (l[1]!.splitOn "d2e").length == 2 &&
      l.all (cols · ≤ labelMax) && l.all (·.endsWith "/a.lean")) s!"{l}"
  let u1 := s!"Untitled {rep 'x' 30}A{rep 'y' 40}"
  let u2 := s!"Untitled {rep 'x' 30}B{rep 'y' 40}"
  let lu := labels #[u1, u2]
  check "labels: two long untitled names with the same start and end get distinct labels"
    (lu[0]! != lu[1]! && (lu[0]!.splitOn "xA").length == 2 && (lu[1]!.splitOn "xB").length == 2 &&
      lu.all (cols · ≤ labelMax)) s!"{lu}"
  let wide := shortenMiddle labelMax (rep '漢' 100 ++ ".lean")
  check "labels: a name of wide characters is shortened to the columns it may take, its end kept"
    (cols wide ≤ labelMax && cols wide ≥ labelMax - 1 && wide.endsWith "漢.lean" &&
      (wide.splitOn "…").length == 2) s!"{wide} ({cols wide} columns)"
  let cjk := s!"/w/{rep '漢' 50}/{rep '字' 20}.lean"
  let lc := labels #[cjk]
  check "labels: a wide file name fits in its columns" (lc.all (cols · ≤ labelMax)) s!"{lc}"
  let comb := String.join (List.replicate 70 "e\u0301") ++ ".lean"
  let sc := shortenMiddle 20 comb
  check "labels: a combining mark stays with its base when a name is shortened"
    (glyphsWhole sc && cols sc ≤ 20 && sc.endsWith "e\u0301.lean" &&
      ((sc.splitOn "…")[0]!).endsWith "e\u0301") s!"{sc}"
  check "labels: a name that holds … keeps its own"
    (labels #["/w/a…b.lean", "/v/a…b.lean"] == #["w/a…b.lean", "v/a…b.lean"]) ""
  let prop := labelProperty ()
  check "labels: distinct names always get distinct labels, each within its columns, no glyph \
    split (generated families of names)" prop.isNone (prop.getD "")
  -- a terminal too narrow for the buttons
  let st : State := { docs := #[tabNamed "a.lean", tabNamed "b.lean"], active := 0, cols := 30,
                      rows := 24, tree := { root := "/p", cwd := "/p" } }
  let (q, _) := Command.quit.run st
  let q := q.fitListHint
  let rs := screenRows q
  check "quit dialog 30×24: too narrow for its buttons, it says so and offers Cancel alone"
    ((rs.any fun r => (r.splitOn "Too small").length == 2) &&
      (rs.any fun r => (r.splitOn "[Cancel]").length == 2) &&
      !(rs.any fun r => (r.splitOn "[Save All]").length == 2 ||
        (r.splitOn "[Discard]").length == 2)) s!"{rs}"
  let (qt, ct) := (q.updateKey .tab).1.updateKey .enter
  check "quit dialog 30×24: Tab then Enter cancels (no Discard unseen)"
    (!qt.quitDialogOpen && !ct.contains .quit) s!"{repr ct}"
  let st2 : State := { st with cols := 40 }
  let rs2 := screenRows (Command.quit.run st2).1.fitListHint
  check "quit dialog 40×24: its buttons fit, all three drawn"
    (rs2.any fun r => (r.splitOn "[Save All] [Discard] [Cancel]").length == 2) s!"{rs2}"

/-- The text of the cells `[x, x + w)` of row `r` of `scr` as drawn (a wide glyph once, its
continuation cell skipped), its trailing blanks dropped: two rows that differ only in trailing
blanks look the same. -/
def cellText (scr : Ideil.Term.Screen) (r x w : Nat) : String :=
  let cs := (List.range w).filterMap fun c =>
    let cell := scr.get r (x + c)
    if cell.cont then none else some cell.ch
  (String.ofList cs).trimAsciiEnd.toString

/-- The quit dialog of unsaved files at `paths` in a terminal of `cols × rows`, as the reducer opens
it (`Command.quit`, `fitListHint`), drawn by the view's own function (`drawDialog`) on a blank
screen: the text of each row of its list that the box shows (`""` for a row it leaves blank), and
whether the dialog is `Dialog.tooSmall`. -/
def drawnListRows (paths : Array String) (cols rows : Nat) : Array String × Bool := Id.run do
  let st : State := { docs := paths.map tabAt, active := 0, cols, rows,
                      tree := { root := "/", cwd := "/" } }
  let q := (Command.quit.run st).1.fitListHint
  let some d0 := q.dialog? | return (#[], false)
  let d := d0.offered cols rows
  let rc := d.rect cols rows
  let scr := drawDialog (Ideil.Term.Screen.blank cols rows) q d0
  let some (s, k) := d.listSpan | return (#[], d0.tooSmall cols rows)
  let shown := d.bodyRows rc
  let rs := ((List.range k).filter (s + · < shown)).map fun j =>
    cellText scr (rc.y + 1 + s + j) (rc.x + 2) (rc.w - min rc.w 4)
  return (rs.toArray, d0.tooSmall cols rows)

/-- The families of distinct paths of `drawnApartProperty`: the generated families of
`labelProperty` (`genName`); two long names that differ in one character in the middle, for each
of a letter, a wide character, a code (`⟨U+200B⟩`), a combining mark and a space; names that
differ only in a code inside long runs of codes, which no shortened row can show (the numbered
rows); one file name in folders that differ in the middle; and names that differ only in
trailing spaces, U+2800, a private-use character or a repeated combining mark. -/
def apartFamilies : Array (Array String) := Id.run do
  let rep (t : String) (k : Nat) := String.join (List.replicate k t)
  let mut out : Array (Array String) := #[]
  for seed in [0:24] do
    out := out.push ((List.range (2 + seed % 5)).map (genName seed)).toArray
  for x in ["X", "漢", "\u200B", "e\u0301", " "] do
    out := out.push
      #[s!"/p/{rep "a" 20}{x}{rep "b" 30}.lean", s!"/p/{rep "a" 20}Y{rep "b" 30}.lean"]
  out := out.push #[s!"/p/{rep "\u200B" 12}A{rep "\u200C" 12}.lean",
    s!"/p/{rep "\u200B" 12}B{rep "\u200C" 12}.lean",
    s!"/p/{rep "\u200B" 12}\u2060{rep "\u200C" 12}.lean"]
  out := out.push #[s!"/w/{rep "d" 40}1{rep "e" 40}/a.lean",
    s!"/w/{rep "d" 40}2{rep "e" 40}/a.lean", "/w/a.lean"]
  out := out.push #["/p/a.lean", "/p/a.lean ", "/p/a.lean  ", "/p/ a.lean"]
  out := out.push #["/p/a b.lean", "/p/a\u2800b.lean", "/p/a\uE000b.lean", "/p/a\uE001b.lean",
    "/p/a\u1680b.lean"]
  out := out.push #["/p/e\u0301.lean", "/p/e\u0301\u0301.lean", "/p/e.lean",
    "/p/e\u0301\u0300.lean", "/p/e\u0300\u0301.lean"]
  return out

/-- What the terminal draws for the list of the quit dialog, for every family of distinct paths
(`apartFamilies`), at every terminal width from 8 columns (the narrowest box `Dialog.draw` draws)
to 80 (past the widest box a list needs), with rows for the whole list and with 9 rows (a list that
scrolls): no two rows of the list are drawn alike, and when the dialog is not too small, every row
of the list that the box shows is drawn. The first failure, if any. It takes `()`, so the program
computes it in the check that uses it and not when it starts. -/
def drawnApartProperty (_ : Unit) : Option String := Id.run do
  for paths in apartFamilies do
    for cols in [8:81] do
      for rows in [paths.size + 10, 9] do
        let (rs, small) := drawnListRows paths cols rows
        let drawnRows := rs.filter (!·.isEmpty)
        for i in [0:drawnRows.size] do
          for j in [i + 1:drawnRows.size] do
            if drawnRows[i]! == drawnRows[j]! then
              return some s!"{cols}×{rows} {paths}: two rows drawn as {drawnRows[i]!}"
        if !small && drawnRows.size != rs.size then
          return some s!"{cols}×{rows} {paths}: a row of the list left blank {rs}"
  return none

/-- What the GUI draws for the list of the quit dialog of unsaved files at `paths`, with its body
text `tw` points wide (`PxDialog.bodyLines`, the default metrics): the text of each line drawn for
a row of the list, or `none` when a row of the list took other than one line. -/
def pxListRows (paths : Array String) (tw : Nat) : Option (Array String) := Id.run do
  let st : State := { docs := paths.map tabAt, active := 0, cols := 100, rows := 40,
                      tree := { root := "/", cwd := "/" } }
  let some d := (Command.quit.run st).1.dialog? | return none
  let some (s, k) := d.listSpan | return none
  let m : UiMetrics := {}
  let lines := PxDialog.bodyLines m d tw
  let head : Dialog := { d with body := d.body.extract 0 s }
  let tail : Dialog := { d with body := d.body.extract (s + k) d.body.size, listLead := none }
  let pre := (PxDialog.bodyLines m head tw).size
  let post := (PxDialog.bodyLines m tail tw).size
  if lines.size != pre + k + post then return none
  return some ((lines.extract pre (pre + k)).map fun v => String.join (v.toList.map (·.2)))

/-- What the GUI draws for the list of the quit dialog, for every family of distinct paths
(`apartFamilies`) and every body width from 60 points to 400 (its body is 396 points wide in the
480-point box): each row of the list is one line, and no two are drawn alike. Among the families,
a name with a space and the same name without it (`/w/p…p q.lean`, `/w/p…pq.lean`), which a wrap
at 230 points draws as the same two lines. The first failure, if any. It takes `()`, so the program
computes it in the check that uses it and not when it starts. -/
def pxApartProperty (_ : Unit) : Option String := Id.run do
  let p := String.ofList (List.replicate 30 'p')
  let fams := apartFamilies.push #[s!"/w/{p} q.lean", s!"/w/{p}q.lean"]
  for paths in fams do
    for tw in [60:401] do
      match pxListRows paths tw with
      | none => return some s!"{tw} pt {paths}: a row of the list took other than one line"
      | some rs =>
        for i in [0:rs.size] do
          for j in [i + 1:rs.size] do
            if rs[i]! == rs[j]! then
              return some s!"{tw} pt {paths}: two rows drawn as {rs[i]!}"
  return none

/-- The rows of a list drawn where they cannot be told apart by a shortened name: two names that
differ in the middle in a 40-column terminal, the numbered rows of names that
differ only in a code inside runs of codes, a box too narrow for any row, and the property over
generated families in the terminal and in the GUI. -/
def drawnApartChecks (check : Check) : IO Unit := do
  let rep (t : String) (k : Nat) := String.join (List.replicate k t)
  let pair := #[s!"/p/{rep "a" 20}X{rep "b" 30}.lean", s!"/p/{rep "a" 20}Y{rep "b" 30}.lean"]
  let (rs, small) := drawnListRows pair 40 24
  check "quit dialog 40×24: two names that differ in the middle are drawn as two different rows \
    that show the difference"
    (!small && rs.size == 2 && rs[0]! != rs[1]! && (rs[0]!.splitOn "aX").length == 2 &&
      (rs[1]!.splitOn "aY").length == 2 && rs.all (·.endsWith ".lean")) s!"{rs}"
  let codes := #[s!"/p/{rep "\u200B" 12}A{rep "\u200C" 12}.lean",
    s!"/p/{rep "\u200B" 12}B{rep "\u200C" 12}.lean"]
  let (rc, smallC) := drawnListRows codes 40 24
  check "quit dialog 40×24: two names that differ after a run of codes are drawn apart, the \
    difference shown first" (!smallC && rc.size == 2 && rc[0]!.startsWith "  …A" &&
      rc[1]!.startsWith "  …B") s!"{rc}"
  let wide := #["  ⟨U+200B⟩⟨U+200C⟩⟨U+200C⟩.lean", "  ⟨U+2060⟩⟨U+200C⟩⟨U+200C⟩.lean"]
  let nr := fitRows widthOf 14 wide
  check "fitRows: rows that differ only in a code wider than the room are numbered"
    (match nr with
      | some #[a, b] => a != b && a.startsWith "  1. " && b.startsWith "  2. " &&
          cols a ≤ 14 && cols b ≤ 14
      | _ => false) s!"{nr}"
  check "fitRows: no rows when the box cannot hold a number and …"
    (fitRows widthOf 3 #["  aaaa", "  bbbb"] == none &&
      fitRows widthOf 10 #["  a", "  b"] == some #["  a", "  b"]) ""
  let labelsApart := apartFamilies.filter fun ps =>
    let ls := labels ps
    (List.range ps.size).any fun i => (List.range ps.size).any fun j =>
      i < j && ps[i]! != ps[j]! && ls[i]! == ls[j]!
  check "labels: distinct paths get distinct labels, also where codes leave no room for context"
    labelsApart.isEmpty s!"{labelsApart.map labels}"
  let prop := drawnApartProperty ()
  check "quit dialog: no two rows of the list drawn alike at any width from 8 to 80 columns, \
    every row shown unless the dialog says it is too small (generated families of names)"
    prop.isNone (prop.getD "")
  let pxProp := pxApartProperty ()
  check "GUI quit dialog: each row of the list is one line, no two drawn alike at any body width \
    from 60 to 400 points (generated families of names)" pxProp.isNone (pxProp.getD "")

/-- The characters that show as nothing (or as another one) in a name, each with a word for a
check's name: zero-width, joiners, the word joiner, the byte order mark, the soft hyphen, the bidi
marks, variation selectors, a tag, the combining grapheme joiner, a musical format character. -/
def unseenChars : Array (Char × String) :=
  #[('\u200B', "zero width space"), ('\u200C', "zero width non-joiner"),
    ('\u200D', "zero width joiner"), ('\u2060', "word joiner"), ('\uFEFF', "byte order mark"),
    ('\u00AD', "soft hyphen"), ('\u200E', "left-to-right mark"), ('\u200F', "right-to-left mark"),
    ('\uFE0F', "variation selector 16"), ('\uFE00', "variation selector 1"),
    (Char.ofNat 0xE0041, "tag letter A"), ('\u034F', "combining grapheme joiner"),
    (Char.ofNat 0x1D173, "musical begin beam"), ('\u2065', "unassigned default-ignorable")]

/-- The name that the visible form `v` (`Invisible.visibleName`) was made from: each `⟨U+XXXX⟩`
read back as its character, every other character as itself; `none` when a `⟨` starts no code. -/
def readBack (v : String) : Option String := Id.run do
  let cs := v.toList.toArray
  let mut out := ""
  let mut i := 0
  while h : i < cs.size do
    let c := cs[i]
    if c != '⟨' then
      out := out.push c
      i := i + 1
      continue
    -- a code: `U+`, hex digits, `⟩`
    let mut j := i + 1
    unless cs[j]? == some 'U' && cs[j + 1]? == some '+' do return none
    j := j + 2
    let mut n := 0
    let mut digits := 0
    while h2 : j < cs.size do
      let d := cs[j]
      let v? := if d.isDigit then some (d.toNat - '0'.toNat)
        else if 'A' ≤ d && d ≤ 'F' then some (d.toNat - 'A'.toNat + 10) else none
      let some x := v? | break
      n := n * 16 + x
      digits := digits + 1
      j := j + 1
    unless digits ≥ 4 && cs[j]? == some '⟩' do return none
    out := out.push (Char.ofNat n)
    i := j + 1
  return some out

/-- Names that differ only by a character that shows as nothing get labels that differ and read
differently: the character is written as `⟨U+XXXX⟩` (`Invisible.visibleName`), short names and
long ones (where the difference is inside the shortened middle), and no label holds such a
character. A name that holds the text `⟨U+200B⟩` reads differently from one that holds U+200B. -/
def invisibleLabelChecks (check : Check) : IO Unit := do
  let rep (c : Char) (k : Nat) := String.ofList (List.replicate k c)
  let clean (ls : Array String) := ls.all fun l => !l.any Ideil.Core.Invisible.unseen
  let mut bad := #[]
  for (c, what) in unseenChars do
    let code := Ideil.Core.Invisible.code c
    let short := labels #[s!"/p/a{c}b.lean", "/p/ab.lean"]
    let long := labels #[s!"/p/{rep 'a' 80}{c}{rep 'a' 80}", s!"/p/{rep 'a' 160}"]
    unless short[0]! != short[1]! && short[0]! == s!"a⟨{code}⟩b.lean" && clean short do
      bad := bad.push s!"{what} (short): {short}"
    unless long[0]! != long[1]! && (long[0]!.splitOn s!"⟨{code}⟩").length == 2 && clean long &&
        long.all (cols · ≤ labelMax) do
      bad := bad.push s!"{what} (long): {long}"
  check "labels: names that differ only by a character that shows as nothing read differently, the \
    character shown as its code" bad.isEmpty s!"{bad}"
  let l := labels #["/p/a\u200Bb.lean", "/p/a⟨U+200B⟩b.lean"]
  check "labels: a name that holds the text of a code reads differently from one that holds the \
    character" (l[0]! != l[1]! && l[1]! == "a⟨U+27E8⟩U+200B⟩b.lean") s!"{l}"
  check "labels: a name without such characters is unchanged"
    (labels #["/p/naïve 漢字.lean"] == #["naïve 漢字.lean"]) ""
  let spaces := labels #["/p/a b.lean", "/p/a\u00A0b.lean", "/p/a\tb.lean"]
  check "labels: a space other than U+0020 and a tab read differently from a space"
    (spaces == #["a b.lean", "a⟨U+00A0⟩b.lean", "a⟨U+0009⟩b.lean"]) s!"{spaces}"
  -- a shortened name never cuts inside a code: every `⟩` closes a whole code, at every width
  let many := String.join (List.replicate 30 "a\u200B") ++ "\uFE0F.lean"
  let v := Ideil.Core.Invisible.visibleName many
  let count (t : String) (c : Char) := (t.toList.filter (· == c)).length
  let mut cut := #[]
  for n in [4:70] do
    let sh := shortenMiddle n v
    unless count sh '⟨' == count sh '⟩' && (readBack sh).isSome && cols sh ≤ n do
      cut := cut.push s!"{n}: {sh}"
  check "labels: a name shortened to any width keeps each code whole (no cut inside ⟨U+XXXX⟩)"
    cut.isEmpty s!"{cut.toList.take 3}"

/-- The code points that a display path draws as another character: `Term.Screen.safeTextChar`
(the pixel chrome of the GUI) or `Term.Screen.safeChar` (the cells of the terminal) gives back a
different character for each of them. Read from every code point, not from a list. -/
def rewritten : Array Char := Id.run do
  let mut out := #[]
  for n in [0:0x110000] do
    if n ≥ 0xD800 && n ≤ 0xDFFF then continue
    let c := Char.ofNat n
    if Ideil.Term.Screen.safeTextChar c != c || Ideil.Term.Screen.safeChar c != c then
      out := out.push c
  return out

/-- What the two display paths draw for the label text `t`: the pixel chrome
(`Term.Screen.safeText`) and the cells of the terminal (`Term.Screen.putStr` on a row as wide as
`t`, which shows each character as `safeChar` does and drops a character of zero width; a wide
glyph read once). -/
def drawn (t : String) : String × String :=
  let w := Ideil.Term.listWidth t.toList
  let scr := (Ideil.Term.Screen.blank (w + 1) 1).putStr 0 0 t
  let cells := (List.range w).filterMap fun c =>
    let cell := scr.get 0 c
    if cell.cont then none else some cell.ch
  (Ideil.Term.Screen.safeText t, String.ofList cells)

/-- The visible form of a name is what the display draws, and two different names are drawn
differently:

* every code point that a display path rewrites (`rewritten`) is written as its code, and every
  character of the visible form of any code point is drawn as itself by both paths (so
  `safeText ∘ visibleName` and the cell path are `visibleName`, which is one to one);
* a joiner or a selector inside an emoji or keycap sequence or a word is written as its code, so
  an emoji family, a keycap or a Persian word with U+200C is drawn differently from the same name
  with the character `▯`;
* every name of up to three characters of an alphabet of letters, emoji, joiners, selectors, the
  keycap mark, controls, other spaces, the characters of a code and the glyphs that the display
  draws in place of a rewritten character (`▯`, `⇄`, `␣`, U+FFFD, `␇`) is read back from its form
  (`readBack`), and no two of them are drawn the same on either path. -/
def visibleNameChecks (check : Check) : IO Unit := do
  let vn := Ideil.Core.Invisible.visibleName
  let rw := rewritten
  let notEscaped := rw.filter fun c => vn c.toString != s!"⟨{Ideil.Core.Invisible.code c}⟩"
  check s!"visible names: every one of the {rw.size} code points the display draws as another \
    character is written as its code" (notEscaped.isEmpty && rw.size > 0)
    s!"{notEscaped.toList.take 8 |>.map Ideil.Core.Invisible.code}"
  let mut changedByDisplay := #[]
  for n in [0:0x110000] do
    if n ≥ 0xD800 && n ≤ 0xDFFF then continue
    let v := vn (Char.ofNat n).toString
    if drawn v != (v, v) then changedByDisplay := changedByDisplay.push n
  check "visible names: the display draws each character of the visible form of every code point \
    as itself, none dropped" changedByDisplay.isEmpty
    s!"{changedByDisplay.toList.take 8 |>.map (Ideil.Core.Invisible.code ∘ Char.ofNat)}"
  let pairs := #[("an emoji pair with U+200D", "👨\u200D👩", "👨▯👩"),
    ("a Persian pair with U+200C", "\u0645\u200C\u062E", "\u0645▯\u062E"),
    ("an emoji with U+FE0F", "😀\uFE0F", "😀▯"),
    ("a keycap", "1\uFE0F\u20E3", "1▯\u20E3")]
  let same := pairs.filter fun (_, a, b) => drawn (vn a) == drawn (vn b) ||
    (labels #[a, b])[0]! == (labels #[a, b])[1]!
  check "visible names: a joiner or a selector inside a sequence is drawn differently from the \
    character ▯" same.isEmpty s!"{same.map fun (w, a, _) => (w, vn a)}"
  let shown := #[("an emoji family", "👨\u200D👩\u200D👧", "👨⟨U+200D⟩👩⟨U+200D⟩👧"),
    ("a keycap", "#\uFE0F\u20E3", "#⟨U+FE0F⟩⟨U+20E3⟩"),
    ("a Persian word with U+200C", "\u0645\u06CC\u200C\u062E", "\u0645\u06CC⟨U+200C⟩\u062E"),
    ("a right-to-left override", "\u202Eabc", "⟨U+202E⟩abc"),
    ("the placeholder itself", "a▯b", "a▯b"), ("a flag", "🇫🇷", "🇫🇷"),
    ("a composed é", "caf\u00E9", "caf\u00E9"),
    ("a decomposed é", "cafe\u0301", "cafe⟨U+0301⟩"),
    ("a repeated mark", "e\u0301\u0301", "e⟨U+0301⟩⟨U+0301⟩"),
    ("a Devanagari vowel sign", "\u0915\u0941", "\u0915⟨U+0941⟩"),
    ("a space at the end", "a.lean ", "a.lean⟨U+0020⟩"),
    ("a space at the start", " a", "⟨U+0020⟩a"),
    ("two spaces", "a  b", "a⟨U+0020⟩⟨U+0020⟩b"), ("a space after a /", "p/ a", "p/⟨U+0020⟩a"),
    ("a space before a /", "p /a", "p⟨U+0020⟩/a"), ("one space between letters", "a b", "a b"),
    ("U+2800 braille blank", "a\u2800b", "a⟨U+2800⟩b"),
    ("U+FFFC object replacement", "a\uFFFCb", "a⟨U+FFFC⟩b"),
    ("a private-use character", "a\uE000b", "a⟨U+E000⟩b"),
    ("a private-use character of plane 16", s!"a{Char.ofNat 0x10FFFD}b", "a⟨U+10FFFD⟩b"),
    ("an unassigned code point", "a\u0378b", "a⟨U+0378⟩b"),
    ("a noncharacter", s!"a{Char.ofNat 0xFDD0}b",
      s!"a⟨{Ideil.Core.Invisible.code (Char.ofNat 0xFDD0)}⟩b")]
  let wrong := shown.filter fun (_, t, want) => vn t != want
  check "visible names: every invisible, bidirectional or rewritten character is written as its \
    code, and every other character stays as it is" wrong.isEmpty
    s!"{wrong.map fun (w, t, _) => (w, vn t)}"
  -- every code point that the cells drop, that draws on its base, that no font draws as itself,
  -- or that the fonts draw as an empty glyph
  let mut alike := #[]
  for n in [0:0x110000] do
    if n ≥ 0xD800 && n ≤ 0xDFFF then continue
    let c := Char.ofNat n
    if Ideil.Term.charWidth c == 0 || CharClass.isMark c || CharClass.isUnassignedOrPrivate c ||
        Ideil.Core.Invisible.blankGlyph c then
      if vn c.toString != s!"⟨{Ideil.Core.Invisible.code c}⟩" then alike := alike.push n
  check "visible names: every code point of zero width, every combining mark, every unassigned, \
    noncharacter or private-use code point and every blank glyph is written as its code"
    alike.isEmpty s!"{alike.toList.take 8 |>.map (Ideil.Core.Invisible.code ∘ Char.ofNat)}"
  -- drawn one to one: every name of up to three characters of the alphabet
  let abc : Array Char := #['a', '1', '#', ' ', '\u0645', '\u062E', '\u200C', '\u200D',
    '\u200B', '\uFE0F', '\uFE0E', '\u20E3', '\u202E', Char.ofNat 0x1F468, '⟨', 'U', '+',
    '0', 'C', '⟩', '▯', '⇄', '␣', '\uFFFD', '␇', '\u0007', '\t', '\u00A0', '\u0085',
    '\u200A', '/', '\u0301', '\u2800', '\uE000', '\uE001']
  let mut names : Array String := #[""]
  let mut all : Array String := #[]
  for _ in [0:3] do
    names := names.flatMap fun n => abc.map (n.push ·)
    all := all ++ names
  let mut seenChrome : Std.HashMap String String := {}
  let mut seenCells : Std.HashMap String String := {}
  let mut bad := #[]
  for n in all do
    let v := vn n
    let (dc, dt) := drawn v
    unless readBack v == some n do bad := bad.push s!"{repr n} ↦ {repr v}"
    if let some m := seenChrome[dc]? then bad := bad.push s!"{repr n} and {repr m} ↦ {repr dc}"
    if let some m := seenCells[dt]? then bad := bad.push s!"{repr n} and {repr m} ↦ {repr dt}"
    seenChrome := seenChrome.insert dc n
    seenCells := seenCells.insert dt n
    if bad.size > 5 then break
  check s!"visible names: drawn one to one over {all.size} names (each read back from its form, \
    no two drawn the same in the chrome or in the cells)" bad.isEmpty s!"{bad}"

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
  nameLikeInputChecks check
  recordChecks check
  scrollChecks check
  sizeChecks check
  labelChecks check
  labelEdgeChecks check
  drawnApartChecks check
  invisibleLabelChecks check
  visibleNameChecks check

end LeanTests.QuitRuleChecks
