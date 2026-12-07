/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Invisible
import Ideil.Term.Width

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
  long (`shortenMiddle`, which never cuts inside a code), with each character that is invisible, or
  that the display would draw as another character, written as `⟨U+200B⟩`
  (`Ideil.Core.Invisible.visibleName`), so two names that differ in such a character give different
  labels.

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

/-- The longest name a dialog or the message line gives an item, in display columns
(`shortenMiddle`). -/
def labelMax : Nat := 60

/-- The length of the code `⟨U+XXXX⟩` (`Ideil.Core.Invisible.visibleName`) that starts at index
`i` of `cs`: `⟨`, `U+`, four to six upper-case hex digits and `⟩`; 0 when no code starts there. -/
def codeAt (cs : Array Char) (i : Nat) : Nat := Id.run do
  unless cs[i]? == some '⟨' && cs[i + 1]? == some 'U' && cs[i + 2]? == some '+' do return 0
  let hex (c : Char) : Bool := c.isDigit || ('A' ≤ c && c ≤ 'F')
  let mut j := i + 3
  while j < cs.size && j < i + 9 && (cs[j]?.map hex).getD false do j := j + 1
  return if j - (i + 3) ≥ 4 && cs[j]? == some '⟩' then j + 1 - i else 0

/-- The glyphs of `t`, in order: each code `⟨U+XXXX⟩` (`codeAt`) as one glyph, and each other
character of nonzero display width (`Term.charWidth`) with the zero-width characters after it, so
a combining mark stays with its base. Zero-width characters at the start of `t` make a glyph of
their own. Thus a shortened name (`shortenMiddle`) never cuts inside a code. -/
def glyphs (t : String) : Array String := Id.run do
  let cs := t.toList.toArray
  let mut out : Array String := #[]
  let mut i := 0
  while i < cs.size do
    let k := codeAt cs i
    if k > 0 then
      out := out.push (String.ofList (cs.extract i (i + k)).toList)
      i := i + k
    else
      let c := cs[i]!
      if Ideil.Term.charWidth c == 0 && !out.isEmpty then
        out := out.modify (out.size - 1) (·.push c)
      else out := out.push c.toString
      i := i + 1
  return out

/-- The display columns of `t` (`Term.listWidth`: two for a wide character, none for a combining
mark). -/
def widthOf (t : String) : Nat := Ideil.Term.listWidth t.toList

/-- The longest run of glyphs of `gs` from its end whose columns are at most `w`, starting no
earlier than glyph `lo`: the index it starts at. -/
def tailFrom (gs : Array String) (w lo : Nat) : Nat := Id.run do
  let mut j := gs.size
  let mut used := 0
  while j > lo && used + widthOf gs[j - 1]! ≤ w do
    used := used + widthOf gs[j - 1]!
    j := j - 1
  return j

/-- The longest run of glyphs of `gs` from glyph `i` whose columns are at most `w`, ending no later
than glyph `hi`: the index it ends at. -/
def headTo (gs : Array String) (i w hi : Nat) : Nat := Id.run do
  let mut k := i
  let mut used := 0
  while k < hi && used + widthOf gs[k]! ≤ w do
    used := used + widthOf gs[k]!
    k := k + 1
  return k

/-- `t` when it takes at most `n` display columns (or `n` is 0), else its first and last glyphs
(`glyphs`) with `…` between them, at most `n` columns in all: the end, which names the file, gets
the extra column, and gets at least its last glyph when that fits in `n - 1` columns. A glyph is
never split (a combining mark stays with its base), and a name is never cut at its end without a
mark. -/
def shortenMiddle (n : Nat) (t : String) : String :=
  if n == 0 || widthOf t ≤ n then t else
  let gs := glyphs t
  let keep := n - 1
  let last := (gs.back?.map widthOf).getD 0
  let tailW := max ((keep + 1) / 2) (if last ≤ keep then last else 0)
  let j := tailFrom gs tailW 0
  let usedTail := widthOf (String.join (gs.extract j gs.size).toList)
  let k := headTo gs 0 (keep - usedTail) j
  String.join (gs.extract 0 k).toList ++ "…" ++ String.join (gs.extract j gs.size).toList

/-- The last `k` components of the path `p` (split at `/`, empty components dropped), joined by
`/`. -/
def lastParts (p : String) (k : Nat) : String :=
  let cs := (p.splitOn "/").filter (!·.isEmpty)
  "/".intercalate (cs.drop (cs.length - min cs.length k))

/-- The glyphs before which the labels of a group that `shortenMiddle` made equal keep some context
(`fromDiff`). -/
def diffContext : Nat := 4

/-- The label of the name `t` (its glyphs `gs`), when the names it was confused with agree with it
on the glyphs before `d`: `…` and the rest from `diffContext` glyphs before `d`, shortened in the
middle to `n - 1` columns (`shortenMiddle`), so the glyph where they differ is shown. -/
def fromDiff (n : Nat) (gs : Array String) (d : Nat) : String :=
  "…" ++ shortenMiddle (n - 1) (String.join (gs.extract (d - min d diffContext) gs.size).toList)

/-- The first glyph index at which the glyph lists `gss` do not all agree (past the end of a list,
its glyph counts as `""`); the longest length when they all agree. -/
def firstDiff (gss : Array (Array String)) : Nat := Id.run do
  let len := gss.foldl (fun m g => max m g.size) 0
  for k in [0:len] do
    let g0 := (gss[0]?.bind (·[k]?)).getD ""
    if gss.any fun g => g.getD k "" != g0 then return k
  return len

/-- The labels `ls` of the names `full` (`full[i]` labelled `ls[i]`), each group of equal labels
whose names differ relabelled to show the glyph where its names first differ (`fromDiff`), and
again for each group that is still equal (its names agree further on), at most `fuel` times. -/
def separate (n : Nat) (full : Array String) : Nat → Array String → Array String
  | 0, ls => ls
  | fuel + 1, ls => Id.run do
    let mut out := ls
    let mut changed := false
    for i in [0:ls.size] do
      let grp := (List.range ls.size).filter fun j => ls[j]! == ls[i]!
      -- only the first member of a group relabels it, and only names that differ
      unless grp.head? == some i && grp.length > 1 do continue
      let names := grp.map fun j => full[j]!
      unless names.any (· != names.head!) do continue
      let gss := (names.map glyphs).toArray
      let d := firstDiff gss
      for j in grp do
        out := out.set! j (fromDiff n (glyphs full[j]!) d)
      changed := true
    return if changed then separate n full fuel out else out

/-- The names of the tabs whose paths (or untitled names) are `ps`, in order: each the last
component of its path, or, when another path of `ps` ends in the same component, the shortest end
of its path (`lastParts`) that no other path of `ps` ends in (`a.lean` and `sub/a.lean` are listed
as `proj/a.lean` and `sub/a.lean`, as VS Code's tab labels tell two tabs of one name apart), each
shortened in the middle to `labelMax` display columns (`shortenMiddle`). When two of these are
equal although the paths differ (a difference inside the part `…` stands for, or two names with no
`/` and the same start and end), each of them shows instead the part where the paths first differ
(`separate`, `fromDiff`). Two equal paths keep their whole path. Each path is first written in its
visible form (`Ideil.Core.Invisible.visibleName`: a character that is invisible, or that the
display would draw as another character, as `⟨U+200B⟩`), so two names that differ in such a
character show a difference. Letters that look alike and the composed and decomposed forms of a
letter show as they are. -/
def labels (ps : Array String) : Array String :=
  let ps := ps.map Ideil.Core.Invisible.visibleName
  let ends := ps.mapIdx fun i p =>
    let others := (ps.toList.zipIdx.filter fun (_, j) => j != i).map (·.1)
    let depth := ((p.splitOn "/").filter (!·.isEmpty)).length
    let k := ((List.range depth).map (· + 1)).find? (fun k =>
      others.all fun o => lastParts o k != lastParts p k) |>.getD depth
    lastParts p (max 1 k)
  let fuel := ps.foldl (fun m p => max m (glyphs p).size) 0 + 1
  separate labelMax ps fuel (ends.map (shortenMiddle labelMax))

end Ideil.UI.QuitRule
