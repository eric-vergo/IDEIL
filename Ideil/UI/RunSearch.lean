/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.RunPanel
import Ideil.UI.RunNav
import Ideil.Core.Text
import Ideil.UI.Debounce
import Ideil.UI.FileTree
import Ideil.UI.Panel
import Ideil.UI.Search

/-!
# Find and Replace in Files: reducer

`findInFiles` (Alt-Shift-F or Ctrl-K Ctrl-F, and Ctrl-Shift-F in the GUI) asks for the query in a
QuickPick input. The input is pre-filled with a one-line selection, or otherwise the last search or
find query. Then the command emits `AppJob.searchFiles` with a new id, and shows the Search tab of
the panel (`Searching…` until the first hit).

* The job gives its hits in batches when it runs (`AppMsg.searchBatch`, `Search.addBatch`). The list
  and the count of the tab grow. The buffer hits of the open documents take the place of their disk
  hits.
* `searchMsg` takes the batches and `AppMsg.searchDone` for the running id only, and removes the
  answers of an older search. At the end, it merges in the open buffers as they are then
  (`Search.merge`).
* The list has at most `Search.cap` hits (20,000, the `search.maxResults` of VS Code).

`replaceInFiles` (the palette, and Ctrl-Shift-H in the GUI) always asks for the query (pre-filled
and selected), then for the replacement, then confirms in a dialog:
`Replace "q" → "r": N matches in M files?` with `[Replace N] [Cancel]` (`replaceConfirmText`).

* Open documents change through `State.edit` (one undo step each). Tabs open read-only do not
  change (`readOnlyPlan`); the dialog counts their matches and names them on a second line.
* The other files go to the shell as `AppJob.replaceInFiles`. Its answer (`replacedOnDisk`) gives
  the message `Replaced N matches in M files`, and then the search runs again. The message names
  each file in which the replace did not replace all the matches, with the reason
  (`notChangedText`). The matches replaced and the matches named add up to the dialog's count.
* `SearchState.phase` keeps the prompt steps. Each step is a QuickPick input whose Enter runs the
  command again with `pickAccepted?` set (as rename does).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- The state of the Search tab. -/
def search (s : State) : SearchState := s.panel.search

/-- `s` with `f` applied to the state of the Search tab. -/
def setSearch (s : State) (f : SearchState → SearchState) : State :=
  { s with panel := { s.panel with search := f s.panel.search } }

/-- The open documents inside `root`, as (absolute path, buffer lines, tab index). -/
def openSearchDocs (s : State) (root : System.FilePath) :
    Array (System.FilePath × Array String × Nat) :=
  s.docs.zipIdx.filterMap fun (d, i) =>
    let abs := Path.absOf d.doc.path s.tree.cwd
    if d.doc.loadError.isNone && Path.isStrictlyUnder abs root then
      some (abs, d.buf.lines, i) else none

/-- Shows the Search tab of the panel. -/
def showSearchTab (s : State) : State :=
  let s :=
    { s with build := { s.build with visible := true }, panel := { s.panel with tab := .search } }
  if (layout s).panel.h == 0 then s.withMessage s.panelTooSmallMsg
  else { s with focus := .panel }

/-- Starts a search for `q` with the options of the Search tab. IDEiL will remove the answer of the
previous search. IDEiL reports an invalid regular expression, and does not search for it. -/
def startSearch (s : State) (q : String) : State × Array Cmd :=
  if q.isEmpty then s.say "Nothing to search for" else
  let sq := { s.search.toQuery with text := q }
  if let some e := sq.error? then
    ((s.setSearch fun st =>
      { st with query := q, hits := #[], truncated := false, running := none }).showSearchTab
      |> fun s => s.withMessage s!"Invalid regular expression: {e}", #[]) else
  let id := s.search.nextId
  let root := s.tree.rootOrCwd
  -- the open documents are searched in their buffers here; their hits join the list in path
  -- order as the job's batches pass them
  let docs := s.openSearchDocs root
  let pendingOpen := Search.sortHits <| docs.foldl (init := #[]) fun acc (p, lines, _) =>
    acc ++ (Search.inLines p lines sq).1
  let s := s.setSearch fun st =>
    { st with query := q, hits := #[], truncated := false, running := some id, nextId := id + 1,
              root := root, openPaths := docs.map (·.1), pendingOpen, filesDone := 0,
              filesTotal := 0 }
  let pn := s.panel.dropView .search
  let s := { s with panel := { pn with searchSel := 0, searchScroll := 0 } }
  (s.showSearchTab, #[.io (.searchFiles id root sq)])

/-! ### The toggles of the Search tab -/

/-- `Search: Toggle Match Case` (smart → on → off → smart), `… Whole Word` and
`… Regular Expression` (the `Aa`, `ab` and `.*` of the Search tab). The last search runs again with
the new options. -/
def searchToggle (s : State) (c : Command) : State × Array Cmd :=
  let st := s.search
  let st := match c with
    | .searchToggleCase =>
      { st with matchCase := match st.matchCase with
        | none => some true | some true => some false | some false => none }
    | .searchToggleWord => { st with wholeWord := !st.wholeWord }
    | _ => { st with regex := !st.regex }
  let s := s.setSearch fun _ => st
  let msg := match c with
    | .searchToggleCase => s!"Search: match case {match st.matchCase with
        | some true => "on" | some false => "off" | none => "smart"}"
    | .searchToggleWord => s!"Search: whole word {if st.wholeWord then "on" else "off"}"
    | _ => s!"Search: regular expression {if st.regex then "on" else "off"}"
  if st.query.isEmpty then s.say msg else
  let (s, cs) := s.startSearch st.query
  (if s.message.isEmpty || s.message.startsWith "Invalid" then s else s.withMessage msg, cs)

/-- The title of the query step of Find in Files. -/
def findInFilesPrompt : String := "Find in Files (Enter searches, Esc cancels)"
/-- The title of the query step of Replace in Files, which tells what the query is for. -/
def replaceInFilesPrompt : String := "Replace in Files: find (Enter continues, Esc cancels)"

/-- The query box: a one-line selection, otherwise the last search, otherwise the last query of the
find bar. -/
def openSearchQuery (s : State) (thenReplace : Bool) : State :=
  let sel := match s.selection? with
    | some (a, b) => if a.line == b.line then some (s.buf.textRange a b) else none
    | none => none
  let q := sel.getD (if s.search.query.isEmpty then s.findLast else s.search.query)
  let s := s.setSearch fun st => { st with phase := .askQuery thenReplace }
  let c := if thenReplace then Command.replaceInFiles else .findInFiles
  (s.openQuickPick
    (.input
      (if thenReplace then
        replaceInFilesPrompt else findInFilesPrompt) fun _ => some c) (query := q)).withInputRow
    (if thenReplace then "[Replace]" else "[Search]")

/-- The query step of Find in Files is open: its text, or otherwise `none`. The steps of Replace in
Files never search by themselves. -/
def findQueryBox? (s : State) : Option String :=
  match s.overlay with
  | some (.quickPick q) =>
    match q.effMode, s.search.phase with
    | .input p _, .askQuery false => if p == findInFilesPrompt then some q.query else none
    | _, _ => none
  | _ => none

/-- Search as you type (the `search.searchOnType` of VS Code). This runs on each tick and after each
key:

* IDEiL searches for the text of the query box `Search.typeDelayMs` after its last change. The newer
  search stops the older one.
* An empty box stops the search, and clears the list.
* The focus stays in the box. -/
def searchTypeTick (s : State) : State × Array Cmd :=
  match s.findQueryBox? with
  | none => ({ s with searchTyped? := none }, #[])
  | some cur =>
    if cur.isEmpty then
      let stop : Array Cmd := if s.search.running.isSome then #[.io .searchCancel] else #[]
      ({ s with searchTyped? := none }.setSearch fun st =>
        if st.query.isEmpty && st.running.isNone then st else
        { st with query := "", hits := #[], truncated := false, running := none, openPaths := #[],
                  pendingOpen := #[], filesDone := 0, filesTotal := 0 }, stop)
    else
    match Debounce.decide (cur == s.search.query) s.searchTyped? cur s.nowMs Search.typeDelayMs
        false with
    | .idle => (s, #[])
    | .clearPending => ({ s with searchTyped? := none }, #[])
    | .wait p => ({ s with searchTyped? := some p }, #[])
    | .save =>
      let (s', cs) := { s with searchTyped? := none }.startSearch cur
      ({ s' with focus := s.focus }, cs)

/-- Alt-Shift-F: asks for the query. On Enter, it searches at once. The pending wait of a typed
search is removed. A newer search replaces a search that already runs, typed or not, as the Enter of
VS Code searches again. -/
def findInFilesCmd (s : State) : State × Array Cmd :=
  match s.pickAccepted? with
  | some q =>
    let s := { s with pickAccepted? := none, searchTyped? := none }.setSearch
      (fun st => { st with phase := .idle })
    s.startSearch q
  | none => (s.openSearchQuery false, #[])

/-- What a replace changes. These are the hits of the open documents (from their buffers, each with
its tab index). Also the hits in files that are not open (from the last search). -/
def replacePlan (s : State) : Array (Nat × Array SearchHit) × Array SearchHit :=
  let st := s.search
  let docs := s.openSearchDocs st.root
  let bufs := docs.filterMap fun (p, lines, i) =>
    if (s.docs[i]?.map (·.readOnly)).getD true then none else
    let (hs, _) := Search.inLines p lines st.toQuery Find.cap
    if hs.isEmpty then none else some (i, hs)
  -- a file open in the other editor group is replaced in its buffer (`otherPlan`)
  let others := ((s.other?.map (·.docs)).getD #[]).map fun d => Path.absOf d.doc.path s.tree.cwd
  let disk := st.hits.filter fun h => !docs.any (·.1 == h.path) && !others.contains h.path
  (bufs, disk)

/-- The buffer hits of the other editor group (its tab indices). -/
def otherPlan (s : State) : Array (Nat × Array SearchHit) :=
  if s.isSplit then s.swapped.replacePlan.1 else #[]

/-- The part of `otherPlan` whose files the focused group's tabs that can be written do not hold
(`replacePlan`'s first part): a file open in both groups is one file, counted with the matches of
the focused group's tab. -/
def otherOnlyPlan (s : State) : Array (Nat × Array SearchHit) :=
  let mine := s.replacePlan.1.filterMap fun (_, hs) => hs[0]?.map (·.path)
  s.otherPlan.filter fun (_, hs) => !(hs[0]?.any fun h => mine.contains h.path)

/-- The hits in the read-only tabs of the focused group (inside the root of the search), from their
buffers. -/
def readOnlyHits (s : State) : Array SearchHit :=
  let st := s.search
  (s.openSearchDocs st.root).foldl (init := #[]) fun acc (p, lines, i) =>
    if (s.docs[i]?.map (·.readOnly)).getD true then
      acc ++ (Search.inLines p lines st.toQuery Find.cap).1 else acc

/-- The files open only in read-only tabs, in either editor group, with their matches: a replace
does not change them (`replacePlan` leaves them out of both parts). Each is a `NotReplaced` with the
reason `open read-only`. A file that is also open in a tab that can be written is replaced in that
tab, and is not in the list. -/
def readOnlyPlan (s : State) : Array NotReplaced :=
  let writable (t : State) := (t.openSearchDocs t.search.root).filterMap fun (p, _, i) =>
    if (t.docs[i]?.map (·.readOnly)).getD true then none else some p
  let w := writable s ++ (if s.isSplit then writable s.swapped else #[])
  let mine := s.readOnlyHits
  let theirs := if s.isSplit then s.swapped.readOnlyHits else #[]
  -- a file read-only in both groups counts one time
  let ro := mine ++ theirs.filter fun h => !mine.any (·.path == h.path)
  (Search.byFile (ro.filter fun h => !w.contains h.path)).map fun (p, hs) =>
    { path := p, missed := hs.size, planned := hs.size, why := "open read-only" }

open Ideil.Core.Text (plural)

/-- The most characters that the message of a replace shows of one file name. -/
def nameMax : Nat := 48

/-- The most characters that the prompt and the dialog of a replace show of its query or its
replacement. -/
def queryMax : Nat := 60

/-- The text `t` cut to at most `max` characters and made visible-safe. A text of more than `max`
characters keeps its first `max / 2 - 1` and its last `max / 2` characters, with `…` between them.
Each control character shows as its picture, and each invisible or bidirectional character as its
marker (`Ideil.Term.Screen.safeText`, the text that the GUI draws outside the cells). Thus the text
is the same in the terminal and in the GUI, and it holds no line break. -/
def shownText (max : Nat) (t : String) : String :=
  let n := t.length
  let t := if n ≤ max then t
    else (t.take (max / 2 - 1)).copy ++ "…" ++ (t.drop (n - max / 2)).copy
  Ideil.Term.Screen.safeText t

/-- The file `p` as the message and the dialog of a replace name it: the path relative to `root`,
at most `nameMax` characters, visible-safe (`shownText`). -/
def shownName (root p : System.FilePath) : String :=
  shownText nameMax (Path.relToOr p root)

/-- A query or a replacement `t` as the prompt and the dialog of Replace in Files show it: at most
`queryMax` characters, visible-safe (`shownText`). -/
def shownQuery (t : String) : String := shownText queryMax t

/-- At most three names (`shownName`), then `and N more`. -/
def namesText (root : System.FilePath) (ps : Array System.FilePath) : String :=
  let named := (ps.extract 0 3).toList.map (shownName root)
  ", ".intercalate named ++ (if ps.size > 3 then s!", and {ps.size - 3} more" else "")

/-- The message when the Save All of a quit question did not save every tab, so IDEiL does not
quit: `Not saved, IDEiL stays open: <name> (<reason>), …`. It names at most three tabs of `failed`
(each name cut as `shownName` cuts one, each reason past `queryMax` characters, both visible-safe),
then `, and N more`. When `failed` names no tab, it gives `left`, the count of the tabs that are
still unsaved. -/
def notSavedQuitText (failed : Array (String × String)) (left : Nat) : String :=
  let entry (e : String × String) := s!"{shownText nameMax e.1} ({shownText queryMax e.2})"
  let named := (failed.extract 0 3).toList.map entry
  let more := if failed.size > 3 then s!", and {failed.size - 3} more" else ""
  if failed.isEmpty then
    s!"Not saved, IDEiL stays open: {Ideil.Core.Text.plural left "tab" "tabs"} with unsaved changes"
  else s!"Not saved, IDEiL stays open: {", ".intercalate named}{more}"

/-- One file of the message of a replace (`notChangedText`): its name (`shownName`) and, in
brackets, the reason. Before the reason: `k of n matches: ` when IDEiL replaced the other matches
of the file, `k matches: ` when it replaced none of more than one. -/
def notReplacedEntry (root : System.FilePath) (e : NotReplaced) : String :=
  let count := if e.missed < e.planned then s!"{e.missed} of {plural e.planned "match" "matches"}: "
    else if e.missed > 1 then s!"{e.missed} matches: " else ""
  s!"{shownName root e.path} ({count}{e.why})"

/-- The end of the message of a replace for the files in which it did not replace all the matches:
empty when there are none, else `; not replaced: <file> (<reason>), …`. The files partly replaced
come first, then the others in path order. The message names at most three files
(`notReplacedEntry`), then says how many more files there are and how many matches they hold
(`, and 2 more (3 matches)`). Thus the matches replaced and the matches that the message accounts
for add up to the count of the confirmation. -/
def notChangedText (root : System.FilePath) (skipped : Array NotReplaced) : String :=
  if skipped.isEmpty then "" else
  let partly (e : NotReplaced) := e.missed < e.planned
  let sorted := skipped.qsort fun a b =>
    (partly a && !partly b) || (partly a == partly b && a.path.toString < b.path.toString)
  let named := (sorted.extract 0 3).toList.map (notReplacedEntry root)
  let rest := sorted.extract 3 sorted.size
  let more := if rest.isEmpty then "" else
    s!", and {rest.size} more ({plural (rest.foldl (· + ·.missed) 0) "match" "matches"})"
  s!"; not replaced: {", ".intercalate named}{more}"

/-- The message at the end of a replace: `Replaced N matches in M files`, then the files that it
did not replace all of (`notChangedText`). -/
def replacedText (root : System.FilePath) (hits files : Nat) (skipped : Array NotReplaced) :
    String :=
  s!"Replaced {plural hits "match" "matches"} in {plural files "file" "files"}" ++
    notChangedText root skipped

/-- The confirmation prompt: its lines and the matches that the replace changes, or the reason
that there is nothing to replace.

* The first line, `Replace "q" → "r": N matches in M files?`, counts every match of the plan:
  the tabs that can be written, the files on disk, and the tabs open read-only.
* When some of these are in tabs open read-only (`readOnlyPlan`), a second line says how many and
  names the files: `Not replaced (open read-only): K matches in <files>`.
* The number is `N - K`, the matches that the replace changes (the button `Replace N - K`). -/
def replaceConfirmText (s : State) : Except String (Array String × Nat) :=
  if s.search.running.isSome then
    .error "The search is still running; try again when it is done" else
  let (bufs, disk) := s.replacePlan
  -- a file open in both groups counts one time (`otherOnlyPlan`)
  let bufs := bufs ++ s.otherOnlyPlan
  let ro := s.readOnlyPlan
  let k := ro.foldl (· + ·.missed) 0
  let n := bufs.foldl (· + ·.2.size) 0 + disk.size
  let m := bufs.size + Search.fileCount disk
  let roText := s!"{plural k "match" "matches"} in {namesText s.search.root (ro.map (·.path))}"
  if n == 0 then
    .error (s!"No matches for {shownQuery s.search.query} to replace" ++
      if k == 0 then "" else s!"; not replaced (open read-only): {roText}") else
  -- the confirmation names the query and the replacement (bounded and visible-safe)
  let first := s!"Replace \"{shownQuery s.search.query}\" → \"{shownQuery s.search.replacement}\": \
    {plural (n + k) "match" "matches"} in {plural (m + ro.size) "file" "files"}?"
  .ok ((#[first] : Array String) ++
    (if ro.isEmpty then #[] else #[s!"Not replaced (open read-only): {roText}"]), n)

/-- The buffer part of a replace: tabs `bufs` of the focused group (one undo step each, with the
hits replaced one time for each buffer). The value is the state, the commands of the active tab, the
matches and the replaced files. -/
def replaceInBufs (s : State) (bufs : Array (Nat × Array SearchHit)) (r : String) :
    State × Array Cmd × Nat × Nat := Id.run do
  let active := s.active
  let mut s := s
  let mut cmds : Array Cmd := #[]
  let mut nb := 0
  let mut fb := 0
  for (i, hs) in bufs do
    s := { s with active := i }
    s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
    -- the tab's text with the hits replaced, and how many were
    let (lines, k) := Search.replaceHits s.buf.lines hs r s.search.toQuery
    let (s', cs) := s.edit (fun b =>
      let b' := { b with lines }
      b'.setCursor (b'.clamp b.cur)) .other
    -- (the edit moved the tab's version tag itself, `EditorDoc.withText`, also for a tab that is
    -- not shown, which no `Cmd.docChanged` reaches)
    s := s'.modifyDoc fun d => { d with undo := d.undo.breakGroup }
    if i == active then cmds := cmds ++ cs
    nb := nb + k
    fb := fb + 1
  return ({ s with active }, cmds, nb, fb)

/-- Replaces in the open documents (one undo step each), and sends the rest to the shell. -/
def doReplace (s : State) : State × Array Cmd := Id.run do
  let r := s.search.replacement
  let (bufs, disk) := s.replacePlan
  let ro := s.readOnlyPlan
  -- the other editor group's open files first, in their buffers; a file that the focused group
  -- also holds is replaced in both tabs and counted one time, with the focused group's matches
  let only := s.otherOnlyPlan
  let shared := s.otherPlan.filter fun (i, _) => !only.any (·.1 == i)
  let (s, nb0, fb0) := if only.isEmpty then (s, 0, 0) else
    let (s2, _, n, f) := s.swapped.replaceInBufs only r
    (s2.swapped, n, f)
  let s := if shared.isEmpty then s else (s.swapped.replaceInBufs shared r).1.swapped
  -- then the focused group's
  let (s, cmds, n1, f1) := s.replaceInBufs bufs r
  let (nb, fb) := (nb0 + n1, fb0 + f1)
  let mut s := s
  if disk.isEmpty then
    let s1 := s.withMessage (replacedText s.search.root nb fb ro)
    let (s2, c) := s1.startSearch s1.search.query
    return (s2, cmds ++ c)
  let id := s.search.nextId
  s := s.setSearch fun st =>
    { st with nextId := id + 1, pendingReplace := some (id, nb, fb, ro) }
  return (s.withMessage "Replacing in files…",
    cmds.push (.io (.replaceInFiles id s.search.root disk r s.search.toQuery)))

/-- Replace in Files: the query (always asked, pre-filled), the replacement, the confirmation, and
then the replace. -/
def replaceInFilesCmd (s : State) : State × Array Cmd :=
  match s.pickAccepted? with
  | none =>
    -- always show the query step, pre-filled (selected) with the current
    -- query, so a replace never silently reuses an old search
    (s.openSearchQuery true, #[])
  | some t =>
    let s := { s with pickAccepted? := none }
    match s.search.phase with
    | .askQuery _ =>
      -- the same query with a finished search: keep its hits, no new search
      let (s, cs) := if t == s.search.query && s.search.running.isNone && !s.search.query.isEmpty
        then (s, #[]) else s.startSearch t
      let s := s.setSearch fun st => { st with phase := .askReplacement }
      let title := s!"Replace {shownQuery t} in files with (Enter continues, Esc cancels)"
      ((s.openQuickPick (.input title fun _ => some .replaceInFiles)
          (query := s.search.replacement)).withInputRow "[Replace]", cs)
    | .askReplacement | .idle =>
      let s := s.setSearch fun st => { st with replacement := t }
      match s.replaceConfirmText with
      | .error e => ({ (s.setSearch fun st => { st with phase := .idle }) with message := e }, #[])
      | .ok (body, n) =>
        -- a dialog with `[Replace N] [Cancel]` (Enter confirms, Esc cancels, as the input did)
        let s := s.setSearch fun st => { st with phase := .confirm }
        (s.openDialog { title := "Replace in Files", body,
                        buttons := #[(s!"Replace {n}", .replaceAll), ("Cancel", .cancel)] }, #[])
    | .confirm =>
      (s.setSearch fun st => { st with phase := .idle }).doReplace

/-- The answers of the search and replace jobs, or `none` for other messages. Stale ids are removed.
-/
def searchMsg (s : State) (m : AppMsg) : Option (State × Array Cmd) :=
  match m with
  | .mentions msg name n =>  -- completes the references / rename message
    some (if s.message == msg then s.withMessage (State.mentionsText msg name n) else s, #[])
  | .searchBatch id hits upTo done total =>
    if s.search.running != some id then some (s, #[]) else
    some (s.setSearch (Search.addBatch · hits upTo done total), #[])
  | .searchDone id hits truncated =>
    if s.search.running != some id then some (s, #[]) else
    let st := s.search
    -- the batches' list with the rest, then the open buffers as they are now
    let disk := st.hits ++ hits.filter (!st.openPaths.contains ·.path) ++ st.pendingOpen
    let docs := (s.openSearchDocs st.root).map fun (p, lines, _) => (p, lines)
    let (hs, cut) := Search.merge disk docs st.toQuery
    let s := s.setSearch fun st =>
      { st with hits := hs, truncated := st.truncated || truncated || cut, running := none,
                pendingOpen := #[], openPaths := #[] }
    let n := s.panel.search.hits.size
    let s := { s with panel := { s.panel with searchSel := min s.panel.searchSel (n - min n 1) } }
    -- a search that ends while its results are not on screen (the panel closed or on another
    -- tab) says so on the message line, a toast while the status bar is hidden
    let shown := s.build.visible && s.panel.tab == .search
    some (if shown then s else
      s.withMessage s!"Search finished: {plural n "result" "results"}{if s.search.truncated then
        " (cut short)" else ""}", #[])
  | .replacedOnDisk id files hits skipped =>
    match s.search.pendingReplace with
    | some (pid, nb, fb, ro) =>
      if pid != id then some (s, #[]) else
      let s := s.setSearch fun st => { st with pendingReplace := none }
      let s := s.withMessage (replacedText s.search.root (nb + hits) (fb + files) (ro ++ skipped))
      some (s.startSearch s.search.query)
    | none => some (s, #[])
  | _ => none

end State

namespace RunSearch

/-- Find and Replace in Files, Search: Run Last Search Again, and the toggles of the Search tab. The
value is `none` for the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .searchAgain =>
    if s.panel.search.query.isEmpty then some (s.say "No search to run again (Find in Files first)")
    else some (s.startSearch s.panel.search.query)
  | .findInFiles => some s.findInFilesCmd
  | .replaceInFiles => some s.replaceInFilesCmd
  | .searchToggleCase | .searchToggleWord | .searchToggleRegex => some (s.searchToggle c)
  | _ => none

end RunSearch

end Ideil.UI
