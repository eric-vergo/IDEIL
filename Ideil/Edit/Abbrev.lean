/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Term.Input
import Ideil.Lang.AbbrevTable

/-!
# Unicode abbreviations: lookup and the pure input state machine

When you type `\`, a *pending* abbreviation starts. The keys that you type after it go to `step`,
which tells the editor what to do with the buffer. This module does not touch `State`. When
`doc.abbrev? = some p`, the editor calls `step` at the start of its handler for normal keys and
applies the outcome.

The caller applies an `Outcome` as follows. When the caller calls `step` with the key `k`, the
buffer does *not* contain `k` yet. The buffer holds `\` followed by `text`, and this text ends at
the cursor.

* `keep p`: the caller handles `k` normally (it inserts the character, or does a backspace) and
  makes `p` the pending state.
* `replace text off thenInsert`: the caller replaces the pending range `[p.start, p.start + p.len)`
  with `text` in one undo snapshot, through `State.edit (applyReplace · p text off)`. Then it drops
  the pending state. The key `k` itself is consumed. If `thenInsert = some k'`, the caller then
  handles `k'` normally.
* `cancel k'`: the caller drops the pending state (the typed text stays) and handles `k'` normally.
  Esc gives `cancel .unknown`. Thus, the pending state is dropped and the key is consumed
  (`.unknown` is a key that does nothing).
-/

namespace Ideil.Edit.Abbrev
open Ideil.Core
open Ideil.Lang.Abbrev (table)
open Ideil.Term (Key)

/-- The first index `i` with `table[i].1 ≥ k`. The search is a binary search, because `table` is
sorted. -/
def lowerBound (k : String) : Nat := Id.run do
  let t := table
  let mut lo := 0
  let mut hi := t.size
  while lo < hi do
    let mid := (lo + hi) / 2
    if t[mid]!.1 < k then lo := mid + 1 else hi := mid
  return lo

/-- The replacement for an abbreviation key (without `\`) and its cursor offset (`$CURSOR`). -/
def lookup (k : String) : Option (String × Option Nat) :=
  let i := lowerBound k
  match table[i]? with
  | some (k', v, off) => if k' == k then some (v, off) else none
  | none => none

/-- True if some key other than `k` starts with `k`. In sorted order, such a key comes directly
after `k` (or after the place of `k`). Thus, it is enough to examine that one neighbor. -/
def hasLongerKey (k : String) : Bool :=
  let i := lowerBound k
  let j := match table[i]? with
    | some (k', _, _) => if k' == k then i + 1 else i
    | none => i
  match table[j]? with
  | some (k', _, _) => k'.startsWith k && k' != k
  | none => false

/-- A pending abbreviation. It records the position of its `\` and how much text it covers (the `\`
and the keys typed after it). -/
structure Pending where
  /-- Position of the `\`. -/
  start : Pos
  /-- The length in codepoints, with the `\`. -/
  len : Nat
deriving BEq, Repr, Inhabited

/-- What the caller does with the key that it gives to `step` when an abbreviation is pending. -/
inductive Outcome where
  /-- The caller handles the key normally (it inserts the key or does a backspace), and the
  abbreviation stays pending as `p`. -/
  | keep (p : Pending)
  /-- The caller replaces the pending range with `text` and puts the cursor at `start + cursorOff`
  (by default, after the text). The key is consumed. Then the caller handles `thenInsert` (if there
  is one) normally. -/
  | replace (text : String) (cursorOff : Option Nat) (thenInsert : Option Key)
  /-- The caller keeps the text as typed, drops the pending state and handles the key normally. -/
  | cancel (thenHandle : Key)
deriving Repr, BEq, Inhabited

/-- True if the key is a typed `\`. Such a key starts an abbreviation when no abbreviation is
pending. The source comments of `step` call this rule 7. -/
def startsPending : Key → Bool
  | .char '\\' => true
  | _ => false

/-- The pending state for a `\` about to be inserted at `cursor`. -/
def Pending.begin (cursor : Pos) : Pending := { start := cursor, len := 1 }

/-- The replacement from the exact match for `text`, or `none` if there is no exact match. -/
private def finalise (text : String) (thenInsert : Option Key) : Option Outcome :=
  (lookup text).map fun (v, off) => .replace v off thenInsert

/-- The outcome of one key when an abbreviation is pending. `text` is the buffer text after the `\`.
Thus, `text.length + 1 = p.len` when the caller keeps the two in sync. The comments in the source of
`step` give the rules as rules 1 to 6. -/
def step (p : Pending) (text : String) (k : Key) : Outcome :=
  match k with
  -- rule 4: space and Enter finalise (if exact) and then pass through
  | .char ' ' | .enter => (finalise text (some k)).getD (.cancel k)
  -- rule 3: Tab finalises without inserting anything, or cancels (and indents)
  | .tab => (finalise text none).getD (.cancel k)
  -- rule 5: Backspace shrinks; deleting the `\` itself cancels
  | .backspace => if p.len ≤ 1 then .cancel k else .keep { p with len := p.len - 1 }
  -- rule 6: Esc drops the pending state and consumes the key
  | .esc => .cancel .unknown
  | .char c =>
    let t := text.push c
    let longer := hasLongerKey t
    match lookup t with
    -- rule 1, eager: a complete key nothing extends (`\alpha`, `\\`)
    | some (v, off) => if longer then .keep { p with len := p.len + 1 } else .replace v off none
    | none =>
      -- rule 1: a proper prefix of some key
      if longer then .keep { p with len := p.len + 1 }
      -- rule 2: finalise the exact match and insert `c`, or cancel (`\foo `)
      else (finalise text (some k)).getD (.cancel k)
  -- rule 6: movement, delete, paste, commands
  | _ => .cancel k

/-- The text after the `\` of a pending abbreviation (`p.len - 1` codepoints). -/
def textOf (b : Buffer) (p : Pending) : String :=
  String.ofList (((b.getLine p.start.line).toList.drop (p.start.col + 1)).take (p.len - 1))

/-- True if the pending state `p` still agrees with the buffer `b`. That is, there is a `\` at
`start`, and the cursor is at the end of the pending range. The caller drops the pending state when
this check fails (for example, after an edit that the engine made). -/
def Pending.valid (b : Buffer) (p : Pending) : Bool :=
  let line := b.getLine p.start.line
  p.len ≥ 1 && line.toList[p.start.col]? == some '\\' && p.start.col + p.len ≤ line.length &&
    b.cur == { line := p.start.line, col := p.start.col + p.len }

/-- A helper for the caller, which runs it as `State.edit (applyReplace · p text off)` for the
outcome `.replace text off _`. It replaces `[p.start, p.start + p.len)` on its line with `text` and
puts the cursor at `p.start + off` (by default, after `text`). The values never contain a newline.
-/
def applyReplace (b : Buffer) (p : Pending) (text : String) (cursorOff : Option Nat) : Buffer :=
  let i := p.start.line
  let cs := (b.getLine i).toList
  let line := String.ofList (cs.take p.start.col ++ text.toList ++ cs.drop (p.start.col + p.len))
  let b' := { b with lines := b.lines.set! i line }
  b'.setCursor { line := i, col := p.start.col + cursorOff.getD text.length }

end Ideil.Edit.Abbrev
