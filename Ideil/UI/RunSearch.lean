/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.RunPanel
import Ideil.UI.RunNav
import Ideil.Core.Text
import Ideil.UI.Debounce

/-!
# Find / Replace in Files: reducer

`findInFiles` (Alt-Shift-F, Ctrl-K Ctrl-F; GUI Ctrl-Shift-F) asks for the query in a QuickPick
input (pre-filled with a one-line selection, else the last search or find query), then emits
`AppJob.searchFiles` with a fresh id and shows the panel's Search tab (`Searching…` until the
first hit). The job hands its hits on in batches while it runs (`AppMsg.searchBatch`,
`Search.addBatch`: the list and the tab's count grow, the open documents' buffer hits take the
place of their disk hits); `searchMsg` takes the batches and `AppMsg.searchDone` for the running id
only (an older search's answers are dropped), merging the open buffers in as they are at the end
(`Search.merge`). At most `Search.cap` (20,000, VS Code's `search.maxResults`) hits are listed.

`replaceInFiles` (palette, GUI Ctrl-Shift-H) asks for the query when there is none, then for the
replacement, then `Replace N matches in M files? (Enter confirms, Esc cancels)`. Open documents
are changed through `State.edit` (one undo step each); the other files go to the shell as
`AppJob.replaceInFiles`, whose answer (`replacedOnDisk`) gives the message
`Replaced N matches in M files`, after which the search runs again. The prompt steps are kept in
`SearchState.phase`; each step is a QuickPick input whose Enter runs the command again with
`pickAccepted?` set (as rename does).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- The Search tab's state. -/
def search (s : State) : SearchState := s.panel.search

/-- `s` with `f` applied to the Search tab's state. -/
def setSearch (s : State) (f : SearchState → SearchState) : State :=
  { s with panel := { s.panel with search := f s.panel.search } }

/-- The open documents inside `root`, as (absolute path, buffer lines, tab index). -/
def openSearchDocs (s : State) (root : System.FilePath) :
    Array (System.FilePath × Array String × Nat) :=
  s.docs.zipIdx.filterMap fun (d, i) =>
    let abs := Path.absOf d.doc.path s.tree.cwd
    if d.doc.loadError.isNone && Path.isStrictlyUnder abs root then
      some (abs, d.buf.lines, i) else none

/-- Show the panel's Search tab. -/
def showSearchTab (s : State) : State :=
  let s :=
    { s with build := { s.build with visible := true }, panel := { s.panel with tab := .search } }
  if (layout s).panel.h == 0 then s.withMessage s.panelTooSmallMsg
  else { s with focus := .panel }

/-- Start a search for `q` with the Search tab's options (the previous one's answer will be
dropped). An invalid regular expression is reported and not searched. -/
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

/-! ### The Search tab's toggles -/

/-- `Search: Toggle Match Case` (smart → on → off → smart), `… Whole Word`, `… Regular
Expression` (the Search tab's `Aa` `ab` `.*`); the last search runs again with the new options. -/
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

/-- The query step's title of Find in Files. -/
def findInFilesPrompt : String := "Find in Files (Enter searches, Esc cancels)"
/-- The query step's title of Replace in Files, which says what the query is for. -/
def replaceInFilesPrompt : String := "Replace in Files: find (Enter continues, Esc cancels)"

/-- The query box: a one-line selection, else the last search, else the find bar's last query. -/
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

/-- Find in Files' query step is open: its text, else `none` (Replace in Files' steps never
search by themselves). -/
def findQueryBox? (s : State) : Option String :=
  match s.overlay with
  | some (.quickPick q) =>
    match q.effMode, s.search.phase with
    | .input p _, .askQuery false => if p == findInFilesPrompt then some q.query else none
    | _, _ => none
  | _ => none

/-- Search as you type (VS Code's `search.searchOnType`), run on every tick and after each key:
the query box's text is searched `Search.typeDelayMs` after it last changed, the older search
stopped by the newer; an empty box stops the search and clears the list. Focus stays in the box. -/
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

/-- Alt-Shift-F: ask for the query; on Enter, search at once (the pending wait of a typed search
dropped; a search already running, typed or not, is replaced by the newer one, as VS Code's Enter
searches again). -/
def findInFilesCmd (s : State) : State × Array Cmd :=
  match s.pickAccepted? with
  | some q =>
    let s := { s with pickAccepted? := none, searchTyped? := none }.setSearch
      (fun st => { st with phase := .idle })
    s.startSearch q
  | none => (s.openSearchQuery false, #[])

/-- What a replace changes: the open documents' hits (from their buffers, tab index with each)
and the hits in files that are not open (from the last search). -/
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

/-- The other editor group's buffer hits (its tab indices). -/
def otherPlan (s : State) : Array (Nat × Array SearchHit) :=
  if s.isSplit then s.swapped.replacePlan.1 else #[]

open Ideil.Core.Text (plural)

/-- The confirmation prompt (`none`: nothing to replace, with the reason). -/
def replaceConfirmText (s : State) : Except String (String × Nat) :=
  if s.search.running.isSome then
    .error "The search is still running; try again when it is done" else
  let (bufs, disk) := s.replacePlan
  let bufs := bufs ++ s.otherPlan
  let n := bufs.foldl (· + ·.2.size) 0 + disk.size
  let m := bufs.size + Search.fileCount disk
  if n == 0 then .error s!"No matches for {s.search.query} to replace" else
  -- the confirmation names the query and the replacement
  .ok
    (s!"Replace \"{s.search.query}\" → \"{s.search.replacement}\": \
      {plural n "match" "matches"} in {plural m "file" "files"}?", n)

/-- The buffer part of a replace: tabs `bufs` of the focused group (one undo step each). -/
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
    let (s', cs) := s.edit (fun b =>
      let (lines, _) := Search.replaceHits b.lines hs r s.search.toQuery
      let b' := { b with lines }
      b'.setCursor (b'.clamp b.cur)) .other
    let (_, k) := Search.replaceHits s.buf.lines hs r s.search.toQuery
    s := s'.modifyDoc fun d => { d with undo := d.undo.breakGroup }
    if i == active then cmds := cmds ++ cs
    nb := nb + k
    fb := fb + 1
  return ({ s with active }, cmds, nb, fb)

/-- Replace in the open documents (one undo step each) and send the rest to the shell. -/
def doReplace (s : State) : State × Array Cmd := Id.run do
  let r := s.search.replacement
  let (bufs, disk) := s.replacePlan
  -- the other editor group's open files first, in their buffers
  let other := s.otherPlan
  let (s, nb0, fb0) := if other.isEmpty then (s, 0, 0) else
    let (s2, _, n, f) := s.swapped.replaceInBufs other r
    (s2.swapped, n, f)
  let active := s.active
  let mut s := s
  let mut cmds : Array Cmd := #[]
  let mut nb := nb0
  let mut fb := fb0
  for (i, hs) in bufs do
    s := { s with active := i }
    s := s.modifyDoc fun d => { d with undo := d.undo.breakGroup }
    let (s', cs) := s.edit (fun b =>
      let (lines, _) := Search.replaceHits b.lines hs r s.search.toQuery
      let b' := { b with lines }
      b'.setCursor (b'.clamp b.cur)) .other
    let (_, k) := Search.replaceHits s.buf.lines hs r s.search.toQuery
    s := s'.modifyDoc fun d => { d with undo := d.undo.breakGroup }
    if i == active then cmds := cmds ++ cs
    nb := nb + k
    fb := fb + 1
  s := { s with active }
  if disk.isEmpty then
    let s1 := s.withMessage s!"Replaced {plural nb "match" "matches"} in {plural fb "file" "files"}"
    let (s2, c) := s1.startSearch s1.search.query
    return (s2, cmds ++ c)
  let id := s.search.nextId
  s := s.setSearch fun st => { st with nextId := id + 1, pendingReplace := some (id, nb, fb) }
  return (s.withMessage "Replacing in files…",
    cmds.push (.io (.replaceInFiles id s.search.root disk r s.search.toQuery)))

/-- Replace in Files: the query (when none), the replacement, the confirmation, then replace. -/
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
      ((s.openQuickPick (.input s!"Replace {t} in files with (Enter continues, Esc cancels)"
        fun _ => some .replaceInFiles) (query := s.search.replacement)).withInputRow "[Replace]",
          cs)
    | .askReplacement | .idle =>
      let s := s.setSearch fun st => { st with replacement := t }
      match s.replaceConfirmText with
      | .error e => ({ (s.setSearch fun st => { st with phase := .idle }) with message := e }, #[])
      | .ok (prompt, n) =>
        -- a dialog with `[Replace N] [Cancel]` (Enter confirms, Esc cancels, as the input did)
        let s := s.setSearch fun st => { st with phase := .confirm }
        (s.openDialog { title := "Replace in Files", body := #[prompt],
                        buttons := #[(s!"Replace {n}", .replaceAll), ("Cancel", .cancel)] }, #[])
    | .confirm =>
      (s.setSearch fun st => { st with phase := .idle }).doReplace

/-- The search and replace jobs' answers; `none` for other messages. Stale ids are dropped. -/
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
  | .replacedOnDisk id files hits =>
    match s.search.pendingReplace with
    | some (pid, nb, fb) =>
      if pid != id then some (s, #[]) else
      let s := s.setSearch fun st => { st with pendingReplace := none }
      let s := s.withMessage
        s!"Replaced {plural (nb + hits) "match" "matches"} in {plural (fb + files) "file" "files"}"
      some (s.startSearch s.search.query)
    | none => some (s, #[])
  | _ => none

end State

namespace RunSearch

/-- Find / Replace in Files, Search: Run Last Search Again and the Search tab's toggles; `none`
for the rest. -/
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
