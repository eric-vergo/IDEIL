/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The quit rule: unsaved text is never lost without a word

At every quit, each piece of unsaved text (an unsaved tab, the Scratchpad's input) must be in one of
three places before IDEiL ends: a saved file, a current recovery copy (written at the quit and read
back), or a quit dialog that named it and that the user answered. This module is the pure part of
that rule. The shell gives it what each item's copy holds after the writes of the quit
(`Ideil/UI/App/Files.lean`, `quitEntries`), and the record of what the open quit dialog named
(`State.quitNamed`).

* `mustName`: the items that the quit must name before it goes on, because the record does not
  name them and they have no current copy. The shell then opens the no-recovery-copy dialog for
  them, and the quit waits for the user.
* `removes`: the items whose copies the quit removes. These are exactly the items the record
  names, whose changes the user chose to discard. The shell removes the copies of these
  (`quitChecked`).
* `keeps`: the items whose copies the quit keeps for the next start (each other item). The shell
  writes and checks the copies of these, and keeps them (`quitChecked`).
* `listed`: the order a dialog lists items in (the Scratchpad's input first), and
  `Named.ofItems`: the record of exactly the items a dialog lists.
* `labels`: the name each unsaved tab is listed by, the shortest end of its path that tells it apart
  from the other tabs (as VS Code's tab labels do), shortened in the middle with `…` when it is
  long (`shortenMiddle`).

The record is taken when the dialog opens, never when a button is pressed: a copy write that fails
while the dialog is open does not make the dialog name something it did not show.

## Main definitions

* `Item`, `Copy`, `Entry`, `Named`: the items, what their copies hold, the record.
* `mustName`, `removes`, `keeps`, `Named.union`, `Named.ofItems`, `listed`, `labels`.
-/

namespace Ideil.UI.QuitRule

/-- A piece of unsaved text at a quit: the tab of a file or of an untitled buffer (by the path or
name of its tab, `Document.path`, which also names its copy), or the Scratchpad's input. -/
inductive Item where
  /-- The unsaved tab whose `Document.path` is `path`. -/
  | tab (path : String)
  /-- The Scratchpad's unrun input. -/
  | input
deriving BEq, DecidableEq, Repr, Inhabited

/-- What the recovery copy of an item holds after the writes of the quit. -/
inductive Copy where
  /-- Written durably at the quit with the item's current text, and read back the same. -/
  | current
  /-- A copy with an older text: the write of the current text did not finish. -/
  | stale
  /-- The last write failed or was refused (a folder that cannot be written, a full disk). -/
  | failed
  /-- No copy can exist: copies are off, there is no recovery folder, the name cannot name a copy,
  the text is too large, or the file could not be read. -/
  | none
deriving BEq, DecidableEq, Repr, Inhabited

/-- One unsaved item at a quit: what it is, the name a dialog gives it, what its copy holds, and
why that copy is not current (empty when it is). -/
structure Entry where
  /-- The item. -/
  item : Item
  /-- Its name in a dialog (the tab's name, or `State.scratchInputName`). -/
  name : String
  /-- What its recovery copy holds. -/
  copy : Copy
  /-- Why its copy is not current, as a dialog says it. -/
  why : String := ""
deriving BEq, Repr, Inhabited

/-- The record of what a quit dialog named when it opened: the unsaved tabs by their paths, and
whether it named the Scratchpad's input. The empty record names nothing (a quit that keeps every
unsaved buffer). -/
structure Named where
  /-- The paths of the tabs it named. -/
  tabs : Array String := #[]
  /-- True if it named the Scratchpad's input. -/
  input : Bool := false
deriving BEq, Repr, Inhabited

/-- The record that names exactly the items `is`: the paths of their tabs, in order, and the
Scratchpad's input when `is` holds it. A dialog's record is made by this function from the items
it lists (`State.quitItems`, `State.uncopiedQuit`). -/
def Named.ofItems (is : Array Item) : Named :=
  { tabs := is.filterMap fun | .tab p => some p | .input => none, input := is.contains .input }

/-- The entries of `es` in the order a dialog lists them: the Scratchpad's input first (a fixed
place that the list never scrolls away at its opening), then the tabs in the order of `es`. -/
def listed (es : Array Entry) : Array Entry :=
  es.filter (·.item == .input) ++ es.filter (·.item != .input)

/-- True if the record names nothing. -/
def Named.isEmpty (n : Named) : Bool := n.tabs.isEmpty && !n.input

/-- True if the record `n` names the item `i`. -/
def Named.has (n : Named) : Item → Bool
  | .tab p => n.tabs.contains p
  | .input => n.input

/-- The record that names what `n` names and each item of `es`. -/
def Named.union (n : Named) (es : Array Entry) : Named :=
  es.foldl (init := n) fun acc e => match e.item with
    | .tab p => if acc.tabs.contains p then acc else { acc with tabs := acc.tabs.push p }
    | .input => { acc with input := true }

/-- The items of `es` that the quit must name before it goes on: the record `named` does not name
them, and their copy is not current. When this is empty, every item is named or kept. -/
def mustName (named : Named) (es : Array Entry) : Array Entry :=
  es.filter fun e => !named.has e.item && e.copy != .current

/-- The items of `es` whose copies the quit removes: those the record `named` names (the user
chose to discard their changes). No other copy is removed. -/
def removes (named : Named) (es : Array Entry) : Array Item :=
  (es.filter fun e => named.has e.item).map (·.item)

/-- The items of `es` whose copies the quit keeps for the next start: those the record `named`
does not name. When `mustName named es` is empty, each of them has a current copy. -/
def keeps (named : Named) (es : Array Entry) : Array Item :=
  (es.filter fun e => !named.has e.item).map (·.item)

/-- The longest name a dialog or the message line gives an item, in characters (`shortenMiddle`). -/
def labelMax : Nat := 60

/-- `t` when it has at most `n` characters, else its first and last characters with `…` between
them, `n` characters in all (the end, which names the file, gets the extra one). A name is never
cut at its end without a mark. -/
def shortenMiddle (n : Nat) (t : String) : String :=
  if t.length ≤ n || n == 0 then t else
  let keep := n - 1
  let tail := (keep + 1) / 2
  (t.take (keep - tail)).toString ++ "…" ++ (t.drop (t.length - tail)).toString

/-- The last `k` components of the path `p` (split at `/`, empty components dropped), joined by
`/`. -/
def lastParts (p : String) (k : Nat) : String :=
  let cs := (p.splitOn "/").filter (!·.isEmpty)
  "/".intercalate (cs.drop (cs.length - min cs.length k))

/-- The names of the tabs whose paths (or untitled names) are `ps`, in order: each the last
component of its path, or, when another path of `ps` ends in the same component, the shortest end
of its path (`lastParts`) that no other path of `ps` ends in (`a.lean` and `sub/a.lean` are listed
as `proj/a.lean` and `sub/a.lean`, as VS Code's tab labels tell two tabs of one name apart), each
shortened in the middle to `labelMax` characters (`shortenMiddle`). Two equal paths keep their
whole path. -/
def labels (ps : Array String) : Array String :=
  ps.mapIdx fun i p =>
    let others := (ps.toList.zipIdx.filter fun (_, j) => j != i).map (·.1)
    let depth := ((p.splitOn "/").filter (!·.isEmpty)).length
    let k := ((List.range depth).map (· + 1)).find? (fun k =>
      others.all fun o => lastParts o k != lastParts p k) |>.getD depth
    shortenMiddle labelMax (lastParts p (max 1 k))

end Ideil.UI.QuitRule
